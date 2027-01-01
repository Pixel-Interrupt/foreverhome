extends RefCounted
## 0.98: storms bite (the designer: "harsher storms (people go in, drenched warms slower)").
##
## Caught out in a storm, anyone gets drenched: `ai.drenched`, 0..FULL (a whole number: how soaked
## they are), rising SOAK_PER_HOUR an hour out in it, less the share their weatherproofing keeps off
## (the climate's `cover_per_proofing`, as the storm's chill reads it); none under a weatherproof
## roof. It dries by the hour: DRY_ROOF under a roof, DRY_FIRE more by a lit fire (its warmth
## where they stand), DRY_AIR out of doors in fair weather, nothing out in rain, snow, or the storm.
## While drenched, it feels DRENCH_C colder at the full soak (Needs.felt_temperature), and warmth
## comes back slower, down to (1 - SLOW) of its rate at the full soak (Needs.tick's exposure). With
## winter at -14..-5 and the storm's own 8 degrees, someone in their best clothes caught out with no
## cape loses warmth about twice as fast as on a dry winter day and is drained in some ten hours:
## a real danger, but an hour's walk home is not death. A cape (weatherproofing) keeps a share off.
##
## 1.6 (storm_by_nature; the designer: "timid people can sit out a storm even if they're not getting
## cold, normal people can handle a bit of rain, and tough [ones] wait until they're cold...
## Make it based on need, not on race"): who a storm drives in (`drives_in`) is their nature and their
## own warmth: the timid at once; most when soaked through they'd lose warmth in what they wear, or
## are chilled already; the tough (bold, or Willpower TOUGH) only once chilled, and out again once WARMED.
## Driven by: Warmth, and each one's own nature. Over-optimised: whoever never comes in from the wet
## is chilled, and the chilled fall ill.
##
## Villagers go in: in a storm, someone it drives in with a roof at home (their warm spot is under one) does no
## errand out of doors unless it can't wait (a need past its first stage, the fire, the goals that
## go out after dark: AI.storm_keeps_in, the 0.35 keep-in's way). The player is told on the warmth
## sheet and on the clock's line.
##
## Tier 1 only (and so the player always): out of the player's sight the hour's abstraction has
## people under their roofs, so a drenching there is dropped and none is taken on (nor in a skip).
## Ties and cost: the weather's sky and the storm's chill (systems/weather.gd), warmth's felt
## temperature and recovery (systems/needs.gd), the roof's weatherproofing as a worn building keeps
## it (Wear.property), a fire's warmth (World.warmth_at), the keep-in and the shelter (systems/ai.gd).
## Nothing on world.rng. Cost: two dictionary reads a person a minute while nobody is wet and the sky
## isn't a storm; a structure look and the pack's memo while it storms or someone is wet.

const Weather := preload("res://sim/systems/weather.gd")
const Lazy := preload("res://sim/core/lazy.gd")

const KEY := "drenched"
## 1.0 (the designer: "why am I drenched? It's sunny and 14c"): the part of a point the last minutes
## left, in thousandths. A minute's drying out of doors is a sixth of a point and under a roof a third,
## and rounding the level to a whole point every minute put it straight back: only a fire (a whole
## point a minute) ever dried anyone. Carried here, the drying adds up as it says.
const PART := "drench_part"
const FULL := 100
const SOAK_PER_HOUR := 120.0   # out in a storm with nothing keeping it off: drenched in half an hour
const DRY_ROOF := 20.0         # an hour under a roof (five hours from drenched)
const DRY_FIRE := 40.0         # and more by a lit fire (about two hours by a hearth indoors)
const DRY_AIR := 10.0          # an hour out of doors in fair weather
const DRENCH_C := 6.0          # it feels this much colder at the full soak
const SLOW := 0.75             # warmth comes back at (1 - SLOW) of its rate at the full soak
const DRENCHED_AT := 50        # at or above: "Drenched"; below: "Damp"
const NONE := {}


static func level(e) -> int:
	return int(e.ai.get(KEY, 0))


## 0..1: how soaked.
static func share(e) -> float:
	return clampf(float(e.ai.get(KEY, 0)) / float(FULL), 0.0, 1.0)


## Whether `pos` is under a roof that keeps the weather off (a worn roof as it stands).
static func roofed(world, defs, pos) -> bool:
	if pos == null:
		return false
	var s = world.structure_at(pos)
	return s != null and Lazy.l("res://sim/systems/needs.gd")._property_of(defs, s, "weatherproofing") > 0.0


static func storming(world) -> bool:
	return String(world.weather.get("sky", "fair")) == "storm"


const TOUGH := 12              # Willpower
const WARMED := 95.0           # warmth: the tough who came in chilled go out again from here

## Whether the storm blowing drives `e` in under a roof (or keeps them there).
static func drives_in(world, defs, e) -> bool:
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	if Traits.has(defs, e, "timid"):
		return true
	var warm := float(e.needs.get("warmth", 100.0))
	var d: Dictionary = defs.get_def("needs", "warmth")
	var chilled := float(d.stages[0].at_or_below)
	if warm <= chilled:
		return true
	if Traits.has(defs, e, "bold") or int(e.attributes.get("willpower", 10)) >= TOUGH:
		return warm < WARMED and roofed(world, defs, e.pos)
	return Lazy.l("res://sim/systems/needs.gd").felt_out(world, defs, e) - DRENCH_C < float(d.change.comfortable_c)


## The share of a storm's wet that `e`'s weatherproofing keeps off (0..1).
static func cover(defs, e) -> float:
	var per: float = float(defs.config.climate.get("weather", NONE).get("cover_per_proofing", 0.0))
	if per <= 0.0:
		return 0.0
	return minf(1.0, Lazy.l("res://sim/systems/needs.gd").carried_property(defs, e, "weatherproofing") * per)


## From Needs.tick, before the needs: soaked or dried over `seconds`.
static func tick(world, defs, e, seconds: int) -> void:
	var wet: bool = e.ai.has(KEY)
	if not wet and not storming(world):
		return
	if e.tier != 1 or world.skipping or e.pos == null or e.kind != "person" or e.ai.has("undead"):
		if wet:
			e.ai.erase(KEY)   # (out of sight: under their roofs; and a skip's days dry anyone)
			e.ai.erase(PART)
		return
	var hours := float(seconds) / 3600.0
	var lv := float(e.ai.get(KEY, 0)) + float(e.ai.get(PART, 0)) / 1000.0
	var roof := roofed(world, defs, e.pos)
	if storming(world) and not roof:
		lv += SOAK_PER_HOUR * (1.0 - cover(defs, e)) * hours
	else:
		var dry := 0.0
		if roof:
			dry += DRY_ROOF
		elif Weather.sky(world, defs) == "fair":
			dry += DRY_AIR
		if world.warmth_at(e.pos) > 0.0:
			dry += DRY_FIRE
		lv -= dry * hours
	lv = clampf(lv, 0.0, float(FULL))
	if lv <= 0.0:
		e.ai.erase(KEY)
		e.ai.erase(PART)
		return
	var n := int(floor(lv))
	e.ai[KEY] = n   # (0 while drying the last point: still damp)
	var part := int(round((lv - float(n)) * 1000.0))
	if part > 0:
		e.ai[PART] = part
	else:
		e.ai.erase(PART)


## Degrees colder it feels for being wet (Needs.felt_temperature).
static func chill_c(e) -> float:
	return DRENCH_C * share(e)


## What warmth's recovery is multiplied by (Needs.tick).
static func recover_mult(e) -> float:
	return 1.0 - SLOW * share(e)


## "Drenched" / "Damp" / "" (the clock's line).
static func word(e) -> String:
	var lv := level(e)
	if lv <= 0:
		return ""
	return "Drenched" if lv >= DRENCHED_AT else "Damp"


## The warmth sheet's line ("" when dry).
static func words(e) -> String:
	var w := word(e)
	if w == "":
		return ""
	return "%s: -%d°C, and warmth comes back at %d%% of its pace until dry (under a roof, quicker by a fire)." % [w, roundi(chill_c(e)), roundi(recover_mult(e) * 100.0)]
