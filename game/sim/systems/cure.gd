extends RefCounted
## 1.7 (healers_go_to, healers_choose; the designer, 2026-12-31: a healing village is "a place where you can go to get
## well", and of whether one who can't pay is treated, "let each healer's nature decide"; docs/HEALERS_170_PLAN.md).
##
##  - **Who goes** (`weigh`). Somebody with a sickness or a hurt that nobody at home has the skill for (Disease.skilled:
##    a fever, a flux, or a broken bone takes a practised healer) goes to the nearest healer their household has heard of
##    (Seek.heard) who has it, when they can walk and would be there in time. Too weak to walk, they stay abed, and the
##    household sends word as it does (Asks). Somebody with a hurt that set wrong goes to one who can knit it, when
##    they are fed and nothing ails them besides.
##  - **The road.** They take food, and what coin the household has for it. In the player's sight they walk (`act`); out
##    of it, an hour at a time (`hour_away`).
##  - **There** they are seen to (`_seen_to`). The price is the going rate for the healer's hours. One who can't pay is
##    down to the healer (`takes`): what they think of them, whether they are caring or greedy, and how their own
##    household eats. What isn't paid is owed (`ai.owes`).
##  - **They stay until they are well**: in the infirmary if there is one, else a guest's bed, and fed by the village.
##  - **What is owed** is carried over by whoever owes it once their household has it to spare (`_debt`). Left a year, the healer
##    thinks the less of them, and so do those who hear of it.
##  - **The player** is a healer like any: people come to them, and wait for them to do it by hand (Talk, then Treat).
##
## Driven by: their own health, and what Strength and Belonging being laid up costs them; the healer's purpose, good
## name, and food. Over-optimised: everyone sick for miles sleeps and eats in one village, and what they have passes on
## to whoever lives there (Contagion counts them as of the household); the healer's hours are hours not farming.
## Ties and cost: Disease, Injuries, Magic's knit, Seek's word of who knows what, Escort's rate, Places' stores,
## Hospitality's beds. Looked at once an hour, only for the sick and the hurt: a handful of people.
##
## State, whole numbers and words: `ai.cure` {to: the village, h: the healer, stage "go"|"in"|"home", t, why "ill"|"set"|"owes",
## in: when they came}; `ai.owes` {h, to, w: worth, t}.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Injuries := preload("res://sim/systems/injuries.gd")

const KEY := "cure"
const OWES := "owes"
const LEAVE_IT := 3 * Clock.HOUR   # waited for the healer this long with what they owe, they leave it at the healer's home
const NO_WAY := "cure_no_way"  # a person's ai: when they will think of setting out again
const VAIN_DAYS := 3           # gone for nothing (nobody could see to them, or not without pay): it is this long before they try again...
const VAIN_SET := 30           # ...and this long for an old hurt, which won't kill them
const MIDDLE := 12             # tiles from a village's middle that open ground is looked for
const SCORE := 0.9             # above the day's work and most needs; below a fight, and a body need near killing
const STAY_SCORE := 0.55       # lying there: above the day's work, below a need that bites
const ROAD := 1.3              # a way is this much longer than the line between
const NEAR := 2                # tiles: with the healer
const WAIT_DAYS := 2           # there with nobody to see to them: they go home
const MOST_DAYS := 20          # and no cure keeps anyone longer than this
const FOOD_DAYS := 2.0         # food taken for the road
const FED := 60.0              # fed enough to set out over an old hurt
const HOURS := 2.0             # a healer's hours on a simple case...
const HOURS_HARD := 6.0        # ...one that takes a practised healer...
const HOURS_KNIT := 12.0       # ...and a hurt knitted, which they bear for days after
const TAKES_AT := 0.0
const CARING := 1.0
const GREEDY := -1.5
const PER_REGARD := 25.0
const HUNGRY_HOME := -1.0      # a healer whose own household is short weighs it this much
const YEAR_UNPAID := 15.0      # what a debt left a year costs, in the healer's eyes
const NONE := {}


static func of(e) -> Dictionary:
	return e.ai.get(KEY, NONE)


## The village whose sick `e` lies among now ("" for none): it beds and feeds them.
static func at(e) -> String:
	var c: Dictionary = e.ai.get(KEY, NONE)
	return String(c.to) if String(c.get("stage", "")) == "in" else ""


# --- who goes ---------------------------------------------------------------------------------------------------

## Once a game hour (Groups.hour), live.
static func hour(world, defs) -> void:
	if world.skipping or not world.dreaming.is_empty():
		return
	var h := Clock.hour(world.time)
	var light: bool = Clock.daylight(world.time, defs.config.calendar) > 0.0   # (nobody ill sets out in the dark)
	for e in world.living_people():
		if e.ai.has(KEY):
			_still(world, defs, e)
			continue
		if e.conditions.is_empty() and e.injuries.is_empty():
			if h == 6 and e.ai.has(OWES):
				_debt(world, defs, e)
			continue
		if e.id == world.pc or not light or not _could_go(world, defs, e):
			continue
		if e.ai.has(NO_WAY):
			if world.time < int(e.ai[NO_WAY]):
				continue
			e.ai.erase(NO_WAY)
		var go := weigh(world, defs, e, h == 6 or h == 8)
		if not go.is_empty():
			set_out(world, defs, e, go)


## A day of a skip (Groups.day): there is no road to walk, so whoever would go is there, seen to, and home, if they
## would have been in time.
static func day(world, defs) -> void:
	for e in world.living_people():
		if not e.ai.has(KEY):
			if e.id == world.pc or not _could_go(world, defs, e):
				continue
			if e.conditions.is_empty() and e.injuries.is_empty():
				if not e.ai.has(OWES):
					continue
				_debt(world, defs, e)   # (what they owe is carried over in a skip too)
				if not e.ai.has(KEY):
					continue
			elif world.time < int(e.ai.get(NO_WAY, 0)):
				continue
			else:
				var go := weigh(world, defs, e, true)
				if go.is_empty():
					continue
				set_out(world, defs, e, go)
		var c: Dictionary = e.ai[KEY]
		var h = world.entities.get(int(c.h))
		if not c.has("seen") and String(c.stage) != "home" and h != null and h.alive and h.id != world.pc:
			c["stage"] = "in"
			if not c.has("w"):
				c["w"] = roundi(_price(world, defs, String(c.why), e))
			_seen_to(world, defs, h, e, true)
		if not c.has("seen") and String(c.why) != "owes":
			_in_vain(world, e)
		if e.pos != null:
			var area := Places.home_area(world, e)
			var spot := Places.free_beside(world, Rect2i(area.get_center(), Vector2i.ONE), e.pos) if area.size != Vector2i.ZERO else Vector2i(-1, -1)
			if spot.x >= 0:
				e.pos = spot
		e.ai.erase(KEY)
		e.ai.erase("guest_bed")


static func _could_go(world, defs, e) -> bool:
	if e.kind != "person" or e.pos == null or e.in_break or e.hostile or e.ai.has("undead") or not e.combat.is_empty() or Disease.bedridden(defs, e):
		return false
	var home := Places.home_id(world, e)
	return home != "" and not Places.is_group_home(home) and world.place_ids.has(home) and Lazy.l("res://sim/systems/trouble.gd")._grown(world, defs, e) \
			and not Lazy.l("res://sim/systems/surplus.gd").BUSY.any(func(k): return e.ai.has(k)) and not e.ai.has("trip")


## Where `e` would go to be treated, {to, h, why, hours}, or {} to stay. `old`: an old hurt is thought of too.
static func weigh(world, defs, e, old := false) -> Dictionary:
	var home := Places.home_id(world, e)
	var left := INF      # hours the most pressing has
	var level := 1.0
	for c in Disease.treatable(world, defs, e):
		var d: Dictionary = defs.get_def("diseases", c.id)
		var h: float = (float(d.treat_within_days) * Clock.DAY - float(world.time - int(c.since))) / Clock.HOUR
		if h < left:
			left = h
			level = Disease.level_for(d)
	for inj in Injuries.treatable(world, defs, e):
		var d: Dictionary = defs.get_def("injuries", inj.id)
		var h: float = (float(d.treat_within_hours) * (2.0 if int(inj.get("kept", 0)) > 0 else 1.0) * Clock.HOUR - float(world.time - int(inj.since))) / Clock.HOUR
		if h < left:
			left = h
			level = Disease.level_for(d)
	var why := "ill"
	if left == INF:
		if not old or not e.conditions.is_empty() or Injuries.set_in(world, defs, e).is_empty() or float(e.needs.get("food", 100.0)) < FED:
			return NONE
		why = "set"
	var folk := Places.members(world, home)
	if folk.any(func(m): return m != e and m.alive and _heals(defs, m, why, level)):
		return NONE   # (somebody at home sees to it)
	var Seek = Lazy.l("res://sim/systems/seek.gd")
	var pace := float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e))
	var from := Places.area(world, home).get_center()
	var ways: Dictionary = Lazy.l("res://sim/systems/whereabouts.gd").reachable(world, defs, e)
	var best := {}
	for m in world.living_people():
		if m == e or m.kind != "person" or not _heals(defs, m, why, level) or m.hostile or m.in_break:
			continue
		var to := Places.home_id(world, m)
		if to == "" or to == home or not world.place_ids.has(to) or not ways.has(to) or Places.is_group_home(to) or m.ai.has("trip") or m.ai.has("abroad"):
			continue
		var hours: float = Vector2(from).distance_to(Vector2(Places.area(world, to).get_center())) * ROAD / maxf(1.0, pace)
		if hours > left or (not best.is_empty() and (hours > float(best.hours) or (hours == float(best.hours) and m.id > int(best.h)))):
			continue
		if Social.opinion(world, e.id, m.id) <= Seek.REFUSE_AT or Social.opinion(world, m.id, e.id) <= Seek.REFUSE_AT or not Seek.heard(world, defs, folk, m, "medicine", e):
			continue
		best = {"to": to, "h": int(m.id), "why": why, "hours": hours}
	return best


## Whether `m` could do it: treat a case that takes `level`, or knit a hurt that set.
static func _heals(defs, m, why: String, level: float) -> bool:
	if why == "set":
		return Lazy.l("res://sim/systems/magic.gd").spell_with(defs, m, "knit") != "" and Injuries.sympathy(m).is_empty()   # (not while they bear somebody else's)
	return float(m.skills.get("medicine", 0.0)) >= level


static func set_out(world, defs, e, go: Dictionary) -> void:
	if e.tier == 3:
		Lazy.l("res://sim/systems/tier3.gd").lift_one(world, defs, e)
	if e.action != null:
		e.action = null
	var home := Places.area(world, Places.home_id(world, e))
	if String(go.why) != "owes":
		_pack(world, defs, e, home, _price(world, defs, String(go.why), e))
	e.ai[KEY] = {"to": String(go.to), "h": int(go.h), "stage": "go", "t": world.time, "why": String(go.why)}
	e.ai["next_think"] = 0
	world.record("went_to_heal", [e.id, int(go.h)], {"place": String(go.to), "why": String(go.why)}, _players(world, e, String(go.to)))


static func _players(world, e, to: String) -> bool:
	var mine := Places.home_id(world, world.pc_entity()) if world.pc_entity() != null else ""
	return mine != "" and mine in [to, Places.home_id(world, e)]


## Food for the road, and coin toward the price, out of the household's stores.
static func _pack(world, defs, e, home: Rect2i, price: float) -> void:
	var T = Lazy.l("res://sim/systems/trade.gd")
	var coin: String = Lazy.l("res://sim/systems/rounds.gd")._coin(defs)
	if coin != "":
		var want := ceili(price / maxf(0.01, T.base_worth(defs, coin))) - Inventory.count(e.inventory, coin)
		if want > 0:
			Places.fetch_at(world, defs, home, coin, want, e.inventory)
	var need: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs) * FOOD_DAYS
	for st in e.inventory:
		need -= float(defs.get_def("items", String(st.item)).get("properties", NONE).get("nutrition", 0.0)) * float(st.qty)
	if need <= 0.0:
		return
	for s in Places.stores(world, defs, home):
		for st in s.storage.duplicate():
			var d: Dictionary = defs.get_def("items", String(st.item))
			var n := float(d.get("properties", NONE).get("nutrition", 0.0))
			if n <= 0.0 or need <= 0.0 or "seed" in d.get("tags", []):
				continue
			var got := int(Inventory.move(s.storage, e.inventory, String(st.item), mini(int(st.qty), ceili(need / n))).qty)
			need -= n * got


# --- the road, and the stay ---------------------------------------------------------------------------------------

static func _healer(world, c: Dictionary):
	var h = world.entities.get(int(c.h))
	return h if h != null and h.alive and h.pos != null and Places.home_id(world, h) == String(c.to) else null


## Each hour of it, in either tier: over when they are well, when nobody there can help, or when it has gone on too long.
static func _still(world, defs, e) -> void:
	var c: Dictionary = e.ai[KEY]
	if e.ai.has("undead") or not e.alive or Places.home_id(world, e) in ["", String(c.to)]:
		e.ai.erase(KEY)   # (they came to live there: they are home)
		return
	if String(c.stage) == "home":
		if Places.area(world, Places.home_id(world, e)).grow(NEAR).has_point(e.pos) or e.tier == 3:
			e.ai.erase(KEY)
		return
	if String(c.stage) == "go":
		if world.time - int(c.t) > WAIT_DAYS * Clock.DAY or not world.place_ids.has(String(c.to)):
			c["stage"] = "home"
			_in_vain(world, e)
		return
	if String(c.why) == "owes":   # (come to pay: into the healer's hands, or after a while left at their home)
		if world.time - int(c.in) >= LEAVE_IT:
			var h = world.entities.get(int(c.h))
			if h != null and h.alive:
				_settle(world, defs, h, e)
			c["stage"] = "home"
			e.ai["next_think"] = 0
		return
	if c.has("seen") and not Disease.treatable(world, defs, e).is_empty():
		c.erase("seen")   # (something else has laid them low while they lay there)
		c["in"] = world.time
	if _well(world, defs, e):
		world.record("went_home_well", [e.id, int(c.h)], {"place": String(c.to)}, _players(world, e, String(c.to)))
		c["stage"] = "home"
	elif world.time - int(c.t) > MOST_DAYS * Clock.DAY or (not c.has("seen") and world.time - int(c.in) > WAIT_DAYS * Clock.DAY):
		c["stage"] = "home"
		if not c.has("seen"):
			_in_vain(world, e)
	if String(c.stage) == "home":
		e.ai.erase("guest_bed")
		e.ai["next_think"] = 0


## They came for nothing, and remember it. (In two made worlds of two years people walked 385 times to have old hurts
## knitted, and two were: the healer hadn't it in them, and they set out again the morning they got home.)
static func _in_vain(world, e) -> void:
	e.ai[NO_WAY] = world.time + (VAIN_SET if String(e.ai[KEY].why) == "set" else VAIN_DAYS) * Clock.DAY


static func _well(world, defs, e) -> bool:
	return e.conditions.is_empty() and Injuries.treatable(world, defs, e).is_empty() and (String(e.ai[KEY].why) != "set" or Injuries.set_in(world, defs, e).is_empty())


## Where they go now: the healer, once in their village; else the village; else home. Null to stay as they are.
static func _mind(world, defs, e) -> Variant:
	var c: Dictionary = e.ai[KEY]
	var area := Places.area(world, String(c.to)) if String(c.stage) != "home" else Places.home_area(world, e)
	if area.size == Vector2i.ZERO:
		e.ai.erase(KEY)
		return null
	if String(c.stage) == "home":
		if area.grow(NEAR).has_point(e.pos):
			e.ai.erase(KEY)
			return null
	elif String(c.stage) == "go" and area.grow(NEAR).has_point(e.pos):
		c["stage"] = "in"
		c["in"] = world.time
		c["w"] = roundi(_price(world, defs, String(c.why), e))
		world.record("came_to_heal", [e.id, int(c.h)], {"place": String(c.to), "why": String(c.why)}, _players(world, e, String(c.to)))
	if String(c.stage) == "in":
		if c.has("seen"):
			return null
		var h = _healer(world, c)
		if h == null or not area.grow(NEAR).has_point(h.pos):
			h = _another(world, defs, c, e)
		if h == null or (h.action != null and h.action.type == "sleep"):
			return null
		var Seek = Lazy.l("res://sim/systems/traits.gd")
		if Seek.at_door(world, defs, e, h):   # (beside them, or at the wall of a home shut to them)
			_seen_to(world, defs, h, e)
			return null
		return Seek.door(world, defs, h, e.pos)
	return _outdoors(world, area.get_center())


## The open ground nearest the middle of a village: in many, somebody's hut stands there, and its door may be shut.
static func _outdoors(world, at: Vector2i) -> Vector2i:
	for r in range(0, MIDDLE + 1):
		for y in range(at.y - r, at.y + r + 1):
			for x in range(at.x - r, at.x + r + 1):
				var p := Vector2i(x, y)
				if maxi(absi(x - at.x), absi(y - at.y)) == r and world.map.walkable(p) and world.structure_at(p) == null:
					return p
	return at


## Somebody else of the village who can do it, the one they came for being away.
static func _another(world, defs, c: Dictionary, e):
	var level := 1.0
	for x in Disease.treatable(world, defs, e):
		level = maxf(level, Disease.level_for(defs.get_def("diseases", x.id)))
	for x in Injuries.treatable(world, defs, e):
		level = maxf(level, Disease.level_for(defs.get_def("injuries", x.id)))
	var area := Places.area(world, String(c.to)).grow(NEAR)
	for m in Places.members(world, String(c.to)):
		if m.alive and m.pos != null and not m.in_break and area.has_point(m.pos) and _heals(defs, m, String(c.why), level):
			c["h"] = int(m.id)
			return m
	return null


## AI._choose: on the road, or waiting to be seen to. Once seen to, they rest and eat as the sick do at home.
static func option(world, defs, e) -> Dictionary:
	var c: Dictionary = e.ai[KEY]
	if e.in_break:
		return NONE
	if String(c.stage) == "in" and c.has("seen"):
		return {"name": KEY, "score": STAY_SCORE}
	if Clock.daylight(world.time, defs.config.calendar) <= 0.0 and String(c.stage) != "go" and float(e.needs.get("rest", 100.0)) < 85.0:
		return {"name": KEY, "score": 0.3}
	return {"name": KEY, "score": SCORE}


## Seen to: in a cot, a guest's bed, or by the nearest fire, asleep when it's night or they are tired.
static func _lie(world, defs, e) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var bed: Vector2i = _bed(world, defs, e)
	if bed.x < 0:
		bed = Places.warm_spot(world, defs, e, Lazy.l("res://sim/systems/buildings.gd").care_area(world, e))
	if e.pos != bed and world.map.walkable(bed) and AI._walk(world, defs, e, bed):
		return
	if float(e.needs.get("rest", 100.0)) < (85.0 if Clock.daylight(world.time, defs.config.calendar) <= 0.0 or Disease.bedridden(defs, e) else 40.0):
		AI._do(world, defs, e, {"type": "sleep"})
		return
	e.ai["next_think"] = world.time + 20 * 60


static func _bed(world, defs, e) -> Vector2i:
	var bed: Vector2i = Lazy.l("res://sim/systems/buildings.gd").sickbed(world, defs, e)
	return bed if bed.x >= 0 else Lazy.l("res://sim/systems/hospitality.gd").guest_bed(world, defs, e)


static func act(world, defs, e) -> void:
	if at(e) != "" and e.ai[KEY].has("seen"):
		_lie(world, defs, e)
		return
	var to = _mind(world, defs, e)
	if to == null:
		e.ai["next_think"] = world.time + 10 * 60
		return
	if to == e.pos:
		e.ai["next_think"] = world.time + 5 * 60
		return
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var kept: bool = AI.kept_from(world, defs, to)   # (asked first: the walk refused forgets it)
	if (to.x < 0 or not AI._walk(world, defs, e, to)) and not kept:
		e.ai.erase(KEY)   # (no way there: their own days bring them home, and they don't try it again today)
		e.ai[NO_WAY] = world.time + Clock.DAY
	e.ai["next_think"] = world.time + 5 * 60


## An hour of it out of the player's sight (Tiers.step). True when the hour went on it.
static func hour_away(world, defs, e) -> bool:
	if e.pos == null or e.id == world.pc:
		return false
	_eat(world, defs, e)
	var to = _mind(world, defs, e)
	if not e.ai.has(KEY):
		return false
	var c: Dictionary = e.ai[KEY]
	if String(c.stage) == "in":
		if to != null and to.x >= 0:   # (out of sight, the village is small: they are beside the healer within the hour)
			e.pos = to
			_mind(world, defs, e)
		if Clock.daylight(world.time, defs.config.calendar) <= 0.0 or Disease.bedridden(defs, e):
			var bed := _bed(world, defs, e)
			if bed.x >= 0:
				e.pos = bed
			if float(e.needs.get("rest", 100.0)) < 85.0:
				Lazy.l("res://sim/systems/sleep.gd").start(world, e, false)
				e.t2["activity"] = "sleep"
				return true
		e.t2["activity"] = "rest"
		return true
	if to != null:
		e.pos = Lazy.l("res://sim/systems/raids.gd")._toward(world, e.pos, to, Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e), defs)
	e.t2["activity"] = "travel"
	return true


## Out of sight, hungry or thirsty: from the village that has them in, else what they carry; water is by every road.
static func _eat(world, defs, e) -> void:
	var Host = Lazy.l("res://sim/systems/hospitality.gd")
	var Commands = Lazy.l("res://sim/core/commands.gd")
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if d.change.driver != "constant" or float(e.needs[id]) >= 60.0:
			continue
		var prop := String(d.get("satisfied_by", ""))
		if prop == "hydration":
			e.needs[id] = 100.0
			continue
		var shared = Host.store_for(world, defs, e, prop)
		if shared != null:
			var by := Places.beside(world, defs, shared, e.pos)
			if by.x >= 0:
				e.pos = by
		Commands.apply(world, defs, {"type": "satisfy", "need": id, "who": e.id, "ai": true})


# --- seen to ------------------------------------------------------------------------------------------------------

## What it costs, in worth.
static func _price(world, defs, why: String, e) -> float:
	var hours := HOURS_KNIT if why == "set" else HOURS
	if why != "set":
		for c in Disease.treatable(world, defs, e):
			hours = maxf(hours, HOURS_HARD if Disease.level_for(defs.get_def("diseases", c.id)) > 1.0 else HOURS)
		for c in Injuries.treatable(world, defs, e):
			hours = maxf(hours, HOURS_HARD if Disease.level_for(defs.get_def("injuries", c.id)) > 1.0 else HOURS)
	return hours * float(Lazy.l("res://sim/systems/escort.gd").rate(world, defs))


## Whether `h` treats `e` with the pay short: [yes, how much they lean to it].
static func takes(world, defs, h, e) -> Array:
	var v: float = float(Social.opinion(world, h.id, e.id)) / PER_REGARD
	for t in Lazy.l("res://sim/systems/traits.gd").of(defs, h):
		v += {"caring": CARING, "greedy": GREEDY}.get(String(t), 0.0)
	var home := Places.home_id(world, h)
	if Lazy.l("res://sim/systems/covenant.gd").keeps(world, defs, h, "turn_away"):   # "no one sick is turned away"
		return [true, maxf(v, TAKES_AT)]
	if Lazy.l("res://sim/systems/gods.gd").of(h) == "mender":   # (and the Mender minds it)
		v += CARING
	if float(Places.food_days(world, defs, home, Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)).days) < float(Lazy.l("res://sim/systems/hospitality.gd").FOOD_LOW):
		v += HUNGRY_HOME
	return [v >= TAKES_AT, v]


static func _seen_to(world, defs, h, e, far := false) -> void:
	var c: Dictionary = e.ai[KEY]
	if String(c.why) == "owes":
		_settle(world, defs, h, e)
		c["stage"] = "home"
		return
	if h.id == world.pc:
		return   # (the player does it by hand: Talk, then Treat; `seen` is read off them)
	var price := float(c.get("w", 0))
	var paid := _pay(world, defs, h, e, price)
	if paid < price * 0.99 and not bool(takes(world, defs, h, e)[0]):
		_give_back(world, h, e, c)
		world.record("healer_wanted_pay", [e.id, h.id], {"place": String(c.to)}, _players(world, e, String(c.to)))
		Lazy.l("res://sim/systems/covenant.gd").act(world, defs, h, "turn_away")
		c["stage"] = "home"
		_in_vain(world, e)
		e.ai["next_think"] = 0
		return
	var did := ""
	if String(c.why) == "set":
		var Magic = Lazy.l("res://sim/systems/magic.gd")
		did = Magic.cast(world, defs, h, Magic.spell_with(defs, h, "knit"), e, null, true)
		if did == "" and Magic.went_awry:   # (the land is too sore for it here: paid for, and nothing done)
			_give_back(world, h, e, c)
			c["stage"] = "home"
			_in_vain(world, e)
			return
		if did != "":
			_give_back(world, h, e, c)
			return   # (they try again when the healer has it in them)
	else:
		did = Injuries.treat(world, defs, h, e, far)
	c["seen"] = 1
	if did != "":
		c["stage"] = "home" if e.conditions.is_empty() else "in"   # (too late for it: they lie up there if they are ill)
		return
	_squared(world, defs, h, e, price, paid)


## Coin out of their pack, to the worth of `price`, to the healer. What was paid.
static func _pay(world, defs, h, e, price: float) -> float:
	var T = Lazy.l("res://sim/systems/trade.gd")
	var coin: String = Lazy.l("res://sim/systems/rounds.gd")._coin(defs)
	if coin == "":
		return 0.0
	var each := maxf(0.01, float(T.base_worth(defs, coin)))
	var n := mini(Inventory.count(e.inventory, coin), ceili(price / each))
	if n <= 0:
		return 0.0
	Inventory.move(e.inventory, h.inventory, coin, n)
	if e.ai.has(KEY):
		e.ai[KEY]["gave"] = n
	return n * each


static func _give_back(world, h, e, c: Dictionary) -> void:
	if int(c.get("gave", 0)) > 0:
		Inventory.move(h.inventory, e.inventory, Lazy.l("res://sim/systems/rounds.gd")._coin(world._defs), int(c.gave))
	c.erase("gave")


## The player treated somebody who came for it (Commands `treat`): they pay as they would anyone. Whether they had come.
static func player_did(world, defs, pc, e) -> bool:
	if at(e) == "" or e.ai[KEY].has("seen"):
		return false
	e.ai[KEY]["seen"] = 1
	_squared(world, defs, pc, e, float(e.ai[KEY].get("w", 0)))
	return true


## What `h` of another village asks of the player for treating them, in coin: 0 from a friend, or one of their own home.
static func asks_coin(world, defs, h, pc) -> int:
	var home := Places.home_id(world, h)
	var coin: String = Lazy.l("res://sim/systems/rounds.gd")._coin(defs)
	if coin == "" or home == "" or home == Places.home_id(world, pc) or not Social.bonds_between(world, h.id, pc.id).is_empty():
		return 0
	return maxi(1, ceili(_price(world, defs, "ill", pc) / maxf(0.01, float(Lazy.l("res://sim/systems/trade.gd").base_worth(defs, coin)))))


## The player asks `h` to treat them (Requests `treat`), and pays, or owes: "" or why not.
static func treats_player(world, defs, h, pc) -> String:
	var price := asks_coin(world, defs, h, pc)
	var coin: String = Lazy.l("res://sim/systems/rounds.gd")._coin(defs)
	var have: int = Inventory.count(pc.inventory, coin) if coin != "" else 0
	if have < price and (pc.ai.has(OWES) or not bool(takes(world, defs, h, pc)[0])):
		return "%s wants paying first: %d coin." % [h.name, price]
	var why := Injuries.treat(world, defs, h, pc)
	if why != "" or price <= 0:
		return why
	var paid := mini(have, price)
	if paid > 0:
		Inventory.move(pc.inventory, h.inventory, coin, paid)
	Social.shift(world, pc.id, h.id, Injuries.THANKS_PATIENT)
	if paid < price:
		pc.ai[OWES] = {"h": int(h.id), "to": Places.home_id(world, h), "w": roundi((price - paid) * float(Lazy.l("res://sim/systems/trade.gd").base_worth(defs, coin))), "t": world.time}
	world.record("healed_visitor", [pc.id, h.id], {"place": Places.home_id(world, h), "paid": paid, "owes": price - paid}, true)
	return ""


## What the player owes `h`, in coin.
static func owed_coin(defs, h, pc) -> int:
	var o: Dictionary = pc.ai.get(OWES, NONE)
	if o.is_empty() or int(o.h) != h.id:
		return 0
	return maxi(1, ceili(float(o.w) / maxf(0.01, float(Lazy.l("res://sim/systems/trade.gd").base_worth(defs, Lazy.l("res://sim/systems/rounds.gd")._coin(defs))))))


## Command `pay_healer {of}`.
static func player_pays(world, defs, pc, h) -> String:
	var n := owed_coin(defs, h, pc) if h != null else 0
	var coin: String = Lazy.l("res://sim/systems/rounds.gd")._coin(defs)
	if n <= 0:
		return "You owe them nothing."
	if h.pos == null or maxi(absi(h.pos.x - pc.pos.x), absi(h.pos.y - pc.pos.y)) > NEAR:
		return "Walk over first."
	if Inventory.count(pc.inventory, coin) < n:
		return "You need %d coin." % n
	Inventory.move(pc.inventory, h.inventory, coin, n)
	pc.ai.erase(OWES)
	Social.shift(world, h.id, pc.id, KEPT)
	world.record("healer_paid", [pc.id, h.id], {"place": Places.home_id(world, h), "items": {coin: n}}, true)
	return ""


## Treated: thanks, the pay, and the rest owed.
static func _squared(world, defs, h, e, price: float, paid := -1.0) -> void:
	if paid < 0.0:
		paid = _pay(world, defs, h, e, price)
	e.ai[KEY].erase("gave")
	Social.shift(world, e.id, h.id, Injuries.THANKS_PATIENT)
	world.record("healed_visitor", [e.id, h.id], {"place": String(e.ai[KEY].to), "paid": roundi(paid), "owes": maxi(0, roundi(price - paid))}, _players(world, e, String(e.ai[KEY].to)))
	if paid < price * 0.99:
		e.ai[OWES] = {"h": int(h.id), "to": String(e.ai[KEY].to), "w": roundi(price - paid), "t": world.time}


# --- what is owed ---------------------------------------------------------------------------------------------------

## Each morning, of one who owes: carried over once the household has the coin for it, or, with plenty of food, that.
static func _debt(world, defs, e) -> void:
	var o: Dictionary = e.ai[OWES]
	var h = world.entities.get(int(o.h))
	if h == null or not h.alive or Places.home_id(world, h) != String(o.to) or Places.home_id(world, e) == String(o.to):
		e.ai.erase(OWES)
		return
	if world.time - int(o.t) > Clock.year_seconds(defs.config.calendar):
		Social.shift(world, h.id, e.id, -YEAR_UNPAID)
		world.record("healer_unpaid", [h.id, e.id], {"place": String(o.to)}, world.pc in [h.id, e.id])
		e.ai.erase(OWES)
		return
	if e.id == world.pc:
		return   # (the player pays by hand: Talk)
	if not _could_go(world, defs, e) or Clock.season(world.time, defs.config.calendar) == "winter":
		return
	var home := Places.home_id(world, e)
	var goods := _can_spare(world, defs, home, float(o.w))
	if goods.is_empty():
		return
	for item in goods:
		Places.fetch_at(world, defs, Places.area(world, home), String(item), int(goods[item]), e.inventory)
	set_out(world, defs, e, {"to": String(o.to), "h": int(o.h), "why": "owes"})
	e.ai[KEY]["with"] = goods


## Coin to the worth of `w` in the household's stores, else food past what it keeps: {item: qty}, {} for neither.
static func _can_spare(world, defs, home: String, w: float) -> Dictionary:
	var T = Lazy.l("res://sim/systems/trade.gd")
	var area := Places.area(world, home)
	var coin: String = Lazy.l("res://sim/systems/rounds.gd")._coin(defs)
	if coin != "":
		var n := ceili(w / maxf(0.01, T.base_worth(defs, coin)))
		if Places.count_at(world, defs, area, coin) >= n:
			return {coin: n}
	if float(Lazy.l("res://sim/systems/services.gd").spare_of(world, defs, home)) <= 0.0:
		return {}
	var best := ""
	var most := 0
	for s in Places.stores(world, defs, area):
		for st in s.storage:
			var d: Dictionary = defs.get_def("items", String(st.item))
			if float(d.get("properties", NONE).get("nutrition", 0.0)) > 0.0 and not "seed" in d.get("tags", []) and int(st.qty) > most:
				most = int(st.qty)
				best = String(st.item)
	var want := ceili(w / maxf(0.01, T.base_worth(defs, best))) if best != "" else 0
	return {best: want} if best != "" and want * 4 <= most else {}


static func _settle(world, defs, h, e) -> void:
	var got := {}
	var there := Places.area(world, String(e.ai[KEY].to))
	var met: bool = h.pos != null and e.pos != null and Lazy.l("res://sim/systems/traits.gd").at_door(world, defs, e, h)
	for item in e.ai[KEY].get("with", NONE):
		var st = null if met else Places.store_for(world, defs, h, there, String(item))   # (where it is kept: not a granary's for plums)
		var n := int(Inventory.move(e.inventory, st.storage if st != null else h.inventory, String(item), int(e.ai[KEY].with[item])).qty)
		if n > 0:
			got[item] = n
	e.ai.erase(OWES)
	Social.shift(world, h.id, e.id, KEPT)
	world.record("healer_paid", [e.id, h.id], {"place": String(e.ai[KEY].to), "items": got}, world.pc in [h.id, e.id])

const KEPT := 6.0       # a debt paid, to the healer
