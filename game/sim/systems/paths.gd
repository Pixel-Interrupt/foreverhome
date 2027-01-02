extends RefCounted
## Paths (0.53; playtest: "paths you build", "desire lines"). A path is a layer of its own on the
## ground, one kind a tile (data/paths: the earth path, the stone path, the trodden path), kept
## in `World.paths` (tile index -> kind), never in the structures: a path runs under any
## building, any building may stand on one, and taking either down leaves the other
## (`Building.placement_problem` and `World._structure_at` never see a path).
##
## Underfoot: a path's `move_cost` is the tile's when that is less than the ground's
## (`Map.move_cost`, from `Map.set_path_cost`). The route grid is patched in place, a point a
## tile (`Pathing.patch`), never built again for a path.
##
## Laid (a kind with `lay`): `lay_path {path}` lays one where the layer stands, its labour at
## their work pace, its inputs from the pack or a store of theirs beside them; `pave {path}`
## ("Lay a path as I walk") lays one on every tile they step onto that can take it (the step
## waits on the labour: Movement.tick asks `arrive` and `pay`); `take_up_path` takes up a laid
## path where they stand, half its inputs back (rounded up). Villagers (needs and intents): a household's
## low chore (`PATH_SCORE` 0.18 since 0.54.1, below an aim and every real want) lays earth paths between the buildings of
## home (`network`), in the bubble (`chore`/`act`), an hour at a time away (`hour_away`) and in
## the day step and tier 3 with spare hours (`member_day`).
##
## Worn (a kind with `wear`, desire lines): every step a person takes in full detail (tier 1:
## Movement.tick) onto ground the kind wears `on` adds a footstep (`footstep`, O(1): a sparse
## Dictionary of tenths by tile index). Past `wear.at` the tile is worn; each day the count
## keeps `keep_per_day` of itself (by season) and a worn tile below `fade_below` is grass again
## (`day`, once a day, live and in the day step: only the tiles with footfall are visited);
## counts below `floor` are forgotten. Laid paths never wear or fade.
##
## 1.6.2 (wear_overnight; the designer: "track the wear on tiles during the day, and when the player is asleep change
## the tile look to more worn": a loaded cart's verges turned to dirt as it passed, a bow wave): the day's steps are
## only counted (`World.trodden`), and settle into the footfall at the night's turn (`settle`, from `day`), when grass
## is worn bare and stone smooth, all in one redraw. Where the player is up and about, the tiles round them (IN_SIGHT)
## wait for the next night.
##
## Saved: `paths` in the world's save form {laid: {kind: [x, y, ...]}, foot: [x, y, tenths, ...], today: the same},
## whole numbers only, left out when there is nothing to save (older worlds load with none).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Body := preload("res://sim/systems/body.gd")
const Places := preload("res://sim/systems/places.gd")

const STEP := 10                 # a footstep, in footfall's tenths
const PATH_SCORE := 0.18         # the chore: below an aim (0.2) and the household's wants, above a leaning (0.12) and idling (0.54.1, playtest: "a bit more": was 0.13)
const DIVIDE := 0.06             # less a housemate already at it (AI.DIVIDE)
const NET_GROW := 12             # the box a home's network is routed in: its area grown by this
const NET_MOST := 400            # tiles a network holds at most
const HOUR_TILES := 3            # an hour away: tiles laid (a quarter hour each, and the going between)
const DAY_TILES := 3             # the day step: tiles a member lays with spare hours, at most...
const SETTLED_TILES := 2         # ...and 0.54.1 up to this many more, as settled as the household is (`settled`: nothing it wants)
const FARM_KEEN := 0.03          # 0.93 (cute villages; the designer: "farmers lay paths"): the chore's score + this x the farming theme's strength (0..2: at most 0.24, still below the household's wants)...
const FARM_TILES := 1            # ...and the day step this many more tiles a day per FARM_KEEN of it
const NO := {}

static var _cfg := {}            # defs instance id -> the worn kind's numbers, the laid kinds
static var _nets := {}           # place id -> [in_area's list, world instance id, map key, tiles]
static var _next := {}           # place id -> [world instance id, paths_rev, network, first unpaved index]


# --- the kinds -------------------------------------------------------------------------

## {worn: id or "", at, fade, floor (tenths), keep: {season: per mille}, wears: PackedByteArray
## per terrain index, laid: [ids by rank, best first], chore: the kind villagers lay}
static func cfg(defs) -> Dictionary:
	var key: int = defs.get_instance_id()
	var c = _cfg.get(key)
	if c != null:
		return c
	c = {"worn": "", "at": 1 << 30, "fade": 0, "floor": 0, "keep": {}, "wears": PackedByteArray(), "laid": [], "chore": ""}
	var tids: Array = defs.ids("terrain")
	c.wears.resize(tids.size())
	var laid := []
	for id in defs.ids("paths"):
		var d: Dictionary = defs.get_def("paths", id)
		if d.has("wear") and c.worn == "":
			c.worn = id
			c.at = int(round(float(d.wear.at) * STEP))
			c.fade = int(round(float(d.wear.fade_below) * STEP))
			c.floor = int(round(float(d.wear.floor) * STEP))
			for s in d.wear.keep_per_day:
				c.keep[s] = int(round(float(d.wear.keep_per_day[s]) * 1000.0))
			for t in d.wear.on:
				var ti := tids.find(String(t))
				if ti >= 0:
					c.wears[ti] = 1
		if d.has("lay"):
			laid.append(id)
	laid.sort_custom(func(a, b): return int(defs.get_def("paths", a).rank) > int(defs.get_def("paths", b).rank) \
			or (int(defs.get_def("paths", a).rank) == int(defs.get_def("paths", b).rank) and String(a) < String(b)))
	c.laid = laid
	c["by_look"] = {}   # 0.95: a village look -> the kind its villages lay instead of the plain one (a forest path in the woods)
	for id in laid:   # villagers lay the plainest kind that takes nothing but labour (0.95: not a kind kept to some villages' looks)
		var ld: Dictionary = defs.get_def("paths", id)
		if ld.has("looks"):
			for lk in ld.looks:
				c.by_look[String(lk)] = id
		elif ld.lay.inputs.is_empty():
			c.chore = id
	c["stone"] = ""   # 0.53.1: and the best that takes stone, on the way to a stone building
	for id in laid:
		for inp in defs.get_def("paths", id).lay.inputs:
			if String(inp.item) == "stone" and c.stone == "":
				c.stone = id
	c["smooth"] = ""   # 1.6 (stone_path_worn): the laid kind feet wear smooth, and the footfall (tenths) it shows at
	for id in laid:
		var sm: Dictionary = defs.get_def("paths", id).get("smooths", NO)
		if not sm.is_empty() and c.smooth == "":
			c.smooth = id
			c["smooth_at"] = sm.at.map(func(v): return int(round(float(v) * STEP)))
			c["smooth_keep"] = int(round(float(sm.keep_per_day) * 1000.0))
			c["smooth_most"] = int(round(float(sm.most) * STEP))
	c["not_to"] = {}   # 0.87: stone that isn't a building, from the stone kind's `not_to`
	if c.stone != "":
		for t in defs.get_def("paths", c.stone).get("not_to", []):
			c.not_to[String(t)] = true
	_cfg[key] = c
	return c


static func label(defs, kind: String) -> String:
	return String(defs.get_def("paths", kind).get("label", "path"))


static func index(world, p: Vector2i) -> int:
	return p.y * world.map.width + p.x


## The kind on a tile, or "".
static func at(world, p: Vector2i) -> String:
	if world.paths.is_empty() or not world.map.in_bounds(p):
		return ""
	return String(world.paths.get(p.y * world.map.width + p.x, ""))


static func rank(defs, kind: String) -> int:
	return -1 if kind == "" else int(defs.get_def("paths", kind).get("rank", 0))


## The ground's own cost, path or no.
static func ground_cost(world, p: Vector2i) -> float:
	return world.map.ground_cost(p)   # 1.3: a pit's edge counted (Map._edge)


## Ground a path can be on: walkable earth, not water (a ford, reeds), not a bridge's deck.
## 0.57 (playtest: "'Path while I walk' lays paths over the top of tree tiles... Really it should
## require felling the tree and removing the stump first"): not woods, stumps or a berry thicket
## either (`wooded`): cleared to grass first. Villagers' networks keep to it too.
static func ground_ok(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.ground_walkable(p) and not world.map.has_tag(p, "water") and not wooded(world, p) and not world.map.has_tag(p, "fruit") and not dug_out(world, p)


## 1.6 (no_path_on_pits; the designer: "Apparently we can build paths over dug out ground, that should be
## disallowed"): ground dug out for its stone (systems/spoil.gd). A path laid on it before stays till it's taken up.
static func dug_out(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.has_tag(p, "spoil")


## 0.57: trees, stumps or bushes on the tile (forest-tagged ground).
static func wooded(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.has_tag(p, "forest")


## 0.57: the work that clears a wooded tile for a path, in order (process ids): a thicket grubbed
## out; a tree felled (unless it is a stump already) and the stump grubbed out. From the data: a
## `clear` process with `clears_to` whose ground the tile is, one wanting nothing felled first
## before one that does. [] when nothing in the data clears it.
static func clearing(world, defs, p: Vector2i) -> Array:
	var Work = Lazy.l("res://sim/systems/work.gd")
	var best := []
	for pid in _clearers(defs):
		var req: Dictionary = defs.get_def("processes", pid).get("requires", NO)
		if not world.map.has_tag(p, String(req.get("terrain_tag", ""))):
			continue
		var felled := String(req.get("felled", ""))
		if felled == "":
			return [pid]
		if best.is_empty():
			best = [pid] if Work.felled_at(world, req, p) else [felled, pid]
	return best


static var _clr := [null, []]

static func _clearers(defs) -> Array:
	if not is_same(_clr[0], defs):
		var out := []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.get("kind", "")) == "clear" and d.has("clears_to") and d.get("requires", NO).has("terrain_tag") and String(d.requires.terrain_tag) != "fruit":   # (1.5: never a fruit tree felled for a path)
				out.append(pid)
		_clr = [defs, out]
	return _clr[1]


## 0.57: why `e` can't clear `p` for a path as they walk ("" if they can): a tool the felling
## wants, or room in the pack for what the clearing brings (the timber, the roots for firewood).
static func clearing_refusal(world, defs, e, stages: Array) -> String:
	var Work = Lazy.l("res://sim/systems/work.gd")
	var outs := []
	for pid in stages:
		var pd: Dictionary = defs.get_def("processes", pid)
		var tw: String = Work.Tools.refusal(defs, e, pd)
		if tw != "":
			return tw
		outs.append_array(pd.get("outputs", []))
	if Work.pack_full(defs, e, {"outputs": outs, "inputs": [], "skill": String(defs.get_def("processes", stages[0]).get("skill", ""))}):
		return "%s's pack is too full for the timber and roots. Store something first." % e.name
	return ""


static func _wooded_words(world, p: Vector2i) -> String:
	if world.map.has_tag(p, "fruit"):   # 1.5
		return "A fruit tree grows here. Go round it, or fell it first (Do → Fell the fruit tree)."
	if world.map.has_tag(p, "berries"):
		return "Berry bushes grow here: grub them out first (or lay the path as you walk: it grubs them out on the way)."
	if Lazy.l("res://sim/systems/work.gd").depleted(world, p, "fell_timber"):
		return "Stumps here: grub them out first (or lay the path as you walk: it grubs them out on the way)."
	return "Trees stand here: fell them and grub out the stumps first (or lay the path as you walk, axe in hand: it clears them on the way)."


## Sets a tile's path (kind "": none): the map's cost, the route grid in place, the view's rev.
static func set_kind(world, defs, p: Vector2i, kind: String) -> void:
	var m = world.map
	var i: int = p.y * m.width + p.x
	var old_key: String = Pathing.key_of(m)
	var was := String(world.paths.get(i, ""))
	if was != kind and world.footfall.get(i, 0) > _f_at and was == _f_smooth and was != "":
		world.footfall[i] = _f_at   # 1.6: stone taken up: bare earth under it, grass again as any trodden ground is
	if kind == "":
		if not world.paths.has(i):
			return
		world.paths.erase(i)
		m.set_path_cost(i, 0.0)
	else:
		world.paths[i] = kind
		m.set_path_cost(i, float(defs.get_def("paths", kind).move_cost))
		world.path_held.erase(i)   # 0.93: the tile's work part done is over
		var planned = world.path_plans.get(i)
		if planned != null and rank(defs, kind) >= rank(defs, String(planned)):
			world.path_plans.erase(i)   # 0.93: a plan met (by the household, the player, or a better path)
	Pathing.patch(m, p, old_key)
	world.paths_rev += 1
	if world.ways_live and _lays(defs, was) != _lays(defs, kind) or (kind != was and _lays(defs, kind)):   # 1.5: a road laid or gone (footfall's wear isn't worth the asking)
		Lazy.l("res://sim/systems/ways.gd").touch(world, [p])


static func _lays(defs, kind: String) -> bool:
	return kind != "" and defs.get_def("paths", kind).has("lay")


# --- laying by hand ----------------------------------------------------------------------

## Why `e` can't lay a path of `kind` at `p` ("" if they can). `materials`: count what it takes.
static func lay_refusal(world, defs, e, kind: String, p: Vector2i, materials := true) -> String:
	var d: Dictionary = defs.get_def("paths", kind)
	if d.is_empty() or not d.has("lay"):
		return "That isn't a path that can be laid."
	if not ground_ok(world, p):
		if dug_out(world, p):
			return "No path will lie on dug-out ground. Lay it round."
		if sings_way(world, defs, e, kind, p):   # (0.96: an oaksinger's forest path sings the trees aside; 0.97: if they have the rest for it)
			var worn := song_refusal(world, defs, e, kind)
			if worn != "":
				return worn
		elif world.map.in_bounds(p) and world.map.ground_walkable(p) and not world.map.has_tag(p, "water"):
			return _wooded_words(world, p)   # 0.57
		else:
			return "A path has to be laid on open ground, not in water."
	var young = _planting_at(world, defs, p)
	if young != null and not (e != null and Lazy.l("res://sim/systems/oaksong.gd").knows(e) and d.has("looks")):
		return "A young tree is growing here: a path would trample it. Lay it round, or let it grow."   # 0.97: only an oaksinger's forest path sings one aside
	var here := at(world, p)
	if here != "" and here != kind and defs.get_def("paths", here).has("looks"):   # 0.96 (playtest: "Don't allow stone paths to be built on top of forest paths"): a path that keeps the woods' look is never paved over
		return "This is %s: it keeps the woods' floor, and nothing is laid over it. Take it up first." % _a(label(defs, here).to_lower())
	if here != "" and rank(defs, here) >= int(d.rank):
		return "There's %s here already." % _a(label(defs, here).to_lower())
	if ground_cost(world, p) <= float(d.move_cost):
		return "The ground here is as quick underfoot as %s already." % _a(String(d.label).to_lower())
	if materials:
		var lack := lacking(world, defs, e, kind)
		if lack != "":
			return lack
	return ""


## "" or "Needs 2 stone (have 1)." for what a tile of `kind` takes, from the pack and a store of
## one's own beside one.
static func lacking(world, defs, e, kind: String) -> String:
	var shelf = Lazy.l("res://sim/systems/work.gd").home_store_beside(world, defs, e)
	var bits := PackedStringArray()
	for inp in defs.get_def("paths", kind).lay.inputs:
		var have: int = Inventory.count(e.inventory, inp.item) + (Inventory.count(shelf.storage, inp.item) if shelf != null else 0)
		if e.id != world.pc and shelf == null:   # 0.53.1: a villager lays the household's stone
			var home := Places.home_id(world, e)
			if home != "" and not Places.is_group_home(home):
				for st in Places._store_list(world, defs, Places.area(world, home)):
					have += Inventory.count(st.storage, inp.item)
		if have < int(inp.qty):
			bits.append("%s (have %d)" % [defs.count_words(String(inp.item), int(inp.qty)), have])
	return "" if bits.is_empty() else "Needs " + ", ".join(bits) + "."


## Game seconds a tile of `kind` takes `e` now (their work pace, the skill's attribute).
static func labour_seconds(defs, e, kind: String) -> int:
	var lay: Dictionary = defs.get_def("paths", kind).get("lay", NO)
	if lay.is_empty():
		return 1
	var pace: float = Needs.work_capacity(defs, e) * Body.speed(defs, e, String(lay.get("skill", "")))
	return maxi(1, roundi(float(lay.labour_minutes) * 60.0 / maxf(pace, 0.05)))


## Starts laying a tile where `e` stands (the action `lay_path`). 0.74 (playtest: "Can do cutting
## down tree, grubbing, and making road all in one go when laying road as move but not as a one
## off — seems weird"): with `clear`, a tree, a stump or a bush in the way is cleared first, as
## laying as you walk does (`_clearable`, `clearing_refusal`, `_clear`: the same code and labour):
## one job, `clear` the stages still to do and `clear_s` their seconds (fixed at the start, as the
## walk's `lay_whole` is), the laying's after them. Villagers' chore (`ai`) never clears: their
## network keeps to open ground. Resumed on the same tile, the job goes on where it was: the same
## lay_path, or a walk's tile laid as you walk that was left owing (`_carry_on`).
static func start(world, defs, e, kind: String, clear := false) -> String:
	if e.pos == null:
		return "Nowhere to lay it."
	var same: bool = e.action != null and e.action.type == "lay_path" and String(e.action.path) == kind and Vector2i(e.action.at[0], e.action.at[1]) == e.pos
	if same and e.action.has("clear_s"):
		return ""   # already at it (0.74: a tile still being cleared is still wooded: not asked again)
	if clear and _carry_on(e, kind):
		return ""
	var stages := []
	var why := start_refusal(world, defs, e, kind, clear, stages)
	if why != "":
		return why
	if same:
		return ""   # already at it
	e.action = {"type": "lay_path", "path": kind, "at": [e.pos.x, e.pos.y], "progress": 0}
	var secs := 0
	if not stages.is_empty():
		var Work = Lazy.l("res://sim/systems/work.gd")
		for pid in stages:
			secs += Work.labour_seconds(defs, e, pid)
		e.action["clear"] = stages
		e.action["clear_s"] = secs
	elif wooded(world, e.pos):   # 0.96: an oaksinger's forest path (lay_refusal let the woods be): the song first
		secs = song_seconds(defs, e, kind)
		e.action["sung"] = 1
		e.action["clear_s"] = secs
	var done := held_seconds(world, kind, e.pos, secs, labour_seconds(defs, e, kind))   # 0.93: work left part done here goes on where it was
	if done > 0:
		e.action.progress = mini(done, job_seconds(defs, e, e.action) - 1)
	return ""


## 0.74: why `e` can't start laying `kind` where they stand ("" if they can). With `clear`, a wooded
## tile the path would take once cleared is fine if they can clear it (an axe for a tree, room in
## the pack); `stages` is filled with the clearing it wants.
static func start_refusal(world, defs, e, kind: String, clear := false, stages = null) -> String:
	if e.pos == null:
		return "Nowhere to lay it."
	var why := lay_refusal(world, defs, e, kind, e.pos)
	if why == "" or not clear:
		return why
	if lay_refusal(world, defs, e, kind, e.pos, false) == "":
		return why   # (open ground: what it lacks is the materials)
	var st := _clearable(world, defs, kind, e.pos)
	if st.is_empty():
		return why
	why = lacking(world, defs, e, kind)
	if why == "":
		why = clearing_refusal(world, defs, e, st)
	if why == "" and stages != null:
		stages.append_array(st)
	return why


## 0.74: a walk's tile being laid as you walk, left owing (time stopped under it, or a load), taken
## on by "Lay X here" at that tile: a one-off with what was paid kept and the clearing still to do.
static func _carry_on(e, kind: String) -> bool:
	var a = e.action
	if a == null or String(a.get("type", "")) != "walk" or not a.has("lay") or String(e.ai.get("pave", "")) != kind:
		return false
	if Vector2i(int(a.lay[0]), int(a.lay[1])) != e.pos:
		return false
	var stages: Array = a.get("clear", [])
	var whole := int(a.get("lay_whole", a.lay_left))
	var paid := maxi(0, whole - int(a.lay_left))
	var b := {"type": "lay_path", "path": kind, "at": [e.pos.x, e.pos.y], "progress": paid}
	if not stages.is_empty():
		b["clear"] = stages.duplicate()
		b["clear_s"] = maxi(0, whole - int(a.get("lay_only", 0)))
	e.action = b
	return true


## 0.74: seconds the one-off takes in all: its clearing (as worked out at the start) and the laying.
static func job_seconds(defs, e, a: Dictionary) -> int:
	return int(a.get("clear_s", 0)) + labour_seconds(defs, e, String(a.path))


static func tick(world, defs, e, seconds: int) -> void:
	var a: Dictionary = e.action
	a.progress = int(a.progress) + seconds
	var kind := String(a.path)
	var p := Vector2i(int(a.at[0]), int(a.at[1]))
	if e.pos == p:   # 0.93: the share done kept on the tile, so stopping (a card, another job) loses none of it
		_note_held(world, kind, p, int(a.progress), int(a.get("clear_s", 0)), labour_seconds(defs, e, kind))
	if a.has("clear"):   # 0.74: the clearing first, then the laying, in one job
		if int(a.progress) < int(a.clear_s):
			return
		var why_c := "" if e.pos == p else "Moved away from it."
		if why_c == "":
			why_c = clearing_refusal(world, defs, e, a.clear)
		if why_c != "":
			world.record("paving_stopped", [e.id], {"path": kind, "why": why_c})
			e.action = null
			return
		_clear(world, defs, e, a.clear, p)
		a.erase("clear")
	if int(a.progress) < job_seconds(defs, e, a):
		return
	var why := "" if e.pos == p else "Moved away from it."
	if why == "":
		why = lay_refusal(world, defs, e, kind, p)
	if why != "":
		world.record("paving_stopped", [e.id], {"path": kind, "why": why})
		e.action = null
		return
	_finish(world, defs, e, kind, p)
	e.action = null


## The tile laid: its inputs spent (through the ledger), the path down, the labour credited.
static func _finish(world, defs, e, kind: String, p: Vector2i) -> void:
	var lay: Dictionary = defs.get_def("paths", kind).lay
	var shelf = null
	for inp in lay.inputs:
		var want: int = int(inp.qty)
		var got: int = int(Inventory.take(e.inventory, inp.item, want).qty)
		if got < want:
			if shelf == null:
				shelf = Lazy.l("res://sim/systems/work.gd").home_store_beside(world, defs, e)
			if shelf != null:
				got += int(Inventory.take(shelf.storage, inp.item, want - got).qty)
		world.ledger_change(inp.item, -got)
		if got < want and e.id != world.pc:   # 0.53.1: a villager's stone from home's stores
			_pay_from_home(world, defs, e, kind, [{"item": inp.item, "qty": want - got}])
	if wooded(world, p):   # 0.96: only an oaksinger's forest path is laid on standing woods (lay_refusal)
		sing_aside(world, defs, e, p, kind)
	var young = _planting_at(world, defs, p)
	if young != null:   # 0.97 (the designer: "I sung a forest path through a sapling and it didn't remove the sapling"): sung aside with the woods
		world.structures.erase(young)
		world.index_structures(defs)
	set_kind(world, defs, p, kind)
	_credit(world, defs, e, kind)
	if e.id == world.pc:   # (villagers lay hundreds: only the player's tiles are told of)
		world.record("laid_path", [e.id], {"path": kind, "x": p.x, "y": p.y})


static func _credit(world, defs, e, kind: String) -> void:
	var lay: Dictionary = defs.get_def("paths", kind).lay
	var hours: float = float(lay.labour_minutes) / 60.0
	var Work = Lazy.l("res://sim/systems/work.gd")
	Work.Share.credit(world, defs, e, hours)   # 0.50: work for the household
	Work.grow_skill(defs, e, String(lay.get("skill", "")), hours)


# --- laying as you walk -----------------------------------------------------------------

## `pave {path}`: lay `kind` on every tile stepped onto that takes it ("" stops). 0.74: stopping
## drops the tile under way too (`drop_lay`): it is left unlaid, and the step goes on at once.
static func pave(world, defs, e, kind: String) -> String:
	if kind == "":
		e.ai.erase("pave")
		drop_lay(e)
		return ""
	var d: Dictionary = defs.get_def("paths", kind)
	if d.is_empty() or not d.has("lay"):
		return "That isn't a path that can be laid."
	var lack := lacking(world, defs, e, kind)
	if lack != "":
		return lack
	e.ai["pave"] = kind
	return ""


## From Movement.tick, a walker who paves has stepped onto `e.pos`: the labour is owed before
## the next step (`a.lay`, `a.lay_left`), if the tile takes the path. Out of materials, paving
## stops (event `paving_stopped`).
static func arrive(world, defs, e, a: Dictionary) -> void:
	var kind := String(e.ai.get("pave", ""))
	if kind == "" or not defs.has("paths", kind):
		e.ai.erase("pave")
		return
	var stages := []
	var sung := false
	if not ground_ok(world, e.pos) and sings_way(world, defs, e, kind, e.pos):   # 0.97: too worn to sing the trees aside: paving stops (never felled instead)
		var worn := song_refusal(world, defs, e, kind)
		if worn != "":
			e.ai.erase("pave")
			world.record("paving_stopped", [e.id], {"path": kind, "why": worn})
			return
	if lay_refusal(world, defs, e, kind, e.pos, false) != "":
		stages = _clearable(world, defs, kind, e.pos)   # 0.57: a tree, a stump or a bush in the way is cleared first
		if stages.is_empty():
			return   # water, a path as good, a road: walked on
	else:
		sung = wooded(world, e.pos)   # 0.96: an oaksinger's forest path: the trees sung aside, no felling
	var lack := lacking(world, defs, e, kind)
	if lack == "" and not stages.is_empty():
		lack = clearing_refusal(world, defs, e, stages)
	if lack != "":
		e.ai.erase("pave")
		world.record("paving_stopped", [e.id], {"path": kind, "why": lack})
		return
	var owed := labour_seconds(defs, e, kind)
	var Work = Lazy.l("res://sim/systems/work.gd")
	for pid in stages:
		owed += Work.labour_seconds(defs, e, pid)
	if sung:
		owed += song_seconds(defs, e, kind)
	var lay_s := labour_seconds(defs, e, kind)
	var done := mini(owed, held_seconds(world, kind, e.pos, owed - lay_s, lay_s))   # 0.93: a tile left part done goes on where it was
	a["lay"] = [e.pos.x, e.pos.y]
	a["lay_left"] = owed - done
	if not stages.is_empty():
		a["clear"] = stages
	a["lay_whole"] = owed   # (the screen's bar: the clearing and the laying together; 0.93: and the share kept on the tile)
	a["lay_only"] = lay_s   # 0.74: the laying's part of it (a one-off taking it on: `_carry_on`)


## The labour owed on the tile stepped onto, paid from the walk's progress. True once it is
## paid (the tile laid) and the walk may go on.
static func pay(world, defs, e, a: Dictionary) -> bool:
	var paid: int = mini(maxi(0, int(a.progress)), int(a.lay_left))
	a.lay_left = int(a.lay_left) - paid
	a.progress = int(a.progress) - paid
	if int(a.lay_left) > 0:
		var lp := Vector2i(int(a.lay[0]), int(a.lay[1]))
		if paid > 0 and e.pos == lp:   # 0.93: the share done kept on the tile (stopped under way, it is not lost)
			var whole := int(a.get("lay_whole", int(a.lay_left) + paid))
			var only := int(a.get("lay_only", whole))
			_note_held(world, String(e.ai.get("pave", "")), lp, whole - int(a.lay_left), whole - only, only)
		return false
	var p := Vector2i(int(a.lay[0]), int(a.lay[1]))
	a.erase("lay")
	a.erase("lay_left")
	a.erase("lay_whole")
	a.erase("lay_only")
	var stages: Array = a.get("clear", [])
	a.erase("clear")
	var kind := String(e.ai.get("pave", ""))
	if kind == "" or e.pos != p:
		return true
	if not stages.is_empty():
		_clear(world, defs, e, stages, p)   # 0.57: the tree felled and the stump grubbed out, then the path laid
	if lay_refusal(world, defs, e, kind, p) == "":
		_finish(world, defs, e, kind, p)
	else:
		var lack := lacking(world, defs, e, kind)
		if lack != "":
			e.ai.erase("pave")
			world.record("paving_stopped", [e.id], {"path": kind, "why": lack})
	return true


## 0.57: the clearing a wooded tile wants before a path of `kind` would take it there ([] if none
## would make it take it: a path as good already, or ground the clearing leaves as quick).
static func _clearable(world, defs, kind: String, p: Vector2i) -> Array:
	if not wooded(world, p) or not world.map.ground_walkable(p) or world.map.has_tag(p, "water"):
		return []
	var stages := clearing(world, defs, p)
	if stages.is_empty():
		return []
	var d: Dictionary = defs.get_def("paths", kind)
	var here := at(world, p)
	if here != "" and rank(defs, here) >= int(d.rank):
		return []
	var to := String(defs.get_def("processes", String(stages[-1])).clears_to)
	var tc: float = float(defs.get_def("terrain", to).get("move_cost", 1.0)) if defs.has("terrain", to) else 1.0
	return stages if tc > float(d.move_cost) else []


## 0.57: each stage of the clearing done on `p` as the work itself would do it (Work._complete
## with `p` the source: the timber and roots into the pack through the ledger, the skill grown,
## the felling's mark, the ground grubbed to grass for good), where it still applies.
static func _clear(world, defs, e, stages: Array, p: Vector2i) -> void:
	var Work = Lazy.l("res://sim/systems/work.gd")
	for pid in stages:
		var pd: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = pd.get("requires", NO)
		if not world.map.has_tag(p, String(req.get("terrain_tag", ""))):
			continue
		if pd.has("depletes_source") and Work.depleted(world, p, pid):
			continue   # (felled meanwhile)
		Work.Tools.take_up(defs, e, pd)
		Work._complete(world, defs, e, pid, p)


## 0.74 (playtest: "add cancel path-laying by moving, just like moving cancels everything else"):
## the labour owed on the tile a walker stands on dropped, the tile left as it is (its clearing too).
## Only the walk's own marks: what was paid is time spent, nothing laid or cleared.
static func drop_lay(e) -> void:
	var a = e.action
	if a == null or String(a.get("type", "")) != "walk" or not a.has("lay"):
		return
	a.erase("lay")
	a.erase("lay_left")
	a.erase("lay_whole")
	a.erase("lay_only")
	a.erase("clear")


## Seconds of labour still owed on a walk's tile (Movement.seconds_left).
static func owed(a: Dictionary) -> int:
	return int(a.get("lay_left", 0))


# --- 0.93: a tile part done keeps its work ------------------------------------------------------
# The designer: clearing trees for a path, interrupted, started over. A path's tile now keeps the work
# done on it (`World.path_held` {tile index: [kind, clearing per mille, laying per mille]}), written as
# the work goes (a one-off's tick, a walk's pay) and read when anyone starts that tile again (`start`,
# `arrive`): the clearing's share counts for any kind, the laying's only for the same kind; worked out
# again at the worker's own pace. Gone once a path is laid there (`set_kind`). As a building plan keeps
# its labour. Ties and cost: one small array written a tick while a tile is being worked.

const HELD_FULL := 1000


static func _note_held(world, kind: String, p: Vector2i, done: int, clear_s: int, lay_s: int) -> void:
	if kind == "":
		return
	var c := HELD_FULL
	var l := 0
	if clear_s > 0 and done < clear_s:
		c = done * HELD_FULL / clear_s
	elif lay_s > 0:
		l = mini(HELD_FULL, maxi(0, done - clear_s) * HELD_FULL / lay_s)
	world.path_held[index(world, p)] = [kind, clampi(c, 0, HELD_FULL), l]


## Seconds of a tile's work already done by anyone, for a job of `clear_s` clearing (0: none left to
## do) and `lay_s` laying of `kind`.
static func held_seconds(world, kind: String, p: Vector2i, clear_s: int, lay_s: int) -> int:
	if world.path_held.is_empty() or not world.map.in_bounds(p):
		return 0
	var h = world.path_held.get(index(world, p))
	if h == null:
		return 0
	var c := int(h[1])
	var l := int(h[2]) if String(h[0]) == kind else 0
	if clear_s > 0 and c < HELD_FULL:
		return c * clear_s / HELD_FULL
	return clear_s + l * lay_s / HELD_FULL


## The share of the tile's work done (0..1, the clearing and the laying as one), for the screen.
static func held_share(world, defs, e, kind: String, p: Vector2i) -> float:
	var st := _clearable(world, defs, kind, p)
	var Work = Lazy.l("res://sim/systems/work.gd")
	var cs := 0
	for pid in st:
		cs += Work.labour_seconds(defs, e, pid)
	var ls := labour_seconds(defs, e, kind)
	return float(held_seconds(world, kind, p, cs, ls)) / float(maxi(1, cs + ls))


# --- 0.93: planning a path as you walk -----------------------------------------------------------
# The designer: "Plan a path as I walk" beside "Build a path as I walk". `plan_pave {path}` (""
# stops) marks every tile the player steps onto that would take the path (open ground, or woods a
# clearing would open) as planned, `World.path_plans` {tile index: kind}: no labour, no materials, the
# walk never waits. The plans are the player's household's: its villagers lay them as their paths
# chore, before home's own network and a little readier (`PLAN_SCORE`), nearest home first, clearing
# the woods on the way when they carry the axe and have the room (`next_plan`); a stone plan waits for
# home's stone. The player can lay them too, by hand or as they walk. A plan goes once a path as good
# is laid there (`set_kind`) or the ground can no longer take one. Laying as you walk and planning as
# you walk are one or the other. Ties and cost: the paths chore (`chore`, `act`, `_lay_some`: the
# hour away and the day step), the one-off's clearing; a dictionary write a step while planning, and the
# plans looked over (sorted once a change of the paths layer) only while there are any.

const PLAN_SCORE := 0.25   # above home's own network (PATH_SCORE 0.18): asked for
const PLAN_MOST := 800     # tiles planned at once, at most


static func plan_refusal(world, e) -> String:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return "Your household lays what you plan: you'd need a village home."
	return ""


## `plan_pave {path}`: plan `kind` on every tile stepped onto ("" stops). Laying as you walk stops.
static func plan_pave(world, defs, e, kind: String) -> String:
	if kind == "":
		e.ai.erase("plan_pave")
		return ""
	var d: Dictionary = defs.get_def("paths", kind)
	if d.is_empty() or not d.has("lay"):
		return "That isn't a path that can be laid."
	var why := plan_refusal(world, e)
	if why != "":
		return why
	e.ai.erase("pave")
	e.ai.erase("thorn_walk")   # 1.1: one thing as you walk at a time (systems/oaksong.gd)
	drop_lay(e)
	e.ai["plan_pave"] = kind
	plan_here(world, defs, e)
	return ""


## Whether a path of `kind` could go on `p` (now, or once its woods are cleared).
static func plan_takes(world, defs, kind: String, p: Vector2i) -> bool:
	if lay_refusal(world, defs, null, kind, p, false) == "":
		return true
	return not _clearable(world, defs, kind, p).is_empty()


## From Movement.tick (and as planning begins): the tile `e` stands on planned, if it would take it.
static func plan_here(world, defs, e) -> void:
	var kind := String(e.ai.get("plan_pave", ""))
	if kind == "" or e.pos == null:
		return
	if not defs.has("paths", kind) or plan_refusal(world, e) != "":
		e.ai.erase("plan_pave")
		world.record("paving_stopped", [e.id], {"path": kind, "why": plan_refusal(world, e), "plan": 1})
		return
	var i := index(world, e.pos)
	var was = world.path_plans.get(i)
	if was != null and rank(defs, String(was)) >= rank(defs, kind):
		return
	if not plan_takes(world, defs, kind, e.pos):
		return
	if world.path_plans.size() >= PLAN_MOST:
		e.ai.erase("plan_pave")
		world.record("paving_stopped", [e.id], {"path": kind, "why": "%d tiles are planned already: let your household lay some first." % PLAN_MOST, "plan": 1})
		return
	world.path_plans[i] = kind
	world.paths_rev += 1


## Takes the plan off the tile `e` stands on ("" or why not).
static func unplan(world, e) -> String:
	if e.pos == null or not world.path_plans.has(index(world, e.pos)):
		return "Nothing is planned here."
	world.path_plans.erase(index(world, e.pos))
	world.paths_rev += 1
	return ""


## The planned tiles `home`'s people lay (every plan is the player's: their household's), nearest
## home's middle first, row order between the equally near. Plans that can no longer be laid (a path
## as good there, ground that won't take one) are let go as the list is made. Kept while the paths
## layer is as it was.
static var _plans_memo := []

static func plan_tiles(world, defs, home: String) -> Array:
	if world.path_plans.is_empty():
		return []
	var pc = world.pc_entity()
	if pc == null or not pc.alive or Places.home_id(world, pc) != home:
		return []
	var mid: Vector2i = Places.area(world, home).get_center()
	var key := [world.get_instance_id(), world.paths_rev, world.path_plans.size(), home, mid, world.map.ground_key()]
	if not _plans_memo.is_empty() and _plans_memo[0] == key:
		return _plans_memo[1]
	var w: int = world.map.width
	var keys: Array = world.path_plans.keys()
	keys.sort()
	var gone := []
	var out := []
	for i: int in keys:
		var p := Vector2i(i % w, i / w)
		var kind := String(world.path_plans[i])
		if not defs.has("paths", kind) or rank(defs, at(world, p)) >= rank(defs, kind) or not plan_takes(world, defs, kind, p):
			gone.append(i)
			continue
		out.append(p)
	for i: int in gone:
		world.path_plans.erase(i)
	out.sort_custom(func(a: Vector2i, b: Vector2i):
		var da: int = absi(a.x - mid.x) + absi(a.y - mid.y)
		var db: int = absi(b.x - mid.x) + absi(b.y - mid.y)
		return da < db or (da == db and (a.y < b.y or (a.y == b.y and a.x < b.x))))
	key[2] = world.path_plans.size()
	_plans_memo = [key, out]
	return out


## The `skip`th planned tile `e` could lay now for `home` (materials home can pay; woods only with the
## axe carried and room for what the clearing brings), or (-1, -1).
static func next_plan(world, defs, e, home: String, skip := 0) -> Vector2i:
	var tiles := plan_tiles(world, defs, home)
	if tiles.is_empty():
		return Vector2i(-1, -1)
	var c: Dictionary = cfg(defs)
	var pay := {}
	var clear_ok := {}
	var left := skip
	for p: Vector2i in tiles:
		var kind := String(world.path_plans.get(index(world, p), ""))
		if kind == "":
			continue
		if kind != String(c.chore) and not defs.get_def("paths", kind).lay.inputs.is_empty():
			if not pay.has(kind):
				pay[kind] = _home_can_pay(world, defs, home, kind)
			if not bool(pay[kind]):
				continue
		var st := _clearable(world, defs, kind, p)
		if not st.is_empty() and not sings_way(world, defs, e, kind, p):   # (0.96: an oaksinger sings a forest path's trees aside)
			var sk := ",".join(st)
			if not clear_ok.has(sk):
				clear_ok[sk] = clearing_refusal(world, defs, e, st) == ""
			if not bool(clear_ok[sk]):
				continue
		if left <= 0:
			return p
		left -= 1
	return Vector2i(-1, -1)


# --- taking up ---------------------------------------------------------------------------

## 1.3.2 (old_road; the designer, having paved a road in stone and taken one stone up: "under it looks
## like dirt path but isn't... like a weird dead tile"): bare road of the land's own, taken up like a
## laid path, for nothing back: grass again.
static func old_road(world, p: Vector2i) -> bool:
	return at(world, p) == "" and world.map.terrain_at(p) == "path"


## Whether `kind` is the one feet wear, and nobody lays.
static func worn(defs, kind: String) -> bool:
	return kind != "" and not defs.get_def("paths", kind).has("lay")


## 1.7.1 (worn_path_taken_up): the path feet wore at `p`, if there is one, gone, and the steps that made it with it.
static func unwear(world, defs, p: Vector2i) -> void:
	if not worn(defs, at(world, p)):
		return
	set_kind(world, defs, p, "")
	world.footfall.erase(index(world, p))
	world.trodden.erase(index(world, p))


static func take_up_refusal(world, defs, e, p: Vector2i) -> String:
	var kind := at(world, p)
	if kind == "" and not old_road(world, p):
		return "There's no path here."
	var place: Dictionary = world.map.place_at(p)
	if not place.is_empty() and String(place.id) != Places.home_id(world, e):
		for m in Places.members(world, String(place.id)):
			if m.alive and m.id != e.id:
				return "That's %s's path: not yours to take up." % String(place.get("label", "theirs"))
	return ""


static func take_up(world, defs, e) -> String:
	if e.pos == null:
		return "There's no path here."
	var why := take_up_refusal(world, defs, e, e.pos)
	if why != "":
		return why
	var kind := at(world, e.pos)
	if kind == "":   # (old_road)
		var p: Vector2i = e.pos
		var home = world.entities.get(world.homestead)
		if home != null:   # (what it was, before what it is: the view draws ground cleared of trees otherwise, MapView._cleared_tiles)
			var list: Array = home.ai.get("worked", [])
			list.append("%d,%d,path" % [p.x, p.y])
			home.ai["worked"] = list
		Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, "grass")
		world.record("took_up_path", [e.id], {"path": "", "x": p.x, "y": p.y, "back": {}})
		return ""
	if worn(defs, kind):   # 1.7.1 (the designer: "partially worn ground counts as a path, but I can't remove it with the remove path button")
		unwear(world, defs, e.pos)
		world.record("took_up_path", [e.id], {"path": kind, "x": e.pos.x, "y": e.pos.y, "back": {}})
		return ""
	var back := {}
	for inp in defs.get_def("paths", kind).lay.inputs:
		var n := int(ceil(float(inp.qty) * 0.5))   # (0.53.1: a stone path's one flag comes back)
		if n > 0:
			Inventory.add(e.inventory, inp.item, n)
			world.ledger_change(inp.item, n)
			back[inp.item] = n
	set_kind(world, defs, e.pos, "")
	world.record("took_up_path", [e.id], {"path": kind, "x": e.pos.x, "y": e.pos.y, "back": back})
	return ""


# --- desire lines ------------------------------------------------------------------------

## A person in full detail stepped onto `p` (Movement.tick). O(1): a lookup or two and a write.
static var _f_defs := -1          # (the worn kind's numbers for footstep, out of cfg's dictionary)
static var _f_wears := PackedByteArray()
static var _f_worn := ""
static var _f_at := 0
static var _f_smooth := ""        # 1.6: the stone path, its footfall's most, and the marks it shows at
static var _f_most := 0
static var _f_marks := []

static func footstep(world, defs, p: Vector2i) -> void:
	trod(world, defs, p, STEP)


## `step` tenths of a footstep on `p` (a footstep is STEP; 1.6: a loaded journey's is more).
static func trod(world, defs, p: Vector2i, step: int) -> void:
	if _f_defs != defs.get_instance_id():
		_read_wear(defs)
	if _f_worn == "" or not world.map.in_bounds(p):
		return
	var m = world.map
	var i: int = p.y * m.width + p.x
	var k = world.paths.get(i)
	if k != null and k != _f_worn:   # laid: it never wears away; 1.6 (stone_path_worn): stone wears smooth
		if k != _f_smooth:
			return
	elif _f_wears[m.cells[i]] == 0:
		return
	if world.structure_at(p) != null:
		return   # a floor, a field, a pen: not worn into a path
	world.trodden[i] = int(world.trodden.get(i, 0)) + step


const IN_SIGHT := 20   # tiles round the player, up and about in the night, that wait for the next

## The steps since the last night, into the footfall: grass past `at` is worn bare, stone smooth.
static func settle(world, defs) -> void:
	if world.trodden.is_empty():
		return
	if _f_defs != defs.get_instance_id():
		_read_wear(defs)
	var w: int = world.map.width
	var pc = world.entities.get(world.pc)
	var up: bool = not world.skipping and pc != null and pc.alive and pc.pos != null and not (pc.action != null and pc.action.type == "sleep")
	var seen := Rect2i(pc.pos, Vector2i.ONE).grow(IN_SIGHT) if up else Rect2i()
	var later := {}
	var tiles: Array = world.trodden.keys()
	tiles.sort()   # (the same after a reload)
	var smoother := false
	for i: int in tiles:
		var p := Vector2i(i % w, i / w)
		if up and seen.has_point(p):
			later[i] = world.trodden[i]
			continue
		var k = world.paths.get(i)
		var had: int = world.footfall.get(i, 0)
		var v: int = had + int(world.trodden[i])
		if k != null and k != _f_worn:
			if k == _f_smooth:
				v = mini(_f_most, v)
				world.footfall[i] = v
				smoother = smoother or smoothness(had) != smoothness(v)
			continue   # (earth laid there since: it never wears)
		if _f_wears[world.map.cells[i]] == 0 or world.structure_at(p) != null:
			continue
		world.footfall[i] = v
		if k == null and v >= _f_at:
			set_kind(world, defs, p, _f_worn)
	world.trodden = later
	if smoother:
		world.paths_rev += 1   # (the map draws it again)


static func _read_wear(defs) -> void:
	var c: Dictionary = cfg(defs)
	_f_wears = c.wears
	_f_worn = c.worn
	_f_at = int(c.at)
	_f_smooth = c.smooth
	_f_marks = c.get("smooth_at", [])
	_f_most = int(c.get("smooth_most", 0))
	_f_defs = defs.get_instance_id()


static func smoothness(v: int) -> int:
	var n := 0
	for at in _f_marks:
		if v >= at:
			n += 1
	return n


## 1.6 (stone_path_worn): how worn a stone path's tile is: 0 as laid, up to the data's last mark (`smooths.at`).
static func worn_smooth(world, defs, i: int) -> int:
	if _f_defs != defs.get_instance_id():
		_read_wear(defs)
	return smoothness(int(world.footfall.get(i, 0))) if world.paths.get(i) == _f_smooth else 0


## 1.6: the going to and fro of a village out of the player's sight, on its stone paths (within it, every step
## counts by itself): each of its people a round of the ways a day, the ways by the middle walked most. A
## village's week is walked at once, on its own day of it (its ways may have to be found again: a seventh of the cost).
const ROUND_A_DAY := 4
const AWAY_EVERY := 7

static func _away_steps(world, defs) -> void:
	var today: int = Clock.day(world.time)
	var w: int = world.map.width
	var stone := []
	for n in world.map.places.size():
		if (n + today) % AWAY_EVERY != 0:
			continue
		var pid := String(world.map.places[n].id)
		var folk: Array = Places.roster(world).by_home.get(pid, [])
		if folk.is_empty() or (not world.skipping and folk.any(func(o): return int(o.tier) == 1)):
			continue
		if stone.is_empty():
			for i: int in world.paths:
				if world.paths[i] == _f_smooth:
					stone.append(Vector2i(i % w, i / w))
			if stone.is_empty():
				return
		var land: Rect2i = Places.area(world, pid).grow(16)
		if not stone.any(func(p): return land.has_point(p)):
			continue
		var net := network(world, defs, pid)   # (from the middle outward)
		var each: float = float(STEP * ROUND_A_DAY * AWAY_EVERY * folk.size())
		for k in net.size():
			var p: Vector2i = net[k]
			if world.paths.get(p.y * w + p.x) == _f_smooth:
				trod(world, defs, p, roundi(each * (1.0 - 0.95 * float(k) / float(net.size()))))


## The day's turn: footfall fades by the season's share (whole tenths, so a reloaded world goes
## on the same); worn tiles fallen below `fade_below` are grass again; counts under `floor` go.
## 1.6: slower by dug ground and working smelters (Imprint.scars), and stone keeps its wear longest.
static func day(world, defs) -> void:
	if _f_defs != defs.get_instance_id():
		_read_wear(defs)
	if not world.paths.is_empty() and _f_smooth != "":
		_away_steps(world, defs)
	settle(world, defs)
	if world.footfall.is_empty():
		return
	var c: Dictionary = cfg(defs)
	var keep: int = int(c.keep.get(Clock.season(world.time, defs.config.calendar), 1000))
	var fade: int = int(c.fade)
	var flo: int = int(c.floor)
	var worn: String = c.worn
	var smooth_keep: int = int(c.get("smooth_keep", keep))
	var Imprint = Lazy.l("res://sim/systems/imprint.gd")
	var scars: Dictionary = Imprint.scars(world, defs)
	var cs: int = Imprint.Land.cell_size(defs)
	var w: int = world.map.width
	var gone := []
	var grassed := []
	var rougher := false
	for i: int in world.footfall:
		var had: int = world.footfall[i]
		var k = world.paths.get(i)
		var kp := keep
		if k == _f_smooth and k != null:
			kp = smooth_keep
		elif not scars.is_empty():
			var sc = scars.get((i / w / cs) * Imprint.Land.STRIDE + (i % w) / cs)
			if sc != null:
				kp += roundi((1000 - keep) * Imprint.BROWN * float(sc))
		var v: int = (had * kp + 500) / 1000
		if v < flo:
			gone.append(i)
		else:
			world.footfall[i] = v
		if k == worn:
			if v < fade:
				grassed.append(i)
		elif kp == smooth_keep and k == _f_smooth and smoothness(v) != smoothness(had):
			rougher = true
	for i: int in gone:
		world.footfall.erase(i)
	for i: int in grassed:
		set_kind(world, defs, Vector2i(i % w, i / w), "")
	if rougher:
		world.paths_rev += 1


# --- the save form -------------------------------------------------------------------------

## {laid: {kind: [x, y, ...]}, foot: [x, y, tenths, ...]} in tile order, or {} with nothing.
static func save_form(world) -> Dictionary:
	if world.paths.is_empty() and world.footfall.is_empty() and world.trodden.is_empty() and world.path_plans.is_empty() and world.path_held.is_empty():
		return {}
	var w: int = world.map.width
	var laid := {}
	var keys: Array = world.paths.keys()
	keys.sort()
	for i: int in keys:
		var k := String(world.paths[i])
		if not laid.has(k):
			laid[k] = []
		laid[k].append(i % w)
		laid[k].append(i / w)
	var foot := []
	keys = world.footfall.keys()
	keys.sort()
	for i: int in keys:
		foot.append(i % w)
		foot.append(i / w)
		foot.append(int(world.footfall[i]))
	var sorted_laid := {}
	var kinds: Array = laid.keys()
	kinds.sort()
	for k in kinds:
		sorted_laid[k] = laid[k]
	var out := {"laid": sorted_laid, "foot": foot}
	if not world.trodden.is_empty():   # 1.6.2: the day's steps so far, left out with none
		var today := []
		keys = world.trodden.keys()
		keys.sort()
		for i: int in keys:
			today.append_array([i % w, i / w, int(world.trodden[i])])
		out["today"] = today
	if not world.path_plans.is_empty():   # 0.93: {kind: [x, y, ...]}, left out with none (older worlds have none)
		var plan := {}
		keys = world.path_plans.keys()
		keys.sort()
		for i: int in keys:
			var k := String(world.path_plans[i])
			if not plan.has(k):
				plan[k] = []
			plan[k].append(i % w)
			plan[k].append(i / w)
		var sorted_plan := {}
		var pk: Array = plan.keys()
		pk.sort()
		for k in pk:
			sorted_plan[k] = plan[k]
		out["plan"] = sorted_plan
	if not world.path_held.is_empty():   # 0.93: [x, y, kind, clearing, laying, ...], left out with none
		var held := []
		keys = world.path_held.keys()
		keys.sort()
		for i: int in keys:
			var h: Array = world.path_held[i]
			held.append_array([i % w, i / w, String(h[0]), int(h[1]), int(h[2])])
		out["held"] = held
	return out


static func load_form(world, defs, d, problems: Array) -> void:
	world.paths = {}
	world.footfall = {}
	world.trodden = {}
	world.path_plans = {}
	world.path_held = {}
	if not d is Dictionary or d.is_empty():
		return
	var laid: Dictionary = d.get("laid", {})
	var kinds: Array = laid.keys()
	kinds.sort()
	for k in kinds:
		var kind: String = defs.resolve("paths", String(k))
		if kind == "":
			problems.append("a %s no longer exists in the data" % k)
			continue
		var xs: Array = laid[k]
		for j in range(0, xs.size() - 1, 2):
			var p := Vector2i(int(xs[j]), int(xs[j + 1]))
			if world.map.in_bounds(p):
				set_kind(world, defs, p, kind)
	for part in [["foot", world.footfall], ["today", world.trodden]]:
		var foot = d.get(part[0], [])
		if foot is Array:
			for j in range(0, foot.size() - 2, 3):
				var p := Vector2i(int(foot[j]), int(foot[j + 1]))
				if world.map.in_bounds(p):
					part[1][p.y * world.map.width + p.x] = int(foot[j + 2])
	var plan = d.get("plan", {})   # 0.93
	if plan is Dictionary:
		var pk: Array = plan.keys()
		pk.sort()
		for k in pk:
			var kind: String = defs.resolve("paths", String(k))
			if kind == "" or not plan[k] is Array:
				continue
			var xs: Array = plan[k]
			for j in range(0, xs.size() - 1, 2):
				var p := Vector2i(int(xs[j]), int(xs[j + 1]))
				if world.map.in_bounds(p):
					world.path_plans[p.y * world.map.width + p.x] = kind
	var held = d.get("held", [])   # 0.93
	if held is Array:
		for j in range(0, held.size() - 4, 5):
			var p := Vector2i(int(held[j]), int(held[j + 1]))
			var kind: String = defs.resolve("paths", String(held[j + 2]))
			if kind != "" and world.map.in_bounds(p):
				world.path_held[p.y * world.map.width + p.x] = [kind, int(held[j + 3]), int(held[j + 4])]


## 0.57 (playtest: "some existing paths will need fixing because they look like they sit on top of
## trees"): on load, every laid path standing on woods, stumps or a thicket has the ground under it
## cleared to what the clearing leaves (grass: `Work.work_out`, kept in the homestead entity's
## `ai.worked` like any grubbed ground), as laying it now would have had it cleared first; a trodden
## path there (woods no longer wear) goes, and its footfall. Nothing to do once done, so it is not
## stamped: a world with no such tiles loads as before. Returns how many tiles it saw to.
static func clear_under(world, defs) -> int:
	if world.paths.is_empty():
		return 0
	var c: Dictionary = cfg(defs)
	var w: int = world.map.width
	var keys: Array = world.paths.keys()
	keys.sort()
	var n := 0
	for i: int in keys:
		var p := Vector2i(i % w, i / w)
		if not wooded(world, p):
			continue
		var kind := String(world.paths[i])
		if kind == String(c.worn) or not defs.get_def("paths", kind).has("lay"):
			set_kind(world, defs, p, "")
			world.footfall.erase(i)
			n += 1
			continue
		var stages := clearing(world, defs, p)
		var to := String(defs.get_def("processes", String(stages[-1])).clears_to) if not stages.is_empty() else "grass"
		Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, to)
		n += 1
	if n > 0:
		world.paths_rev += 1
	return n


# --- villagers: the paths between the buildings of home ----------------------------------

## The tiles a home's earth paths would run on, hub outward: from the middle of its area to the
## free side of each building of home (in_area's list: not graves, piles, nests, bridges,
## lamps), routed over the ground alone (an AStarGrid2D of the area's box, terrain costs, no
## paths: so the network is the buildings' and the land's, the same in a world reloaded), and
## only tiles a path would make quicker, with no building on them. Kept while in_area's list
## and the map's ground and bridges are those it was made from.
## 0.95: the paths a made map lays (its meta's `forest_paths`: a woods village's lanes), at founding.
static func lay_map(world, defs) -> void:
	var tiles: Array = world.map_meta().get("forest_paths", [])
	if tiles.is_empty() or not defs.has("paths", "forest_path"):
		return
	var w: int = world.map.width
	for i in tiles:
		set_kind(world, defs, Vector2i(int(i) % w, int(i) / w), "forest_path")


static func network(world, defs, place_id: String) -> Array:
	var area: Rect2i = Places.area(world, place_id)
	if area.size == Vector2i.ZERO or Places.is_group_home(place_id):
		return []
	var here: Array = _joined(world, area)
	var mkey: String = world.map.ground_key()
	var memo = _nets.get(place_id)
	if memo != null and is_same(memo[0], here) and int(memo[1]) == world.get_instance_id() and String(memo[2]) == mkey:
		return memo[3]
	var c: Dictionary = cfg(defs)
	var tiles := []
	if c.chore != "":
		var sig := _targets(defs, here)
		sig.append(chore_for(world, defs, place_id))   # 0.95: a village that comes to lay forest paths routes again
		var sings := village_sings(world, defs, place_id)
		sig.append(sings)   # 0.96: and one that gains or loses its last oaksinger
		var kinds := {}
		if memo != null and int(memo[1]) == world.get_instance_id() and String(memo[2]) == mkey and memo.size() > 5 and memo[4] == sig:
			tiles = memo[3]   # the same buildings: the same network
			kinds = memo[5]
		else:
			tiles = _route_network(world, defs, area, here, kinds, chore_for(world, defs, place_id), sings)
		_nets[place_id] = [here, world.get_instance_id(), mkey, tiles, sig, kinds]
	else:
		_nets[place_id] = [here, world.get_instance_id(), mkey, tiles, [], {}]
	return tiles


## The kind a tile of a home's network is to be (`network`'s, so asked after it): stone on the way
## to a stone building (`STONE_KIND`), else the chore's earth.
## `plain`: chore_for's answer when the caller has it already (0.99.1: a scan of the network asks it once).
static func want_kind(world, defs, place_id: String, p: Vector2i, plain = null) -> String:
	var memo = _nets.get(place_id)
	if memo != null and memo.size() >= 6:
		var k = memo[5].get(p)
		if k != null:
			return String(k)
	return String(plain) if plain != null else chore_for(world, defs, place_id)


## 0.95 (the designer: "at least one fitting village kind lays forest paths instead of earth paths:
## hunters for sure, and wise folk"): the kind a home's villagers lay where nothing better is wanted:
## the kind kept to its village's look (`looks` in data/paths: a forest path for a village of the
## woods), else the plain chore's earth. The look is its mapgen kind's (Rings.kind_of; Siting.look);
## a village with no kind (a map from before kinds were kept) by its ways: its strongest theme's kind
## (Siting.THEME_KIND, hunting the hunters' and magic the wise folk's) once that theme stands at
## WOODS_WAYS or more. Ties and cost: the village kinds and their ways (Bent), the paths layer; a dict
## read and Bent's memo a call. Nothing saved: worked out again from what is.
const WOODS_WAYS := 0.5

static func chore_for(world, defs, place_id: String) -> String:
	var c: Dictionary = cfg(defs)
	if c.get("by_look", NO).is_empty() or place_id == "" or Places.is_group_home(place_id):
		return String(c.chore)
	return String(c.by_look.get(look_of(world, defs, place_id), c.chore))


static func look_of(world, defs, place_id: String) -> String:
	var Siting = Lazy.l("res://sim/systems/siting.gd")
	var kind: String = Lazy.l("res://sim/systems/rings.gd").kind_of(world, place_id)
	if kind == "":
		var best := ""
		var top := WOODS_WAYS
		var st: Dictionary = Lazy.l("res://sim/systems/bent.gd").strengths(world, defs, place_id)
		for th in st:
			if float(st[th]) >= top and Siting.THEME_KIND.has(th):
				top = float(st[th])
				best = String(Siting.THEME_KIND[th])
		kind = best
	if kind == "":
		return ""
	return Siting.look(Siting.kind(defs, kind))


## 0.53.1 (playtest: "villagers can join up their fields and outlying buildings"): what a home's
## network joins: in_area's list (the area and its outskirts) and what stands a little further
## out (within NET_GROW, the box it is routed in) in no other place. Kept with in_area's list.
static var _joined_memo := {}

static func _joined(world, area: Rect2i) -> Array:
	var here: Array = Places.in_area(world, area)
	var key := [world.get_instance_id(), area]
	var m = _joined_memo.get(key)
	if m != null and is_same(m[0], here):
		return m[1]
	var out: Array = here.duplicate()
	var seen := {}
	for st in here:
		seen[st] = true
	var box: Rect2i = area.grow(NET_GROW)
	for st in world.structures:
		if seen.has(st):
			continue
		var at := Vector2i(int(st.pos[0]), int(st.pos[1]))
		if box.has_point(at) and world.map.place_at(at).is_empty():
			out.append(st)
	_joined_memo[key] = [here, out]
	return out


## 0.53.1 (playtest: "villagers should lay stone paths if one of the points they're joining up is a
## stone building - well, forge, stone hut, etc. that way we won't get stone paths in the
## hunter-bent villages"): a building whose greatest input is stone.
static func stone_built(defs, type: String) -> bool:
	var ins: Array = defs.get_def("structures", type).get("build", NO).get("inputs", [])
	var stone := 0
	var other := 0
	for inp in ins:
		if String(inp.item) == "stone":
			stone = int(inp.qty)
		else:
			other = maxi(other, int(inp.qty))
	return stone > 0 and stone > other


## 0.87 (playtest: "Don't count root cellars as stone buildings when villagers are deciding where to
## build stone paths. Same with standing stones."): a stone building whose way is paved: built of
## stone and not in the stone kind's `not_to` (a root cellar, standing stones, a god's sticks or
## shrine, a wall, a headstone: stone that isn't a building). Ties and cost: the household's stone
## (needs and intents: the paving chore) goes to the ways people walk; one dict read a target, the
## list read once with the paths config.
static func paves_to(defs, type: String) -> bool:
	return stone_built(defs, type) and not cfg(defs).get("not_to", {}).has(type)


## [[x, y, w, h, stone], ...] of the buildings a network joins, in `_joined`'s order (stone: 1
## for a stone building, whose way is paved).
static func _targets(defs, here: Array) -> Array:
	var out := []
	for s in here:
		var d: Dictionary = defs.get_def("structures", s.type)
		if not d.has("build") or bool(d.get("grave", false)) or bool(d.get("loose", false)) or bool(d.get("nest", false)) \
				or d.has("bridge") or bool(d.get("lamp", false)) or d.has("grows"):   # (0.54: nor a young planting)
			continue
		out.append([int(s.pos[0]), int(s.pos[1]), int(d.footprint[0]), int(d.footprint[1]), 1 if paves_to(defs, String(s.type)) else 0])
	return out


static func _route_network(world, defs, area: Rect2i, here: Array, kinds: Dictionary, earth: String, sings := false) -> Array:
	var c: Dictionary = cfg(defs)
	var stone := String(c.get("stone", ""))
	var m = world.map
	var box: Rect2i = area.grow(NET_GROW).intersection(Rect2i(0, 0, m.width, m.height))
	var g := AStarGrid2D.new()
	g.region = box
	# 0.98 (path_edges; the designer: "villager paths join diagonals edge-on (stone and earth, no
	# corner-only diagonals)"): the network is routed four ways, as everyone has walked since
	# 0.91.1, so each step of a way shares an edge with the last and every laid stretch is
	# 4-connected (a diagonal step left two tiles touching at a corner only). Paths laid before
	# stay as they are. Ties and cost: the same router, cheaper (four neighbours, not eight).
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	g.update()
	var walk: Array = m.walkable_by_terrain()
	var tc: Array = m.cost_by_terrain()
	var bridged := {}
	for b in m.bridged():
		bridged[b[0]] = float(b[1])
	var cells: PackedByteArray = m.cells
	var mw: int = m.width
	for y in range(box.position.y, box.end.y):   # a run of one terrain at a time (as Pathing.grid)
		var row := y * mw
		var x: int = box.position.x
		while x < box.end.x:
			var t: int = cells[row + x]
			var x0 := x
			x += 1
			while x < box.end.x and cells[row + x] == t:
				x += 1
			if not walk[t]:
				g.fill_solid_region(Rect2i(x0, y, x - x0, 1), true)
			elif float(tc[t]) != 1.0:
				g.fill_weight_scale_region(Rect2i(x0, y, x - x0, 1), float(tc[t]))
	for i: int in m.edge_costs():   # 1.3 (pit_slow): a pit's edge
		var ep := Vector2i(i % mw, i / mw)
		if box.has_point(ep):
			g.set_point_weight_scale(ep, float(m.edge_costs()[i]))
	for bp: Vector2i in bridged:
		if box.has_point(bp) and not walk[cells[bp.y * mw + bp.x]]:
			g.set_point_solid(bp, false)
			g.set_point_weight_scale(bp, bridged[bp])
	for st in world.structures:   # 0.94: a wall (a guard village's ring) is gone round, by its gate
		var sd: Dictionary = defs.get_def("structures", String(st.type))
		if float(sd.get("cover", 0.0)) > 0.0:
			var wr := Rect2i(int(st.pos[0]), int(st.pos[1]), int(sd.footprint[0]), int(sd.footprint[1])).intersection(box)
			if wr.has_area():
				g.fill_solid_region(wr, true)
	var hub := _hub(world, box, area)
	if hub.x < 0:
		return []
	var out := []
	var targets := _targets(defs, here)
	for pass_stone in [1, 0]:   # the paved ways first: a tile on both is stone
		for r in targets:
			if int(r[4]) != pass_stone:
				continue
			var kind := stone if pass_stone == 1 and stone != "" else earth
			var cost: float = float(defs.get_def("paths", kind).move_cost)
			var rect := Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
			var front := Places.free_beside(world, rect, hub)
			if front.x < 0 or not box.has_point(front) or front == hub:
				continue
			var route: Array = g.get_id_path(hub, front)
			for p: Vector2i in route:
				if kinds.has(p):
					continue
				if (ground_ok(world, p) or (sings and kind == earth and _singable(world, p))) and world.structure_at(p) == null and ground_cost(world, p) > cost:   # (0.96: a singing village's forest way goes through the woods)
					kinds[p] = kind
					out.append(p)
					if out.size() >= NET_MOST:
						return out
	return out


## The middle of a home's area, or the nearest tile to it a path could start from.
static func _hub(world, box: Rect2i, area: Rect2i) -> Vector2i:
	var mid := area.get_center()
	for r in 8:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := mid + Vector2i(dx, dy)
				if box.has_point(p) and world.map.ground_walkable(p) and world.structure_at(p) == null:
					return p
	return Vector2i(-1, -1)


## The `skip`th tile of a home's network still to lay (the first, unless housemates are at the
## ones before), or (-1, -1). Kept while the paths are as they were.
static func next_tile(world, defs, place_id: String, skip := 0, e = null) -> Vector2i:
	var net := network(world, defs, place_id)
	if net.is_empty():
		return Vector2i(-1, -1)
	var c: Dictionary = cfg(defs)
	var memo = _next.get(place_id)
	var first := 0
	if memo != null and int(memo[0]) == world.get_instance_id() and int(memo[1]) == world.paths_rev and is_same(memo[2], net):
		first = int(memo[3])
	else:
		var plain0 := chore_for(world, defs, place_id)   # (0.99.1: once, not a tile at a time)
		while first < net.size() and rank(defs, at(world, net[first])) >= rank(defs, want_kind(world, defs, place_id, net[first], plain0)):
			first += 1
		_next[place_id] = [world.get_instance_id(), world.paths_rev, net, first]
	# 0.99.1 (the phone at Hearthfold: a laid network was walked tile by tile on every villager's
	# think, ~1.5 ms on a Pi): the tiles still to lay, and their kinds, kept while the paths, the
	# ground, home's plain kind, and what home can pay for are as they were. What each tile would be
	# depends on nothing else (`todo_kind`), so the answer is the same.
	var pay := {"": chore_for(world, defs, place_id)}   # (what home can pay for, asked once a look; and home's plain kind, `todo_kind`)
	var nmemo = _nets.get(place_id)
	var want_kinds: Dictionary = nmemo[5] if nmemo != null and nmemo.size() >= 6 else NO
	var paykey := []
	for k in _kinds_of(want_kinds):
		if k != pay[""]:
			pay[k] = _home_can_pay(world, defs, place_id, k)
			paykey.append([k, pay[k]])
	var key := [world.get_instance_id(), world.paths_rev, world.map.ground_key(), pay[""], paykey, first]
	var tm = _todo.get(place_id)
	var todo: Array
	if tm != null and tm[0] == key and is_same(tm[1], net):
		todo = tm[2]
	else:
		todo = []
		for j in range(first, net.size()):
			var k := todo_kind(world, defs, place_id, net[j], pay)
			if k != "":
				todo.append([j, k])
		_todo[place_id] = [key, net, todo]
	var left := skip
	for jk in todo:
		var q: Vector2i = net[int(jk[0])]
		if not world.plans.is_empty() and Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, q) != null:
			continue   # 1.5: ground marked out for a field or a building: the way goes round it once it stands
		if not wooded(world, q) or sings_way(world, defs, e, String(jk[1]), q):   # (0.96: woods only for an oaksinger: a singing village's way, `_route_network`)
			if left <= 0:
				return q
			left -= 1
	return Vector2i(-1, -1)


static var _todo := {}   # 0.99.1: place id -> [key, network, [[index, kind], ...]] (next_tile)

## The kinds a network's tiles are wanted as, other than the plain one (stone on the way to a stone
## building): a few, in a fixed order.
static var _kinds_memo := [null, []]

static func _kinds_of(want_kinds: Dictionary) -> Array:
	if is_same(_kinds_memo[0], want_kinds):
		return _kinds_memo[1]
	var out := []
	for p in want_kinds:
		var k := String(want_kinds[p])
		if not out.has(k):
			out.append(k)
	out.sort()
	_kinds_memo = [want_kinds, out]
	return out


## What a home would lay on `p` of its network now: its kind (stone on the way to a stone
## building, while home's stores have the stone; else earth, if earth would make it quicker), or
## "" when it is as good as that already.
## 0.99.1 (the phone at Hearthfold: every villager's think walked the ~200 laid tiles of its network,
## working out the village's plain kind twice a tile, ~6 ms on a Pi, ~40 on the phone): `pay` keeps
## the plain kind for the scan ("" key), as it keeps what home can pay for. The same answer.
static func todo_kind(world, defs, place_id: String, p: Vector2i, pay := {}) -> String:
	if not pay.has(""):
		pay[""] = chore_for(world, defs, place_id)
	var plain: String = pay[""]
	var kind := want_kind(world, defs, place_id, p, plain)
	if kind != plain and not pay.has(kind):
		pay[kind] = _home_can_pay(world, defs, place_id, kind)
	if kind != plain and not bool(pay[kind]):
		kind = plain
		if ground_cost(world, p) <= float(defs.get_def("paths", kind).move_cost):
			return ""
	return kind if rank(defs, at(world, p)) < rank(defs, kind) else ""


static func _home_can_pay(world, defs, place_id: String, kind: String) -> bool:
	var stores: Array = Places._store_list(world, defs, Places.area(world, place_id))
	for inp in defs.get_def("paths", kind).lay.inputs:
		var have := 0
		for st in stores:
			have += Inventory.count(st.storage, inp.item)
		if have < int(inp.qty):
			return false
	return true


## The bubble's option (AI.choose): a tile of home's network to lay, by day, for a villager with
## a village home. {} when there is none.
static func chore(world, defs, e) -> Dictionary:
	if e.id == world.pc or e.in_break or e.pos == null:
		return NO
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return NO
	if not world.path_plans.is_empty():   # 0.93: the player's plans first
		var planning := 0
		for o in Places.members(world, home):
			if o != e and o.alive and String(o.ai.get("goal", "")) == "lay_paths":   # (housemates at it take the tiles before)
				planning += 1
		var pp := next_plan(world, defs, e, home, planning)
		if pp.x >= 0:
			return {"name": "lay_paths", "at": [pp.x, pp.y], "kind": String(world.path_plans[index(world, pp)]), "plan": 1, "score": PLAN_SCORE - DIVIDE * planning}
	var p := next_tile(world, defs, home, 0, e)
	if p.x < 0:
		return NO   # (the usual answer, from the memo: home's paths are laid, or it has none)
	var at_it: int = 0
	for o in Places.members(world, home):   # housemates at it take the tiles before: the next one free
		if o != e and o.alive and String(o.ai.get("goal", "")) == "lay_paths":
			at_it += 1
	if at_it > 0:
		p = next_tile(world, defs, home, at_it, e)
		if p.x < 0:
			return NO
	return {"name": "lay_paths", "at": [p.x, p.y], "kind": todo_kind(world, defs, home, p), "score": PATH_SCORE + keen(world, defs, home) - DIVIDE * at_it}


## 0.93: how much keener than most a home is to lay its paths: its farming theme (Bent).
static func keen(world, defs, home: String) -> float:
	if home == "" or Places.is_group_home(home):
		return 0.0
	return FARM_KEEN * float(Lazy.l("res://sim/systems/bent.gd").strength(world, defs, home, "farming"))


## The bubble's arm (AI.act): to the tile, then the quarter hour's work.
static func act(world, defs, e, goal: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var p := Vector2i(int(goal.at[0]), int(goal.at[1]))
	var kind: String = String(goal.get("kind", cfg(defs).chore))
	var plan: bool = goal.has("plan")   # 0.93: a planned tile, cleared first if wooded
	if kind == "" or (lay_refusal(world, defs, e, kind, p, false) != "" and not (plan and not _clearable(world, defs, kind, p).is_empty())):
		AI._idle(world, defs, e)
		return
	if e.pos != p:
		if not AI._walk(world, defs, e, p):
			AI._idle(world, defs, e)
		return
	var cmd := {"type": "lay_path", "path": kind}
	if plan:
		cmd["plan"] = true
	AI._do(world, defs, e, cmd)


## The hourly tier (Tiers.step): an hour of it, HOUR_TILES tiles of home's network laid.
static func hour_away(world, defs, e) -> void:
	_lay_some(world, defs, e, HOUR_TILES)


## The day step and tier 3 (Chronicle._member_work): with `hours` to spare, up to DAY_TILES
## tiles of home's network (0.54.1: and up to SETTLED_TILES more as settled as the household is).
## The hours used; -1 when home has nothing left to lay.
static func member_day(world, defs, e, hours: float) -> float:
	var kind: String = chore_for(world, defs, Places.home_id(world, e))
	if kind == "":
		return -1.0
	var per: float = float(defs.get_def("paths", kind).lay.labour_minutes) / 60.0
	var n := mini(DAY_TILES + roundi(SETTLED_TILES * settled(world, defs, e)) + roundi(keen(world, defs, Places.home_id(world, e)) / FARM_KEEN * FARM_TILES), int(floor(hours / per)))
	if n <= 0:
		return 0.0
	var done := _lay_some(world, defs, e, n)
	return -1.0 if done == 0 else per * done


## 0.54.1 (playtest: "a settled village joins itself up within a season or two"): how settled and
## provided `e`'s household is, 0..1: 1 less the most pressing of its provision wants (Priorities'
## food, fuel and water laid by, and a bed for everyone: SETTLED_BY), so a well-provided home lays
## a little more of its paths a day. 0 for no village home.
const SETTLED_BY := ["food", "fuel", "water", "beds"]

static func settled(world, defs, e) -> float:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return 0.0
	var most := 0.0
	var wants: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
	for k in SETTLED_BY:
		if wants.has(k):
			most = maxf(most, float(wants[k].get("u", 0.0)))
	return clampf(1.0 - most, 0.0, 1.0)


static func _lay_some(world, defs, e, n: int) -> int:
	var home := Places.home_id(world, e)
	var kind: String = chore_for(world, defs, home)
	if kind == "" or home == "" or Places.is_group_home(home):
		return 0
	var done := 0
	while done < n:
		var pp := next_plan(world, defs, e, home)   # 0.93: the player's plans first (the woods cleared on the way)
		if pp.x >= 0:
			var pk := String(world.path_plans[index(world, pp)])
			var st := _clearable(world, defs, pk, pp)
			if sings_way(world, defs, e, pk, pp) and song_refusal(world, defs, e, pk) != "":
				break   # 0.97: too worn to sing today
			if sings_way(world, defs, e, pk, pp):   # 0.96: an oaksinger sings the trees aside (twice the labour)
				sing_aside(world, defs, e, pp, pk)
				done += 1
			elif not st.is_empty():
				_clear(world, defs, e, st, pp)
			_pay_from_home(world, defs, e, pk, defs.get_def("paths", pk).lay.inputs)
			set_kind(world, defs, pp, pk)
			_credit(world, defs, e, pk)
			done += 1
			continue
		var p := next_tile(world, defs, home, 0, e)
		if p.x < 0:
			break
		var k := todo_kind(world, defs, home, p)
		if k == "":
			break
		if wooded(world, p):   # 0.96: a singing village's way through the woods (next_tile gave it to a singer)
			if song_refusal(world, defs, e, k) != "":
				break   # 0.97: too worn to sing today
			sing_aside(world, defs, e, p, k)
			done += 1
		_pay_from_home(world, defs, e, k, defs.get_def("paths", k).lay.inputs)
		set_kind(world, defs, p, k)
		_credit(world, defs, e, k)
		done += 1
	return done


## A villager's tile is paid for from home's stores (what they'd fetch: the household's stone),
## through the ledger. What's still owed after the pack and any shelf beside them.
static func _pay_from_home(world, defs, e, _kind: String, owed: Array) -> void:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return
	for inp in owed:
		var want: int = int(inp.qty)
		for st in Places._store_list(world, defs, Places.area(world, home)):
			if want <= 0:
				break
			var got: int = int(Inventory.take(st.storage, inp.item, want).qty)
			want -= got
			world.ledger_change(inp.item, -got)


static func _a(words: String) -> String:
	return ("an " if words.substr(0, 1) in ["a", "e", "i", "o", "u"] else "a ") + words


# --- 0.88: roads tie to needs ------------------------------------------------------------------------

## 0.88 (mood, pets, roads: "today roads only change walking speed"): what a village's paths are worth
## to it, once a game day for every map place (Culture.day keeps the answer on the place's `cw` as
## `pv` and `rj`, whole numbers): {place id: [paved, joined]}.
##  - paved, 0..100: the laid paths about home (its area grown by NET_GROW, the box its network is
##    routed in), a stone tile PAVED_STONE and an earth one 1, against PAVED_FULL. A trodden path is
##    no road and counts nothing. Comfort's `paths` (systems/comfort.gd) and the draw's roads part read it.
##  - joined, 0/1: a road runs from its ground to another village's: four ways over the map's roads
##    (path and village ground, fords, bridges) and laid paths. The made maps join every village they
##    lay by road; a village founded off the road earns it by laying the way.
## Ties and cost: the paths layer (`World.paths`) and the map's ground; one pass over the laid tiles a
## day; the joining is a walk over the road tiles, kept while the laid tiles, the ground and the places'
## areas are as they were (most days, nothing to do). Nothing saved here, no draw on world.rng.
const PAVED_STONE := 2
const PAVED_FULL := 40
const ROAD_TERRAIN := ["path", "village_ground", "ford"]
static var _joined_key := []
static var _joined_by := {}

static func roads(world, defs) -> Dictionary:
	var out := {}
	var places: Array = world.map.places
	if places.is_empty():
		return out
	var boxes := []
	var pts := []
	for pl in places:
		boxes.append(Rect2i(pl.area).grow(NET_GROW))
		pts.append(0)
	var w: int = world.map.width
	var laid_sum := 0
	var laid_n := 0
	var stone_rank := 2
	var worn := String(cfg(defs).worn)
	for i: int in world.paths:
		var kind: String = world.paths[i]
		if kind == worn:
			continue
		var r := rank(defs, kind)
		if r < 1:
			continue
		laid_n += 1
		laid_sum = (laid_sum * 31 + i) % 1000000007
		var p := Vector2i(i % w, i / w)
		for k in boxes.size():
			if boxes[k].has_point(p):
				pts[k] += PAVED_STONE if r >= stone_rank else 1
	var key := [world.get_instance_id(), world.map.ground_key(), laid_n, laid_sum, places.map(func(pl): return Rect2i(pl.area))]
	if key != _joined_key:
		_joined_key = key
		_joined_by = _join(world, defs)
	for k in places.size():
		var pid := String(places[k].id)
		out[pid] = [mini(100, roundi(100.0 * float(pts[k]) / float(PAVED_FULL))), 1 if _joined_by.has(pid) else 0]
	return out


## How well paved the ground about one place is, 0..100, as `roads` has it.
static func paved_about(world, defs, area: Rect2i) -> int:
	var box := area.grow(NET_GROW).intersection(Rect2i(0, 0, world.map.width, world.map.height))
	var worn := String(cfg(defs).worn)
	var pts := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var kind = world.paths.get(y * int(world.map.width) + x)
			if kind != null and String(kind) != worn:
				var r := rank(defs, String(kind))
				if r >= 1:
					pts += PAVED_STONE if r >= 2 else 1
	return mini(100, roundi(100.0 * float(pts) / float(PAVED_FULL)))


## The places a road joins to another place: {place id: true}. A walk from every place's ground at
## once over road tiles; where two places' walks meet, both are joined.
static func _join(world, defs) -> Dictionary:
	var map = world.map
	var w: int = map.width
	var road := PackedByteArray()
	road.resize(map.terrain_ids.size())
	for t in ROAD_TERRAIN:
		var ti: int = map.terrain_ids.find(t)
		if ti >= 0:
			road[ti] = 1
	var owner := {}   # tile index -> index of the place whose walk reached it
	var queue := []
	var places: Array = map.places
	for k in places.size():
		var a: Rect2i = places[k].area
		for y in range(maxi(0, a.position.y), mini(map.height, a.end.y)):
			for x in range(maxi(0, a.position.x), mini(w, a.end.x)):
				var i := y * w + x
				if not owner.has(i):
					owner[i] = k
					queue.append(i)
	var joined := {}
	var head := 0
	var steps := [1, -1, w, -w]
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		var k: int = owner[i]
		var x := i % w
		for s in steps:
			var j: int = i + s
			if j < 0 or j >= w * map.height or (s == 1 and x == w - 1) or (s == -1 and x == 0):
				continue
			var o = owner.get(j)
			if o != null:
				if int(o) != k:
					joined[int(o)] = true
					joined[k] = true
				continue
			var lay = world.paths.get(j)
			if road[map.cells[j]] == 1 or (lay != null and rank(defs, String(lay)) >= 1) or (not map._over.is_empty() and map._over.has(j)):
				owner[j] = k
				queue.append(j)
	var out := {}
	for k in joined:
		out[String(places[int(k)].id)] = true
	return out


# --- 0.96: an oaksinger's forest path -----------------------------------------------------------------
# The designer: "Oaksingers can create forest paths without felling the trees (and incurring covenant
# penalties) but they get no wood from it". Someone who knows Oaksinging (any level) laying a path that
# keeps the woods' look (`looks` in data/paths: the forest path) on wooded ground (woods, stumps, a
# thicket) sings the trees aside instead of clearing them: no felling or grubbing process, no axe, no
# timber or roots, and no covenant act (Covenant.on_work is never called: it isn't Work); the tile
# becomes forest floor (Work.work_out: saved as worked ground) with the path on it. The song takes
# SONG_MULT x the path's own labour on top (a forest path's 15 minutes: 30 more, 45 in all) and
# grows Oaksinging by that time. The same for the player (laid here, as you walk, or planned) and for
# villagers: an oaksinger lays a planned forest path through the woods by singing, and a village that
# lays forest paths with an oaksinger living there (`village_sings`) routes its own network through the
# woods too (`_route_network`), whose wooded tiles only its singers take (`next_tile`). Ties and cost:
# Oaksinging's `knows`, Work.work_out, the paths' laying in every tier; a member scan when a woods
# village's network is asked for, nothing a tick.
# 0.97 (the designer: sung paths "draw rest and wear the land"): each tile sung aside costs the singer
# the path's `sung.rest` (data: the forest path's 3), more on strained land, and strains the land of
# where it is sung as a song of that price does, both through Oaksong.paid (the stump song's and the
# sung works' own path: Strain.on_song, the anti-magic guard). Too worn (rest would reach its weak
# stage: Oaksong.refusal) and the song is refused: laid here it says why, laying as you walk stops
# (it never fells instead), and a villager stops laying for the day. NPC and player alike.
const SONG_MULT := 2.0


## Why `e` can't sing a tile of `kind` aside now ("" if they can): too worn (0.97).
static func song_refusal(world, defs, e, kind: String) -> String:
	return Lazy.l("res://sim/systems/oaksong.gd").refusal(world, defs, e, defs.get_def("paths", kind))


## Whether `e` would sing the trees at `p` aside for a path of `kind` (see above).
static func sings_way(world, defs, e, kind: String, p: Vector2i) -> bool:
	if e == null or not Lazy.l("res://sim/systems/oaksong.gd").knows(e) or not defs.has("paths", kind) or not defs.get_def("paths", kind).has("looks"):
		return false
	return _singable(world, p)


static func _singable(world, p: Vector2i) -> bool:
	return wooded(world, p) and world.map.ground_walkable(p) and not world.map.has_tag(p, "water")


## Seconds the song takes `e` before the laying of a tile of `kind`.
static func song_seconds(defs, e, kind: String) -> int:
	return roundi(labour_seconds(defs, e, kind) * SONG_MULT)


## The trees at `p` sung aside: no wood, no felling, the felling's marks gone, the tile forest floor.
## A young planting (a structure that `grows`: a sapling, a sung stump's young tree) at `p`, else null.
static func _planting_at(world, defs, p: Vector2i):
	var st = world.structure_at(p)
	if st != null and defs.get_def("structures", String(st.type)).has("grows"):
		return st
	return null


static func sing_aside(world, defs, e, p: Vector2i, kind := "forest_path") -> void:
	var Oaksong = Lazy.l("res://sim/systems/oaksong.gd")
	for pid in Oaksong.FELLING:
		if world.depleted.has(pid):
			world.depleted[pid].erase(p)
	Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, Oaksong.FLOOR if defs.has("terrain", Oaksong.FLOOR) else "grass")
	if e != null:
		var lay: Dictionary = defs.get_def("paths", kind).get("lay", NO)
		Lazy.l("res://sim/systems/work.gd").grow_skill(defs, e, Oaksong.SKILL, float(lay.get("labour_minutes", 15)) * SONG_MULT / 60.0)
		Oaksong.paid(world, defs, e, defs.get_def("paths", kind))   # 0.97: the song's rest, and the land's strain


## Whether a village that lays a woods-look path has someone living there who knows Oaksinging.
static func village_sings(world, defs, place_id: String) -> bool:
	if place_id == "" or Places.is_group_home(place_id):
		return false
	var kind := chore_for(world, defs, place_id)
	if kind == "" or not defs.get_def("paths", kind).has("looks"):
		return false
	var Oaksong = Lazy.l("res://sim/systems/oaksong.gd")
	for m in Places.members(world, place_id):
		if m.alive and m.kind == "person" and Oaksong.knows(m):
			return true
	return false
