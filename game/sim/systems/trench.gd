extends RefCounted
## 1.6 (trench_palisade; the designer: "villagers digging trenches in front of palisades to slow down attackers.
## Mercenary and industrial villages often, hunters never, everyone else rarely"): a ditch along a wall's outer face.
##
## The trench is a structure with `slows` in the data: a step down into one of its tiles and out through the mud
## takes that many times open ground's pace, for everyone (World.index_structures → Map.set_slow → Map.move_cost), so
## the route grid goes round it when round is quicker. Nothing in it stops a blow or a shot. In a raid nobody
## watches it counts a little beside the walls (`trench` effect: Trouble.walls). Anyone can dig one, anywhere open.
##
## Who digs (`want`, asked last of a household's buildings, after what it needs): only in front of a wall that stands,
## and only with food in store. A village's ways say how readily (config themes `effects.trench`): READY or more, it
## digs before all its roads' walls, MOST stretches; against it, never; the rest dig SOME, once they have been robbed
## or have a band about (Training.troubled).
## Driven by: Safety, through the walls the village already raised for it, and its ways (arms; stone and iron).
## Over-optimised: every ditch is a day's digging not spent on food, and its own people climb through it too when the
## fight goes over the wall.
## Ties and cost: Cover's stretches (kept on the world), Buildings.want's hourly turn, Building.placement_problem on the
## strip before each stretch. Nothing saved but the structure.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const TYPE := "trench"
const READY := 0.2       # the ways' pull (Bent.effect "trench") at which a village digs without being robbed first
const MOST := 6          # stretches such a village digs...
const SOME := 2          # ...and any other, once troubled
const FOOD_DAYS := 5.0   # days of food in store before anybody digs


## The stretch `home` digs next: {type, at} or {}. The walls nearest a road out come first. Kept for the game hour while
## nothing is built or planned, as Layout.wall_site is (a ring of 27 walls was 2 ms to look round).
static var _memo := {}

static func site(world, defs, home: Rect2i) -> Dictionary:
	var key := "%d|%s|%d|%d|%d" % [world.get_instance_id(), home, int(world.structures_gen), world.plans.size(), int(world.time / 3600)]
	if not _memo.has(key):
		if _memo.size() > 64:
			_memo = {}
		_memo[key] = _site(world, defs, home)
	return _memo[key]


static func _site(world, defs, home: Rect2i) -> Dictionary:
	if not defs.has("structures", TYPE):
		return {}
	var Cover = Lazy.l("res://sim/systems/cover.gd")
	var Building = Lazy.l("res://sim/systems/building.gd")
	var roads: Array = Lazy.l("res://sim/systems/layout.gd").exits(world, home)
	var cands := []
	var near := home.grow(Cover.PLACE_LOOK)
	for st in Cover.stretches(world, defs):
		if int(st.inner) == 0 or int(st.hi) - int(st.lo) != 2:
			continue   # (a wall with no inner side, or a post)
		var ns: bool = int(st.axis) == 1
		var line: int = int(st.p0) - 1 if int(st.inner) > 0 else int(st.p1) + 1
		var at := Vector2i(line, int(st.lo)) if ns else Vector2i(int(st.lo), line)
		if not near.has_point(at) or String(st.place) == "" or Places.area(world, String(st.place)) != home:
			continue
		var d := 1 << 20
		for r in roads:
			d = mini(d, (r.at - at).length_squared())
		cands.append([d, at.y, at.x, at, ns])
	cands.sort()
	for c in cands:
		var type: String = turned(defs) if c[4] else TYPE
		if not _on_road(world, defs, type, c[3]) and Building.placement_problem(world, defs, type, c[3]) == "":
			return {"type": type, "at": c[3]}
	return {}


## The trench that runs north and south.
static func turned(defs) -> String:
	return TYPE + "_ns" if defs.has("structures", TYPE + "_ns") else TYPE


static func _on_road(world, defs, type: String, at: Vector2i) -> bool:
	var fp: Array = defs.get_def("structures", type).footprint
	var Paths = Lazy.l("res://sim/systems/paths.gd")
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			var p := at + Vector2i(dx, dy)
			if world.map.in_bounds(p) and (world.map.terrain_at(p) == "path" or Paths.at(world, p) != ""):
				return true
	return false


## The digging a household wants: {u, type, by} or {}.
static func want(world, defs, home_id: String, home: Rect2i, people: Array, u: float) -> Dictionary:
	if people.is_empty() or home_id == "" or not defs.has("structures", TYPE):
		return {}
	var B = Lazy.l("res://sim/systems/buildings.gd")
	if B.at_home(world, defs, home, "defence").is_empty():
		return {}
	var most := most_for(world, defs, home_id)
	if most <= 0 or B.at_home(world, defs, home, "trench").size() >= most:
		return {}
	if Places.food_at(world, defs, home) < FOOD_DAYS * Lazy.l("res://sim/systems/priorities.gd")._per_day(defs, "nutrition") * people.size():
		return {}
	if site(world, defs, home).is_empty():
		return {}
	var by = null
	for o in people:
		if o.id != world.pc and (by == null or float(o.skills.get("construction", 0.0)) > float(by.skills.get("construction", 0.0))):
			by = o
	return {"u": u, "type": TYPE, "by": int(by.id)} if by != null else {}


## How many stretches a village digs, by its ways and what has befallen it.
static func most_for(world, defs, home_id: String) -> int:
	var pull: float = Lazy.l("res://sim/systems/bent.gd").effect(world, defs, home_id, "trench")
	if pull < 0.0:
		return 0
	if pull >= READY:
		return MOST
	return SOME if Lazy.l("res://sim/systems/training.gd").troubled(world, home_id) else 0


## The tiles beyond open ground's a walk along `path` costs for the ditches on it (Combat's way over a wall).
static func drag(world, path: Array) -> float:
	var t := 0.0
	for p in path:
		t += maxf(0.0, world.map.slow_at(p) - 1.0)
	return t
