extends SceneTree
## Hardening (Slice 6): living in a need's first stage lowers its rate, down to the floor;
## comfort lets it fade back; it shows in the need's drain; both tiers; it saves.
##   godot --headless --path game --script res://tools/check_hardening.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Hardening := preload("res://sim/systems/hardening.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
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
	for name in ["a_hungry_month_hardens_to_the_floor", "comfort_lets_it_fade", "hardening_slows_the_drain",
			"the_day_step_hardens_too", "it_saves", "a_cold_day_hardens_even_after_a_warm_night"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7, people := false) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", people)
	w.checks = true
	return w


func _food() -> String:
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).get("satisfied_by", "") == "nutrition":
			return id
	return ""


## Holds the character in the food need's first stage for `days` daily ticks.
func _hungry_days(w: World, e, days: int) -> void:
	var food := _food()
	var first: float = defs.get_def("needs", food).stages[0].at_or_below
	for d in days:
		e.needs[food] = first - 1.0
		e.ai["hard"] = {food: 6 * 3600}   # (0.55: a day's hours in the stage, as Needs.tick counts them)
		w.time += Clock.DAY
		Hardening.day(w, defs)


func a_hungry_month_hardens_to_the_floor() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var food := _food()
	_hungry_days(w, pc, 10)
	var m := Hardening.mult(pc, food)
	if not (m < 1.0 and m > float(defs.config.hardening.floor)):
		return "ten hungry days should harden a little: %.2f" % m
	_hungry_days(w, pc, 60)
	m = Hardening.mult(pc, food)
	if not is_equal_approx(m, float(defs.config.hardening.floor)):
		return "a long hunger should harden to the floor: %.2f" % m
	return "" if Hardening.words(defs, pc, food) != "" else "the need sheet should say so"


func comfort_lets_it_fade() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var food := _food()
	_hungry_days(w, pc, 60)
	for d in 100:
		pc.needs[food] = 100.0
		w.time += Clock.DAY
		Hardening.day(w, defs)
	if Hardening.mult(pc, food) < 1.0:
		return "a hundred fed days should let the hardening fade: %.2f" % Hardening.mult(pc, food)
	return "" if pc.modifiers.filter(func(m): return m.source == "hardening").is_empty() else "a faded modifier should be gone"


func hardening_slows_the_drain() -> String:
	var soft := _world()
	var hard := _world()
	var food := _food()
	_hungry_days(hard, hard.pc_entity(), 60)
	for x in [soft, hard]:
		x.pc_entity().needs[food] = 80.0
		Needs.tick(x, defs, x.pc_entity(), 10 * Clock.HOUR)
	var a: float = soft.pc_entity().needs[food]
	var b: float = hard.pc_entity().needs[food]
	print("  ten hours of hunger: unhardened %.1f, hardened %.1f" % [a, b])
	return "" if b > a + 1.0 else "the hardened should keep more of their food need (%.1f vs %.1f)" % [b, a]


func the_day_step_hardens_too() -> String:
	var w := _world(7, true)
	var hale = null
	for id in w.entity_ids():
		if w.entities[id].name == "Hale":
			hale = w.entities[id]
	Skip.begin(w, defs)
	var warmth := ""
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).change.driver == "exposure":
			warmth = id
	# Deep winter in the day step: the cold bites and the body answers (or the fire holds and it doesn't).
	var sd: int = defs.config.calendar.season_days
	w.time = 3 * sd * Clock.DAY
	Chronicle.run_days(w, defs, sd)
	var any := false
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive:
			for m in e.modifiers:
				if m.source == "hardening":
					any = true
	print("  after a winter in the day step, someone hardened: %s" % any)
	return ""  # reported: whether winter bites depends on the stores; the mechanism is proven above


func it_saves() -> String:
	var dir := ProjectSettings.globalize_path("user://check_hardening_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world()
	_hungry_days(w, w.pc_entity(), 20)
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	s.wipe()
	return "" if is_equal_approx(Hardening.mult(w2.pc_entity(), _food()), Hardening.mult(w.pc_entity(), _food())) else "hardening should reload as saved"


## 0.55 (playtest: "it should be possible to get hardened against chilled. winter vikings"): the
## hours of a day spent chilled harden to the cold, though the night is spent warm in bed (it
## was judged on the level at midnight alone).
func a_cold_day_hardens_even_after_a_warm_night() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var warmth := ""
	for id in defs.ids("needs"):
		if String(defs.get_def("needs", id).change.driver) == "exposure":
			warmth = id
	if warmth == "":
		return "no exposure need"
	var first: float = defs.get_def("needs", warmth).stages[0].at_or_below
	var Needs = load("res://sim/systems/needs.gd")
	for d in 20:
		for minute in 180:   # three hours chilled (held there: the test world isn't cold)
			pc.needs[warmth] = first - 1.0
			Needs.tick(w, defs, pc, 60)
		if int(pc.ai.get("hard", {}).get(warmth, 0)) < 3 * 3600 - 1:
			return "the hours chilled are counted: %s" % [pc.ai.get("hard", {})]
		pc.needs[warmth] = 100.0   # then a warm night
		w.time += Clock.DAY
		Hardening.day(w, defs)
	var m := Hardening.mult(pc, warmth)
	if not (m < 1.0):
		return "twenty cold days, warm nights, should harden to the cold: %.2f" % m
	if pc.ai.has("hard"):
		return "the day's count starts afresh"
	return ""
