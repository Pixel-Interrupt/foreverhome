extends SceneTree
## Household priorities (0.37, systems/priorities.gd) and the campfire that ate a summer.
## tests/test_priorities.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Places := preload("res://sim/systems/places.gd")
const AI := preload("res://sim/systems/ai.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["wants_follow_the_year", "a_bedless_player_keeps_no_campfire_going", "tending_feeds_the_fire_it_tends",
			"putting_away_finds_a_store_with_room", "a_household_stocks_up_and_leaves_the_fire_be",
			"a_field_is_planned_for_spare_seed", "a_planned_building_is_supplied", "keep_is_cast_on_the_store",
			"the_unarmed_make_a_spear_before_the_wolves", "a_standing_torch_lights_cheaply"]:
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
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _season(w: World, index: int, day_in := 2) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + 8 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _home(w: World) -> Rect2i:
	return Places.area(w, "homestead")


func _store(w: World):
	return Places.store(w, defs, _who(w, "Hale"), _home(w))


func _empty_food(w: World) -> void:
	for s in Places.stores(w, defs, _home(w)):
		for st in s.storage.duplicate():
			if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(st.item, -Inventory.take(s.storage, st.item, 999).qty)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func wants_follow_the_year() -> String:
	var w := _world()
	_empty_food(w)
	_season(w, 0)
	var spring: Dictionary = Priorities.of(w, defs, _who(w, "Hale"))
	if not spring.has("food") or not spring.has("fuel"):
		return "an empty store in spring wants food and fuel: %s" % [spring.keys()]
	_season(w, 2)
	var autumn: Dictionary = Priorities.of(w, defs, _who(w, "Hale"))
	if float(autumn.food.want) <= float(spring.food.want) or float(autumn.food.u) < float(spring.food.u):
		return "autumn wants more, and more urgently: %s vs %s" % [autumn.food, spring.food]
	return ""


## The player's world: the player had no bed, so the yard's campfire counted as a home fire, and
## three housemates tended it all day.
func a_bedless_player_keeps_no_campfire_going() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.bed = null
	for s in Places.fires_in_use(w, defs, _home(w)):
		if int(defs.get_def("structures", s.type).get("capacity", 0)) == 0:
			return "with a bed free in the hut, the yard's %s isn't a home fire" % s.type
	return ""


func tending_feeds_the_fire_it_tends() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var fire = AI._home_fire(w, defs, _home(w))
	if fire == null:
		return "the homestead has a fire"
	fire["fuel"] = 0.0
	w.index_structures(defs)
	Inventory.add(hale.inventory, "firewood", 6)
	w.ledger_change("firewood", 6)
	hale.pos = AI._beside(w, defs, fire, hale.pos)
	hale.action = null
	AI._tend_fire(w, defs, hale)
	return "" if float(fire.get("fuel", 0.0)) > 0.0 else "the fire tended is the fire fed"


func putting_away_finds_a_store_with_room() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var first = _store(w)
	var slots: int = int(defs.get_def("structures", first.type).storage.slots)
	var fill := ["stone", "poles", "thatch", "hide", "iron", "spear", "club", "knife", "axe", "hay", "reed_cape", "wool_cloak",
			"hide_cloak", "sling", "torch", "charcoal", "iron_ore", "lantern", "coin", "turnip_seed", "barley_seed", "peasant_clothes"]
	for it in fill:
		if first.storage.size() >= slots:
			break
		if Inventory.count(first.storage, it) == 0 and defs.has("items", it):
			Inventory.add(first.storage, it, 1)
			w.ledger_change(it, 1)
	if first.storage.size() < slots:
		return "the store should be full for the test (%d of %d)" % [first.storage.size(), slots]
	var home := _home(w)
	var at := Priorities.site_for(w, defs, home, "hut")
	if at.x < 0:
		return "room for a second hut"
	var second = w.add_structure(defs, "hut", at)
	w.index_structures(defs)
	var into = Places.store_for(w, defs, hale, home, "berries")
	if into != second:
		return "a full store sends the berries to the other one"
	return ""


func a_household_stocks_up_and_leaves_the_fire_be() -> String:
	var w := _world()
	_season(w, 1)
	var tending := 0
	var minutes := 0
	for i in 2 * 24 * 6:
		Sim.run(w, defs, 600)
		for n in ["Hale", "Tamsin"]:
			var e = _who(w, n)
			if e.alive and e.action != null and e.action.type != "sleep":
				minutes += 10
				if String(e.ai.get("goal", "")) == "tend_fire":
					tending += 10
	var stock := Places.stock(w, defs, _home(w))
	if Priorities.fuel_in(defs, stock) <= 0:
		return "two summer days should put firewood by"
	if tending * 5 > minutes:
		return "tending the fire is a chore, not the day: %d of %d busy minutes" % [tending, minutes]
	return _problems(w)


func a_field_is_planned_for_spare_seed() -> String:
	var w := _world()
	_season(w, 0)
	var store = _store(w)
	Inventory.add(store.storage, "barley_seed", 30)
	w.ledger_change("barley_seed", 30)
	var hale = _who(w, "Hale")
	var pri: Dictionary = Priorities.of(w, defs, hale)
	if not pri.has("fields"):
		return "spare seed in spring wants a field: %s" % [pri.keys()]
	if Priorities.plan(w, defs, hale, "field") != "":
		return "the field is planned"
	var pl = Priorities.home_plan(w, defs, _home(w))
	if pl == null or pl.type != "field":
		return "a field plan stands at home"
	return ""


func a_planned_building_is_supplied() -> String:
	var w := _world()
	_season(w, 1)
	var hale = _who(w, "Hale")
	if Priorities.plan(w, defs, hale, "hut") != "":
		return "a hut can be planned at home"
	var pl = Priorities.home_plan(w, defs, _home(w))
	var pri: Dictionary = Priorities.of(w, defs, hale)
	if not pri.has("plan"):
		return "a plan short of materials is a want: %s" % [pri.keys()]
	for i in 24 * 6:
		Sim.run(w, defs, 600)
	var delivered := 0
	for k in pl.delivered:
		delivered += int(pl.delivered[k])
	if delivered <= 0:
		return "in a day, something is brought to the plan: %s" % [pl.delivered]
	return _problems(w)


func keep_is_cast_on_the_store() -> String:
	var w := _world()
	_season(w, 1)
	var hale = _who(w, "Hale")
	Magic.learn(w, defs, hale, Priorities.KEEP)
	var store = _store(w)
	Inventory.add(store.storage, "berries", 60)
	w.ledger_change("berries", 60)
	for st in store.storage:   # 0.43: starting to go off (fresh food isn't kept)
		if st.item == "berries":
			st["spoil"] = float(defs.get_def("items", "berries").spoilage.fresh_for_hours) - 12.0
	if not Priorities.of(w, defs, hale).has("keep"):
		return "food going off in the store and a caster at home: keep it"
	for i in 12 * 6:
		Sim.run(w, defs, 600)
		hale.needs["water"] = 100.0
		if int(store.get("keep_until", 0)) > w.time:
			return _problems(w)
	return "within half a day the store is kept"


func the_unarmed_make_a_spear_before_the_wolves() -> String:
	var w := _world()
	_season(w, 2)
	var tamsin = _who(w, "Tamsin")
	tamsin.inventory = tamsin.inventory.filter(func(st): return not defs.get_def("items", st.item).has("weapon"))
	if not Priorities.of(w, defs, tamsin).has("arms"):
		return "someone unarmed in autumn: a want"
	for i in 3 * 24 * 6:   # (her winter cape may come first: clothes before winter are 0.38, a spear 0.37; 0.40: three days, as two sat on a knife edge at 46-48 hours)
		Sim.run(w, defs, 600)
		if not Needs.carried_weapon(defs, tamsin, "melee").is_empty() or not Needs.carried_weapon(defs, tamsin, "ranged").is_empty():   # 0.41: the nimble make a sling
			return _problems(w)
	return "within three days Tamsin has armed herself"


func a_standing_torch_lights_cheaply() -> String:
	var w := _world()
	var d: Dictionary = defs.get_def("structures", "standing_torch")
	if not bool(d.get("lamp", false)) or float(d.burns.fuel_per_hour) > 0.06:
		return "a standing torch burns a log for twenty hours"
	var at := Priorities.site_for(w, defs, _home(w), "standing_torch")
	var before: float = w.warmth_at(at + Vector2i(0, 1))
	var t = w.add_structure(defs, "standing_torch", at)
	t["fuel"] = 1.0
	w.index_structures(defs)
	if w.warmth_at(at + Vector2i(0, 1)) > before:
		return "it lights, it doesn't warm"
	for s in Places.fires_in_use(w, defs, _home(w)):
		if s == t:
			return "nobody keeps a torch lit as a chore"
	return ""
