extends RefCounted
## 1.3.2 (cold_shelter, cold_campfire; the designer: "make sure forcing them to stay next to a market
## isn't going to make them freeze to death, they should seek out heat if they get cold like anyone
## else", and "if they are about to die of cold, they can always cut down a tree and build a
## campfire"): what someone chilled through (past the first stage of warmth) and away from home does
## about it, in this order:
##  1. in to a lit hearth within Places.HOMELESS_REACH: a dwelling open to them, or one whose household
##     lets them in out of the cold (`lets_in`: anyone of it who doesn't think ill of them; `ai.let_in`,
##     as "Could I stay the night?" gives it, until noon). The player is let in by the same rule
##     (Doors.stay_refusal). They stay until warm through (`ai.thaw`), sleeping there if tired by night;
##  2. home, if they would get there before the cold is deadly (`home_in_time`);
##  3. by a lit fire in reach;
##  4. else a fire of their own where they are: wood cut at the nearest trees (or what they carry), a
##     campfire built, fed, and sat by.
## Driven by the need for warmth alone (AI's "warm"; Tiers' hour, for whoever is out of sight). Nothing
## is rolled. At home it is the household's fires and wood, as before (AI's tend_fire), until the cold
## is deadly there too (a cold hearth and no wood in): then a neighbour's hearth, or a fire outside.

const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Places := preload("res://sim/systems/places.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const AI := "res://sim/systems/ai.gd"
const DOORS := "res://sim/systems/doors.gd"
const COMMANDS := "res://sim/core/commands.gd"
const BUILDING := "res://sim/systems/building.gd"
const THAW := "thaw"            # ai: let in, or at a fire, until warm through
const FIREWOOD := "chop_firewood"
const FIRE := "campfire"
const WOOD_REACH := 40          # tiles they'd go for wood
const FEED := 4                 # firewood on the fire at a time (a night of it)
const ILL := -5.0               # regard at or under this is thinking ill of them (where the Talk sheet's words turn)
const TIRED := 85.0             # rest under this by night: they sleep where they shelter


static func _warmth(defs) -> String:
	for id in defs.ids("needs"):
		if String(defs.get_def("needs", id).change.driver) == "exposure":
			return id
	return ""


## Past warmth's first stage: chilled through.
static func through(defs, e) -> bool:
	return Lazy.l(AI)._cold_through(defs, e)


## Whether the cold is what they see to now: chilled through, or warming up again since.
static func pressing(defs, e) -> bool:
	return e.ai.has(THAW) or through(defs, e)


## Whether they'd be home before the cold is deadly, losing warmth as they are now all the way.
static func home_in_time(world, defs, e) -> bool:
	var home := Places.home_area(world, e)
	if home.size == Vector2i.ZERO or e.pos == null:
		return false
	var id := _warmth(defs)
	var c: Dictionary = defs.get_def("needs", id).change
	var bare: float = Needs.felt_temperature(world, defs, e) - Needs.fire_warmth(world, defs, e.pos)   # (out on the road, no fire by)
	var lost: float = maxf(0.0, float(c.comfortable_c) - bare) * float(c.loss_per_degree_hour)
	var tiles: int = maxi(maxi(home.position.x - e.pos.x, e.pos.x - (home.end.x - 1)), 0) + maxi(maxi(home.position.y - e.pos.y, e.pos.y - (home.end.y - 1)), 0)
	var hours := float(tiles) / maxf(1.0, float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e)))
	return lost * hours < float(e.needs.get(id, 100.0))


## Who of a dwelling's household lets `e` in out of the cold: whoever thinks best of them, if they
## don't think ill of them; null when nobody does, or `e` is hostile, shunned, or driven out.
static func lets_in(world, defs, s: Dictionary, e):
	var Doors = Lazy.l(DOORS)
	if bool(e.hostile) or String(Doors.door(world, defs, s, e).why) in ["shunned", "banned"]:
		return null
	var best = null
	var best_r := ILL
	for m in Doors.members(world, Doors.household(world, defs, s)):
		if m.id == e.id or m.id == world.pc:
			continue
		var r: float = Lazy.l("res://sim/systems/social.gd").opinion(world, m.id, e.id)
		if r > best_r:
			best = m
			best_r = r
	return best


## The nearest lit hearth's floor they may come in to: {pos, by: who lets them in or null, home}, or {}.
static func hearth(world, defs, e) -> Dictionary:
	var Doors = Lazy.l(DOORS)
	var out := {}
	var best := INF
	for s in world.structures:
		if float(s.get("fuel", 0.0)) <= 0.0:
			continue
		var d: Dictionary = defs.get_def("structures", s.type)
		if int(d.get("capacity", 0)) <= 0 or not d.has("burns"):
			continue
		var dist: float = (Vector2(s.pos[0], s.pos[1]) - Vector2(e.pos)).length()
		if dist > Places.HOMELESS_REACH or dist - 4.0 > best:
			continue
		var by = null
		if Doors.is_shut(world, defs, s, e):
			by = lets_in(world, defs, s, e)
			if by == null:
				continue
		for dy in int(d.footprint[1]):
			for dx in int(d.footprint[0]):
				var p := Vector2i(int(s.pos[0]) + dx, int(s.pos[1]) + dy)
				var far: float = (p - e.pos).length()
				if world.map.walkable(p) and (far < best or p == e.pos):
					best = far if p != e.pos else -1.0
					out = {"pos": p, "by": by, "home": Doors.household(world, defs, s)}
	return out


static func _take_in(world, e, h: Dictionary) -> void:
	if h.by == null:
		return
	var until: int = Lazy.l(DOORS).stay_until(world.time)
	e.ai["let_in"] = {"place": h.home, "until": until, "by": int(h.by.id)}
	world.record("let_in", [h.by.id, e.id], {"place": h.home, "until": until, "cold": true}, e.id == world.pc)


static func _tired_night(world, defs, e) -> bool:
	return float(e.needs.get("rest", 100.0)) < TIRED and Clock.daylight(world.time, defs.config.calendar) <= 0.0


## AI's "warm", away from home and chilled through (or thawing): true when it took the turn.
static func act(world, defs, e) -> bool:
	if e.pos == null or not pressing(defs, e):
		return false
	var A = Lazy.l(AI)
	var home: Rect2i = Places.home_area(world, e)
	if home.size != Vector2i.ZERO and not A.away(world, e, home) and home_in_time(world, defs, e):
		e.ai.erase(THAW)
		return false   # (home, or near it: its own fires)
	var h := hearth(world, defs, e)
	if not h.is_empty():
		_take_in(world, e, h)
		e.ai[THAW] = 1
		return _settle(world, defs, e, h.pos)
	if home_in_time(world, defs, e):
		e.ai.erase(THAW)
		return false
	var by: Vector2i = Places.warm_spot(world, defs, e, Rect2i(), false, true)
	if world.warmth_at(by) > 0.0:
		e.ai[THAW] = 1
		return _settle(world, defs, e, by)
	return _make_fire(world, defs, e)


## To `p`, then still there (asleep, if tired by night).
static func _settle(world, defs, e, p: Vector2i) -> bool:
	var A = Lazy.l(AI)
	if e.pos != p and world.warmth_at(p) > 0.0 and A._walk(world, defs, e, p):
		return true
	if _tired_night(world, defs, e) and Lazy.l(COMMANDS).apply(world, defs, {"type": "sleep", "who": e.id, "ai": true}) == "":
		return true
	A._do(world, defs, e, {"type": "stop"})
	return true


static func _wood(defs, e) -> int:
	return Inventory.count(e.inventory, "firewood")


## A campfire's plan or cold hearth of a campfire beside them, or the tile one could go on: {plan}, {fire}, {at}, or {}.
static func _site(world, defs, e) -> Dictionary:
	var Building = Lazy.l(BUILDING)
	var at := Vector2i(-1, -1)
	for off: Vector2i in Lazy.l("res://sim/systems/work.gd").AROUND:
		var p: Vector2i = e.pos + off
		var s = world.structure_at(p)
		if s != null and String(s.type) == FIRE:
			return {"fire": s}
		var plan = Building.plan_at(world, defs, p)
		if plan != null and String(plan.type) == FIRE:
			return {"plan": plan}
		if at.x < 0 and off != Vector2i.ZERO and Building.placement_problem(world, defs, FIRE, p) == "":
			at = p
	return {"at": at} if at.x >= 0 else {}


static func _make_fire(world, defs, e) -> bool:
	var C = Lazy.l(COMMANDS)
	if e.action != null and String(e.action.type) in ["work", "build"]:
		return true
	if _wood(defs, e) <= 0:
		if Lazy.l("res://sim/systems/work.gd").check(world, defs, e, FIREWOOD).why == "":
			return C.apply(world, defs, {"type": "work", "process": FIREWOOD, "repeat": false, "who": e.id, "ai": true}) == ""
		var p := _trees(world, defs, e)
		return p.x >= 0 and Lazy.l(AI)._walk(world, defs, e, p)
	var site := _site(world, defs, e)
	if site.has("at"):
		if C.apply(world, defs, {"type": "place_plan", "structure": FIRE, "x": site.at.x, "y": site.at.y, "who": e.id, "ai": true}) != "":
			return false
		site = _site(world, defs, e)
	if site.has("plan"):
		return C.apply(world, defs, {"type": "build", "plan": int(site.plan.id), "who": e.id, "ai": true}) == ""
	if site.has("fire"):
		Lazy.l("res://sim/systems/fire.gd").feed(world, defs, e, mini(FEED, _wood(defs, e)), site.fire, null, "firewood")
		e.ai[THAW] = 1
		return _settle(world, defs, e, e.pos)
	return false


static func _trees(world, defs, e) -> Vector2i:
	var tag := String(defs.get_def("processes", FIREWOOD).get("requires", {}).get("terrain_tag", "forest"))
	var p: Vector2i = Lazy.l(AI)._nearest_tag_spot(world, defs, e.pos, tag, FIREWOOD)
	return p if p.x >= 0 and (p - e.pos).length() <= WOOD_REACH else Vector2i(-1, -1)


## The same out of sight, an hour at a time (Tiers.step_needs): true when the hour went on it.
static func hour(world, defs, e) -> bool:
	if e.pos == null or bool(e.hostile) or not pressing(defs, e) or e.ai.has("raid") or e.ai.has("follow") or e.ai.has("sally"):
		return false
	var home: Rect2i = Places.home_area(world, e)
	if float(e.needs.get(_warmth(defs), 100.0)) >= 80.0 or (home.size != Vector2i.ZERO and not Lazy.l(AI).away(world, e, home) and home_in_time(world, defs, e)):
		e.ai.erase(THAW)
		return false
	var h := hearth(world, defs, e)
	if h.is_empty() and home_in_time(world, defs, e):
		e.ai.erase(THAW)
		return false
	var by: Vector2i = h.pos if not h.is_empty() else Places.warm_spot(world, defs, e, Rect2i(), false, true)
	if h.is_empty() and world.warmth_at(by) <= 0.0:
		return _fire_hour(world, defs, e)
	if not h.is_empty():
		_take_in(world, e, h)
	if e.ai.has("raft"):   # (1.5: a trader gets down from their oxcart for it)
		Lazy.l("res://sim/systems/rafts.gd").land(world, defs, e)
	e.pos = by
	e.ai[THAW] = 1
	e.t2["activity"] = "warm"
	if _tired_night(world, defs, e) and e.action == null:
		Lazy.l("res://sim/systems/sleep.gd").start(world, e, false)
		e.t2["activity"] = "sleep"
	return true


static func _fire_hour(world, defs, e) -> bool:
	var Building = Lazy.l(BUILDING)
	e.action = null
	e.t2["activity"] = "warm"
	if _wood(defs, e) <= 0:
		var p := _trees(world, defs, e)
		if p.x < 0:
			return false
		Lazy.l("res://sim/systems/tiers.gd")._work_hour(world, defs, e, FIREWOOD, p, false)
		e.t2.erase("spot")
		return true
	var site := _site(world, defs, e)
	if site.has("at"):
		if Building.place(world, defs, FIRE, site.at, e.id) != "":
			return false
		site = _site(world, defs, e)
	if site.has("plan"):
		Building.add_labour(world, defs, e, site.plan, int(ceil(float(defs.get_def("structures", FIRE).build.get("labour_hours", 1.0)) * Clock.HOUR)) + 60)
		site = _site(world, defs, e)
	if site.has("fire"):
		Lazy.l("res://sim/systems/fire.gd").feed(world, defs, e, mini(FEED, _wood(defs, e)), site.fire, null, "firewood")
		e.ai[THAW] = 1
	return true
