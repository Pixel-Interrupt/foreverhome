extends RefCounted
## A map, read-only: terrain per tile and named places, built from data/maps/<id>/.
## Positions are Vector2i tiles from the top-left. What changes on the map as the world
## goes on (felled trees, placed structures) lives in the World, not here.

var id := ""
var label := ""
var width := 0
var height := 0
var spawn := Vector2i.ZERO
var terrain_ids: Array = []            # index -> terrain id (defs.ids order)
var cells := PackedByteArray()         # terrain index per tile, row-major
var places: Array = []                 # {id, label, area: Rect2i, base: Rect2i (0.72: the map's area; `area` grows: Places.grow_areas)}
var places_sig := ""                   # 0.52: the ids of the places this world founded (systems/exodus.gd), for caches keyed by what the places are
var gates: Array = []                  # {id, pos: Vector2i}: where roads leave the map (slice 7)
var _walkable: Array = []              # per terrain index
var _cost: Array = []                  # per terrain index
var _tags: Array = []                  # per terrain index
var _edge_cost: Array = []             # 1.3 (pit_slow): per terrain index, its `edge_move_cost` (0: none)
var _edge := {}                        # 1.3: tile index -> cost, for a tile of such terrain with any of its 8 neighbours not of it
var _masks := {}                       # tag -> PackedByteArray, 1 per tile bearing it (built on first use; the map is read-only)


## `src` (0.56): {meta, rows}, the data's map (defs.maps[map_id]) or one made for a world.
func setup(defs, map_id: String, src := {}) -> void:
	if src.is_empty():
		src = defs.maps[map_id]
	var meta: Dictionary = src.meta
	id = map_id
	label = meta.label
	width = meta.size[0]
	height = meta.size[1]
	spawn = Vector2i(meta.spawn[0], meta.spawn[1])
	terrain_ids = defs.ids("terrain")
	var by_char := {}
	for i in terrain_ids.size():
		var t: Dictionary = defs.get_def("terrain", terrain_ids[i])
		by_char[t.char] = i
		_walkable.append(t.walkable)
		_cost.append(float(t.get("move_cost", 1.0)))
		_edge_cost.append(float(t.get("edge_move_cost", 0.0)))
		_tags.append(t.get("tags", []))
	cells.resize(width * height)
	var rows: PackedStringArray = src.rows
	for y in height:
		var row := rows[y]
		for x in width:
			cells[y * width + x] = by_char[row[x]]
	_edges_all()
	for p in meta.places:
		# 0.51: `label` is this world's name for the place (its place entity's, set by
		# Villages.sync_names); the map's own stays as `map_label`, and `unnamed` marks a place
		# the map leaves each world to name.
		places.append({"id": p.id, "label": p.label, "map_label": p.label, "unnamed": bool(p.get("unnamed", false)), "tongue": String(p.get("tongue", "")),
				"area": Rect2i(p.area[0], p.area[1], p.area[2], p.area[3]), "base": Rect2i(p.area[0], p.area[1], p.area[2], p.area[3])})   # 0.72: `area` grows over what is built about it (Places.grow_areas); `base` stays the map's
	for gt in meta.get("gates", []):
		gates.append({"id": gt.id, "pos": Vector2i(gt.pos[0], gt.pos[1])})


func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < width and p.y < height


func terrain_index(p: Vector2i) -> int:
	return cells[p.y * width + p.x]


func terrain_at(p: Vector2i) -> String:
	return terrain_ids[terrain_index(p)]


## 0.35: what the world has done to the ground (a quarried rock is rubble): set here at run
## time and on load (Work.reapply_worked). `worked_sig` names the change for the route grid
## (Pathing keys its shared grid by it, so a world that changed nothing shares the plain one).
var worked_sig := ""

func set_terrain(p: Vector2i, terrain_id: String) -> void:
	var t := terrain_ids.find(terrain_id)
	if t < 0 or not in_bounds(p):
		return
	cells[p.y * width + p.x] = t
	worked_sig += "%d,%d=%s;" % [p.x, p.y, terrain_id]
	_rkey = ""
	_gkey = ""
	for dy in [-1, 0, 1]:   # 1.3 (pit_slow): the tile and its neighbours may have become, or stopped being, a pit's edge
		for dx in [-1, 0, 1]:
			_edge_at(p.x + dx, p.y + dy)


# --- 1.3 (pit_slow): a pit's edge -------------------------------------------------------------------
# A terrain with `edge_move_cost` (spoil: ground dug out) is one pit where its tiles touch: a tile of it
# with any of its eight neighbours another terrain (off the map counts as more of it, as the map's art
# has it) is the pit's edge, slow going, climbing in and out; the rest is its floor at the terrain's
# own `move_cost`. Kept per tile in `_edge` as the ground changes (`set_terrain`: the tile and its
# eight neighbours), so `move_cost` reads it with one lookup and nothing is worked out per step.

## Every edge tile on the map as made (a terrain with an edge cost found by the engine's search first:
## on a map without one, nothing is walked).
func _edges_all() -> void:
	_edge.clear()
	for t in _edge_cost.size():
		if float(_edge_cost[t]) <= 0.0:
			continue
		var i := cells.find(t)
		while i >= 0:
			_edge_at(i % width, i / width)
			i = cells.find(t, i + 1)


func _edge_at(x: int, y: int) -> void:
	if x < 0 or y < 0 or x >= width or y >= height:
		return
	var i := y * width + x
	var t: int = cells[i]
	var ec: float = _edge_cost[t] if t < _edge_cost.size() else 0.0
	if ec <= 0.0:
		_edge.erase(i)
		return
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var qx: int = x + dx
			var qy: int = y + dy
			if (dx != 0 or dy != 0) and qx >= 0 and qy >= 0 and qx < width and qy < height and cells[qy * width + qx] != t:
				_edge[i] = ec
				return
	_edge.erase(i)


## Whether `p` is a pit's edge (a tile of an edge-cost terrain with a neighbour not of it).
func is_edge(p: Vector2i) -> bool:
	return in_bounds(p) and _edge.has(p.y * width + p.x)


## Tile index -> cost, for the route grid and the lie of the land (as `path_costs`).
func edge_costs() -> Dictionary:
	return _edge


## `tiles` changed underfoot, with the neighbours whose edge that may have changed (any of an
## edge-cost terrain in a changed tile's 3x3), for the route grid to patch them all (Pathing.patch_tiles).
func with_edges(tiles: Array) -> Array:
	if not _edge_cost.any(func(c): return float(c) > 0.0):
		return tiles
	var seen := {}
	var out := []
	for p: Vector2i in tiles:
		if not seen.has(p):
			seen[p] = true
			out.append(p)
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var q := p + Vector2i(dx, dy)
				if in_bounds(q) and not seen.has(q) and float(_edge_cost[cells[q.y * width + q.x]]) > 0.0:
					seen[q] = true
					out.append(q)
	return out


## 0.44 (systems/bridges.gd): tiles a built bridge makes walkable, over ground that isn't
## (tile index -> move cost). Not the map's own: World.index_structures sets it from the
## bridges standing, so a load puts it back as the structures come in. `bridge_sig` names
## it for the route grid, as `worked_sig` names worked ground. The masks (walk_mask,
## spot_mask, tag_mask) stay the ground's alone: they feed caches shared by every world on
## this map (AI's spot lists), which must not depend on one world's bridges.
var _over := {}
var bridge_sig := ""

## 0.85 (speed): a short key for the ground as it stands (worked ground and bridges): new whenever
## `worked_sig` or `bridge_sig` changes, so caches keyed by it are exact without formatting the
## two signatures (`worked_sig` grows with every worked tile: a century's was kilobytes, built
## into a key several times a household-day).
var _gkey := ""
var _grev := 0

func ground_key() -> String:
	if _gkey == "":
		_grev += 1
		_gkey = "%s|%d|%d" % [id, get_instance_id(), _grev]
	return _gkey

## 0.55: returns the tiles whose bridging changed (opened, closed, or another cost), for the
## route grid to be patched at (Pathing.patch_tiles); [] when nothing did.
func set_bridges(over: Dictionary) -> Array:
	var keys: Array = over.keys()
	keys.sort()
	var sig := ""
	for k in keys:
		sig += "%d=%s;" % [k, over[k]]
	if sig == bridge_sig:
		return []
	var changed := []
	for k in keys:
		if not _over.has(k) or _over[k] != over[k]:
			changed.append(Vector2i(int(k) % width, int(k) / width))
	for k in _over:
		if not over.has(k):
			changed.append(Vector2i(int(k) % width, int(k) / width))
	_over = over
	bridge_sig = sig
	_rkey = ""
	_gkey = ""
	return changed


## 0.95 (the designer: palisades and stone walls block everyone's walking): the tiles a wall stands
## on with no gate over them, tile index -> true, set from the world's structures as bridges are
## (World.index_structures). Not the ground's own: `walkable` stays the ground's (someone standing
## on a wall mid-climb, a spot list), and the route grid closes these (Pathing) while a step onto
## one is refused (Doors.step_refusal); `wall_sig` keys the grid as `bridge_sig` does.
var _walled := {}
var wall_sig := ""

func set_walls(walled: Dictionary) -> Array:
	var keys: Array = walled.keys()
	keys.sort()
	var sig := ""
	for k in keys:
		sig += "%d;" % k
	if sig == wall_sig:
		return []
	var changed := []
	for k in keys:
		if not _walled.has(k):
			changed.append(Vector2i(int(k) % width, int(k) / width))
	for k in _walled:
		if not walled.has(k):
			changed.append(Vector2i(int(k) % width, int(k) / width))
	_walled = walled
	wall_sig = sig
	_rkey = ""
	return changed


func walled(p: Vector2i) -> bool:
	return not _walled.is_empty() and in_bounds(p) and _walled.has(p.y * width + p.x)


func walled_tiles() -> Dictionary:
	return _walled


## 1.6 (systems/trench.gd): the tiles of a structure that `slows`, tile index -> how many times open ground's pace,
## set from the world's structures as walls are. `slow_sig` keys the route grid with them.
var _slow := {}
var slow_sig := ""

func set_slow(slow: Dictionary) -> Array:
	if slow == _slow:
		return []
	var changed := []
	for k in slow:
		if not _slow.has(k) or _slow[k] != slow[k]:
			changed.append(Vector2i(int(k) % width, int(k) / width))
	for k in _slow:
		if not slow.has(k):
			changed.append(Vector2i(int(k) % width, int(k) / width))
	_slow = slow
	var keys: Array = slow.keys()
	keys.sort()
	slow_sig = ""
	for k in keys:
		slow_sig += "%d=%s;" % [k, slow[k]]
	_rkey = ""
	return changed


func slow_tiles() -> Dictionary:
	return _slow


func slow_at(p: Vector2i) -> float:
	return float(_slow.get(p.y * width + p.x, 1.0)) if not _slow.is_empty() and in_bounds(p) else 1.0


## The bridged tiles as [Vector2i, cost] (the route grid opens them).
func bridged() -> Array:
	var out := []
	var keys: Array = _over.keys()
	keys.sort()
	for k in keys:
		out.append([Vector2i(int(k) % width, int(k) / width), float(_over[k])])
	return out


func walkable(p: Vector2i) -> bool:
	if not in_bounds(p):
		return false
	var i := p.y * width + p.x
	return _walkable[cells[i]] or (not _over.is_empty() and _over.has(i))


## The ground alone, bridges or no (for what every world on this map shares).
func ground_walkable(p: Vector2i) -> bool:
	return in_bounds(p) and _walkable[terrain_index(p)]


## How much slower than open ground it is to walk onto this tile (1 = normal).
## 0.53: a path on it (systems/paths.gd) makes it the path's cost, when that is less.
func move_cost(p: Vector2i) -> float:
	var i := p.y * width + p.x
	var c: float = _cost[cells[i]]
	if not _edge.is_empty():   # 1.3 (pit_slow): a pit's edge
		var ec = _edge.get(i)
		if ec != null:
			c = ec
	if not _over.is_empty() and _over.has(i):
		if not _walkable[cells[i]]:
			return float(_over[i])
		c = minf(c, float(_over[i]))   # 0.57: a bridge over the reeds at the water's edge: the deck, where it is quicker
	if not _path_cost.is_empty():
		var pc = _path_cost.get(i)
		if pc != null and pc < c:
			c = pc
	if not _slow.is_empty() and _slow.has(i):   # 1.6: a trench, whatever ground it was dug in
		c = maxf(c, float(_slow[i]))
	return c


## 0.53 (systems/paths.gd): tile index -> the move cost of the path laid or worn there. Not the
## map's own: the world's paths (World.paths) set it, on load and as they change. `path_sig` keys
## the route grid (Pathing.grid) as `worked_sig` and `bridge_sig` do, but by this map instance
## (one world's): a world with paths has a grid of its own, patched in place tile by tile
## (Pathing.patch) rather than built afresh for every path laid.
var _path_cost := {}
var path_sig := ""

func set_path_cost(i: int, cost: float) -> void:
	if cost <= 0.0:
		_path_cost.erase(i)
	else:
		_path_cost[i] = cost
	var ps := "" if _path_cost.is_empty() else "p%d" % get_instance_id()
	if ps != path_sig:
		path_sig = ps
		_rkey = ""


## 0.55: the route grid's key (Pathing): the map, its worked ground, its bridges, its paths. The
## signatures grow with the world (a tile's change each), so they go in by digest, and the key
## is kept until one of them changes: `Pathing.find` asks for it every route.
var _rkey := ""

func route_key() -> String:
	if _rkey == "":
		_rkey = id + "|" + ("" if worked_sig == "" else worked_sig.md5_text()) + "|" \
				+ ("" if bridge_sig == "" else bridge_sig.md5_text()) + "|" + path_sig \
				+ ("" if wall_sig == "" else "|w" + wall_sig.md5_text()) + ("" if slow_sig == "" else "|s" + slow_sig.md5_text())
	return _rkey


func path_costs() -> Dictionary:
	return _path_cost


## 1.3: the ground's own cost at `p`, paths and bridges aside (a pit's edge counted).
func ground_cost(p: Vector2i) -> float:
	var i := p.y * width + p.x
	return float(_edge.get(i, _cost[cells[i]]))


func has_tag(p: Vector2i, tag: String) -> bool:
	return in_bounds(p) and tag in _tags[terrain_index(p)]


## Per terrain index (what `cells` holds): can it be walked on, and what it costs to. For
## code that walks every tile (the route grid) without a call a tile.
func walkable_by_terrain() -> Array:
	return _walkable


func cost_by_terrain() -> Array:
	return _cost


## One byte per tile, 1 where the terrain bears the tag: for searches over thousands of
## tiles (AI._list_tag_spots), which has_tag's string lookups make slow. Built once per tag.
## 0.55: from the ground as `hold_ground` held it, when the screen's groundwork has begun
## (AI.prewarm), else as it is at the first use (as before); `warm_mask` builds one a band of
## rows at a time in idle frames, and the first use finishes what is left at once.
var _ground := PackedByteArray()   # 0.55: the cells the masks are read from, once held
var _mask_rows := {}               # 0.55: mask key -> rows built so far, while unfinished


## 0.55: the ground the masks will be read from, held as it is now (AI.prewarm's first call:
## 0.29's groundwork built every gathering tag's masks there and then). Not once a mask exists.
func hold_ground() -> void:
	if _ground.is_empty() and _masks.is_empty():
		_ground = cells.duplicate()


func _mask_cells() -> PackedByteArray:
	return cells if _ground.is_empty() else _ground


## 0.55: `rows` more of a mask ("\twalk", or a tag); false once it is whole.
func warm_mask(key: String, rows: int) -> bool:
	if _masks.has(key) and not _mask_rows.has(key):
		return false
	_fill_mask(key, rows)
	return true


func _fill_mask(key: String, rows: int) -> PackedByteArray:
	var per_terrain := PackedByteArray()
	if key == "\twalk":
		for ok in _walkable:
			per_terrain.append(1 if ok else 0)
	else:
		for tags in _tags:
			per_terrain.append(1 if key in tags else 0)
	var mask: PackedByteArray = _masks.get(key, PackedByteArray())
	if mask.is_empty():
		mask.resize(cells.size())
	var src := _mask_cells()
	var done: int = _mask_rows.get(key, 0)
	var to := mini(height, done + rows)
	for i in range(done * width, to * width):
		mask[i] = per_terrain[src[i]]
	_masks[key] = mask
	if to >= height:
		_mask_rows.erase(key)
	else:
		_mask_rows[key] = to
	return mask


## A byte per tile, 1 where the tile can be stood on and it or a neighbour bears the tag:
## exactly the tiles AI._list_tag_spots keeps. 0.55: made a SPOT_BLOCK square at a time, as
## the searches and the land ask for them (`spot_mask_in`), not the whole map: a square's bytes
## are the same whenever it is made (the tag's and the walk mask are made once).
const SPOT_BLOCK := 16
var _spot_done := {}   # tag -> PackedByteArray, 1 per block made

## The whole mask if every block is made, else an empty array (the searches do without it).
func spot_mask(tag: String) -> PackedByteArray:
	var done = _spot_done.get(tag)
	if done == null or done.count(0) > 0:
		return PackedByteArray()
	return _masks["\tspot:" + tag]


## The mask (whole map's size) with every block touching `box` made; the rest may be zeros.
func spot_mask_in(tag: String, box: Rect2i) -> PackedByteArray:
	var key := "\tspot:" + tag
	var bw := (width + SPOT_BLOCK - 1) / SPOT_BLOCK
	var bh := (height + SPOT_BLOCK - 1) / SPOT_BLOCK
	var done = _spot_done.get(tag)
	if done == null:
		done = PackedByteArray()
		done.resize(bw * bh)
		_spot_done[tag] = done
		var fresh := PackedByteArray()
		fresh.resize(cells.size())
		_masks[key] = fresh
	var out: PackedByteArray = _masks[key]
	var bx0 := clampi(box.position.x, 0, width - 1) / SPOT_BLOCK
	var by0 := clampi(box.position.y, 0, height - 1) / SPOT_BLOCK
	var bx1 := clampi(box.end.x - 1, 0, width - 1) / SPOT_BLOCK
	var by1 := clampi(box.end.y - 1, 0, height - 1) / SPOT_BLOCK
	var mask := PackedByteArray()
	var walk := PackedByteArray()
	for by in range(by0, by1 + 1):
		for bx in range(bx0, bx1 + 1):
			if done[by * bw + bx] != 0:
				continue
			if mask.is_empty():
				mask = tag_mask(tag)
				walk = walk_mask()
			_spot_block(out, mask, walk, bx, by)
			done[by * bw + bx] = 1
	_spot_done[tag] = done
	return out


func _spot_block(out: PackedByteArray, mask: PackedByteArray, walk: PackedByteArray, bx: int, by: int) -> void:
	var w := width
	for y in range(by * SPOT_BLOCK, mini(height, (by + 1) * SPOT_BLOCK)):
		var y0 := maxi(0, y - 1)
		var y1 := mini(height - 1, y + 1)
		for x in range(bx * SPOT_BLOCK, mini(w, (bx + 1) * SPOT_BLOCK)):
			if walk[y * w + x] == 0:
				continue
			var x0 := maxi(0, x - 1)
			var x1 := mini(w - 1, x + 1)
			for yy in range(y0, y1 + 1):
				var row := yy * w
				if mask[row + x0] != 0 or mask[row + x] != 0 or mask[row + x1] != 0:
					out[y * w + x] = 1
					break


## A byte per tile: walkable or not (0.29: the same trick for the same search).
func walk_mask() -> PackedByteArray:
	if _masks.has("\twalk") and not _mask_rows.has("\twalk"):
		return _masks["\twalk"]
	return _fill_mask("\twalk", height)


func tag_mask(tag: String) -> PackedByteArray:
	if _masks.has(tag) and not _mask_rows.has(tag):
		return _masks[tag]
	return _fill_mask(tag, height)


## 0.56: whether the ground at `p` can be walked to from the spawn (bridges aside: the ground's
## own, as the masks are). One fill a map, by runs of a row (the land four times the size made a
## route search a tile, as Feral asked, seconds at a world's founding); kept, the map is read-only.
var _reach := PackedByteArray()

func reached_from_spawn(p: Vector2i) -> bool:
	if not in_bounds(p):
		return false
	if _reach.is_empty():
		_fill_reach()
	return _reach[p.y * width + p.x] != 0


func _fill_reach() -> void:
	var walk := walk_mask()
	_reach.resize(width * height)
	var stack := PackedInt32Array([spawn.y * width + spawn.x])
	while not stack.is_empty():
		var i: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if _reach[i] != 0 or walk[i] == 0:
			continue
		var row := (i / width) * width
		var a := i
		while a > row and _reach[a - 1] == 0 and walk[a - 1] != 0:
			a -= 1
		var b := i
		while b < row + width - 1 and _reach[b + 1] == 0 and walk[b + 1] != 0:
			b += 1
		for j in range(a, b + 1):
			_reach[j] = 1
		for off in [-width, width]:
			if row + off < 0 or row + off >= width * height:
				continue
			var inside := false
			for j in range(a, b + 1):
				var k: int = j + off
				if _reach[k] == 0 and walk[k] != 0:
					if not inside:
						stack.append(k)
						inside = true
				else:
					inside = false


## Where a gate is, or (-1, -1) if the map has no gate of that name.
func gate_pos(gate_id: String) -> Vector2i:
	for gt in gates:
		if gt.id == gate_id:
			return gt.pos
	return Vector2i(-1, -1)


## The named place a tile is in, or {}.
func place_at(p: Vector2i) -> Dictionary:
	for pl in places:
		if pl.area.has_point(p):
			return pl
	return {}
