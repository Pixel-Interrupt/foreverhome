extends SceneTree
## Purpose: life goals (0.31+, systems/purpose.gd). tests/test_purpose.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Social := preload("res://sim/systems/social.gd")
const Commands := preload("res://sim/core/commands.gd")
const Codec := preload("res://sim/save/codec.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Needs := preload("res://sim/systems/needs.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["villagers_take_up_aims_the_player_chooses", "an_aim_reached_is_celebrated", "purpose_follows_progress", "a_year_of_aims_in_the_day_step", "aims_survive_a_save"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func villagers_take_up_aims_the_player_chooses() -> String:
	var w := _world()
	w.time += Clock.DAY
	Purpose.day(w, defs)
	var pc := w.pc_entity()
	if not Purpose.goal_of(pc).is_empty():
		return "the player chooses their own aim"
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != pc.id and Purpose.goal_of(e).is_empty() and not Purpose.choices(w, defs, e).is_empty():
			return "%s should have taken up an aim" % e.name
	var why := Commands.apply(w, defs, {"type": "set_goal", "goal": "friends"})
	if why != "" or String(Purpose.goal_of(pc).get("id", "")) != "friends":
		return "the player sets an aim: %s" % why
	return ""


func an_aim_reached_is_celebrated() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var best := Purpose.best_skill(pc)
	Commands.apply(w, defs, {"type": "set_goal", "goal": "master_craft"})
	if String(Purpose.goal_of(pc).get("skill", "")) != best:
		return "mastery aims at the skill they're best at (%s): %s" % [best, Purpose.goal_of(pc)]
	pc.skills[best] = float(defs.get_def("goals", "master_craft").level)   # (0.54.2: 50, was 10)
	var hale = null
	for id in w.entity_ids():
		if w.entities[id].name == "Hale":
			hale = w.entities[id]
	var before := Social.opinion(w, hale.id, pc.id)
	w.time += Clock.DAY
	Purpose.day(w, defs)
	# 0.76: reached, it is recorded, and the road goes straight on to its one next step (systems/aims.gd)
	var nx: Array = defs.get_def("goals", "master_craft").get("next", [])
	var want := String(nx[0]) if nx.size() == 1 else ""
	if String(Purpose.goal_of(pc).get("id", "")) != want or pc.ai.get("achieved", []).size() != 1:
		return "reached, the aim is recorded and the road goes on to %s: %s" % [want, Purpose.goal_of(pc)]
	if not w.events.any(func(e): return e.kind == "achieved"):
		return "it goes in the history"
	if Social.opinion(w, hale.id, pc.id) <= before:
		return "a friend thinks the more of them"
	if "master_craft" in Purpose.choices(w, defs, pc):
		return "an aim reached isn't offered again"
	return ""


func purpose_follows_progress() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var c: Dictionary = defs.get_def("needs", "purpose").change
	var none := Purpose.target(w, defs, pc, c)
	Commands.apply(w, defs, {"type": "set_goal", "goal": "master_craft"})
	pc.skills[Purpose.best_skill(pc)] = 0.9 * float(defs.get_def("goals", "master_craft").level)   # nine tenths of the way
	var near := Purpose.target(w, defs, pc, c)
	if near <= none + 20.0:
		return "nine tenths of the way should mean a good deal of purpose: %s -> %s" % [none, near]
	pc.needs["purpose"] = 10.0
	return "" if Needs.mood(defs, pc) < Needs.mood(defs, _world().pc_entity()) else "aimless weighs on mood"


func a_year_of_aims_in_the_day_step() -> String:
	var w := _world()
	w.skipping = true
	Chronicle.run_days(w, defs, Clock.year_days(defs.config.calendar))
	var with_aim := 0
	var people := 0
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and not e.ai.has("from_far"):   # (a band that came by last week has none yet)
			people += 1
			if not Purpose.goal_of(e).is_empty() or not e.ai.get("achieved", []).is_empty():
				with_aim += 1
	print("  a year: %d of %d with an aim; %d reached" % [with_aim, people, w.events.filter(func(e): return e.kind == "achieved").size()])
	if with_aim < people - 1:
		return "nearly everyone should have an aim after a year"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func aims_survive_a_save() -> String:
	var w := _world()
	w.time += Clock.DAY
	Purpose.day(w, defs)
	var d1 := JSON.stringify(Codec.to_dict(w, defs, "t").entities)
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world
	var d2 := JSON.stringify(Codec.to_dict(again, defs, "t").entities)
	return "" if d1 == d2 else "aims should round-trip"
