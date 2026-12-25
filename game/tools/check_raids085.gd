extends SceneTree
## 0.85 (the designer: "make sure the weak villages still raid to survive, but do it for survival
## and pick targets they can actually win against"): Raids.target_for weighs each place's food by
## the odds of the raiders' worth against its night strength. tests/test_raids085.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Far := preload("res://sim/systems/far.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const AI := preload("res://sim/systems/ai.gd")
const Entity := preload("res://sim/state/entity.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_weak_pick_a_target_they_can_take", "the_weak_still_raid_when_nothing_is_easy", "the_strong_go_for_the_fullest"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	Far.ensure(w, defs)
	load("res://sim/systems/tiers.gd").update(w, defs)
	return w


func _give_store(w: World, place: String, item: String, qty: int) -> void:
	var st = Places.stores(w, defs, Places.area(w, place))[0]
	Inventory.add(st.storage, item, qty)
	w.ledger_change(item, qty)
	Prosperity._memo = {}


## Every place's stores but `keep` emptied of food (so only those are worth a raid).
func _empty_but(w: World, keep: Array) -> void:
	for p in w.map.places:
		if String(p.id) in keep:
			continue
		for st in Places.stores(w, defs, Places.area(w, String(p.id))):
			for stack in st.storage.duplicate():
				if float(defs.get_def("items", stack.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
					Inventory.take(st.storage, stack.item, int(stack.qty))
					w.ledger_change(stack.item, -int(stack.qty))
	Prosperity._memo = {}


func _settler(w: World, place: String, nm: String, weapon := "") -> Entity:
	var e: Entity = Chronicle._new_adult(w, defs, nm, w.time - 25 * Clock.year_seconds(defs.config.calendar), place)
	e.tier = 2
	e.action = null
	if weapon != "":
		Inventory.add(e.inventory, weapon, 1)
		w.ledger_change(weapon, 1)
	return e


func _thief(w: World) -> Entity:
	var t := _settler(w, "eastmere", "Hungry")
	for st in t.inventory.duplicate():
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
			Inventory.take(t.inventory, st.item, 999)
			w.ledger_change(st.item, -int(st.qty))
	return t


## Brackenford full and held by armed men, the hermitage with a little: a lone starving thief goes
## for the hermitage's little, not Brackenford's plenty.
func the_weak_pick_a_target_they_can_take() -> String:
	var w := _world()
	_empty_but(w, ["brackenford", "hermitage"])
	_give_store(w, "brackenford", "dried_meat", 400)
	_give_store(w, "hermitage", "dried_meat", 30)
	for i in 6:
		_settler(w, "brackenford", "Guard %d" % i, "iron_spear")
	var t := _thief(w)
	var to := Raids.target_for(w, defs, t)
	var db := Trouble.night_strength(w, defs, "brackenford", false)
	var dh := Trouble.night_strength(w, defs, "hermitage", false)
	print("  (thief %.2f; Brackenford %.2f, hermitage %.2f -> %s)" % [Raids.raiders_worth(w, defs, t), db, dh, to.get("place", "none")])
	if to.is_empty() or String(to.place) != "hermitage":
		return "a lone thief should go for the weakly held hermitage, went for %s" % [to.get("place", "nothing")]
	return ""


## Nowhere easy: they still raid (survival), the least bad place.
func the_weak_still_raid_when_nothing_is_easy() -> String:
	var w := _world()
	_empty_but(w, ["brackenford"])
	_give_store(w, "brackenford", "dried_meat", 400)
	for i in 6:
		_settler(w, "brackenford", "Guard %d" % i, "iron_spear")
	var to := Raids.target_for(w, defs, _thief(w))
	if to.is_empty() or String(to.place) != "brackenford":
		return "with only Brackenford to take from, a starving thief should still try it (got %s)" % [to.get("place", "nothing")]
	return ""


## The same two places for a band far stronger than either: the plenty wins.
func the_strong_go_for_the_fullest() -> String:
	var w := _world()
	_empty_but(w, ["brackenford", "hermitage"])
	_give_store(w, "brackenford", "dried_meat", 400)
	_give_store(w, "hermitage", "dried_meat", 30)
	var party := []
	for i in 14:
		party.append(_settler(w, "eastmere", "Raider %d" % i, "iron_spear"))
	for e in party:
		for st in e.inventory.duplicate():
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				Inventory.take(e.inventory, st.item, 999)
				w.ledger_change(st.item, -int(st.qty))
	if not load("res://sim/systems/groups.gd").found_band(w, defs, party):
		return "the band wasn't formed"
	var lead = party[0]
	for e in party:
		if load("res://sim/systems/groups.gd").leads(w, e):
			lead = e
	var to := Raids.target_for(w, defs, lead)
	print("  (band %.2f; Brackenford %.2f -> %s)" % [Raids.raiders_worth(w, defs, lead), Trouble.night_strength(w, defs, "brackenford", false), to.get("place", "none")])
	if to.is_empty() or String(to.place) != "brackenford":
		return "a strong band should go for Brackenford's plenty, went for %s" % [to.get("place", "nothing")]
	return ""
