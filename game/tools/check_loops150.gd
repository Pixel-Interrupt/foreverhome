extends "res://tools/check_char130.gd"
## 1.5 (report_loops; the designer: "part of the post-release testing (pulling my phone save) and the world
## report should be repetative/negating actions. take spear/put spear/take spear/put spear/etc"): the day log's
## `watch` and its lp. tests/test_loops150.py runs it.

const DayLog := preload("res://view/day_log.gd")
const AI := preload("res://sim/systems/ai.gd")
const MINE := ["a_spear_in_and_out_is_a_loop", "put_to_use_it_is_not", "a_change_of_mind_is_not", "doings_that_undo_each_other", "never_the_player", "no_room_no_second_asking", "the_days_catch_is_put_away_once"]

var w: World
var dl
var e


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in MINE:
		var msg = call(name)
		msg = msg if msg is String else "stopped by an error"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _start() -> void:
	w = _world()
	dl = DayLog.new()
	e = Places.members(w, "brackenford")[0]
	e.tier = 2
	dl.watch(w, defs)


## `n` times: a spear taken up, and ten minutes on put back.
func _in_and_out(who, n: int, gap := 600, between := Callable()) -> void:
	for i in n:
		w.time += gap
		_give(w, who.inventory, "spear", 1)
		dl.watch(w, defs)
		if between.is_valid():
			between.call()
		w.time += gap
		w.ledger_change("spear", -int(Inventory.take(who.inventory, "spear", 1).qty))
		dl.watch(w, defs)


func _lp() -> Dictionary:
	return dl.tally.get("brackenford", {}).get("lp", {})


func a_spear_in_and_out_is_a_loop() -> String:
	_start()
	_in_and_out(e, 1)
	if not _lp().is_empty():
		return "once is no loop: %s" % _lp()
	_in_and_out(e, 3)
	var got := _lp()
	print("   %s" % got)
	return "" if int(got.get("%s: spear" % e.name, 0)) == 7 else "four times in and out are seven undoings: %s" % got


func put_to_use_it_is_not() -> String:
	_start()
	_in_and_out(e, 5, 600, func(): w.record("hunted", [e.id], {}); w.time += 60; dl.watch(w, defs))
	return "" if _lp().is_empty() else "a spear taken, hunted with, and put away: %s" % _lp()


func a_change_of_mind_is_not() -> String:
	_start()
	_in_and_out(e, 4, 5 * Clock.HOUR)
	return "" if _lp().is_empty() else "five hours between: %s" % _lp()


func doings_that_undo_each_other() -> String:
	_start()
	for i in 4:
		w.time += 600
		w.record("planned" if i % 2 == 0 else "plan_cancelled", [e.id], {})
		dl.watch(w, defs)
	return "" if int(_lp().get("%s: planned/plan_cancelled" % e.name, 0)) == 3 else "planned and cancelled, twice: %s" % _lp()


func never_the_player() -> String:
	_start()
	_in_and_out(w.pc_entity(), 5)
	for p in dl.tally:
		if not dl.tally[p].lp.is_empty():
			return "the player may do as they like: %s" % dl.tally[p].lp
	return ""


## Found by the report: with no room for a field they asked again every ten minutes, and stood about between.
func no_room_no_second_asking() -> String:
	_start()
	var asked := {"name": "plan_build", "type": "field", "score": 0.5}
	var store := {"name": "plan_build", "type": "storehouse", "score": 0.4}
	AI._bench(w, e, "plan_build:field")
	if not AI._set_aside(w, e, asked):
		return "a field refused is asked for again at once"
	if AI._set_aside(w, e, store):
		return "no room for a field keeps a storehouse from being laid out"
	w.time += AI.BENCH_SECONDS
	return "" if not AI._set_aside(w, e, asked) else "never asked for again"


## 1.7 (found by the world report): out of sight, four raw fish were more food than a pack is for, and four pieces of food
## were always kept: they were put away, and away, for days.
func the_days_catch_is_put_away_once() -> String:
	_start()
	var Tiers2 = load("res://sim/systems/tiers.gd")
	var home := Places.area(w, "brackenford")
	for sk in e.inventory.duplicate():
		if float(defs.get_def("items", String(sk.item)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			w.ledger_change(String(sk.item), -int(Inventory.take(e.inventory, String(sk.item), int(sk.qty)).qty))
	_give(w, e.inventory, "raw_fish", 4)
	var had: float = AI._food_carried(defs, e)
	Tiers2._deposit(w, defs, e, home)
	var left: float = AI._food_carried(defs, e)
	if had <= AI.PACK_FOOD:
		return "four raw fish are %s to eat: nothing to put away" % had
	return "" if left <= AI.PACK_FOOD and left > 0.0 else "%s of it still on them" % left
