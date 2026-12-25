extends SceneTree
## 0.62.1 (a trader's road): no walk is planned further ahead than `Roads.REACH` (systems/roads.gd).
##   short_routes_are_the_search_they_were  a route within REACH is `Pathing.find`'s, tile for tile
##                                          (and with tiles closed, `find_avoiding`'s), and so is a
##                                          walk by hand to anywhere within it
##   no_way_is_the_same_answer              where the whole search finds no way the stages find none,
##                                          and where it finds one they find one
##   a_long_way_is_walked_to_its_end        stage after stage, every far pair is reached, the way no
##                                          dearer than the whole search's by much
##   the_lie_patched_is_the_lie_read_afresh rock quarried, woods cleared, bridges built and taken
##                                          down, paths laid and worn away, in a lie already read:
##                                          the same regions, links and graph as a fresh reading of
##                                          the map as it stands, and the same waypoints
##   a_traders_road_holds_its_budget        the player's world (`--playtest FILE`): the trader's
##                                          departure in the bubble and every hour of the road
##                                          away inside a budget (bench_route0621's cases)
## tests/test_route0621.py runs it:
##   godot --headless --path game --script res://tools/check_route0621.gd [-- --playtest FILE]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Roads := preload("res://sim/systems/roads.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Work := preload("res://sim/systems/work.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Bridges := preload("res://sim/systems/bridges.gd")
const Commands := preload("res://sim/core/commands.gd")
const Bench := preload("res://tools/bench_route0621.gd")
const Args := preload("res://tools/args.gd")

## Budgets for the player's world (the dev PC, loaded by other suites: generous). Before 0.62.1 the
## departure was ~2,400 ms and the worst hour away ~640 ms there.
const BUDGET_ACT := 250.0
const BUDGET_HOUR := 120.0

var defs: Defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var only: String = args.get("only", "")
	playtest = String(args.get("playtest", ""))
	var failed := 0
	for name in ["short_routes_are_the_search_they_were", "no_way_is_the_same_answer", "a_long_way_is_walked_to_its_end",
			"the_lie_patched_is_the_lie_read_afresh", "a_traders_road_holds_its_budget"]:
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


func _walkable_near(w: World, rng: RandomNumberGenerator, c: Vector2i, r: int) -> Vector2i:
	for k in 40:
		var p := c + Vector2i(rng.randi_range(-r, r), rng.randi_range(-r, r))
		if w.map.walkable(p):
			return p
	return Vector2i(-1, -1)


func _cost(w: World, path: Array, from: Vector2i) -> float:
	var c := 0.0
	var p := from
	for q: Vector2i in path:
		c += Vector2(q - p).length() * w.map.move_cost(q)
		p = q
	return c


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


## The far pairs of a world: its places' middles and its gates, every way round.
func _far_pairs(w: World) -> Array:
	var pts := []
	for pl in w.map.places:
		var c: Vector2i = (pl.area as Rect2i).get_center()
		var p := c
		var rng := RandomNumberGenerator.new()
		rng.seed = c.x * 1000 + c.y
		if not w.map.walkable(p):
			p = _walkable_near(w, rng, c, 4)
		if p.x >= 0:
			pts.append(p)
	for g in w.map.gates:
		if w.map.walkable(g.pos):
			pts.append(g.pos)
	var out := []
	for a: Vector2i in pts:
		for b: Vector2i in pts:
			if a != b and Roads.octile(a, b) > Roads.REACH:
				out.append([a, b])
	return out


# --- scenarios ----------------------------------------------------------------------------

func short_routes_are_the_search_they_were() -> String:
	var w := _world()
	var rng := RandomNumberGenerator.new()
	rng.seed = 621
	var n := 0
	var closed_n := 0
	for k in 600:
		var a := Vector2i(rng.randi_range(0, w.map.width - 1), rng.randi_range(0, w.map.height - 1))
		if not w.map.walkable(a):
			continue
		var z := _walkable_near(w, rng, a, Roads.REACH)
		if z.x < 0 or Roads.octile(a, z) > Roads.REACH:
			continue
		var plain := Pathing.find(w.map, a, z)
		if Roads.stage(w.map, a, z) != plain:
			return "%s to %s: the stage is not the search (%d tiles against %d)" % [a, z, Roads.stage(w.map, a, z).size(), plain.size()]
		n += 1
		if plain.size() > 6:   # a few tiles of the way closed, as Doors.route closes a hut
			var closed := []
			for d in [-1, 0, 1]:
				closed.append(plain[plain.size() / 2] + Vector2i(d, 0))
			if Roads.stage(w.map, a, z, closed) != Pathing.find_avoiding(w.map, a, z, closed):
				return "%s to %s round closed tiles: the stage is not find_avoiding" % [a, z]
			closed_n += 1
	if n < 300 or closed_n < 150:
		return "only %d routes (%d with tiles closed) compared" % [n, closed_n]
	# a walk by hand within REACH is the very route it was
	var pc = w.pc_entity()
	var to := _walkable_near(w, rng, pc.pos, 60)
	var want := Pathing.find(w.map, pc.pos, to)
	if Commands.apply(w, defs, {"type": "walk_to", "x": to.x, "y": to.y}) != "":
		return "a walk by hand refused"
	if pc.action.path.size() != want.size() or pc.action.has("to"):
		return "a walk by hand within reach: %d tiles against %d" % [pc.action.path.size(), want.size()]
	return ""


func no_way_is_the_same_answer() -> String:
	var w := _world()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6210
	var ways := 0
	var none := 0
	for k in 160:
		var a := Vector2i(rng.randi_range(0, w.map.width - 1), rng.randi_range(0, w.map.height - 1))
		var z := Vector2i(rng.randi_range(0, w.map.width - 1), rng.randi_range(0, w.map.height - 1))
		if not w.map.walkable(a) or not w.map.walkable(z) or Roads.octile(a, z) <= Roads.REACH:
			continue
		var whole := not Pathing.find(w.map, a, z).is_empty()
		var staged := not Roads.stage(w.map, a, z).is_empty()
		if whole != staged or Roads.reachable(w.map, a, z) != whole:
			return "%s to %s: the whole search %s a way, the stages %s" % [a, z, "finds" if whole else "finds no", "find one" if staged else "find none"]
		if whole:
			ways += 1
		else:
			none += 1
	# a tile walled in: its own one-tile region joined to nothing
	var pc = w.pc_entity()
	var cell := Vector2i(-1, -1)
	var far := Vector2i(-1, -1)
	for c in [pc.pos, Vector2i(w.map.width / 2, w.map.height / 2), Vector2i(w.map.width / 4, w.map.height / 2)]:
		var open: Array = _tiles_of(w, "grass", c, 30, 1)
		if open.is_empty():
			continue
		cell = open[0]
		for d in [Vector2i(Roads.REACH + 20, 0), Vector2i(-Roads.REACH - 20, 0), Vector2i(0, Roads.REACH + 20), Vector2i(0, -Roads.REACH - 20)]:
			far = _walkable_near(w, rng, cell + d, 20)
			if far.x >= 0 and not Pathing.find(w.map, far, cell).is_empty():
				break
			far = Vector2i(-1, -1)
		if far.x >= 0:
			break
	if far.x < 0:
		return "no open grass to wall in, with a way to it from afar"
	var rocks := []
	for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
		rocks.append(cell + d)
	Roads.lie(w.map, Pathing.grid(w.map))   # read before the wall goes up: the wall comes as a patch
	var old_key := Pathing.key_of(w.map)
	for p: Vector2i in rocks:
		w.map.set_terrain(p, "rock")
	Pathing.patch_tiles(w.map, rocks, old_key)
	if not Pathing.find(w.map, far, cell).is_empty() or not Roads.stage(w.map, far, cell).is_empty() or Roads.reachable(w.map, far, cell):
		return "a walled-in tile has a way to it"
	if ways < 20:
		return "only %d far pairs with a way (%d without)" % [ways, none]
	return ""


func a_long_way_is_walked_to_its_end() -> String:
	var w := _world()
	var pairs := _far_pairs(w)
	if pairs.size() < 6:
		return "only %d far pairs" % pairs.size()
	var whole := 0.0
	var staged := 0.0
	var worst := 0.0
	for pr in pairs:
		var a: Vector2i = pr[0]
		var z: Vector2i = pr[1]
		var full := Pathing.find(w.map, a, z)
		if full.is_empty():
			continue
		var at := a
		var walked := []
		var stages := 0
		while at != z:
			var s := Roads.stage(w.map, at, z)
			if s.is_empty():
				return "%s to %s: no stage from %s" % [a, z, at]
			if s.size() > Roads.STAGE and s[-1] != z:
				return "%s to %s: a stage of %d tiles" % [a, z, s.size()]
			walked.append_array(s)
			at = s[-1]
			stages += 1
			if stages > 100:
				return "%s to %s: still walking after 100 stages" % [a, z]
		var c1 := _cost(w, full, a)
		var c2 := _cost(w, walked, a)
		whole += c1
		staged += c2
		worst = maxf(worst, c2 / c1)
	if staged > whole * 1.05 or worst > 1.35:
		return "the stages' ways cost %.3f of the whole search's (worst %.2f)" % [staged / whole, worst]
	print("  %d far pairs: the stages' ways cost %.4f of the whole search's (worst %.3f)" % [pairs.size(), staged / whole, worst])
	# and a walk by hand far off is the whole way, stage after stage
	var pc = w.pc_entity()
	var far: Array = pairs[0]
	pc.pos = far[0]
	pc.action = null
	if Commands.apply(w, defs, {"type": "walk_to", "x": far[1].x, "y": far[1].y}) != "":
		return "a far walk by hand refused"
	var last = pc.action.path[-1]
	if Vector2i(int(last[0]), int(last[1])) != far[1]:
		return "a far walk by hand stops short at %s" % [last]
	return ""


## "" if the lie of `g` is the lie a fresh reading of the map gives: regions, links, graph points and
## their links, and the waypoints between `n` pairs.
func _same_lie(w: World, g: AStarGrid2D, what: String, n := 300) -> String:
	var L: Dictionary = Roads.lie(w.map, g)
	var g2 := Pathing.build(w.map)
	var F: Dictionary = Roads.lie(w.map, g2)
	if L.regions != F.regions:
		for bi in int(L.blocks):
			if L.regions[bi] != F.regions[bi]:
				return "%s: block %d's regions %s patched, %s read afresh" % [what, bi, L.regions[bi], F.regions[bi]]
	if L.whole != F.whole:
		return "%s: the whole blocks differ" % what
	for bi in int(L.blocks):
		if L.links[bi] != F.links[bi]:
			return "%s: block %d's links %s patched, %s read afresh" % [what, bi, L.links[bi], F.links[bi]]
		if L.whole[bi] == 0:
			var w0: int = w.map.width
			var x0 := (bi % int(L.bw)) * Roads.B
			var y0 := (bi / int(L.bw)) * Roads.B
			for y in range(y0, mini(y0 + Roads.B, w.map.height)):
				for x in range(x0, mini(x0 + Roads.B, w0)):
					if L.label[y * w0 + x] != F.label[y * w0 + x]:
						return "%s: tile %s labelled %d patched, %d afresh" % [what, Vector2i(x, y), L.label[y * w0 + x], F.label[y * w0 + x]]
	var a: AStar2D = L.graph
	var b: AStar2D = F.graph
	var ids_a := a.get_point_ids()
	var ids_b := b.get_point_ids()
	ids_a.sort()
	ids_b.sort()
	if ids_a != ids_b:
		return "%s: %d points patched, %d afresh" % [what, ids_a.size(), ids_b.size()]
	for id in ids_a:
		if a.get_point_position(id) != b.get_point_position(id) or a.get_point_weight_scale(id) != b.get_point_weight_scale(id):
			return "%s: point %d at %s (%s) patched, %s (%s) afresh" % [what, id, a.get_point_position(id), a.get_point_weight_scale(id), b.get_point_position(id), b.get_point_weight_scale(id)]
		var na := a.get_point_connections(id)
		var nb := b.get_point_connections(id)
		na.sort()
		nb.sort()
		if na != nb:
			return "%s: point %d links %s patched, %s afresh" % [what, id, na, nb]
	var rng := RandomNumberGenerator.new()
	rng.seed = 62
	var asked := 0
	for k in n * 3:
		var p := Vector2i(rng.randi_range(0, w.map.width - 1), rng.randi_range(0, w.map.height - 1))
		var q := Vector2i(rng.randi_range(0, w.map.width - 1), rng.randi_range(0, w.map.height - 1))
		if not w.map.walkable(p) or not w.map.walkable(q):
			continue
		if Roads._waypoint(L, p, q, Roads.REACH) != Roads._waypoint(F, p, q, Roads.REACH):
			return "%s: %s to %s heads for %s patched, %s afresh" % [what, p, q, Roads._waypoint(L, p, q, Roads.REACH), Roads._waypoint(F, p, q, Roads.REACH)]
		asked += 1
		if asked >= n:
			break
	return ""


func _bridge_site(w: World, near: Vector2i) -> Dictionary:
	for r in range(10, 200, 10):
		for y in range(near.y - r, near.y + r):
			for x in range(near.x - r, near.x + r):
				var a := Vector2i(x, y)
				if not (w.map.walkable(a) and Bridges.water(w, a + Vector2i(1, 0)) and Bridges.water(w, a + Vector2i(2, 0)) and w.map.walkable(a + Vector2i(3, 0))):
					continue
				if w.structure_at(a) != null or w.structure_at(a + Vector2i(3, 0)) != null:
					continue
				return {"west": a, "tiles": [a + Vector2i(1, 0), a + Vector2i(2, 0)], "east": a + Vector2i(3, 0)}
	return {}


func the_lie_patched_is_the_lie_read_afresh() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g := Pathing.grid(w.map)
	Roads.lie(w.map, g)   # read whole before anything changes
	var rocks := _tiles_of(w, "rock", pc.pos, 200, 24)
	if rocks.size() < 6:
		return "rock to quarry: %d" % rocks.size()
	for p: Vector2i in rocks:
		Work.work_out(w, defs, p)
	var msg := _same_lie(w, Pathing.grid(w.map), "quarried")
	if msg != "":
		return msg
	for p: Vector2i in _tiles_of(w, "forest", pc.pos, 80, 20):
		Work.work_out(w, defs, p, "grass")
	msg = _same_lie(w, Pathing.grid(w.map), "woods cleared")
	if msg != "":
		return msg
	var cross := _bridge_site(w, pc.pos)
	if cross.is_empty():
		return "no crossing to bridge"
	var built := []
	for t in cross.tiles:
		var s: Dictionary = w.add_structure(defs, "timber_bridge", t, 0.0)
		s["axis"] = "x"
		built.append(s)
	msg = _same_lie(w, Pathing.grid(w.map), "a bridge built")
	if msg != "":
		return msg
	var laid := 0
	for p: Vector2i in _tiles_of(w, "grass", pc.pos, 40, 30) + _tiles_of(w, "forest", pc.pos + Vector2i(20, 0), 40, 10):
		Paths.set_kind(w, defs, p, "earth_path" if laid % 2 == 0 else "worn_path")
		laid += 1
	msg = _same_lie(w, Pathing.grid(w.map), "paths laid")
	if msg != "":
		return msg
	var gone := 0
	for i: int in w.paths.keys():
		if gone % 3 == 0:
			Paths.set_kind(w, defs, Vector2i(i % w.map.width, i / w.map.width), "")
		gone += 1
	pc.pos = cross.west
	if Dismantle.dismantle(w, defs, pc, built[0]) != "":
		return "the bridge taken down from the bank"
	msg = _same_lie(w, Pathing.grid(w.map), "paths gone, half a bridge taken down")
	if msg != "":
		return msg
	# and the walls of no_way_is_the_same_answer, in the middle of open ground
	var cell: Vector2i = _tiles_of(w, "grass", pc.pos + Vector2i(-25, 25), 50, 1)[0]
	var ring := []
	for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
		ring.append(cell + d)
	var old_key := Pathing.key_of(w.map)
	for p: Vector2i in ring:
		w.map.set_terrain(p, "rock")
	Pathing.patch_tiles(w.map, ring, old_key)
	return _same_lie(w, Pathing.grid(w.map), "a tile walled in")


func a_traders_road_holds_its_budget() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no player's world: --playtest FILE; skipped)")
		return ""
	var said := []
	for c in ["depart", "arrive", "leave"]:
		var r: Dictionary = Bench.run_case(playtest, c)
		if r.is_empty():
			print("  (no far trader with the player's home on the round in this world; skipped)")
			return ""
		print("  %s: %d calls, mean %.1f ms, worst %.1f ms; %d %s, %d tiles" % [c, r.calls, r.mean, r.worst, r.steps, "stages" if c == "depart" else "hours", r.tiles])
		if not r.arrived:
			said.append("%s never arrived" % c)
		var budget := BUDGET_ACT if c == "depart" else BUDGET_HOUR
		if r.worst > budget:
			said.append("%s's worst call %.0f ms (budget %.0f)" % [c, r.worst, budget])
	return ", ".join(said)
