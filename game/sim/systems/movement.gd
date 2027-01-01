extends RefCounted
## Walking along a planned route, one tile at a time, in game time (design 4.1): a tile of
## open ground takes `tile_walk_seconds` (30 s), harder ground takes move_cost times that.
## 0.91.1: every route is four ways (Pathing); a diagonal step (a route saved before) is still
## sqrt(2) times as long.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const Needs := preload("res://sim/systems/needs.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const Peoples := preload("res://sim/systems/peoples.gd")   # the peoples: an elf through forest, a dwarf's shorter stride (the route grid is shared and unchanged)
const Inventory := preload("res://sim/systems/inventory.gd")   # 0.38 playtest: a loaded handcart slows its pusher

const DIAGONAL := 1.41421356


## Game seconds to step from `from` onto the neighbouring tile `to`. `capacity` below 1
## (the weak stage of a need, a limp) makes it slower. `pace` is seconds a tile on open
## ground: the config's for people; an animal passes its own.
static func step_seconds(world, defs, from: Vector2i, to: Vector2i, capacity := 1.0, pace := -1.0) -> int:
	var base: float = float(defs.config.clock.tile_walk_seconds) if pace < 0.0 else pace
	var s: float = base * world.map.move_cost(to)
	if from.x != to.x and from.y != to.y:
		s *= DIAGONAL
	return maxi(1, roundi(s / maxf(capacity, 0.05)))


## What a person's walking pace is divided by, beyond the ground: the weak stage of a need,
## a limp, and (0.38 playtest) a loaded handcart (`Inventory.pace_mult`: a full one, half pace).
## 0.66: and armour (`burden`: the share of pace worn armour and a shield in hand take).
static func walk_capacity(defs, e) -> float:
	var pack: Array = _pack_pace(defs, e)   # 0.72.1: [Inventory.pace_mult, burden], kept while what they read is the same
	return Needs.capacity(defs, e) * Injuries.walk_mult(defs, e) / float(pack[0]) / (1.6 if e.ai.has("carrying") else 1.0) \
			* (1.0 - float(pack[1]))   # 0.45: a grave in your arms (Graves.CARRY_PACE)


## 0.72.1 (speed; asked every tick for everyone walking and every frame by the screen for each
## walker drawn, ~0.8 ms a call on a loaded dev PC for the player's 17 stacks and a cart): what the
## pack does to the pace, [Inventory.pace_mult, burden], kept while the pack and what goes with it
## are the same (Inventory.pack_memo).
static func _pack_pace(defs, e) -> Array:
	var a: Dictionary = Inventory.pack_memo(defs, e)
	var got = a.get("pace")
	if got == null:
		got = [Inventory.pace_mult(defs, e), burden(defs, e)]
		a["pace"] = got
	return got


## Tiles an hour on the road away from the player (the abstract journeys: a trader's round,
## a raid, a friend calling), which take open ground at `tile_walk_seconds`: 60
## an hour, fewer pushing a loaded cart (0.66: or in armour).
static func tiles_an_hour(defs, e) -> int:
	return maxi(1, int(Clock.HOUR * (1.0 - burden(defs, e)) / (float(defs.config.clock.tile_walk_seconds) * Inventory.pace_mult(defs, e))))


## 0.66 (the Arena release; playtest: "armour encumbrance: full kit ~6% slower, Strength lightens
## it, the same for everyone"): the share of their pace someone's armour takes: the `encumbrance`
## of each piece worn (Needs.worn: the one worn in each place) and of the shield while it is on the
## arm (Arms.shield_held by the stance's method: not slung with a bow or a two-handed axe out),
## summed, x 10 / Strength (between BURDEN_STRONG and BURDEN_WEAK: Strength 14 carries a full kit's
## 6% as 4.3%, Strength 7 as 8.6%), at most BURDEN_MOST. Everyone's, the player's and villagers',
## on every step (walk_capacity: walks, a fight's steps) and every journey off the map (tiles_an_hour).
const BURDEN_STRONG := 0.6
const BURDEN_WEAK := 1.6
const BURDEN_MOST := 0.5

static var _heavy := {}      # item -> encumbrance, for the defs it was read from
static var _heavy_of = null

static func burden(defs, e) -> float:
	if e.kind != "person" or e.inventory.is_empty():
		return 0.0
	var heavy := _heavy_items(defs)
	var carried := false
	for s in e.inventory:
		if heavy.has(s.item):
			carried = true
			break
	if not carried:
		return 0.0
	var total := 0.0
	var on: Dictionary = Needs.worn(defs, e)
	for slot in on:
		if String(slot) == "":
			for it in on[slot]:
				total += float(heavy.get(String(it), 0.0))
		else:
			total += float(heavy.get(String(on[slot]), 0.0))
	var method := String(e.stance.get("method", "melee")) if e.stance is Dictionary else "melee"
	var sh: Dictionary = Lazy.l("res://sim/systems/arms.gd").shield_held(defs, e, method)
	if not sh.is_empty():
		total += float(heavy.get(String(sh.item), 0.0))
	if total <= 0.0:
		return 0.0
	var strength := maxf(1.0, float(e.attributes.get("strength", 10)))
	return clampf(total * clampf(10.0 / strength, BURDEN_STRONG, BURDEN_WEAK), 0.0, BURDEN_MOST)


## The pieces with an `encumbrance` (read once for these definitions).
static func _heavy_items(defs) -> Dictionary:
	if _heavy_of == defs:
		return _heavy
	_heavy = {}
	for id in defs.ids("items"):
		var v := float(defs.get_def("items", id).get("encumbrance", 0.0))
		if v > 0.0:
			_heavy[id] = v
	_heavy_of = defs
	return _heavy


## One tick of walking for entity `e` (its action is {"type": "walk", "path", "progress"}).
static func tick(world, defs, e, seconds: int) -> void:
	var a: Dictionary = e.action
	a.progress += seconds
	# 0.79 (speed: most ticks of a walk only bank time toward the step, and working out the pace
	# was ~0.1 ms a walker a tick on a loaded dev PC): with no injury nor one borne for another, the
	# pace (walk_capacity) is at most 1 by its own make (the needs' stages and sickness capped at 1,
	# the cart at 1..2, armour's burden 0..BURDEN_MOST), so the step takes at least what it would at
	# full pace; short of even that, the step isn't due, as the loop below would find.
	if not a.has("lay") and not a.has("thorn") and not a.path.is_empty() and e.injuries.is_empty() and not e.ai.has("sympathy") \
			and not Lazy.l("res://sim/systems/rafts.gd").aboard(e):
		var nx := Vector2i(a.path[0][0], a.path[0][1])
		var wm: float = Peoples.walk_mult(world, defs, e, nx)
		if wm > 0.0 and a.progress < step_seconds(world, defs, e.pos, nx, wm):
			return
	var cap := walk_capacity(defs, e)
	var Rafts = Lazy.l("res://sim/systems/rafts.gd")   # 0.62: aboard a raft, the water is the way (systems/rafts.gd)
	var afloat: bool = Rafts.aboard(e)
	while true:
		if a.has("lay") and not afloat:   # 0.53: laying a path as they walk: the tile stepped onto is laid before the next step
			if not Lazy.l("res://sim/systems/paths.gd").pay(world, defs, e, a):
				return
		if a.has("thorn") and not afloat:   # 1.1 (thornwall): a tree stepped onto is sung into a thornwall before the next step
			if not Lazy.l("res://sim/systems/oaksong.gd").walk_pay(world, defs, e, a):
				return
		if a.path.is_empty():
			if afloat and a.has("sail") and Rafts.sail_on(world, defs, e, a):   # 0.77: a longship on a heading: the next tile, per tile stepped
				continue
			break
		var next := Vector2i(a.path[0][0], a.path[0][1])
		var need: int = Rafts.step_seconds(world, defs, e, e.pos, next) if afloat else step_seconds(world, defs, e.pos, next, cap * Peoples.walk_mult(world, defs, e, next))
		if a.progress < need:
			return
		if afloat:   # the water may have changed since the route was planned (a raft moored in the way)
			var why: String = Rafts.step_refusal(world, defs, e, e.pos, next)
			if why != "":
				a.path = []
				a.progress = 0
				if a.has("dir"):
					a["blocked"] = true
					a["why"] = why if why != Rafts.ASHORE else ""
					return
				if a.has("sail"):   # 0.77: a voyage stopped by something in the way
					e.ai["sail_end"] = "blocked"
				e.action = null
				return
		elif not world.map.walkable(next):   # 0.72.1: the ground gone from under the route since it was planned (a ford broken up)
			a.path = []
			a.progress = 0
			if a.has("dir"):
				a["blocked"] = true
				return
			e.action = null
			return
		elif (world.map.walled(next) or world.gate_at(next) != null or (e.kind == "person" and world.dwelling_at(next) != null)) \
				and Lazy.l("res://sim/systems/doors.gd").step_refusal(world, defs, e, e.pos, next) != "":   # 0.95: a wall, or a gate barred to a hostile, stops them as a shut door does
			var shut: String = Lazy.l("res://sim/systems/doors.gd").step_refusal(world, defs, e, e.pos, next)
			a.path = []
			a.progress = 0
			if a.has("dir"):
				a["blocked"] = true
				a["why"] = shut
				return
			e.action = null
			return
		elif e.kind == "person" and world.dwelling_at(next) != null:   # 0.49: a door shut to them stops them at it (systems/doors.gd)
			var shut: String = Lazy.l("res://sim/systems/doors.gd").step_refusal(world, defs, e, e.pos, next)
			if shut != "":
				a.path = []
				a.progress = 0
				if a.has("dir"):
					a["blocked"] = true
					a["why"] = shut
					return
				e.action = null
				return
		a.progress -= need
		var was: Dictionary = world.map.place_at(e.pos)
		var stepped_from: Vector2i = e.pos
		e.pos = next
		if afloat:
			Rafts.moved(world, defs, e, stepped_from)   # 0.77: the crew with the helm; 0.82: a longship lies the way it stepped
		a.path.remove_at(0)
		var now: Dictionary = world.map.place_at(e.pos)
		if now.get("id") != was.get("id"):
			if not was.is_empty():
				world.record("left_place", [e.id], {"place": was.id})
			if not now.is_empty():
				world.record("entered_place", [e.id], {"place": now.id})
		if e.kind == "person" and not afloat:   # 0.53: footfall (desire lines), and a path laid as they walk
			var Paths = Lazy.l("res://sim/systems/paths.gd")
			Paths.footstep(world, defs, next)
			if e.ai.has("pave"):
				Paths.arrive(world, defs, e, a)
			elif e.ai.has("plan_pave"):   # 0.93: planning as they walk: the tile marked, the step goes on
				Paths.plan_here(world, defs, e)
			elif e.ai.has("thorn_walk"):   # 1.1 (thornwall): singing a thornwall as they walk
				Lazy.l("res://sim/systems/oaksong.gd").walk_arrive(world, defs, e, a)
		if e.kind == "person":
			Lazy.l("res://sim/systems/imprint.gd").hauled(world, defs, e, stepped_from, next)   # 1.6 (land_shows_kind): a load treads the way and its verges
	if a.has("dir"):
		if a.get("blocked", false):
			a.progress = 0  # pushing at something that won't give banks no time (0.15: it made you dart when you turned)
		return  # a d-pad walk waits for its next step (the screen clears it when the thumb lifts)
	e.action = null


## How far through its current step a walker is, 0..1 (for drawing it between tiles).
static func step_fraction(world, defs, e) -> float:
	if e.action == null or e.action.type != "walk" or e.action.path.is_empty():
		return 0.0
	var next := Vector2i(e.action.path[0][0], e.action.path[0][1])
	if e.ai.has("raft"):   # 0.62 (systems/rafts.gd)
		return clampf(float(e.action.progress) / Lazy.l("res://sim/systems/rafts.gd").step_seconds(world, defs, e, e.pos, next), 0.0, 1.0)
	return clampf(float(e.action.progress) / step_seconds(world, defs, e.pos, next, walk_capacity(defs, e) * Peoples.walk_mult(world, defs, e, next)), 0.0, 1.0)


## Game seconds left on the walk.
static func seconds_left(world, defs, e) -> int:
	if e.action == null or e.action.type != "walk":
		return 0
	var total := -int(e.action.progress) + int(e.action.get("lay_left", 0))   # 0.53: and a tile being laid
	total += int(e.action.get("thorn_left", 0))   # 1.1: and a tree being sung into a thornwall
	var at: Vector2i = e.pos
	var cap := walk_capacity(defs, e)
	var afloat: bool = e.ai.has("raft")   # 0.62
	for p in e.action.path:
		var next := Vector2i(p[0], p[1])
		total += Lazy.l("res://sim/systems/rafts.gd").step_seconds(world, defs, e, at, next) if afloat else step_seconds(world, defs, at, next, cap * Peoples.walk_mult(world, defs, e, next))
		at = next
	return maxi(0, total)
