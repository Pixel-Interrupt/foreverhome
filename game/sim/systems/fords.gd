extends RefCounted
## Fords broken up for bridges (0.72.1; playtest: "I want to be able to build bridges over the
## river fords, just force me to break up the rocks first").
##
## A ford (terrain tagged `ford`: stones laid in the stream where a road crosses it) is walked
## over, and no bridge is laid on it (systems/bridges.gd: never over a ford's stones, nor ending
## on one). The work that breaks it is data: a `clear` process with `breaks_ford` and
## `clears_to` the stream (data/processes/smithing.json, "Break up the ford"): done standing
## beside a ford tile or on one, it yields some stone and leaves the tile the river's own open
## water for good (Work.work_out: kept in the homestead's `ai.worked` and put back on load, the
## route grid and the lie of the land patched in place). From then on it is water like any, and
## the bridge rules are the bridge rules. Breaking it takes the crossing away until a bridge
## stands: that is the cost, and the point.
##
## Who stands where: the source is a ford tile beside the worker, the one underfoot only when
## there is none other (`source`), and whoever stands on a tile as it goes steps off it to the
## nearest ground (`step_off`). A walk planned over it stops at its edge (Movement.tick).
##
## Villagers (NPC parity), and only where they are about to bridge it (`job`): someone who can
## lay a bridge, in a household with no open water by home it would bridge first (Bridges.want),
## whose stores hold the whole span's materials; at a crossing by home (a
## straight run of ford and stream from bank to bank, no longer than the kind spans) that the
## bridge rule finds worth a bridge (Bridges.GAIN_MIN: the walk round it, were it gone, at least
## that much longer than the span) and only where there *is* a way round, so nobody is cut off
## while the stones are up and the bridge not yet down. The intent is kept on the place entity
## (`ai.ford`: type, first tile, axis, length) so the household finishes what it began, from the
## far end back to its own bank; once no stone is left, one who knows the plan lays the bridge
## at once (the span along the crossing), and the household's plan building takes it from there.
## Never at the player's home: that household's crossings are the player's to break. Bubble
## (`act`), the hourly tier (`hour`), and the day step and tier 3 (`day`), as the woods are
## cleared (Bent.clear_job).

const Lazy := preload("res://sim/core/lazy.gd")

const TAG := "ford"
const KEY := "ford"            # the household's crossing under way, on its place entity's `ai`
const AT := "ford_at"          # the tile a villager is breaking (Work.check's source), on their `ai`
const BREAK_SCORE := 0.28      # the first step of a bridge the household is ready to raise: as building at home (0.29)
const BEGUN_SCORE := 0.38      # ...once begun: the crossing is gone until it's done, so it's seen through before the chores (below a pressing need, a cold fire, arms)
const LAY_SCORE := 0.38        # laying the bridge once the stones are up: the same
const DAY_HOURS := 4.0         # the day step: at most this many spare hours a day at it
const SITES_TRIED := 8         # crossings weighed for a home (the nearest the middle)

const NONE := {}
const NO_LIST := []
const AROUND := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]

static var _sites := {}        # map id|ground|bridges|home -> [[gain, tiles, [end, end]]] (map-decided)
static var _proc := [null, ""]


static func is_ford(world, p: Vector2i) -> bool:
	return world.map.in_bounds(p) and world.map.has_tag(p, TAG)


## The process that breaks a ford ("" if the data has none).
static func process(defs) -> String:
	if not is_same(_proc[0], defs):
		var found := ""
		for pid in defs.listed("processes"):
			if bool(defs.get_def("processes", pid).get("breaks_ford", false)):
				found = String(pid)
				break
		_proc = [defs, found]
	return _proc[1]


# --- the work ---------------------------------------------------------------------------------

## The ford tile `e` would break now ({source, why}): the one they were set to (`ai.ford_at`) if
## it is beside them; else a ford tile beside them, in Work.AROUND's order; the one underfoot last,
## and only with ground to step off onto. Nothing standing or planned on it.
static func source(world, defs, e) -> Dictionary:
	var Building = Lazy.l("res://sim/systems/building.gd")
	var order := []
	var at = e.ai.get(AT)
	if at is Array and at.size() == 2:
		var t := Vector2i(int(at[0]), int(at[1]))
		if t != e.pos and maxi(absi(t.x - e.pos.x), absi(t.y - e.pos.y)) == 1:
			order.append(t)
	for off in AROUND:
		order.append(e.pos + off)
	order.append(e.pos)
	var blocked := false
	for p: Vector2i in order:
		if not is_ford(world, p):
			continue
		var on = world.structure_at(p)
		if (on != null and not Lazy.l("res://sim/core/commands.gd").is_loose(defs, on)) or Building.plan_at(world, defs, p) != null:   # (1.1: a pile set down on a stone is no bar: it is carried off as the stone goes, step_off)
			blocked = true
			if order.size() > AROUND.size() + 1 and p == order[0]:
				break   # (1.1: the stone they were set to is barred: not another from under them, which strands it)
			continue
		if p == e.pos and _off_to(world, p).x < 0:
			continue
		return {"source": p, "why": ""}
	if blocked:
		return {"source": null, "why": "Something stands on the ford's stones: take it away first."}
	return {"source": null, "why": "Needs a ford close by."}


## The ground to step off `p` onto: a walkable tile beside it, solid ground before another ford,
## four ways before corners; (-1, -1) if none.
static func _off_to(world, p: Vector2i) -> Vector2i:
	var wet := Vector2i(-1, -1)
	for off in AROUND:
		var q: Vector2i = p + off
		if not world.map.walkable(q) or q == p:
			continue
		if not is_ford(world, q):
			return q
		if wet.x < 0:
			wet = q
	return wet


## Whoever stands on `p` (a tile that has just become water) steps off it: people and animals,
## any tier (an away villager's nominal spot too), a walk under way ended there (they think again).
static func step_off(world, p: Vector2i, defs = null) -> void:
	var to := _off_to(world, p)
	if to.x < 0:
		return
	# 1.1: a pile set down on the stone (a full pack's spill as the stones beyond came up) goes onto
	# the step-off ground with whoever stood there; a pile it blocked had the next stone broken from
	# under the breaker, leaving one stranded in open water that nobody could reach (no span laid)
	var Commands = Lazy.l("res://sim/core/commands.gd")
	var pile = Commands.pile_at(world, defs, p) if defs != null else null
	if pile != null and (world.structure_at(to) == null or Commands.pile_at(world, defs, to) != null):
		var stacks: Array = pile.storage
		pile.storage = []
		Lazy.l("res://sim/systems/wear.gd")._pile(world, defs, to, stacks)
		Commands.clear_empty_piles(world, defs)
	for id in world.entity_ids():
		var o = world.entities[id]
		if o.pos == null or o.pos != p or o.ai.has("raft"):
			continue
		o.pos = to
		if o.action != null and String(o.action.get("type", "")) == "walk" and not o.action.has("dir"):
			o.action = null


# --- villagers --------------------------------------------------------------------------------

## A run across water through a ford: from `t` along `d` both ways over ford and open water (no
## bridge on it) to ground that isn't a ford. [tiles (along `d`), [end, end]] or [] (too long, no
## banks, no ford in it).
static func _run(world, t: Vector2i, d: Vector2i, most: int) -> Array:
	var run := [t]
	var ends := []
	for sgn in [-1, 1]:
		var q: Vector2i = t + d * sgn
		while _crossed(world, q) and run.size() <= most:
			if sgn < 0:
				run.push_front(q)
			else:
				run.append(q)
			q += d * sgn
		ends.append(q)
	if run.size() > most or not run.any(func(x): return is_ford(world, x)):
		return NO_LIST
	for en: Vector2i in ends:
		if not world.map.walkable(en) or is_ford(world, en):
			return NO_LIST
	return [run, ends]


static func _crossed(world, p: Vector2i) -> bool:
	var Bridges = Lazy.l("res://sim/systems/bridges.gd")
	return is_ford(world, p) or (Bridges.water(world, p) and world.structure_at(p) == null)


## The crossings by `home` worth a bridge in place of their ford, most saved first: [[gain,
## tiles, ends, step]]. A crossing's gain is the bridge rule's (Bridges._weigh): the walk round
## it with it gone, less the span; one with no way round at all is left out (they'd be cut off).
static func sites(world, defs, home: Rect2i) -> Array:
	var Bridges = Lazy.l("res://sim/systems/bridges.gd")
	var m = world.map
	var key := "%s|%s" % [m.ground_key(), home]
	if _sites.has(key):
		return _sites[key]
	if _sites.size() > 64:
		_sites.clear()
	var most := 0
	for k in Bridges.kinds(defs):
		most = maxi(most, int(Bridges.spec(defs, k).max_span))
	var zone := home.grow(Bridges.NEAR_HOME).intersection(Rect2i(0, 0, m.width, m.height))
	var mid := home.get_center()
	var seen := {}
	var found := []
	for y in range(zone.position.y, zone.end.y):
		for x in range(zone.position.x, zone.end.x):
			var p := Vector2i(x, y)
			if seen.has(p) or not is_ford(world, p):
				continue
			for d in Bridges.AXES:
				var r := _run(world, p, d, most)
				if r.is_empty():
					continue
				for t in r[0]:
					seen[t] = true
				found.append([r[0], r[1], d])
				break
	found.sort_custom(func(a, b): return (a[0][0] - mid).length_squared() < (b[0][0] - mid).length_squared() \
			or ((a[0][0] - mid).length_squared() == (b[0][0] - mid).length_squared() and (a[0][0].y < b[0][0].y or (a[0][0].y == b[0][0].y and a[0][0].x < b[0][0].x))))
	var Pathing = Lazy.l("res://sim/systems/pathing.gd")
	var out := []
	for r in found.slice(0, SITES_TRIED):
		var way: Array = Pathing.find_avoiding(m, r[1][0], r[1][1], r[0])
		if way.is_empty():
			continue   # no way round: breaking it would cut the banks apart
		var gain: int = way.size() - (r[0].size() + 1)
		if gain >= Bridges.GAIN_MIN:
			out.append([gain, r[0], r[1], r[2]])
	out.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and (a[1][0].y < b[1][0].y or (a[1][0].y == b[1][0].y and a[1][0].x < b[1][0].x))))
	_sites[key] = out
	return out


## The crossing a household has under way, as tiles from its own bank out, and the step between
## them: [tiles, step], or [].
static func _begun(pe) -> Array:
	var f = pe.ai.get(KEY) if pe != null else null
	if not (f is Dictionary):
		return NO_LIST
	var step := Vector2i(int(f.get("dx", 0)), int(f.get("dy", 0)))
	var t := Vector2i(int(f.get("x", -1)), int(f.get("y", -1)))
	if step == Vector2i.ZERO:
		return NO_LIST
	var out := []
	for i in int(f.get("n", 0)):
		out.append(t + step * i)
	return [out, step]


static func _place_entity(world, e):
	var hid: String = Lazy.l("res://sim/systems/places.gd").home_id(world, e)
	return world.entities.get(int(world.place_ids.get(hid, -1))) if hid != "" else null


## What `e` should do toward replacing a ford by home with a bridge now, or {}: {lay, type, at,
## axis} (the stones all up: lay the span), or {pid, type, target, stand, tiles, step} (break
## the stone furthest out that can be reached from their own bank, standing on the one before).
static func job(world, defs, e) -> Dictionary:
	if e == null or e.id == world.pc or e.pos == null or e.ai.has("trader"):
		return NONE
	var pid := process(defs)
	if pid == "":
		return NONE
	var Places = Lazy.l("res://sim/systems/places.gd")
	var hid: String = Places.home_id(world, e)
	if hid == "" or Places.is_group_home(hid) or not world.place_ids.has(hid):
		return NONE
	var pc = world.pc_entity()
	if pc != null and Places.home_id(world, pc) == hid:
		return NONE   # (the player's household: its crossings are the player's to break)
	var pe = world.entities.get(int(world.place_ids.get(hid, -1)))
	if pe == null:
		return NONE
	var Bridges = Lazy.l("res://sim/systems/bridges.gd")
	var begun := _begun(pe)
	if not begun.is_empty():
		var type := String(pe.ai[KEY].get("type", ""))
		if not Bridges.is_bridge(defs, type):
			return NONE
		var tiles: Array = begun[0]
		var step: Vector2i = begun[1]
		if not tiles.any(func(t): return is_ford(world, t)):
			if Lazy.l("res://sim/systems/plans.gd").place_refusal(defs, e, type) != "":
				return NONE   # (one of the household who knows the plan lays it)
			return {"lay": true, "type": type, "at": tiles[0], "axis": "x" if step.x != 0 else "y"}
		return _break_job(world, pid, type, tiles, step)
	return _new_job(world, defs, e, pid, hid, Places.area(world, hid))


static func _break_job(world, pid: String, type: String, tiles: Array, step: Vector2i) -> Dictionary:
	# from the household's bank: the furthest ford tile whose tile before it can be stood on
	for i in range(tiles.size() - 1, -1, -1):
		if not is_ford(world, tiles[i]):
			continue
		var stand: Vector2i = tiles[i - 1] if i > 0 else tiles[0] - step
		if world.map.walkable(stand):
			return {"pid": pid, "type": type, "target": tiles[i], "stand": stand, "tiles": tiles, "step": step}
	# else from the far bank (gone round): the nearest ford tile to it whose tile beyond can be stood on
	for i in tiles.size():
		if not is_ford(world, tiles[i]):
			continue
		var stand2: Vector2i = tiles[i + 1] if i + 1 < tiles.size() else tiles[-1] + step
		if world.map.walkable(stand2):
			return {"pid": pid, "type": type, "target": tiles[i], "stand": stand2, "tiles": tiles, "step": step}
	return NONE


static func _new_job(world, defs, e, pid: String, hid: String, home: Rect2i) -> Dictionary:
	var Bridges = Lazy.l("res://sim/systems/bridges.gd")
	var Plans = Lazy.l("res://sim/systems/plans.gd")
	var kinds := []
	for t in Bridges.kinds(defs):   # the sturdiest first
		if Plans.place_refusal(defs, e, t) == "":
			kinds.append(t)
	if kinds.is_empty():
		return NONE
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var Places = Lazy.l("res://sim/systems/places.gd")
	var Inventory = Lazy.l("res://sim/systems/inventory.gd")
	var mid := home.get_center()
	for t in kinds:
		if Bent.against(world, defs, hid, t) or Bridges.site(world, defs, t, home).x >= 0:
			continue   # (open water to bridge first: Bridges.want's, through the household's wants)
		var most := int(Bridges.spec(defs, t).max_span)
		for s in sites(world, defs, home):
			var tiles: Array = s[1]
			if tiles.size() > most:
				continue
			var ready := true   # "about to bridge it": the whole span's materials at home or carried
			for inp in defs.get_def("structures", t).build.inputs:
				var need: int = int(inp.qty) * tiles.size()
				if Places.count_at(world, defs, home, String(inp.item)) + Inventory.count(e.inventory, String(inp.item)) < need:
					ready = false
					break
			if not ready:
				continue
			var ends: Array = s[2]
			var step: Vector2i = s[3]
			if (ends[1] - mid).length_squared() < (ends[0] - mid).length_squared():   # from the bank nearest home
				tiles = tiles.duplicate()
				tiles.reverse()
				step = -step
			return _break_job(world, pid, t, tiles, step)
	return NONE


## Keeps the household's crossing under way (`ai.ford` on its place entity: the kind, the first
## tile from its own bank, the step out, how many), once, as the first stone is begun.
static func _begin(world, e, j: Dictionary) -> void:
	var pe = _place_entity(world, e)
	if pe == null or pe.ai.has(KEY):
		return
	var first: Vector2i = j.tiles[0]
	var step: Vector2i = j.step
	pe.ai[KEY] = {"type": String(j.type), "x": first.x, "y": first.y, "dx": step.x, "dy": step.y, "n": j.tiles.size()}
	world.record("ford_begun", [e.id], {"x": first.x, "y": first.y, "type": String(j.type), "n": j.tiles.size()}, false)


## The span laid once the stones are up, and the household's crossing done with. "" or why not.
static func lay(world, defs, e, j: Dictionary) -> String:
	var at: Vector2i = j.at
	var why: String = Lazy.l("res://sim/systems/bridges.gd").place(world, defs, String(j.type), at, e.id, Vector2i(-1, -1), String(j.axis))
	var pe = _place_entity(world, e)
	if pe != null:
		pe.ai.erase(KEY)
	e.ai.erase(AT)
	return why


## The bubble: lay it, or to the spot beside the stone and a round's work there.
static func act(world, defs, e, goal: Dictionary) -> void:
	var j: Dictionary = goal.get("job", NONE)
	if j.is_empty():
		j = job(world, defs, e)
	if j.is_empty():
		e.ai.erase(AT)
		return
	if j.get("lay", false):
		lay(world, defs, e, j)
		return
	_begin(world, e, j)
	var target: Vector2i = j.target
	e.ai[AT] = [target.x, target.y]
	var pid := String(j.pid)
	if Lazy.l("res://sim/systems/tools.gd").fetch_step(world, defs, e, pid):
		return   # the household's pickaxe or maul from the store first
	var AI = Lazy.l("res://sim/systems/ai.gd")
	if e.pos == Vector2i(j.stand) and Lazy.l("res://sim/systems/work.gd").check(world, defs, e, pid).why == "":
		AI._do(world, defs, e, {"type": "work", "process": pid, "repeat": false})
	else:
		AI._walk(world, defs, e, Vector2i(j.stand))


## The hourly tier: an hour at it (or the span laid), what it gives home.
static func hour(world, defs, e) -> void:
	var j := job(world, defs, e)
	if j.is_empty():
		return
	if j.get("lay", false):
		lay(world, defs, e, j)
		return
	_begin(world, e, j)
	var target: Vector2i = j.target
	e.ai[AT] = [target.x, target.y]
	var Tiers = Lazy.l("res://sim/systems/tiers.gd")
	Tiers._work_hour(world, defs, e, String(j.pid), Vector2i(j.stand))
	Tiers._deposit(world, defs, e, Lazy.l("res://sim/systems/places.gd").home_area(world, e))


## The day step and tier 3: up to DAY_HOURS of the spare hours at it, an hour at a time as the
## hourly tier does it, and the span laid once the stones are up. Returns the hours used.
static func day(world, defs, e, hours: float) -> float:
	if hours <= 0.0 or e.id == world.pc or process(defs) == "":
		return 0.0
	var was = e.pos
	var used := 0.0
	var Tiers = Lazy.l("res://sim/systems/tiers.gd")
	while used + 1.0 <= minf(hours, DAY_HOURS) + 0.001:
		var j := job(world, defs, e)
		if j.is_empty():
			break
		if j.get("lay", false):
			lay(world, defs, e, j)
			break
		_begin(world, e, j)
		var target: Vector2i = j.target
		e.ai[AT] = [target.x, target.y]
		Tiers._work_hour(world, defs, e, String(j.pid), Vector2i(j.stand))
		used += 1.0
	if used > 0.0:
		Tiers._deposit(world, defs, e, Lazy.l("res://sim/systems/places.gd").home_area(world, e))
	e.pos = was
	return used


## The AI's option (by day, villagers only): {name: "ford", job, score} or {}.
static func option(world, defs, e) -> Dictionary:
	var j := job(world, defs, e)
	if j.is_empty():
		return NONE
	if j.get("lay", false):
		return {"name": "ford", "job": j, "score": LAY_SCORE}
	var others_at := int(Lazy.l("res://sim/systems/ai.gd")._household_goals(world, e).get("ford", 0))
	var pe = _place_entity(world, e)
	var base := BEGUN_SCORE if pe != null and pe.ai.has(KEY) else BREAK_SCORE
	return {"name": "ford", "job": j, "score": base - 0.06 * float(others_at)}
