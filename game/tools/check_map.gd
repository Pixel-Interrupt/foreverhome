extends SceneTree
## The land grows (Slice 7, docs/SLICE7_PLAN.md "E"): the map is bigger, and nothing that
## existed has moved. The old 256 x 256 region is byte-identical; every place, structure,
## person and gate can be walked to from the homestead; Eastmere is in a fresh world and
## arrives exactly once in a world saved before it; away from the player it is a settlement
## (tier 2). tests/test_map.py runs it.
##   godot --headless --path game --script res://tools/check_map.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

## The region worlds already stand on: its size, and the SHA-256 of its 256 rows (each
## followed by a newline) as committed since 0.25: Vertical Slice 1's region plus its frayed east and south edge strips and the two
## stretches of road that join it to the new land (tests/test_map.py holds that nothing
## else differs from what the generator's build_old() draws). Never update this.
const OLD := 256
const OLD_SHA := "586ecde4b480c3b4865db4923ccf2d183f4afff113187dd3fe225f0b28ebba88"
## What stood on the map before it grew: [type, x, y]. These may never move.
const OLD_STRUCTURES := [["hut", 46, 124], ["campfire", 51, 127], ["hut", 197, 116], ["hut", 206, 113], ["hut", 213, 119],
	["hut", 199, 126], ["hut", 209, 127], ["campfire", 205, 122], ["hut", 77, 71], ["field", 193, 123], ["field", 197, 123],
	["pen", 201, 115], ["forge", 215, 124]]
const OLD_PLACES := {"homestead": [40, 118, 21, 21], "brackenford": [190, 111, 31, 23], "hermitage": [72, 66, 13, 13]}
const OLD_PEOPLE := {"hale": [48, 129, 47, 125], "tamsin": [53, 130, 48, 125], "orrin": [204, 125, 198, 117],
	"bree": [201, 121, 207, 114], "maud": [80, 74, 78, 72]}  # pos, bed
const EASTMERE := ["Wynn", "Aldith", "Corbin"]

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_old_region_is_unchanged", "what_stood_there_still_stands_there", "the_map_is_the_size_planned",
			"everything_can_be_walked_to", "the_route_grid_is_the_map", "nothing_stands_on_ground_nobody_can_walk", "the_gates_are_roads_at_the_edge",
			"eastmere_is_rich_in_reeds_and_poor_in_wood", "the_south_is_far_from_anyone",
			"a_fresh_world_has_eastmere", "eastmere_is_a_settlement_from_home", "eastmere_lives_through_a_week_away",
			"a_v11_world_gains_eastmere_once", "a_v12_world_gains_eastmere_once"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	return w


func _meta() -> Dictionary:
	return defs.maps[defs.config.start.map].meta


func _rows() -> PackedStringArray:
	return defs.maps[defs.config.start.map].rows


func _named(w: World, name: String) -> Array:
	var out := []
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			out.append(w.entities[id])
	return out


func the_old_region_is_unchanged() -> String:
	var rows := _rows()
	if rows.size() < OLD or rows[0].length() < OLD:
		return "the map is smaller than the old region"
	var text := ""
	for y in OLD:
		text += rows[y].substr(0, OLD) + "\n"
	var sha := text.sha256_text()
	return "" if sha == OLD_SHA else "the first %d x %d tiles differ from the region worlds already stand on (sha %s)" % [OLD, OLD, sha]


func what_stood_there_still_stands_there() -> String:
	var m := _meta()
	for i in OLD_STRUCTURES.size():
		var want: Array = OLD_STRUCTURES[i]
		var s: Dictionary = m.structures[i]
		if s.type != want[0] or int(s.pos[0]) != want[1] or int(s.pos[1]) != want[2]:
			return "structure %d should still be a %s at (%d, %d)" % [i, want[0], want[1], want[2]]
	if m.spawn != [50, 130] and m.spawn != [50.0, 130.0]:
		return "the spawn moved to %s" % [m.spawn]
	var places := {}
	for p in m.places:
		places[p.id] = p.area
	for id in OLD_PLACES:
		var a: Array = places.get(id, [])
		if a.size() != 4 or Rect2i(a[0], a[1], a[2], a[3]) != Rect2i(OLD_PLACES[id][0], OLD_PLACES[id][1], OLD_PLACES[id][2], OLD_PLACES[id][3]):
			return "%s's area changed" % id
	var people := {}
	for p in m.people:
		people[p.id] = [int(p.pos[0]), int(p.pos[1]), int(p.bed[0]), int(p.bed[1])]
	for id in OLD_PEOPLE:
		if people.get(id, []) != OLD_PEOPLE[id]:
			return "%s's place or bed changed" % id
	return ""


func the_map_is_the_size_planned() -> String:
	var w := _world()
	if w.map.width != 384 or w.map.height != 320:
		return "the map is %d x %d, not 384 x 320" % [w.map.width, w.map.height]
	return "" if w.map.place_at(Vector2i(318, 124)).get("id", "") == "eastmere" else "Eastmere's green should be at (318, 124)"


## A walkable tile touching a rectangle (a structure's footprint), nearest its top-left.
func _beside(w: World, r: Rect2i) -> Vector2i:
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var p := Vector2i(x, y)
			if not r.has_point(p) and w.map.walkable(p):
				return p
	return Vector2i(-1, -1)


func _reach(w: World, to: Vector2i) -> bool:
	return to == w.map.spawn or not Pathing.find(w.map, w.map.spawn, to).is_empty()


func everything_can_be_walked_to() -> String:
	var w := _world()
	var m := _meta()
	for s in m.structures:
		var fp: Array = defs.get_def("structures", s.type).footprint
		var at := _beside(w, Rect2i(s.pos[0], s.pos[1], fp[0], fp[1]))
		if at.x < 0 or not _reach(w, at):
			return "the %s at %s can't be reached from the homestead" % [s.type, s.pos]
	for p in m.places:
		var r := Rect2i(p.area[0], p.area[1], p.area[2], p.area[3])
		if not _reach(w, r.get_center()) and not _reach(w, _beside(w, Rect2i(r.get_center(), Vector2i.ONE))):
			return "%s can't be reached from the homestead" % p.id
	for p in m.people:
		if not _reach(w, Vector2i(p.pos[0], p.pos[1])):
			return "%s can't be reached from the homestead" % p.id
	for gt in w.map.gates:
		if not _reach(w, gt.pos):
			return "the %s gate can't be reached from the homestead" % gt.id
	# And the gates from each other and from Eastmere: a traveller walks gate to village to gate.
	if Pathing.find(w.map, w.map.gate_pos("east"), Vector2i(318, 125)).is_empty():
		return "no way from the east gate to Eastmere"
	if Pathing.find(w.map, w.map.gate_pos("south"), w.map.gate_pos("east")).is_empty():
		return "no way from the south gate to the east gate"
	# Every corner of the new land: no walkable pocket bigger than a few tiles is cut off.
	var cut := 0
	var seen := PackedByteArray()
	seen.resize(w.map.width * w.map.height)
	var queue: Array[Vector2i] = [w.map.spawn]
	seen[w.map.spawn.y * w.map.width + w.map.spawn.x] = 1
	while not queue.is_empty():
		var p: Vector2i = queue.pop_back()
		for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + off
			if w.map.walkable(q) and seen[q.y * w.map.width + q.x] == 0:
				seen[q.y * w.map.width + q.x] = 1
				queue.append(q)
	for y in w.map.height:
		for x in w.map.width:
			if (x >= OLD or y >= OLD) and w.map.walkable(Vector2i(x, y)) and seen[y * w.map.width + x] == 0:
				cut += 1
	return "" if cut <= 40 else "%d walkable tiles of the new land can't be reached" % cut


## The route grid is filled a run of terrain at a time (Pathing.grid): every tile must
## still be solid exactly when it can't be walked, and weigh what its terrain costs.
func the_route_grid_is_the_map() -> String:
	var w := _world()
	var g: AStarGrid2D = Pathing.grid(w.map)
	for y in w.map.height:
		for x in w.map.width:
			var p := Vector2i(x, y)
			if g.is_point_solid(p) == w.map.walkable(p):
				return "the grid and the map disagree about walking on %s" % p
			if w.map.walkable(p) and not is_equal_approx(g.get_point_weight_scale(p), w.map.move_cost(p)):
				return "the grid weighs %s %.2f, the map %.2f" % [p, g.get_point_weight_scale(p), w.map.move_cost(p)]
	# The homestead to Brackenford is the walk it always was: along the track, over the ford.
	var route: Array = Pathing.find(w.map, Vector2i(54, 128), Vector2i(192, 120))
	return "" if route.size() >= 138 and route.size() <= 150 else "the old road is %d steps" % route.size()


func nothing_stands_on_ground_nobody_can_walk() -> String:
	var w := _world()
	for s in w.structures:
		var fp: Array = defs.get_def("structures", s.type).footprint
		for dy in fp[1]:
			for dx in fp[0]:
				var p := Vector2i(s.pos[0] + dx, s.pos[1] + dy)
				if not w.map.walkable(p) or w.map.has_tag(p, "water"):
					return "the %s at %s stands on %s" % [s.type, s.pos, w.map.terrain_at(p)]
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.pos != null and not w.map.walkable(e.pos):
			return "%s stands on %s" % [e.name, w.map.terrain_at(e.pos)]
		if e.kind == "person" and e.bed != null and w.structure_at(e.bed) == null:
			return "%s's bed isn't in a hut" % e.name
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "a fresh world should pass its invariants: %s" % p


func the_gates_are_roads_at_the_edge() -> String:
	var w := _world()
	if w.map.gates.size() != 2:
		return "the map should have two gates (has %d)" % w.map.gates.size()
	var east: Vector2i = w.map.gate_pos("east")
	var south: Vector2i = w.map.gate_pos("south")
	if east.x != w.map.width - 1 or south.y != w.map.height - 1:
		return "the east gate should be on the east edge and the south gate on the south edge (%s, %s)" % [east, south]
	for gt in w.map.gates:
		if w.map.terrain_at(gt.pos) != "path":
			return "the %s gate should be a path tile (is %s)" % [gt.id, w.map.terrain_at(gt.pos)]
	# The east road is the way in: the walk from the gate to Eastmere's green crosses the ford
	# (the mere's outflow can't be crossed anywhere else) and is hardly longer than a straight line.
	var route: Array = Pathing.find(w.map, east, Vector2i(329, 124))
	var forded := false
	for p in route:
		if w.map.terrain_at(p) == "ford":
			forded = true
	if route.is_empty() or not forded or route.size() > 60:
		return "the way from the east gate to Eastmere should be the road over the ford (%d steps, forded %s)" % [route.size(), forded]
	return "" if w.map.gate_pos("north") == Vector2i(-1, -1) else "a gate the map doesn't have should be (-1, -1)"


func _count_near(w: World, c: Vector2i, r: int, tag: String) -> int:
	var n := 0
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			if w.map.has_tag(Vector2i(x, y), tag):
				n += 1
	return n


func eastmere_is_rich_in_reeds_and_poor_in_wood() -> String:
	var w := _world()
	var here := Vector2i(318, 124)
	var there := Vector2i(205, 122)
	var reeds := _count_near(w, here, 25, "reeds")
	var wood := _count_near(w, here, 25, "forest")
	print("  within 25 tiles: Eastmere %d reeds, %d forest; Brackenford %d reeds, %d forest" % [reeds, wood,
		_count_near(w, there, 25, "reeds"), _count_near(w, there, 25, "forest")])
	if reeds < 3 * _count_near(w, there, 25, "reeds"):
		return "Eastmere should have far more reeds than Brackenford"
	if wood < 12 or wood * 3 > 2 * _count_near(w, there, 25, "forest"):
		return "Eastmere should have some wood, and no more than two-thirds of Brackenford's"
	var hut = w.structure_at(Vector2i(311, 118))
	if hut == null or Inventory.count(hut.storage, "thatch") < 30 or Inventory.count(hut.storage, "reed_cape") < 2:
		return "the weaver's store should hold thatch and capes"
	return ""


func the_south_is_far_from_anyone() -> String:
	var w := _world()
	var glade := Vector2i(150, 290)
	if not w.map.walkable(glade) or w.map.has_tag(glade, "forest"):
		return "the glade should be open ground"
	if _count_near(w, glade, 30, "forest") < 2400:
		return "the south should be deep forest (%d forest tiles round the glade)" % _count_near(w, glade, 30, "forest")
	for p in w.map.places:
		var r: Rect2i = p.area
		if Vector2(r.get_center()).distance_to(Vector2(glade)) < 100.0:
			return "the glade is too near %s to be wolves' country" % p.id
	return ""


func _has_eastmere_once(w: World, slack := 0) -> String:
	if not w.place_ids.has("eastmere"):
		return "there should be a place entity for Eastmere"
	var area := Places.area(w, "eastmere").grow(slack)
	for name in EASTMERE:
		var who := _named(w, name)
		if who.size() != 1:
			return "there should be one %s (there are %d)" % [name, who.size()]
		if Places.home_id(w, who[0]) != "eastmere" or not area.has_point(who[0].pos):
			return "%s should live in Eastmere and be there" % name
		var homes := 0
		for b in w.bonds:
			if b.type == "home" and int(b.a) == who[0].id:
				homes += 1
		if homes != 1:
			return "%s should have one home bond (has %d)" % [name, homes]
	var counts := {}
	for s in w.structures:
		if area.has_point(Vector2i(s.pos[0], s.pos[1])):
			counts[s.type] = int(counts.get(s.type, 0)) + 1
	# 0.54: and its sheep's pen and its loom (map structures; an older world gains them on load,
	# once: check_cloth054's older_worlds_gain_the_flock covers the flock itself)
	if counts != {"hut": 2, "campfire": 1, "field": 2, "drying_rack": 1, "pen": 1, "loom": 1}:
		return "Eastmere should have two huts, a fire, two fields, a rack, a pen and a loom (has %s)" % counts
	var a = w.structure_at(Vector2i(311, 118))
	var b = w.structure_at(Vector2i(322, 119))
	if Inventory.count(a.storage, "thatch") != 40 or Inventory.count(a.storage, "coin") != 8 or Inventory.count(b.storage, "dried_mushrooms") != 24:
		return "Eastmere's stores should be stocked once (thatch %d, coin %d, mushrooms %d)" % [Inventory.count(a.storage, "thatch"),
			Inventory.count(a.storage, "coin"), Inventory.count(b.storage, "dried_mushrooms")]
	var aldith = _named(w, "Aldith")[0]
	var corbin = _named(w, "Corbin")[0]
	var wynn = _named(w, "Wynn")[0]
	var family := 0
	var friends := 0
	for bd in w.bonds:
		if bd.type == "parent" and int(bd.a) == aldith.id and int(bd.b) == corbin.id:
			family += 1
		if bd.type == "friend" and int(bd.a) == wynn.id and int(bd.b) == aldith.id:
			friends += 1
	if family != 1 or friends != 1:
		return "Aldith should be Corbin's mother and Wynn's friend, once each (%d, %d)" % [family, friends]
	if not is_equal_approx(float(w.opinions.get(Vector2i(aldith.id, corbin.id), 0.0)), 65.0) or not w.opinions.has(Vector2i(corbin.id, w.pc)):
		return "Eastmere's opinions should be set"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "the world should pass its invariants: %s" % p


func a_fresh_world_has_eastmere() -> String:
	var w := _world()
	var msg := _has_eastmere_once(w)
	if msg != "":
		return msg
	if _named(w, "Hale").size() != 1 or _named(w, "Orrin").size() != 1 or _named(w, "Maud").size() != 1:
		return "the old cast should be there once each"
	return "" if w.structures.size() == _meta().structures.size() else "a fresh world should have exactly the map's structures"


func eastmere_is_a_settlement_from_home() -> String:
	var w := _world()
	w.checks = true
	Sim.run(w, defs, Clock.HOUR)
	for name in EASTMERE:
		if _named(w, name)[0].tier < 2:   # (0.49: tier 3, as far as it is)
			return "%s should be away while the player is at home" % name
	# Standing in Eastmere they are in the bubble, and Brackenford isn't.
	w.pc_entity().pos = Vector2i(318, 126)
	Sim.run(w, defs, Clock.HOUR)
	for name in EASTMERE:
		var e = _named(w, name)[0]
		if e.tier != 1 or not w.map.walkable(e.pos):
			return "%s should be in the bubble when the player is in Eastmere" % name
	if _named(w, "Orrin")[0].tier != 2:
		return "Brackenford should be a settlement seen from Eastmere"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants after moving between tiers: %s" % p


func eastmere_lives_through_a_week_away() -> String:
	var w := _world()
	w.checks = true
	var pc := w.pc_entity()
	for d in 7 * 24:
		Sim.run(w, defs, Clock.HOUR)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
	for name in EASTMERE:
		var e = _named(w, name)[0]
		if not e.alive:
			return "%s died in the first week" % name
		if e.needs.food < 30.0 or e.needs.water < 30.0:
			return "%s is going without (food %.0f, water %.0f)" % [name, e.needs.food, e.needs.water]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants after a week: %s" % p


func _gains_once(file: String) -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join(file), defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	var msg := _has_eastmere_once(w)
	if msg != "":
		return "an older world should gain Eastmere on load: " + msg
	if w.map.width != 768 or w.map_id != "grown_region" or not w.map.walkable(w.pc_entity().pos):   # (0.56: an older world moves to the map grown round this one: check_map056)
		return "the old world should wake up on the bigger map, its player where they stood"
	w.checks = true
	Sim.run(w, defs, Clock.HOUR)
	# Saved and loaded again, nothing is placed twice.
	var dir := ProjectSettings.globalize_path("user://check_map_tmp")
	var s := Store.new(dir)
	s.wipe()
	s.save(w, defs, "t")
	var r2 := s.load_world(defs)
	s.wipe()
	if r2.world == null:
		return r2.fatal
	msg = _has_eastmere_once(r2.world, 30)   # 0.37: an hour on, they may be out fetching water or wood
	if msg != "":
		return "after a second load: " + msg
	if r2.world.structures.size() != w.structures.size() or r2.world.entities.size() != w.entities.size() or r2.world.bonds.size() != w.bonds.size():
		return "a second load shouldn't place Eastmere again"
	return ""


func a_v11_world_gains_eastmere_once() -> String:
	return _gains_once("v11_conditions_owner.json")


func a_v12_world_gains_eastmere_once() -> String:
	return _gains_once("v12_far.json")
