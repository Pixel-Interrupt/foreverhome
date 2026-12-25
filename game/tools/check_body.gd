extends SceneTree
## The body over a life (0.31, systems/body.gd): attributes set the pace of the work that
## leans on them, grow with use, wane with disuse, fall with age; Willpower steadies the
## mind. tests/test_body.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Body := preload("res://sim/systems/body.gd")
const Work := preload("res://sim/systems/work.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Commands := preload("res://sim/core/commands.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["strength_sets_the_pace_of_strong_work", "use_builds_and_disuse_wanes", "age_takes_its_toll", "hard_days_build_willpower_and_it_steadies", "a_nap_and_a_quiet_rest", "everyday_use_counts", "crafting_from_the_home_store"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func _strong_process() -> String:
	for pid in defs.ids("processes"):
		var sk := String(defs.get_def("processes", pid).get("skill", ""))
		if Body.attribute_of(defs, sk) == "strength":
			return pid
	return ""


func strength_sets_the_pace_of_strong_work() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var pid := _strong_process()
	if pid == "":
		return "the data should have strong work"
	var at10 := Work.labour_seconds(defs, pc, pid)
	pc.attributes["strength"] = 15
	var at15 := Work.labour_seconds(defs, pc, pid)
	if at15 >= at10:
		return "stronger should be faster at %s: %d s -> %d s" % [pid, at10, at15]
	return ""


func use_builds_and_disuse_wanes() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var sk := String(defs.get_def("processes", _strong_process()).skill)
	for d in Body.GROW_DAYS:
		Body.used(defs, pc, sk, Body.USE_HOURS)
		w.time += Clock.DAY
		Body.day(w, defs)
	if int(pc.attributes.strength) != 11:
		return "%d days of hard work should raise Strength to 11, is %d" % [Body.GROW_DAYS, pc.attributes.strength]
	for d in Body.ATROPHY_DAYS + 1:
		w.time += Clock.DAY
		Body.day(w, defs)
	if int(pc.attributes.strength) != 10:
		return "unused for %d days it wanes to 10, is %d" % [Body.ATROPHY_DAYS, pc.attributes.strength]
	for d in Body.ATROPHY_DAYS * 3:
		w.time += Clock.DAY
		Body.day(w, defs)
	return "" if int(pc.attributes.strength) == 10 else "not below 10 by disuse"


func age_takes_its_toll() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.born = w.time - 70 * Clock.year_seconds(defs.config.calendar)
	for d in 6 * Clock.year_days(defs.config.calendar):
		w.time += Clock.DAY
		Body.day(w, defs)
	var lost: int = 20 - int(pc.attributes.strength) - int(pc.attributes.dexterity)
	if lost < 1:
		return "six years past seventy should cost some Strength or Dexterity"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func hard_days_build_willpower_and_it_steadies() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.needs["food"] = 20.0
	for d in Body.GROW_DAYS:
		w.time += Clock.DAY
		Body.day(w, defs)
	if int(pc.attributes.willpower) != 11:
		return "%d hungry days should raise Willpower to 11, is %d" % [Body.GROW_DAYS, pc.attributes.willpower]
	pc.attributes["willpower"] = 16
	return "" if Body.break_mult(pc) < 0.8 else "Willpower 16 should make a bad spell rarer: x%s" % Body.break_mult(pc)


## 0.31+: Rest: relax an hour awake, or nap two hours, rather than a whole night.
func a_nap_and_a_quiet_rest() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.needs["rest"] = 40.0
	var t0 := w.time
	var why := Commands.apply(w, defs, {"type": "sleep", "hours": 2.0})
	if why != "":
		return why
	var slept: int = w.time - t0
	if slept < 2 * 3600 or slept > 2 * 3600 + 120:
		return "a nap is two hours: slept %d s" % slept
	if pc.action != null and pc.action.type == "sleep":
		return "and they wake"
	var after_nap: float = pc.needs.rest
	if after_nap <= 40.0:
		return "a nap gives rest back"
	pc.needs["rest"] = 40.0
	t0 = w.time
	why = Commands.apply(w, defs, {"type": "relax", "hours": 1.0})
	if why != "" or w.time - t0 < 3500 or pc.action != null:
		return "relaxing is an hour, then done: %s %d" % [why, w.time - t0]
	if float(pc.needs.rest) <= 40.0 or float(pc.needs.rest) >= after_nap:
		return "a quiet hour gives a little rest back, less than a nap: %s (nap %s)" % [pc.needs.rest, after_nap]
	return ""


## 0.31+: carrying a heavy pack, picking a way through rough ground, pushing on through
## hardship: each is a minute of an attribute's use.
func everyday_use_counts() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var Inventory = load("res://sim/systems/inventory.gd")
	pc.action = {"type": "walk", "path": [], "progress": 0}
	Body.minute(w, defs, pc)
	if int(pc.ai.get("body", {}).get("use", {}).get("strength", 0)) != 0:
		return "a light pack is no use of Strength"
	var limit: float = Inventory.carry_limit(defs, pc)
	Inventory.add(pc.inventory, "stone", int(ceil(limit / maxf(0.1, float(defs.get_def("items", "stone").weight)))))
	Body.minute(w, defs, pc)
	if int(pc.ai.body.use.get("strength", 0)) != 1:
		return "walking under a full pack is a minute of Strength: %s" % [pc.ai.body]
	pc.needs["food"] = 30.0
	Body.minute(w, defs, pc)
	if int(pc.ai.body.use.get("willpower", 0)) < 1:
		return "pushing on while hungry is Willpower's: %s" % [pc.ai.body]
	return ""


## 0.32+: standing at your own store, a craft takes what the pack lacks from the shelf, and
## what won't fit in the pack goes on the shelf.
func crafting_from_the_home_store() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var Inventory = load("res://sim/systems/inventory.gd")
	var Raids = load("res://sim/systems/raids.gd")
	var Places = load("res://sim/systems/places.gd")
	var store = Raids.store_in(w, Places.area(w, "homestead"))
	var d: Dictionary = defs.get_def("processes", "make_club")
	for inp in d.inputs:
		var have: int = Inventory.count(pc.inventory, inp.item)
		w.ledger_change(inp.item, -Inventory.take(pc.inventory, inp.item, have).qty)
		Inventory.add(store.storage, inp.item, int(inp.qty) + 2)
		w.ledger_change(inp.item, int(inp.qty) + 2)
	pc.pos = Vector2i(store.pos[0], store.pos[1])
	var c: Dictionary = Work.check(w, defs, pc, "make_club")
	if String(c.why) != "":
		return "at the hut, the store's materials count: %s" % c.why
	var clubs: int = Inventory.count(pc.inventory, "club") + Inventory.count(store.storage, "club")
	Work._complete(w, defs, pc, "make_club", null)
	if Inventory.count(pc.inventory, "club") + Inventory.count(store.storage, "club") <= clubs:
		return "a club should be made"
	pc.pos = Vector2i(store.pos[0] + 30, store.pos[1])
	while not w.map.walkable(pc.pos):
		pc.pos += Vector2i(1, 0)
	if String(Work.check(w, defs, pc, "make_club").why) == "":
		return "away from the hut, only the pack counts"
	var p = load("res://sim/systems/invariants.gd").check(w, defs)
	return "" if p.is_empty() else "%s" % [p]
