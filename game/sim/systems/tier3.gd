extends RefCounted
## 0.49: tier 3 (the player's world keeps gaining villagers, and the phone is at its limit). A
## village far from the player lives a day at a time, on the day step's model (the skip's,
## proven over a century: Chronicle._member_day and the household parts around it), so the
## cost of live play follows what is near the player, not how many people there are.
##
## Who: everyone whose home is a map place more than `tiers.far_radius` tiles from the player
## (to the nearest tile of its area; out past radius + `far_hysteresis` before it goes, so no
## flicker at the edge), none of whose people or kept animals is in the bubble, and that is not
## the player's own home (the away card, the chores and the player's attention are there).
## Its kept animals go with it, unless one of its people is held. Someone of such a place who is `held` (on a raid, calling on
## the player, promised to the player, in a break or a fight, risen, of a band, employed by
## someone living) stays in tier 2, an hour at a time, and comes down
## again once free: an errand needs the hour's detail, so it is never simulated twice.
##
## When: once a game day for each such place, at its own minute (`at_of_day`, a hash of the
## place id between 03:00 and 18:59): the household's day (the animals' day, things taken
## apart, remedies, a plan begun, a kindness, a feast); and over the hour after it each member
## at their own minute (`id * 7 % 60`, as tier 2 staggers its hours), so neither two villages
## nor one big one make one long frame. A member's day is their time since their last
## (`t2.t3`, game seconds), lived at once: placed at home, the drink and food, the fires fed,
## the needs over the span, hurts mended, then the span's share of a day's work (firewood,
## clothes, hay, the fields, the forge, a building, drying, food for the store, practice),
## capped by what the land about home gives in a day (`t3` on the place entity: the day and
## what has been taken, whole numbers, so a reloaded world goes on the same). The world-wide
## days (crops, sickness, hardening, friendships, births, old age, moving, alms, wear, graves,
## strays, the nests) run live for everyone already and are not run again. Raids, migrants and
## leavers are not the day step's here: a desperate villager sets out by Raids' live rule and
## is held for it.
##
## Coming back (the player approaching, an errand): the time since their last is lived at once
## the same way (`lift`, without the household's daily parts or the animals' chores) as their
## turn in that minute's step (so the screen can spread a big village over frames), then they
## are in tier 2 at home and the hours take over.
## Going (`lower`): nothing is lived, their clock is set. Concrete state (stores, fires, plans,
## packs, bonds) is the same in every tier; only positions and actions are abstract.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Weather := preload("res://sim/systems/weather.gd")

const TIER := 3
const KEY := "t3"   # on t2: the game second their time has been lived to; on a place entity's ai: {day, taken}
## ai keys that keep someone in tier 2 while they are set (an errand, or the hour's detail).
const HELD_BY := ["raid", "calling", "commit", "undead", "trader", "visit", "wandering", "round"]   # (0.85: a village's trader on the road)
const FIRST_HOUR := 3     # households' days fall between 03:00...
const HOURS := 16         # ...and 18:59, and their members' within the hour after (not the day's turn, nor the raiders' night)

static var _at := {}      # place id -> its second of the day (a hash: the same in every world)
static var _hh_at := [-1, -1]
static var _hh := []
static var _lift_at := [-1, -1]   # the world and time `_lifting` was worked out for (Tiers.update, this step)
static var _pc_at := [-1, Vector2i.ZERO]   # the world and where the player stood when the tiers were last updated (Invariants)
static var _lifting := {}         # person id -> true: out of tier 3 at their turn this step
static var profiling := false
static var PROF := {}     # tools: "day|member|lift <place>" -> [count, usec total, usec worst]


static func enabled(defs) -> bool:
	return defs.config.tiers.has("far_radius")


static func radius(defs) -> float:
	return float(defs.config.tiers.get("far_radius", 1e9))


static func hysteresis(defs) -> float:
	return float(defs.config.tiers.get("far_hysteresis", 0))


## Tiles from `p` to the nearest tile of `area`.
static func reach(area: Rect2i, p: Vector2i) -> float:
	var dx: int = maxi(maxi(area.position.x - p.x, 0), p.x - (area.end.x - 1))
	var dy: int = maxi(maxi(area.position.y - p.y, 0), p.y - (area.end.y - 1))
	return Vector2(dx, dy).length()


## The second of the day a place's household day comes at (03:00 to 18:59, by a hash of its id).
static func at_of_day(place_id: String) -> int:
	var got = _at.get(place_id)
	if got != null:
		return got
	var h := 2166136261
	for b in place_id.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xffffffff
	var at: int = (FIRST_HOUR + h % HOURS) * Clock.HOUR + (h / HOURS) % 60 * Clock.MINUTE
	_at[place_id] = at
	return at


## The second of the day someone of `place_id` lives their day: within the hour after the household's.
static func member_at(place_id: String, e) -> int:
	return at_of_day(place_id) + int(e.id) * 7 % 60 * Clock.MINUTE


## Why someone of a far place must still live an hour at a time ("" when nothing holds them).
static func held(world, e) -> String:
	if e.in_break:
		return "break"
	if e.hostile or not e.combat.is_empty():
		return "fight"
	for k in HELD_BY:
		if e.ai.has(k):
			return k
	if e.ai.has("order") or (e.ai.has("follow") and Lazy.l("res://sim/systems/orders.gd").word(Lazy.l("res://sim/systems/orders.gd").leader_for(world, e)) != "follow"):
		return "band"   # 0.79: a band under orders (camp, wait...) lives the hour (systems/orders.gd)
	for b in Social.bonds_of(world, e.id):   # (the bond index: their own few)
		var o = world.entities.get(Social.other(b, e.id))
		if o == null:
			continue
		if o.kind == "group" and int(b.a) == e.id:
			return "group"   # a band's: the leader's word (0.79: companies are gone)
		if String(b.type) == "employer" and o.kind == "person" and o.alive:
			return "employment"   # a task a day, handed over
	return ""


## The living people (not the player) and kept animals of each map place: [{place: [people]},
## {place: [animals]}], each in id order. Worked out once a step.
static func _households(world) -> Array:
	if _hh_at[0] == world.get_instance_id() and _hh_at[1] == world.time:
		return _hh
	# 0.72.1 (speed: ~6 ms on a loaded dev PC every fifth minute, a scan of everyone and every
	# entity): the people from Places' roster (the living by home, in id order) and the animals
	# from Livestock's keepers' lists (the living by keeper, in id order): the same lists, fresh
	# copies (callers may keep them).
	var people := {}
	var by_home: Dictionary = Places.roster(world).by_home
	for h in by_home:
		if h == "" or Places.is_group_home(h):
			continue
		var l: Array = (by_home[h] as Array).filter(func(e): return e.id != world.pc)
		if not l.is_empty():
			people[h] = l
	var herds := {}
	var owners := {}
	for map_id in world.place_ids:
		owners[int(world.place_ids[map_id])] = map_id
	for o in owners:
		var l: Array = Livestock.owned(world, String(owners[o])).filter(func(a): return a.pos != null)
		if not l.is_empty():
			herds[owners[o]] = l
	_hh = [people, herds]
	_hh_at = [world.get_instance_id(), world.time]
	return _hh


static func _forget_households() -> void:
	_hh_at = [-1, -1]


## Whether a place lives a day at a time now (its people and animals as they stand).
static func far(world, defs, pc, place: Dictionary, people: Array, animals: Array, pc_home: String) -> bool:
	if String(place.id) == pc_home or pc == null or pc.pos == null:
		return false
	var d := reach(place.area, pc.pos)
	var r := radius(defs)
	if d <= r:
		return false
	var was := false
	for e in people:
		if e.tier == 1:
			return false
		was = was or e.tier == TIER
	for a in animals:
		if a.tier == 1:
			return false
		was = was or a.tier == TIER
	return was or d > r + hysteresis(defs)


## Every UPDATE_EVERY game minutes (from Tiers.update, before the bubble's moves): places come
## into tier 3 and go out of it; someone held comes out alone, and goes back once free. (Every
## minute it was a fifth of what tier 3 saved: the radius is more than an hour's walk outside the
## bubble, and an errand is set out on the hour, so a few minutes' wait changes nothing.)
const UPDATE_EVERY := 5

static func update(world, defs, pc) -> void:
	if not enabled(defs) or world.skipping or pc == null or pc.pos == null:
		return
	if (world.time / Clock.MINUTE) % UPDATE_EVERY != 0:
		return
	_forget_households()   # (membership may have changed since the step's last look)
	var hh := _households(world)
	var pc_home := Places.home_id(world, pc)
	var seen := {}
	var down := []
	var herds_up := []
	_lifting = {}
	_lift_at = [world.get_instance_id(), world.time]
	_pc_at = [world.get_instance_id(), pc.pos]
	for place in world.map.places:
		var pid := String(place.id)
		var people: Array = hh[0].get(pid, [])
		var animals: Array = hh[1].get(pid, [])
		if people.is_empty() and animals.is_empty():
			continue
		var is_far := far(world, defs, pc, place, people, animals, pc_home)
		var up_a := []
		var hands_away := false   # someone of the household held in tier 2: the animals stay with them (their AI tends them)
		for e in people:
			seen[e.id] = true
			var h := held(world, e) if is_far else "-"
			hands_away = hands_away or (is_far and h != "")
			if e.tier == TIER and h != "":
				_lifting[e.id] = true   # (their catch-up is their turn this step: Sim.step_some can spread it over frames)
			elif e.tier == 2 and h == "":
				down.append(e)
		var herd_far := is_far and not hands_away
		for a in animals:
			seen[a.id] = true
			if a.tier == TIER and not herd_far:
				up_a.append(a)
			elif herd_far and a.tier == 2:
				down.append(a)
		if not up_a.is_empty():
			herds_up.append([place, up_a, people])
	# (every place's verdict first, then the moves: the invariants then see this minute's whole word)
	# 0.54: herds still to come up this update count as lifting while an earlier one's lift is
	# verified (Eastmere's sheep and Brackenford's goats both near the player at Eastmere)
	for hu in herds_up:
		for a in hu[1]:
			_lifting[a.id] = true
	Lazy.l("res://sim/systems/bands.gd").tiers(world, defs, pc, seen)   # 0.77: far bands (their people marked seen), after the verdicts, before the moves
	for hu in herds_up:
		lift(world, defs, hu[0], [], hu[1], hu[2])
		for a in hu[1]:
			_lifting.erase(a.id)
	for e in down:
		lower(world, defs, e)
	for e in world.living_people():   # tier 3 with no map place for a home now (none should be)
		if e.tier == TIER and not seen.has(e.id):
			lift_one(world, defs, e)


## Into tier 3: what they were doing ends (tier 2 has only sleep), and their clock starts.
static func lower(world, defs, e) -> void:
	world._defs = defs
	var before := Invariants.count_items(world) if world.checks else {}
	Combat.leave_combat(world, e)
	if e.ai.has("haul"):
		Lazy.l("res://sim/systems/piles.gd").set_down(world, defs, e)   # 0.72: what a pile gave up, into the stores at once
	if e.ai.has("dropped"):
		Lazy.l("res://sim/systems/carts.gd").pick_up_now(world, defs, e)   # 0.95: what they put down for a fight, taken up again
	e.action = null
	var t2 := {KEY: world.time}
	if e.kind == "person":
		t2["activity"] = "home"
		for k in ["hungry_days", "fed"]:
			if e.t2.has(k):
				t2[k] = e.t2[k]
		for k in ["goal", "farm_field", "claim"]:   # no job claimed or field held while away: the day step shares the work out
			e.ai.erase(k)
	e.t2 = t2
	e.tier = TIER
	_verify(world, defs, before, "lowering %s into tier 3" % e.name)


## Out of tier 3 into tier 2: `people` and `animals` of `place` live the time since their last
## at once, then the hours take over (at home, awake; promotion into the bubble places them by
## what the hours have them doing).
static func lift(world, defs, place: Dictionary, people: Array, animals: Array, handlers = null) -> void:
	var t0 := Time.get_ticks_usec()
	if not animals.is_empty():
		var hands: Array = handlers if handlers is Array else people
		Livestock.day(world, defs, place, hands.filter(func(e): return e.alive), null, {"herd": animals, "chores": false})
	for e in people:
		if e.alive:
			_member(world, defs, place, e)
		e.t2.erase(KEY)
		e.t2["activity"] = "idle"
		e.tier = 2
		e.ai["next_think"] = 0
		e.ai["idle_until"] = 0
	for a in animals:
		a.t2 = {"penned": Livestock.penned_now(world, defs, a)}   # (0.68: never a cat)
		a.tier = 2
	_prof("lift " + String(place.id), t0)
	_verify(world, defs, {}, "lifting %d of %s out of tier 3" % [people.size() + animals.size(), place.id])


## One person or animal out of tier 3 (a skip beginning, an heir, a home lost).
static func lift_one(world, defs, e) -> void:
	if e.tier != TIER:
		return
	var pid := Places.home_id(world, e) if e.kind == "person" else Livestock.place_of(world, e)
	for place in world.map.places:
		if String(place.id) == pid:
			lift(world, defs, place, [e] if e.kind == "person" else [], [e] if e.kind == "animal" else [])
			return
	# No map place: only their needs over the time (nothing at home to eat from), then tier 2.
	var span: int = maxi(0, world.time - int(e.t2.get(KEY, world.time)))
	if e.kind == "person" and span > 0:
		Lazy.l("res://sim/systems/needs.gd").tick(world, defs, e, span, 1.0 / 3.0)
	var keep := {"activity": "idle"}
	for k in ["hungry_days", "fed"]:   # 0.77: a far band's member keeps their hunger count
		if e.t2.has(k):
			keep[k] = e.t2[k]
	e.t2 = keep if e.kind == "person" else {}
	e.tier = 2


## Everyone out of tier 3 at once (Skip.begin: the day step takes everyone from there).
static func lift_all(world, defs) -> void:
	if not enabled(defs):
		return
	_forget_households()
	var hh := _households(world)
	for place in world.map.places:
		var pid := String(place.id)
		var up := (hh[0].get(pid, []) as Array).filter(func(e): return e.tier == TIER)
		var up_a := (hh[1].get(pid, []) as Array).filter(func(a): return a.tier == TIER)
		if not up.is_empty() or not up_a.is_empty():
			lift(world, defs, place, up, up_a)
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.alive and e.tier == TIER:
			lift_one(world, defs, e)


## Once a game minute (Sim.step, after the tiers): a far household's day at its minute (its
## members' come as their turns, over the hour after: `has_turn`).
static func minute(world, defs) -> void:
	if not enabled(defs) or world.skipping:
		return
	var into: int = world.time % Clock.DAY
	for place in world.map.places:
		var pid := String(place.id)
		if at_of_day(pid) != into:
			continue
		var hh := _households(world)
		var t0 := Time.get_ticks_usec()
		var people := (hh[0].get(pid, []) as Array).filter(func(e): return e.tier == TIER)
		var animals := (hh[1].get(pid, []) as Array).filter(func(a): return a.tier == TIER)
		if people.is_empty() and animals.is_empty():
			continue
		household_day(world, defs, place, people, animals)
		_prof("day " + pid, t0)
		_verify(world, defs, {}, "the tier 3 household day of " + pid)


## Where the player stood at the last tier update of this world (the invariants measure from
## there: the player walks between updates, and a check script may set them down anywhere), else
## where they stand.
static func pc_at(world, pc) -> Vector2i:
	return _pc_at[1] if _pc_at[0] == world.get_instance_id() else pc.pos


## Whether Tiers.update said, this step, that `e` comes out of tier 3 at their turn.
static func lifting(world, e) -> bool:
	return _lifting.has(e.id) and _lift_at[1] == world.time and _lift_at[0] == world.get_instance_id()


## Sim.step_some: whether someone in tier 3 has a turn in this step (a minute's): out of tier 3
## (Tiers.update said so this step), or their own minute of the day.
static func has_turn(world, e) -> bool:
	if lifting(world, e):
		return true
	var pid := Places.home_id(world, e)
	return pid != "" and not Places.is_group_home(pid) and member_at(pid, e) == world.time % Clock.DAY   # (0.77: a far band's day is Bands.day's)


## Their turn (Sim._turn): out of tier 3, the time since their last lived first; or their day.
static func turn(world, defs, e) -> void:
	var t = turn_begin(world, defs, e)
	if t != null:
		while not turn_step(world, defs, t):
			pass


## 0.72.1 (speed): the turn a part at a time (Sim.step_some, a frame's worth at a time, nothing
## else done in between): `turn_begin` lifts them out of tier 3 at once (null), or gives their day
## (`_member` in parts, Chronicle.Day), taken by `turn_step` until it says it's done.
class Turn extends RefCounted:
	var e
	var pid := ""
	var pe = null
	var mem: Dictionary = {}
	var day = null       # Chronicle.Day
	var felt_at := -1    # the day's warmth, Needs.felt_at while its parts run
	var place = null
	var lifted := false  # coming out of tier 3 (lift's, for one)
	var usec := 0        # (the profiler's)


static func turn_begin(world, defs, e) -> Turn:
	var pid := Places.home_id(world, e)
	var place = null
	for p in world.map.places:
		if String(p.id) == pid:
			place = p
			break
	if place == null:
		lift_one(world, defs, e)
		return null
	var lifted := lifting(world, e)
	if lifted:
		_lifting.erase(e.id)
		if not e.alive:
			lift(world, defs, place, [e], [])
			return null
	var t0 := Time.get_ticks_usec()
	var t := _member_begin(world, defs, place, e)
	t.pid = pid
	t.place = place
	t.lifted = lifted   # (Tier3.lift's for one: their time since their last, then into tier 2)
	t.day.ahead = true
	t.usec = Time.get_ticks_usec() - t0
	return t


## True once the turn is done.
static func turn_step(world, defs, t: Turn) -> bool:
	var t0 := Time.get_ticks_usec()
	var done := _member_step(world, defs, t)
	t.usec += Time.get_ticks_usec() - t0
	if not done:
		return false
	if t.lifted:   # (as lift has it for [e], after their _member)
		var e = t.e
		e.t2.erase(KEY)
		e.t2["activity"] = "idle"
		e.tier = 2
		e.ai["next_think"] = 0
		e.ai["idle_until"] = 0
		_prof("lift " + String(t.place.id), Time.get_ticks_usec() - t.usec)
		_verify(world, defs, {}, "lifting %d of %s out of tier 3" % [1, t.place.id])
		return true
	_prof("member " + t.pid, Time.get_ticks_usec() - t.usec)
	_verify(world, defs, {}, "the tier 3 day of %s (%s)" % [t.e.name, t.pid])
	return true


## A part of the member's day (`_member`'s), with the day's warmth; true once it is done.
static func _member_step(world, defs, t: Turn) -> bool:
	var N = Lazy.l("res://sim/systems/needs.gd")
	N.felt_at = t.felt_at
	var done: bool = Lazy.l("res://sim/systems/chronicle.gd").day_step(world, defs, t.day)
	N.felt_at = -1
	if done:
		t.e.t2[KEY] = world.time
		if t.pe != null:
			t.pe.ai[KEY] = t.mem
	return done


## Which part comes next (Sim's estimates).
static func turn_part(t: Turn) -> int:
	return Lazy.l("res://sim/systems/chronicle.gd").day_part(t.day)


## The household's part of a far place's day (Chronicle._settlement_day's, less what runs live
## for everyone): its animals' day, things taken apart, remedies, a plan begun, a kindness, a feast.
static func household_day(world, defs, place: Dictionary, people: Array, animals: Array) -> void:
	world._defs = defs
	var members := people.filter(func(e): return e.alive)
	Livestock.day(world, defs, place, members, null, {"herd": animals, "chores": true})
	if members.is_empty():
		return
	Lazy.l("res://sim/systems/unmake.gd").household_day(world, defs, place, members)
	Lazy.l("res://sim/systems/remedies.gd").stock_day(world, defs, place, members)
	Lazy.l("res://sim/systems/remedies.gd").vial_day(world, defs, place, members)
	Lazy.l("res://sim/systems/chronicle.gd")._hut_plan(world, defs, place, members)   # a hut, a nest, a building, a mend: begun (the members build it)
	Lazy.l("res://sim/systems/kindness.gd").day_step(world, members)   # a small kindness between neighbours, now and then
	Lazy.l("res://sim/systems/comfort.gd").day_step(world, defs, place, members)   # a feast when it's wanted and food is plentiful


## One member's time since their last, lived at once (Chronicle._member_day, live), against
## what the land about home gives in a day (shared by the household: `t3` on the place entity).
static func _member(world, defs, place: Dictionary, e) -> void:
	var t := _member_begin(world, defs, place, e)
	while not _member_step(world, defs, t):
		pass


## The member's day made ready (`_member` in parts: Turn).
static func _member_begin(world, defs, place: Dictionary, e) -> Turn:
	world._defs = defs
	var C = Lazy.l("res://sim/systems/chronicle.gd")
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var home: Rect2i = place.area
	var store = Places.store(world, defs, e, home)
	var fires := Places.fires_in_use(world, defs, home)
	var supply: Dictionary = C._supply_for(world, defs, place)
	var pe = world.entities.get(int(world.place_ids.get(String(place.id), -1)))
	var day := Clock.day(world.time)
	var mem: Dictionary = pe.ai.get(KEY, {}) if pe != null else {}
	if int(mem.get("day", -1)) != day:
		mem = {"day": day, "taken": {}}   # (and `fresh`, the household's room for food that won't keep: worked out by the day's first)
	var taken: Dictionary = mem.taken
	var foods := []
	for pid in AI.food_processes(world, defs, e):
		if supply.has(pid) and C._in_season(world, defs, pid):
			foods.append(pid)
	foods = C.rank_by_land(world, defs, String(place.id), foods)   # 0.50: richest as the ground gives it today
	var ctx := {"target": C._food_target(world, defs, home, String(place.id)), "foods": foods, "fuel_items": C._fuel_items(defs),
			"food_order": C._food_order(defs), "slots": defs.get_def("structures", store.type).storage.slots if store != null else 0,
			"fuel_days": C._fuel_days(defs, Places.stock(world, defs, home), fires) if store != null else 1e9,   # (0.50: every store at home)
			"larders": C._larders(world, defs, home), "members": _household(world, String(place.id), e),
			"live": true, "board": Lazy.l("res://sim/systems/claims.gd").EMPTY,
			"span": maxi(0, world.time - int(e.t2.get(KEY, world.time)))}
	if not mem.has("fresh"):
		mem["fresh"] = {}
	var fresh: Dictionary = mem.fresh
	if _fresh_missing(defs, foods, fresh):   # (a food of this member's the day's first didn't gather: its room too)
		var more: Dictionary = C._fresh_rooms(world, defs, home, ctx.members.size(), foods)
		for item in more:
			if not fresh.has(item):
				fresh[item] = int(more[item])
	ctx["fresh"] = fresh
	var plan = C.standing_plan(world, defs, place)[0]
	var t := Turn.new()
	t.e = e
	t.pe = pe
	t.mem = mem
	# the day's warmth, not the hour's: Weather's daily curve crosses its mean halfway from its coldest hour to its warmest
	t.felt_at = Clock.day(world.time) * Clock.DAY + int((Weather.COLDEST_HOUR + Weather.WARMEST_HOUR) * 0.5 * Clock.HOUR)
	t.day = C.day_of(e, home, store, fires, supply, taken, plan, ctx)
	return t


## Whether a perishable food `foods` bring in has no room worked out yet today.
static func _fresh_missing(defs, foods: Array, fresh: Dictionary) -> bool:
	var Pr = Lazy.l("res://sim/systems/priorities.gd")
	for pid in foods:
		for o in defs.get_def("processes", pid).outputs:
			if not fresh.has(String(o.item)) and Pr.perishable(defs, String(o.item)):
				return true
	return false


## The living people of a place (not the player), `e` among them.
static func _household(world, pid: String, e) -> Array:
	var out := []
	for o in (_households(world)[0].get(pid, []) as Array):
		if o.alive:
			out.append(o)
	if not e in out:
		out.append(e)
	return out


static func _prof(name: String, t0: int) -> void:
	if not profiling:
		return
	var dt := Time.get_ticks_usec() - t0
	var r: Array = PROF.get(name, [0, 0, 0])
	PROF[name] = [int(r[0]) + 1, int(r[1]) + dt, maxi(int(r[2]), dt)]


## (world.checks) the invariants after a move; with `before`, the items unchanged by it.
static func _verify(world, defs, before: Dictionary, what: String) -> void:
	if not world.checks:
		return
	var problems := Invariants.check(world, defs)
	if not before.is_empty() and Invariants.count_items(world) != before:
		problems.append("moving into tier 3 changed the world's items")
	if not problems.is_empty():
		world.record("invariant_failed", [], {"while": what, "problems": Array(problems)})
		push_error("Invariant failed while %s: %s" % [what, "; ".join(problems)])
