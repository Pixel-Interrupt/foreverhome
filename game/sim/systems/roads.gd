extends RefCounted
## 0.62.1 (a trader's road; the phone's worst frame, 690 ms, was one far trader planning the whole
## way to their gate in a single search, and 190-200 ms an hour of it away): no walk is planned
## further ahead than `REACH`. A route no longer than that is the search it always was
## (`Pathing.find`, the very same tiles). A longer one heads for the lie of the land: a search
## of the map's regions (`lie`: each 8x8 block's walkable parts, joined where they touch) finds the
## way round what is in the road, and the tile search goes only as far as the region `REACH` along
## it. A walk takes the first `STAGE` tiles of that and plans again from there; an hour away takes
## its hour's tiles. The regions join exactly where tiles do (four ways: 0.91.1, the grid walks no
## diagonals), so "no way" is the same answer as the whole search's, without searching the
## whole map to find it out.
## A walk by hand (the player's `walk_to`, no `ai`) is still the whole way: its stages are chained
## at once. Everyone else's walk takes a stage, and the AI plans the next when it ends; an hour away
## (`Raids._toward`: traders, raiders, callers) takes its hour's tiles of a stage.
## The regions are kept on the route grid (Pathing.grid) they were read from, so they go wherever
## it goes; `Pathing.patch_tiles` marks the blocks it changes, read again before the next long way.
## A block's regions are a function of its tiles alone, and a patched block's points and links are
## made again in place, so a grid patched a hundred times and one built afresh from a reloaded world
## have the same lie, point for point and link for link (tools/check_route0621.gd).
## Not exact beyond REACH: today's single search there is not cheaper by any exact means (the
## shared AStarGrid2D's own A* floods most of the map on a long route, and its paths' suffixes are
## not the routes it finds from part-way along, so a kept route is not what re-planning gives).

const Pathing := preload("res://sim/systems/pathing.gd")

const B := 8          # a block's side, in tiles
const MAXR := 16      # regions kept a block (a block cut into more: the rest are off the graph)
const REACH := 128    # how far along the way one search goes
const STAGE := 64     # how much of it a walk takes before planning again
const MAX_STAGES := 64   # a walk by hand chains at most this many (4,096 tiles: any map's width many times)
const WARM_BLOCKS := 48   # blocks a warm call reads (half a row of blocks on the bigger map)

const OFF := Vector2i(-1, -1)      # waypoint: off the graph (the whole search, as before)
const NO_WAY := Vector2i(-2, -2)   # waypoint: the regions don't join: there is no way


## The first `STAGE` tiles (or the whole route, when the goal is within `REACH` of the way) of a
## walk from `from` to `to`, not counting `from`; [] when there is no way. `closed`: tiles shut for
## this one search (Doors.route), as `Pathing.find_avoiding` has them.
static func stage(map, from: Vector2i, to: Vector2i, closed := []) -> Array:
	if not map.walkable(to) or not map.in_bounds(from) or from == to:
		return []
	var target := to
	if octile(from, to) > REACH:
		target = waypoint(map, from, to)
		if target == NO_WAY:
			return []
		if target == OFF:
			target = to
	var path: Array = Pathing.find(map, from, target) if closed.is_empty() else Pathing.find_avoiding(map, from, target, closed)
	if target != to and path.size() > STAGE:
		path.resize(STAGE)
	return path


## `tiles` steps toward `to` (an hour away: Raids._toward); `to` when that close or there is no way.
static func toward(map, from: Vector2i, to: Vector2i, tiles: int) -> Vector2i:
	if from == to:
		return to
	var path := stage(map, from, to)
	if path.is_empty():
		return to if map.walkable(to) else from
	return path[mini(tiles, path.size()) - 1]


## Whether there is a way from `from` to `to` at all (the regions join exactly where tiles do).
static func reachable(map, from: Vector2i, to: Vector2i) -> bool:
	if from == to:
		return true
	if not map.walkable(to) or not map.in_bounds(from):
		return false
	var w := waypoint(map, from, to, 0)
	if w == OFF:
		return not Pathing.find(map, from, to).is_empty()
	return w != NO_WAY


## Where a walk is going: its `to` when it is a stage of a longer way, else its last tile.
static func dest(a: Dictionary) -> Vector2i:
	var to = a.get("to")
	if to != null:
		return Vector2i(int(to[0]), int(to[1]))
	var last = a.path[-1]
	return Vector2i(int(last[0]), int(last[1]))


static func octile(a: Vector2i, b: Vector2i) -> int:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return maxi(dx, dy) + (mini(dx, dy) * 41) / 100


static var _last := {}   # the last waypoint asked for: Doors.route asks again for each round

## The tile the search heads for: the anchor of the first region at least `reach` along the
## regions' way from `from` (centre to centre), or `to` when the way is shorter; NO_WAY when the
## regions don't join, OFF when either end is off the graph.
static func waypoint(map, from: Vector2i, to: Vector2i, reach := REACH) -> Vector2i:
	var g: AStarGrid2D = Pathing.grid(map)
	var L: Dictionary = lie(map, g)
	var key := [g.get_instance_id(), int(L.rev), from, to, reach]
	if _last.get("key") == key:
		return _last.at
	var at := _waypoint(L, from, to, reach)
	_last = {"key": key, "at": at}
	return at


static func _waypoint(L: Dictionary, from: Vector2i, to: Vector2i, reach: int) -> Vector2i:
	var a := _node(L, from)
	var b := _node(L, to)
	if a < 0 or b < 0:
		return OFF
	if a == b:
		return to
	var graph: AStar2D = L.graph
	var ids: PackedInt64Array = graph.get_id_path(a, b)
	if ids.is_empty():
		return OFF if not L.crowded.is_empty() else NO_WAY   # a block cut into more than MAXR: the whole search says
	if reach <= 0:
		return to
	var gone := 0.0
	var prev := Vector2(from)
	for k in range(1, ids.size() - 1):
		var pos := graph.get_point_position(ids[k])
		gone += prev.distance_to(pos)
		prev = pos
		if gone >= reach:
			return _anchor(L, ids[k])
	return to


## The graph point of the region `p` lies in, or -1.
static func _node(L: Dictionary, p: Vector2i) -> int:
	if p.x < 0 or p.y < 0 or p.x >= int(L.w) or p.y >= int(L.h):
		return -1
	var bi: int = (p.y / B) * int(L.bw) + p.x / B
	var lab: int = 1 if L.whole[bi] == 1 else L.label[p.y * int(L.w) + p.x]
	if lab == 0:
		return -1
	return bi * MAXR + lab - 1


static func _anchor(L: Dictionary, id: int) -> Vector2i:
	var r: Array = L.regions[id / MAXR][id % MAXR]
	var i: int = r[4]
	return Vector2i(i % int(L.w), i / int(L.w))


# --- the lie of the land -----------------------------------------------------------------------

## The lie of the land for `g` (the map's route grid), whole and up to date: read now what warming
## has not, the blocks patched since read again, the graph built or its weights set.
static func lie(map, g: AStarGrid2D) -> Dictionary:
	var L := _lie_of(map, g)
	while int(L.done) < int(L.blocks):
		_read_some(map, L, int(L.blocks))
	if not L.dirty.is_empty():
		_reread(map, L)
	while int(L.linked) < int(L.blocks):
		_link_some(L, int(L.blocks))
	if L.graph == null:
		_build_graph(L)
	return L


## 0.62.1: the screen's idle frames (AI.prewarm) read the lie a row of blocks at a time, so the
## first long walk doesn't. True while there is more to do.
static func warm(map) -> bool:
	var g: AStarGrid2D = Pathing.grid(map)
	var L := _lie_of(map, g)
	if int(L.done) < int(L.blocks):
		_read_some(map, L, WARM_BLOCKS)
		return true
	if int(L.linked) < int(L.blocks):
		_link_some(L, WARM_BLOCKS * 2)
		return true
	if L.graph == null or not L.dirty.is_empty():
		lie(map, g)
		return true
	return false


static func _lie_of(map, g: AStarGrid2D) -> Dictionary:
	if g.has_meta("lie"):
		return g.get_meta("lie")
	var bw: int = (map.width + B - 1) / B
	var bh: int = (map.height + B - 1) / B
	var label := PackedByteArray()
	label.resize(map.width * map.height)
	var regions := []
	regions.resize(bw * bh)
	var links := []
	links.resize(bw * bh)
	var whole := PackedByteArray()
	whole.resize(bw * bh)
	var walk: Array = map.walkable_by_terrain()
	var cost: Array = map.cost_by_terrain()
	var unwalk := PackedByteArray()
	var dear := PackedByteArray()
	var dear_mil := PackedInt32Array()
	for t in walk.size():
		if not walk[t]:
			unwalk.append(t)
		elif roundi(float(cost[t]) * 1000.0) != 1000:
			dear.append(t)
			dear_mil.append(roundi(float(cost[t]) * 1000.0) - 1000)
	var L := {"w": map.width, "h": map.height, "bw": bw, "bh": bh, "blocks": bw * bh, "done": 0,
			"label": label, "regions": regions, "links": links, "linked": 0, "whole": whole, "dirty": {}, "graph": null, "rev": 0,
			"unwalk": unwalk, "dear": dear, "dear_mil": dear_mil, "spec": {}, "spec_n": {}, "crowded": {}}
	for i: int in map._over:
		_spec(L, i, true)
	for i: int in map.path_costs():
		_spec(L, i, true)
	for i: int in map.edge_costs():   # 1.3 (pit_slow): a pit's edge costs more than its terrain
		_spec(L, i, true)
	g.set_meta("lie", L)
	return L


## A tile whose cost or footing is not its terrain's (a bridge, a path): its block is read tile by
## tile, the rest by the terrain's counts.
static func _spec(L: Dictionary, i: int, on: bool) -> void:
	if on == L.spec.has(i):
		return
	var bi: int = (i / int(L.w) / B) * int(L.bw) + (i % int(L.w)) / B
	if on:
		L.spec[i] = true
		L.spec_n[bi] = int(L.spec_n.get(bi, 0)) + 1
	else:
		L.spec.erase(i)
		var left: int = int(L.spec_n.get(bi, 0)) - 1
		if left <= 0:
			L.spec_n.erase(bi)
		else:
			L.spec_n[bi] = left


## Pathing.patch_tiles: these tiles changed underfoot (walkable or not, or what they cost). Their
## blocks are read again before the next long route.
static func patched(map, g: AStarGrid2D, tiles: Array) -> void:
	if not g.has_meta("lie"):
		return
	var L: Dictionary = g.get_meta("lie")
	var over: Dictionary = map._over
	var pcs: Dictionary = map.path_costs()
	for p: Vector2i in tiles:
		if p.x < 0 or p.y < 0 or p.x >= int(L.w) or p.y >= int(L.h):
			continue
		var i: int = p.y * int(L.w) + p.x
		_spec(L, i, over.has(i) or pcs.has(i) or map.edge_costs().has(i))
		var bi: int = (p.y / B) * int(L.bw) + p.x / B
		if bi < int(L.done):
			L.dirty[bi] = true
	L.rev = int(L.rev) + 1


static func _read_some(map, L: Dictionary, n: int) -> void:
	var end := mini(int(L.blocks), int(L.done) + n)
	var over: Dictionary = map._over
	var pcs: Dictionary = map.path_costs()
	for bi in range(int(L.done), end):
		L.regions[bi] = _read_block(map, L, bi, over, pcs)
	L.done = end
	L.linked = 0
	L.graph = null
	L.rev = int(L.rev) + 1


static func _link_some(L: Dictionary, n: int) -> void:
	var end := mini(int(L.blocks), int(L.linked) + n)
	for bi in range(int(L.linked), end):
		L.links[bi] = _links(L, bi)
	L.linked = end


## The patched blocks read again. Where a block's regions are the same tiles, their weights are set
## in place; where they changed, the block's points are made again and the links of the six blocks
## whose links can touch it (its own, left, right, and the three above) worked out again, the ones
## gone taken out and the new put in. The graph is then the one a fresh reading builds, point for
## point and link for link (tools/check_route0621.gd holds it, and that its routes are the same).
static func _reread(map, L: Dictionary) -> void:
	var over: Dictionary = map._over
	var pcs: Dictionary = map.path_costs()
	var keys: Array = L.dirty.keys()
	keys.sort()
	L.dirty = {}
	var graph = L.graph
	var bw: int = L.bw
	var touched := {}
	for bi: int in keys:
		var was: Array = L.regions[bi]
		var now := _read_block(map, L, bi, over, pcs)
		L.regions[bi] = now
		var same := was.size() == now.size()
		for r in now.size():
			if not same:
				break
			same = int(was[r][0]) == int(now[r][0]) and int(was[r][4]) == int(now[r][4]) and int(was[r][2]) == int(now[r][2]) and int(was[r][3]) == int(now[r][3])
		if same:
			if graph != null:
				for r in now.size():
					graph.set_point_weight_scale(bi * MAXR + r, _weight(now[r]))
			continue
		if graph != null:
			for r in was.size():
				graph.remove_point(bi * MAXR + r)
			for r in now.size():
				graph.add_point(bi * MAXR + r, _centre(now[r]), _weight(now[r]))
		for o in [bi - bw - 1, bi - bw, bi - bw + 1, bi - 1, bi, bi + 1]:
			if o >= 0 and o < int(L.linked):
				touched[o] = true
	var owners: Array = touched.keys()
	owners.sort()
	for o: int in owners:
		var old: PackedInt64Array = L.links[o]
		var fresh := _links(L, o)
		L.links[o] = fresh
		if graph == null:
			continue
		var keep := {}
		for k in range(0, fresh.size(), 2):
			keep[Vector2i(fresh[k], fresh[k + 1])] = true
		for k in range(0, old.size(), 2):
			if not keep.has(Vector2i(old[k], old[k + 1])) and graph.has_point(old[k]) and graph.has_point(old[k + 1]) and graph.are_points_connected(old[k], old[k + 1]):
				graph.disconnect_points(old[k], old[k + 1])
		for k in range(0, fresh.size(), 2):
			if not graph.are_points_connected(fresh[k], fresh[k + 1]):
				graph.connect_points(fresh[k], fresh[k + 1])
	L.graph = graph
	L.rev = int(L.rev) + 1


static func _centre(reg: Array) -> Vector2:
	var cnt := float(reg[0])
	return Vector2(float(reg[2]) / cnt, float(reg[3]) / cnt)


static func _weight(reg: Array) -> float:
	return float(reg[1]) / 1000.0 / float(reg[0])


## A block's regions: its walkable tiles four-way joined within it, in row order of their first
## tile; each [tiles, cost in thousandths (whole, so any order sums the same), sum x, sum y,
## anchor] (the anchor the tile nearest their centre, the earlier on a tie). Labels the block's
## tiles (1 + region, 0 for none).
static func _read_block(map, L: Dictionary, bi: int, over: Dictionary, pcs: Dictionary) -> Array:
	var w: int = L.w
	var bw: int = L.bw
	var x0: int = (bi % bw) * B
	var y0: int = (bi / bw) * B
	var cw: int = mini(B, w - x0)
	var ch: int = mini(B, int(L.h) - y0)
	var label: PackedByteArray = L.label
	var cells: PackedByteArray = map.cells
	var walk: Array = map.walkable_by_terrain()
	var cost: Array = map.cost_by_terrain()
	var odd: bool = L.spec_n.has(bi)
	L.whole[bi] = 0
	L.crowded.erase(bi)
	if not odd:   # the common case, read by the terrain's counts: a whole block of walkable ground is one region
		var mixed := false
		var tot := 0
		var unwalk: PackedByteArray = L.unwalk
		var dear: PackedByteArray = L.dear
		var dear_mil: PackedInt32Array = L.dear_mil
		for ly in ch:
			var r0 := (y0 + ly) * w + x0
			var row := cells.slice(r0, r0 + cw)
			for t in unwalk:
				if row.has(t):
					mixed = true
					break
			if mixed:
				break
			tot += cw * 1000
			for k in dear.size():
				tot += row.count(dear[k]) * dear_mil[k]
		if not mixed:
			L.whole[bi] = 1
			var n0 := cw * ch
			var sx0 := (x0 * cw + cw * (cw - 1) / 2) * ch
			var sy0 := (y0 * ch + ch * (ch - 1) / 2) * cw
			return [[n0, tot, sx0, sy0, _nearest(w, x0, y0, cw, ch, PackedInt32Array(range(n0)), n0, sx0, sy0)]]
	# the block's tiles once: walkable, and what each costs (thousandths)
	var n := cw * ch
	var ok := PackedByteArray()
	ok.resize(n)
	var mil := PackedInt32Array()
	mil.resize(n)
	for ly in ch:
		var row := (y0 + ly) * w + x0
		for lx in cw:
			var i := row + lx
			var t: int = cells[i]
			var wk: bool = walk[t]
			var c: float = cost[t]
			if odd and (over.has(i) or pcs.has(i) or map.edge_costs().has(i)):
				var p := Vector2i(x0 + lx, y0 + ly)
				wk = map.walkable(p)
				c = map.move_cost(p) if wk else 0.0
			var k := ly * cw + lx
			ok[k] = 1 if wk else 0
			mil[k] = roundi(c * 1000.0) if wk else 0
	var lab := PackedByteArray()
	lab.resize(n)
	var out := []
	for k0 in n:
		if lab[k0] != 0 or ok[k0] == 0:
			continue
		if out.size() >= MAXR:
			L.crowded[bi] = true
			continue
		var r := out.size() + 1
		lab[k0] = r
		var q := PackedInt32Array([k0])
		var head := 0
		var tot := 0
		var sx := 0
		var sy := 0
		while head < q.size():
			var k: int = q[head]
			head += 1
			var lx := k % cw
			var ly := k / cw
			sx += x0 + lx
			sy += y0 + ly
			tot += mil[k]
			if lx > 0 and lab[k - 1] == 0 and ok[k - 1] == 1:
				lab[k - 1] = r
				q.append(k - 1)
			if lx + 1 < cw and lab[k + 1] == 0 and ok[k + 1] == 1:
				lab[k + 1] = r
				q.append(k + 1)
			if ly > 0 and lab[k - cw] == 0 and ok[k - cw] == 1:
				lab[k - cw] = r
				q.append(k - cw)
			if ly + 1 < ch and lab[k + cw] == 0 and ok[k + cw] == 1:
				lab[k + cw] = r
				q.append(k + cw)
		q.sort()
		out.append([q.size(), tot, sx, sy, _nearest(w, x0, y0, cw, ch, q, q.size(), sx, sy)])
	for k in n:
		label[(y0 + k / cw) * w + x0 + k % cw] = lab[k]
	return out


## Of a region's tiles (block-local indices, in order), the map index of the one nearest its centre
## (sums kept whole: n x position against the sums), the earlier on a tie.
static func _nearest(w: int, x0: int, y0: int, cw: int, _ch: int, ks: PackedInt32Array, n: int, sx: int, sy: int) -> int:
	var best := -1
	var bd := 0
	for k: int in ks:
		var dx := (x0 + k % cw) * n - sx
		var dy := (y0 + k / cw) * n - sy
		var d := dx * dx + dy * dy
		if best < 0 or d < bd:
			best = k
			bd = d
	return (y0 + best / cw) * w + x0 + best % cw


## The links block `bi` owns, as [a, b, ...] graph points: to the regions of the block to its right
## and the block below where two of their tiles touch four ways (0.91.1: only so; the corners the
## grid's diagonal once cut are gone with the diagonals).
static func _links(L: Dictionary, bi: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	var w: int = L.w
	var h: int = L.h
	var bw: int = L.bw
	var label: PackedByteArray = L.label
	var whole: PackedByteArray = L.whole
	var bx: int = bi % bw
	var x0 := bx * B
	var y0 := (bi / bw) * B
	var x1 := mini(x0 + B, w)
	var y1 := mini(y0 + B, h)
	var base := bi * MAXR - 1
	var wa: bool = whole[bi] == 1
	var right := x1 < w
	if right:   # the block to the right
		var other := base + MAXR
		var wb: bool = whole[bi + 1] == 1
		var last := -1
		for y in range(y0, y1):
			var la: int = 1 if wa else label[y * w + x1 - 1]
			var lb: int = 1 if wb else label[y * w + x1]
			if la != 0 and lb != 0 and la * 64 + lb != last:
				last = la * 64 + lb
				_add(out, base + la, other + lb)
			if wa and wb:
				break
	if y1 < h:   # the block below
		var other := base + bw * MAXR
		var wb: bool = whole[bi + bw] == 1
		var last := -1
		for x in range(x0, x1):
			var la: int = 1 if wa else label[(y1 - 1) * w + x]
			var lb: int = 1 if wb else label[y1 * w + x]
			if la != 0 and lb != 0 and la * 64 + lb != last:
				last = la * 64 + lb
				_add(out, base + la, other + lb)
			if wa and wb:
				break
	# (0.91.1: no links across a block's corners: the grid walks four ways only. A corner the old
	# diagonal could cut had both tiles beside it open, so its regions were joined through them.)
	return out


## A link once (the same pair met again along a border is not added twice).
static func _add(out: PackedInt64Array, a: int, b: int) -> void:
	for k in range(0, out.size(), 2):
		if out[k] == a and out[k + 1] == b:
			return
	out.append(a)
	out.append(b)


## The regions' graph, in block order (every block's regions, then every block's links): a point
## at each region's centre weighted by its tiles' mean cost. Built the same way whatever has
## changed, so a patched lie and one read afresh are the same graph.
static func _build_graph(L: Dictionary) -> void:
	var graph := AStar2D.new()
	var blocks: int = L.blocks
	var regions: Array = L.regions
	var n := 0
	for bi in blocks:
		n += (regions[bi] as Array).size()
	graph.reserve_space(n)
	for bi in blocks:
		var rs: Array = regions[bi]
		for r in rs.size():
			graph.add_point(bi * MAXR + r, _centre(rs[r]), _weight(rs[r]))
	var links: Array = L.links
	for bi in blocks:
		var ls: PackedInt64Array = links[bi]
		for k in range(0, ls.size(), 2):
			graph.connect_points(ls[k], ls[k + 1])
	L.graph = graph
	L.rev = int(L.rev) + 1


