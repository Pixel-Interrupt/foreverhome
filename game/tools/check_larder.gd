extends SceneTree
## 0.38 playtest: food at home is one figure, counted over every store (playtest: Bree left
## Brackenford "for food" with plenty in the other huts), and people eat what will spoil
## soonest, from whichever store it's in. tests/test_larder.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Places := preload("res://sim/systems/places.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Raids := preload("res://sim/systems/raids.gd")
const News := preload("res://sim/systems/news.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Clock := preload("res://sim/core/clock.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["food_in_any_hut_counts", "nobody_leaves_for_food_with_food_in_the_next_hut",
			"the_soonest_to_spoil_is_eaten_first_whichever_hut", "away_from_the_player_too", "the_day_step_eats_from_every_store",
			"an_empty_store_is_news_only_when_all_are_empty"]:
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
	w.checks = true
	w.time = 2 * Clock.DAY + 10 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _food(defs_, item: String) -> float:
	return float(defs_.get_def("items", item).get("properties", {}).get("nutrition", 0.0))


## Every store of a place emptied of food; then `qty` of `item` put in its LAST store (not
## the one the old reckoning looked at). Returns that store.
func _food_in_last(w: World, place: String, item: String, qty: int, spoil := 0.0):
	var ss: Array = Places.stores(w, defs, Places.area(w, place))
	for s in ss:
		for st in s.storage.duplicate():
			if _food(defs, st.item) > 0.0:
				w.ledger_change(st.item, -Inventory.take(s.storage, st.item, 999).qty)
	var last = ss[-1]
	Inventory.add(last.storage, item, qty)
	w.ledger_change(item, qty)
	if spoil > 0.0:
		for st in last.storage:
			if st.item == item:
				st["spoil"] = spoil
	return last


func food_in_any_hut_counts() -> String:
	var w := _world()
	var ss: Array = Places.stores(w, defs, Places.area(w, "brackenford"))
	if ss.size() < 2:
		return "Brackenford should have more than one store: %d" % ss.size()
	_food_in_last(w, "brackenford", "dried_berries", 200)
	var fd: Dictionary = Places.food_days(w, defs, "brackenford", Raids.per_day_food(defs))
	var expect: float = 200.0 * _food(defs, "dried_berries") / (Raids.per_day_food(defs) * int(fd.people))
	if absf(float(fd.days) - expect) > 0.01:
		return "the shared figure: %s, expected %.2f days" % [fd, expect]
	return "" if Places.food_at(w, defs, Places.area(w, "brackenford")) > 0.0 else "all the stores are counted"


func nobody_leaves_for_food_with_food_in_the_next_hut() -> String:
	var w := _world()
	_food_in_last(w, "brackenford", "dried_berries", 300)
	var bree = _who(w, "Bree")
	var here: Dictionary = Moving.provision(w, defs, "brackenford", bree, true)
	if float(here.food_days) < 5.0:
		return "Brackenford has days of food in its last hut: %s" % [here]
	bree.needs["food"] = 10.0
	if Raids.desperate(w, defs, bree):
		return "nobody is desperate with food in the next hut"
	return ""


func the_soonest_to_spoil_is_eaten_first_whichever_hut() -> String:
	var w := _world()
	var area := Places.area(w, "homestead")
	var ss: Array = Places.stores(w, defs, area)
	if ss.size() < 1:
		return "no store at home"
	# Fresh berries in the first store, berries nearly gone off in the last.
	var near = _food_in_last(w, "homestead", "berries", 5, float(defs.get_def("items", "berries").spoilage.fresh_for_hours) - 2.0)
	var first = ss[0]
	if first == near:
		# One store only: add a second loose pile? Use the same store with a fresh stack of another food.
		Inventory.add(first.storage, "roots", 5)
		w.ledger_change("roots", 5)
	else:
		Inventory.add(first.storage, "berries", 5)
		w.ledger_change("berries", 5)
	var pick: Array = Places.food_first(w, defs, area, "nutrition")
	if pick.is_empty() or pick[0] != near or pick[1].item != "berries" or float(pick[1].get("spoil", 0.0)) <= 0.0:
		return "the berries about to go off come first: %s" % [pick]
	return ""


func away_from_the_player_too() -> String:
	var w := _world()
	var area := Places.area(w, "brackenford")
	var near = _food_in_last(w, "brackenford", "berries", 5, float(defs.get_def("items", "berries").spoilage.fresh_for_hours) - 2.0)
	var ss: Array = Places.stores(w, defs, area)
	Inventory.add(ss[0].storage, "dried_berries", 20)
	w.ledger_change("dried_berries", 20)
	var orrin = _who(w, "Orrin")
	orrin.needs["food"] = 40.0
	for st in orrin.inventory.duplicate():
		if _food(defs, st.item) > 0.0:
			w.ledger_change(st.item, -Inventory.take(orrin.inventory, st.item, 999).qty)
	Tiers._satisfy(w, defs, orrin, "food", area)
	if Inventory.count(near.storage, "berries") >= 5:
		return "Orrin (away from the player) eats the berries about to go off first"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func the_day_step_eats_from_every_store() -> String:
	var w := _world()
	var area := Places.area(w, "brackenford")
	var near = _food_in_last(w, "brackenford", "dried_berries", 40)
	var larders: Array = Chronicle._larders(w, defs, area)
	if larders.size() != Places.stores(w, defs, area).size():
		return "every store is a larder"
	var orrin = _who(w, "Orrin")
	for st in orrin.inventory.duplicate():
		if _food(defs, st.item) > 0.0:
			w.ledger_change(st.item, -Inventory.take(orrin.inventory, st.item, 999).qty)
	orrin.needs["food"] = 30.0
	Chronicle._eat(w, defs, orrin, "food", larders, Chronicle._food_order(defs))
	if Inventory.count(near.storage, "dried_berries") >= 40:
		return "the day step eats from the hut that has food"
	return "" if float(orrin.needs.food) > 30.0 else "and is fed"


func an_empty_store_is_news_only_when_all_are_empty() -> String:
	var w := _world()
	_food_in_last(w, "brackenford", "dried_berries", 200)
	News.day(w, defs)
	if _who(w, "Orrin").ai.get("news", []).any(func(it): return it.k == "store_empty"):
		return "food in another hut: not empty"
	return ""
