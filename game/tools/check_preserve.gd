extends SceneTree
## Laying food by (0.28, systems/preserve.gd): the drying recipes from the data, a villager's
## job, the abstract rounds, the live AI at the rack, the racks the map gives.
## tests/test_preserve.py runs it.
##   godot --headless --path game --script res://tools/check_preserve.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_recipes_are_the_datas", "a_job_needs_a_rack_and_something_to_dry", "rounds_dried_store_to_store",
			"someone_at_home_dries_the_fish", "the_day_step_dries_too", "an_old_world_gains_the_racks_once"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## A world with a drying rack at the homestead; [world, hale, home area, store, rack].
func _home_with_rack() -> Array:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	# 0.35: nothing dries in spring (too wet): these worlds start on the first day of summer.
	w.time = int(defs.config.calendar.season_days) * 86400 + 6 * 3600
	w.weather = {"day": int(w.time / 86400), "offset": 0.0}
	var hale = _who(w, "Hale")
	var home := Places.home_area(w, hale)
	var store = Places.store(w, defs, hale, home)
	var rack = null
	for y in range(home.position.y, home.end.y - 1):
		for x in range(home.position.x, home.end.x - 2):
			if rack == null and Building.placement_problem(w, defs, "drying_rack", Vector2i(x, y)) == "" and absi(x - int(store.pos[0])) > 4:
				rack = w.add_structure(defs, "drying_rack", Vector2i(x, y))
	return [w, hale, home, store, rack]


func _stock(w: World, store, item: String, qty: int) -> void:
	Inventory.add(store.storage, item, qty)
	w.ledger_change(item, qty)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func the_recipes_are_the_datas() -> String:
	var got := Preserve.recipes(defs).map(func(r): return r.pid)
	for want in ["dry_fish", "dry_meat", "dry_berries", "dry_mushrooms"]:
		if not want in got:
			return "%s should be a drying recipe: %s" % [want, got]
	for r in Preserve.recipes(defs):
		var a: float = float(defs.get_def("items", r.item).get("spoilage", {}).get("fresh_for_hours", 1e9))
		var b: float = float(defs.get_def("items", r.out).get("spoilage", {}).get("fresh_for_hours", 1e9))
		if b <= a:
			return "%s doesn't make it keep" % r.pid
	return ""


func a_job_needs_a_rack_and_something_to_dry() -> String:
	var t := _home_with_rack()
	var w: World = t[0]
	if not Preserve.job(w, defs, t[1], t[2], t[3]).is_empty():
		for st in t[3].storage:
			if Preserve.recipes(defs).any(func(r): return r.item == st.item and int(st.qty) >= int(r.qty)):
				return ""  # (the starting store already holds something to dry: that's a job)
		return "with nothing perishable there's no job"
	_stock(w, t[3], "raw_fish", 9)
	var j := Preserve.job(w, defs, t[1], t[2], t[3])
	if String(j.get("pid", "")) != "dry_fish" or int(j.get("rounds", 0)) != 2:
		return "nine fish are two rounds of drying: %s" % [j]
	var summer: int = w.time
	w.time = 2 * 86400   # 0.35: spring: too wet to dry anything, for anyone
	if not Preserve.job(w, defs, t[1], t[2], t[3]).is_empty():
		return "nobody dries food in spring: %s" % [Preserve.job(w, defs, t[1], t[2], t[3])]
	w.time = summer
	w.structures.erase(t[4])
	w.index_structures(defs)
	return "" if Preserve.job(w, defs, t[1], t[2], t[3]).is_empty() else "without a rack there's no drying"


func rounds_dried_store_to_store() -> String:
	var t := _home_with_rack()
	var w: World = t[0]
	var store = t[3]
	_stock(w, store, "raw_fish", 12)
	var j := Preserve.job(w, defs, t[1], t[2], store)
	if String(j.get("pid", "")) != "dry_fish":
		return "the fish should be the job: %s" % [j]
	var done := Preserve.dry(w, defs, t[1], store, j, 2)
	if done != 2 or Inventory.count(store.storage, "raw_fish") != 4:
		return "two rounds should take eight fish: did %d, %d left" % [done, Inventory.count(store.storage, "raw_fish")]
	var dried: int = Inventory.count(store.storage, "dried_fish") + Inventory.count(t[1].inventory, "dried_fish")
	if dried < 6:
		return "and make about eight dried (by skill): %d" % dried
	return _problems(w)


func someone_at_home_dries_the_fish() -> String:
	var t := _home_with_rack()
	var w: World = t[0]
	var store = t[3]
	for st in store.storage.duplicate():   # nothing else to do with their day: a full larder otherwise
		if Preserve.recipes(defs).any(func(r): return r.item == st.item):
			w.ledger_change(st.item, -Inventory.take(store.storage, st.item, 9999).qty)
	_stock(w, store, "dried_berries", 400)
	_stock(w, store, "firewood", 60)
	_stock(w, store, "raw_fish", 8)
	var pc = w.pc_entity()
	w.time = (w.time / Clock.DAY) * Clock.DAY + 9 * Clock.HOUR
	for h in 10:
		Sim.run(w, defs, Clock.HOUR)
		for id in w.entity_ids():
			var e = w.entities[id]
			if e.kind == "person" and Places.home_id(w, e) == "homestead":
				for n in defs.ids("needs"):
					e.needs[n] = 100.0
		if Inventory.count(store.storage, "raw_fish") < 8 and _dried(w, store) > 0:
			break
	if _dried(w, store) == 0:
		return "someone at the homestead should have dried the fish (raw left %d; Hale %s, Tamsin %s)" % [Inventory.count(store.storage, "raw_fish"),
				t[1].ai.get("goal", ""), _who(w, "Tamsin").ai.get("goal", "")]
	if w.events.filter(func(ev): return ev.kind == "made" and String(ev.data.get("process", "")) == "dry_fish").is_empty():
		return "the drying should be in the record"
	pc.pos = pc.pos
	return _problems(w)


func _dried(w: World, store) -> int:
	var n: int = Inventory.count(store.storage, "dried_fish")
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person":
			n += Inventory.count(e.inventory, "dried_fish")
	return n


func the_day_step_dries_too() -> String:
	var t := _home_with_rack()
	var w: World = t[0]
	var store = t[3]
	_stock(w, store, "raw_fish", 12)
	_stock(w, store, "dried_berries", 600)
	_stock(w, store, "firewood", 300)   # (or the day goes on firewood)
	w.skipping = true
	Chronicle.run_days(w, defs, 1)
	if Inventory.count(store.storage, "dried_fish") == 0:
		return "a day in the day step should dry fish at a home with a rack (raw left %d)" % Inventory.count(store.storage, "raw_fish")
	return _problems(w)


func an_old_world_gains_the_racks_once() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v9_combat.json"), defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	var by_place := {}
	for s in w.structures:
		if s.type == "drying_rack":
			var pl := String(w.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("id", ""))
			by_place[pl] = int(by_place.get(pl, 0)) + 1
	if int(by_place.get("brackenford", 0)) != 1 or int(by_place.get("hermitage", 0)) != 1:
		return "Brackenford and the hermitage should each gain a rack: %s" % [by_place]
	var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r2.world == null:
		return str(r2.error)
	if r2.world.structures.filter(func(s): return s.type == "drying_rack").size() != w.structures.filter(func(s): return s.type == "drying_rack").size():
		return "and no more on the next load"
	return _problems(w)
