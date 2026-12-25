extends SceneTree
## 0.79: an aim says what it asks (the designer: "living for 'A merchant's fortune' - after I click
## it, nowhere does it actually say what I have to do and how far along I am"). AimText.asks gives
## one plain line from the goal's data and Purpose.progress's own counts. Every goal in the data,
## and every kind in Vocab.GOAL_KINDS, gets a line; a wealth aim's numbers are right; a preview (a
## choice not taken) reads the same way.
## tests/test_aim079.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Vocab := preload("res://sim/defs/vocab.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const AimText := preload("res://view/aim_text.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["every_goal_says_what_it_asks", "a_wealth_aim_counts_coin", "a_skill_aim_names_the_skill", "the_land_in_a_share"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-12-06T00:00:00Z", true)
	w._defs = defs
	return w


func every_goal_says_what_it_asks() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var kinds := {}
	for id in defs.ids("goals"):
		var gd: Dictionary = defs.get_def("goals", id)
		kinds[String(gd.kind)] = true
		var line := AimText.asks(w, defs, pc, {"id": id, "skill": ""})
		if line.strip_edges() == "" or line.ends_with("% of the way") and String(gd.kind) != "no_magic":
			return "%s (%s) says only %s" % [id, gd.kind, line]
		if line.contains("%") and not String(gd.kind) in ["no_magic", "explored", "villages", "almanac"]:
			return "%s: %s" % [id, line]
	for k in kinds:
		if not k in Vocab.GOAL_KINDS:
			return "a goal of kind %s, not in GOAL_KINDS" % k
	var src := FileAccess.get_file_as_string("res://view/aim_text.gd")
	for k in Vocab.GOAL_KINDS:
		if not src.contains("\"%s\"" % k):
			return "AimText.asks has no words for the kind %s" % k
	return ""


func a_wealth_aim_counts_coin() -> String:
	var w := _world()
	var pc = w.pc_entity()
	Inventory.add(pc.inventory, "coin", 37)
	w.ledger_change("coin", 37)
	var g := {"id": "trade_2", "skill": "social"}
	var want := "100 coin of your own: %d so far" % floori(Purpose.coin_of(w, defs, pc))
	var got := AimText.asks(w, defs, pc, g)
	if got != want or floori(Purpose.coin_of(w, defs, pc)) < 37:
		return "said %s, wanted %s" % [got, want]
	return ""


func a_skill_aim_names_the_skill() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills["smithing"] = 31.4
	var got := AimText.asks(w, defs, pc, {"id": "forge", "skill": "smithing"})
	if got != "Smithing to 50: 31 now":
		return "said %s" % got
	var Purpose2 = load("res://sim/systems/purpose.gd")
	var friends := roundi(Purpose2.progress(w, defs, pc, {"id": "friends", "skill": ""}) * 3.0)
	got = AimText.asks(w, defs, pc, {"id": "friends", "skill": ""})
	if got != "3 friends: %d so far" % friends:
		return "said %s" % got
	return ""


func the_land_in_a_share() -> String:
	var w := _world()
	var got := AimText.asks(w, defs, w.pc_entity(), {"id": "explore", "skill": ""})
	if not got.begins_with("See a quarter of the land: ") or not got.ends_with("% seen"):
		return "said %s" % got
	return ""
