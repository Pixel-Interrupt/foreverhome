extends RefCounted
## Raising a building to its better kind, in place (0.46; playtest: "Need to be able to upgrade
## buildings, e.g. hut to stone house. So the homestead evolves").
##
## A structure kind may name its better kind in the data (`upgrades_to`: a hut -> a stone house,
## a lean-to -> a hut, a storehouse or granary -> its stone one, a grave marker -> a headstone,
## 0.72: a watchtower -> the stone watchtower;
## defs.gd holds that the better kind covers the same ground, keeps as many kinds of thing of
## the same sort, and beds as many). An upgrade is a plan laid over the standing building
## (`on`: its id; `from`: what it was), on the same top-left tile, with the better kind's
## footprint (a lean-to's 2x2 grows to a hut's 3x3: the ground beside it must be clear; 0.94: a god's
## shrine grown to a temple is centred on the old one instead, `spot`):
##  - it takes the better kind's materials less what the old one gives back (`BACK`, half: what
##    taking it down would give), and its labour less half the old one's (at least MIN_SHARE of
##    the new one's): a hut to a stone house is 30 stone and 2 poles and 60 hours, not 90;
##  - its plan must be known, as building it fresh would want (Plans.place_refusal), and it is
##    for the household's own buildings (not another village's, nor where someone of another
##    home sleeps);
##  - while it is built the old building stands and works: beds, store, hearth, all as before
##    (it is a plan like any other: delivered to, worked on by anyone, helped by the household);
##  - finished (`finish`), the same structure becomes the better kind: the same id, so every
##    reference to it holds (the beds of those who sleep in it, a grave's `of`, a body's
##    `ai.grave`, the hospitality settings, kept goods, Keep's spell...), its store and its fuel
##    carried over; `raised` notes when. A pile left on new ground goes into the store.
## Households raise their own (NPC parity): `want` (Priorities' "building" want, with `on`), at
## most one at a time and REST_DAYS apart, when the home is fed (FOOD_DAYS a head), someone
## there knows the better kind's plan, and the materials can be had (AI.can_supply); a dwelling
## when the home is prosperous (band >= BAND) or when the roof falls short of what its sleepers
## have come to expect (Comfort's `roof_proofing` for the home's band, which the better kind
## meets); a store when the home is prosperous or the store is full; a watchtower when the home is
## prosperous or has been troubled lately (0.72). Not the graves (a marker is
## the player's to raise: a household with stone lays a headstone to begin with), and never at
## the player's own home (what it becomes is the player's to say; housemates help once it's laid).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const BACK := 0.5             # of the old building's materials that go into the new (as taking it down gives)
const LABOUR_BACK := 0.5      # of the old building's labour the new one is spared
const MIN_SHARE := 0.25       # an upgrade is never less than this share of building the new one's labour
const REST_DAYS := 20         # a household raises one building at most this often
const FOOD_DAYS := 10.0       # days of food a head at home before it thinks of raising anything
const BAND := 3               # prosperous: a household raises its dwellings and stores without being pushed
const FULL_FREE := 2          # a store with this few kinds' room left is full
const WANT_U := 0.3           # below the household's other building wants (0.4)
const SKIP_EVERY := 10        # while the years pass, a household weighs a raise every this many days
const LAY_SCORE := 0.34       # AI: laying the raise out (a moment's work: then it's a plan to supply and build, as any)
## The order the codec rebuilds a structure's keys in (sim/save/codec.gd): a raised building's
## dict is put back in it, so the world saved after an upgrade is the same as one reloaded.
const SAVE_ORDER := ["id", "type", "pos", "fuel", "storage", "crop", "seeded", "kept", "missing", "alms_at",
		"keep_until", "searched", "brood", "hen", "cold", "rumoured", "axis", "span", "guests", "share_food",
		"share_water", "of", "raised", "poisoned", "condition", "left", "was", "god"]

static var _memo := {}
static var _memo_defs = null


# --- the data ----------------------------------------------------------------------------------

## The better kind a structure kind is raised to, or "".
static func target(defs, type: String) -> String:
	var to := String(defs.get_def("structures", type).get("upgrades_to", ""))
	return to if to != "" and defs.has("structures", to) else ""


## Every kind that can be raised to something, in the data's order.
static func raisable(defs) -> Array:
	return defs.listed("structures").filter(func(id): return target(defs, id) != "")


## What raising a `from` to a `to` takes: the better kind's inputs less BACK of the old one's
## (item -> qty, in the better kind's order; none left out at 0).
static func inputs(defs, from: String, to: String) -> Dictionary:
	if _memo_defs != defs:
		_memo = {}
		_memo_defs = defs
	var key := from + ">" + to
	if _memo.has(key):
		return _memo[key]
	var back := {}
	for inp in defs.get_def("structures", from).get("build", {}).get("inputs", []):
		back[inp.item] = int(back.get(inp.item, 0)) + int(floor(float(inp.qty) * BACK))
	var out := {}
	for inp in defs.get_def("structures", to).build.inputs:
		var n: int = int(inp.qty) - int(back.get(inp.item, 0))
		back[inp.item] = maxi(0, int(back.get(inp.item, 0)) - int(inp.qty))
		if n > 0:
			out[inp.item] = int(out.get(inp.item, 0)) + n
	_memo[key] = out
	return out


## Hours of labour raising a `from` to a `to` takes at full strength.
static func labour_hours(defs, from: String, to: String) -> float:
	var new_h := float(defs.get_def("structures", to).build.labour_hours)
	var old_h := float(defs.get_def("structures", from).get("build", {}).get("labour_hours", 0.0))
	return maxf(new_h * MIN_SHARE, new_h - old_h * LABOUR_BACK)


static func _label(defs, type: String) -> String:
	return String(defs.get_def("structures", type).get("label", type)).to_lower()


static func _rect(defs, type: String, pos: Vector2i) -> Rect2i:
	var fp: Array = defs.get_def("structures", type).footprint
	return Rect2i(pos.x, pos.y, int(fp[0]), int(fp[1]))


static func _pos(s: Dictionary) -> Vector2i:
	return Vector2i(int(s.pos[0]), int(s.pos[1]))


## 0.94 (the designer: an upgraded shrine "is off to the right now"): where the better kind's top-left
## goes. A god's shrine raised to a bigger footprint (the shrine's 1x1 to the temple's 3x3; 0.94, the
## designer's choice: it was 2x2) is centred on the old one: half the growth each way (an odd tile, as
## a 2x2 had, to the left and below); if that ground isn't clear, the other fits over the old ground,
## then the nearest clear fit within FIT_REACH tiles (centres nearest first). Everything else keeps its
## top-left, as before. (-1, -1) when nothing fits.
const FIT_REACH := 3

static func spot(world, defs, s: Dictionary, to: String) -> Vector2i:
	var at := _pos(s)
	if int(defs.get_def("structures", to).get("god_shrine", 0)) <= 0:
		return at if _clear(world, defs, s, to, at) else Vector2i(-1, -1)
	var a: Array = defs.get_def("structures", String(s.type)).footprint
	var b: Array = defs.get_def("structures", to).footprint
	var dx: int = maxi(0, int(b[0]) - int(a[0]))
	var dy: int = maxi(0, int(b[1]) - int(a[1]))
	var best := at - Vector2i(ceili(dx / 2.0), floori(dy / 2.0))
	if _clear(world, defs, s, to, best):
		return best
	var mid := Vector2(at) + Vector2(float(a[0]), float(a[1])) / 2.0
	var half := Vector2(float(b[0]), float(b[1])) / 2.0
	var cands := []
	for oy in range(-dy - FIT_REACH, FIT_REACH + 1):
		for ox in range(-dx - FIT_REACH, FIT_REACH + 1):
			var p := at + Vector2i(ox, oy)
			if p == best:
				continue
			var over: bool = ox <= 0 and oy <= 0 and ox >= -dx and oy >= -dy   # (still over all the old ground)
			cands.append([0 if over else 1, (Vector2(p) + half - mid).length_squared(), p.y, p.x, p])
	cands.sort()
	for c in cands:
		if _clear(world, defs, s, to, c[4]):
			return c[4]
	return Vector2i(-1, -1)


## Whether a `to` at `p` would stand on clear ground: on the map, walkable, nothing built but a pile
## and no plan on any tile the old building doesn't already cover.
static func _clear(world, defs, s: Dictionary, to: String, p: Vector2i) -> bool:
	return _blocked(world, defs, s, _rect(defs, String(s.type), _pos(s)), _rect(defs, to, p), true) == 0


## How many tiles of `r` outside `old` aren't clear ground (`first`: stop at the first).
static func _blocked(world, defs, s: Dictionary, old: Rect2i, r: Rect2i, first := false) -> int:
	var Building = Lazy.l("res://sim/systems/building.gd")
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var q := Vector2i(x, y)
			if old.has_point(q):
				continue
			var there = world.structure_at(q) if world.map.in_bounds(q) else null
			var pl = Building.plan_at(world, defs, q)
			if not world.map.in_bounds(q) or not world.map.walkable(q) or (there != null and there != s and not bool(defs.get_def("structures", String(there.type)).get("loose", false))) \
					or (pl != null and int(pl.get("on", -1)) != int(s.id)):   # (its own raising's plan is no bar)
				n += 1
				if first:
					return n
	return n


## 0.94 (the designer chose a 3x3 temple, so the shrine sits truly centred; it was 2x2): a temple
## from a save before (no `temple094` on it, Codec.from_dict) grows to 3x3 in place, once. Of the
## four 3x3s over its old 2x2 the first on clear ground, in the order: up and left (centred on the
## shrine it was raised from: before 0.94 a temple kept the shrine's corner), up, left, as it was;
## else the nearest clear 3x3 within FIT_REACH (by centre, as a raising's); else, with nowhere
## clear, the one of the four over the fewest things. Returns how many grew.
## Ties and cost: Upgrades' own placing (`_blocked`, the raising's rule); once a load of an old
## save, a few hundred tile looks a temple.
const OLD_TEMPLE := Vector2i(2, 2)
const GROW_ORDER := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]

static func grow_old_temples(world, defs) -> int:
	if not defs.has("structures", "god_temple"):
		return 0
	var fp: Array = defs.get_def("structures", "god_temple").footprint
	var size := Vector2i(int(fp[0]), int(fp[1]))
	if size == OLD_TEMPLE:
		return 0
	var n := 0
	for s in world.structures:
		if String(s.type) != "god_temple":
			continue
		var at := _pos(s)
		var old := Rect2i(at, OLD_TEMPLE)
		var best := Vector2i(-1, -1)
		var fewest := -1
		var fallback := at
		for o in GROW_ORDER:
			var k := _blocked(world, defs, s, old, Rect2i(at + o, size))
			if k == 0:
				best = at + o
				break
			if fewest < 0 or k < fewest:
				fewest = k
				fallback = at + o
		if best.x < 0:
			var mid := Vector2(at) + Vector2(OLD_TEMPLE) / 2.0
			var cands := []
			for oy in range(-size.y - FIT_REACH, FIT_REACH + 1):
				for ox in range(-size.x - FIT_REACH, FIT_REACH + 1):
					var p := at + Vector2i(ox, oy)
					cands.append([(Vector2(p) + Vector2(size) / 2.0 - mid).length_squared(), p.y, p.x, p])
			cands.sort()
			for c in cands:
				if _blocked(world, defs, s, old, Rect2i(c[3], size), true) == 0:
					best = c[3]
					break
		if best.x < 0:
			best = fallback
		s.pos = [best.x, best.y]
		n += 1
	if n > 0:
		world.index_structures(defs)
	for pl in world.plans:   # a shrine's raising begun before: its temple laid out afresh, centred on it
		if String(pl.type) == "god_temple" and pl.has("from"):
			var sh = structure(world, int(pl.get("on", -1)))
			if sh != null:
				var at := spot(world, defs, sh, "god_temple")
				if at.x >= 0:
					pl.pos = [at.x, at.y]
	return n


static func structure(world, id: int):
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


## The upgrade plan laid over a structure, or null.
static func plan_on(world, structure_id: int):
	for pl in world.plans:
		if int(pl.get("on", -1)) == structure_id and pl.has("from"):   # (0.47: not a mend or a clearing: systems/wear.gd)
			return pl
	return null


# --- laying it out -----------------------------------------------------------------------------

## Why `e` can't raise `s` to its better kind now ("" if they can).
static func refusal(world, defs, e, s) -> String:
	if s == null:
		return "There's nothing built there."
	var to := target(defs, String(s.type))
	var label := _label(defs, String(s.type))
	if to == "":
		return "A %s can't be raised to anything better." % label
	if plan_on(world, int(s.id)) != null:
		return "The %s is being raised to a %s already." % [label, _label(defs, to)]
	if Lazy.l("res://sim/systems/wear.gd").plan_on(world, int(s.id)) != null:
		return "The %s is being mended: raise it once that's done." % label   # 0.47
	var at := _pos(s)
	var mine := Places.home_id(world, e)
	var place := String(world.map.place_at(at).get("id", ""))
	if bool(defs.get_def("structures", String(s.type)).get("grave", false)):
		place = Lazy.l("res://sim/systems/graves.gd").place_near(world, at)   # a grave is its burial ground's place's
	if place != "" and place != mine:
		for m in Lazy.l("res://sim/systems/raids.gd").members(world, place):
			if m.alive and m.id != e.id:
				return "That's %s's: not yours to rebuild." % String(world.map.place_at(at).get("label", "theirs"))
	var why: String = Lazy.l("res://sim/systems/plans.gd").place_refusal(defs, e, to)
	if why != "":
		return why
	why = Lazy.l("res://sim/systems/gods.gd").raise_refusal(defs, e, s)   # 0.81: only a follower raises a god's shrine
	if why != "":
		return why
	var old := _rect(defs, String(s.type), at)
	if spot(world, defs, s, to).x < 0:   # 0.94: a shrine's temple centred on it, or the nearest fit (`spot`)
		return "A %s wants more ground than the %s: the ground beside it must be clear." % [_label(defs, to), label]
	if int(defs.get_def("structures", String(s.type)).get("capacity", 0)) > 0:   # (last: it looks at everyone)
		for id in world.entity_ids():
			var o = world.entities[id]
			if o.kind == "person" and o.alive and o.id != e.id and o.bed != null and old.has_point(o.bed) and Places.home_id(world, o) != mine:
				return "%s sleeps there: theirs to rebuild." % o.name
	return ""


## Lays the upgrade plan over `s` for `e`. "" or why not. 0.57 (playtest: "There's no button to
## upgrade a timber bridge to a stone bridge"): a bridge is raised a span at a time, a plan over
## each of its sections (`span_of`) that can be, as it was laid; each is built like any plan, and
## the planks stay walkable until the stone is in.
static func place(world, defs, e, s) -> String:
	var why := refusal(world, defs, e, s)
	if why != "":
		return why
	var to := target(defs, String(s.type))
	var first := -1
	for o in span_of(world, defs, s):
		if o != s and refusal(world, defs, e, o) != "":
			continue
		var op: Vector2i = spot(world, defs, o, to) if o == s else _pos(o)   # 0.94: a shrine's temple centred on it (`spot`; a bridge's sections keep theirs)
		if op.x < 0:
			op = _pos(o)
		var plan := {"id": world.new_id(), "type": to, "pos": [op.x, op.y], "delivered": {}, "labour": 0.0,
				"on": int(o.id), "from": String(o.type)}
		if o.has("axis"):
			plan["axis"] = String(o.axis)   # (a bridge's section: drawn the way it runs while it's raised)
		world.plans.append(plan)
		if first < 0:
			first = int(plan.id)
			world.record("planned", [e.id], {"plan": plan.id, "type": to, "on": int(o.id), "from": String(o.type)})
	return ""


## 0.57: what raising `s` raises: a bridge's every section of its span still of its kind (in the
## world's order, `s` among them), else `s` alone.
static func span_of(world, defs, s: Dictionary) -> Array:
	if not defs.get_def("structures", String(s.type)).has("bridge") or not s.has("span"):
		return [s]
	var out := []
	for o in world.structures:
		if o == s or (String(o.type) == String(s.type) and int(o.get("span", -1)) == int(s.span)):
			out.append(o)
	return out


## The plan's labour is in (Building.add_labour, its materials already off the ledger): the
## structure under it becomes the better kind. Always true (the plan is done).
static func finish(world, defs, e, plan: Dictionary) -> bool:
	world.plans.erase(plan)
	var to := String(plan.type)
	var from := String(plan.get("from", ""))
	var s = structure(world, int(plan.on))
	if s == null or String(s.type) != from:
		# (gone, or changed, meanwhile: it can't be taken down or moved while a plan is on it,
		# so this is only a safety) it stands as new
		s = world.add_structure(defs, to, Vector2i(int(plan.pos[0]), int(plan.pos[1])), 0.0)
	else:
		_become(world, defs, s, to, Vector2i(int(plan.pos[0]), int(plan.pos[1])))
	var grave := bool(defs.get_def("structures", to).get("grave", false))
	var data := {"structure": int(s.id), "type": to, "from": from}
	if s.has("span"):   # 0.57: a bridge's sections: the span is told of once, when its last is raised
		var more := 0
		for pl in world.plans:
			if pl.has("from") and pl.has("on"):
				var o = structure(world, int(pl.on))
				if o != null and int(o.get("span", -2)) == int(s.span):
					more += 1
		if more > 0:
			data["more"] = more
	Lazy.l("res://sim/systems/kindness.gd").built_for(world, defs, e, plan, data)   # 0.84: raised for another household, it thinks the better of each by their share
	world.record("built", [e.id], data, not grave and not data.has("more"))
	e.ai["built_count"] = int(e.ai.get("built_count", 0)) + 1   # (a life goal counts it: systems/purpose.gd)
	return true


## `s` becomes a `to` where it stands, keeping its id and everything on it.
static func _become(world, defs, s: Dictionary, to: String, at_new := Vector2i(-1, -1)) -> void:
	var nd: Dictionary = defs.get_def("structures", to)
	var at := _pos(s)
	var old := _rect(defs, String(s.type), at)
	s["type"] = to
	if at_new.x >= 0 and at_new != at:   # 0.94: a shrine's temple stands where its plan was laid, centred on the old (`spot`)
		s["pos"] = [at_new.x, at_new.y]
		at = at_new
	s.erase("condition")   # 0.47: raised new, it stands sound (systems/wear.gd)
	if nd.has("burns"):
		if not s.has("fuel"):
			s["fuel"] = 0.0
	else:
		s.erase("fuel")
	if nd.has("storage") and not s.has("storage"):
		s["storage"] = []
	# A pile put down on the new ground: its things go into the store (or stay, with nowhere to go).
	var r := _rect(defs, to, at)
	for o in world.structures.duplicate():
		if o == s or not bool(defs.get_def("structures", String(o.type)).get("loose", false)) or not r.has_point(_pos(o)) or old.has_point(_pos(o)):
			continue
		if s.has("storage"):
			for st in o.get("storage", []).duplicate():
				var got := Inventory.take(o.storage, String(st.item), int(st.qty))
				Inventory.give(s.storage, String(st.item), got)
			world.structures.erase(o)
	s["raised"] = world.time
	for k in SAVE_ORDER:
		if s.has(k):
			var v = s[k]
			s.erase(k)
			s[k] = v
	world.index_structures(defs)


# --- households (NPC parity) -------------------------------------------------------------------

## A building the household would raise now: {u, type, by, on} or {}. Cheapest tests first
## (the day step asks it of every settlement whose day has no plan): the buildings and whether
## the band or the roof wants them raised, who knows how, then the food, and last the ground and
## the materials.
static func want(world, defs, home_id: String, home: Rect2i, people: Array) -> Dictionary:
	if home.size == Vector2i.ZERO or home_id == "" or people.is_empty() or Places.is_group_home(home_id) or not world.place_ids.has(home_id):
		return {}
	if world.skipping and posmod(Clock.day(world.time) + home_id.hash(), SKIP_EVERY) != 0:
		return {}   # (while the years pass, weighed every SKIP_EVERY days a place: a raise is no day's urgency)
	var pc = world.pc_entity()
	if pc != null and pc.alive and Places.home_id(world, pc) == home_id:
		return {}   # the player's home is theirs to raise (housemates help once it's laid)
	var Comfort = Lazy.l("res://sim/systems/comfort.gd")
	var prosperous: bool = Lazy.l("res://sim/systems/surplus.gd").builds_up(world, defs, home_id)   # 1.0: past enough food, on the surplus's share of days (systems/surplus.gd)
	var band := -1
	var expect := 0.0
	var cands := []
	for s in Places.in_area(world, home):
		var to := target(defs, String(s.type))
		var d: Dictionary = defs.get_def("structures", String(s.type))
		if to == "" or bool(d.get("grave", false)) or d.has("god_shrine") or bool(d.get("gate", false)) or Lazy.l("res://sim/systems/bent.gd").against(world, defs, home_id, to):   # 0.54: never raised to what is against its ways (stone in the woods); 1.6: a gate by Doings.raise_want
			continue
		if world.time - int(s.get("raised", -REST_DAYS * Clock.DAY - 1)) < REST_DAYS * Clock.DAY:
			return {}   # one raised lately: a while before the next
		if band < 0:
			band = Comfort.band_of(world, defs, people[0])   # (kept a while in a skip)
			expect = Comfort._by_band(Comfort.config(defs), "roof_proofing", band)
		var wanted := band >= BAND or prosperous
		if int(d.get("capacity", 0)) > 0:
			var roof := float(d.get("properties", {}).get("weatherproofing", 0.0))
			wanted = wanted or (roof < expect and float(defs.get_def("structures", to).get("properties", {}).get("weatherproofing", 0.0)) > roof)
		elif s.has("storage"):
			wanted = wanted or int(d.storage.slots) - s.storage.size() <= FULL_FREE
		elif float(d.get("effects", {}).get("sight", 0.0)) > 0.0:
			# 0.72 (playtest: "Stone Watchtower as a thing"): a watchtower is raised to stone by a
			# prosperous household, or by one that has been troubled lately (raided, a watch kept,
			# foes about: Training.troubled, the rule a training yard is wanted by)
			wanted = wanted or Lazy.l("res://sim/systems/training.gd").troubled(world, home_id)
		if wanted:
			cands.append(s)
	if cands.is_empty():
		return {}
	var Plans = Lazy.l("res://sim/systems/plans.gd")
	var knowers := {}   # better kind -> those of the household who could raise one
	var anyone := false
	for s in cands:
		var to := target(defs, String(s.type))
		if not knowers.has(to):
			knowers[to] = people.filter(func(o): return o.id != world.pc and Plans.place_refusal(defs, o, to) == "")
			anyone = anyone or not knowers[to].is_empty()
	if not anyone:
		return {}
	var Priorities = Lazy.l("res://sim/systems/priorities.gd")
	if Places.food_at(world, defs, home) < FOOD_DAYS * Priorities._per_day(defs, "nutrition") * people.size():
		return {}
	# Dwellings first (where they sleep), then stores.
	cands.sort_custom(func(a, b): return int(defs.get_def("structures", String(a.type)).get("capacity", 0)) > int(defs.get_def("structures", String(b.type)).get("capacity", 0)))
	var AI = Lazy.l("res://sim/systems/ai.gd")
	for s in cands:
		var to := target(defs, String(s.type))
		if knowers[to].is_empty():
			continue
		if refusal(world, defs, knowers[to][0], s) != "":
			continue   # (the ground, a plan on it, someone else's bed: the same for all the household)
		for o in knowers[to]:
			var can := true
			for item in inputs(defs, String(s.type), to):
				if not AI.can_supply(world, defs, o, String(item), home):
					can = false
					break
			if can:
				return {"u": WANT_U, "type": to, "by": int(o.id), "on": int(s.id)}
	return {}


# --- words -------------------------------------------------------------------------------------

## "Raise to a stone house" for a structure that can be raised, else "".
static func action_words(defs, s: Dictionary) -> String:
	var to := target(defs, String(s.type))
	return ("Raise to a %s" % _label(defs, to)) if to != "" else ""


## "30 stone and 2 poles" (or "no materials") for raising `s`.
static func needs_words(defs, s: Dictionary) -> String:
	var need := inputs(defs, String(s.type), target(defs, String(s.type)))
	return Lazy.l("res://sim/systems/building.gd").materials_words(defs, need) if not need.is_empty() else "no materials"
