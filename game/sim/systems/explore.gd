extends RefCounted
## Exploring (0.40, piece E; playtest: "Don't just give me easy access to these buildings
## though, make me work for it. Make me go exploring").
##
## **Sites** are structures with `finds` (systems/ruins.gd): the 0.34 ruins and the 0.40
## sites in the wilds (an abandoned farmstead, a hunters' lodge, an old mill, a fallen
## watchtower, a healer's hut gone to ruin, a mason's ruin deep in the south, a cave), each
## holding building plans (find `plan` with `plans`) and more besides. They are map.json
## structures, so an older world gains them on load once (Ruins.populate_map).
##
## **The map fills in**: what the household has seen is one byte a CELL x CELL block of
## tiles (0 unseen, 255 seen), kept on the homestead entity's `ai.seen` as
## "z1:<w>:<h>:<base64 of the deflated bytes>" (a few hundred to a few thousand letters; no
## save-form change). The player sees SIGHT tiles about them as they walk (`look`, once a
## game minute from Sim.step), further from a structure with `sight` (the fallen tower's
## top). A world without it starts from what its people would know (`_start`): home, and
## the places the player has been (every village in a world older than FRESH_DAYS) with the
## roads between. 0.84 (lands): on a world of many maps the explored map of each land is the
## player's own (sim/systems/lands.gd): a land is blank when first come to, not given this start. The bytes are memoised per world, rebuilt from the string whenever it
## isn't the one they came from, so nothing outside the save decides anything.
##
## **Rumours point the way** (`rumours`, from News.day): the people of a place know the
## sites nearest it (any within RUMOUR_WITHIN tiles, and those it is the nearest place to),
## a trader the ones nearest their gate, as news of kind `site` that travels like any other.
## Sites the player has heard of are kept on the homestead's `ai.sites_heard` (structure
## ids), so the minimap can mark them until they are seen.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

const CELL := 2              # tiles a side of one explored cell
const SIGHT := 12            # tiles the player sees about them as they walk (a tower's `sight` is counted past it)
## 0.91.1 (playtest: "Minimap revealed area is smaller than what I can see zoomed out, should be the
## same"): what the player has seen as they walk is what the main map shows at its widest zoom, a box
## about them, not a disc of SIGHT: VIEW_X tiles each side (the phone's 411 px across at 16 px a tile,
## halved) and VIEW_Y above and below (the map's band between the top bar and the pad, ~565 px on the
## phone). The box's cells are looked at as the disc's were (266 to the disc's 169; once a minute, and
## only after a step). A tower's or a path's further sight widens it by as much.
const VIEW_X := 13
const VIEW_Y := 18
## 0.92.1 (the designer: the explored area is exactly the tiles on screen, whatever the zoom): the
## screen tells the sim what the main map shows about the player at its zoom now (view/map_view.gd,
## `set_view`): tiles from the middle of the player's tile to the screen's left, top, right and bottom
## edges (the band between the top bar and the pad). Every cell any visible tile falls in is seen. With
## no screen (headless: the checks, the benches) it is the 0.91.1 box above. Set again only when the
## zoom or the screen's size changes; a reloaded world looks with whatever the screen says then.
static var view_reach = null   # Vector4(left, up, right, down) in tiles, or null: no screen
const HOME_SIGHT := 28       # a world that predates exploring: what is known around home
const PLACE_SIGHT := 14      # ...around each place the player has been
const ROAD_SIGHT := 6        # ...and along the way there
const FRESH_DAYS := 3        # a world younger than this knows home and the nearest village only
const FORM := "z1"
const RUMOUR_WITHIN := 100   # tiles: a place's people know the sites this near them
const RUMOURS_A_PLACE := 4   # at most this many sites a place talks of (nearest first)
const TRADER_RUMOURS := 2    # a trader knows the sites nearest their gate

## One world's bytes, rebuilt when the saved string is not the one they came from.
static var _memo := {}


# --- the explored map ----------------------------------------------------------------------

static func cells_w(map) -> int:
	return (int(map.width) + CELL - 1) / CELL


static func cells_h(map) -> int:
	return (int(map.height) + CELL - 1) / CELL


static func encode(b: PackedByteArray, w: int, h: int) -> String:
	return "%s:%d:%d:%s" % [FORM, w, h, Marshalls.raw_to_base64(b.compress(FileAccess.COMPRESSION_DEFLATE))]


## The bytes of `s` laid on a w x h grid (an older grid's rows copied in where they fit);
## an empty array if `s` isn't an explored map.
static func decode(s: String, w: int, h: int) -> PackedByteArray:
	var bits := s.split(":")
	if bits.size() != 4 or bits[0] != FORM:
		return PackedByteArray()
	var sw := int(bits[1])
	var sh := int(bits[2])
	if sw <= 0 or sh <= 0:
		return PackedByteArray()
	var raw: PackedByteArray = Marshalls.base64_to_raw(bits[3]).decompress(sw * sh, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != sw * sh:
		return PackedByteArray()
	if sw == w and sh == h:
		return raw
	var out := PackedByteArray()
	out.resize(w * h)
	for y in mini(h, sh):
		for x in mini(w, sw):
			out[y * w + x] = raw[y * sw + x]
	return out


static func _home(world):
	return world.entities.get(world.homestead)


## The household's explored cells (one byte each, row by row), made on first asking.
static func grid(world, defs) -> PackedByteArray:
	var home = _home(world)
	var mine: bool = int(_memo.get("w", -1)) == world.get_instance_id()
	var s: String = String(home.ai.get("seen", "")) if home != null else (String(_memo.get("s", "")) if mine else "")
	if mine and _memo.has("b") and String(_memo.get("s", "")) == s:
		return _memo.b
	var cw := cells_w(world.map)
	var ch := cells_h(world.map)
	var b := decode(s, cw, ch)
	var fresh := b.is_empty()
	if fresh:
		b = _start(world, defs)
	_memo = {"w": world.get_instance_id(), "b": b, "s": s, "at": Vector2i(-100000, 0)}
	if fresh or s.get_slice(":", 1) != str(cw) or s.get_slice(":", 2) != str(ch):
		_save(world, b)   # made now, or laid onto a grid of another size: saved in the form it has now
	return b


static func _save(world, b: PackedByteArray) -> void:
	var s := encode(b, cells_w(world.map), cells_h(world.map))
	var home = _home(world)
	if home != null:
		home.ai["seen"] = s
	_memo["b"] = b
	_memo["s"] = s


## Has the household seen tile `p`?
static func seen(world, defs, p: Vector2i) -> bool:
	if not world.map.in_bounds(p):
		return false
	return seen_in(grid(world, defs), world.map, p)


## The same against bytes already in hand (the minimap asks for many tiles a frame).
static func seen_in(b: PackedByteArray, map, p: Vector2i) -> bool:
	if not map.in_bounds(p):
		return false
	var i := (p.y / CELL) * cells_w(map) + p.x / CELL
	return i < b.size() and b[i] != 0


## The share of the map seen, 0..1.
static func share(world, defs) -> float:
	var b := grid(world, defs)
	return float(b.count(255)) / maxf(1.0, float(b.size()))


## Marks the cells within `radius` tiles of `at` in `b`; the number newly seen.
static func _disc(b: PackedByteArray, cw: int, ch: int, at: Vector2i, radius: int) -> int:
	var n := 0
	var r2 := radius * radius
	for cy in range(maxi(0, (at.y - radius) / CELL), mini(ch - 1, (at.y + radius) / CELL) + 1):
		var dy := cy * CELL + CELL / 2 - at.y
		for cx in range(maxi(0, (at.x - radius) / CELL), mini(cw - 1, (at.x + radius) / CELL) + 1):
			var dx := cx * CELL + CELL / 2 - at.x
			if dx * dx + dy * dy > r2:
				continue
			var i := cy * cw + cx
			if b[i] == 0:
				b[i] = 255
				n += 1
	return n



## 0.91.1: marks the cells whose middles lie within `rx` tiles across and `ry` up and down of `at`.
static func _box(b: PackedByteArray, cw: int, ch: int, at: Vector2i, rx: int, ry: int) -> int:
	var n := 0
	for cy in range(maxi(0, (at.y - ry) / CELL), mini(ch - 1, (at.y + ry) / CELL) + 1):
		if absi(cy * CELL + CELL / 2 - at.y) > ry:
			continue
		var row := cy * cw
		for cx in range(maxi(0, (at.x - rx) / CELL), mini(cw - 1, (at.x + rx) / CELL) + 1):
			if absi(cx * CELL + CELL / 2 - at.x) > rx:
				continue
			if b[row + cx] == 0:
				b[row + cx] = 255
				n += 1
	return n


## 0.91.1: the household sees what the main map shows about `at` (`VIEW_X` x `VIEW_Y`, each widened by
## `extra`): the number of cells newly seen. 0.92.1: with a screen, the tiles on it (`view_reach`).
static func reveal_view(world, defs, at: Vector2i, extra := 0) -> int:
	var b := grid(world, defs)
	var n := 0
	if view_reach is Vector4:
		n = _rect(b, cells_w(world.map), cells_h(world.map), view_tiles(at, extra))
	else:
		n = _box(b, cells_w(world.map), cells_h(world.map), at, VIEW_X + extra, VIEW_Y + extra)
	if n > 0:
		_save(world, b)
	return n


## 0.92.1: the screen's view of the land about the player, for the explored map (see `view_reach`).
static func set_view(left: float, up: float, right: float, down: float) -> void:
	view_reach = Vector4(maxf(0.0, left), maxf(0.0, up), maxf(0.0, right), maxf(0.0, down))


## 0.92.1: the tiles on the screen with the player at `at` (`view_reach`; each side `extra` more): every
## tile any part of which shows.
static func view_tiles(at: Vector2i, extra := 0) -> Rect2i:
	var r: Vector4 = view_reach if view_reach is Vector4 else Vector4(VIEW_X + 0.5, VIEW_Y + 0.5, VIEW_X + 0.5, VIEW_Y + 0.5)
	var cx := float(at.x) + 0.5
	var cy := float(at.y) + 0.5
	var x0 := floori(cx - r.x + 0.001) - extra
	var y0 := floori(cy - r.y + 0.001) - extra
	var x1 := ceili(cx + r.z - 0.001) + extra   # (exclusive)
	var y1 := ceili(cy + r.w - 0.001) + extra
	return Rect2i(x0, y0, maxi(0, x1 - x0), maxi(0, y1 - y0))


## 0.92.1: marks every cell a tile of `r` falls in; the number newly seen.
static func _rect(b: PackedByteArray, cw: int, ch: int, r: Rect2i) -> int:
	var n := 0
	if r.size.x <= 0 or r.size.y <= 0 or r.end.x <= 0 or r.end.y <= 0:
		return 0
	var c0 := Vector2i(maxi(0, r.position.x) / CELL, maxi(0, r.position.y) / CELL)
	var c1 := Vector2i(mini(cw - 1, (r.end.x - 1) / CELL), mini(ch - 1, (r.end.y - 1) / CELL))
	for cy in range(c0.y, c1.y + 1):
		var row := cy * cw
		for cx in range(c0.x, c1.x + 1):
			if b[row + cx] == 0:
				b[row + cx] = 255
				n += 1
	return n


## 0.92.1 (the designer: "the minimap colours old villages"): once a land (`seen_built` on its
## homestead), the ground under every building standing in a village the player knows (its middle
## seen, entered, or home) is marked seen, so what stood there before the minimap painted what is
## built shows with the rest. The cells newly seen.
const SEEN_BUILT := "seen_built"

static func see_known_built(world, defs) -> int:
	var home = _home(world)
	if home == null or world.map == null or int(home.ai.get(SEEN_BUILT, 0)) >= 1:
		return 0
	home.ai[SEEN_BUILT] = 1
	var b := grid(world, defs)
	var known := {}
	for p in world.map.places:
		var a: Rect2i = p.area
		if seen_in(b, world.map, a.position + a.size / 2):
			known[String(p.id)] = true
	var pcid: int = world.pc
	for ev in world.events:
		if ev.kind == "entered_place" and not ev.who.is_empty() and int(ev.who[0]) == pcid:
			known[String(ev.data.get("place", ""))] = true
	var pc = world.pc_entity()
	if pc != null:
		known[String(Lazy.l("res://sim/systems/places.gd").home_id(world, pc))] = true
	var areas := []
	for p in world.map.places:
		if known.has(String(p.id)):
			areas.append(p.area)
	var cw := cells_w(world.map)
	var ch := cells_h(world.map)
	var n := 0
	for s in world.structures:
		if s.get("pos") == null:
			continue
		var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if not areas.any(func(a): return (a as Rect2i).has_point(at)):
			continue
		var fp: Array = defs.get_def("structures", String(s.type)).get("footprint", [1, 1])
		n += _rect(b, cw, ch, Rect2i(at, Vector2i(int(fp[0]), int(fp[1]))))
	if n > 0:
		_save(world, b)
	return n


## The household sees `radius` tiles about `at`: the number of cells newly seen.
static func reveal(world, defs, at: Vector2i, radius: int) -> int:
	var b := grid(world, defs)
	var n := _disc(b, cells_w(world.map), cells_h(world.map), at, radius)
	if n > 0:
		_save(world, b)
	return n


## Once a game minute (Sim.step): what the player sees where they stand now.
static func look(world, defs) -> void:
	if world.skipping:
		return
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null:
		return
	grid(world, defs)
	# 0.41: where the player last looked is the world's (saved on the homestead), not this
	# session's: a reloaded world looks again exactly when the unsaved one would.
	var home = _home(world)
	var last: Array = home.ai.get("seen_at", []) if home != null else []
	if last.size() == 2 and int(last[0]) == pc.pos.x and int(last[1]) == pc.pos.y:
		return
	if home != null:
		home.ai["seen_at"] = [pc.pos.x, pc.pos.y]
	var fresh := reveal_view(world, defs, pc.pos, sight_at(world, defs, pc.pos) - SIGHT + Lazy.l("res://sim/systems/aims.gd").sight_bonus(pc))   # (0.76: a path's sight boon; 0.91.1: the main map's view, not a disc)
	Lazy.l("res://sim/systems/maps.gd").look(world, defs, pc)   # 0.76: a hidden cache within reach is found
	if fresh > 0:
		Lazy.l("res://sim/systems/nature.gd").explored(world, defs, fresh)   # 0.54.2: new ground is a curious nature's
	_note_heard(world, pc)
	Lazy.l("res://sim/systems/tales.gd").note(world, defs, pc)   # 0.96: tales heard, and found out
	Lazy.l("res://sim/systems/herd_tales.gd").look(world, defs, pc)   # 1.6: a herd told of, its ground in view


## How far the player sees from `p`: SIGHT, or a structure's `sight` beside them.
static func sight_at(world, defs, p: Vector2i) -> int:
	var r := SIGHT
	var Fire = Lazy.l("res://sim/systems/fire.gd")
	var tk := [world.get_instance_id(), int(world.structures_gen), world.structures.size()]   # 0.72: and when one is raised in place (a timber watchtower to stone: the same count) or the world is another
	if _memo.get("towers_n", []) != tk:   # the structures that see far, found again when they change
		_memo["towers_n"] = tk
		_memo["towers"] = world.structures.filter(func(s): return int(defs.get_def("structures", s.type).get("sight", 0)) > SIGHT)
	for s in _memo.towers:
		var far := int(defs.get_def("structures", s.type).get("sight", 0))
		if far > r and Fire.touches(defs, s, p):
			r = far
	return r


## A world with no explored map yet: home, the places the player has been (every map
## place, in a world older than FRESH_DAYS; else the nearest village), the roads to them,
## and the ruins they have searched.
static func _start(world, defs, fresh := false) -> PackedByteArray:
	var cw := cells_w(world.map)
	var ch := cells_h(world.map)
	var b := PackedByteArray()
	b.resize(cw * ch)
	var pc = world.pc_entity()
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home_r: Rect2i = Places.home_area(world, pc) if pc != null else Rect2i()
	var home: Vector2i = home_r.position + home_r.size / 2 if home_r.size != Vector2i.ZERO else world.map.spawn
	_disc(b, cw, ch, home, HOME_SIGHT)
	if pc != null and pc.pos != null:
		_disc(b, cw, ch, pc.pos, SIGHT)
	var been := {}
	var pcid: int = world.pc
	for ev in world.events:
		if ev.kind == "entered_place" and not ev.who.is_empty() and int(ev.who[0]) == pcid:
			been[String(ev.data.get("place", ""))] = true
		elif ev.kind == "searched_ruin" and not ev.who.is_empty() and int(ev.who[0]) == pcid:
			for s in world.structures:
				if int(s.id) == int(ev.data.get("ruin", -1)):
					_disc(b, cw, ch, Vector2i(int(s.pos[0]), int(s.pos[1])), SIGHT)
	var founded := 0
	for ev in world.homestead_history:
		if ev.kind == "founded":
			founded = int(ev.t)
			break
	var old: bool = world.time - founded > FRESH_DAYS * Clock.DAY and not fresh
	var folk := {}   # the nearest village: a place where two or more live (not the hermit's)
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind == "person" and e.alive:
			var h: String = Places.home_id(world, e)
			folk[h] = int(folk.get(h, 0)) + 1
	var nearest := ""
	var nearest_d := 1 << 30
	for p in world.map.places:
		var c: Vector2i = p.area.position + p.area.size / 2
		if p.area.has_point(home) or int(folk.get(String(p.id), 0)) < 2:
			continue
		var d := (c - home).length_squared()
		if d < nearest_d:
			nearest_d = d
			nearest = String(p.id)
	var Pathing = Lazy.l("res://sim/systems/pathing.gd")
	for p in world.map.places:
		var id := String(p.id)
		if p.area.has_point(home) or not (old or been.has(id) or id == nearest):
			continue
		_disc(b, cw, ch, p.area.position + p.area.size / 2, maxi(p.area.size.x, p.area.size.y) / 2 + PLACE_SIGHT)
		var c: Vector2i = p.area.position + p.area.size / 2
		var from := _walkable_near(world, home)
		var to := _walkable_near(world, c)
		if from.x < 0 or to.x < 0:
			continue
		var route: Array = Pathing.find(world.map, from, to)
		for i in range(0, route.size(), 3):
			_disc(b, cw, ch, route[i], ROAD_SIGHT)
	return b


static func _walkable_near(world, at: Vector2i) -> Vector2i:
	for r in 6:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := at + Vector2i(dx, dy)
				if world.map.walkable(p):
					return p
	return Vector2i(-1, -1)


# --- sites ---------------------------------------------------------------------------------

## Every structure that can be searched (ruins and sites), in the world's order.
static func sites(world, defs) -> Array:
	return world.structures.filter(func(s): return defs.get_def("structures", s.type).has("finds"))


static func centre(defs, s) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Vector2i(int(s.pos[0]) + int(fp[0]) / 2, int(s.pos[1]) + int(fp[1]) / 2)


static func site_seen(world, defs, s) -> bool:
	return seen(world, defs, centre(defs, s))


## The plans a site may still give (`plan` finds' `plans` that are in the data).
static func plans_at(defs, s) -> Array:
	var out := []
	for f in defs.get_def("structures", s.type).get("finds", []):
		for id in f.get("plans", []):
			if defs.has("structures", String(id)) and not String(id) in out:
				out.append(String(id))
	return out


## Sites the player has heard of and not yet seen ([structure dicts]).
static func heard_unseen(world, defs) -> Array:
	var home = _home(world)
	var out := []
	if home == null:
		return out
	var ids: Array = home.ai.get("sites_heard", [])
	for s in sites(world, defs):
		if int(s.id) in ids and not site_seen(world, defs, s):
			out.append(s)
	return out


## Notes the sites the player has heard of (from their news) on the homestead.
static func _note_heard(world, pc) -> void:
	var home = _home(world)
	if home == null:
		return
	var ids: Array = home.ai.get("sites_heard", [])
	var added := false
	for it in pc.ai.get("news", []):
		if String(it.get("k", "")) != "site":
			continue
		var s = world.structure_at(Vector2i(int(it.get("x", -1)), int(it.get("y", -1))))
		if s != null and not int(s.id) in ids:
			ids.append(int(s.id))
			added = true
	if added:
		ids.sort()
		home.ai["sites_heard"] = ids


## The news of a site: where it stands (its top-left: x, y), its kind, and the place it is
## nearest to (what it's told by).
static func piece(world, defs, s) -> Dictionary:
	var News = Lazy.l("res://sim/systems/news.gd")
	return {"k": "site", "p": News._nearest_place(world, centre(defs, s)), "t": world.time, "s": String(s.type),
			"x": int(s.pos[0]), "y": int(s.pos[1])}


## 1.7 (village_stutter; the designer agreed): twice a week a village, each on its own nights: what is told is
## remembered for a month, and every village told all of it every night.
const TOLD_ON := [0, 3]   # of the seven nights, from the village's own first

static func told_tonight(world, k: int) -> bool:
	return (Clock.day(world.time) + k) % 7 in TOLD_ON


## Once a day (News.day): each place's people know the sites about them; a trader on the
## road knows those nearest their gate. A site picked over is no longer talked of.
static func rumours(world, defs) -> void:
	var Ruins = Lazy.l("res://sim/systems/ruins.gd")
	var News = Lazy.l("res://sim/systems/news.gd")
	var open := sites(world, defs).filter(func(s): return not Ruins.picked_over(defs, s))
	if open.is_empty():
		Lazy.l("res://sim/systems/tales.gd").rumours(world, defs)   # 0.96: tales go round all the same
		return
	for k in world.map.places.size():
		if not told_tonight(world, k):
			continue
		var p: Dictionary = world.map.places[k]
		var id := String(p.id)
		var people: Array = News._members(world, id)
		if people.is_empty():
			continue
		var c: Vector2i = p.area.position + p.area.size / 2
		var near := []
		for s in open:
			var at := centre(defs, s)
			var d := (at - c).length()
			if d <= RUMOUR_WITHIN or News._nearest_place(world, at) == id:
				near.append([d, s])
		near.sort_custom(func(a, b): return a[0] < b[0])
		for i in mini(near.size(), RUMOURS_A_PLACE):
			var it := piece(world, defs, near[i][1])
			for e in people:
				News.learn(world, e, it)
	var tr = Lazy.l("res://sim/systems/far.gd").trader(world)
	if tr != null and tr.ai.trader.has("gate"):
		var gate: Vector2i = Lazy.l("res://sim/systems/far.gd").gate_pos(world, defs, String(tr.ai.trader.gate))
		if gate.x >= 0:
			var near := []
			for s in open:
				near.append([(centre(defs, s) - gate).length(), s])
			near.sort_custom(func(a, b): return a[0] < b[0])
			for i in mini(near.size(), TRADER_RUMOURS):
				News.learn(world, tr, piece(world, defs, near[i][1]))
	Lazy.l("res://sim/systems/tales.gd").rumours(world, defs)   # 0.96: tall tales, false sites and ore


# --- 0.93: a new character's own eyes -----------------------------------------------------------
# The designer: "a new character shouldn't inherit the last character's explored map." On a new
# character (Newcomer.arrive) or an heir taking over (Succession.succeed), the explored map is what
# this person would know: home and about it, the nearest village and the road there, anywhere
# they have been themselves (`_start` as for a fresh world, read for the new player) and the
# buildings of the villages they know. The old character's maps (this land's, and the line's of the
# lands left: atlas line `seen`) are kept aside under `seen_of` {old id: {land: seen}} on the line,
# else the homestead entity (the last KEEP_PAST characters'), and nothing reads them: kept, not
# lost. Other lands start unknown again (`Lands.enter` lays a blank map on one with no kept map).
const KEEP_PAST := 3

static func new_eyes(world, defs, old_id: int) -> void:
	var home = _home(world)
	if home == null:
		return
	var Lands = Lazy.l("res://sim/systems/lands.gd")
	var ln = Lands.line(world) if world.cell != "" and not world.atlas.is_empty() else null
	var past := {}
	if ln != null:
		past = (ln.get("seen", {}) as Dictionary).duplicate()
		ln["seen"] = {}
		ln["fresh_eyes"] = 1   # (Lands.enter: a land without a kept map is blank to them)
	if String(home.ai.get("seen", "")) != "":
		past[world.cell] = String(home.ai.seen)
	var keep: Dictionary = (ln if ln != null else home.ai).get("seen_of", {})
	if not past.is_empty():
		keep[str(old_id)] = past
		while keep.size() > KEEP_PAST:
			var first = keep.keys()[0]
			keep.erase(first)
		(ln if ln != null else home.ai)["seen_of"] = keep
	_memo = {}
	var Known = Lazy.l("res://sim/systems/known.gd")
	if int(home.ai.get(Known.BY, -1)) != int(world.pc):
		Known.new_book(world, old_id)   # 0.94: the book of villages and the sites heard of are theirs too (the almanac stays the family's)
		home.ai.erase("ways_told")   # 1.6: nor where they were told the villages are (systems/whereabouts.gd)
		home.ai.erase("herds_heard")   # 1.6: nor the herds the old one was told of (systems/herd_tales.gd)
	home.ai["eyes093"] = 1
	home.ai.erase("seen_at")
	home.ai.erase(SEEN_BUILT)
	_save(world, _start(world, defs, true))
	see_known_built(world, defs)


## Once a world (stamp `eyes093` on the homestead entity): a player who came by a new character or
## took over as heir before 0.93 had the one before's map; theirs now (new_eyes). True when done.
static func retrofit_eyes(world, defs) -> bool:
	var home = _home(world)
	if home == null or home.ai.has("eyes093"):
		return false
	home.ai["eyes093"] = 1
	for i in range(world.events.size() - 1, -1, -1):
		var ev = world.events[i]
		if (ev.kind == "new_character" or ev.kind == "succeeded") and ev.who.size() >= 2 and int(ev.who[0]) == world.pc:
			new_eyes(world, defs, int(ev.who[1]))
			return true
	return false
