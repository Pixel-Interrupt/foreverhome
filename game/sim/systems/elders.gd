extends RefCounted
## Elders in a fight (0.72; the designer, of a 66-year-old who never fought: "yes, sliding age
## penalty"). Until now anyone past old age (`chronicle.old_age[0]`, by their people's lifespan)
## counted for nothing (`Threat.fighter` 0): never in the Arena, a sally, a levy or a home's strength.
## Now age takes its toll a year at a time from old age on, for everyone (the player too):
##  - Slower blows: the time between one blow or shot and the next x(1 + `strike_per_year` a year
##    past old age), to `strike_most` (Combat.strike_seconds with the striker).
##  - Fewer HP: a point of the most HP for every `hp_years_a_point` years past it, never below
##    `hp_least_share` of what they had (`day`, from Body.day: every tier, the day step too). The
##    points taken are kept on `ai.elder_hp` (whole number), so the most HP comes back exactly if
##    the rule ever eased; nothing else is changed.
## Their worth in a fight (`worth`, which Threat.fighter multiplies by) is the share of HP left over
## the slowing: about two-thirds at 66, a quarter at the floors. Willingness follows from it, as it
## always has (a band's keenness to go is its worth). Rates in config `combat.elders`; without it,
## nothing changes. Death of old age is Chronicle's and untouched.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const KEY := "elder_hp"
const NONE := {}


static func cfg(defs) -> Dictionary:
	return defs.config.combat.get("elders", NONE)


## Years past old age (in the people's own years: an elf's count slower), 0 for anyone younger,
## anything not a person, and the risen dead.
static func years_past(world, defs, e) -> float:
	if e == null or e.kind != "person" or e.ai.has("undead"):
		return 0.0
	var years := float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))
	var lifespan: float = Lazy.l("res://sim/systems/peoples.gd").lifespan(defs, e)
	return maxf(0.0, years / lifespan - float(defs.config.chronicle.old_age[0]))


## How much longer between `e`'s blows than a younger person's: 1 until old age.
static func slow(world, defs, e) -> float:
	var c := cfg(defs)
	if c.is_empty() or world == null:
		return 1.0
	var y := years_past(world, defs, e)
	if y <= 0.0:
		return 1.0
	return minf(float(c.get("strike_most", 1.0)), 1.0 + float(c.get("strike_per_year", 0.0)) * y)


## The HP points age takes from someone whose most HP, unaged, is `whole`.
static func hp_loss(world, defs, e, whole: int) -> int:
	var c := cfg(defs)
	if c.is_empty() or whole <= 1:
		return 0
	var y := years_past(world, defs, e)
	if y <= 0.0:
		return 0
	var most: int = maxi(0, whole - maxi(1, ceili(float(whole) * float(c.get("hp_least_share", 1.0)) - 1e-9)))
	return clampi(int(floor(y / maxf(0.1, float(c.get("hp_years_a_point", 1.0))))), 0, most)


## Their most HP as it would be without age.
static func whole_hp(e) -> int:
	return int(e.hp_max) + int(e.ai.get(KEY, 0))


## What age leaves of `e`'s worth in a fight: the share of HP left over the slowing (1 until old age).
static func worth(world, defs, e) -> float:
	var s := slow(world, defs, e)
	var whole := whole_hp(e)
	if whole <= 0:
		return 1.0 / s
	return (1.0 - float(hp_loss(world, defs, e, whole)) / float(whole)) / s


## Once a day (Body.day: live, the hourly and far tiers, the day step): the most HP follows age.
static func day(world, defs, e) -> void:
	if e.kind != "person":
		return
	var was := int(e.ai.get(KEY, 0))
	var whole := int(e.hp_max) + was
	var loss := hp_loss(world, defs, e, whole)
	if loss == was:
		return
	e.hp_max = whole - loss
	e.hp = mini(int(e.hp), int(e.hp_max))
	if loss > 0:
		e.ai[KEY] = loss
	else:
		e.ai.erase(KEY)
