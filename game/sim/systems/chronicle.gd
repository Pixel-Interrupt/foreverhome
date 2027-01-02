extends RefCounted
## The day step: how the world runs while the years are skipped (design 4.11, Slice 2).
## No bubble, no hours: each settlement's day is resolved at once, from the same concrete
## state as the other tiers (stores, fires, inventories, bonds), and recorded as events.
##
## A member's day: the day's needs (sixteen hours awake, eight asleep in their bed, under
## their roof and by their hearth if it's lit); a drink at the stream; a day's food from
## the store, perishable first; work_hours_per_day of work: firewood for the fires when
## the store runs low (sharing the day with food when that is as low: `_hungry`), else food
## in season into the store (dried and lasting foods first in the season before winter), capped by what the land around home yields in a day.
## Then the century's own business: dying of old age; offspring (raised away, arriving
## grown); migrants joining a well-stocked place; the hungry leaving a starving one.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Spoilage := preload("res://sim/systems/spoilage.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Why := preload("res://sim/core/why.gd")   # 1.3 (report_parity): the debug tally of work done
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Hardening := preload("res://sim/systems/hardening.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Dark := preload("res://sim/systems/dark.gd")       # slice 6: suspicion from being drained, once a day (as at the day change in Sim.step)
const Entity := preload("res://sim/state/entity.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Building := preload("res://sim/systems/building.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Livestock := preload("res://sim/systems/livestock.gd")   # slice 5: a place's animals, fed and milked for the day
const Smithing := preload("res://sim/systems/smithing.gd")     # slice 6: the forge at home: the settlement's axe, timber felled with it
const Groups := preload("res://sim/systems/groups.gd")
const Prof := preload("res://sim/core/prof.gd")   # (tools only)   # slice 6: bands' days and leavers' banding together
const Far := preload("res://sim/systems/far.gd")         # slice 7: the far settlements' day; a trader's visit at once
const Quality := preload("res://sim/systems/quality.gd") # 0.30: the day step's crafts grade their gear and save materials as the bubble's do
const Peoples := preload("res://sim/systems/peoples.gd") # format 14: who arrives is of a people; old age by their lifespan
const Leanings := preload("res://sim/systems/leanings.gd") # 0.46: what each person leans to learning; a day's spare hours
const Priorities := preload("res://sim/systems/priorities.gd")   # 0.46: food that won't keep, gathered as the household can use it
const Land := preload("res://sim/systems/land.gd")     # 0.50: the land feels its numbers
const Years := preload("res://sim/systems/years.gd")   # 0.50: lean and good years
const Share := preload("res://sim/systems/share.gd")   # 0.50: pulling your weight
const SURPLUS := "res://sim/systems/surplus.gd"   # 1.0: a household past enough food (systems/surplus.gd)

const AWAKE := 16 * Clock.HOUR
const ASLEEP := 8 * Clock.HOUR

## What the land around a settlement yields per day for a process, at skill 0:
## map id|place -> {pid: items per day}. Map-derived, so shared.
static var _supply := {}


## Runs `days` days. `on_day` (optional) is called after each with the day index.
static func run_days(world, defs, days: int, on_day := Callable()) -> void:
	for d in days:
		day(world, defs)
		if on_day.is_valid():
			on_day.call(d)


## A profiler for the tools (never on in the game): PROF[name] += microseconds while
## `profiling` is set. tools/prof_day.gd prints it.
static var profiling := false
static var tally = null   # tools only (census_industry120): {home id: food (nutrition) gathered by the day step's rounds}

static func _lap_at(name: String, t0: int) -> int:
	_lap(name, t0)
	return Time.get_ticks_usec()
static var PROF := {}


static func _lap(name: String, t0: int) -> void:
	if profiling:
		PROF[name] = int(PROF.get(name, 0)) + Time.get_ticks_usec() - t0


static func day(world, defs) -> void:
	var tday := Time.get_ticks_usec()
	world.time += Clock.DAY
	Weather.update(world, defs)
	tday = _lap_at("d.Weather.update", tday)
	Work.purge_regrown(world)
	tday = _lap_at("d.Work.purge_regrown", tday)
	Land.day(world, defs)   # 0.50: yesterday's taking laid on the ground each household worked (as at the day change in Sim.step)
	tday = _lap_at("d.land", tday)
	Social.drift(world, defs)
	tday = _lap_at("d.Social.drift", tday)
	Dark.day(world, defs)  # slice 6: the drained forget old symptoms and suspect whoever was near twice (one call, as in Sim.step)
	tday = _lap_at("d.Dark.day", tday)
	Farming.day(world, defs)  # slice 4: the fields' crops, as at the day change in Sim.step
	Lazy.l("res://sim/systems/sward.gd").day(world, defs)   # 0.68: fescue sown in pens comes up and spreads in its pen (as in Sim.step)
	Lazy.l("res://sim/systems/saplings.gd").day(world, defs)   # 0.54: young trees and bushes grow into the land, or a first winter's frost takes them (as in Sim.step)
	Lazy.l("res://sim/systems/wilding.gd").day(world, defs)   # 0.95: the woods creep, the abandoned goes back (as at Night)
	Lazy.l("res://sim/systems/snares.gd").day(world, defs)   # 0.96: the snares' catch, the villagers' lines (as at Night)
	Lazy.l("res://sim/systems/piles.gd").weather(world, defs)   # 0.96: what lies in a pile weathers (not iron or stone)
	Lazy.l("res://sim/systems/wildlife.gd").day(world, defs)   # 0.57: the rabbits and deer at the crops (as in Sim.step)
	Lazy.l("res://sim/systems/hemp.gd").day(world, defs)   # 0.68: hemp in the water rets, or rots (as in Sim.step)
	tday = _lap_at("d.Farming.day", tday)
	Lazy.l("res://sim/systems/magic.gd").day(world, defs)   # 0.50: casters quicken their fields in a skip too (as in Sim's day), so its casting strains the land as live play's does
	tday = _lap_at("d.Magic.day", tday)
	Lazy.l("res://sim/systems/strain.gd").day(world, defs)   # 0.50: the land's strain from casting does its work, and heals (as in Sim.step)
	Lazy.l("res://sim/systems/hollow.gd").land_day(world, defs)   # 0.86: the land's taint fades; game drifts off it (as at Night)
	Lazy.l("res://sim/systems/enchant.gd").day(world, defs)   # 0.64: enchantments whose time is up fade (as at the day's turn live)
	tday = _lap_at("d.Strain.day", tday)
	Disease.day(world, defs)  # slice 5: sickness, as at the day change in Sim.step
	tday = _lap_at("d.Disease.day", tday)
	Hardening.day(world, defs)  # slice 6: hardening, as at the day change in Sim.step
	tday = _lap_at("d.Hardening.day", tday)
	Spoilage.day_tick(world, defs)   # 0.46: at the day's own warmth, not the skip's starting hour's
	Lazy.l("res://sim/systems/vermin.gd").day(world, defs)   # 0.50: big stores draw mice (as at the day change in Sim.step)
	tday = _lap_at("d.Spoilage.tick", tday)
	var went_out := []
	for s in world.structures:  # fires burn through the day; members feed them below
		var d: Dictionary = defs.get_def("structures", s.type)
		if s.has("char"):
			Lazy.l("res://sim/systems/charring.gd").step(world, defs, s, Clock.DAY)   # 1.3 (charcoal_unattended): a loaded smelter's day of charring
		if d.has("burns") and d.burns.has("heat"):
			Fire.warm(world, defs, s, Clock.DAY)   # 1.5 (smelter_heat)
		if d.has("burns") and s.get("fuel", 0.0) > 0.0:
			s.fuel = maxf(0.0, s.fuel - Fire.burn_for(world, defs, s, 24.0))   # (0.91.1: a forge banked down unless stoked)
			if s.fuel <= 0.0:
				went_out.append(s)
	if not went_out.is_empty():
		world.rewarm(defs, went_out)  # the warmth index only changes when a fire's state does (0.79: only about them)
	tday = _lap_at("d.fires", tday)
	Lazy.l("res://sim/systems/wear.gd").day(world, defs)   # 0.47: buildings wear, fall, and households lay their mending
	tday = _lap_at("d.wear", tday)
	Needs.felt_at = Needs.mean_hour(world)   # 1.5: the day's own mean, as far villages have it live, not the hour the skip began (from dawn, every day was the frost before sunrise)
	for place in world.map.places:
		_settlement_day(world, defs, place)
	Needs.felt_at = -1
	settlers(world, defs)   # 0.50.1: an empty village draws settlers
	tday = _lap_at("d.settlements", tday)
	Lazy.l("res://sim/systems/feral.gd").day(world, defs)   # 0.48: the feral herds' day (as at the day change in Sim.step)
	tday = _lap_at("d.feral", tday)
	Livestock.claim_strays(world, defs, false)   # 0.38: animals nobody keeps any more, claimed by a household with a pen
	tday = _lap_at("d.claim_strays", tday)
	Livestock.brood(world, defs, 24)   # 0.38 playtest: the nests' day (eggs set in Livestock.day are sat on, chicks hatch)
	tday = _lap_at("d.brood", tday)
	Lazy.l("res://sim/systems/kindness.gd").alms(world, defs)  # 0.24: one village feeds another, as in Sim.step
	tday = _lap_at("d.kindness.alms", tday)
	Lazy.l(SURPLUS).day(world, defs)  # 1.0: villages past enough send for lessons and trade their food (as at Night's minute 14)
	tday = _lap_at("d.surplus", tday)
	Lazy.l("res://sim/systems/bent.gd").day(world, defs, true)  # 0.54: every village's bent and each person's fit (as in Sim.step, before Moving and Exodus)
	tday = _lap_at("d.bent", tday)
	Lazy.l("res://sim/systems/moving.gd").day(world, defs)  # 0.28: and someone may move to where life is better
	tday = _lap_at("d.moving.day", tday)
	Lazy.l("res://sim/systems/exodus.gd").day(world, defs)  # 0.52: and a crowded village may send a group away (as in Sim.step)
	tday = _lap_at("d.exodus.day", tday)
	Lazy.l("res://sim/systems/fellowship.gd").day(world, defs)  # 0.31: friendships, partners and lessons among villagers
	tday = _lap_at("d.fellowship.day", tday)
	Lazy.l("res://sim/systems/calligraphy.gd").day(world, defs)  # 0.68: a household reads a plan of something none of them knows (as at Night)
	Lazy.l("res://sim/systems/dyes.gd").day(world, defs)   # 1.3: a household hangs a wall hanging from its stores on a bare wall
	Lazy.l("res://sim/systems/body.gd").day(world, defs)  # 0.31: attributes by use, disuse and age
	tday = _lap_at("d.body.day", tday)
	Lazy.l("res://sim/systems/cartography.gd").day(world, defs)   # 1.3: each village with a watchtower marks its cartographer (Maps.day lets them roam) and shares its posted maps
	Lazy.l("res://sim/systems/purpose.gd").day(world, defs)  # 0.31+: life goals
	tday = _lap_at("d.purpose.day", tday)
	Lazy.l("res://sim/systems/gods.gd").day(world, defs)  # 0.81: faith, offerings, answered prayers (as at Night)
	Lazy.l("res://sim/systems/parity.gd").day(world, defs)   # 0.94: villagers experiment and poison by the player's rules
	Lazy.l("res://sim/systems/chest.gd").day(world, defs)   # 0.99: personal chests made, filled, passed on, and robbed (as at Night)
	Lazy.l("res://sim/systems/hollow.gd").day(world, defs)  # 0.86: the hollow mark, and coming round to it (as at Night)
	tday = _lap_at("d.gods.day", tday)
	Lazy.l("res://sim/systems/undead.gd").day(world, defs)  # 0.31+: thralls and the masterless
	tday = _lap_at("d.undead.day", tday)
	Groups.day(world, defs)  # slice 6: the bands' day, the leaders' decisions, leavers banding together
	tday = _lap_at("d.Groups.day", tday)
	Lazy.l("res://sim/systems/story.gd").day_step(world, defs)   # 0.50: every place's trouble, told of and settled at once
	tday = _lap_at("d.story", tday)
	Lazy.l("res://sim/systems/pacts.gd").day_step(world, defs)   # 0.69: tithes paid at once, revolts, heads' pacts now and then
	tday = _lap_at("d.pacts", tday)
	Lazy.l("res://sim/systems/supply.gd").day(world, defs, true)   # 0.86: plans waiting on what can't be had marked, given up after days (before a buyer is sent for stone)
	tday = _lap_at("d.supply", tday)
	Lazy.l("res://sim/systems/ways.gd").day_step(world, defs)   # 1.5: how long it is from village to village
	Lazy.l("res://sim/systems/rounds.gd").day_step(world, defs)   # 0.85: villages' own traders, each round at once
	tday = _lap_at("d.rounds", tday)
	Lazy.l("res://sim/systems/grudges.gd").day(world, defs)   # 0.50: grudges cool, or are acted on
	tday = _lap_at("d.grudges", tday)
	Lazy.l("res://sim/systems/forays.gd").day(world, defs)   # 0.84 (folk): strong villages send war parties
	tday = _lap_at("d.forays", tday)
	Lazy.l("res://sim/systems/settling.gd").day(world, defs)   # 0.56: settling in, and partners apart (as at Night's minute 12)
	tday = _lap_at("d.settling", tday)
	Lazy.l("res://sim/systems/culture.gd").day(world, defs)   # 0.78: draw, borders, eating a village (as at Night's minute 13)
	tday = _lap_at("d.culture", tday)
	Far.day(world, defs, true)  # slice 7: the wider world's day (one call, as in Sim.step); a trader's whole visit at once
	tday = _lap_at("d.Far.day", tday)
	_arrivals(world, defs)
	Lazy.l("res://sim/systems/children.gd").day(world, defs)   # 0.84: the children at home fed, grown, or lost
	tday = _lap_at("d._arrivals", tday)
	Lazy.l("res://sim/systems/graves.gd").day(world, defs)   # 0.45: households see to their dead, in rows in a burial ground
	tday = _lap_at("d.graves.day", tday)
	Share.day(world, defs)   # 0.50: each household reckons who pulls their weight (as at the day change in Sim.step)
	tday = _lap_at("d.share", tday)
	Lazy.l("res://sim/systems/paths.gd").day(world, defs)   # 0.53: footfall fades, worn ground grows over (as just after midnight in Sim.step)
	tday = _lap_at("d.paths", tday)
	if Clock.day(world.time) % 10 == 0:
		world.purge_events()


static func _settlement_day(world, defs, place: Dictionary) -> void:
	var home: Rect2i = place.area
	var members: Array = Places.members(world, String(place.id)).duplicate()   # 0.55 (speed): the roster's (the same people, in id order)
	var tl := Time.get_ticks_usec()
	Livestock.day(world, defs, place, members, null)  # slice 5: the herd's day, with or without anyone home to tend it
	_lap("s.livestock", tl)
	if members.is_empty():
		return
	var tp := Time.get_ticks_usec()
	var _pc := Prof.t()
	Places.settle_beds(world, defs, members, home)   # 0.37: the bedless take a free bed
	_pc = Prof.lap("ch beds", _pc)
	Lazy.l("res://sim/systems/buildings.gd").tidy(world, defs, home)   # 0.40: grain to the granary, what won't keep to the cellar
	_pc = Prof.lap("ch tidy", _pc)
	Lazy.l("res://sim/systems/piles.gd").sweep(world, defs, String(place.id), members)   # 0.72: the piles left lying carried in (systems/piles.gd)
	_pc = Prof.lap("ch sweep", _pc)
	Lazy.l("res://sim/systems/unmake.gd").household_day(world, defs, place, members)   # 0.46: a spare thing taken apart for its parts
	_pc = Prof.lap("ch unmake", _pc)
	Lazy.l("res://sim/systems/remedies.gd").stock_day(world, defs, place, members)   # 0.46: a remedy brewed for the shelf
	Lazy.l("res://sim/systems/remedies.gd").vial_day(world, defs, place, members)   # 0.46: and a vial of poison, by one who knows how
	_pc = Prof.lap("ch remedies", _pc)
	Farming.keep_seed(world, defs, home, members)   # 0.46: seed beyond a reserve is grain, or let go (as live)
	Prof.lap("ch keep_seed", _pc)
	_lap("s.chores", tp)
	var t0 := Time.get_ticks_usec()
	var store = Places.store(world, defs, members[0], home)
	# Beds for those without, if a dwelling has room; a hut gets planned when they're short.
	for e in members:
		if e.bed == null:
			var bed := Places.free_bed(world, defs, home, e)
			if bed.x >= 0:
				e.bed = bed
	t0 = _lap_at("s.p.beds", t0)
	var plan = _hut_plan(world, defs, place, members)
	t0 = _lap_at("s.p.hut_plan", t0)
	var fires := Places.fires_in_use(world, defs, home)
	var supply := _supply_for(world, defs, place)
	t0 = _lap_at("s.p.supply", t0)
	var taken := {}  # pid -> items gathered today, against the supply
	# Worked out once for the settlement's day, not once per member.
	var foods := []
	var _pf := Prof.t()
	for pid in AI.food_processes(world, defs, members[0]):
		if supply.has(pid) and _in_season(world, defs, pid):
			foods.append(pid)
	_pf = Prof.lap("foods list", _pf)
	foods = rank_by_land(world, defs, String(place.id), foods)   # 0.50
	Prof.lap("foods rank", _pf)
	t0 = _lap_at("s.p.foods", t0)
	var ctx := {"target": _food_target(world, defs, home, String(place.id)), "foods": foods, "fuel_items": _fuel_items(defs),
			"food_order": _food_order(defs), "slots": defs.get_def("structures", store.type).storage.slots if store != null else 0,
			"fuel_days": _fuel_days(defs, Places.stock(world, defs, home), fires) if store != null else 1e9,   # (0.50: every store at home)
			"larders": _larders(world, defs, home), "members": members}
	t0 = _lap_at("s.p.ctx", t0)
	ctx["fresh"] = _fresh_rooms(world, defs, home, members.size(), foods)   # 0.46: what won't keep, only as much as they can eat or lay by
	_lap("s.p.fresh", t0)
	t0 = Time.get_ticks_usec()
	for e in members:
		_member_day(world, defs, e, home, store, fires, supply, taken, plan, ctx)
		if plan != null and not plan in world.plans and bool(defs.get_def("structures", String(plan.type)).get("lamp", false)):   # 1.5 (village_lights): a light up by midday, and on to the long work
			plan = standing_plan(world, defs, place)[0]
	_lap("s.members", t0)
	t0 = Time.get_ticks_usec()
	Lazy.l("res://sim/systems/kindness.gd").day_step(world, members)  # 0.20: a small kindness between neighbours, now and then
	var tc := Time.get_ticks_usec()
	Lazy.l("res://sim/systems/comfort.gd").day_step(world, defs, place, members)  # 0.39: a feast when expectations are unmet and food is plentiful
	Lazy.l("res://sim/systems/worship.gd").day_step(world, defs, place, members)  # 0.60: the household keeps its day of prayer
	_lap("s.comfort", tc)
	_births(world, defs, place, members)
	_migrants(world, defs, place, members, store)
	Raids.day(world, defs, place, members)
	_leavers(world, defs, place, members)
	_lap("s.after", t0)


## 0.50 (systems/land.gd): the household's foods, richest first as the ground about home gives
## them today (the bubble's AI._nearest_food_spot asks the same of the spot it finds). Before
## winter the longest-keeping first, as ever.
## 0.60: with `e`, also as it yields in their hands (Work.yield_mult: the forager forages).
static func rank_by_land(world, defs, home_id: String, foods: Array, e = null, stirred := false) -> Array:   # (1.6: `stirred`, by what they have seen come home)
	if foods.size() < 2 or AI.preparing(world, defs):
		return foods
	var keyed := []
	for i in foods.size():
		var pid: String = foods[i]
		var hand: float = Work.yield_mult(defs, e, defs.get_def("processes", pid)) if e != null else 1.0
		keyed.append([AI._food_rate(defs, pid) * Land.abstract_yield(world, defs, home_id, pid) * Lazy.l("res://sim/systems/bent.gd").food_work_mult(world, defs, home_id, pid) * hand * (Lazy.l(CATCHING).mult(world, e, pid) if stirred else 1.0), i, pid])   # 0.54: hunters hunt
	keyed.sort_custom(func(a, b): return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1])))
	return keyed.map(func(k): return k[2])


static func _member_day(world, defs, e, home: Rect2i, store, fires: Array, supply: Dictionary, taken: Dictionary, plan, ctx: Dictionary) -> void:
	if e.ai.has("dropped"):
		Lazy.l("res://sim/systems/carts.gd").pick_up_now(world, defs, e)   # 0.95: what they put down for a fight, taken up again
	var d := day_of(e, home, store, fires, supply, taken, plan, ctx)
	if not profiling:
		while not day_step(world, defs, d):
			pass
		return
	while true:   # (tools: each part's time)
		var tp := Time.get_ticks_usec()
		var part := d.part
		var done := day_step(world, defs, d)
		_lap("part.%d" % part, tp)
		if done:
			break


## 0.72.1 (speed): a member's day (the day step's, tier 3's) a part at a time (`day_step`), so a
## far village's member day, 25-65 ms, can be taken over several frames (Tier3.turn_step). Its
## parts back to back are `_member_day`. With `ahead`, the household's wants this hour, when the
## home crafts' part would be the first to ask for them, are worked out first a part at a time
## (Priorities.begin; nothing is done between them and that part's asking).
class Day extends RefCounted:
	var e
	var home := Rect2i()
	var store = null
	var fires: Array = []
	var supply: Dictionary = {}
	var taken: Dictionary = {}
	var plan = null
	var ctx: Dictionary = {}
	var part := 0
	var hours := 0.0
	var share := 0.0
	var slots := 0
	var live := false
	var span := 0
	var muted := false     # Share.muted, from the day's credit to its end
	var ahead := false
	var cook_h := 0.0      # 0.84 (folk): the hours the day's meals took, before the eating
	var asked_at := -1     # (the last part the wants were looked at ahead of)
	var work = null        # Priorities.Work
	var own: Dictionary = {}   # 1.7: what they do for themselves, under way (Longing.day_step)
	var for_food := 0.0    # 1.6: hours the day's other work leaves for the food round (`_hungry`)


const LONGING := "res://sim/systems/longing.gd"
const LAST_DAY_PART := 21
const CATCHING := "res://sim/systems/catching.gd"   # 1.6: what somebody was seen to bring home
const HABITS := "res://sim/systems/habits.gd"   # 1.6: whose chore it is
const FIRES_PART := 1
const SMITH_PART := 8
const CRAFT_PART := 11   # the home crafts' (HomeCrafts.member_day asks Priorities.of first)


const FUEL_SHORT := 3.0   # days of fires in store under which everyone chops


## 1.6: how far hunger claims `e`'s working day, 0 to 1: how far their home's food is under a standing few days
## (Priorities.STANDING_DAYS), when they are one of those the gap calls on to gather, and there is any to be had.
## The day goes by a fixed order, wood, fields, forge, building, and then food, and a home with nothing in the
## larder and little on the ground could go through it for weeks and never get to the food: someone alone chopped
## worked-out woods eight hours a day for two months, and lived on alms. So wood and food share the hours by how short
## each is, and what comes between them (but for the fields, which are food too) waits as far as the home is hungry.
static func _hungry(world, defs, e, home: Rect2i, ctx: Dictionary) -> float:
	if not ctx.has("hungry"):   # (once a household a day)
		var hid := Places.home_id(world, e)
		ctx["hungry"] = 0.0 if hid == "" or Places.is_group_home(hid) \
				else 1.0 - clampf(float(Places.food_days(world, defs, hid, Raids.per_day_food(defs)).days) / Priorities.STANDING_DAYS, 0.0, 1.0)
	return float(ctx.hungry) if float(ctx.hungry) > 0.0 and Lazy.l("res://sim/systems/hands.gd").goes_today(world, defs, e, home, ctx) else 0.0


static func day_of(e, home: Rect2i, store, fires: Array, supply: Dictionary, taken: Dictionary, plan, ctx: Dictionary) -> Day:
	var d := Day.new()
	d.e = e
	d.home = home
	d.store = store
	d.fires = fires
	d.supply = supply
	d.taken = taken
	d.plan = plan
	d.ctx = ctx
	return d


## 1.7 (speed): whether the day's next part will ask for the household's wants (Priorities.of), so they are worked
## out ahead of it, a part a frame: the fires' for a lamp that wants a log, the forge's, and the home crafts'.
static func _will_ask(world, defs, d: Day) -> bool:
	if d.e.id == world.pc:
		return false
	if d.part == FIRES_PART:
		return d.store != null and Places.lamps(world, defs, d.home).any(func(l): return Places.lamp_wants(defs, l, Places.lamp_log_hours(defs, l) * 0.5))
	return d.hours + d.for_food > 0.0 and not d.ctx.get("hcraft_idle", false)


## The next part of the day: true once it is done.
static func day_step(world, defs, d: Day) -> bool:
	if d.ahead and (d.part == CRAFT_PART or d.part == SMITH_PART or d.part == FIRES_PART):
		var tc := Time.get_ticks_usec()
		if d.asked_at != d.part:
			d.asked_at = d.part
			if _will_ask(world, defs, d):
				d.work = Priorities.begin(world, defs, d.e)
			_lap("m.craft_begin", tc)
			tc = Time.get_ticks_usec()
		if d.work != null:
			if Priorities.work_step(world, defs, d.work):
				Priorities.hold(d.work)
				d.work = null
			_lap("m.craft_step", tc)
			return false
	Share.muted = d.muted
	var at := d.part
	var done := _day_part(world, defs, d)
	Share.muted = false
	if d.asked_at == at:
		Priorities.drop()   # (asked for in the part, or never: let go of)
	return done


## Which part comes next (Sim's estimates).
static func day_part(d: Day) -> int:
	return 300 + d.work.part if d.work != null else 200 + d.part


static func _day_part(world, defs, d: Day) -> bool:
	var p := d.part
	d.part = p + 1
	var e = d.e
	var home: Rect2i = d.home
	var store = d.store
	var fires: Array = d.fires
	var supply: Dictionary = d.supply
	var taken: Dictionary = d.taken
	var plan = d.plan
	var ctx: Dictionary = d.ctx
	var hours: float = d.hours
	var share: float = d.share
	var slots: int = d.slots
	var live: bool = d.live
	var span: int = d.span
	var t0 := Time.get_ticks_usec()
	match p:
		0:
			# Where they are: in bed, under the roof (or by a lit hearth if their own is out).
			# 0.45: without a bed, on the floor of a hut whose hearth is lit before any fire in the
			# open (Places.warm_spot's roof_first): out by the yard fire, a grown child home in
			# midwinter to a full house froze the first night (playtest: "immediately die of cold").
			e.pos = Places.warm_spot(world, defs, e, home, e.bed == null)
			if e.bed == null and (not home.has_point(e.pos) or not world.map.walkable(e.pos)):
				e.pos = home.get_center()
			# 0.49 (systems/tier3.gd): live, a far village's day is this one, in tier 3, for the time
			# each member has lived since their last (`span`, game seconds; a day in a skip).
			live = ctx.get("live", false)
			span = int(ctx.get("span", AWAKE + ASLEEP))
			share = float(span) / float(AWAKE + ASLEEP)
			e.tier = 3 if live else 2
			e.action = null
			_lap("m.place", t0)
			t0 = Time.get_ticks_usec()
			# 0.84 (folk): the day's meals cooked first, by one of the household with a lit fire at
			# home (Preserve.meal_day: grain into porridge, 2.5x the food), so the day's eating has them.
			if store != null and e.id != world.pc and not ctx.get("meal_idle", false):
				d.cook_h = Lazy.l("res://sim/systems/preserve.gd").meal_day(world, defs, e, home, store)
				_served(world, e, "meals", d.cook_h)
				ctx["meal_idle"] = true   # (one cook a household a day; nothing to cook for one, nothing for the rest)
			# A drink at the stream, then the day's food from the pack and the store.
			for sat in _satisfied(defs):   # [need, what satisfies it], for those met by drink or food
				if sat[1] == "hydration":
					_drink(world, defs, e, sat[0], ctx.larders, share)   # 0.50.3: milk before the stream
				else:
					_eat(world, defs, e, sat[0], ctx.larders, ctx.food_order, share)
			_lap("m.eat", t0)
			t0 = Time.get_ticks_usec()
		1:
			# Keep the hearth going: fuel from the store when it's low.
			var relit := []
			for f in fires:
				if Fire.hours_left(defs, f) < 24.0 and store != null:
					var was_lit: bool = f.get("fuel", 0.0) > 0.0
					var per_hour: float = defs.get_def("structures", f.type).burns.fuel_per_hour
					var want := int(ceil(per_hour * 24.0))
					for fs in Places.fuel_stores(world, defs, e, home):   # 0.50 (firewood): every store at home with wood, the bed's first
						for id in ctx.fuel_items:
							if want <= 0:
								break
							var fuel: float = defs.get_def("items", id).properties.fuel
							var got := Inventory.take(fs.storage, id, want)
							if got.qty > 0:
								world.ledger_change(id, -got.qty)
								f.fuel = f.get("fuel", 0.0) + got.qty * fuel
								want -= got.qty
					if not was_lit and f.get("fuel", 0.0) > 0.0:
						relit.append(f)
			# 0.50.3: the home's standing torches, with the wood the woodpile can spare once the
			# hearths are fed. 0.72.1: a log a torch a day, when under half a log's burning is left (so
			# never a second from whoever of the household comes to it next: tier 3's turns are minutes
			# apart, and the torch burns in between); the stores keep the hearths' wood.
			if store != null:
				for lamp in Places.lamps(world, defs, home):
					if not Places.lamp_wants(defs, lamp, Places.lamp_log_hours(defs, lamp) * 0.5) or not Priorities.lamp_wood(world, defs, e):
						continue
					var was_lit_l: bool = float(lamp.get("fuel", 0.0)) > 0.0
					var lwant := Places.LAMP_NIGHT
					var lonly := Places.lamp_fuel(defs, lamp)   # (1.3: a lantern's charcoal is no fire's fuel: every store, for it)
					for fs in (Places.fuel_stores(world, defs, e, home) if lonly == "" else Places.stores(world, defs, home)):
						for id in (ctx.fuel_items if lonly == "" else [lonly]):
							if lwant <= 0:
								break
							if not Places.lamp_takes(defs, lamp, String(id)):   # (0.77: a lantern's charcoal)
								continue
							var lgot := Inventory.take(fs.storage, id, lwant)
							if lgot.qty > 0:
								world.ledger_change(id, -lgot.qty)
								lamp.fuel = float(lamp.get("fuel", 0.0)) + lgot.qty * Places.fuel_per(defs, String(id), lonly)
								lwant -= lgot.qty
					if not was_lit_l and float(lamp.get("fuel", 0.0)) > 0.0:
						relit.append(lamp)
			if not relit.is_empty():
				world.rewarm(defs, relit)   # (0.79: only the warmth about them, World.rewarm)
			_lap("m.eat_fires", t0)
		2:   # (1.7, speed: the lights, and the day's needs, each a part of its own)
			if not e.spells.is_empty() or e.skills.has("oaksinging"):   # 1.5 (village_lights): its glow-lanterns, by song or spell
				Lazy.l("res://sim/systems/village_lights.gd").wake_day(world, defs, e, home)
			_lap("m.lights", t0)
		3:
			# The day's needs: sixteen hours awake and eight asleep, in one pass.
			Needs.tick(world, defs, e, span, float(ASLEEP) / float(AWAKE + ASLEEP))
			_lap("m.needs", t0)
			t0 = Time.get_ticks_usec()
			if not e.alive:
				return true
			if live:
				_mend(world, defs, e, span)   # 0.49: hurts mend as they would asleep an hour at a time (old age is the life day's, live)
			elif _dies_of_old_age(world, defs, e):
				return true
			# Work: firewood if the store is short, else food for the store.
			hours = defs.config.chronicle.work_hours_per_day * Needs.capacity(defs, e) * share
			if store == null:
				return true
			# 0.50 (systems/share.gd): the working day they offer (the lazy less, unless lately asked)
			# is their work for the household; the rounds and building inside it don't count again.
			hours *= Share.work_mult(world, defs, e)
			Share.credit(world, defs, e, hours)
			hours -= d.cook_h   # 0.84 (folk): the morning's cooking was part of the day's work
			Lazy.l("res://sim/systems/undertakings.gd").whose(e, {})   # 1.6: (Projects.member_day says when it is the village's)
			d.muted = true
			Share.muted = true
		4:
			if (Clock.day(world.time) + int(e.id)) % 3 == 0 or Clock.season(world.time, defs.config.calendar) != Clock.season(world.time - Clock.DAY, defs.config.calendar):   # 0.37 (speed): every third day is often enough to change clothes (0.79: and as a season turns)
				Lazy.l("res://sim/systems/clothes.gd").wake(world, defs, e, true)  # 0.28: anything warmer in the store is put on (0.58: any store at home; 0.79: Clothes.wake, the outfit noted)
			slots = ctx.slots
			AI.Carts.day_return(world, defs, e, home)   # 0.65: a cart left in a pack goes back to the store (systems/carts.gd)
			Lazy.l("res://sim/systems/trip_kit.gd").put_back_away(world, defs, e, home)   # 1.2: and a sumpter pack after its trip
			if ctx.fuel_days < FUEL_SHORT and supply.has("chop_firewood") and Lazy.l(HABITS).takes(world, e, "fuel", 2.0 * (1.0 - clampf(float(ctx.fuel_days) / FUEL_SHORT, 0.0, 1.0))):
				var cold: float = 1.0 - clampf(float(ctx.fuel_days) / FUEL_SHORT, 0.0, 0.99)
				var chop: float = hours * cold / (cold + _hungry(world, defs, e, home, ctx))   # 1.6: with the larder as low, only its share of the day (`_hungry`)
				hours -= _served(world, e, "fuel", _work(world, defs, e, "chop_firewood", chop, store.storage, slots, supply, taken, home))
			_lap("m.firewood", t0)
			t0 = Time.get_ticks_usec()
			# 0.72.1 (the playtest's save: the morning's milk rotted while the day went on building and
			# farming): what would turn before the next day's turn is laid by first, every round of it
			# the hours allow (Preserve.pressing_today); the rest waits for its turn below.
			if hours > 0.0 and not ctx.get("dry_idle", false):
				var pj: Dictionary = Lazy.l("res://sim/systems/preserve.gd").job(world, defs, e, home, store)
				if pj.is_empty():
					ctx["dry_idle"] = true   # 0.37 (speed): nothing to lay by for one, nothing for the household today
				elif Lazy.l("res://sim/systems/preserve.gd").pressing_today(pj):   # (1.0: past enough, x how hard the household still works at food, systems/surplus.gd)
					hours -= _served(world, e, "lay_by", Lazy.l("res://sim/systems/preserve.gd").day_rounds(world, defs, e, store, pj, hours, int(pj.rounds) if Lazy.l(SURPLUS).makes_trade_good(defs, pj) else Lazy.l(SURPLUS).rounds_of(world, defs, e, int(pj.rounds))))
			_lap("m.press", t0)
			t0 = Time.get_ticks_usec()
		5:
			# 1.6 (own_needs_first, systems/longing.gd): the unhappy keep back a share of the day for
			# themselves first; it isn't work for the household, so it comes off the day's credit
			var first: float = Lazy.l(LONGING).first_share(world, defs, e) if hours > 0.0 else 0.0
			if first > 0.0:
				d.slots = slots
				var own_h: float = Lazy.l(LONGING).member_day(world, defs, d, hours * first)
				hours -= own_h
				Share.uncredit(e, own_h)
			_lap("m.longing", t0)
			t0 = Time.get_ticks_usec()
			if hours > 0.0 and AI.wants_clothes(world, defs, e):
				hours -= _served(world, e, "clothes", _clothes(world, defs, e, hours, supply, taken))
			_lap("m.clothes", t0)
			t0 = Time.get_ticks_usec()
			if hours > 0.0:  # slice 5: hay for the herd's winter, in the season before it, as far as the store is short
				for job in Livestock.fodder_jobs(world, defs, e, home, store):
					if hours <= 0.0 or not supply.has(job.pid):
						continue
					var sub_supply := supply.duplicate()
					var own: int = Lazy.l("res://sim/systems/sward.gd").supply(world, defs, home, String(job.pid))   # 0.68: and the fescue in its pens
					sub_supply[job.pid] = mini(int(supply.get(job.pid, 1 << 30)) + own, taken.get(job.pid, 0) + int(job.short))
					hours -= _served(world, e, "fodder", _work(world, defs, e, job.pid, hours, store.storage, slots, sub_supply, taken, home))
			_lap("m.fodder", t0)
			t0 = Time.get_ticks_usec()
		6:
			if hours > 0.0 and not ctx.get("farm_idle", false):  # slice 4: the fields at home: sow in season, tend, harvest into the store (a few hours, time-bound)
				# 0.37 (speed): when the fields have nothing for one member, they have nothing for the
				# rest of the household today (most days a crop is just growing).
				if Farming.next_job(world, defs, e, home, store, ctx.get("board")).is_empty():
					ctx["farm_idle"] = true
				else:
					hours -= _served(world, e, "fields", Farming.member_day(world, defs, e, home, store, hours, ctx.get("board")))
			_lap("m.farming", t0)
			if hours > 0.0 and not ctx.get("rite_idle", false):   # 0.50: the household knows its land is strained: one of them tends it (one rite a day)
				var used_rite: float = Lazy.l("res://sim/systems/strain.gd").member_day(world, defs, e, hours)
				if used_rite > 0.0:
					ctx["rite_idle"] = true   # (the land takes one a day)
				hours -= _served(world, e, "strain", used_rite)
			if hours >= 1.0 and not e.spells.is_empty():   # 0.64: an enchantment the household wants laid, an hour of the day (systems/enchant.gd)
				hours -= _served(world, e, "enchant", Lazy.l("res://sim/systems/enchant.gd").member_day(world, defs, e, hours))
			t0 = Time.get_ticks_usec()
		7:
			if hours > 0.0:   # 1.6: the forge, the building, and the rest of the day's work have the hours that hunger leaves them (`_hungry`)
				d.for_food = hours * _hungry(world, defs, e, home, ctx)
				hours -= d.for_food
			_lap("m.hungry", t0)
		8:   # (1.7, speed: apart from what hunger claims)
			if hours + d.for_food > 0.0:  # slice 6: the forge at home: the settlement's axe from the store's iron; timber felled with it while fuel is short
				ctx["for_food"] = d.for_food   # (what a short household makes at the forge is for its food: those hours are open to it, and to nothing else there)
				hours -= _served(world, e, "smith", Smithing.member_day(world, defs, e, home, store, hours, supply, taken, ctx))
				ctx.erase("for_food")
				if hours < 0.0:
					d.for_food = maxf(0.0, d.for_food + hours)
					hours = 0.0
			_lap("m.smith", t0)
			t0 = Time.get_ticks_usec()
		9:
			if Smithing.gear_day(world, e):
				Smithing.Arms.take_from(world, defs, e, store)   # 0.42: gear the store holds that they'd fight with or wear (once a week)
				Lazy.l("res://sim/systems/pouch.gd").take_from(world, defs, e, store)   # 0.68: a pouch for the coin they carry
				Lazy.l("res://sim/systems/belt.gd").take_from(world, defs, e, store)   # 0.92: a belt for the draught they carry
			Lazy.l("res://sim/systems/remedies.gd").arm_day(world, defs, e)   # 0.89: danger about, a healing draught from home
			_lap("m.gear", t0)
			t0 = Time.get_ticks_usec()
			if hours > 0.0 and plan != null:
				hours -= _served(world, e, "plan", _build(world, defs, e, plan, hours, supply, taken))
			if hours > 0.0:   # 0.72.1 (systems/fords.gd): a ford by home broken up for the bridge about to replace it (its first step)
				hours -= _served(world, e, "ford", Lazy.l("res://sim/systems/fords.gd").day(world, defs, e, hours))
			_lap("m.build", t0)
			t0 = Time.get_ticks_usec()
		10:
			if hours > 0.0 and not ctx.get("dry_idle", false):  # 0.28: what's in the store and won't keep is dried first, where there's a rack (before gathering more of it)
				# 0.72.1: idle for the household only when there is nothing to lay by (a member whose
				# hours had run out used to mark it idle for everyone after them).
				var dj: Dictionary = Lazy.l("res://sim/systems/preserve.gd").job(world, defs, e, home, store)
				if dj.is_empty():
					ctx["dry_idle"] = true   # 0.37 (speed): nothing to dry for one, nothing for the household today
				else:
					hours -= _served(world, e, "lay_by", Lazy.l("res://sim/systems/preserve.gd").day_rounds(world, defs, e, store, dj, hours, Lazy.l(SURPLUS).rounds_of(world, defs, e, Lazy.l("res://sim/systems/preserve.gd").DAY_MOST)))   # (1.0: past enough, fewer laid by)
			_lap("m.preserve", t0)
			t0 = Time.get_ticks_usec()
		11:
			if hours > 0.0 and not ctx.get("hcraft_idle", false) and Lazy.l(HABITS).takes(world, e, "hides"):   # 0.61: pelts in the stores stitched into a hide by one of the household, before the food round takes the day (it would take every hour: a round is an hour and a half, and only while pelts lie in store with fewer than four hides) (systems/home_crafts.gd)
				var used_h: float = Lazy.l("res://sim/systems/home_crafts.gd").member_day(world, defs, e, home, hours)
				if used_h > 0.0:
					ctx["hcraft_idle"] = true   # (one of them a day, as the spinning; one who can't leaves it to the next)
				hours -= _served(world, e, "hides", used_h)
		12:
			if hours > 0.0 and not ctx.get("hemp_idle", false) and Lazy.l(HABITS).takes(world, e, "hemp"):   # 0.68: hemp to the water, or lifted out, by one of the household a day (systems/hemp.gd)
				var used_r: float = Lazy.l("res://sim/systems/hemp.gd").member_day(world, defs, e, home, hours)
				if used_r > 0.0:
					ctx["hemp_idle"] = true
				hours -= _served(world, e, "hemp", used_r)
			if hours > 0.0:   # 0.68: a scribe writes a plan from the household's paper and ink (systems/calligraphy.gd)
				hours -= _served(world, e, "writing", Lazy.l("res://sim/systems/calligraphy.gd").member_day(world, defs, e, home, hours))
			if hours > 0.0 and not ctx.get("dyes_idle", false) and Lazy.l(HABITS).takes(world, e, "dyes"):   # 1.3: dye plants for the vat, by one of the household a day (systems/dyes.gd)
				var used_d: float = Lazy.l("res://sim/systems/dyes.gd").member_day(world, defs, e, home, hours, store.storage, slots, supply, taken)
				if used_d > 0.0:
					ctx["dyes_idle"] = true
				hours -= _served(world, e, "dyes", used_d)
			if hours > 0.0:   # 1.3: the cartographer writes a map and posts it on the watchtower (systems/cartography.gd)
				hours -= _served(world, e, "maps", Lazy.l("res://sim/systems/cartography.gd").member_day(world, defs, e, home, hours))
			if hours > 0.0 and not ctx.get("cart_idle", false):   # 0.65: the household's handcart: poles cut, then made once, by one of them (systems/carts.gd)
				var used_k: float = AI.Carts.member_day(world, defs, e, home, hours, supply, taken, slots, store.storage)
				if used_k > 0.0:
					ctx["cart_idle"] = true
				hours -= _served(world, e, "cart", used_k)
		13:
			# Food for the store, until it holds enough for everyone for a while (STORE_DAYS).
			hours += d.for_food   # (what hunger kept back for it)
			d.for_food = 0.0
			# 1.0 (systems/surplus.gd): past enough, the hours given to it x how hard the household still works at food
			var food_t: float = Lazy.l(SURPLUS).taper_of(world, defs, e) if hours > 0.0 and Places.food_at(world, defs, home) < ctx.target else 0.0
			var food_rest: float = hours * (1.0 - food_t)
			if food_t > 0.0:
				hours *= food_t
			if hours > 0.0 and food_t > 0.0:   # 0.38: every store at home
				d.slots = slots
				hours -= _served(world, e, "sell", Lazy.l("res://sim/systems/selling.gd").member_day(world, defs, d, hours))   # 1.2 (sell_to_eat): making to sell, when it beats the land
				_lap("m.sell", t0)
				t0 = Time.get_ticks_usec()
				if Lazy.l("res://sim/systems/hands.gd").goes_today(world, defs, e, home, ctx):   # 1.6 (hands_by_gap): as many as the gap calls for
					hours -= _served(world, e, "food", food_round(world, defs, d, hours))
			if food_t > 0.0:
				hours += food_rest   # (the hours not given to food go on to the rest of the day)
			_lap("m.food", t0)
			t0 = Time.get_ticks_usec()
		14:
			if hours > 0.0 and not ctx.get("tend_idle", false) and Lazy.l(HABITS).takes(world, e, "plantings"):   # 0.54.1: the young plantings of home that want a hand (systems/saplings.gd)
				var used_t: float = Lazy.l("res://sim/systems/saplings.gd").tend_day(world, defs, e, hours)
				if used_t < 0.0:
					ctx["tend_idle"] = true   # (nothing wants it for one: nothing for the household today)
				else:
					hours -= _served(world, e, "plantings", used_t)
		15:   # 0.74 (speed: with the tending, up to 150 ms on a loaded dev PC): the plantings and sward their own part
			if hours > 0.0 and not ctx.get("plant_done", false) and Lazy.l(HABITS).takes(world, e, "plant"):   # 0.54: berry bushes and woods replanted about home, one a household a day (systems/saplings.gd)
				hours -= _served(world, e, "plant", Lazy.l("res://sim/systems/saplings.gd").member_day(world, defs, e, hours, ctx))
			if hours > 0.0 and not ctx.get("sward_done", false):   # 0.68: fescue sown in the pens, one of the household a day (systems/sward.gd)
				hours -= _served(world, e, "sward", Lazy.l("res://sim/systems/sward.gd").member_day(world, defs, e, hours, ctx))
			_lap("m.plant", t0)
		16:   # 0.74: and the paths theirs
			if hours > 0.0 and not ctx.get("paths_idle", false) and Lazy.l(HABITS).takes(world, e, "paths"):   # 0.53: spare hours to the earth paths between the buildings of home (systems/paths.gd)
				var used_paths: float = Lazy.l("res://sim/systems/paths.gd").member_day(world, defs, e, hours)
				if used_paths < 0.0:
					ctx["paths_idle"] = true   # (nothing left to lay for one, nothing for the household today)
				else:
					hours -= _served(world, e, "paths", used_paths)
			_lap("m.paths", t0)
		17:
			if hours > 0.0 and not ctx.get("cloth_idle", false) and Lazy.l(HABITS).takes(world, e, "cloth"):   # 0.54: the larder seen to, one of the household at the spinning, weaving, sewing (systems/textiles.gd)
				t0 = Time.get_ticks_usec()
				var used_c: float = Lazy.l("res://sim/systems/textiles.gd").member_day(world, defs, e, home, hours, supply, taken)
				if used_c > 0.0:
					ctx["cloth_idle"] = true   # (one of them a day; one who can't leaves it to the next)
				hours -= _served(world, e, "cloth", used_c)
				_lap("m.textiles", t0)
			if hours > 0.0 and not ctx.get("tailor_idle", false) and Lazy.l(HABITS).takes(world, e, "garments"):   # 0.74: then the better clothes, one of the household a day (systems/tailoring.gd)
				t0 = Time.get_ticks_usec()
				var used_g: float = Lazy.l("res://sim/systems/tailoring.gd").member_day(world, defs, e, home, hours, supply, taken)
				if used_g > 0.0:
					ctx["tailor_idle"] = true
				hours -= _served(world, e, "garments", used_g)
				_lap("m.tailoring", t0)
		18:   # 1.7 (speed): the end of the day was one part, up to 77 ms: five now
			if hours > 0.0:   # 0.54 (systems/bent.gd): a village of stone and iron fells and grubs out the woods about home
				t0 = Time.get_ticks_usec()
				hours -= _served(world, e, "clear", Lazy.l("res://sim/systems/bent.gd").clear_day(world, defs, e, hours))
				_lap("m.clear", t0)
			if hours > 0.0:   # 1.0 (systems/projects.gd): the village's project, after every chore
				t0 = Time.get_ticks_usec()
				d.slots = slots
				hours -= _served(world, e, "project", Lazy.l("res://sim/systems/projects.gd").member_day(world, defs, e, hours, d))
				_lap("m.project", t0)
		19:
			if share >= 0.5:   # 1.6 (seek_company, systems/company.gd): the lonely see people, in the evening if there is no time left
				hours = maxf(0.0, hours - Lazy.l("res://sim/systems/company.gd").first(world, defs, d, maxf(0.0, hours)))
		20:
			if hours > 0.0:   # 1.6 (enough_then_craft, systems/longing.gd): the household's wants met, what they want for themselves
				t0 = Time.get_ticks_usec()
				d.slots = slots
				if d.own.is_empty():
					d.own = Lazy.l(LONGING).day_begin(world, defs, d, hours)
				if Lazy.l(LONGING).day_step(world, defs, d, d.own):   # (1.7, speed: a step a part)
					hours -= float(d.own.got)
				else:
					d.part = p
				_lap("m.longing", t0)
		LAST_DAY_PART:
			if hours > 0.0:   # 0.46 (learning): spare hours to what they'd master or lean to
				t0 = Time.get_ticks_usec()
				_practise(world, defs, e, minf(hours, Leanings.PRACTICE_HOURS), store.storage, slots, supply, taken, home)
				var over := hours - minf(hours, Leanings.PRACTICE_HOURS)
				if over > 0.0:   # 1.6.2 (food_project_gives_way): to the village's food, where that gave way to their own wants
					over -= _served(world, e, "project", Lazy.l("res://sim/systems/projects.gd").last_hours(world, defs, e, over, d))
				if AI.why_on:   # 1.3 (report_reasons): the spare hours, to an aim (a practice's worth) and the rest idle
					_served(world, e, "aim", minf(hours, Leanings.PRACTICE_HOURS))
					_served(world, e, "idle", over)
				_lap("m.practise", t0)
			if share >= 0.5:   # (0.49: a short stretch of tier 3 isn't a day, fed or hungry)
				e.t2["hungry_days"] = 0 if e.t2.get("fed", true) else int(e.t2.get("hungry_days", 0)) + 1
			return true
	d.hours = hours
	d.share = share
	d.slots = slots
	d.live = live
	d.span = span
	return false


## 1.3 (report_reasons): `h` hours of `e`'s day served `want` (the debug day log's summary of a far
## village's day: AI.why_far, only while AI.why_on, which a release build never sets). Returns `h`.
static func _served(world, e, want: String, h: float) -> float:
	if h > 0.0:
		Lazy.l(HABITS).did(world, e, want, h)   # 1.6 (chore_thresholds)
	if AI.why_on and h > 0.0:
		AI.far_served(world, e, want, h)
	return h


## The day's food round for `d`'s member: `hours` of gathering food, the richest the land gives first,
## each to the room the household has for it (part 10's; 1.0: also a food project's, Projects.member_day).
## The hours used.
static func food_round(world, defs, d: Day, hours: float) -> float:
	var e = d.e
	var home: Rect2i = d.home
	var store = d.store
	var ctx: Dictionary = d.ctx
	var supply: Dictionary = d.supply
	var taken: Dictionary = d.taken
	var slots: int = d.slots
	var left := hours
	if store == null:
		return 0.0
	var fed: bool = _hungry(world, defs, e, home, ctx) <= 0.0   # 1.6 (success_catches): the hungry go for the best there is
	for pid in rank_by_land(world, defs, Places.home_id(world, e), ctx.foods, e, fed):   # 0.60: richest in their own hands
		if left <= 0.0:
			break
		var room: int = _fresh_cap(defs, pid, ctx.fresh)
		if room <= 0:
			continue   # 0.46: as much of it in store as the household can eat or lay by (more would only rot)
		var before: int = int(taken.get(pid, 0))
		var land: float = Land.abstract_yield(world, defs, Places.home_id(world, e), pid)
		if room >= 1 << 29:
			left -= _work(world, defs, e, pid, left, store.storage, slots, supply, taken, home)
			Lazy.l(CATCHING).home_day(world, e, pid, int(taken.get(pid, 0)) - before, land)
			continue
		left -= _work(world, defs, e, pid, left, store.storage, slots, supply, taken, home, room)   # (0.60: the room as the call's cap, the supply untouched)
		_fresh_used(defs, pid, int(taken.get(pid, 0)) - before, ctx.fresh)
		Lazy.l(CATCHING).home_day(world, e, pid, int(taken.get(pid, 0)) - before, land)
	return hours - left


## 0.49 (tier 3): HP back for the hours of `span` asleep (a third of it) at the rest rate, and
## Strength lost to wounds back if the span took in a midnight (as Combat.rest_tick has it).
static func _mend(world, defs, e, span: int) -> void:
	if not e.combat.is_empty():
		return
	var cfg: Dictionary = defs.config.combat
	if int(e.hp) < int(e.hp_max):
		var back := int(floor(float(span) * float(ASLEEP) / float(AWAKE + ASLEEP) * float(cfg.rest_hp_per_hour) / 3600.0))
		e.hp = mini(int(e.hp_max), int(e.hp) + back)
	if int(e.wounds) > 0 and world.time % Clock.DAY < span and float(cfg.strength_recover_per_day) > 0.0:
		var w := mini(int(e.wounds), maxi(1, roundi(float(cfg.strength_recover_per_day))))
		e.attributes["strength"] = int(e.attributes.get("strength", 10)) + w
		e.wounds = int(e.wounds) - w
		world.record("recovered", [e.id], {"strength": w})


## Eats a day's worth (the need's daily drain) from the pack and every store at home. Food is
## taken at the start of the day; the day's drain follows.
## 0.50.3 (playtest: "make sure 'eat' prioritises the closest to rotten food in both pack and
## store"): what is mostly for the need first (a drink only when there is no food), then the
## stack nearest to spoiling, wherever it is, then the kind that keeps least (food_order). It
## was the pack first, then the stores in turn, each by the kind's keeping, not the stack's.
static func _eat(world, defs, e, need: String, larders: Array, food_order: Array, share := 1.0) -> void:
	var d: Dictionary = defs.get_def("needs", need)
	var want: float = 100.0 / d.change.empty_after_hours * 24.0 * share + maxf(0.0, 100.0 - e.needs[need]) * 0.5
	var keep: Dictionary = Livestock.herd_keep(world, defs, Places.home_id(world, e))   # 0.87: the herd's grain kept back
	var got := _take_soonest(world, defs, e, [e.inventory] + larders, _rank_in(food_order), "nutrition", want, true, keep)
	e.needs[need] = minf(100.0, e.needs[need] + got)
	e.t2["fed"] = got >= want * 0.8  # a hungry day is one without a proper meal


## 0.50.3: the day's drink. A drink that will spoil (milk) is drunk from the pack and the stores
## before the stream, nearest to spoiling first, as Drink in the bubble drinks it before water;
## the stream does the rest. (It used to be eaten as food in the day step, and now food comes
## first for hunger, so it would sit there and turn.)
static func _drink(world, defs, e, need: String, larders: Array, share := 1.0) -> void:
	var d: Dictionary = defs.get_def("needs", need)
	var want: float = 100.0 / d.change.empty_after_hours * 24.0 * share
	_take_soonest(world, defs, e, [e.inventory] + larders, _drinks_that_spoil(defs), "hydration", want, false)
	e.needs[need] = 100.0


## Takes up to `want` of `prop` from the lists, by (mostly for it, hours left, rank), whole
## portions, through the ledger. `rank`: item -> its place among what may be taken. `fallback`:
## what is mostly for something else is taken once nothing mostly for this is left.
## 0.87 `keep` (Livestock.herd_keep): grain kept back in the stores (not the pack, `lists[0]`) for
## the herd: the first pass takes none of it past what is free; a second takes it only if the
## want is still unmet (nothing else left).
static func _take_soonest(world, defs, e, lists: Array, rank: Dictionary, prop: String, want: float, fallback: bool, keep := {}) -> float:
	var got := _take_plate(world, defs, e, lists, rank, want, keep) if prop == "nutrition" else 0.0
	if keep.is_empty():
		return got + _take_pass(world, defs, e, lists, rank, prop, want - got, fallback, {})
	var free := {}
	for item in keep:
		var n := 0
		for i in range(1, lists.size()):
			n += Inventory.count(lists[i], String(item))
		free[String(item)] = maxi(0, n - int(keep[item]))
	got += _take_pass(world, defs, e, lists, rank, prop, want - got, fallback, free)
	if got < want:
		got += _take_pass(world, defs, e, lists, rank, prop, want - got, fallback, {})
	return got


## 1.7.1 (eat_varied): first a helping each of what they haven't had lately, for whoever Comfort tells to look
## for it (Comfort.looks_for; most days nobody). What it gave.
static func _take_plate(world, defs, e, lists: Array, rank: Dictionary, want: float, keep: Dictionary) -> float:
	var Comfort = Lazy.l("res://sim/systems/comfort.gd")
	var short: float = Comfort.looks_for(world, defs, e)
	if short <= 0.0 or want <= 0.0:
		return 0.0
	var at := {}   # item -> [hours left, the list it is in, how many in the stores]
	for stacks in lists:
		for st in stacks:
			var item := String(st.item)
			if int(st.qty) <= 0 or not rank.has(item) or int(_eat_info(defs, item, "nutrition")[0]) != 0 or float(_eat_info(defs, item, "nutrition")[1]) <= 0.0:
				continue
			var left := Places.spoil_left(defs, st)
			var a = at.get(item)
			if a == null:
				a = [left, stacks, 0]
				at[item] = a
			elif left < float(a[0]):
				a[0] = left
				a[1] = stacks
			if not is_same(stacks, lists[0]):
				a[2] += int(st.qty)
	var foods: Array = at.keys().filter(func(i): return not keep.has(i) or int(at[i][2]) > int(keep[i]))
	foods.sort_custom(func(a, b): return at[a][0] < at[b][0] or (at[a][0] == at[b][0] and int(rank[a]) < int(rank[b])))
	var got := 0.0
	for item in Comfort.plate(world, defs, e, foods, short):
		if got >= want:
			break
		Inventory.take(at[item][1], item, 1)
		world.ledger_change(item, -1)
		Comfort.ate(world, e, item)
		got += float(_eat_info(defs, item, "nutrition")[1])
	return got


## One pass of `_take_soonest`; `free` {item: n}: at most n of each listed item from the stores
## (`lists` past the pack), counted down as taken.
static func _take_pass(world, defs, e, lists: Array, rank: Dictionary, prop: String, want: float, fallback: bool, free: Dictionary) -> float:
	var got := 0.0
	# [mostly for it (0) or not (1), hours left, rank, list, item, per portion]: one a kind a list
	var cands := []
	for stacks in lists:
		if stacks.is_empty():
			continue
		var at := {}
		for st in stacks:
			var r = rank.get(st.item)
			if r == null or int(st.qty) <= 0:
				continue
			var left := Places.spoil_left(defs, st)
			var i = at.get(st.item)
			if i == null:
				var info: Array = _eat_info(defs, String(st.item), prop)
				at[st.item] = cands.size()
				cands.append([info[0], left, int(r), stacks, String(st.item), info[1]])
			elif left < float(cands[i][1]):
				cands[i][1] = left
	var mostly := cands.any(func(c): return int(c[0]) == 0)
	while got < want and not cands.is_empty():
		var bi := 0
		for i in range(1, cands.size()):
			if _sooner(cands[i], cands[bi]):
				bi = i
		var c: Array = cands[bi]
		cands.remove_at(bi)
		if int(c[0]) == 1 and (mostly or not fallback):
			continue   # (for something else: only when nothing for this is left, and never for a drink)
		var item: String = c[4]
		var per: float = c[5]
		var have := Inventory.count(c[3], item)
		var capped: bool = free.has(item) and not is_same(c[3], lists[0])
		if capped:
			have = mini(have, int(free[item]))
		var n := mini(have, int(ceil((want - got) / per)))
		if n <= 0:
			continue
		if capped:
			free[item] = int(free[item]) - n
		Inventory.take(c[3], item, n)
		world.ledger_change(item, -n)
		got += n * per
		if prop == "nutrition":
			Lazy.l("res://sim/systems/comfort.gd").ate(world, e, item)   # 0.39: for Comfort's variety
	return got


static func _sooner(a: Array, b: Array) -> bool:
	if int(a[0]) != int(b[0]):
		return int(a[0]) < int(b[0])
	if float(a[1]) != float(b[1]):
		return float(a[1]) < float(b[1])
	return int(a[2]) < int(b[2])


## [0 if the item is mostly for `prop` else 1, its amount of it], fixed by the data.
static var _eat_info_defs = null
static var _eat_info_cache := {}

static func _eat_info(defs, item: String, prop: String) -> Array:
	if _eat_info_defs != defs:
		_eat_info_defs = defs
		_eat_info_cache = {}
	var k := item + "|" + prop
	var got = _eat_info_cache.get(k)
	if got == null:
		got = [0 if Places.mostly_for(defs, item, prop) else 1, Places.food_value(defs, item, prop)]   # 0.57: raw meat isn't eaten as it is
		_eat_info_cache[k] = got
	return got


## 0.50.3: item -> rank for the drinks that spoil and are mostly for thirst (milk), fixed by the data.
static var _drinks_defs = null
static var _drinks_cache := {}

static func _drinks_that_spoil(defs) -> Dictionary:
	if _drinks_defs != defs:
		_drinks_defs = defs
		_drinks_cache = {}
		for id in defs.ids("items"):
			var it: Dictionary = defs.get_def("items", id)
			if float(it.get("properties", {}).get("hydration", 0.0)) > 0.0 and it.has("spoilage") and Places.mostly_for(defs, id, "hydration"):
				_drinks_cache[id] = _drinks_cache.size()
	return _drinks_cache


## 0.46 (speed): the needs drink or food meets, [id, "hydration" | "nutrition"], in id order:
## fixed by the data (asked of it per person per day).
static var _satisfied_defs = null
static var _satisfied_cache := []

static func _satisfied(defs) -> Array:
	if _satisfied_defs != defs:
		_satisfied_cache = []
		for id in defs.ids("needs"):
			var prop: String = defs.get_def("needs", id).get("satisfied_by", "")
			if prop == "hydration" or prop == "nutrition":
				_satisfied_cache.append([id, prop])
		_satisfied_defs = defs
	return _satisfied_cache


## 0.46 (speed): item -> its place in `order` (the list _food_order hands out), kept with it.
static var _rank_of := []
static var _rank := {}

static func _rank_in(order: Array) -> Dictionary:
	if _rank_of.size() != 1 or not is_same(_rank_of[0], order) or _rank.size() != order.size():
		_rank = {}
		for i in order.size():
			_rank[order[i]] = i
		_rank_of = [order]
	return _rank


## 0.38: every store at home, as stack lists, the one holding the food nearest to spoiling
## first (so that's eaten before fresh food in the next hut).
static func _larders(world, defs, home: Rect2i) -> Array:
	var ss: Array = Places.stores(world, defs, home)
	var soonest := {}
	for s in ss:
		var m := INF
		for st in s.storage:
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				m = minf(m, Places.spoil_left(defs, st))
		soonest[s.id] = m
	ss.sort_custom(func(a, b): return soonest[a.id] < soonest[b.id] if soonest[a.id] != soonest[b.id] else int(a.id) < int(b.id))
	return ss.map(func(s): return s.storage)


## 0.46: for each food the day's gathering could bring in that won't keep, how many more of it
## the household can use (Priorities.fresh_room): {item: n}. Lasting food isn't listed.
static func _fresh_rooms(world, defs, home: Rect2i, people: int, foods: Array) -> Dictionary:
	var out := {}
	var stock = null
	for pid in foods:
		for o in defs.get_def("processes", pid).outputs:
			var item := String(o.item)
			if out.has(item) or not Priorities.perishable(defs, item):
				continue
			if stock == null:
				stock = Places.stock(world, defs, home)
			out[item] = Priorities.fresh_room(world, defs, home, people, item, stock)
	return out


## Items of a process's yield there's room for today (1 << 30 when none of it spoils soon).
static func _fresh_cap(defs, pid: String, fresh: Dictionary) -> int:
	var cap := 1 << 30
	for o in defs.get_def("processes", pid).outputs:
		if fresh.has(String(o.item)):
			cap = mini(cap, int(fresh[String(o.item)]))
	return cap


## `n` of a process's yield brought in: the room shrinks by its food for it and for whatever keeps
## longer (eaten after it, from one larder: as Priorities.fresh_room counts).
static func _fresh_used(defs, pid: String, n: int, fresh: Dictionary) -> void:
	if n <= 0:
		return
	var food := 0.0
	var keeps := 0.0
	for o in defs.get_def("processes", pid).outputs:
		var od: Dictionary = defs.get_def("items", o.item)
		food += float(od.get("properties", {}).get("nutrition", 0.0)) * float(n)
		keeps = maxf(keeps, float(od.get("spoilage", {}).get("fresh_for_hours", 1e9)))
	for item in fresh.keys():
		var d: Dictionary = defs.get_def("items", item)
		if float(d.spoilage.fresh_for_hours) >= keeps:
			fresh[item] = maxi(0, int(fresh[item]) - int(ceil(food / float(d.properties.nutrition))))


## Food items, most perishable first; and the items that burn. Fixed by the data.
static var _food_order_cache := []
static var _fuel_items_cache := []


static func _food_order(defs) -> Array:
	if _food_order_cache.is_empty():
		var out := []
		for id in defs.ids("items"):
			if defs.get_def("items", id).get("properties", {}).get("nutrition", 0.0) > 0.0:
				out.append(id)
		out.sort_custom(func(a, b):
			var fa: float = defs.get_def("items", a).get("spoilage", {}).get("fresh_for_hours", 1e9)
			var fb: float = defs.get_def("items", b).get("spoilage", {}).get("fresh_for_hours", 1e9)
			return fa < fb if fa != fb else a < b)
		_food_order_cache = out
	return _food_order_cache


static func _fuel_items(defs) -> Array:
	if _fuel_items_cache.is_empty():
		for id in defs.ids("items"):
			if defs.get_def("items", id).get("properties", {}).get("fuel", 0.0) > 0.0:
				_fuel_items_cache.append(id)
	return _fuel_items_cache


## Hours of work on a gathering process: whole rounds, each like one in the bubble
## (yield by skill, skill growing), capped by the land's daily supply, into `into`
## (a store's stacks, or a pack). Returns hours used.
## 0.58 (everything in its place): `home` given (the household's day), what's gathered goes into
## the store at home it belongs in (Places.store_for: the hay to the storehouse, the berries to
## the cellar or a hut), `into` only when no store has room: one rule with the bubble's.
## 0.60: `cap` items at most this call (the room for what won't keep), as a `supply` copy capped
## below the land's says it for a plan's or a craft's want (rounds_allowed).
static func _work(world, defs, e, pid: String, hours: float, into: Array, slots: int, supply: Dictionary, taken: Dictionary, home := Rect2i(), cap := 1 << 30) -> float:
	var d: Dictionary = defs.get_def("processes", pid)
	Smithing.Tools.fetch(world, defs, e, d)   # 0.54.2: the household's tool for it, from the store
	if Smithing.Tools.refusal(defs, e, d) != "":
		return 0.0
	Smithing.Tools.take_up(defs, e, d)
	var per_round: float = d.labour_minutes * Work.aided(defs, e, d, "labour_mult") * AI.Carts.day_mult(world, defs, e, d) / 60.0 / maxf(Needs.work_capacity(defs, e), 0.05)   # 0.43: a knife at the reeds; 0.65: a household's cart, fewer runs home with the heavy
	var rounds := int(floor(hours / per_round))
	# 0.50 (systems/land.gd): on the ground about home the household works today, as hard as
	# it has been worked, and what they take is laid on it at the day's turn.
	var land := 1.0
	var wild: bool = Land.wild(defs, pid)
	var hid := Places.home_id(world, e)
	if wild:
		land = Land.abstract_yield(world, defs, hid, pid)
	# The supply caps the rounds (0.60: in rounds, as the bubble's tiles; a want in items).
	rounds = rounds_allowed(world, defs, e, d, pid, rounds, supply, taken, land, cap)
	rounds = Lazy.l("res://sim/systems/stone.gd").take(world, defs, hid, pid, rounds)   # 1.5: stone comes off real ground, which runs out
	if rounds <= 0:
		return 0.0
	# All the day's rounds at once: the yield of `rounds` rounds, one random draw for the fraction.
	if wild:
		Land.draw_abstract(world, defs, hid, pid, float(rounds))
		Lazy.l("res://sim/systems/restless.gd").hunted(world, defs, hid, pid, int(e.id), float(rounds))   # 1.6 (dead_game): who hunted
	for o in d.outputs:
		var n: int = Work.yield_of(world, defs, e, d, float(int(o.qty) * rounds) * land, 1 if land >= 1.0 else 0) if wild else Work._yield(world, defs, e, d, int(o.qty) * rounds)
		if wild:
			Land.stat("abstract", pid, float(rounds), n, land)
		if home.size == Vector2i.ZERO or not Places.put_at(world, defs, e, home, String(o.item), n):
			if Inventory.count(into, o.item) == 0 and into.size() >= slots:
				continue  # no room: the day's picking is wasted
			Inventory.add(into, o.item, n)
		world.ledger_change(o.item, n)
		taken[pid] = taken.get(pid, 0) + n
		if tally != null:
			tally[hid] = float(tally.get(hid, 0.0)) + n * float(defs.get_def("items", String(o.item)).get("properties", {}).get("nutrition", 0.0))
	took_rounds(d, pid, rounds, taken)
	if Why.on:   # 1.3 (report_parity, debug builds only): the day's gathering records no event
		Why.by(world, e, pid)
	Smithing.Tools.wear_out(world, defs, e, d, rounds)   # 0.91: the day's rounds may break a snare (one draw)
	Work.finds_abstract(world, defs, e, d, rounds, into)   # 0.46: the rare berries some bushes bear (0.60: a snarer's pelts)
	Work.grow_skill(defs, e, d.get("skill", ""), per_round * rounds)
	return per_round * rounds


## 0.60: of `rounds`, those the day still allows `e` at `pid`. The land's supply (the place's,
## `_supply_for`, in a round's own quantity) is taken a round's share a round, `#pid` in
## `taken`, whatever the round yields in the hands that work it: a master forager picks a bush
## as bare as a child does, and gets more from it (as a tile in the bubble). A caller's want in
## items (a `supply` copy capped below the land's for a plan, a craft, the hay; or `cap`) is
## met by what a round yields them today: x their own hand, the ground and the knife.
static func rounds_allowed(world, defs, e, d: Dictionary, pid: String, rounds: int, supply: Dictionary, taken: Dictionary, land: float, cap := 1 << 30) -> int:
	var per_round_items := 0
	for o in d.outputs:
		per_round_items += int(o.qty)
	per_round_items = maxi(per_round_items, 1)
	var full: int = land_supply(world, defs, e, pid, supply)
	rounds = mini(rounds, int(ceil(float(full - int(taken.get("#" + pid, 0))) / per_round_items)))
	var want: int = cap
	var given: int = int(supply.get(pid, 1 << 30))
	if given < full:
		want = mini(want, given - int(taken.get(pid, 0)))
	if want < (1 << 29):
		var each: float = float(per_round_items) * Work.yield_mult(defs, e, d) * Work.aided(defs, e, d, "yield_mult") * land
		rounds = mini(rounds, int(ceil(float(want) / maxf(each, 0.05))))
	return rounds


## The land's own daily supply of `pid` for `e`'s home (the map's, before any caller's cap), else
## what `supply` says.
static func land_supply(world, defs, e, pid: String, supply: Dictionary) -> int:
	var hid := Places.home_id(world, e)
	for p in world.map.places:
		if String(p.id) == hid:
			return int(_supply_of(world, defs, p, pid).get(pid, 1 << 30))
	return int(supply.get(pid, 1 << 30))


## 1.6: the same, all of it at once, for the village `hid` (Longing asks after every gathering together).
static func land_today(world, defs, hid: String) -> Dictionary:
	for p in world.map.places:
		if String(p.id) == hid:
			return _supply_for(world, defs, p)
	return {}


## The land's share of `rounds` taken (rounds_allowed).
static func took_rounds(d: Dictionary, pid: String, rounds: int, taken: Dictionary) -> void:
	var per_round_items := 0
	for o in d.outputs:
		per_round_items += int(o.qty)
	taken["#" + pid] = int(taken.get("#" + pid, 0)) + maxi(per_round_items, 1) * rounds


## 0.46 (learning, systems/leanings.gd): a day's spare hours go to the skill they set out to
## master (a life aim), else the one they lean to (`ai.focus`): a gathering of it the land
## gives today, into the store, as the bubble's pursue_aim does; with none, honed at
## Leanings.PRACTICE_RATE of doing (a healer's herbs, a smith's forms: no work to show).
static func _practise(world, defs, e, hours: float, into: Array, slots: int, supply: Dictionary, taken: Dictionary, home := Rect2i()) -> void:
	# 0.53 (systems/training.gd): while the village keeps a watch, a guard's spare hours go to
	# drilling first, with a yard (or the butts and a bow) at home, as the bubble's guard does
	var Training = Lazy.l("res://sim/systems/training.gd")
	var gs: String = Training.guard_skill(world, defs, e)
	if gs != "":
		for sk_g in [gs, "melee" if gs == "ranged" else "ranged"]:
			var rate: float = Training.home_rate(world, defs, e, sk_g)
			if rate > 0.0:
				Work.grow_skill(defs, e, sk_g, hours * rate)
				return
	var sk := ""
	var g: Dictionary = e.ai.get("aim", {})
	if not g.is_empty() and String(g.get("skill", "")) != "" and defs.has("goals", String(g.get("id", ""))) \
			and String(defs.get_def("goals", String(g.id)).kind) in ["skill_level", "skill"]:
		sk = String(g.skill)
	else:
		sk = String(e.ai.get("focus", ""))
	if sk == "" or not defs.has("skills", sk):
		return
	for pid in _gathers_of(defs, sk):
		var pd: Dictionary = defs.get_def("processes", pid)
		if Smithing.Tools.needs_tool(defs, pd) and not Smithing.Tools.available(world, defs, e, pd):
			continue   # 0.54.2: mining wants a pickaxe carried or free at home
		if supply.has(pid) and _in_season(world, defs, pid):
			if _work(world, defs, e, pid, hours, into, slots, supply, taken, home) > 0.0:
				return
	# 0.52 (systems/training.gd): a fighting skill, with a yard (or the butts and a bow) at home,
	# is drilled at the full rate, as in the bubble
	Work.grow_skill(defs, e, sk, hours * maxf(Leanings.PRACTICE_RATE, Training.home_rate(world, defs, e, sk)))


## The gathering processes of a skill, listed order: fixed by the data.
static var _gathers_defs = null
static var _gathers := {}

static func _gathers_of(defs, sk: String) -> Array:
	if _gathers_defs != defs:
		_gathers = {}
		_gathers_defs = defs
	var got = _gathers.get(sk)
	if got != null:
		return got
	var out := []
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("skill", "")) == sk and String(d.kind) == "gather" and d.get("requires", {}).has("terrain_tag") and not d.get("requires", {}).has("tool") and not d.get("tracks", false):   # (1.1: tracks bring nothing home, as in AI._gathers_by; 0.54.2: a tool_any one too: _practise asks whether one is to hand)
			out.append(pid)
	_gathers[sk] = out
	return out


## Hours on winter clothes: the inputs gathered into the pack (like a hut's materials),
## then the craft, all at once when the pack holds everything.
static func _clothes(world, defs, e, hours: float, supply: Dictionary, taken: Dictionary) -> float:
	var pid := AI.clothing_process(defs, e, world)
	if pid == "":
		return 0.0
	var d: Dictionary = defs.get_def("processes", pid)
	var used := 0.0
	var ready := true
	for i in d.inputs:
		var short: int = int(i.qty) - Inventory.count(e.inventory, i.item)
		if short <= 0:
			continue
		var gpid := AI.gather_for(defs, i.item)
		if used < hours and supply.has(gpid) and _in_season(world, defs, gpid):
			var sub_supply := supply.duplicate()
			sub_supply[gpid] = mini(supply.get(gpid, 1 << 30), taken.get(gpid, 0) + short)
			used += _work(world, defs, e, gpid, hours - used, e.inventory, 1 << 30, sub_supply, taken)
		if Inventory.count(e.inventory, i.item) < int(i.qty):
			ready = false
	var labour: float = d.labour_minutes / 60.0 / maxf(Needs.work_capacity(defs, e), 0.05)
	labour /= maxf(1.0, Lazy.l("res://sim/systems/buildings.gd").beside(world, defs, e, "craft_pace", String(d.get("skill", "")))) \
			* (1.0 + Lazy.l("res://sim/systems/bent.gd").craft(world, defs, e, "craft_pace", String(d.get("skill", ""))))   # 0.40: a workshop at home; 0.60: its ways
	if not ready or used + labour > hours:
		return used
	var tree = null
	if d.get("sings_tree", false):   # 0.95: bark armour takes the living tree nearest home (Oaksong.tree_spot: the bubble's rule), at its price
		var Oak = Lazy.l("res://sim/systems/oaksong.gd")
		var ts: Vector2i = Oak.tree_spot(world, defs, Oak.home_from(world, e))
		tree = Oak.tree_beside(world, defs, ts) if ts.x >= 0 else null
		if tree == null or Oak.refusal(world, defs, e, d) != "":
			return used
	if d.has("sung") and Lazy.l("res://sim/systems/oaksong.gd").falters(world, defs, e, d, String(d.id)):   # 1.5 (scarred_land_costs)
		return used + labour
	var over_q: int = Quality.over_grade(defs, d, e.inventory)   # 1.3.2: a thing made over comes out no plainer
	var saved := Quality.spend_inputs(world, defs, e, d, e.inventory)
	if d.has("sung"):
		Lazy.l("res://sim/systems/oaksong.gd").paid(world, defs, e, d)   # 0.95: a song's rest, and the land's strain (as Work._complete)
	if tree != null and Lazy.l("res://sim/systems/oaksong.gd").take_tree(world, defs, e, tree).is_empty():
		tree = null
	var made := {}
	var grades := {}
	var mix := {}
	for o in d.outputs:
		var q := Quality.add_made(world, defs, e, d, e.inventory, o.item, int(o.qty), mix, over_q)
		if q > 0:
			grades[o.item] = q
		world.ledger_change(o.item, int(o.qty))
		made[o.item] = int(o.qty)
	Work.grow_skill(defs, e, d.get("skill", ""), labour)
	var md := Work.made_data(pid, made, grades, saved, mix)
	if tree != null:
		md["tree"] = [tree.x, tree.y]
	world.record("made", [e.id], md)
	return used + labour


## A settlement short of beds plans a hut on open ground at home (one at a time).
static func _hut_plan(world, defs, place: Dictionary, members: Array):
	var home: Rect2i = place.area
	var _pp := Prof.t()
	if not members.is_empty():   # 1.5 (systems/village_lights.gd): a comfortable home's lights, as the live want has it, whatever else is planned
		var Pl = Lazy.l("res://sim/systems/priorities.gd")
		var lt: String = Pl.light_wanted(world, defs, Places.home_id(world, members[0]))
		if lt != "":
			Pl.plan(world, defs, members[0], lt)
	_pp = Prof.lap("hut lights", _pp)
	var standing := standing_plan(world, defs, place)
	_pp = Prof.lap("hut standing", _pp)
	if standing[0] != null:
		return standing[0]
	if standing[1]:
		return null   # (plans stand at home: no new one until they're done)
	if not members.any(func(e): return e.bed == null) and not Lazy.l("res://sim/systems/children.gd").wants_room(world, defs, String(place.id), members):   # 0.84: nor a child without a bed, nor a couple with no room for one
		_pp = Prof.lap("hut wants_room", _pp)
		# 1.3 (villages_ready; the designer: "Noticed the first thing the village did was build a bunch of
		# fields. I think the idea is the villages are "done" as in functional according to their theme by
		# the time you get there as a new player, so the Sim might need adjusting if there's a big need gap
		# as soon as the village is created"): the day step dug no fields (only the live want did), so a
		# land lived by the day step, or a village far off in tier 3, met the player with every field still
		# to dig. Now the live rule, the same want (Priorities._field_want) and the same site
		# (Priorities.plan), first as live has it (fields before beds and pens). Only while the player is
		# away from this land (a stub: the month a new land is lived before they arrive, or the home they
		# left): in play the live want digs them, and a field standing at home here took the day step's
		# hands from pens, stones, projects, felling, rods, and snares
		var Pri = Lazy.l("res://sim/systems/priorities.gd")
		var pc_e = world.pc_entity()
		if pc_e != null and pc_e.ai.has("away") and not members.is_empty() and not Pri._field_want(world, defs, home, members, Places.stock(world, defs, home), String(place.id)).is_empty() \
				and Pri.plan(world, defs, members[0], Pri.FIELD) == "":
			return world.plans[-1]
		_pp = Prof.lap("hut fields", _pp)
		# 0.57 (systems/pens.gd): a pen over its room built onto, or one for a second kind
		var pw: Dictionary = Lazy.l("res://sim/systems/pens.gd").want(world, defs, String(place.id), home)
		_pp = Prof.lap("hut pens", _pp)
		if not pw.is_empty() and not members.is_empty() and Building.place(world, defs, String(pw.type), Vector2i(int(pw.at[0]), int(pw.at[1])), members[0].id) == "":
			return world.plans[-1]
		# 0.38 playtest: hens and a pen and no nest: one beside the pen (as Priorities wants it live)
		var nest: String = Livestock.nest_wanted(world, defs, place.id, home)
		_pp = Prof.lap("hut nest", _pp)
		if nest != "" and not members.is_empty():
			var at: Vector2i = Livestock.nest_site(world, defs, home, nest, String(place.id))
			if at.x >= 0 and Building.place(world, defs, nest, at, members[0].id) == "":
				return world.plans[-1]
		# 0.50: standing stones, where the household knows its land is strained (systems/strain.gd)
		var sw: Dictionary = Lazy.l("res://sim/systems/strain.gd").shrine_want(world, defs, place.id, members)
		_pp = Prof.lap("hut stones", _pp)
		var raiser_s = world.entities.get(int(sw.get("by", -1)))
		if raiser_s != null and Lazy.l("res://sim/systems/priorities.gd").plan(world, defs, raiser_s, String(sw.type)) == "":
			return world.plans[-1]
		# 0.81: a shrine for a god followed at home, or one raised a level (systems/gods.gd)
		var gw: Dictionary = Lazy.l("res://sim/systems/gods.gd").shrine_want(world, defs, place.id, members)
		_pp = Prof.lap("hut gods", _pp)
		var raiser_g = world.entities.get(int(gw.get("by", -1)))
		if raiser_g != null and Lazy.l("res://sim/systems/priorities.gd").plan(world, defs, raiser_g, String(gw.type), int(gw.get("on", -1))) == "":
			return world.plans[-1]
		# 0.54: spun yarn or thread and nothing to weave it on: a loom (systems/textiles.gd)
		var lw: Dictionary = Lazy.l("res://sim/systems/textiles.gd").loom_want(world, defs, place.id, members)
		_pp = Prof.lap("hut loom", _pp)
		var raiser_l = world.entities.get(int(lw.get("by", -1)))
		if raiser_l != null and Lazy.l("res://sim/systems/priorities.gd").plan(world, defs, raiser_l, "loom") == "":
			return world.plans[-1]
		# 0.40: a building one of them knows the plan of and the home needs (systems/buildings.gd)
		if members.any(func(e): return not e.ai.get("plans", []).is_empty()) or not Lazy.l("res://sim/systems/bent.gd").strengths(world, defs, String(place.id)).is_empty():   # (0.54: or its ways call for something)
			var warned := members.any(func(e): return world.time < int(e.ai.get("threat_until", 0)))
			_pp = Prof.lap("hut plans_known", _pp)
			var bw: Dictionary = Lazy.l("res://sim/systems/buildings.gd").want(world, defs, place.id, home, members, warned)
			_pp = Prof.lap("hut buildings.want", _pp)
			var by = world.entities.get(int(bw.get("by", -1)))
			if by != null and Lazy.l("res://sim/systems/priorities.gd").plan(world, defs, by, String(bw.type)) == "":
				return world.plans[-1]
			if not bw.is_empty():
				return null
		# 0.46: else a building of theirs raised to its better kind (systems/upgrades.gd)
		var uw: Dictionary = Lazy.l("res://sim/systems/upgrades.gd").want(world, defs, place.id, home, members)
		_pp = Prof.lap("hut upgrades", _pp)
		var raiser = world.entities.get(int(uw.get("by", -1)))
		if raiser != null and Lazy.l("res://sim/systems/priorities.gd").plan(world, defs, raiser, String(uw.type), int(uw.on)) == "":
			return world.plans[-1]
		if uw.is_empty():   # 1.0 (systems/surplus.gd): past enough, the station an aim at home wants
			var sw2: Dictionary = Lazy.l(SURPLUS).station_want(world, defs, String(place.id), home, members)
			var raiser2 = world.entities.get(int(sw2.get("by", -1)))
			if raiser2 != null and Lazy.l("res://sim/systems/priorities.gd").plan(world, defs, raiser2, String(sw2.type)) == "":
				return world.plans[-1]
			if sw2.is_empty():   # 1.6 (systems/doings.gd): a stone gate, a temple
				var dw: Dictionary = Lazy.l("res://sim/systems/doings.gd").raise_want(world, defs, String(place.id), home, members)
				var raiser3 = world.entities.get(int(dw.get("by", -1)))
				if raiser3 != null and Lazy.l("res://sim/systems/priorities.gd").plan(world, defs, raiser3, String(dw.type), int(dw.on)) == "":
					return world.plans[-1]
		return null
	var type := ""
	for id in defs.listed("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if d.get("capacity", 0) > 0 and d.has("build"):
			type = id
			break
	if type == "":
		return null
	_pp = Prof.lap("hut bed_wanted", _pp)
	for y in range(home.position.y, home.end.y):
		for x in range(home.position.x, home.end.x):
			if Building.placement_problem(world, defs, type, Vector2i(x, y)) == "":
				Building.place(world, defs, type, Vector2i(x, y), members[0].id)
				Prof.lap("hut scan found", _pp)
				return world.plans[-1]
	_pp = Prof.lap("hut scan none", _pp)
	if Lazy.l("res://sim/systems/wear.gd").clear_for(world, defs, members[0], home) == "":
		return world.plans[-1]   # 0.47: no room for the hut: a ruin at home cleared first
	Prof.lap("hut clear_for", _pp)
	return null


## The plan at home to work today: [a mend, else a workable plan whose materials can be had, or
## null; whether a plan stands waiting for its materials]. (0.49: tier 3's members ask this
## alone, at their own minute; the household's minute may begin a plan.)
static func standing_plan(world, defs, place: Dictionary) -> Array:
	var home: Rect2i = place.area
	var waiting := false
	var stock = null
	var ok = null
	for pl in world.plans:   # 0.47: a mend first (systems/wear.gd)
		if pl.has("mend") and Building.of_home(world, pl, home):
			if stock == null:
				stock = Places.stock(world, defs, home)
			if _can_supply(world, defs, place, pl, stock):
				return [pl, false]
	for pl in world.plans:
		if ok != null and not bool(defs.get_def("structures", String(pl.type)).get("lamp", false)):
			continue
		if Building.of_home(world, pl, home) and Lazy.l("res://sim/systems/bridges.gd").workable(world, defs, pl) and not pl.has("proj"):   # 0.44: a bridge laid for home, section by section (1.0: the village's project is worked last: Projects.member_day)
			# 0.46: a plan whose materials can't be had today (none in store, none the land
			# about gives this season) waits, and the next plan at home is worked: one stuck
			# plan stood in the way of every other for the century.
			if stock == null:
				stock = Places.stock(world, defs, home)
			if _can_supply(world, defs, place, pl, stock):
				if bool(defs.get_def("structures", String(pl.type)).get("lamp", false)):   # 1.5 (village_lights): half an hour's work: before the long ones
					return [pl, false]
				if ok == null:
					ok = pl
				continue
			waiting = true
	return [ok, waiting and ok == null]


## 0.46: whether every material a plan still needs is in a store at home or gathered from the
## land about home this season.
static func _can_supply(world, defs, place: Dictionary, pl: Dictionary, stock: Array) -> bool:
	var need := Building.missing(defs, pl)
	if need.is_empty():
		return true
	var supply := _supply_for(world, defs, place)
	for item in need:
		if Inventory.count(stock, item) > 0:
			continue
		if not _gatherers(defs, item).any(func(pid): return int(supply.get(pid, 0)) > 0 and _in_season(world, defs, pid)):
			return false
	return true


## Hours on the hut: its materials gathered (into the pack, then handed over), then labour.
static func _build(world, defs, e, plan: Dictionary, hours: float, supply: Dictionary, taken: Dictionary) -> float:
	var used := 0.0
	if Building.get_plan(world, int(plan.id)) == null:
		return used   # 0.38 playtest: finished by a housemate earlier today (a half-hour nest: it was built twice, its thatch unledgered)
	var need := Building.missing(defs, plan)
	if not need.is_empty():   # 0.46: what the stores at home hold first (as live villagers fetch it: 0.45)
		Building.deliver(world, defs, e, plan, Places.stores(world, defs, Places.area(world, Places.home_id(world, e))).map(func(s): return s.storage))
		need = Building.missing(defs, plan)
	for item in need:
		if used >= hours:
			break
		for pid in _gatherers(defs, item):
			if not _in_season(world, defs, pid):
				continue
			var sub_supply := supply.duplicate()
			sub_supply[pid] = mini(supply.get(pid, 1 << 30), taken.get(pid, 0) + need[item])
			used += _work(world, defs, e, pid, hours - used, e.inventory, 1 << 30, sub_supply, taken)
			break
	Building.deliver(world, defs, e, plan)
	if Building.missing(defs, plan).is_empty() and used < hours:
		var left := hours - used
		Smithing.Tools.fetch(world, defs, e, Smithing.Tools.BUILD_D)   # 0.85: the household's hammer
		Building.add_labour(world, defs, e, plan, int(left * Clock.HOUR))
		used = hours
	return used


## 0.45 (speed): the gathering processes that yield `item`, in listed order (the data
## decides: the same in every world). `_build` asked every process with a lambda, per
## member per day while a plan stood.
static var _gatherers_cache := {}

static func _gatherers(defs, item: String) -> Array:
	if not _gatherers_cache.has(item):
		var out := []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if d.kind == "gather" and d.outputs.any(func(o): return o.item == item):
				out.append(pid)
		_gatherers_cache[item] = out
	return _gatherers_cache[item]


## A settlement keeps a season and a half of food for everyone living there; past that
## the day's work goes elsewhere (there is only so much a store can hold, and so much
## picking worth doing).
const STORE_DAYS := 45.0


static func _food_target(world, defs, home: Rect2i, place_id := "") -> float:
	var people := 0
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and e.alive and e.bed != null and home.has_point(e.bed):
			people += 1
	var put_by: float = 1.0 + maxf(0.0, Lazy.l("res://sim/systems/bent.gd").effect(world, defs, place_id, "store"))   # 0.54: farmers and traders put more by
	return _per_person_day(defs) * maxf(float(people), 1.0) * STORE_DAYS * Years.store_mult(world, defs) * put_by   # 0.50: more put by when a lean season is foretold


static func _per_person_day(defs) -> float:
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if d.get("satisfied_by", "") == "nutrition" and d.change.driver == "constant":
			return 100.0 / d.change.empty_after_hours * 24.0
	return 12.5


static func _in_season(world, defs, pid: String) -> bool:
	var req: Dictionary = defs.get_def("processes", pid).get("requires", {})
	return not req.has("season") or Clock.season(world.time, defs.config.calendar) in req.season


## Items a day the land around a settlement can give for each gathering process: the
## tagged tiles within a day's reach of home (SUPPLY_RADIUS), each yielding a round every
## regrowth. Wider than the AI's hour-by-hour reach: with a whole day, people walk further.
const SUPPLY_RADIUS := 60
## 0.57 (perf057): every map place's supply (`_supply_for`, 13 ms a place on the dev PC, met first by
## a far village's first day of a session, inside one member's turn), a place a call, from
## AI.prewarm while time stands still. It reads the session's held ground (the masks), so it is
## the same whenever it is made. True while there was more.
static var _supply_warm := {}   # 1.1: map id|place|reach -> true once warmed (the supply's key has the reach in it)

static func warm_supply(world, defs) -> bool:
	for place in world.map.places:
		var r: Rect2i = Lazy.l("res://sim/systems/land.gd").reach_rect(world, String(place.id))
		var k := "%s|%s|%s" % [world.map_id, place.id, r]
		if not _supply_warm.has(k):
			_supply_warm[k] = true
			_supply_for(world, defs, place)
			return true
	return false


static func _supply_for(world, defs, place: Dictionary) -> Dictionary:
	var base := _supply_base(world, defs, place)
	base = Lazy.l("res://sim/systems/stone.gd").supply(world, defs, place, _less_felled(world, defs, place, base))   # 1.5 (rubble_runs_out): the stone really left about it
	base = Lazy.l("res://sim/systems/orchard.gd").supply(world, defs, place, base)   # 1.5 (fruit_trees): the crop on the trees that stand
	base = Work.Land.tower_supply(world, defs, place, base)   # 1.7 (tower_maps_used): and ground past the reach on its tower's maps
	return Lazy.l("res://sim/systems/prospect.gd").known_supply(world, defs, place, base)   # 0.96: and the ore of deposits it knows (systems/prospect.gd)


## 1.6 (speed): `_supply_for` where only `pid` is asked after, as every round of work does: the stone, the
## trees, and the ore are counted only for the gatherings that take them.
static func _supply_of(world, defs, place: Dictionary, pid: String) -> Dictionary:
	var base := _less_felled(world, defs, place, _supply_base(world, defs, place))
	var Stone = Lazy.l("res://sim/systems/stone.gd")
	if pid == Stone.QUARRY or pid == Stone.PICK:
		return Stone.supply(world, defs, place, base)
	var Orchard = Lazy.l("res://sim/systems/orchard.gd")
	if Orchard.cfg(defs).picks.has(pid):
		return Work.Land.tower_supply(world, defs, place, Orchard.supply(world, defs, place, base))
	if Work.Land.wild(defs, pid):
		return Work.Land.tower_supply(world, defs, place, base)
	var Prospect = Lazy.l("res://sim/systems/prospect.gd")
	return Prospect.known_supply(world, defs, place, base) if pid == Prospect.MINE else base


## 0.96 (designer: "if you cut down the trees, the game leaves. The game returns when the tree grows
## back. Farming villages have the best of both worlds"): a gathering with a `standing` list (small
## game, herbs) loses the tagged tiles those works have left bare (stumps) within the supply's reach,
## as Work.check refuses them in the bubble. Worked out once a game day a place (the stumps change by
## the day), from `world.depleted`'s entries alone: no walk over the map.
static var _felled := {}
static func _less_felled(world, defs, place: Dictionary, base: Dictionary) -> Dictionary:
	var day := int(world.time / Clock.DAY)
	var key := "%s|%d|%s|%d" % [world.map_id, world.get_instance_id(), place.id, day]   # (1.5: this world's own: another save of the same map has its own stumps)
	if _felled.has(key):
		return _felled[key]
	if _felled.size() > 256:
		_felled = {}
	var centre: Vector2i = (place.get("base", place.area) as Rect2i).get_center()
	var reach: Rect2i = Lazy.l("res://sim/systems/land.gd").reach_rect(world, String(place.id))   # 1.1 (reach_border): within the village's gathering reach
	var out := base
	var copied := false
	for pid in base:
		var standing: Array = Work.standing_of(defs, String(pid))
		if standing.is_empty():
			continue
		var d: Dictionary = defs.get_def("processes", pid)
		var tag := String(d.requires.terrain_tag)
		var seen := {}
		for sp in standing:
			var spots = world.depleted.get(String(sp))
			if spots == null:
				continue
			for p in spots:
				if int(spots[p]) > world.time and not seen.has(p) and (reach.has_point(p) if reach.size != Vector2i.ZERO and Lazy.l("res://sim/systems/land.gd").reach_holds(defs, tag) else maxi(absi(p.x - centre.x), absi(p.y - centre.y)) < SUPPLY_RADIUS) and world.map.has_tag(p, tag):
					seen[p] = true
		if seen.is_empty():
			continue
		var tiles: int = tag_tiles_in(world, reach, tag) if reach.size != Vector2i.ZERO and Lazy.l("res://sim/systems/land.gd").reach_holds(defs, tag) else tag_tiles_within(world, centre, tag, SUPPLY_RADIUS)
		if not copied:
			out = base.duplicate()
			copied = true
		out[pid] = int(floor(float(base[pid]) * maxf(0.0, float(tiles - seen.size())) / maxf(1.0, float(tiles))))
	_felled[key] = out
	return out


## 1.1 (reach_border): the tagged tiles within the village's gathering reach (Land.reach_rect: at
## least REACH_LEAST tiles from its ground, else its influence border), not SUPPLY_RADIUS about its
## centre; kept by the reach as well as the place (it widens a REACH_STEP at a time), so the same
## whenever made.
static func _supply_base(world, defs, place: Dictionary) -> Dictionary:
	var reach: Rect2i = Lazy.l("res://sim/systems/land.gd").reach_rect(world, String(place.id))
	var key := "%s|%s" % [world.map_id, place.id]
	if reach.size != Vector2i.ZERO:
		key += "|%d,%d,%d,%d" % [reach.position.x, reach.position.y, reach.size.x, reach.size.y]
	if _supply.has(key):
		return _supply[key]
	if _supply.size() > 512:
		_supply = {}
	var out := {}
	var centre: Vector2i = (place.get("base", place.area) as Rect2i).get_center()   # (0.72: the map's area: kept by place id, so the same whenever made)
	var by_tag := {}   # 0.49 (speed): a tag's tiles counted once, not once a process (2 s a place on the dev PC, 0.1 now: live, tier 3 meets it)
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", {})
		if d.kind != "gather" or not req.has("terrain_tag"):
			continue
		var tag := String(req.terrain_tag)
		if not by_tag.has(tag):
			by_tag[tag] = tag_tiles_in(world, reach, tag) if reach.size != Vector2i.ZERO and Lazy.l("res://sim/systems/land.gd").reach_holds(defs, tag) else tag_tiles_within(world, centre, tag, SUPPLY_RADIUS)
		var tiles: int = int(by_tag[tag])
		if tiles == 0 and reach.size != Vector2i.ZERO and pid in AI.FAR_FOR:
			tiles = tag_tiles_within(world, centre, tag, AI.FAR_NEAR)   # 1.3 (fire_whole_village): no wood left in the reach: the long walk for it, as the bubble's
		var per_round := 0
		for o in d.outputs:
			per_round += int(o.qty)
		var regrow: float = d.get("depletes_source", {}).get("regrows_after_days", 1.0)
		out[pid] = int(ceil(tiles * per_round / regrow))
	_supply[key] = out
	return out


## 0.49 (speed): how many tagged tiles AI._list_tag_spots(world, centre, tag, radius) names
## beside its spots, without making the list: a tagged tile counts when a walkable tile no
## more than radius - 1 from the centre (rings 0 to radius - 1) touches it or is it.
static func tag_tiles_within(world, centre: Vector2i, tag: String, radius: int) -> int:
	var lim := radius - 1
	if lim < 0:
		return 0
	return tag_tiles_in(world, Rect2i(centre.x - lim, centre.y - lim, 2 * lim + 1, 2 * lim + 1), tag)


## 1.1: the same count for the walkable tiles inside a rect (a village's reach).
static func tag_tiles_in(world, r: Rect2i, tag: String) -> int:
	var m = world.map
	var mask: PackedByteArray = m.tag_mask(tag)
	var walk: PackedByteArray = m.walk_mask()
	var w: int = m.width
	var h: int = m.height
	if r.size.x <= 0 or r.size.y <= 0:
		return 0
	var px0 := maxi(0, r.position.x)
	var px1 := mini(w - 1, r.end.x - 1)
	var py0 := maxi(0, r.position.y)
	var py1 := mini(h - 1, r.end.y - 1)
	var n := 0
	for y in range(maxi(0, py0 - 1), mini(h - 1, py1 + 1) + 1):
		var row := y * w
		for x in range(maxi(0, px0 - 1), mini(w - 1, px1 + 1) + 1):
			if mask[row + x] == 0:
				continue
			var near := false
			for qy in range(maxi(py0, y - 1), mini(py1, y + 1) + 1):
				var qrow := qy * w
				for qx in range(maxi(px0, x - 1), mini(px1, x + 1) + 1):
					if walk[qrow + qx] != 0:
						near = true
						break
				if near:
					break
			if near:
				n += 1
	return n


static func _fuel_days(defs, stacks: Array, fires: Array) -> float:
	var burn := 0.0
	for f in fires:
		burn += float(defs.get_def("structures", f.type).burns.fuel_per_hour) * 24.0
	if burn <= 0.0:
		return 1e9
	var fuel := 0.0
	for s in stacks:
		fuel += float(defs.get_def("items", s.item).get("properties", {}).get("fuel", 0.0)) * s.qty
	return fuel / burn


# --- the century's business ------------------------------------------------------------

## The chance of dying today rises with age: nothing before `from`, then by the square of
## how far toward `to` they are, so that few see `to`.
static func _dies_of_old_age(world, defs, e) -> bool:
	var cfg: Array = defs.config.chronicle.old_age
	var age := float(world.time - e.born) / Clock.year_seconds(defs.config.calendar) / Peoples.lifespan(defs, e)   # elves and dwarves live longer
	if age < cfg[0]:
		return false
	var x: float = clampf((age - cfg[0]) / float(cfg[1] - cfg[0]), 0.0, 1.5)
	var per_day := x * x / 60.0
	if world.rng.randf() >= per_day:
		return false
	e.alive = false
	e.action = null
	e.died = world.time
	e.cause = "old_age"
	world.record("died", [e.id], {"cause": "old_age", "stage": ""}, true)
	world.obituaries.append({"id": e.id, "name": e.name, "born": e.born, "died": world.time, "cause": "old_age", "stage": ""})
	return true


static func _births(world, defs, place: Dictionary, members: Array) -> void:
	var cfg: Dictionary = defs.config.chronicle
	var year_s := Clock.year_seconds(defs.config.calendar)
	var Children = Lazy.l("res://sim/systems/children.gd")
	if not Children.room_at(world, defs, String(place.id)):   # 0.84: a bed free at home for the child
		return
	var parents := members.filter(func(e):
		var age := float(world.time - e.born) / year_s
		return age >= cfg.parent_age_years[0] and age <= cfg.parent_age_years[1])
	if parents.size() < 2:
		return
	# 0.84 (systems/children.gd): each couple of the place has its own chance, as live
	# (Fellowship.births): a bed free for the child, falling with age, none within a year of their last.
	# Failing any couple, the place's chance that two who are free become partners and have one
	# (over a century, couples form in the telling).
	var Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
	world._defs = defs
	var slow: float = Lazy.l("res://sim/systems/exodus.gd").slow(world, defs)   # 0.53: fewer as the world nears its ceiling
	var any_couple := false
	for p in parents:
		for q in Fellowship.partners_of(world, p):   # 0.85: each of their partners, a couple of its own (one, nearly always)
			if not q in parents or int(q.id) < int(p.id):
				continue
			any_couple = true
			var per := float(Children.chance_per_day(world, defs, p, q, slow))
			if per > 0.0 and world.rng.randf() < per:
				Fellowship.bear(world, defs, p, q, place.id)
	if any_couple or not defs.has("bonds", "partner"):
		return
	var free := parents.filter(func(p): return Fellowship.partner_of(world, p) == null)
	if free.size() < 2:
		return
	if world.rng.randf() >= cfg.offspring_chance_per_year / float(Clock.year_days(defs.config.calendar)) * slow:
		return
	var a = free[world.rng.randi_range(0, free.size() - 1)]
	var b = a
	while b == a:
		b = free[world.rng.randi_range(0, free.size() - 1)]
	Social.form(world, "partner", a.id, b.id)
	if Children.chance_per_day(world, defs, a, b, 1.0) > 0.0:
		Fellowship.bear(world, defs, a, b, place.id)


## Offspring come home grown: an adult with their parents' people, a home bond, a bed.
static func _arrivals(world, defs) -> void:
	for child in world.pending.duplicate():
		if world.time < int(child.arrive):
			continue
		world.pending.erase(child)
		var e := _new_adult(world, defs, child.name, int(child.born), child.home, String(child.get("people", "")))
		for pid in child.parents:
			if world.entities.has(int(pid)):
				Social.form(world, "parent", int(pid), e.id)
				Social.shift(world, int(pid), e.id, 40.0)
				Social.shift(world, e.id, int(pid), 40.0)
		Lazy.l("res://sim/systems/asks.gd").fostered(world, child, e)   # 0.50: raised by another household: they come home fond of it
		world.record("came_of_age", [e.id], {"age": defs.config.chronicle.come_of_age_years, "place": child.home}, true)
		Lazy.l("res://sim/systems/apprentice.gd").come_of_age(world, defs, e)   # 0.99: an apprenticeship (parity with a new character)


static func _migrants(world, defs, place: Dictionary, members: Array, store) -> void:
	if store == null:
		return
	var season := Clock.season(world.time, defs.config.calendar)
	if season == "winter" or season == "autumn":
		return  # nobody sets out for a new place with the cold coming
	var per_day: float = defs.config.chronicle.migrant_chance_per_year / float(Clock.year_days(defs.config.calendar))
	per_day *= Lazy.l("res://sim/systems/exodus.gd").slow(world, defs)   # 0.53: fewer come as the world nears its ceiling
	per_day *= 1.0 + maxf(0.0, Lazy.l("res://sim/systems/bent.gd").effect(world, defs, String(place.id), "welcome"))   # 0.54: a caring village takes strangers in
	per_day *= Lazy.l("res://sim/systems/culture.gd").settle_mult(world, String(place.id))   # 0.78: settlers go where the draw is
	if world.rng.randf() >= per_day:
		return
	if Places.food_at(world, defs, place.area) < _per_person_day(defs) * (members.size() + 1) * 30.0:
		return
	if Places.free_bed(world, defs, place.area).x < 0:
		return  # nobody joins a place with nowhere to sleep
	var cfg: Dictionary = defs.config.newcomers
	var born: int = world.time - world.rng.randi_range(int(cfg.age_years[0]), int(cfg.age_years[1]) + 20) * Clock.year_seconds(defs.config.calendar)
	var pid := Peoples.pick(world, defs)
	var e := _new_adult(world, defs, Peoples.name_for(world, defs, pid, cfg.names), born, place.id, pid)
	world.record("joined", [e.id], {"place": place.id}, true)


## 0.50.1 (the combined century: villages emptied one by one into the strongest, and nothing
## ever lived in an empty one again): a map place nobody lives in, with a bed free, draws
## settlers from beyond the map, in spring and summer, `chronicle.settle_chance_per_year`
## (as a year's chance a day); one, or two where two beds are free. Live (Sim's life day) and
## in the day step alike. No draw unless such a place stands empty.
static func settlers(world, defs) -> void:
	var per_year := float(defs.config.chronicle.get("settle_chance_per_year", 0.0))
	if per_year <= 0.0:
		return
	var season := Clock.season(world.time, defs.config.calendar)
	if season == "winter" or season == "autumn":
		return
	var Newcomer = Lazy.l("res://sim/systems/newcomer.gd")
	var slow := -1.0   # 0.53: fewer come as the world nears its ceiling (Exodus.slow; worked out once a place stands empty)
	for place in world.map.places:
		var pid := String(place.id)
		if not Newcomer.stands_empty(world, defs, pid):
			continue
		if slow < 0.0:
			slow = Lazy.l("res://sim/systems/exodus.gd").slow(world, defs)
		if world.rng.randf() >= slow * per_year / float(Clock.year_days(defs.config.calendar)):
			continue
		var cfg: Dictionary = defs.config.newcomers
		var area := Places.area(world, pid)
		var first = null
		for i in 2:
			if Places.free_bed(world, defs, area).x < 0:
				break
			var born: int = world.time - world.rng.randi_range(int(cfg.age_years[0]), int(cfg.age_years[1])) * Clock.year_seconds(defs.config.calendar)
			var folk := Peoples.pick(world, defs)
			var e := _new_adult(world, defs, Peoples.name_for(world, defs, folk, cfg.names), born, pid, folk)
			e.persistent = true
			if first == null:
				first = e
				world.record("settled", [e.id], {"place": pid, "empty": true}, true)
			else:
				world.record("joined", [e.id], {"place": pid}, true)


## The hungry leave a place that can't feed them (one a day, never the last one there,
## and never the player's character).
static func _leavers(world, defs, place: Dictionary, members: Array) -> void:
	if members.size() < 2:
		return
	for m in members:
		if not m.alive or m.id == world.pc:
			continue
		if int(m.t2.get("hungry_days", 0)) >= int(defs.config.chronicle.leave_after_hungry_days):
			_leave(world, m, place.id)
			return


## `people`: theirs (a child's, a far migrant's, a drawn newcomer's); "" is the default people.
static func _new_adult(world, defs, name: String, born: int, place_id: String, people := "") -> Entity:
	var cfg: Dictionary = defs.config.newcomers
	var e := Entity.new()
	e.id = world.new_id()
	e.kind = "person"
	e.name = name
	e.born = born
	e.colour = cfg.get("colour", "")
	e.tier = 2
	for n in defs.ids("needs"):
		e.needs[n] = 100.0
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	for sk in cfg.get("skills", {}):
		e.skills[sk] = float(cfg.skills[sk])
	for s in cfg.get("kit", []):
		e.inventory.append({"item": s.item, "qty": int(s.qty), "spoil": 0.0})
		world.ledger_change(s.item, int(s.qty))
	Peoples.become(defs, e, people if people != "" and defs.has("peoples", people) else Peoples.default_id(defs))
	var area := Places.area(world, place_id)
	e.pos = area.get_center()
	world.add(e)
	Social.form(world, "home", e.id, world.place_ids[place_id])
	var bed := Places.free_bed(world, defs, area, e)
	e.bed = bed if bed.x >= 0 else null
	come_home(world, defs, e, area)
	return e


## 0.45 (playtest: "I saw a kid come home during the 100 year skip and immediately die of
## cold, let's make sure they have clothes"): someone arriving to live at a place (a grown
## child, a migrant) is set down at home where it's warmest (their bed, else the floor of a
## hut with its hearth lit, else by a fire: Places.warm_spot), puts on anything warmer the
## household's stores hold (Clothes.dress), and if the cold is coming and they are still
## dressed for summer, they bring `newcomers.cold_kit` with them (made through the ledger).
## Their kit's food (`newcomers.kit`) is the little food they bring.
static func come_home(world, defs, e, area: Rect2i) -> void:
	var spot := Places.warm_spot(world, defs, e, area, true)
	e.pos = spot if area.has_point(spot) and world.map.walkable(spot) else area.get_center()
	var Clothes = Lazy.l("res://sim/systems/clothes.gd")
	for s in Places.stores(world, defs, area):
		Clothes.dress(world, defs, e, s)
	Newcomer.dress_for_season(world, defs, e)


static func _leave(world, e, place_id: String) -> void:
	Groups.leave(world, e, place_id)  # slice 6: into the wild as a wanderer (bands form from them), not out of the world
