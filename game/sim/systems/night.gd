extends RefCounted
## 0.55 (speed for a bigger world; the map-size study: at the midnight turn one frame carried
## every system's day for everyone alive, ~0.5 s on the phone with 63 people and ~2.2 s with
## four times the land and 234). The live day's turn, spread over the small hours: at 00:00
## only what must turn with the day (the picked-clean ground, promises falling due, a friend
## setting out, the log's purge, the player's own day), then each world-wide job at its own
## minute (`AT`), then each map place's part of the people's and the land's day at its own
## minutes from PLACES_FROM (00:59 and 01:01-01:03 for those of no village (0.58), then each place in the map's
## order, four minutes a place, a group of its systems a minute: a twelve-village world's done
## by about 02:00, before tier 3's day at 03:00 and the 09:00 asking).
##
## A place's part (`place_day`) is every split system run with `part` set: each looks only at
## its own of the people (`mine`: by their home, the rest's part for those of no village),
## structures and fields (`mine_at`: by the place they stand in) and places (`mine_place`),
## and leaves its world-wide steps to the rest's part (`whole`). Outside the night (the day
## step, a skip, the tools and checks calling a system's `day` straight) `part` is "" and every
## system does everything at once, as before.
##
## Deterministic, and a reload mid-night carries on the same: what runs at a minute is decided
## by the clock, the map's places and the world (who lives where as the part begins), and the
## one thing kept is the homestead entity's `ai.night` (the day whose night is being worked
## through: a day turned by the day step has none, so a skip ending at 02:00 never runs the
## rest of a night the day step already lived). A skip begun mid-night first finishes the
## night (`finish`). Behaviour changes, deliberately: the day's systems run a few minutes to
## an hour after midnight, each place's after another's, and the world's dice are drawn in
## that order (the fingerprints change).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")

const REST := "@rest"        # the part for those of no village (bands, the homeless, travellers) and the world-wide steps
const PLACES_FROM := 60      # minute of the night the rest's part begins (01:00); place i's at PLACES_FROM + GROUPS x (1 + i)
const GROUPS := 8            # a part is eight minutes, a group of the systems each (`place_day`); 1.7: four until then, each a pause on the phone
const SLOTS := 15            # the rest and 14 places in 01:00..02:59; past that, two or more places share a slot
const KEY := "night"         # on the homestead entity's ai: the day being worked through
## 0.58 (the 0.57 perf pass's "left to do": 01:00 was one step carrying the rest's first group and
## the hour's own turn): the rest's first group (the land, regard, sickness, stores, fields and
## herds of those of no village, and the world's strays) runs a minute before, at 00:59; its other
## groups stay at 01:01-01:03. REST_KEY on the homestead entity's ai is the day it last ran, so a
## night that missed 00:59 (a world saved by 0.57 between 00:59 and 01:00) runs it at 01:00 as before.
const REST_FIRST := 59
const REST_KEY := "night_rest"

## The world-wide jobs, minute -> what runs (in the old turn's order, spaced out). Alms and
## the paths keep the minutes they had (00:10, 00:40); the bents (00:15), moving (00:20) and
## exodus (00:30) are each place's, at the end of its part.
const AT := {
	1: "far", 2: "dark_theft", 3: "strain_saplings", 4: "graves", 5: "grudges_companion_undead",
	6: "magic", 7: "births", 8: "old_age", 9: "arrivals", 10: "alms", 11: "provide_rumours_poison", 12: "settling",
	13: "culture",   # 0.78: each village's draw and border, and the choices they bring (systems/culture.gd)
	14: "surplus",   # 1.0: villages past enough send for lessons and trade their food (systems/surplus.gd)
	37: "habits", 38: "wilding", 39: "rest_land",
	40: "paths",
	58: "snares",
}
## 1.7 (village_stutter): jobs done a village at a time, the i-th place's at the i-th minute from the first
## (past the count, two or more share one): all the villages' at once were a pause on the phone.
const BY_PLACE := [["project", 15, 22], ["lines", 41, 17]]   # [job, first minute, minutes]
const MOVED := "@moved"      # someone who moved home tonight in a place's part: done for the night

## Benchmarks and the exact changes' fingerprints only: false turns the whole day at 00:00 and
## the five jobs at their old minutes, as until 0.54.
static var SPREAD := true

static var part := ""        # the part being run ("" outside the night's parts: everything is in)
static var _key_of := {}     # person id -> their part, for the part being run
static var _places := {}     # map place id -> true, likewise
static var _n := 0           # how many people the part has

## Tools: the parts run, [day, minute, key, people], when `logging`.
static var logging := false
static var LOG: Array = []


## The minute of the day (whole minutes since midnight) a map place's part runs at, or -1.
static func minute_of(world, place_id: String) -> int:
	if place_id == REST:
		return PLACES_FROM
	for i in world.map.places.size():
		if String(world.map.places[i].id) == place_id:
			return PLACES_FROM + GROUPS * (1 + i % (SLOTS - 1))
	return -1


## The minute a part's group runs at (0.58: the rest's first group a minute before the hour).
static func group_minute(world, place_id: String, group: int) -> int:
	if place_id == REST and group == 0:
		return REST_FIRST
	var m := minute_of(world, place_id)
	return m + group if m >= 0 else -1


static func _last_minute() -> int:
	return PLACES_FROM + GROUPS * SLOTS - 1


## The live day's turn has happened: its night is to be worked through.
static func begin(world) -> void:
	var home = world.entities.get(world.homestead)
	if home != null:
		home.ai[KEY] = Clock.day(world.time)


## Whether the night of today is being worked through (the day was turned live).
static func live(world) -> bool:
	var home = world.entities.get(world.homestead)
	return home != null and int(home.ai.get(KEY, -1)) == Clock.day(world.time)


## Once a game minute (Sim.step_begin): the job at this minute of the night, if any.
static func minute(world, defs) -> void:
	var into: int = world.time % Clock.DAY
	if into == 0 or into > _last_minute() * 60 or into % 60 != 0:
		return
	if world.skipping or not live(world):
		return
	_run_minute(world, defs, into / 60)


static func _run_minute(world, defs, m: int) -> void:
	if AT.has(m):
		_job(world, defs, String(AT[m]))
	elif m < REST_FIRST:
		for job in BY_PLACE:
			if m >= int(job[1]) and m < int(job[1]) + int(job[2]):
				for i in range(m - int(job[1]), world.map.places.size(), int(job[2])):
					_place_job(world, defs, String(job[0]), String(world.map.places[i].id))
	elif m == REST_FIRST:
		_rest_first(world, defs)
	elif m >= PLACES_FROM and m <= _last_minute():
		var slot: int = (m - PLACES_FROM) / GROUPS
		var group: int = (m - PLACES_FROM) % GROUPS
		if slot == 0 and group == 0:
			_rest_first(world, defs)   # (done at 00:59 unless that minute was missed)
		elif slot == 0:
			place_day(world, defs, REST, group)
		else:
			for i in world.map.places.size():   # (one place a slot; past SLOTS - 1 places, two or more share one)
				if 1 + i % (SLOTS - 1) == slot:
					place_day(world, defs, String(world.map.places[i].id), group)


## The rest's first group, once a night (REST_KEY).
static func _rest_first(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	var today := Clock.day(world.time)
	if home != null and int(home.ai.get(REST_KEY, -1)) == today:
		return
	if home != null:
		home.ai[REST_KEY] = today
	place_day(world, defs, REST, 0)


## SPREAD off: the five jobs that had their own minutes (0.28-0.54), at those minutes.
static func old_minute(world, defs) -> void:
	var into: int = world.time % Clock.DAY
	if into == 600:
		_job(world, defs, "alms")
	elif into == 1200:
		_job(world, defs, "moving")
	elif into == 900:
		_job(world, defs, "bent")
	elif into == 1800:
		_job(world, defs, "exodus")
	elif into == 840:
		_job(world, defs, "surplus")
	elif into == 2400:
		_job(world, defs, "paths")


## Everything of tonight not yet run, at once (Skip.begin: the skip's day step takes the days
## from here). The night is then done.
static func finish(world, defs) -> void:
	if not live(world):
		return
	var into: int = world.time % Clock.DAY
	for m in range(into / 60 + 1, _last_minute() + 1):
		_run_minute(world, defs, m)
	var home = world.entities.get(world.homestead)
	if home != null:
		home.ai.erase(KEY)


# --- a place's part ---------------------------------------------------------------------------

## The person's part: their home if it is a map place, else the rest's. Someone who moved home
## since the places' parts began tonight (Moving and Exodus in their old place's part, or
## anyone else) is in none: their day was their old place's, or is the next night's.
static func key_of(world, e) -> String:
	var moved := int(e.ai.get("moved_at", -1))
	if moved >= world.time - world.time % Clock.DAY + PLACES_FROM * 60:
		return MOVED
	var h: String = Places.home_id(world, e)
	return h if h != "" and world.place_ids.has(h) else REST


static func mine_id(id: int) -> bool:
	return part == "" or String(_key_of.get(id, REST)) == part


static func mine(e) -> bool:
	return part == "" or String(_key_of.get(e.id, REST)) == part


static func mine_place(place_id: String) -> bool:
	return part == "" or (place_id if _places.has(place_id) else REST) == part


## A structure or a field, by where it stands: the map place whose area it is in, else the
## rest's (`structure_keys`; a loop over the structures reads that table itself).
static func mine_s(world, s: Dictionary) -> bool:
	return part == "" or String(structure_keys(world).get(int(s.id), REST)) == part


## The part for what someone no longer living (or no person) left behind (their regard of
## others, which still drifts): spread over the parts by their id (0 the rest's, i the i-th place's).
static func left_with(world, id: int) -> String:
	var k: int = id % (world.map.places.size() + 1)
	return REST if k == 0 else String(world.map.places[k - 1].id)


## Whether the part being run has nobody in it (the people's systems have nothing to do).
static func empty() -> bool:
	return part != "" and _n == 0


## Each opinion's holder -> the keys (Vector2i(holder, of)) they hold, in the table's order: so
## a part reads its own people's regard, not every opinion in the world. Kept while the table's
## keys are what it was made from (compared as arrays, in the engine), so it is exactly what
## making it afresh gives (a reload makes it afresh).
static var _hold_world := -1
static var _hold_keys: Array = []
static var _hold := {}

static func holders(world) -> Dictionary:
	var ops: Dictionary = world.opinions
	if _hold_world == world.get_instance_id() and ops.size() == _hold_keys.size() and ops.keys() == _hold_keys:
		return _hold
	_hold_keys = ops.keys()
	_hold = {}
	for k in _hold_keys:
		var l = _hold.get(k.x)
		if l == null:
			l = []
			_hold[k.x] = l
		l.append(k)
	_hold_world = world.get_instance_id()
	return _hold


## Each structure's part (structure id -> the map place it stands in, else REST), worked out
## for structures not yet in it (a structure never moves; a place founded clears it).
static var _s_world := -1
static var _s_places := -1
static var _s_key := {}

static var _s_n := -1
static var _s_last := -1

static func structure_keys(world) -> Dictionary:
	if _s_world != world.get_instance_id() or _s_places != world.map.places.size():
		_s_world = world.get_instance_id()
		_s_places = world.map.places.size()
		_s_key = {}
		_s_n = -1
	var n: int = world.structures.size()
	var last: int = int(world.structures[n - 1].id) if n > 0 else -1
	if n == _s_n and last == _s_last:
		return _s_key   # (new structures go on the end with new ids: none since)
	_s_n = n
	_s_last = last
	for s in world.structures:
		var id := int(s.id)
		if not _s_key.has(id):
			var p: Dictionary = world.map.place_at(Vector2i(s.pos[0], s.pos[1]))
			_s_key[id] = String(p.id) if not p.is_empty() else REST
	return _s_key


## The world-wide steps inside a split system: everything at once, or the rest's part.
static func whole() -> bool:
	return part == "" or part == REST


## The people's and the land's day for one part, in the old turn's order, a group a minute
## (`group` 0..7; -1 all at once): 0 the land, regard; 1 sickness, stores, fields and herds; 2 friendships
## and lessons; 3 beds, the body, aims; 4 gods, news; 5 stances, wear, shares; 6 the ways; 7 moving and leaving.
static func place_day(world, defs, key: String, group := -1) -> void:
	_key_of = {}
	_places = {}
	for p in world.map.places:
		_places[String(p.id)] = true
	var n := 0
	for o in world.living_people():
		var k := key_of(world, o)
		_key_of[o.id] = k
		if k == key:
			n += 1
	_n = n
	if logging:
		LOG.append([Clock.day(world.time), (world.time % Clock.DAY) / 60, key, n, group])
	part = key
	var Sim = Lazy.l("res://sim/sim.gd")
	var prof: bool = Sim.profiling
	var t := Time.get_ticks_usec() if prof else 0
	var Work = Lazy.l("res://sim/systems/work.gd")
	for g in GROUPS:
		if group < 0 or group == g:
			_group(world, defs, g, Sim, Work, prof, t)
			if prof: t = Time.get_ticks_usec()
	part = ""
	_key_of = {}


static func _group(world, defs, g: int, Sim, Work, prof: bool, t: int) -> void:
	match g:
		0:
			Work.Land.day(world, defs)   # yesterday's taking laid on the ground each household worked
			if prof: t = Sim._lap("night land", t)
			Lazy.l("res://sim/systems/social.gd").drift(world, defs)   # (each one's regard of others)
			if prof: t = Sim._lap("night drift", t)
		1:
			Lazy.l("res://sim/systems/injuries.gd").day(world, defs)
			Lazy.l("res://sim/systems/disease.gd").day(world, defs)
			if prof: t = Sim._lap("night disease", t)
			Lazy.l("res://sim/systems/vermin.gd").day(world, defs)
			Lazy.l("res://sim/systems/hardening.gd").day(world, defs)
			if prof: t = Sim._lap("night vermin, hardening", t)
			Lazy.l("res://sim/systems/farming.gd").day(world, defs)
			if prof: t = Sim._lap("night farming", t)
			Lazy.l("res://sim/systems/livestock.gd").day_change(world, defs)
			if prof: t = Sim._lap("night livestock", t)
		2:
			Lazy.l("res://sim/systems/fellowship.gd").day(world, defs)
			if prof: t = Sim._lap("night fellowship", t)
		3:
			Sim._beds_day(world, defs)
			if prof: t = Sim._lap("night beds, tidy", t)
			Lazy.l("res://sim/systems/body.gd").day(world, defs)
			Lazy.l("res://sim/systems/cartography.gd").day(world, defs)   # 1.3: each village with a watchtower marks its cartographer (Maps.day lets them roam) and shares its posted maps
			Lazy.l("res://sim/systems/purpose.gd").day(world, defs)
			if prof: t = Sim._lap("night body, purpose", t)
		4:
			Lazy.l("res://sim/systems/gods.gd").day(world, defs)   # 0.81: faith weighed, offerings from the stores, answered prayers
			Lazy.l("res://sim/systems/parity.gd").day(world, defs)   # 0.94: villagers experiment and poison by the player's rules
			Lazy.l("res://sim/systems/hollow.gd").day(world, defs)   # 0.86: the hollow mark, and coming round to it
			if prof: t = Sim._lap("night gods", t)
			Lazy.l("res://sim/systems/news.gd").day(world, defs)
			if prof: t = Sim._lap("night news", t)
		5:
			Lazy.l("res://sim/systems/stances.gd").day(world, defs)
			Lazy.l("res://sim/systems/casting.gd").day(world, defs)   # 0.58: casters read a staff-maker's writing, imbue their staff or idol
			Lazy.l("res://sim/systems/calligraphy.gd").day(world, defs)   # 0.68: a household reads a plan of something none of them knows
			Lazy.l("res://sim/systems/dyes.gd").day(world, defs)   # 1.3: a household hangs a wall hanging from its stores on a bare wall
			Lazy.l("res://sim/systems/enchant.gd").day(world, defs)   # 0.64: enchantments whose time is up fade
			Lazy.l("res://sim/systems/wear.gd").day(world, defs)
			Work.Share.day(world, defs)
			if prof: t = Sim._lap("night stances, wear, share", t)
		6:
			Lazy.l("res://sim/systems/bent.gd").day(world, defs, true)   # its ways, and how each fits them (before they weigh moving)
			if prof: t = Sim._lap("night bent", t)
		7:
			Lazy.l("res://sim/systems/moving.gd").day(world, defs)   # now and then someone moves to where life is better
			Lazy.l("res://sim/systems/exodus.gd").day(world, defs)   # a crowded village sends a group away
			if part != REST and part != "":
				Lazy.l("res://sim/systems/rounds.gd").forage_night(world, defs, part)   # 1.7: its land looked over for wild food, every few days
			if prof: t = Sim._lap("night moving, exodus", t)


## One village's own (BY_PLACE).
static func _place_job(world, defs, job: String, pid: String) -> void:
	var Sim = Lazy.l("res://sim/sim.gd")
	var t := Time.get_ticks_usec() if Sim.profiling else 0
	match job:
		"project":
			Lazy.l("res://sim/systems/projects.gd").day(world, defs, pid)   # 1.0: its project, from the draw kept
		"lines":
			Lazy.l("res://sim/systems/snares.gd")._lines(world, defs, pid)   # 0.96: its people round their snares
	if Sim.profiling:
		Sim._lap("night " + job, t)


# --- the world-wide jobs ----------------------------------------------------------------------

static func _job(world, defs, job: String) -> void:
	var Sim = Lazy.l("res://sim/sim.gd")
	var t := Time.get_ticks_usec() if Sim.profiling else 0
	match job:
		"far":
			Lazy.l("res://sim/systems/supply.gd").day(world, defs)   # 0.86: plans waiting on what can't be had marked, given up after days (before a buyer may set out)
			Lazy.l("res://sim/systems/far.gd").day(world, defs, false)   # the far settlements' day; a trader may set out
		"dark_theft":
			Lazy.l("res://sim/systems/dark.gd").day(world, defs)
			Lazy.l("res://sim/systems/theft.gd").day(world, defs)   # a store found short
		"strain_saplings":
			Lazy.l("res://sim/systems/strain.gd").day(world, defs)
			Lazy.l("res://sim/systems/hollow.gd").land_day(world, defs)   # 0.86: the land's taint fades; game drifts off it
			Lazy.l("res://sim/systems/saplings.gd").day(world, defs)
			Lazy.l("res://sim/systems/piles.gd").weather(world, defs)   # 0.96: what lies in a pile weathers (not iron or stone)
			Lazy.l("res://sim/systems/sward.gd").day(world, defs)   # 0.68: fescue in the pens (as in Sim.step)
			Lazy.l("res://sim/systems/wildlife.gd").day(world, defs)   # 0.57: the rabbits and deer at the crops and young plantings
			Lazy.l("res://sim/systems/hemp.gd").day(world, defs)   # 0.68: hemp in the water rets, or rots
		"graves":
			Lazy.l("res://sim/systems/graves.gd").day(world, defs)
		"grudges_companion_undead":
			Lazy.l("res://sim/systems/grudges.gd").day(world, defs)
			Lazy.l("res://sim/systems/forays.gd").day(world, defs)   # 0.84 (folk): strong villages send war parties
			Lazy.l("res://sim/systems/companion.gd").day(world, defs)
			Lazy.l("res://sim/systems/undead.gd").day(world, defs)
		"magic":
			Lazy.l("res://sim/systems/magic.gd").day(world, defs)
		"births":
			Lazy.l("res://sim/systems/fellowship.gd").births(world, defs)
			Lazy.l("res://sim/systems/children.gd").day(world, defs)   # 0.84: the children at home fed, grown, or lost
		"old_age":
			Sim._old_age(world, defs)
		"arrivals":
			var Chronicle = Lazy.l("res://sim/systems/chronicle.gd")
			Chronicle._arrivals(world, defs)
			Chronicle.settlers(world, defs)
		"alms":
			Lazy.l("res://sim/systems/kindness.gd").alms(world, defs)
		"provide_rumours_poison":
			Lazy.l("res://sim/systems/fellowship.gd").provide(world, defs)
			Lazy.l("res://sim/systems/explore.gd").rumours(world, defs)
			Lazy.l("res://sim/systems/poison.gd").day(world, defs)
		"bent":
			Lazy.l("res://sim/systems/bent.gd").day(world, defs, true)
		"moving":
			Lazy.l("res://sim/systems/moving.gd").day(world, defs)
		"exodus":
			Lazy.l("res://sim/systems/exodus.gd").day(world, defs)
		"paths":
			Lazy.l("res://sim/systems/paths.gd").day(world, defs)
		"settling":
			Lazy.l("res://sim/systems/settling.gd").day(world, defs)   # 0.56: settling in, and partners apart
		"culture":
			Lazy.l("res://sim/systems/culture.gd").day(world, defs, false)   # 0.78: draw, borders, eating a village
		"habits":
			Lazy.l("res://sim/systems/habits.gd").day(world, defs)   # 1.6: habits nobody keeps up wear off
		"wilding":
			Lazy.l("res://sim/systems/wilding.gd").day(world, defs)   # 0.95: the woods creep, the abandoned goes back
		"rest_land":
			Lazy.l("res://sim/systems/culture.gd")._rest_land(world, defs)   # 0.78: worked ground inside a border rests
		"snares":
			Lazy.l("res://sim/systems/snares.gd").catches(world, defs)   # 0.96: the snares' catch, after the villagers' lines
		"surplus":
			Lazy.l("res://sim/systems/surplus.gd").day(world, defs)   # 1.0: lessons sent for, food traded (systems/surplus.gd)
	if Sim.profiling:
		Sim._lap("night " + job, t)
