extends SceneTree
## 0.55 (D): the route grid is patched in place for every change to the ground underfoot, not
## built again (sim/systems/pathing.gd `patch_tiles`): rock quarried to rubble, woods cleared to
## grass, bridges built and taken down, paths laid and taken up. Each scenario compares the grid
## the world goes on with (the very grid it had, never rebuilt) against one built whole from the
## map as it now stands, point by point (solid, and the weight of every open point) and route by
## route (the same tiles from a few hundred starts to as many ends around the changes).
## tests/test_route055.py runs it:
##   godot --headless --path game --script res://tools/check_route055.gd
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Work := preload("res://sim/systems/work.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Bridges := preload("res://sim/systems/bridges.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only: String = Args.parse().get("only", "")
	var failed := 0
	for name in ["worked_ground_is_patched_not_rebuilt", "bridges_built_and_taken_down", "paths_over_worked_ground_and_bridges",
			"another_world_in_the_old_state_builds_its_own", "a_reload_routes_the_same"]:
		if only != "" and not name in only.split(","):
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	Pathing._grids.clear()
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", false)
	w._defs = defs
	return w


## Tiles of a terrain within `r` of `at`, nearest first (row order within a ring's distance).
func _tiles_of(w: World, terrain: String, at: Vector2i, r: int, n: int) -> Array:
	var out := []
	for d in range(0, r):
		for y in range(at.y - d, at.y + d + 1):
			for x in range(at.x - d, at.x + d + 1):
				if maxi(absi(x - at.x), absi(y - at.y)) != d:
					continue
				var p := Vector2i(x, y)
				if w.map.in_bounds(p) and w.map.terrain_at(p) == terrain and w.structure_at(p) == null:
					out.append(p)
					if out.size() >= n:
						return out
	return out


## "" if the grid `g` is the grid a whole build of the map gives, point for point, and finds the
## same routes between `pairs` of tiles around `near`.
func _same(w: World, g: AStarGrid2D, near: Array, what: String) -> String:
	var b := Pathing.build(w.map)
	var m = w.map
	for y in m.height:
		for x in m.width:
			var p := Vector2i(x, y)
			var s := g.is_point_solid(p)
			if s != b.is_point_solid(p):
				return "%s: %s solid %s in the patched grid, %s built whole" % [what, p, s, not s]
			if not s and absf(g.get_point_weight_scale(p) - b.get_point_weight_scale(p)) > 0.0:
				return "%s: %s weighs %s patched, %s built whole" % [what, p, g.get_point_weight_scale(p), b.get_point_weight_scale(p)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	var routes := 0
	for k in 300:
		var c: Vector2i = near[k % near.size()]
		var a := c + Vector2i(rng.randi_range(-30, 30), rng.randi_range(-30, 30))
		var z := c + Vector2i(rng.randi_range(-30, 30), rng.randi_range(-30, 30))
		if not m.in_bounds(a) or not m.in_bounds(z) or g.is_point_solid(a) or g.is_point_solid(z):
			continue
		var r1: Array = g.get_id_path(a, z)
		var r2: Array = b.get_id_path(a, z)
		if r1 != r2:
			return "%s: %s to %s goes %d tiles patched, %d built whole" % [what, a, z, r1.size(), r2.size()]
		routes += 1
	if routes < 100:
		return "%s: only %d routes compared" % [what, routes]
	return ""


func _bridge_site(w: World, near: Vector2i) -> Dictionary:
	var best := {}
	var best_d := 1 << 30
	for y in range(near.y - 40, near.y + 40):
		for x in range(near.x - 40, near.x + 40):
			var a := Vector2i(x, y)
			if not (w.map.walkable(a) and Bridges.water(w, a + Vector2i(1, 0)) and Bridges.water(w, a + Vector2i(2, 0)) and w.map.walkable(a + Vector2i(3, 0))):
				continue
			if w.structure_at(a) != null or w.structure_at(a + Vector2i(3, 0)) != null:
				continue
			var d := (a - near).length_squared()
			if d < best_d:
				best = {"west": a, "tiles": [a + Vector2i(1, 0), a + Vector2i(2, 0)], "east": a + Vector2i(3, 0)}
				best_d = d
	return best


# --- scenarios ----------------------------------------------------------------------------

func worked_ground_is_patched_not_rebuilt() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g0 := Pathing.grid(w.map)
	var rocks := _tiles_of(w, "rock", pc.pos, 120, 12)
	if rocks.size() < 6:
		return "rock to quarry near the start: %d" % rocks.size()
	for p: Vector2i in rocks:
		Work.work_out(w, defs, p)   # rock -> rubble: walkable at last, slow
	if w.map.terrain_at(rocks[0]) != "rubble":
		return "quarried rock is rubble: %s" % w.map.terrain_at(rocks[0])
	var g1 := Pathing.grid(w.map)
	if not is_same(g0, g1):
		return "the grid was built again for quarried rock"
	var msg := _same(w, g1, rocks, "quarried")
	if msg != "":
		return msg
	var woods := _tiles_of(w, "forest", pc.pos, 60, 12)
	for p: Vector2i in woods:
		Work.work_out(w, defs, p, "grass")   # woods cleared (a stump grubbed out): quicker underfoot
	if not is_same(g0, Pathing.grid(w.map)):
		return "the grid was built again for cleared woods"
	return _same(w, g0, woods + rocks, "cleared")


func bridges_built_and_taken_down() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g0 := Pathing.grid(w.map)
	var cross := _bridge_site(w, pc.pos)
	if cross.is_empty():
		return "no crossing near the start"
	var long := Pathing.find(w.map, cross.west, cross.east).size()
	var built := []
	for t in cross.tiles:
		var s: Dictionary = w.add_structure(defs, "timber_bridge", t, 0.0)
		s["axis"] = "x"
		built.append(s)
	if not is_same(g0, Pathing.grid(w.map)):
		return "the grid was built again for a bridge"
	var short := Pathing.find(w.map, cross.west, cross.east).size()
	if short != 3 or long <= 3:
		return "across the bridge in three steps: %d (round %d)" % [short, long]
	var msg := _same(w, g0, cross.tiles, "a bridge built")
	if msg != "":
		return msg
	pc.pos = cross.west
	if Dismantle.dismantle(w, defs, pc, built[0]) != "":
		return "taken down from the bank"
	if w.map.walkable(cross.tiles[0]):
		return "taken down, the water is water again"
	if not is_same(g0, Pathing.grid(w.map)):
		return "the grid was built again for a bridge taken down"
	msg = _same(w, g0, cross.tiles, "half a bridge taken down")
	if msg != "":
		return msg
	pc.pos = cross.east
	var why: String = Dismantle.dismantle(w, defs, pc, built[1])
	if why != "":
		return "the other half taken down from the far bank: %s" % why
	if w.map.bridge_sig != "":
		return "no bridges left: %s" % w.map.bridge_sig
	if Pathing.find(w.map, cross.west, cross.east).size() != long:
		return "the long way round again: %d against %d" % [Pathing.find(w.map, cross.west, cross.east).size(), long]
	return _same(w, Pathing.grid(w.map), cross.tiles, "the bridge gone")


func paths_over_worked_ground_and_bridges() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g0 := Pathing.grid(w.map)
	var cross := _bridge_site(w, pc.pos)
	for t in cross.tiles:
		w.add_structure(defs, "timber_bridge", t, 0.0)["axis"] = "x"
	var woods := _tiles_of(w, "forest", pc.pos, 60, 6)
	for p: Vector2i in woods:
		Work.work_out(w, defs, p, "grass")
	var laid := []
	for p: Vector2i in woods + [cross.west, cross.east]:
		if Paths.ground_ok(w, p):
			Paths.set_kind(w, defs, p, "stone_path")
			laid.append(p)
	if laid.size() < 4:
		return "paths laid: %d" % laid.size()
	if not is_same(g0, Pathing.grid(w.map)):
		return "the grid was built again"
	var msg := _same(w, g0, laid + cross.tiles, "paths laid")
	if msg != "":
		return msg
	for p: Vector2i in laid:
		Paths.set_kind(w, defs, p, "")
	if w.map.path_sig != "":
		return "no paths left: %s" % w.map.path_sig
	return _same(w, Pathing.grid(w.map), laid, "paths taken up")


## Two worlds in one state share a grid; one changes and takes it; the other's is built for
## it as it was (the old state's, untouched).
func another_world_in_the_old_state_builds_its_own() -> String:
	var w := _world()
	var w2 = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs).world
	if w2 == null:
		return "the copy loads"
	w2._defs = defs
	var g := Pathing.grid(w.map)
	if not is_same(g, Pathing.grid(w2.map)):
		return "two worlds in one state share a grid"
	var rocks := _tiles_of(w, "rock", w.pc_entity().pos, 120, 4)
	for p: Vector2i in rocks:
		Work.work_out(w, defs, p)
	if not is_same(g, Pathing.grid(w.map)):
		return "the world that changed keeps the grid"
	var g2 := Pathing.grid(w2.map)
	if is_same(g, g2):
		return "the copy in the old state still had the changed grid"
	if not g2.is_point_solid(rocks[0]):
		return "the copy's rock is still rock"
	var msg := _same(w2, g2, rocks, "the copy")
	if msg != "":
		return msg
	return _same(w, g, rocks, "the changed world")


## A world saved after its ground, bridges and paths changed loads to the same routes (built
## whole, from the save) as the patched grid of the world it was saved from.
func a_reload_routes_the_same() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var rocks := _tiles_of(w, "rock", pc.pos, 120, 6)
	Pathing.grid(w.map)
	for p: Vector2i in rocks:
		Work.work_out(w, defs, p)
	var cross := _bridge_site(w, pc.pos)
	for t in cross.tiles:
		w.add_structure(defs, "timber_bridge", t, 0.0)["axis"] = "x"
	var patched := Pathing.grid(w.map)
	var w2 = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs).world
	if w2 == null:
		return "the save loads"
	w2._defs = defs
	var whole := Pathing.build(w2.map)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var near: Array = rocks + cross.tiles
	for k in 300:
		var c: Vector2i = near[k % near.size()]
		var a := c + Vector2i(rng.randi_range(-30, 30), rng.randi_range(-30, 30))
		var z := c + Vector2i(rng.randi_range(-30, 30), rng.randi_range(-30, 30))
		if not w.map.in_bounds(a) or not w.map.in_bounds(z) or patched.is_point_solid(a) or patched.is_point_solid(z):
			continue
		if patched.get_id_path(a, z) != whole.get_id_path(a, z):
			return "%s to %s: the patched grid and the reloaded world's differ" % [a, z]
	return ""
