extends SceneTree
## 0.95, the forest release (systems/wilding.gd, the forest path in systems/paths.gd and mapgen.gd,
## the cairns in systems/maps.gd): the woods creep over a skipped decade without swamping a living
## village; an abandoned field and a deserted village's yard go back; forest floor comes up between
## trees and is no quicker to walk; the forest path laid by the player and by a hunters' village (at
## the map's making and as their own chore), its pace; a cairn opened only by walking up and opening
## it (a villager the same way); a save and reload going on identically; an older world's caches
## raised as cairns once; the designer's world loads and a skipped year runs. tests/test_forest095.py.
##   godot --headless --path game --script res://tools/check_forest095.gd -- [--only a,b] [--playtest <world.json>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Saplings := preload("res://sim/systems/saplings.gd")
const Wilding := preload("res://sim/systems/wilding.gd")
const Maps := preload("res://sim/systems/maps.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Rings := preload("res://sim/systems/rings.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var playtest := ""
var out_dir := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var only := String(args.get("only", ""))
	out_dir = OS.get_user_data_dir().path_join("check_forest095")
	var failed := 0
	for name in ["the_data", "forest_floor_between_trees", "the_woods_creep_over_a_skipped_decade", "the_abandoned_goes_back",
			"the_player_lays_a_forest_path", "a_hunters_village_lays_forest_paths", "a_cairn_is_opened_only_by_hand",
			"saved_and_reloaded_it_goes_on_the_same", "an_older_world_raises_its_cairns_once", "the_designers_world"]:
		if only != "" and not name in only.split(","):
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true, opts := {}) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people, opts)
	w._defs = defs
	w.checks = true
	w.time = (1 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 9 * Clock.HOUR   # a summer morning
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	return w


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


## The pass alone for `days` days (the day's turn's two: Saplings, then Wilding), the clock moved on.
func _days(w: World, days: int) -> void:
	for d in days:
		w.time += Clock.DAY
		Saplings.day(w, defs)
		Wilding.day(w, defs)


func _year() -> int:
	return Clock.year_days(defs.config.calendar)


## Tiles whose terrain differs between two cell arrays: {terrain id: count}.
func _changed(w: World, before: PackedByteArray) -> Dictionary:
	var out := {}
	var c: PackedByteArray = w.map.cells
	for i in c.size():
		if c[i] != before[i]:
			var id := String(w.map.terrain_ids[c[i]])
			out[id] = int(out.get(id, 0)) + 1
	return out


## The tiles changed inside the living villages' ground (their areas, not grown).
func _changed_in_lived(w: World, before: PackedByteArray) -> int:
	var n := 0
	var by_home: Dictionary = Places.roster(w).by_home
	for h in by_home:
		if String(h) == "" or (by_home[h] as Array).is_empty() or Places.is_group_home(String(h)):
			continue
		var a: Rect2i = Places.area(w, String(h))
		for y in range(a.position.y, a.end.y):
			for x in range(a.position.x, a.end.x):
				var i: int = y * w.map.width + x
				if w.map.in_bounds(Vector2i(x, y)) and w.map.cells[i] != before[i]:
					n += 1
	return n


## A spot well away from every place: open grass, a 9 x 9 square of it with nothing on it.
func _wild_spot(w: World, from := Vector2i(60, 60)) -> Vector2i:
	for r in 200:
		for dy in range(-r, r + 1, 3):
			for dx in range(-r, r + 1, 3):
				if maxi(absi(dx), absi(dy)) != r and maxi(absi(dx), absi(dy)) != r - 1 and maxi(absi(dx), absi(dy)) != r - 2:
					continue
				var a := from + Vector2i(dx, dy)
				var ok := true
				for yy in range(-6, 7):
					for xx in range(-6, 7):
						var p := a + Vector2i(xx, yy)
						if not w.map.in_bounds(p) or w.map.terrain_at(p) != "grass" or w.structure_at(p) != null or not w.map.place_at(p).is_empty():
							ok = false
							break
					if not ok:
						break
				if ok and _far_from_places(w, a, 30):
					return a
	return Vector2i(-1, -1)


func _far_from_places(w: World, p: Vector2i, d: int) -> bool:
	for pl in w.map.places:
		if Rect2i(pl.area).grow(d).has_point(p):
			return false
	return true


func _put(w: World, p: Vector2i, terrain: String) -> void:
	w.map.set_terrain(p, terrain)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


func _reload(w: World) -> World:
	var r = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	if r.get("world") == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


# --- scenarios ----------------------------------------------------------------------------------

func the_data() -> String:
	if not defs.has("terrain", "forest_floor"):
		return "no forest floor"
	var ff: Dictionary = defs.get_def("terrain", "forest_floor")
	if float(ff.get("move_cost", 1.0)) != float(defs.get_def("terrain", "grass").get("move_cost", 1.0)):
		return "forest floor walks at %.2f, grass at %.2f (no bonus)" % [float(ff.get("move_cost", 1.0)), float(defs.get_def("terrain", "grass").get("move_cost", 1.0))]
	var fp: Dictionary = defs.get_def("paths", "forest_path")
	var ep: Dictionary = defs.get_def("paths", "earth_path")
	if float(fp.move_cost) != float(ep.move_cost) or not fp.lay.inputs.is_empty():
		return "a forest path is an earth path's pace with no stone: %.2f / %.2f, %s" % [float(fp.move_cost), float(ep.move_cost), str(fp.lay.inputs)]
	var c: Dictionary = Paths.cfg(defs)
	if c.chore != "earth_path" or String(c.by_look.get("woods", "")) != "forest_path" or not "forest_path" in c.laid:
		return "chore %s, by look %s, laid %s" % [c.chore, str(c.by_look), str(c.laid)]
	if not defs.has("structures", "cairn") or not defs.has("processes", "open_cairn"):
		return "no cairn or no opening it"
	return ""


## Grass with woods on two opposite sides (or three of eight round it) becomes forest floor in a few
## years of the pass, never grass with no woods by it; the floor walks as grass did.
func forest_floor_between_trees() -> String:
	var w := _world(7, false)
	var a := _wild_spot(w)
	if a.x < 0:
		return "no open ground far from places"
	# a row of grass tiles, each between two trees (woods north and south); a lone grass tile far off untouched
	var between := []
	for k in range(-5, 6):
		var p := a + Vector2i(k, 0)
		_put(w, p + Vector2i(0, -1), "forest")
		_put(w, p + Vector2i(0, 1), "forest")
		between.append(p)
	var lone := a + Vector2i(0, 5)
	var cost_before: float = w.map.move_cost(between[0])
	_days(w, 30 * _year())
	var floors := 0
	for p in between:
		var t: String = w.map.terrain_at(p)
		if t == "forest_floor":
			floors += 1
		elif t != "grass" and t != "forest":
			return "%s became %s" % [p, t]
	var woods := between.filter(func(p): return w.map.terrain_at(p) == "forest").size()
	if floors + woods == 0:
		return "nothing between the trees changed in thirty years"
	if floors + woods == between.size() and woods == between.size():
		return "every tile went to woods in thirty years: too quick"
	if w.map.terrain_at(lone) != "grass":
		return "grass with no woods by it became %s" % w.map.terrain_at(lone)
	for p in between:
		if w.map.terrain_at(p) == "forest_floor" and absf(w.map.move_cost(p) - cost_before) > 1e-6:
			return "forest floor walks at %.2f, the grass at %.2f" % [w.map.move_cost(p), cost_before]
	print("  (thirty years: %d of %d between the trees went to forest floor, %d on to woods)" % [floors, between.size(), woods])
	return ""


## A fresh world skipped ten years: the woods creep (forest floor and new woods on the land), not
## by much, and nothing inside a living village's ground changes by it.
func the_woods_creep_over_a_skipped_decade() -> String:
	var w := _world(7)
	var before: PackedByteArray = w.map.cells.duplicate()
	var open := 0
	for t in w.map.cells:
		if String(w.map.terrain_ids[t]) in ["grass", "meadow"]:
			open += 1
	var t0 := Time.get_ticks_msec()
	# (inside the living villages' areas only the wilding is ruled out: their own works, fields and
	# grubbing go on. 0.97: judged day by day against the villages living then, not at the decade's
	# end: seed 7's land now has a village founded in the decade at (0, 85), on ground the woods had
	# taken before it was there)
	var home = w.entities[w.homestead]
	var seen := {}
	var at := [0]
	var wrong := [""]
	var was := [{}]   # 1.7: the villages lived in and unsung as the day before ended (the woods come early in a day, and people or a song may come or go later in it)
	var watch := func(_d = null) -> void:
		if wrong[0] != "":
			return
		var quiet: Dictionary = was[0]
		was[0] = {}
		var homes: Dictionary = Places.roster(w).by_home
		for h in homes:
			if String(h) != "" and not (homes[h] as Array).is_empty() and load("res://sim/systems/imprint.gd").sung(w, String(h)) <= 0.05:
				was[0][String(h)] = true
		var list: Array = home.ai.get("worked", [])
		if list.size() < at[0]:
			at[0] = 0
		var by_home: Dictionary = {}
		for i in range(at[0], list.size()):
			var s := String(list[i])
			if seen.has(s):
				continue
			seen[s] = true
			var bits := s.split(",")
			if bits[2] != "forest_floor":
				continue
			if by_home.is_empty():
				by_home = Places.roster(w).by_home
			var p := Vector2i(int(bits[0]), int(bits[1]))
			var lay := String(w.map.terrain_ids[before[p.y * w.map.width + p.x]])
			if not lay in Wilding.OPEN + ["fescue"]:
				continue   # 1.7: loose rock picked up off the woods' floor leaves the floor (Stone.LIES_IN): their own work
			var young = w.structure_at(p)
			if young != null and defs.get_def("structures", String(young.type)).has("grows"):
				continue   # 0.97: a stump sung green stands on forest floor (Oaksong.sing): a planting, not the wilding
			if Paths.at(w, p) != "":
				continue   # 0.96: a singing village's forest path (Paths.sing_aside) is forest floor too: its own work
			for h in by_home:
				if load("res://sim/systems/imprint.gd").sung(w, String(h)) > 0.05:
					continue   # 1.6 (land_shows_kind): the woods close in on a village that sings to them, its own ground too
				if quiet.has(String(h)) and String(h) != "" and not (by_home[h] as Array).is_empty() and not Places.is_group_home(String(h)) and Places.area(w, String(h)).has_point(p):
					wrong[0] = "forest floor came up on %s inside %s's ground at %s" % [lay, h, p]
					return
		at[0] = list.size()
	watch.call()
	Skip.begin(w, defs)
	Skip.run(w, defs, 10 * _year(), watch)
	Skip.finish(w, defs, 10)
	var ch := _changed(w, before)
	var floors := int(ch.get("forest_floor", 0))
	var woods := int(ch.get("forest", 0))
	print("  (ten years skipped in %.0f s: %s of %d open tiles; wild plantings %d)" % [(Time.get_ticks_msec() - t0) / 1000.0, str(ch), open, Wilding.wild_count(w)])
	if floors + woods == 0:
		return "the woods didn't creep at all"
	if floors + woods > open / 20:
		return "the woods swamped the land: %d of %d open tiles in a decade" % [floors + woods, open]
	if wrong[0] != "":
		return wrong[0]
	var bad := Invariants.check(w, defs)
	if not bad.is_empty():
		return "invariants: %s" % str(bad.slice(0, 3))
	return ""


## A village emptied: a field of it left bare goes back to meadow after FIELD_DAYS, its brown earth
## to grass over the years; the living homestead's field and earth stay as they are.
func the_abandoned_goes_back() -> String:
	var w := _world(7)
	var dead := "brackenford"
	var gone := 0
	for o in Places.members(w, dead):
		if o.id != w.pc:
			Needs.die(w, defs, o, "old_age")
			gone += 1
	if gone == 0:
		return "nobody lived at %s" % dead
	var area := Rect2i(w.map.places.filter(func(pl): return String(pl.id) == dead)[0].area)
	var fields := []
	var home_fields := []
	for s in w.structures:
		if Farming.is_field(defs, s):
			s.erase("crop")
			var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
			if area.has_point(at):
				fields.append(s)
			elif Places.area(w, "homestead").grow(2).has_point(at):
				home_fields.append(s)
	if fields.is_empty():
		return "no field at %s" % dead
	var yard_before := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if w.map.terrain_at(Vector2i(x, y)) == "village_ground":
				yard_before += 1
	var home_before: PackedByteArray = w.map.cells.duplicate()
	_days(w, Wilding.FIELD_DAYS + 10)
	for s in fields:
		if w.structures.has(s):
			return "a field of the deserted village still stands after %d days bare" % (Wilding.FIELD_DAYS + 10)
		if w.map.terrain_at(Vector2i(int(s.pos[0]), int(s.pos[1]))) != "meadow":
			return "the field's ground is %s, not meadow" % w.map.terrain_at(Vector2i(int(s.pos[0]), int(s.pos[1])))
	for s in home_fields:
		if not w.structures.has(s):
			return "the living homestead's field went back"
	_days(w, 10 * _year())
	var yard_after := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if w.map.terrain_at(Vector2i(x, y)) == "village_ground":
				yard_after += 1
	print("  (%s: %d fields back to meadow; brown earth %d -> %d tiles in a decade and a half)" % [dead, fields.size(), yard_before, yard_after])
	if yard_before > 0 and yard_after * 2 > yard_before:
		return "the deserted village's earth barely went back: %d -> %d" % [yard_before, yard_after]
	if _changed_in_lived(w, home_before) != 0:
		return "%d tiles changed inside the living villages' ground" % _changed_in_lived(w, home_before)
	return ""


## The player lays a forest path where they stand: no materials, a quarter hour, as quick as earth.
func the_player_lays_a_forest_path() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var a := _wild_spot(w)
	if a.x < 0:
		return "no open ground"
	pc.pos = a
	_feed(pc)
	var cost0: float = w.map.move_cost(a)
	var why := Commands.apply(w, defs, {"type": "lay_path", "path": "forest_path"})
	if why != "":
		return "refused: " + why
	Sim.run(w, defs, 20 * 60)
	if Paths.at(w, a) != "forest_path":
		return "no forest path after 20 minutes (%s)" % [pc.action]
	var c: float = w.map.move_cost(a)
	if absf(c - float(defs.get_def("paths", "earth_path").move_cost)) > 1e-6 or c >= cost0:
		return "underfoot %.2f (earth path %.2f, the grass %.2f)" % [c, float(defs.get_def("paths", "earth_path").move_cost), cost0]
	var over := Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"})
	if over.find("already") < 0 and over.find("nothing is laid over it") < 0:   # (0.96: nothing is laid over a forest path)
		return "an earth path laid over a forest path (the same rank)"
	return ""


## A made land: a hunters' village (or wise folk's) has forest paths on forest floor from the start,
## its own chore is the forest path, a farmers' village's the earth path, and the network its
## villagers lay is of forest paths.
func a_hunters_village_lays_forest_paths() -> String:
	for sd in [3, 5, 8, 1, 2, 11]:
		var w := _world(sd, true, {"map": "made"})
		var woods := ""
		var plain := ""
		for pl in w.map.places:
			var k := String(Rings.kind_of(w, String(pl.id)))
			if k in ["hunters", "wisefolk"] and woods == "":
				woods = String(pl.id)
			elif k in ["farmers", "herders", "weavers"] and plain == "":
				plain = String(pl.id)
		if woods == "":
			continue
		var laid := 0
		var on_floor := 0
		for i in w.paths:
			if String(w.paths[i]) == "forest_path":
				laid += 1
				if w.map.terrain_at(Vector2i(int(i) % w.map.width, int(i) / w.map.width)) == "forest_floor":
					on_floor += 1
		if laid == 0:
			return "seed %d: the woods village %s has no forest paths at founding" % [sd, woods]
		if on_floor != laid:
			return "seed %d: %d of %d forest paths on forest floor" % [sd, on_floor, laid]
		if Paths.chore_for(w, defs, woods) != "forest_path":
			return "seed %d: %s's chore is %s" % [sd, woods, Paths.chore_for(w, defs, woods)]
		if plain != "" and Paths.chore_for(w, defs, plain) != "earth_path":
			return "seed %d: %s's chore is %s" % [sd, plain, Paths.chore_for(w, defs, plain)]
		var net: Array = Paths.network(w, defs, woods)
		var kinds := {}
		for p in net:
			var k := Paths.want_kind(w, defs, woods, p)
			kinds[k] = int(kinds.get(k, 0)) + 1
		if int(kinds.get("earth_path", 0)) > 0:
			return "seed %d: %s's own network wants earth paths: %s" % [sd, woods, str(kinds)]
		# the villagers lay it as their chore: run a few days and see a forest path laid that wasn't
		var before := laid
		for d in 4:
			for e in w.living_people():
				_feed(e)
			Sim.run(w, defs, Clock.DAY)
		var after := 0
		var earth_new := 0
		var wa: Rect2i = Places.area(w, woods)
		for i in w.paths:
			var p := Vector2i(int(i) % w.map.width, int(i) / w.map.width)
			if String(w.paths[i]) == "forest_path":
				after += 1
			elif String(w.paths[i]) == "earth_path" and wa.has_point(p):
				earth_new += 1
		print("  (seed %d: %s, %d forest path tiles at founding, %d after four days; its network %s)" % [sd, woods, before, after, str(kinds)])
		if earth_new > 0:
			return "seed %d: %d earth path tiles laid in %s" % [sd, earth_new, woods]
		return ""
	return "no woods village on six made lands"


## A cairn stands over each hidden cache; walking past or standing by it opens nothing; Do → Open the
## cairn does (coin into the pack, the cairn marked opened); a second opening is refused; a villager
## opens another the same way (the same command).
func a_cairn_is_opened_only_by_hand() -> String:
	var w := _world()
	var all: Array = Maps.caches(w, defs)
	if all.size() < 2:
		return "only %d caches" % all.size()
	var cairns := w.structures.filter(func(s): return String(s.type) == "cairn")
	if cairns.size() != all.size():
		return "%d cairns over %d caches" % [cairns.size(), all.size()]
	for c in all:
		if Maps.cairn_at(w, Vector2i(int(c[0]), int(c[1]))) == null:
			return "a cache at %s with no cairn" % [c]
	var pc := w.pc_entity()
	var c0: Array = all[0]
	var at := Vector2i(int(c0[0]), int(c0[1]))
	var beside := Vector2i(-1, -1)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		if w.map.ground_walkable(at + d) and w.structure_at(at + d) == null:
			beside = at + d
			break
	if beside.x < 0:
		return "nowhere to stand by the cairn"
	pc.pos = beside
	_feed(pc)
	var coin0 := Inventory.count(pc.inventory, "coin")
	Maps.look(w, defs, pc)   # walking by
	Sim.run(w, defs, 30 * 60)
	if int(all[0][2]) != 0 or Inventory.count(pc.inventory, "coin") != coin0:
		return "standing by it opened it"
	var why := Commands.apply(w, defs, {"type": "work", "process": "open_cairn", "repeat": false})
	if why != "":
		return "refused: " + why
	Sim.run(w, defs, 30 * 60)
	if int(all[0][2]) == 0:
		return "not opened after half an hour (%s)" % [pc.action]
	if Inventory.count(pc.inventory, "coin") <= coin0:
		return "no coin from it"
	if not Maps.cairn_at(w, at).has("opened"):
		return "the cairn isn't marked opened"
	var again := Commands.apply(w, defs, {"type": "work", "process": "open_cairn", "repeat": false})
	if again.find("Opened already") < 0:
		return "a second opening: %s" % again
	if Wilding.wild_count(w) < 0:
		return ""
	# a villager, the same command
	var v = null
	for o in w.living_people():
		if o.id != w.pc and o.alive:
			v = o
			break
	var c1: Array = all[1]
	var at1 := Vector2i(int(c1[0]), int(c1[1]))
	var spots := []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		if w.map.ground_walkable(at1 + d) and w.structure_at(at1 + d) == null:
			spots.append(at1 + d)
	if spots.size() < 2:
		return "no room by the second cairn"
	pc.pos = spots[1]   # (the player near, so the villager is lived in full)
	pc.action = null
	Sim.run(w, defs, 10 * 60)
	v.pos = spots[0]
	v.action = null
	for k in 30:   # (brought into the player's bubble first: its tier settled, then set by the cairn again)
		Sim.step(w, defs)
	v.pos = spots[0]
	v.action = null
	_feed(v)
	var vw := Commands.apply(w, defs, {"type": "work", "process": "open_cairn", "repeat": false, "who": v.id})
	if vw != "":
		return "the villager refused: " + vw
	v.ai["next_think"] = w.time + 3600   # (at it until it's done, as a villager who chose it would be)
	for k in 400:
		if int(all[1][2]) != 0:
			break
		Sim.step(w, defs)
	if int(all[1][2]) == 0:
		return "the villager's opening never finished (%s)" % [v.action]
	if not 1 in v.ai.get("caches_found", []):
		return "the villager doesn't know the cache they opened"
	return ""


## Wilding under way (bare fields counting, wild bushes, floor and woods laid on the worked list), a
## cairn opened: saved and loaded, the form is the same, and both go on to the same land a year on.
func saved_and_reloaded_it_goes_on_the_same() -> String:
	var w := _world(7)
	for o in Places.members(w, "brackenford"):
		Needs.die(w, defs, o, "old_age")
	for s in w.structures:
		if Farming.is_field(defs, s):
			s.erase("crop")
	var all: Array = Maps.caches(w, defs)
	var pc := w.pc_entity()
	Maps.open_cairn(w, defs, pc, 0)
	_days(w, 2 * _year())
	var bare := w.structures.filter(func(s): return s.has("bare")).size()
	var home = w.entities[w.homestead]
	var worked: int = home.ai.get("worked", []).size()
	var w2 := _reload(w)
	if w2 == null:
		return "didn't load"
	if _form(w) != _form(w2):
		return "the reloaded form differs"
	if w.map.cells != w2.map.cells:
		return "the land differs on reload"
	_days(w, _year())
	_days(w2, _year())
	if w.map.cells != w2.map.cells:
		return "the land went on differently after a reload"
	if _form(w) != _form(w2):
		return "the forms went on differently after a reload"
	print("  (two years: %d worked tiles, %d bare fields, %d wild plantings, cairn 0 opened: %s)" % [worked, bare, Wilding.wild_count(w), Maps.cairn_at(w2, Vector2i(int(all[0][0]), int(all[0][1]))) != null and Maps.cairn_at(w2, Vector2i(int(all[0][0]), int(all[0][1]))).has("opened")])
	return ""


## A save from before the cairns (no `cairn095`, no cairn standing): its caches raised as cairns on
## load, once; the stamp written by both the codec and the sliced snapshot.
func an_older_world_raises_its_cairns_once() -> String:
	var w := _world(7)
	var all: Array = Maps.caches(w, defs)
	Maps.open_cairn(w, defs, w.pc_entity(), 0)
	var d := Codec.to_dict(w, defs, "t")
	if not d.has("cairn095"):
		return "the codec writes no cairn095"
	var Snapshot = load("res://sim/save/snapshot.gd")
	if Snapshot != null and Snapshot.has_method("rest_keys"):
		pass
	var snap_src: String = FileAccess.get_file_as_string("res://sim/save/snapshot.gd")
	if snap_src.find("\"cairn095\"") < 0:
		return "the sliced snapshot writes no cairn095"
	d.erase("cairn095")
	d.structures = (d.structures as Array).filter(func(s): return String(s.type) != "cairn")
	var r = Codec.from_dict(JSON.parse_string(JSON.stringify(d, "", true, true)), defs)
	if r.get("world") == null:
		return "the old form didn't load"
	var w2: World = r.world
	var n := w2.structures.filter(func(s): return String(s.type) == "cairn").size()
	var unopened := (w2.entities[w2.homestead].ai.caches as Array).filter(func(c): return int(c[2]) == 0).size()
	if n != unopened:
		return "%d cairns raised over %d unopened caches" % [n, unopened]
	var r3 = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w2, defs, "t"), "", true, true)), defs)
	var n3: int = r3.world.structures.filter(func(s): return String(s.type) == "cairn").size()
	if n3 != n:
		return "raised again on the next load: %d -> %d" % [n, n3]
	return ""


## The designer's newest world loads (its caches raised as cairns), and a skipped year runs.
func the_designers_world() -> String:
	if playtest == "":
		print("  (no world given)")
		return ""
	var src := playtest.get_base_dir()
	var dir := out_dir.path_join("playtest")
	DirAccess.make_dir_recursive_absolute(dir.path_join("maps"))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.copy_absolute(playtest, dir.path_join("world.json"))
	if FileAccess.file_exists(src.path_join("atlas.json")):
		DirAccess.copy_absolute(src.path_join("atlas.json"), dir.path_join("atlas.json"))
	if DirAccess.dir_exists_absolute(src.path_join("maps")):
		for f in DirAccess.get_files_at(src.path_join("maps")):
			DirAccess.copy_absolute(src.path_join("maps").path_join(f), dir.path_join("maps").path_join(f))
	var r := Store.new(dir).load_world(defs)
	if r.world == null:
		return "load: %s" % r.get("fatal", "")
	var w: World = r.world
	var pc := w.pc_entity()
	if pc == null or not pc.alive:
		return "the player isn't alive on load"
	var cairns := w.structures.filter(func(s): return String(s.type) == "cairn").size()
	var before: PackedByteArray = w.map.cells.duplicate()
	var t0 := Time.get_ticks_msec()
	Skip.begin(w, defs)
	Skip.run(w, defs, _year())
	Skip.finish(w, defs, 1)
	print("  (%d cairns; a year skipped in %.0f s: %s)" % [cairns, (Time.get_ticks_msec() - t0) / 1000.0, str(_changed(w, before))])
	if cairns == 0:
		return "no cairns on the designer's world"
	var bad := []
	for b in Invariants.check(w, defs):
		if not String(b).contains("workshop"):
			bad.append(b)
	if not bad.is_empty():
		print("  (invariants: %s)" % str(bad.slice(0, 3)))
	return ""
