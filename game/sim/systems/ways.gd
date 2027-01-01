extends RefCounted
## 1.5 (travel_time_trade, travel_time_shown; the designer: "how long does it take me to get there",
## and "village A should take into account the fact that they can get to me quicker than village B
## because of my stone road - so I get more trade as a reward for building it"): how long it is from
## each village to each other by the way there is, on foot and by cart, in place of the straight line
## on the map wherever trade weighs a journey (Rounds, Mercantile, Selling).
##
##  - **A way** is measured along the route walkers take (Roads.stage, chained): the sum of its tiles'
##    move cost, so paths, bridges, woods, and pits all count. In tiles of open ground: x
##    `clock.tile_walk_seconds` is the walk. A cart's (`cart_cost`) is a route of its own: woods, rock,
##    water, and fords stop it, a bridge or a road laid through the trees doesn't, and open ground
##    costs it twice what a road does.
##  - **Kept** on the place whose id sorts first, `ai.ways` {other: [foot, cart, day, stop, x, y]}, the
##    costs in tenths of a tile, -1 for no way; `stop` what bars the cart ("ford", "woods", "rock",
##    "water") and where. Whole numbers and words, saved, so a reload weighs what the game it left did.
##  - **Measured again** only when it may have changed: a path laid or taken up, a bridge, or ground
##    worked near the line between the two marks the pair (`touch`: `ai.ways_due`), and one pair a
##    game minute is measured from 03:05 (`minute`), the player's own village's first; one not looked
##    at for STALE_DAYS is too, for what wears in slowly. In a skip a new pair a day, or a marked one
##    every SKIP_EVERY days.
##  - **Not measured yet** (a new world's first night): the straight line, as until 1.5.
## Driven by: nothing of its own: the wants that send people out to trade (Rounds, Selling, Mercantile) weigh
## the journey by it, so the nearest answer to a want is the quickest to reach.
## Over-optimised: a village at the end of every road is quick for traders, and for whoever would rob it.
##  - `between` is a way as the reach constants have it (Rounds.REACH in tiles as the crow flies):
##    the cost over TYPICAL, what an ordinary way costs a straight tile, measured over two worlds.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Roads := preload("res://sim/systems/roads.gd")

const ROUNDS := "res://sim/systems/rounds.gd"
const KEY := "ways"
const DUE := "ways_due"
const TOLD := "ways_told"        # on the player's village: {other: [foot, cart]} as last told
const TYPICAL := 1.2             # an ordinary way's cost a straight tile
const FROM := 185                # minute of the night the measuring starts (03:05)
const MINUTES := 100             # ...and how long it may go on
const STALE_DAYS := 20
const SKIP_EVERY := 4
const NEAR := 1.25               # ground this much round about (x the straight line, + NEAR_TILES) may be on the way
const NEAR_TILES := 16.0
const CART_FAR := 260.0          # straight tiles: past this a cart's way isn't looked for
const CART_ROOM := 48            # tiles round the two ends a cart's way is looked for in
const SPAN_COST := 40.0          # a tile of water when bridges are thought of: a long way round is better than a bridge
const FORD_BY := 6               # a ford this near a stream's crossing is the ford in the way
const CART_ROUGH := 2.0          # a cart on open ground, against a road
const ROAD := 0.8                # the move cost that is a road to a cart: 1
const QUICKER := 0.9             # told when the walk is this share of what was last told, or less...
const QUICKER_TILES := 30.0      # ...and this much shorter (half an hour)
const NONE := {}

static var off := false          # tools: the before (the straight line)


# --- reading -------------------------------------------------------------------------------------

static func _entity(world, pid: String):
	return world.entities.get(int(world.place_ids[pid])) if world.place_ids.has(pid) else null


## The pair as measured, [] when it hasn't been.
static func way(world, a: String, b: String) -> Array:
	var e = _entity(world, a if a < b else b)
	if e == null or not e.ai.has(KEY):
		return []
	return e.ai[KEY].get(b if a < b else a, [])


## The walk between two villages in tiles of open ground; INF with no way there.
static func cost(world, a: String, b: String) -> float:
	if a == b:
		return 0.0
	var w: Array = [] if off else way(world, a, b)
	if w.is_empty():
		return _straight(world, a, b) * (1.0 if off else TYPICAL)
	return INF if int(w[0]) < 0 else int(w[0]) / 10.0


## The walk as the reaches have it (Rounds.REACH, FAR_REACH).
static func between(world, a: String, b: String) -> float:
	return _straight(world, a, b) if off else cost(world, a, b) / TYPICAL


## A cart's way in tiles of road; INF when it can't get there, or it isn't known.
static func cart(world, a: String, b: String) -> float:
	var w := way(world, a, b)
	return INF if w.is_empty() or int(w[1]) < 0 else int(w[1]) / 10.0


## Hours at an unburdened walk.
static func hours(defs, tiles: float) -> float:
	return tiles * float(defs.config.clock.tile_walk_seconds) / 3600.0


static func _straight(world, a: String, b: String) -> float:
	return Vector2(Places.area(world, a).get_center()).distance_to(Vector2(Places.area(world, b).get_center()))


# --- measuring -----------------------------------------------------------------------------------

## The villages of this map, in its order.
static func _villages(world) -> Array:
	var out := []
	for p in world.map.places:
		var pid := String(p.id)
		if world.place_ids.has(pid) and not Places.is_group_home(pid) and world.entities.has(int(world.place_ids[pid])):
			out.append(pid)
	return out


## The pairs to measure now, the most wanted first: the player's village's before others, a pair never
## measured before one marked, one marked before one gone stale (`stale` false: those are left).
static func wanted(world, stale := true) -> Array:
	var pc = world.pc_entity()
	var home: String = Places.home_id(world, pc) if pc != null else ""
	var today: int = Clock.day(world.time)
	var ids := _villages(world)
	ids.sort()
	var far: float = Lazy.l(ROUNDS).FAR_REACH
	var out := []
	for i in ids.size():
		var a: String = ids[i]
		var e = _entity(world, a)
		var kept: Dictionary = e.ai.get(KEY, NONE)
		var due: Dictionary = e.ai.get(DUE, NONE)
		for j in range(i + 1, ids.size()):
			var b: String = ids[j]
			var rank := 0
			if not kept.has(b):
				if _straight(world, a, b) > far:
					continue
			elif due.has(b):
				rank = 1
			elif stale and today - int(kept[b][2]) >= STALE_DAYS:
				rank = 2
			else:
				continue
			out.append([0 if home in [a, b] else 1, rank, a, b])
	out.sort()
	return out


static func measure(world, defs, a: String, b: String) -> Array:
	var from := _spot(world, defs, a)
	var to := _spot(world, defs, b)
	var foot := foot_cost(world.map, from, to)
	var row := [-1 if foot == INF else roundi(foot * 10.0), -1, Clock.day(world.time), "", 0, 0]
	if foot != INF and _straight(world, a, b) <= CART_FAR:
		var c := cart_way(world, defs, from, to)
		if float(c.cost) != INF:
			row[1] = roundi(float(c.cost) * 10.0)
		else:
			row[3] = String(c.stop)
			row[4] = int(c.at.x)
			row[5] = int(c.at.y)
	var e = _entity(world, a if a < b else b)
	var o: String = b if a < b else a
	if not e.ai.has(KEY):
		e.ai[KEY] = {}
	e.ai[KEY][o] = row
	if e.ai.has(DUE):
		e.ai[DUE].erase(o)
		if e.ai[DUE].is_empty():
			e.ai.erase(DUE)
	return row


## Where a carrier would deal there (Rounds), or the nearest ground to it that can be stood on.
static func _spot(world, defs, pid: String) -> Vector2i:
	var p: Vector2i = Lazy.l(ROUNDS)._deal_spot(world, defs, pid, Places.area(world, pid).get_center())
	return _nearest(p, 12, func(q): return world.map.walkable(q) and not world.map.walled(q))


static func _nearest(p: Vector2i, reach: int, ok: Callable) -> Vector2i:
	if ok.call(p):
		return p
	for r in range(1, reach + 1):
		for dy in range(-r, r + 1):
			for dx in ([-r, r] if absi(dy) < r else range(-r, r + 1)):
				if ok.call(p + Vector2i(dx, dy)):
					return p + Vector2i(dx, dy)
	return p


## The walk's tiles, stage by stage as a walker takes it; [] with no way.
static func foot_route(map, from: Vector2i, to: Vector2i) -> Array:
	var out := []
	var at := from
	for _i in Roads.MAX_STAGES:
		if at == to:
			break
		var st: Array = Roads.stage(map, at, to)
		if st.is_empty():
			return []
		out.append_array(st)
		at = st[-1]
	return out if at == to else []


static func foot_cost(map, from: Vector2i, to: Vector2i) -> float:
	if from == to:
		return 0.0
	var route := foot_route(map, from, to)
	if route.is_empty():
		return INF
	var c := 0.0
	for p: Vector2i in route:
		c += map.move_cost(p)
	return c


# --- a cart's way ---------------------------------------------------------------------------------

## What bars a cart at `p`: "" (nothing), "ford", "water", "woods", "rock", or "wall".
static func cart_bar(world, p: Vector2i) -> String:
	var m = world.map
	if not m.in_bounds(p):
		return "rock"
	if m.walled(p):
		return "wall"
	if world._bridge_at.has(p):
		return ""
	if m.has_tag(p, "ford"):
		return "ford"
	if m.has_tag(p, "water"):
		return "water"
	if m.has_tag(p, "forest"):
		return "" if world.paths.has(p.y * m.width + p.x) else "woods"   # (a road through the trees is a road)
	return "rock" if m.has_tag(p, "rock") or m.has_tag(p, "rubble") or m.has_tag(p, "ore") or not m.walkable(p) else ""


## How slow `p` is to a cart that can stand there, a road 1.
static func cart_cost(world, p: Vector2i) -> float:
	var c: float = world.map.move_cost(p)
	return c / ROAD if c < 1.0 or world._bridge_at.has(p) else c * CART_ROUGH


## A cart's grid over `box`: only as long as the search (a second grid of the whole land would be
## tens of MB kept for a few searches a night).
static func cart_grid(world, box: Rect2i, wet = null) -> AStarGrid2D:   # (`wet`, an Array: the runs of open water, for `_wet_way`)
	var m = world.map
	box = box.intersection(Rect2i(0, 0, m.width, m.height))
	var g := AStarGrid2D.new()
	g.region = box
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	g.update()
	var kind := {}   # terrain -> its weight, or -1 (barred): the ground alone, read at the first tile of it
	var w: int = m.width
	var cells: PackedByteArray = m.cells
	var walk: Array = m.walkable_by_terrain()
	var cost_of: Array = m.cost_by_terrain()
	for y in range(box.position.y, box.end.y):
		var row: int = y * w
		var x: int = box.position.x
		while x < box.end.x:
			var t: int = cells[row + x]
			var x0 := x
			x += 1
			while x < box.end.x and cells[row + x] == t:
				x += 1
			if not kind.has(t):
				var barred: bool = not walk[t]
				for tag in ["water", "ford", "forest", "rock", "rubble", "ore"]:
					barred = barred or m.has_tag(Vector2i(x0, y), tag)
				kind[t] = -1.0 if barred else (float(cost_of[t]) / ROAD if float(cost_of[t]) < 1.0 else float(cost_of[t]) * CART_ROUGH)
			if kind[t] < 0.0:
				g.fill_solid_region(Rect2i(x0, y, x - x0, 1), true)
				if wet != null and not walk[t] and m.has_tag(Vector2i(x0, y), "water"):
					wet.append(Rect2i(x0, y, x - x0, 1))
			elif kind[t] != 1.0:
				g.fill_weight_scale_region(Rect2i(x0, y, x - x0, 1), kind[t])
	for src in [world.paths, m.edge_costs()]:
		for i: int in src:
			_cart_tile(world, g, Vector2i(i % w, i / w))
	for p: Vector2i in world._bridge_at:
		_cart_tile(world, g, p)
	for i: int in m.walled_tiles():
		_cart_tile(world, g, Vector2i(i % w, i / w))
	return g


static func _cart_tile(world, g: AStarGrid2D, p: Vector2i) -> void:
	if not g.is_in_boundsv(p):
		return
	var bar := cart_bar(world, p) != ""
	g.set_point_solid(p, bar)
	g.set_point_weight_scale(p, 1.0 if bar else cart_cost(world, p))


## A cart's way from by `from` to by `to`: {cost, route} or {cost INF, stop, at}: the first thing in its
## way along the walkers' road.
static func cart_way(world, defs, from: Vector2i, to: Vector2i) -> Dictionary:
	var ok := func(q): return cart_bar(world, q) == ""
	var a := _nearest(from, 12, ok)
	var b := _nearest(to, 12, ok)
	var water := []
	var g := cart_grid(world, Rect2i(a, Vector2i.ONE).merge(Rect2i(b, Vector2i.ONE)).grow(CART_ROOM), water)
	if not g.is_point_solid(a) and not g.is_point_solid(b):
		var route: Array = g.get_id_path(a, b)
		if not route.is_empty():
			route.remove_at(0)
			var c := 0.0
			for p: Vector2i in route:
				c += g.get_point_weight_scale(p)
			return {"cost": c, "route": route}
		var wet := _wet_way(world, defs, g, a, b, water)
		if not wet.is_empty():
			return wet
	for p: Vector2i in foot_route(world.map, from, to):
		var bar := cart_bar(world, p)
		if bar != "":
			return {"cost": INF, "stop": bar, "at": p}
	return {"cost": INF, "stop": "woods", "at": from}


## 1.5 (cart_bridges): with no way for a cart as the land lies, the way there would be with its streams
## bridged: {cost INF, stop, at, spans}, `at` the water its first bridge would stand on and `stop` "ford"
## when a ford is the crossing there now; {} when bridges alone wouldn't open it (`g` is spent on it).
static func _wet_way(world, defs, g: AStarGrid2D, a: Vector2i, b: Vector2i, water: Array) -> Dictionary:
	var Crossings = Lazy.l("res://sim/systems/crossings.gd")
	for r: Rect2i in water:
		g.fill_solid_region(r, false)
		g.fill_weight_scale_region(r, SPAN_COST)
	for p: Vector2i in world._bridge_at:
		_cart_tile(world, g, p)
	var runs := []   # each stream on the way: [the ground before it, its water, the ground after]
	var last := Vector2i(-1, -1)
	var over := false
	for q: Vector2i in g.get_id_path(a, b):
		var is_wet: bool = cart_bar(world, q) == "water"
		if is_wet and not over:
			runs.append([last, [], q])
		if is_wet:
			runs[-1][1].append(q)
		elif over:
			runs[-1][2] = q
		over = is_wet
		last = q
	var first := Vector2i(-1, -1)
	for run in runs:
		var at: Vector2i = Crossings.spot(world, defs, run[1], run[0], run[2])
		if at.x < 0:
			return NONE   # (too wide for any bridge, or no bank a cart can get off it on)
		if first.x < 0:
			first = at
	if first.x < 0:
		return NONE
	var stop := "water"
	for dy in range(-FORD_BY, FORD_BY + 1):
		for dx in range(-FORD_BY, FORD_BY + 1):
			if world.map.in_bounds(first + Vector2i(dx, dy)) and world.map.has_tag(first + Vector2i(dx, dy), "ford"):
				stop = "ford"
	return {"cost": INF, "stop": stop, "at": first, "spans": runs.size()}


# --- when --------------------------------------------------------------------------------------------

## Ground changed underfoot at `tiles`: the pairs it may lie between are marked. Nothing while a world
## is being loaded or made (`world.ways_live`).
static func touch(world, tiles: Array) -> void:
	if not world.ways_live or tiles.is_empty():
		return
	for p in world.map.places:
		var a := String(p.id)
		var e = _entity(world, a)
		if e == null or not e.ai.has(KEY):
			continue
		var at := Vector2(Places.area(world, a).get_center())
		for b in e.ai[KEY]:
			if e.ai.get(DUE, NONE).has(b) or not world.place_ids.has(b):
				continue
			var to := Vector2(Places.area(world, b).get_center())
			var most := at.distance_to(to) * NEAR + NEAR_TILES
			for t: Vector2i in tiles:
				if at.distance_to(t) + to.distance_to(t) <= most:
					if not e.ai.has(DUE):
						e.ai[DUE] = {}
					e.ai[DUE][b] = 1
					break


## Live, once a game minute (Sim): one pair, in the small hours.
static func minute(world, defs) -> void:
	var m: int = (world.time % Clock.DAY) / 60
	if off or world.skipping or m < FROM or m >= FROM + MINUTES:
		return
	var w := wanted(world)
	if not w.is_empty():
		measure(world, defs, w[0][2], w[0][3])
	else:
		Lazy.l("res://sim/systems/imprint.gd").trip_due(world, defs)   # 1.6 (land_shows_kind): then a far trader's road worn, one a minute


## The day step: one never measured, or now and then one marked.
static func day_step(world, defs) -> void:
	Lazy.l("res://sim/systems/imprint.gd").trip_due(world, defs)   # 1.6 (land_shows_kind): the roads the day's traders wore, a pair a day
	if off:
		return
	var w := wanted(world, false)
	for row in w:   # (one never measured before any marked again: the player's village's, marked all the time, kept every other pair waiting for years, so no village knew of a way for a cart)
		if int(row[1]) == 0:
			measure(world, defs, row[2], row[3])
			return
	if not w.is_empty() and Clock.day(world.time) % SKIP_EVERY == 0:
		measure(world, defs, w[0][2], w[0][3])


# --- telling ------------------------------------------------------------------------------------------

## Of a morning (Rounds.hour): a way from the player's village that has got a good deal shorter, or that a
## cart can take now, is said once: event `way_quicker` {place, to, was, now, cart} in tenths.
static func tell(world, _defs) -> void:
	var pc = world.pc_entity()
	if off or pc == null or not pc.alive:
		return
	var home := Places.home_id(world, pc)
	var e = _entity(world, home) if home != "" and not Places.is_group_home(home) else null
	if e == null:
		return
	var told: Dictionary = e.ai.get(TOLD, {})
	var ids := _villages(world)
	ids.sort()
	for o in ids:
		var w := way(world, home, o) if o != home else []
		if w.is_empty() or int(w[0]) < 0:
			continue
		var was: Array = told.get(o, [])
		if was.is_empty():
			told[o] = [int(w[0]), int(w[1])]
			continue
		var quicker: bool = int(w[0]) <= int(was[0]) * QUICKER and int(was[0]) - int(w[0]) >= QUICKER_TILES * 10.0
		var opened: bool = int(was[1]) < 0 and int(w[1]) >= 0
		if quicker or opened:
			world.record("way_quicker", [pc.id], {"place": home, "to": o, "was": int(was[0]), "now": int(w[0]), "cart": 1 if opened else 0})
		if quicker or int(w[0]) > int(was[0]):
			was[0] = int(w[0])   # (a way that got longer is measured from there; a little shorter adds up)
		was[1] = int(w[1])
		told[o] = was
	if not told.is_empty():
		e.ai[TOLD] = told
