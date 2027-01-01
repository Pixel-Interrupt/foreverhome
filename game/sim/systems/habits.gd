extends RefCounted
## "The one who always does the firewood" (1.6, chore_thresholds; the designer: "from ants and bees: simple
## rules each, complex together"). Nobody is given a chore for good, and it comes about all the same.
##
## - Each villager is more or less keen on each chore of a home: by what they lean to, how good they are at
##   the work, and how much of it they have done lately (`keen`).
## - Doing a chore makes them quicker to take it up again (a habit, GAIN an hour, up to 1); a day without
##   it wears it off by FADE.
## - Everybody has a tipping point for it: how far they are from whoever is keenest at home (`tip`; who that
##   is, everybody knows by the morning). The keenest takes a chore as soon as it wants doing. The others leave it to them, until it has waited: each day
##   nobody sees to it (DAY_STEP) brings more of them to it, and a hearth running low, all of them.
## So a home comes to have somebody for the wood and somebody for the loom; and when they are off on the
## road or lie sick, it waits a day or two before anybody thinks to do it. Once they are gone for good, the
## next keenest has it to learn.
##
## Not for what wants every hand at once, or has a rule of its own for who goes: the fields, the food
## (Hands) and its cooking and drying, and the herd.
##
## Driven by: the household's own wants (Priorities), as before; Purpose, by the leaning; what somebody is
## used to.
## Over-optimised: a home where each chore has its one pair of hands is quick, and brittle: the one who
## always did it is missed the winter they are gone.
## Ties and cost: Leanings, the chores of the AI's think and of the day step, and nothing drawn by chance.
## Weighed once a day a person, and a few sums a chore asked for. State, whole numbers: `ai.hab` {chore: hundredths
## of a habit} and `ai.hab_d`, the day it last wore off; on the village `ai.chore_known` {chore: [who is keenest, how
## keen]} and `ai.chore_wait` {chore: the day it was first left to another}.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const PRIORITIES := "res://sim/systems/priorities.gd"
const LEANINGS := "res://sim/systems/leanings.gd"

const HABIT := "hab"
const HABIT_DAY := "hab_d"
const WAIT := "chore_wait"
const KNOWN := "chore_known"
const GAIN := 0.08         # of a habit still to form, an hour of the chore
const FADE := 0.93         # what is left of it, a day on
const BY_HABIT := 0.6      # how keen a full habit makes somebody, beside a leaning (0.6 to 1.4)
const BY_SKILL := 0.4      # ...and a full skill
const DAY_STEP := 0.5      # how far a day's waiting brings everyone toward it (two days at the most: at a quarter, saplings went untended while the keenest had no hours)
const SPAN := 0.04         # the think: the most a chore somebody else is keener on is put back (less than DIVIDE)
const THINK_HOURS := 0.25  # ...and what a think's choice counts for
## The chores one pair of hands sees to: chore -> the skill of it.
const CHORES := {"fuel": "forestry", "water": "foraging", "hides": "crafting", "hemp": "farming",
		"dyes": "foraging", "plantings": "farming", "plant": "forestry", "cloth": "crafting", "garments": "crafting", "paths": "construction"}
const GOALS := {"stock_firewood": "fuel", "stock_water": "water", "home_craft": "hides", "ret_hemp": "hemp",
		"gather_dye": "dyes", "tend_planting": "plantings", "plant": "plant", "textiles": "cloth", "tailor": "garments", "lay_paths": "paths"}
const NONE := {}

static var off := false    # (for tools: whoever comes first)


## How keen `e` is on `chore`, about 0.6 to 2.4.
static func keen(e, chore: String) -> float:
	var sk: String = CHORES[chore]
	return float(Lazy.l(LEANINGS).mult(e, sk)) + BY_SKILL * float(e.skills.get(sk, 0.0)) / 100.0 + BY_HABIT * float(e.ai.get(HABIT, NONE).get(chore, 0)) / 100.0


## Who in each village is known for each chore, seen to once a day: `ai.chore_known` {chore: [who, how keen in hundredths]}.
static func _name_them(world) -> void:
	for pid in world.place_ids:
		var pe = world.entities.get(int(world.place_ids[pid]))
		if pe == null or Places.is_group_home(String(pid)):
			continue
		var folk: Array = Lazy.l(PRIORITIES).members(world, String(pid)).filter(func(o): return o.id != world.pc)
		if folk.size() < 2:
			pe.ai.erase(KNOWN)
			continue
		var known := {}
		for c in CHORES:
			var best = null
			var most := 0
			for o in folk:
				var k := roundi(100.0 * keen(o, c))
				if best == null or k > most:
					best = o
					most = k
			known[c] = [int(best.id), most]
		pe.ai[KNOWN] = known


## How far a chore must have waited before `e` takes it up: 0 for whoever is known for it at home.
static func tip(world, e, chore: String) -> float:
	var v := _village(world, e)
	if not v.has(KNOWN) or not v[KNOWN].has(chore):
		return 0.0
	var k: Array = v[KNOWN][chore]
	return 0.0 if int(k[0]) == int(e.id) else clampf(float(k[1]) / 100.0 - keen(e, chore), 0.0, 0.95)


## The day step: whether `e` takes up `chore` when their turn comes, `pressed` (0 to 1) by the want of it
## itself. One who leaves it notes that it waits.
static func takes(world, e, chore: String, pressed := 0.0) -> bool:
	if off or e.id == world.pc:
		return true
	var at := tip(world, e, chore)
	if at <= pressed:
		return true   # (it stops waiting once it is done, `did`: whoever says they will may have no hours or no tool for it)
	var v := _village(world, e)
	var today: int = Clock.day(world.time)
	if not v.has(WAIT):
		v[WAIT] = {}
	if not v[WAIT].has(chore):
		v[WAIT][chore] = today
	return pressed + DAY_STEP * float(today - int(v[WAIT][chore])) >= at


static func _seen_to(world, e, chore: String) -> void:
	var v := _village(world, e)
	if v.has(WAIT) and v[WAIT].has(chore):
		v[WAIT].erase(chore)
		if v[WAIT].is_empty():
			v.erase(WAIT)


static func _village(world, e) -> Dictionary:
	var hid: String = Places.home_id(world, e)
	return world.entities[int(world.place_ids[hid])].ai if hid != "" and world.place_ids.has(hid) else NONE


## `e` has given `hours` to `chore`: the habit grows by them, and what was waiting is seen to.
static func did(world, e, chore: String, hours: float) -> void:
	if off or hours <= 0.0 or not CHORES.has(chore) or e.id == world.pc:
		return
	var h: Dictionary = _worn(world, e)
	var was := float(h.get(chore, 0)) / 100.0
	h[chore] = clampi(roundi(100.0 * (1.0 - (1.0 - was) * pow(1.0 - GAIN, hours))), int(h.get(chore, 0)), 100)
	e.ai[HABIT] = h
	_seen_to(world, e, chore)


## Their habits, worn by the days since they were last looked at.
static func _worn(world, e) -> Dictionary:
	var today: int = Clock.day(world.time)
	var h: Dictionary = e.ai.get(HABIT, NONE)
	var days: int = today - int(e.ai.get(HABIT_DAY, today))
	e.ai[HABIT_DAY] = today
	if days <= 0:
		return h.duplicate()
	var out := {}
	for c in h:
		var v := int(float(h[c]) * pow(FADE, days))
		if v > 0:
			out[c] = v
	return out


## Once a day (Culture's day): habits nobody keeps up wear off.
static func day(world, _defs) -> void:
	if off:
		return
	for e in world.living_people():
		if e.kind == "person" and e.ai.has(HABIT):
			var h := _worn(world, e)
			if h.is_empty():
				e.ai.erase(HABIT)
				e.ai.erase(HABIT_DAY)
			else:
				e.ai[HABIT] = h
	_name_them(world)


## The think: each chore among `options` put back a little for one the others at home are keener on than they.
static func weigh(world, e, options: Array) -> void:
	if off or e.id == world.pc:
		return
	for o in options:
		var c = GOALS.get(String(o.name))
		if c != null:
			o.score = float(o.score) - SPAN * tip(world, e, c)


## The think's choice, once it is acted on (away in the hourly tier, the hour of it).
static func chose(world, e, goal: Dictionary, hours := THINK_HOURS) -> void:
	var c = GOALS.get(String(goal.get("name", "")))
	if c != null:
		did(world, e, c, hours)
