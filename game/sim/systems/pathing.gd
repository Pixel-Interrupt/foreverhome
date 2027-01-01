extends RefCounted
## Shortest walking routes over a map. 0.91.1 (designer: "villagers four way. animals etc too"):
## moves in the four ways only, north, south, east and west, as the player's pad does (it was 8
## ways, never cutting a corner; a tile a diagonal reached had both its corners open, so the four
## ways reach every tile the eight did); each step weighs the tile walked onto by its move_cost. One grid per map, built once and shared (the map itself never changes); a
## world whose ground has been worked, or that has bridges, has its own (0.35, 0.44), patched
## in place as they change (0.55: `patch_tiles`), never built again for it.

const Map := preload("res://sim/state/map.gd")
const Lazy := preload("res://sim/core/lazy.gd")

static var _grids := {}
const MAX_GRIDS := 6


static func grid(map: Map) -> AStarGrid2D:
	var key := _key(map)
	if _grids.has(key):
		return _grids[key]
	# 0.44: every quarried rock and bridge section makes a new key; keep the few most recent
	# (a grid is a few MB, and a rebuild is cheap next to what piling them up would cost).
	_drop_orphans()
	if _grids.size() >= MAX_GRIDS:
		_grids.erase(_grids.keys()[0])
	var g := build(map)
	_grids[key] = g
	return g


## 1.3 (found by check_traders130's memory: +42 MB a world on a made map, to MAX_GRIDS of them): a
## world with paths keys its grid by its map's instance (Map.path_sig "p<id>"), so once that map is
## freed nothing can ask for its grid again; such grids are let go before another is built.
static func _drop_orphans() -> void:
	for k in _grids.keys():
		var parts := String(k).split("|")
		if parts.size() > 3 and parts[3].begins_with("p"):
			var id := parts[3].substr(1)
			if id.is_valid_int() and not is_instance_id_valid(int(id)):
				_grids.erase(k)


## A grid for the map as it is now, built whole (not kept: `grid` keeps what it builds).
static func build(map: Map) -> AStarGrid2D:
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, map.width, map.height)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER   # 0.91.1: four ways
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	g.update()
	# A row at a time, a run of the same terrain at a time: one call per run rather than per
	# tile (the map grew to 384 x 320 in slice 7, and a call a tile was most of a second).
	var walk: Array = map.walkable_by_terrain()
	var cost: Array = map.cost_by_terrain()
	var cells: PackedByteArray = map.cells
	var w: int = map.width
	for y in map.height:
		var row := y * w
		var x := 0
		while x < w:
			var t: int = cells[row + x]
			var x0 := x
			x += 1
			while x < w and cells[row + x] == t:
				x += 1
			if not walk[t]:
				g.fill_solid_region(Rect2i(x0, y, x - x0, 1), true)
			elif cost[t] != 1.0:
				g.fill_weight_scale_region(Rect2i(x0, y, x - x0, 1), cost[t])
	for i: int in map.edge_costs():   # 1.3 (pit_slow): a pit's edge, slower than its floor (Map._edge)
		g.set_point_weight_scale(Vector2i(i % w, i / w), map.move_cost(Vector2i(i % w, i / w)))
	for b in map.bridged():   # 0.44: what the world's bridges open over the water
		if not walk[cells[b[0].y * w + b[0].x]]:
			g.set_point_solid(b[0], false)
			g.set_point_weight_scale(b[0], b[1])
		else:
			g.set_point_weight_scale(b[0], map.move_cost(b[0]))   # 0.57: a deck over reeds, as Map.move_cost has it
	for i: int in map.walled_tiles():   # 0.95: walls close their tiles to everyone (gates are left open)
		g.set_point_solid(Vector2i(i % w, i / w), true)
		g.set_point_weight_scale(Vector2i(i % w, i / w), 1.0)
	var pcs: Dictionary = map.path_costs()   # 0.53: the world's paths (systems/paths.gd)
	for i: int in pcs:
		var pp := Vector2i(i % w, i / w)
		if not g.is_point_solid(pp):
			g.set_point_weight_scale(pp, map.move_cost(pp))
	for i: int in map.slow_tiles():   # 1.6: a trench (systems/trench.gd)
		var sp := Vector2i(i % w, i / w)
		if not g.is_point_solid(sp):
			g.set_point_weight_scale(sp, map.move_cost(sp))
	return g


## 0.35/0.44/0.53: the grid a map's state has (its ground, its bridges, and its world's paths).
## 0.55: kept on the map (Map.route_key), the long signatures by digest.
static func _key(map: Map) -> String:
	return map.route_key()


## 0.53: a tile's cost changed by a path laid, worn or gone: the map's grid, if it has been
## built, is changed in place (one point), never built again for it. `old_key` is the map's key
## before the change: when its `path_sig` has just come or gone (its first path, its last) the
## grid it had is moved to the new key (no other world's grid differs from it only there; one
## that wanted the old key builds its own when it next asks).
static func patch(map: Map, p: Vector2i, old_key: String) -> void:
	patch_tiles(map, [p], old_key)


## 0.55 (a 4x map: a whole grid was ~0.3 s on the dev PC for every rock quarried, stump grubbed or
## bridge built): every change to what a tile is underfoot is patched in place the same way, the
## ground worked (Work.work_out: rubble, grass), bridges built and taken down
## (World.index_structures) and paths. The grid at `old_key` moves to the map's new key when no
## grid is there yet (the world that had it no longer is in that state; another one still in it
## builds its own when it asks), and each tile is set as `grid` would build it: solid where it
## can't be walked (weight 1, as a solid run leaves it), else the tile's move cost. Exact: a
## point's solidity and weight are all a route reads of it, and `grid` sets each from the very
## same map calls (tools/check_route055.gd compares a patched grid with a built one, point by
## point and route by route).
static func patch_tiles(map: Map, tiles: Array, old_key: String) -> void:
	tiles = map.with_edges(tiles)   # 1.3 (pit_slow): a pit's edge moves with the ground beside it
	var key := _key(map)
	if key != old_key and _grids.has(old_key) and not _grids.has(key):
		_grids[key] = _grids[old_key]
		_grids.erase(old_key)
	var g = _grids.get(key)
	if g == null:
		return
	for p: Vector2i in tiles:
		if not g.is_in_boundsv(p):
			continue
		if map.walkable(p) and not map.walled(p):
			g.set_point_solid(p, false)
			g.set_point_weight_scale(p, map.move_cost(p))
		else:
			g.set_point_solid(p, true)
			g.set_point_weight_scale(p, 1.0)
	if g.has_meta("lie"):   # 0.62.1: the lie of the land read from this grid (systems/roads.gd)
		Lazy.l("res://sim/systems/roads.gd").patched(map, g, tiles)


static func key_of(map: Map) -> String:
	return _key(map)


## The tiles to walk through from `from` to `to`, not counting `from`; [] if there's no way.
static func find(map: Map, from: Vector2i, to: Vector2i) -> Array:
	if not map.walkable(to) or not map.in_bounds(from) or from == to:
		return []
	if map.walled(from):   # 0.95: someone on a wall (climbing in a fight, or a wall raised under them) may step off it
		return find_open(map, from, to, [from])
	var path: Array = grid(map).get_id_path(from, to)
	if path.is_empty():
		return []
	path.remove_at(0)
	return path


## 0.49 (doors): `find` with some walkable tiles closed for this one search (the dwellings
## shut to the walker: systems/doors.gd). The grid is shared, so they are opened again at once;
## a tile already solid is left as it was.
static func find_avoiding(map: Map, from: Vector2i, to: Vector2i, closed: Array) -> Array:
	if not map.walkable(to) or not map.in_bounds(from) or from == to:
		return []
	var g := grid(map)
	var shut := []
	for p: Vector2i in closed:
		if p != from and p != to and g.is_in_boundsv(p) and not g.is_point_solid(p):
			g.set_point_solid(p, true)
			shut.append(p)
	var on_wall := map.walled(from) and g.is_point_solid(from)   # 0.95: stepping off a wall
	if on_wall:
		g.set_point_solid(from, false)
	var path: Array = g.get_id_path(from, to)
	if on_wall:
		g.set_point_solid(from, true)
	for p: Vector2i in shut:
		g.set_point_solid(p, false)
	if path.is_empty():
		return []
	path.remove_at(0)
	return path


## 0.95: `find` with some closed tiles opened for this one search (walls: a fight's way over one,
## Combat._over_wall; the tile someone stands on). The grid is shared: closed again at once.
static func find_open(map: Map, from: Vector2i, to: Vector2i, open: Array) -> Array:
	if not map.walkable(to) or not map.in_bounds(from) or from == to:
		return []
	var g := grid(map)
	var opened := []
	for p: Vector2i in open:
		if g.is_in_boundsv(p) and g.is_point_solid(p) and map.walkable(p):
			g.set_point_solid(p, false)
			g.set_point_weight_scale(p, map.move_cost(p))
			opened.append(p)
	var path: Array = g.get_id_path(from, to) if not g.is_point_solid(to) else []
	for p: Vector2i in opened:
		g.set_point_solid(p, true)
		g.set_point_weight_scale(p, 1.0)
	if path.is_empty():
		return []
	path.remove_at(0)
	return path


## 0.95: the walled tiles within `reach` of `at` (a fight's way over a wall opens them).
static func walls_near(map: Map, at: Vector2i, reach := 30) -> Array:
	var out := []
	var w: int = map.width
	for i: int in map.walled_tiles():
		var p := Vector2i(i % w, i / w)
		if absi(p.x - at.x) <= reach and absi(p.y - at.y) <= reach:
			out.append(p)
	return out
