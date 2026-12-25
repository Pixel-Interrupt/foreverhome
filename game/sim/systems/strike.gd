extends RefCounted
## When a refused band strikes, and the watch while it is expected (0.67 "Bands"; the designer:
## "group fights all happen at night today, which is hard to see. When a band turns up it decides
## whether to strike by day or by night... An aggressive leader comes within a few hours by day;
## others wait", then "MOSTLY BY DAY, so he can see the fights; night only for cautious leaders.
## The warning reads 'The village will post a watch'; villagers stay near home, armed, until it's
## over").
##
## The rule, the same for every band the storyteller sends (greedy, enforcers, pursuers, revenge),
## seen or only told of, at any village:
##  - **When** (`plan`, at the refusal or the lapse): by the band leader's nature (`temper`, from
##    their traits: Traits.of, the same two everyone has). Bold: by day, within SOON_HOURS (1 to 3).
##    Timid (cautious): by night, at the old set-out hours (Raids.SET_OUT_HOURS). Anyone else: by
##    day, after LATER_HOURS (3 to 8). A day strike sets out in the day's fighting light (an hour
##    after sunrise to two hours before sunset, `window`): one that would fall after it waits for
##    the next morning, MORNING_SLACK hours into it. The wait is drawn from `world.rng` (one draw,
##    two when it is put off to the morning; none for a cautious leader, none in a skip, where the
##    raid comes at once as before). Kept on the band (`on`): `strike` (the time), `by` ("day" or
##    "night"). A band refused before this rule has no `strike` and comes at night, as it was told.
##  - **The watch** (`hour`, Story's hour): while a band is expected at a place (refused, and not
##    yet done: stage raid or raiding), the place keeps guards by its stores by day as well as by
##    night (Trouble.post_guards, the night watch's rota; renewed WATCH_HOURS at a time, so it
##    lapses within the hour once it's over), and its people stay near home (`expected_for`: AI's
##    keep-in rule, as after dark in wolf season) and take up arms (Priorities' `arms`, AI `arm` at
##    ARM_SCORE; someone with no weapon at all takes one the stores hold at once, TAKE_UP_SCORE,
##    before their turn on watch, rather than making the one they'd like best). The 0.66 palisade cover and archers on the palisade need nothing new: they are
##    the fight's own rules wherever it is.
##  - **Who sees it**: the player doesn't learn when (scouting a camp, a watcher's warning and word
##    from outside are for later). A band struck by day where nobody sees it is a Trouble.clash
##    with everyone awake (`day`: everyone of the place counts at full, as guards do at night).
##
## 0.66's `band_broken` (a band beaten or scattered by day gives up its raid) is read each hour
## before the strike, as before: a day strike only shortens the time to break it in. Sally.away
## (an NPC head going out by day) is weighed first in the strike's hour too.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Traits := preload("res://sim/systems/traits.gd")

const RAIDS := "res://sim/systems/raids.gd"
const TROUBLE := "res://sim/systems/trouble.gd"

const SOON_HOURS := [1, 3]       # a bold leader strikes within this many hours (by day)
const LATER_HOURS := [3, 8]      # anyone else not cautious waits this long (by day)
const MORNING_SLACK := [0, 2]    # put off to the morning: this many hours into its fighting light
const AFTER_RISE := 1            # a day strike sets out from an hour after sunrise...
const BEFORE_SET := 2            # ...to two hours before sunset (the walk and the fight in the light)
const WATCH_HOURS := 2           # a day guard's turn, renewed each hour while the band is expected
const ARM_SCORE := 0.5           # the unarmed take up arms: above the day's work, below the watch
const TAKE_UP_SCORE := 0.62      # ...and one the stores at home hold is taken up at once, a guard too

const NONE := {}
const NO_LIST := []


# --- the leader's nature ---------------------------------------------------------------------

## The band leader's two traits. A band with people: its leader's (Traits.of). One only told of
## has no people: two drawn from a hash of the place and the band's number, by the same rule
## (no draw), and kept on it (`nature`).
static func nature(world, defs, on: Dictionary) -> Array:
	if on.has("nature"):
		return on.nature
	var lead = world.entities.get(int(on.get("lead", -1))) if on.has("lead") else null
	if lead != null:
		return Traits.of(defs, lead)
	var stand_in := {"id": absi(hash(String(on.get("place", ""))) + int(on.get("id", 0)) * 7919), "ai": {}}
	var out: Array = Traits.of(defs, stand_in)
	on["nature"] = out.duplicate()
	return out


## "bold" (strikes soon, by day), "cautious" (by night) or "plain" (by day, later).
static func temper(world, defs, on: Dictionary) -> String:
	var tr := nature(world, defs, on)
	if "timid" in tr:
		return "cautious"
	if "bold" in tr:
		return "bold"
	return "plain"


# --- when --------------------------------------------------------------------------------------

## The hours of a day a strike by day may set out in: [first, last] (inclusive).
static func window(cal: Dictionary, t: int) -> Array:
	var hours: Array = Clock.daylight_hours(t, cal)
	return [int(hours[0]) + AFTER_RISE, maxi(int(hours[0]) + AFTER_RISE, int(hours[1]) - BEFORE_SET)]


## Decided when the demand is refused (or lapses): when the band strikes. Not in a skip.
static func plan(world, defs, on: Dictionary) -> void:
	if world.skipping or on.has("strike"):
		return
	var top: int = (world.time / Clock.HOUR + 1) * Clock.HOUR   # (the hours are Story's turns)
	if temper(world, defs, on) == "cautious":
		on["by"] = "night"
		on["strike"] = next_night(defs, top)
		return
	var span: Array = SOON_HOURS if temper(world, defs, on) == "bold" else LATER_HOURS
	var at: int = top + (world.rng.randi_range(int(span[0]), int(span[1])) - 1) * Clock.HOUR
	on["by"] = "day"
	on["strike"] = by_light(world, defs, at)


## `at` if it falls in its day's fighting light; else the light's start that day (if before it) or
## the next day's, MORNING_SLACK hours into it (a draw).
static func by_light(world, defs, at: int) -> int:
	var cal: Dictionary = defs.config.calendar
	var day0: int = Clock.day(at) * Clock.DAY
	var win := window(cal, day0)
	var h := Clock.hour(at)
	if h >= int(win[0]) and h <= int(win[1]):
		return at
	if h > int(win[1]):
		day0 += Clock.DAY
		win = window(cal, day0)
	var slack: int = world.rng.randi_range(int(MORNING_SLACK[0]), int(MORNING_SLACK[1]))
	return day0 + mini(int(win[0]) + slack, int(win[1])) * Clock.HOUR


## The first hour from `from` (on the hour) a band sets out by night (Raids.SET_OUT_HOURS, dark).
static func next_night(defs, from: int) -> int:
	var hours: Array = Lazy.l(RAIDS).SET_OUT_HOURS
	var t := from
	for i in 48:
		if Clock.hour(t) in hours and Clock.daylight(t, defs.config.calendar) == 0.0:
			return t
		t += Clock.HOUR
	return from


## Whether the band strikes now (Story's hour). A band refused before the rule: at night.
static func due(world, defs, on: Dictionary) -> bool:
	if not on.has("strike"):
		return Clock.hour(world.time) in Lazy.l(RAIDS).SET_OUT_HOURS and Clock.daylight(world.time, defs.config.calendar) == 0.0
	return world.time >= int(on.strike)


## "day", "night" (or "" for a band not yet refused).
static func by(on: Dictionary) -> String:
	if on.has("by"):
		return String(on.by)
	return "night" if on.has("refused_by") else ""


# --- expected ----------------------------------------------------------------------------------

## A band refused at `place` and still to come or coming (stage raid or raiding).
static func expected(world, place: String) -> bool:
	if place == "":
		return false
	var pe = world.entities.get(int(world.place_ids.get(place, -1)))
	if pe == null:
		return false
	for on in pe.ai.get("story", NONE).get("on", NO_LIST):
		if on.has("refused_by") and String(on.get("stage", "")) in ["raid", "raiding"]:
			return true
	return false


## Whether `e`'s home expects a band (they keep near home, armed). Not a band's own people.
static func expected_for(world, e) -> bool:
	if e.kind != "person" or e.id == world.pc:
		return false
	var home: String = Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return false
	return expected(world, home)


## No weapon carried at all (a torch is a light, not arms).
static func unarmed(defs, e) -> bool:
	for sk in e.inventory:
		var d: Dictionary = defs.get_def("items", String(sk.item))
		if d.has("weapon") and not d.has("light"):
			return false
	return true


## A weapon the stores at home hold that the unarmed can take up now (the hardest-hitting: the
## die's top, then the id, for one answer), or "". `stacks`: what the stores hold (Places.stock_from).
static func store_weapon(defs, stacks: Array) -> String:
	var best := ""
	var top := -1
	for sk in stacks:
		var id := String(sk.item)
		var d: Dictionary = defs.get_def("items", id)
		if not d.has("weapon") or d.has("light") or int(sk.qty) <= 0:
			continue
		var dmg := String(d.weapon.get("damage", "d4"))
		var n: int = int(dmg.get_slice("d", 0)) if dmg.get_slice("d", 0) != "" else 1
		var t: int = n * int(dmg.get_slice("d", 1))
		if t > top or (t == top and id < best):
			top = t
			best = id
	return best


# --- the watch ---------------------------------------------------------------------------------

## Story's hour (live): each place expecting a band keeps its guards by the stores, day and night;
## a guard's turn that has run out is let go (the key goes: nothing stale in the save).
static func hour(world, defs) -> void:
	for e in world.living_people():
		if e.ai.has("watch") and world.time >= int(e.ai.watch):
			e.ai.erase("watch")
	Lazy.l("res://sim/systems/clothes.gd").armed_hour(world, defs)   # 0.68.1: armour on while threatened, off after
	var Trouble = Lazy.l(TROUBLE)
	for p in world.map.places:
		var pid := String(p.id)
		if not expected(world, pid):
			continue
		var until: int = world.time + WATCH_HOURS * Clock.HOUR
		var on := []
		for m in Places.members(world, pid):
			if Trouble.on_watch(world, m):
				on.append(m)
		if on.is_empty():
			Trouble.post_guards(world, defs, pid, until)
			continue
		for m in on:
			m.ai["watch"] = maxi(int(m.ai.watch), until)
