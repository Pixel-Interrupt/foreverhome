extends RefCounted
## 0.85 (layout): where a village builds. The designer: villagers built only round a village's
## edge, never in the middle ("Priorities.site_for refused any footprint within a tile of a path or
## of village ground"); "try and get them to cluster things a bit: food production in one cluster,
## industry in one cluster, residential in one cluster... some outliers will give it a more
## lifelike look"; and palisades "where roads leave the village, since bandits come along the roads".
##
## - **Groups** (`group`): every buildable kind is home, food, industry, military or none, read from
##   its data where the data says (a bed: home; what its store keeps: weapons military, farm tools
##   food, a craft's stock industry; the skills it serves; the skills of the work done at its
##   stations, the shared fire left out; what it does: a watch military, a market industry, worship
##   and recovery home), else `TABLE`. None: walls (placed on the roads), graves, bridges, boats,
##   lamps, shrines to the gods. Worked out once per definitions.
## - **Clustering** (`scorer`, `cost`): Priorities.site_for's candidates (open ground at home, a
##   tile clear of everything else) are ranked by the walk from the home's middle as before, less
##   `SAME_PULL` a tile of a same-group building or plan within `NEAR` of the footprint (to `CAP`
##   tiles), plus `OTHER_PUSH` a tile of another group's, plus a hashed jitter of up to `JITTER`
##   tiles. One placement in `OUTLIER_ONE_IN` (a hash of the home, the kind and how many buildings
##   it has) leaves the groups out: an outlier, where the middle and the jitter put it. No draw on
##   the world's rng; the same world gives the same site.
## - **Walls on the roads** (`wall_site`, `walls_wanted`): the roads (terrain `path`) leaving the
##   home's area, each found where it crosses the `RING` tiles about it; across each, perpendicular
##   to it, a stretch either side of the road with the road itself the gap (a road running east-west
##   takes the north-south kind: the data's `turned`). The road the household's newest word of
##   trouble (a threat news piece placed outside home) is nearest first, then the others. A gate
##   begun is finished before the next road's.
## Asked only when a building is planned (Priorities.plan, Buildings.want while warned): nothing a
## tick or a think.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const GROUPS := ["home", "food", "industry", "military"]
## The kinds the data doesn't place (a general store, the fire in the yard, a well).
const TABLE := {"storehouse": "food", "stone_storehouse": "food", "root_cellar": "food", "pen": "food",
		"nest": "food", "well": "home", "campfire": "home"}
const SKILL_GROUP := {"farming": "food", "cooking": "food", "foraging": "food", "animal_handling": "food",
		"smithing": "industry", "crafting": "industry", "melee": "military", "ranged": "military"}
const KEEPS_GROUP := {"weapon": "military", "armour": "military", "shield": "military", "farm_tools": "food",
		"fibre": "industry", "timber": "industry"}   # (and any "work_<station>": industry)
const EFFECT_GROUP := {"watch": "military", "sight": "military", "muster": "military", "market": "industry",
		"works": "industry", "craft_levels": "industry", "worship": "home", "recovery": "home"}

const NEAR := 4             # a building this near a footprint counts toward its cluster
const SAME_PULL := 2        # a tile of the same group near: worth this many tiles nearer the middle
const OTHER_PUSH := 1       # a tile of another group near: this many further
const CAP := 12             # tiles counted each way at most
const JITTER := 3           # a hashed 0..JITTER tiles on each candidate
const OUTLIER_ONE_IN := 6   # one placement in this many ignores the groups

const RING := 3             # road tiles this far outside the area are where a road leaves it
const WALLS_LEAST := 2      # stretches wanted while warned (Buildings.WALLS_WANTED, as before)...
const WALLS_MOST := 4       # ...and up to this many while a road still has a gate to finish
const GATE_IN := 3          # a gate already begun is looked for this far inside the area (it grows over walls)
const GATE_OUT := 3         # and a new one set up to this far past where the road leaves
const ACROSS_MOST := 2      # a line the road runs along for more than this isn't across it
const RUN_LOOK := 4         # the road looked for this far along a line from where it crossed the edge

static var _groups := {}    # defs instance id -> {kind: group}
static var _wall_memo := {}


# --- groups ------------------------------------------------------------------------------------

## The group a kind of building clusters with: "home", "food", "industry", "military" or "".
static func group(defs, type: String) -> String:
	var key: int = defs.get_instance_id()
	var m = _groups.get(key)
	if m == null:
		m = _derive(defs)
		_groups[key] = m
	return String(m.get(type, ""))


static func _derive(defs) -> Dictionary:
	var by_station := {}   # station tag -> {group: processes}
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var st = d.get("requires", {}).get("station", null)
		var g := String(SKILL_GROUP.get(String(d.get("skill", "")), ""))
		if st == null or g == "":
			continue
		for s in (st if st is Array else [st]):
			var c: Dictionary = by_station.get(String(s), {})
			c[g] = int(c.get(g, 0)) + 1
			by_station[String(s)] = c
	var out := {}
	for id in defs.listed("structures"):
		out[id] = _group_of(defs.get_def("structures", id), String(id), by_station)
	return out


static func _group_of(d: Dictionary, id: String, by_station: Dictionary) -> String:
	if TABLE.has(id):
		return String(TABLE[id])
	var eff: Dictionary = d.get("effects", {})
	if not d.has("build") or eff.has("defence") or eff.has("trench") or d.has("grave") or d.has("bridge") or d.has("raft") \
			or d.has("lamp") or d.has("god_shrine") or d.has("turned") or d.has("caps"):   # (1.5: a wall's post)
		return ""
	if int(d.get("capacity", 0)) > 0:
		return "home"
	for k in d.get("storage", {}).get("keeps", []):
		if String(k).begins_with("work_"):
			return "industry"
		if KEEPS_GROUP.has(String(k)):
			return String(KEEPS_GROUP[k])
	for sk in d.get("serves", []):
		if SKILL_GROUP.has(String(sk)):
			return String(SKILL_GROUP[sk])
	var votes := {}
	for t in d.get("station_tags", []):
		if String(t) == "fire":   # (the hearth, the forge's fire and the campfire share it)
			continue
		var c: Dictionary = by_station.get(String(t), {})
		for g in c:
			votes[g] = int(votes.get(g, 0)) + int(c[g])
	var best := ""
	for g in GROUPS:
		if int(votes.get(g, 0)) > int(votes.get(best, 0)):
			best = g
	if best != "":
		return best
	for k in eff:
		if EFFECT_GROUP.has(String(k)):
			return String(EFFECT_GROUP[k])
	return ""


# --- 1.5 (plant_style): how a village lays out its fields ----------------------------------------
# The designer (2026-12-12): "Planting style by village kind (rows, clusters, outside the border)". Its
# strongest way of life says (themes.json `fields_lie`): a farming village ploughs in straight rows, one
# field in line with the next; where they arm, mine, or herd, the fields lie outside the village's first
# ground, which is kept for the yard and the pens; anyone else digs plots beside each other, as before. As a
# village's ways change, its new fields follow; none is ever moved.
# Driven by: food. How many fields, and when, is still the household's own want (Priorities.fields_wanted).
# Over-optimised: fields side by side are quick to work, and blight and deer go from one to the next.
# Ties and cost: Priorities.site_for's own search, a few sums a candidate; nothing kept, nothing a tick.

const ROW := 60            # tiles nearer the middle a field in line with another beside it is worth...
const COLUMN := 40         # ...and one squarely above or below another, so rows stack into a block
const BESIDE := 20         # plots: worth this a field within three tiles
const OUT_COST := 400      # outside: a field on the village's first ground (only if there's nowhere else)

const OVER_WATER := 200    # outside: ...or across a stream from it, the long way round to work

## What `field_cost` reads for the village whose area is `home`: {lie, at: {field's corner: true}, keep: Rect2i}.
static func fields_about(world, defs, home: Rect2i) -> Dictionary:
	var out := {"lie": "plots", "at": {}, "keep": Rect2i()}
	var mid := home.get_center()
	var pl: Dictionary = world.map.place_at(mid) if world.map.in_bounds(mid) else {}
	if pl.is_empty():
		return out
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	for th in Bent.top(world, defs, String(pl.id), 1):
		out.lie = String(Bent.theme(defs, th).get("fields_lie", "plots"))
	if out.lie == "outside":
		out.keep = Places.base_area(world, String(pl.id))
		out["map"] = world.map
	elif out.lie == "rows":
		for s in world.structures + world.plans:
			if String(s.type) == "field":
				out.at[Vector2i(int(s.pos[0]), int(s.pos[1]))] = true
	return out


## What a field `fw` x `fh` at (x, y) costs beyond the walk, `beside` the fields within three tiles of it.
static func field_cost(about: Dictionary, x: int, y: int, fw: int, fh: int, beside: int) -> int:
	match String(about.lie):
		"rows":   # (a tile's walk between one and the next, as every building has)
			var at: Dictionary = about.at
			var c := 0
			if at.has(Vector2i(x - fw - 1, y)) or at.has(Vector2i(x + fw + 1, y)):
				c -= ROW
			if at.has(Vector2i(x, y - fh - 1)) or at.has(Vector2i(x, y + fh + 1)):
				c -= COLUMN
			return c
		"outside":
			return (OUT_COST if (about.keep as Rect2i).intersects(Rect2i(x, y, fw, fh)) else (OVER_WATER if _over_water(about.map, about.keep, Vector2i(x, y)) else 0)) - beside * BESIDE
	return -beside * BESIDE


## Whether water lies straight between `p` and the nearest of the ground `keep`.
static func _over_water(map, keep: Rect2i, p: Vector2i) -> bool:
	var to := p.clamp(keep.position, keep.end - Vector2i.ONE)
	var n := maxi(absi(to.x - p.x), absi(to.y - p.y))
	for k in range(1, n):
		var q := Vector2i((Vector2(p).lerp(Vector2(to), float(k) / n)).round())
		if map.has_tag(q, "water"):
			return true
	return false


# --- clustering --------------------------------------------------------------------------------

## What ranks a candidate site for `type` at `home`: corner sums of same-group and other-group
## building tiles (structures and plans) over the home area grown by NEAR, the jitter's key and
## whether this placement is an outlier. {} for a kind of no group (the middle and the jitter only).
static func scorer(world, defs, home: Rect2i, type: String) -> Dictionary:
	var g := group(defs, type)
	var here: Array = Places.in_area(world, home)
	var k := _mix(_mix(_mix(home.position.x, home.position.y), type.hash()), here.size())
	var sc := {"g": g, "k": k, "box": home.grow(NEAR), "same": PackedInt32Array(), "other": PackedInt32Array()}
	if g == "" or k % OUTLIER_ONE_IN == 0:
		return sc
	var box: Rect2i = sc.box
	var bw := box.size.x
	var bh := box.size.y
	var same := PackedInt32Array()
	var other := PackedInt32Array()
	same.resize((bw + 1) * (bh + 1))
	other.resize((bw + 1) * (bh + 1))
	var cell := {}   # tile -> 1 same, 2 other
	var lay := func(t: String, pos: Vector2i) -> void:
		var og := group(defs, t)
		if og == "":
			return
		var fp: Array = defs.get_def("structures", t).footprint
		for dy in int(fp[1]):
			for dx in int(fp[0]):
				var p := pos + Vector2i(dx, dy)
				if box.has_point(p):
					cell[p] = 1 if og == g else 2
	for s in here:
		lay.call(String(s.type), Vector2i(int(s.pos[0]), int(s.pos[1])))
	for pl in world.plans:
		var pp := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
		if box.grow(3).has_point(pp):
			lay.call(String(pl.type), pp)
	for y in bh:
		for x in bw:
			var i := (y + 1) * (bw + 1) + x + 1
			var up := y * (bw + 1) + x + 1
			var c := int(cell.get(box.position + Vector2i(x, y), 0))
			same[i] = (1 if c == 1 else 0) + same[i - 1] + same[up] - same[up - 1]
			other[i] = (1 if c == 2 else 0) + other[i - 1] + other[up] - other[up - 1]
	sc.same = same
	sc.other = other
	return sc


## The cost of a footprint `fw` x `fh` at (x, y) (lower is better): the walk from `mid`, the
## groups' pull and push, the jitter.
static func cost(sc: Dictionary, x: int, y: int, fw: int, fh: int, mid: Vector2i) -> int:
	var c: int = absi(x - mid.x) + absi(y - mid.y) + _mix(_mix(x, y), int(sc.k)) % (JITTER + 1)
	if sc.same.is_empty():
		return c
	var box: Rect2i = sc.box
	var x0 := clampi(x - NEAR - box.position.x, 0, box.size.x)
	var y0 := clampi(y - NEAR - box.position.y, 0, box.size.y)
	var x1 := clampi(x + fw + NEAR - box.position.x, 0, box.size.x)
	var y1 := clampi(y + fh + NEAR - box.position.y, 0, box.size.y)
	var r := box.size.x + 1
	var same: PackedInt32Array = sc.same
	var other: PackedInt32Array = sc.other
	var ns := same[y1 * r + x1] - same[y0 * r + x1] - same[y1 * r + x0] + same[y0 * r + x0]
	var no := other[y1 * r + x1] - other[y0 * r + x1] - other[y1 * r + x0] + other[y0 * r + x0]
	return c - SAME_PULL * mini(ns, CAP) + OTHER_PUSH * mini(no, CAP)


## A small whole-number hash (never negative).
static func _mix(a: int, b: int) -> int:
	var h := (a * 73856093) ^ (b * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	return (h ^ (h >> 16)) & 0x3fffffff


# --- walls on the roads ------------------------------------------------------------------------

## Whether a tile is road: the map's own roads (terrain `path`).
static func _road(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.terrain_at(p) == "path"


## Where roads leave `home`: [{at (where it crosses the area's edge: the road tile just outside
## it), ew (it leaves east or west), out (+1 east or south, -1 west or north)}], in the order the
## ring is read. A road in the ring that never touches the area passes by: not an exit.
static func exits(world, home: Rect2i) -> Array:
	var key := "%s|%s" % [world.map.ground_key(), home]   # (0.85 speed: the ground's alone; kept while it stands)
	var got = _exits_memo.get(key)
	if got != null:
		return (got as Array).duplicate()
	if _exits_memo.size() > 64:
		_exits_memo = {}
	var out := _exits(world, home)
	_exits_memo[key] = out
	return out.duplicate()

static var _exits_memo := {}

static func _exits(world, home: Rect2i) -> Array:
	var ring := home.grow(RING)
	var seen := {}
	var out := []
	for y in range(ring.position.y, ring.end.y):
		for x in range(ring.position.x, ring.end.x):
			var p := Vector2i(x, y)
			if seen.has(p) or home.has_point(p) or not _road(world, p):
				continue
			seen[p] = true
			var stack := [p]
			var cross := p
			var cross_d := 1 << 30
			while not stack.is_empty():
				var q: Vector2i = stack.pop_back()
				var d := _outside(home, q)
				if d < cross_d:
					cross_d = d
					cross = q
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						var o: Vector2i = q + Vector2i(dx, dy)
						if not seen.has(o) and ring.has_point(o) and not home.has_point(o) and _road(world, o):
							seen[o] = true
							stack.append(o)
			if cross_d > 1:
				continue
			var east := cross.x - (home.end.x - 1)
			var west := home.position.x - cross.x
			var south := cross.y - (home.end.y - 1)
			var north := home.position.y - cross.y
			var ew: bool = maxi(east, west) >= maxi(south, north)
			out.append({"at": cross, "ew": ew, "out": (1 if east > 0 else -1) if ew else (1 if south > 0 else -1)})
	return out


## How far outside `home` a tile is, as the king walks (0 inside).
static func _outside(home: Rect2i, q: Vector2i) -> int:
	return maxi(0, maxi(maxi(home.position.x - q.x, q.x - (home.end.x - 1)), maxi(home.position.y - q.y, q.y - (home.end.y - 1))))


## The newest word of trouble a household carries that places it outside home: where, or (-1, -1).
static func trouble_at(world, home: Rect2i, people: Array) -> Vector2i:
	var News = Lazy.l("res://sim/systems/news.gd")
	var best := Vector2i(-1, -1)
	var best_t := -1
	for o in people:
		for it in o.ai.get("news", []):
			if not String(it.get("k", "")) in News.THREAT_SAFETY_KINDS or int(it.get("t", -1)) <= best_t:
				continue
			var at: Vector2i = News.where(world, it)
			if at.x >= 0 and not home.grow(2).has_point(at):
				best = at
				best_t = int(it.t)
	return best


## The wall kind of `type`'s family (itself, its `turned` kind, or the kind turned from it) whose
## footprint runs across a road running east-west (`ew`: one wide, long north-south) or north-south.
static func _wall_kind(defs, type: String, ew: bool) -> String:
	var base := String(defs.get_def("structures", type).get("turned", type))
	for id in defs.listed("structures"):
		if id != base and String(defs.get_def("structures", id).get("turned", "")) != base:
			continue
		var fp: Array = defs.get_def("structures", id).footprint
		if (int(fp[0]) == 1) == ew and int(fp[0]) != int(fp[1]):
			return id
	return type


## The next stretch of wall for `home`: {type, at} or {} when every road leaving it is walled (or
## none can be). Kept for the game hour while nothing is built or planned.
static func wall_site(world, defs, home: Rect2i, type: String, people: Array) -> Dictionary:
	var key := "%d|%s|%s|%d|%d|%d" % [world.get_instance_id(), home, type, int(world.structures_gen), world.plans.size(), int(world.time / 3600)]
	if _wall_memo.has(key):
		return _wall_memo[key]
	if _wall_memo.size() > 64:
		_wall_memo = {}
	var out := {}
	var ex: Array = exits(world, home)
	var trouble := trouble_at(world, home, people)
	if trouble.x >= 0:
		ex.sort_custom(func(a, b): return (a.at - trouble).length_squared() < (b.at - trouble).length_squared())
	for e in ex:
		var got := _gate(world, defs, home, type, e)
		if got.has("type"):
			out = got
			break
	_wall_memo[key] = out
	return out


## How many stretches a warned household wants: two a road leaving home, WALLS_LEAST to WALLS_MOST.
static func walls_wanted(world, home: Rect2i) -> int:
	return clampi(2 * exits(world, home).size(), WALLS_LEAST, WALLS_MOST)


## One road's gate: the line across it (a column for a road running east-west, else a row) where a
## stretch of it already stands or is planned, else the first from where the road leaves outward
## with room both sides (else one side); its next free stretch, {} when it is finished or nothing fits.
static func _gate(world, defs, home: Rect2i, type: String, e: Dictionary) -> Dictionary:
	var ew: bool = e.ew
	var kind := _wall_kind(defs, type, ew)
	var fp: Array = defs.get_def("structures", kind).footprint
	var length := int(fp[1]) if ew else int(fp[0])
	var out_sign: int = e.out
	var target: int = e.at.y if ew else e.at.x   # (where along the edge the road crosses it)
	# the lines across the road, from GATE_IN inside the area to GATE_OUT past the ring's road
	var lines := []
	var inner: int = (home.end.x - 1 if out_sign > 0 else home.position.x) if ew else (home.end.y - 1 if out_sign > 0 else home.position.y)
	for i in range(-GATE_IN, RING + GATE_OUT + 1):
		lines.append(inner + out_sign * i)
	var cands := []   # [line index, slots]
	for li in lines.size():
		var run := _run(world, ew, int(lines[li]), target)
		if run.is_empty():
			continue
		var slots := []
		for side in [-1, 1]:
			var start: int = (run[0] - length) if side < 0 else (run[1] + 1)
			var at := Vector2i(int(lines[li]), start) if ew else Vector2i(start, int(lines[li]))
			slots.append({"at": at, "state": _slot(world, defs, kind, at, fp)})
		cands.append([li, slots, run[1] - run[0] + 1])
	for c in cands:   # a gate begun: finish it
		if c[1].any(func(s): return s.state == "ours"):
			for s in c[1]:
				if s.state == "free":
					return {"type": kind, "at": s.at}
			return {}
	var one := {}
	for c in cands:
		if int(c[0]) <= GATE_IN or int(c[2]) > ACROSS_MOST:
			continue   # (a new gate stands where the road has left, not inside, and across it: not where it bends along the line)
		var free: Array = c[1].filter(func(s): return s.state == "free")
		if free.size() == 2:
			return {"type": kind, "at": free[0].at}
		if free.size() == 1 and one.is_empty():
			one = {"type": kind, "at": free[0].at}
	return one


## The road's tiles on a line across it ([first, last] along the line): the run nearest `target`
## within RUN_LOOK of it, or [].
static func _run(world, ew: bool, line: int, target: int) -> Array:
	var best := []
	var best_d := 1 << 30
	var i := target - RUN_LOOK
	while i <= target + RUN_LOOK:
		if not _road(world, Vector2i(line, i) if ew else Vector2i(i, line)):
			i += 1
			continue
		var a := i
		while a > target - RUN_LOOK - 4 and _road(world, Vector2i(line, a - 1) if ew else Vector2i(a - 1, line)):
			a -= 1
		while i < target + RUN_LOOK + 4 and _road(world, Vector2i(line, i + 1) if ew else Vector2i(i + 1, line)):
			i += 1
		var d: int = 0 if a <= target and target <= i else mini(absi(a - target), absi(i - target))
		if d < best_d:
			best_d = d
			best = [a, i]
		i += 1
	return best


## "ours" (a wall stands or is planned on it), "free" (one can be planned there, off the road) or "".
static func _slot(world, defs, kind: String, at: Vector2i, fp: Array) -> String:
	var Building = Lazy.l("res://sim/systems/building.gd")
	var Buildings = Lazy.l("res://sim/systems/buildings.gd")
	var road := false
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			var p := at + Vector2i(dx, dy)
			var s = world.structure_at(p)
			if s != null and Buildings.effect(defs, String(s.type), "defence") > 0.0:
				return "ours"
			var pl = Building.plan_at(world, defs, p)
			if pl != null and Buildings.effect(defs, String(pl.type), "defence") > 0.0:
				return "ours"
			road = road or _road(world, p)
	if road or Building.placement_problem(world, defs, kind, at) != "":
		return ""
	return "free"
