extends SceneTree
## Skipping ahead (Slice 2, S2-M3): the day step keeps a stocked homestead alive through
## the seasons, people age and die, offspring come home grown, migrants join, a hundred
## years complete fast enough, and a new character arrives after. tests/test_skip.py runs it.
##   godot --headless --path game --script res://tools/check_skip.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const AI := preload("res://sim/systems/ai.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["a_year_in_the_day_step", "winter_in_the_day_step", "the_old_die", "children_come_home_grown",
			"a_hundred_years", "the_skip_ends_with_a_stranger", "the_skip_is_the_same_after_a_reload"]:
		var only := OS.get_cmdline_user_args()
		if not only.is_empty() and not only.has(name):
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _alive_at(w: World, place: String) -> Array:
	var out := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and Places.home_id(w, e) == place:
			out.append(e.name)
	return out


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


# --- scenarios ------------------------------------------------------------------------

func a_year_in_the_day_step() -> String:
	var w := _world()
	Skip.begin(w, defs)
	var t0 := Time.get_ticks_msec()
	var problems := PackedStringArray()
	Chronicle.run_days(w, defs, Clock.year_days(defs.config.calendar), func(d):
		if d % 15 == 0 and problems.is_empty():
			problems = Invariants.check(w, defs))
	var ms := Time.get_ticks_msec() - t0
	if not problems.is_empty():
		return "%s" % problems
	var home := _alive_at(w, "homestead")
	print("  a year: %d ms; homestead: %s; events %d" % [ms, home, w.events.size()])
	if home.size() < 2:
		return "a stocked homestead should come through a year (alive: %s)" % [home]
	# Timing is reported, and only wildly off fails (the suite runs four checks at once).
	# 45 s, was 30 s: Eastmere (slice 7) makes the map's cast nine, not six, so a year is half as
	# many person-days again (25.6 s -> 36.2 s, measured side by side on a busy dev PC).
	return "" if ms < 45000 else "a year took %d ms; a century must fit in a few minutes" % ms


func winter_in_the_day_step() -> String:
	var w := _world()
	Skip.begin(w, defs)
	var cal: Dictionary = defs.config.calendar
	var store = Places.store(w, defs, _who(w, "Hale"), Places.area(w, "homestead"))
	var before_winter := -1.0
	for d in Clock.year_days(cal):
		Chronicle.day(w, defs)
		if Clock.season(w.time, cal) == "winter" and before_winter < 0.0:
			before_winter = AI.food_in(defs, store.storage)
	print("  store going into winter: %.0f nutrition" % before_winter)
	return "" if before_winter >= 100.0 else "the day step should lay in food before winter (had %.0f)" % before_winter


func the_old_die() -> String:
	var w := _world()
	var hale = _who(w, "Hale")  # 52
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 40 * Clock.year_days(defs.config.calendar))
	if hale.alive:
		return "Hale should not see 92"
	# 0.91.1: four-way walks move who fights whom; Hale (52) may fall to wounds first. The
	# point is that the old die of age somewhere in 40 years, and every death gets an obituary.
	if not w.obituaries.any(func(o): return o.id == hale.id):
		return "no obituary for Hale (%s)" % hale.cause
	if not w.obituaries.any(func(o): return o.cause == "old_age"):
		return "nobody died of old age in 40 years (Hale: %s)" % hale.cause
	return ""


func children_come_home_grown() -> String:
	var w := _world(3)
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 40 * Clock.year_days(defs.config.calendar))
	var born := w.events.filter(func(e): return e.kind == "born").size()
	var grown := w.events.filter(func(e): return e.kind == "came_of_age").size()
	print("  40 years: %d born, %d came home grown; homestead %s; Brackenford %s" % [born, grown, _alive_at(w, "homestead"), _alive_at(w, "brackenford")])
	if born == 0:
		return "with Wren (18 next year) and Tamsin of age, someone should have been born in 40 years"
	if grown == 0:
		return "children born in the first twenty years should have come home by 40"
	for b in w.bonds:
		if b.type == "parent":
			return ""
	return "a grown child should have a parent bond"


func a_hundred_years() -> String:
	var w := _world(11)
	Skip.begin(w, defs)
	var t0 := Time.get_ticks_msec()
	var problems := PackedStringArray()
	var days := 100 * Clock.year_days(defs.config.calendar)
	var lived := [0]   # person-days lived in the skip (the living counted after each day)
	Chronicle.run_days(w, defs, days, func(d):
		lived[0] += w.living_people().filter(func(o): return o.kind == "person").size()
		if d % 60 == 59 and problems.is_empty():
			problems = Invariants.check(w, defs))
	var ms := Time.get_ticks_msec() - t0
	var alive := 0
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].alive:
			alive += 1
	var kinds := {}
	for ev in w.homestead_history:
		kinds[ev.kind] = kinds.get(ev.kind, 0) + 1
	var per := float(ms) / maxf(1.0, float(lived[0]))
	print("  100 years in %.1f s: %d alive (%s at the homestead), %d person-days, %.1f ms a person-day, %d history entries %s" % [ms / 1000.0, alive, _alive_at(w, "homestead").size(), lived[0], per, w.homestead_history.size(), JSON.stringify(kinds)])
	if not problems.is_empty():
		return "%s" % problems
	# 0.85: the guard is the day step's cost a person-day, not the century's total (900 s until 0.84).
	# The total follows how many live (seed 11 grows from 8 to 40-70 by mid-century as villages are
	# founded), and since 0.81 it has been far past 900 s: a century on 0.85 is ~2.5 h on the dev PC
	# (load ~2). What the phone pays for a far village is this rate (tier 3 runs this day step),
	# which on 0.85 is ~30-60 ms a person-day on the dev PC (more early on, when each village's day is
	# shared by few). PERSON_DAY_MS catches a step that has become about twice as slow.
	if per > PERSON_DAY_MS:
		return "the day step took %.1f ms a person-day over a century (at most %.0f): too slow for the phone" % [per, PERSON_DAY_MS]
	return ""


## See a_hundred_years: measured on 0.85.0, the dev PC at load ~2 (see the measured line in CLAUDE.md).
const PERSON_DAY_MS := 90.0


func the_skip_ends_with_a_stranger() -> String:
	var w := _world()
	var wren := w.pc_entity()
	var err := Commands.apply(w, defs, {"type": "skip_years", "years": 5})
	if err != "":
		return err
	var pc := w.pc_entity()
	if pc == wren or not pc.alive or w.skipping:
		return "after the skip a new character should be playing"
	if Clock.year(w.time, defs.config.calendar) != 6:
		return "five years should have passed, it's year %d" % Clock.year(w.time, defs.config.calendar)
	if not w.events.any(func(e): return e.kind == "skipped"):
		return "the skip should be in the history"
	if Commands.apply(w, defs, {"type": "wait", "hours": 1}) != "":
		return "time should run for the new character"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


func the_skip_is_the_same_after_a_reload() -> String:
	var dir := ProjectSettings.globalize_path("user://check_skip_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world(5)
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	w2.checks = true
	s.wipe()
	for x in [w, w2]:
		Commands.apply(x, defs, {"type": "skip_years", "years": 3})
	return "" if _form(w) == _form(w2) else "the same skip from a saved world should give the same world"
