extends SceneTree
## 0.72.1: standing torches kept lit after dark (systems/places.gd `lamps_to_keep`, AI goal
## `tend_lamp`, Tiers._tend_lamp, Chronicle._member_day). The playtest's day-339 save: the
## homestead's torches went out 58 times; in autumn the winter's firewood was always wanted
## (261 in the stores against 285), and 0.50.3 gave a torch wood only once every want was met,
## so none was ever fed. Now from dusk to dawn a torch that would not last the night is given a
## log (one a torch a night), by whoever of the household, in every tier and village, while
## the stores hold what the hearths want. tests/test_torch0721.py runs it.
##   godot --headless --path game --script res://tools/check_torch0721.gd [-- --only <name>]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const AI := preload("res://sim/systems/ai.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-05T00:00:00Z"
const TORCHES := 3

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["a_log_a_torch_at_dusk", "lit_through_the_night_in_autumn", "the_hearths_come_first",
			"the_hourly_tier_keeps_them_lit", "the_day_step_gives_a_log_a_day", "a_far_village_keeps_its_torches"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## A fresh world on autumn's fourth day at `hour`, as the save: the winter's firewood still
## wanted. [world, hale].
func _world(hour: int) -> Array:
	var w := World.new()
	w.found(defs, 7, UTC, true)
	w._defs = defs
	w.checks = true
	var autumn: int = int(defs.config.calendar.seasons.find("autumn")) * int(defs.config.calendar.season_days)
	w.time = (autumn + 3) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": int(w.time / Clock.DAY), "offset": 0.0}
	return [w, _who(w, "Hale")]


## TORCHES standing torches, out, in `place`'s area, and its stores' firewood set to what its
## hearths want this season and `spare` more (or `wood` exactly, when given). The torches.
func _torches(w: World, place: String, spare: int, wood := -1) -> Array:
	var area := Places.area(w, place)
	var out := []
	for y in range(area.position.y + 1, area.end.y - 1):
		for x in range(area.position.x + 1, area.end.x - 1):
			if out.size() < TORCHES and (x + y) % 3 == 0 and Building.placement_problem(w, defs, "standing_torch", Vector2i(x, y)) == "":
				out.append(w.add_structure(defs, "standing_torch", Vector2i(x, y), 0.0))
	w.index_structures(defs)
	for s in Places.stores(w, defs, area):
		w.ledger_change("firewood", -Inventory.take(s.storage, "firewood", 9999).qty)
	var n := wood
	if n < 0:
		n = int(ceil(_hearths_want(w, area))) + spare
	Inventory.add(Places.stores(w, defs, area)[0].storage, "firewood", n)
	w.ledger_change("firewood", n)
	return out


## What the place's hearths want in store this season (Priorities' fuel want without the lamps).
func _hearths_want(w: World, area: Rect2i) -> float:
	var cal: Dictionary = defs.config.calendar
	var share: float = Priorities.winter_share(w.time, cal)
	return Priorities.burn_per_day(w, defs, area) * Priorities.fire_days(share, cal)


func _lit(ts: Array) -> int:
	var n := 0
	for t in ts:
		if float(t.get("fuel", 0.0)) > 0.0:
			n += 1
	return n


func _dark(w: World) -> bool:
	return Clock.daylight(w.time, defs.config.calendar) <= 0.0


## Logs fed to each torch since `since`, by the fed_fire events: {id: [times]}.
func _feeds(w: World, ts: Array, since: int) -> Dictionary:
	var ids := {}
	for t in ts:
		ids[int(t.id)] = []
	for ev in w.events:
		if int(ev.t) >= since and ev.kind == "fed_fire" and ids.has(int(ev.data.get("fire", -1))):
			ids[int(ev.data.fire)].append(int(ev.t))
	return ids


## Hours run, a game hour at a time, from now: [torch-hours lit after dark, torch-hours after
## dark], the first dark hour left out (the round of them takes a little while).
func _night_hours(w: World, ts: Array, hours: int) -> Array:
	var lit := 0
	var all := 0
	var first := true
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		if _dark(w):
			if first:
				first = false
				continue
			lit += _lit(ts)
			all += ts.size()
		else:
			first = true
	return [lit, all]


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


# --- the checks -------------------------------------------------------------------------------

## A torch wants its night's log from dusk to dawn, not by day; and one log carries it past
## the longest night, so it is never wanted twice in one.
func a_log_a_torch_at_dusk() -> String:
	var t := _world(10)
	var w: World = t[0]
	var ts := _torches(w, "homestead", 28)   # (1.6: the store wanted climbs by the day: 40 over was all the torches' own by autumn's fourth)
	var home := Places.area(w, "homestead")
	if not Places.lamps_to_keep(w, defs, home).is_empty():
		return "by day nobody sees to a torch"
	var sunset: int = int(Clock.daylight_hours(w.time, defs.config.calendar)[1])
	w.time += (sunset - 10 - 1) * Clock.HOUR
	if Places.lamps_to_keep(w, defs, home).size() != TORCHES:
		return "an hour before sunset every torch out wants its log: %d" % Places.lamps_to_keep(w, defs, home).size()
	for season in defs.config.calendar.seasons:
		var hrs: Array = defs.config.calendar.daylight[season]
		var night: float = 24.0 - float(hrs[1]) + float(hrs[0]) + 0.5 + Places.LAMP_DUSK_HOURS
		if Places.lamp_log_hours(defs, ts[0]) * Places.LAMP_NIGHT < night:
			return "a log (%.0f h) lasts a %s night from dusk (%.1f h)" % [Places.lamp_log_hours(defs, ts[0]), season, night]
	ts[0].fuel = float(defs.get_def("items", "firewood").properties.fuel) * Places.LAMP_NIGHT
	if Places.lamps_to_keep(w, defs, home).has(ts[0]):
		return "a torch given its log at dusk isn't wanted again that night"
	if AI.LAMP_SCORE >= 0.22 or AI.LAMP_OUT_SCORE >= 0.27:
		return "low: below the hearth's chore and the household's wants (food, fuel, water from 0.27)"
	return _problems(w)


## The save's case: autumn, the winter's wood still wanted (so 0.50.3 gave the torches none),
## the hearths' share in store. The torches are lit through two nights, a log each a night.
func lit_through_the_night_in_autumn() -> String:
	var t := _world(14)
	var w: World = t[0]
	var hale = t[1]
	var ts := _torches(w, "homestead", 28)   # (1.6: the store wanted climbs by the day: 40 over was all the torches' own by autumn's fourth)
	var f: Dictionary = Priorities.of(w, defs, hale).get("fuel", {})
	if f.is_empty():
		return "the winter's wood is still wanted (as in the save): %s" % [f]
	if not Priorities.lamp_wood(w, defs, hale, TORCHES):
		return "the hearths' wood is there: the torches may have theirs: %s" % [f]
	var since: int = w.time
	var r := _night_hours(w, ts, 40)
	var feeds := _feeds(w, ts, since)
	print("  bubble: lit %d of %d torch-hours after dark; feeds %s" % [r[0], r[1], feeds.values().map(func(a): return a.size())])
	if r[1] == 0 or float(r[0]) / float(r[1]) < 0.9:
		return "lit after dark: %d of %d torch-hours" % r
	for id in feeds:
		if feeds[id].size() < 1 or feeds[id].size() > 2:
			return "a log a torch a night, two nights: torch %d fed %d times" % [id, feeds[id].size()]
		for i in range(1, feeds[id].size()):
			if feeds[id][i] - feeds[id][i - 1] < 12 * Clock.HOUR:
				return "never twice in one night: torch %d at %s" % [id, feeds[id]]
	if w.pc_entity().ai.get("goal", "") == "tend_lamp":
		return "the player isn't moved by the household's AI"
	return _problems(w)


## Short of what the hearths want: no torch is fed.
func the_hearths_come_first() -> String:
	var t := _world(14)
	var w: World = t[0]
	var hale = t[1]
	var home := Places.area(w, "homestead")
	var ts := _torches(w, "homestead", 0, maxi(0, int(floor(_hearths_want(w, home))) - 2))
	if Priorities.lamp_wood(w, defs, hale):
		return "below the hearths' wood: nothing for torches"
	_night_hours(w, ts, 12)
	if _lit(ts) > 0:
		return "the torches wait while the hearths are short"
	return _problems(w)


## The homestead away from the player (tier 2: an hour at a time): lit through the night.
func the_hourly_tier_keeps_them_lit() -> String:
	var t := _world(14)
	var w: World = t[0]
	var pc = w.pc_entity()
	pc.pos = Places.area(w, "brackenford").get_center()
	pc.bed = null
	Sim.run(w, defs, Clock.HOUR)
	if _who(w, "Hale").tier != 2:
		return "the homestead in the hourly tier with the player at Brackenford (tier %d)" % _who(w, "Hale").tier
	var ts := _torches(w, "homestead", 28)   # (1.6: the store wanted climbs by the day: 40 over was all the torches' own by autumn's fourth)
	var since: int = w.time
	var r := _night_hours(w, ts, 18)
	var feeds := _feeds(w, ts, since)
	print("  hourly: lit %d of %d torch-hours after dark; feeds %s" % [r[0], r[1], feeds.values().map(func(a): return a.size())])
	if r[1] == 0 or float(r[0]) / float(r[1]) < 0.9:
		return "lit after dark, away: %d of %d torch-hours" % r
	for id in feeds:
		if feeds[id].size() != 1:
			return "a log a torch for the night: torch %d fed %d times" % [id, feeds[id].size()]
	return _problems(w)


## The day step (a skip; tier 3 lives a far village's day on it): a torch's four logs (0.79: was
## a log a day) from whichever of the household comes to it first, never a second while they last;
## given again once under half a log's burning is left: about a log a day all told.
func the_day_step_gives_a_log_a_day() -> String:
	var t := _world(0)
	var w: World = t[0]
	var ts := _torches(w, "homestead", 10 * TORCHES)
	var top: float = float(defs.get_def("items", "firewood").properties.fuel) * Places.LAMP_NIGHT
	var given := {}
	w.skipping = true
	for d in 8:
		var before := {}
		for s in ts:
			before[s.id] = float(s.get("fuel", 0.0))
		Chronicle.day(w, defs)
		for s in ts:
			var got: float = float(s.get("fuel", 0.0)) - float(before[s.id])
			if got > 1e-6:
				if absf(float(s.get("fuel", 0.0)) - top) > 1.0:
					w.skipping = false
					return "day %d: a torch given its four logs at once (fuel %.2f, want %.2f)" % [d + 1, float(s.get("fuel", 0.0)), top]
				given[s.id] = int(given.get(s.id, 0)) + 1
	w.skipping = false
	for s in ts:
		if int(given.get(s.id, 0)) < 1 or int(given.get(s.id, 0)) > 3:
			return "eight days: fed one to three times, not every day (%s)" % [given]
	return ""   # (a skip's world is checked as a skip's: no bubble about the player here)


## Eastmere's torches, the player at home: the village lives far (tier 3: a day at a time on
## the day step's model, each member's turn at its own minute by day), and its household gives
## each torch its logs (0.79: four at a time, so once or twice in three days), never two in a day, whoever's turn comes first. (When in the day a tier-3
## torch burns is as abstract as the rest of its day: nobody is there to see it.) Brackenford
## (the hourly tier while Orrin employs Bree) is the hourly check's case.
func a_far_village_keeps_its_torches() -> String:
	var t := _world(14)
	var w: World = t[0]
	var ts := _torches(w, "eastmere", 40)
	Sim.run(w, defs, Clock.HOUR)
	var tier: int = 0
	for e in Places.members(w, "eastmere"):
		tier = maxi(tier, int(e.tier))
	if tier != 3:
		return "Eastmere lives far from the homestead (tier %d)" % tier
	var fed := {}
	for s in ts:
		fed[s.id] = []
	for h in 72:
		var before := {}
		for s in ts:
			before[s.id] = float(s.get("fuel", 0.0))
		Sim.run(w, defs, Clock.HOUR)
		for s in ts:
			var got: float = float(s.get("fuel", 0.0)) - float(before[s.id])
			if got > 0.5:
				fed[s.id].append([h, got])
	print("  eastmere (tier %d): logs given %s" % [tier, fed.values()])
	for id in fed:
		if fed[id].size() < 1 or fed[id].size() > 2:   # (0.79: four logs at a time, a few days' burning)
			return "four logs, not a log a day, over three days: torch %d %s" % [id, fed[id]]
		for i in fed[id].size():
			if float(fed[id][i][1]) > float(defs.get_def("items", "firewood").properties.fuel) * Places.LAMP_NIGHT + 1e-6:
				return "a log at a time: torch %d %s" % [id, fed[id]]
			if i > 0 and int(fed[id][i][0]) - int(fed[id][i - 1][0]) < 20:
				return "never two in a day: torch %d %s" % [id, fed[id]]
	return _problems(w)
