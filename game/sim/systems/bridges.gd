extends RefCounted
## Bridges (0.44; playtest: "If bridge isn't on the list of buildings it should be"). A
## structure with a `bridge` block (data/structures/spans.json: the timber bridge and the
## stone bridge) stands over water: ground that can't be walked and bears the `water` tag
## (a stream, the mere's edge), never on open ground or a ford.
##
## 0.72.1 (playtest: "I want to be able to build bridges over the river fords, just force me to
## break up the rocks first"): a ford's stones are broken up first (systems/fords.gd: "Break up
## the ford", a work beside it), and the tile is then the stream's open water, bridged as any.
## Until then no span is laid over a ford, nor ends on one (a ford is no bank: a span to the
## half of a crossing still standing would leave a bridge to nowhere), and whoever tries is told
## the stones must come up first (`FORD_WHY`) rather than only refused.
##
## A bridge is laid as a **span**: one straight run of water from bank to bank, at most the
## kind's `max_span` tiles, found from the tile tapped (a water tile: the shorter of its two
## runs; a bank tile: the shortest run out from it). Each water tile of the span is its own
## 1 x 1 plan (a **section**) carrying the span's `axis` ("x" runs east-west, "y"
## north-south), the span's id (`span`: the first section's plan id) and the home it was
## laid for (`home`, a map place id: the household's plans are theirs to finish even when
## the river lies past the home's edge). Sections are listed from the bank nearest whoever
## laid it, and each is built from beside it like any plan: from the bank, then from the
## sections already standing, so a bridge goes out over the water a section at a time.
## Why a section a tile, rather than one building of many tiles: everything that knows
## plans and structures (materials, labour, helpers, the day step, dismantling, the save)
## already works a footprint at a time; a span is only how they are laid out.
##
## A built section makes its tile walkable at the kind's `move_cost` (World.index_structures
## -> Map.set_bridges; the route grid is keyed by it, Pathing.grid), for everyone: the
## player's walks and the pad, villagers' routes, the hourly tier's journeys and the day
## step's. A plan is not walkable: nobody stands on water until the planks are down.
##
## Villagers (NPC parity): a household that knows a bridge's plan lays one where the river by
## home has no crossing near (`want`, through Buildings.want and Priorities.plan, both
## tiers and the day step), and the sections laid for a home are a home plan: housemates
## fetch for them and build them (`Building.of_home`), the player's household too.

const Lazy := preload("res://sim/core/lazy.gd")

const AXES := [Vector2i(1, 0), Vector2i(0, 1)]
const NEAR_HOME := 10            # tiles past a home's edge its household would bridge
const GAIN_MIN := 40             # tiles a bridge must save on the walk across to be worth raising (a ford within twenty-odd tiles is near enough)
const SITES_TRIED := 24          # spans weighed for a home (the nearest the middle)
const FORD_WHY := "A ford's stones are in the way: break them up first (Do → Break up the ford, beside it), then bridge the open water."

static var _sites := {}          # map id|ground|bridges|home -> [[gain, first tile, type-free span]] (map-decided)


static func is_bridge(defs, type: String) -> bool:
	return defs.has("structures", type) and defs.get_def("structures", type).has("bridge")


static func spec(defs, type: String) -> Dictionary:
	return defs.get_def("structures", type).get("bridge", {})


## Every bridge kind, the most sturdy (quickest underfoot) first.
static func kinds(defs) -> Array:
	var out: Array = defs.listed("structures").filter(func(id): return is_bridge(defs, id))
	out.sort_custom(func(a, b): return float(spec(defs, a).move_cost) < float(spec(defs, b).move_cost))
	return out


## Water a bridge can stand over: not walkable ground, tagged water. (0.57: a span may also run
## on over the shallows at its ends: `shallow`; it is never only shallows.)
static func water(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and not world.map.ground_walkable(p) and world.map.has_tag(p, "water")


static func _free(world, defs, p: Vector2i) -> bool:
	return water(world, p) and world.structure_at(p) == null and Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, p) == null


## 0.72.1: a ford's stones, still down (systems/fords.gd).
static func ford(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.has_tag(p, "ford")


## 0.57 (playtest: "make the walkable 'edge' water tiles bridgeable, so a bridge doesn't look like it
## starts offshore. I should be able to build bridges on thatch and lily pads even though I can
## already walk on them"): the shallows at the water's edge, walkable and tagged water and reeds
## (the reed beds, lily pads among them; never a ford: that is a crossing of its own).
static func shallow(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.ground_walkable(p) and world.map.has_tag(p, "water") and world.map.has_tag(p, "reeds")


static func _shallow_free(world, defs, p: Vector2i) -> bool:
	return shallow(world, p) and world.structure_at(p) == null and Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, p) == null


## 0.57: a span over open water carried on over the shallows at either end, a tile each side in
## turn, while it is under `most`: so the deck meets the dry bank, not the reed bed.
static func _to_banks(world, defs, run: Array, d: Vector2i, most: int) -> Array:
	var lo: Vector2i = run[0] - d
	var hi: Vector2i = run[-1] + d
	var grew := true
	while grew and run.size() < most:
		grew = false
		if _shallow_free(world, defs, lo):
			run.push_front(lo)
			lo -= d
			grew = true
		if run.size() < most and _shallow_free(world, defs, hi):
			run.append(hi)
			hi += d
			grew = true
	return run


## The span a `type` would be laid on from the tile `at`: {tiles: [Vector2i], axis} with the
## tiles from the bank nearest `from` (or as found), or {why}. `along` ("x" or "y", 0.72.1: a
## ford's crossing bridged where it ran) keeps to that axis.
static func span(world, defs, type: String, at: Vector2i, from := Vector2i(-1, -1), along := "") -> Dictionary:
	if not is_bridge(defs, type):
		return {"why": "That isn't a bridge."}
	if ford(world, at):
		return {"why": FORD_WHY}   # 0.72.1: the stones first (systems/fords.gd)
	var most := int(spec(defs, type).max_span)
	var label := String(defs.get_def("structures", type).label).to_lower()
	var best := {}
	var wide := 0
	var blocked := false
	var forded := false   # 0.72.1: a span that would end on a ford (or set out over one)
	if water(world, at):
		if not _free(world, defs, at):
			return {"why": "Something is already there."}
		for d in AXES:
			if along != "" and (along == "x") != (d.x != 0):
				continue
			var run := [at]
			var ends := []
			for sgn in [-1, 1]:
				var p: Vector2i = at + d * sgn
				while _free(world, defs, p) and run.size() <= most + 1:
					if sgn < 0:
						run.push_front(p)
					else:
						run.append(p)
					p += d * sgn
				ends.append(p)
			if ford(world, ends[0]) or ford(world, ends[1]):
				forded = true
				continue
			if not (world.map.walkable(ends[0]) and world.map.walkable(ends[1])):
				blocked = blocked or (water(world, ends[0]) and not _free(world, defs, ends[0])) or (water(world, ends[1]) and not _free(world, defs, ends[1]))
				wide = maxi(wide, run.size())
				continue
			if run.size() > most:
				wide = maxi(wide, run.size())
				continue
			if best.is_empty() or run.size() < best.core:
				best = {"tiles": _to_banks(world, defs, run, d, most), "axis": "x" if d.x != 0 else "y", "core": run.size()}
	elif world.map.walkable(at):
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			# 0.57: from the bank or the reeds: over the shallows (the tile tapped among them, if it is
			# one), then the open water, then on over the shallows beyond.
			var pre := [at] if _shallow_free(world, defs, at) else []
			var p: Vector2i = at + d
			while _shallow_free(world, defs, p) and pre.size() <= most:
				pre.append(p)
				p += d
			if not _free(world, defs, p):
				blocked = blocked or (water(world, p) and not _free(world, defs, p))
				forded = forded or ford(world, p)
				continue
			var run := []
			while _free(world, defs, p) and run.size() <= most:
				run.append(p)
				p += d
			if ford(world, p):
				forded = true
				continue
			if not world.map.walkable(p) or run.size() > most:
				wide = maxi(wide, run.size())
				continue
			var core := run.size()
			while not pre.is_empty() and pre.size() + run.size() > most:
				pre.pop_front()   # (the reeds furthest from the water left out: they're walked on anyway)
			run = _to_banks(world, defs, pre + run, d, most)
			if best.is_empty() or core < best.core:
				best = {"tiles": run, "axis": "x" if d.x != 0 else "y", "core": core}
	if best.is_empty():
		if forded:
			return {"why": FORD_WHY}
		if wide > most:
			return {"why": "Too wide here: a %s spans at most %d tiles of water, bank to bank." % [label, most]}
		if blocked:
			return {"why": "Something is already there."}
		return {"why": "A bridge goes over water, from one bank to the other: tap the water, or the bank beside it."}
	best.erase("core")
	if from.x >= 0 and best.tiles.size() > 1:
		var a: Vector2i = best.tiles[0]
		var b: Vector2i = best.tiles[-1]
		if (b - from).length_squared() < (a - from).length_squared():
			best.tiles.reverse()
	return best


## Why a `type` can't be laid from `at` ("" if it can).
static func problem(world, defs, type: String, at: Vector2i) -> String:
	return String(span(world, defs, type, at).get("why", ""))


## Lays the span's sections as plans (Building.place for a bridge). "" or why not.
static func place(world, defs, type: String, at: Vector2i, by := -1, from := Vector2i(-1, -1), along := "") -> String:
	var who = world.entities.get(by) if by >= 0 else null
	var home := ""
	var Places = Lazy.l("res://sim/systems/places.gd")
	if who != null:
		var hid: String = Places.home_id(world, who)
		if hid != "" and not Places.is_group_home(hid):
			home = hid
	if from.x < 0 and who != null:
		# The player lays it from where they stand; a villager from home (their place away
		# from the player is only nominal).
		if who.id != world.pc and home != "":
			from = Places.area(world, home).get_center()
		elif who.pos != null:
			from = who.pos
	var sp := span(world, defs, type, at, from, along)
	if sp.has("why"):
		return String(sp.why)
	var first := -1
	for t in sp.tiles:
		var plan := {"id": world.new_id(), "type": type, "pos": [t.x, t.y], "delivered": {}, "labour": 0.0, "axis": String(sp.axis)}
		if first < 0:
			first = int(plan.id)
		plan["span"] = first
		if home != "" and Places.area(world, home).grow(Lazy.l("res://sim/systems/building.gd").HOME_PLAN_REACH).has_point(t):   # 0.61: only near home (Building.of_home)
			plan["home"] = home
		world.plans.append(plan)
	world.record("planned", [by] if by >= 0 else [], {"plan": first, "type": type, "sections": sp.tiles.size()})
	return ""


## Whether a plan can be worked now: a bridge section only from a walkable tile beside it
## (the bank, or a section already standing); anything else always.
static func workable(world, defs, pl: Dictionary) -> bool:
	if not is_bridge(defs, String(pl.type)):
		return true
	var at := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dy != 0) and world.map.walkable(at + Vector2i(dx, dy)):
				return true
	return false


## The sections of a span still to build (plans), in order.
static func sections_left(world, span_id: int) -> Array:
	return world.plans.filter(func(pl): return int(pl.get("span", -1)) == span_id)


## A built section takes its plan's span and axis; a whole span stood is the history's.
static func built(world, plan: Dictionary, s: Dictionary) -> bool:
	if plan.has("axis"):
		s["axis"] = String(plan.axis)
	if plan.has("span"):
		s["span"] = int(plan.span)
		return sections_left(world, int(plan.span)).is_empty()
	return true


## Whether someone or something stands on a structure's tiles (a bridge can't come down
## from under them).
static func occupied(world, defs, s: Dictionary) -> bool:
	var fp: Array = defs.get_def("structures", s.type).footprint
	var r := Rect2i(s.pos[0], s.pos[1], fp[0], fp[1])
	for id in world.entity_ids():
		var o = world.entities[id]
		if o.alive and o.pos != null and o.tier == 1 and r.has_point(o.pos):
			return true
	return false


# --- villagers laying one --------------------------------------------------------------------

## Where a household at `home` would lay a `type`: the water tile starting the span (by the
## bank nearest home) whose crossing saves most of a walk round, if it saves GAIN_MIN; else
## (-1, -1). The spans and what they save are the map's (and its bridges'), worked out once.
static func site(world, defs, type: String, home: Rect2i) -> Vector2i:
	if home.size == Vector2i.ZERO or not is_bridge(defs, type):
		return Vector2i(-1, -1)
	var m = world.map
	var key := "%s|%s" % [m.ground_key(), home]
	if not _sites.has(key):
		if _sites.size() > 64:
			_sites.clear()
		_sites[key] = _weigh(world, defs, home)
	var most := int(spec(defs, type).max_span)
	var mid := home.get_center()
	for c in _sites[key]:   # most saved first
		var tiles: Array = c[1]
		if tiles.size() > most or tiles.any(func(t): return not _free(world, defs, t)):
			continue
		return tiles[0] if (tiles[0] - mid).length_squared() <= (tiles[-1] - mid).length_squared() else tiles[-1]
	return Vector2i(-1, -1)


## [[tiles saved, tiles]] for the spans near `home` worth a bridge (any kind's longest span),
## most saved first. Plans and other worlds' state aren't read: only the ground and bridges.
static func _weigh(world, defs, home: Rect2i) -> Array:
	var most := 0
	for k in kinds(defs):
		most = maxi(most, int(spec(defs, k).max_span))
	var m = world.map
	var zone := home.grow(NEAR_HOME).intersection(Rect2i(0, 0, m.width, m.height))
	var mid := home.get_center()
	var seen := {}
	var spans := []
	for y in range(zone.position.y, zone.end.y):
		for x in range(zone.position.x, zone.end.x):
			var p := Vector2i(x, y)
			if seen.has(p) or not water(world, p) or world.structure_at(p) != null:
				continue
			for d in AXES:
				var run := [p]
				var ends := []
				for sgn in [-1, 1]:
					var q: Vector2i = p + d * sgn
					while water(world, q) and world.structure_at(q) == null and run.size() <= most:
						if sgn < 0:
							run.push_front(q)
						else:
							run.append(q)
						q += d * sgn
					ends.append(q)
				if run.size() <= most and m.walkable(ends[0]) and m.walkable(ends[1]) and not ford(world, ends[0]) and not ford(world, ends[1]):   # (0.72.1: never to a ford)
					for t in run:
						seen[t] = true
					spans.append([run, ends])
					break
	spans.sort_custom(func(a, b): return (a[0][0] - mid).length_squared() < (b[0][0] - mid).length_squared())
	var Pathing = Lazy.l("res://sim/systems/pathing.gd")
	var out := []
	for sp in spans.slice(0, SITES_TRIED):
		var way: Array = Pathing.find(m, sp[1][0], sp[1][1])
		var walk: int = way.size() if not way.is_empty() else 100000
		var gain: int = walk - (sp[0].size() + 1)
		if gain >= GAIN_MIN:
			out.append([gain, sp[0]])
	out.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1][0] < b[1][0]))
	return out


## A household's want of a bridge (Buildings.want): {u, type, by} for the sturdiest kind one
## of them can lay where it's worth it, or {}. `known`: plan -> who could lay it.
static func want(world, defs, home: Rect2i, known: Dictionary, u: float) -> Dictionary:
	for t in kinds(defs):
		if known.has(t) and site(world, defs, t, home).x >= 0:
			return {"u": u, "type": t, "by": int(known[t])}
	return {}


# --- words ----------------------------------------------------------------------------------

## What it's for, in a line (Buildings.purpose).
static func purpose(defs, type: String) -> String:
	var b := spec(defs, type)
	var cost := float(b.move_cost)
	return "Across water, bank to bank, up to %d tiles: a section a tile, each walkable once built, %s" % [int(b.max_span),
			"as quick as a path" if cost < 1.0 else "at a walking pace"]


## 0.72.1: whether a ford lies within `reach` tiles of `at` (the Build tab's words when there is
## no open water to bridge: the ford's stones are to be broken up first).
static func ford_near(world, at: Vector2i, reach: int) -> bool:
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			if ford(world, at + Vector2i(dx, dy)):
				return true
	return false


## Whether a `type` could be laid anywhere within `reach` tiles of `at` (the Build tab greys
## it when not: there is no water to bridge in sight).
static func any_near(world, defs, type: String, at: Vector2i, reach: int) -> bool:
	for r in range(0, reach + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := at + Vector2i(dx, dy)
				if water(world, p) and not span(world, defs, type, p).has("why"):
					return true
	return false
