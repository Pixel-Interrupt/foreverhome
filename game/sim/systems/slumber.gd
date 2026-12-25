extends RefCounted
## 0.70 (the designer: "animals sleep at night, if they don't already"; "sleeping animals are
## then easier prey for predators and hunters"): wild and feral beasts sleep. Kept animals keep
## their own nights (a cat dens in a hut, 0.57: Livestock._to_den; a companion lies by its
## person), so this is for the beasts nobody keeps: the wild kinds and the herds gone feral.
##
## When (`sleeps`, data; Vocab.ANIMAL_SLEEP): "night", from dusk to dawn (Clock.daylight 0: the
## season's sunset half an hour gone to half an hour before sunrise); "day", lying up through the
## middle of a full day (DAY_FROM..DAY_UNTIL) and only when fed (a hungry hunter hunts, day or
## night); "never". Absent, a hostile kind (a wolf) is "day" and the rest "night", so a kind added
## later sleeps without naming it here.
##
## The state is stored, not worked out: `ai.asleep` (the time it lay down) while it sleeps, and
## `ai.woke` (the time it was woken) after a disturbance, so it stays up for WAKEFUL. Whole
## numbers in `ai`: no format change. Every tier keeps it:
##  - the bubble, a minute at a time (`settle`, from Animals._think and Feral.ai_tick): lies down
##    when due (a feral one once it has huddled with its herd), lies still while asleep, and is
##    woken by someone coming near on foot (`stirred`: a third of how near it would startle,
##    less for a hunter) or by its herd's alarm (Herds.alarm). Not by a wolf creeping up.
##  - away (Feral.hour, the hourly tier for herds out of sight) and the day step (Feral.day):
##    `settle_away`, by the clock alone.
##  - tier 3 has no wild or feral animals (ferals have no place; wild game exists only in the bubble).
##
## Asleep, it is easier prey (`caught`, from Combat.engage): attacked, it wakes a round late (its
## first round is lost: `combat.next`) and for that round it is a sitting target (`combat.dozy_until`:
## Combat.evasion, no dodging, and a little easier still). Wolves go for sleepers first (Animals._nearest_prey).

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const DAY_FROM := 11       # a fed hunter lies up from (on a day of full light)
const DAY_UNTIL := 16      # ...to
const WAKEFUL := 3600      # seconds a woken beast stays up before it will lie down again
const STIR_SHARE := 3      # it wakes to someone on foot within a third of its startle reach
const DOZY_EASE := 0.1     # off a sleeper's evasion (below none) for the round it lies dazed
const NONE := {}


## Whether this beast is one that sleeps by this system (wild or feral, alive, nobody's, no companion).
static func sleeper(defs, e) -> bool:
	if e == null or e.kind != "animal" or not e.alive or int(e.owner) >= 0 or e.ai.has("undead"):
		return false
	if e.persistent and not e.ai.has("range"):
		return false   # a companion (0.31): it lies by its person
	return kind_sleeps(defs, String(e.animal)) != "never"


## When a kind sleeps: its data's `sleeps`, else "day" for a hunter and "night" for the rest.
static func kind_sleeps(defs, kind: String) -> String:
	if not defs.has("animals", kind):
		return "never"
	var d: Dictionary = defs.get_def("animals", kind)
	return String(d.get("sleeps", "day" if bool(d.get("hostile", false)) else "night"))


## Whether it is its time to sleep now (the clock, and for a hunter its belly), disturbance aside.
static func due(world, defs, e) -> bool:
	if not sleeper(defs, e) or not world.arena.is_empty():
		return false   # (0.67.1: the Arena's beasts are there for the match, day or night)
	if e.ai.has("browse"):
		return false   # 0.94: come at dawn or dusk for a young planting (Wildlife.browsers_hour), it keeps awake for it
	var cal: Dictionary = defs.config.calendar
	match kind_sleeps(defs, String(e.animal)):
		"night":
			return Clock.daylight(world.time, cal) <= 0.0
		"day":
			var d: Dictionary = defs.get_def("animals", e.animal)
			if float(e.needs.get("food", 100.0)) < float(d.get("hunts_when_hungry_below", 0.0)) or e.ai.has("leaving"):
				return false
			var h := Clock.hour(world.time)
			return h >= DAY_FROM and h < DAY_UNTIL and Clock.daylight(world.time, cal) >= 1.0
	return false


static func asleep(e) -> bool:
	return e != null and e.kind == "animal" and e.alive and e.ai.has("asleep")


## Woken: up for WAKEFUL.
static func wake(world, e) -> void:
	if e.ai.has("asleep"):
		e.ai.erase("asleep")
		e.ai["woke"] = world.time


static func wakeful(world, e) -> bool:
	return e.ai.has("woke") and world.time - int(e.ai.woke) < WAKEFUL


## The bubble's minute: true while it is asleep (it lies still: the caller does nothing more).
## `ready`: it may lie down here now (a feral one huddled with its herd). Someone on foot near
## enough wakes it, and it goes about its business this minute.
static func settle(world, defs, e, ready := true) -> bool:
	if not e.combat.is_empty():
		e.ai.erase("asleep")
		return false
	if not due(world, defs, e) or wakeful(world, e):
		e.ai.erase("asleep")
		if e.ai.has("woke") and not wakeful(world, e):
			e.ai.erase("woke")
		return false
	if e.ai.has("asleep"):
		if stirred(world, defs, e) != null:
			wake(world, e)
			return false
		return true
	if not ready:
		return false
	e.ai["asleep"] = world.time
	return true


## Away (the hourly tier, the day step): asleep or not by the clock; nobody is about to wake it.
static func settle_away(world, defs, e) -> void:
	if due(world, defs, e) and not wakeful(world, e):
		if not e.ai.has("asleep"):
			e.ai["asleep"] = world.time
	else:
		e.ai.erase("asleep")
		if e.ai.has("woke") and not wakeful(world, e):
			e.ai.erase("woke")


## Someone on foot (or fighting) near enough to wake it, or null: a third of the reach at which
## it would startle awake (Animals.startle_reach: a hunter comes nearer), never under a tile.
## Someone standing still doesn't wake it.
static func stirred(world, defs, e):
	var Animals = Lazy.l("res://sim/systems/animals.gd")
	var sight := int(defs.get_def("animals", e.animal).sight)
	for o in world.living_people():
		if o.pos == null or o.tier != 1 or not o.alive:
			continue
		var moving: bool = (o.action != null and o.action.type == "walk") or not o.combat.is_empty()
		if not moving:
			continue
		var dd: int = maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y))
		if dd > sight:
			continue
		var reach: int = maxi(1, Animals.startle_reach(defs, sight, o, true) / STIR_SHARE)
		if dd <= reach:
			return o
	return null


## Combat.engage: a sleeper set upon wakes a round late, and lies dazed that round.
static func caught(world, defs, e) -> bool:
	if not asleep(e):
		return false
	wake(world, e)
	var r: int = int(defs.config.combat.round_seconds)
	e.combat["next"] = world.time + r
	e.combat["dozy_until"] = world.time + r
	world.record("caught_asleep", [e.id], {"animal": String(e.animal)}, false)
	return true


## Combat.evasion: a sleeper, or one just caught asleep, doesn't dodge.
static func dozy(world, e) -> bool:
	return asleep(e) or int(e.combat.get("dozy_until", 0)) > world.time


## Words for the screen ("" awake).
static func words(world, defs, e) -> String:
	if not asleep(e):
		return ""
	return "Asleep." if kind_sleeps(defs, String(e.animal)) == "night" else "Lying up, asleep."
