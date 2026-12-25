extends SceneTree
## 0.96 (systems/strays.gd): a fed stray stays about where it was fed, raids a store for meat when
## hungry, and is seen off by anyone near. tests/test_strays096.py runs it.
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Strays := preload("res://sim/systems/strays.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	defs.load_dir("res://data")
	var failed := 0
	for name in ["a_fed_stray_stays_about", "unfed_it_wanders_off_in_days", "hungry_it_raids_a_store", "someone_near_sees_it_off"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _setup() -> Array:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	var pc := w.pc_entity()
	var spot: Vector2i = pc.pos + Vector2i(2, 0)
	while not w.map.walkable(spot):
		spot += Vector2i(0, 1)
	var dog = Animals.spawn_at(w, defs, "dog", spot)
	Inventory.add(pc.inventory, "dried_meat", 4)
	w.ledger_change("dried_meat", 4)
	if Commands.apply(w, defs, {"type": "toss_food", "target": dog.id}) != "":
		return []
	return [w, pc, dog]


func a_fed_stray_stays_about() -> String:
	var r := _setup()
	if r.is_empty():
		return "couldn't feed it"
	var w: World = r[0]
	var dog = r[2]
	if not dog.persistent or not dog.ai.has("patch"):
		return "fed, it should keep about (persistent, a patch)"
	r[1].pos = r[1].pos + Vector2i(0, 120) if w.map.walkable(r[1].pos + Vector2i(0, 120)) else r[1].pos
	Animals.purge(w, defs)
	if not w.entities.has(dog.id):
		return "it was gone once the player walked off"
	return ""


func unfed_it_wanders_off_in_days() -> String:
	var r := _setup()
	if r.is_empty():
		return "couldn't feed it"
	var w: World = r[0]
	var dog = r[2]
	for d in 10:
		w.time += Clock.DAY
		Companion.day(w, defs)
	if dog.persistent or dog.ai.has("fed_by"):
		return "unfed for ten days, it should have gone back to wandering"
	return ""


## The store at home nearest the dog, stocked with meat; everyone moved well away.
func _raid_setup(r: Array, watcher: bool) -> Array:
	var w: World = r[0]
	var pc = r[1]
	var dog = r[2]
	var home := Places.home_id(w, pc)
	var best = null
	for s in Places.stores(w, defs, Places.area(w, home)):
		if best == null or Animals.Combat.dist(Vector2i(int(s.pos[0]), int(s.pos[1])), dog.pos) < Animals.Combat.dist(Vector2i(int(best.pos[0]), int(best.pos[1])), dog.pos):
			best = s
	if best == null:
		return []
	for item in Strays.FOODS:   # (only the meat put there counts)
		var n := Inventory.count(best.storage, item)
		if n > 0:
			Inventory.take(best.storage, item, n)
			w.ledger_change(item, -n)
	Inventory.add(best.storage, "raw_meat", 3)
	w.ledger_change("raw_meat", 3)
	var far: Vector2i = dog.pos + Vector2i(18, 0)
	while not w.map.walkable(far):
		far += Vector2i(1, 0)
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.pos != null:
			o.pos = far
			o.action = null
	if watcher:
		pc.pos = Places.beside(w, defs, best, best_pos(best))
	dog.needs["food"] = 20.0
	return [w, best]


func best_pos(s) -> Vector2i:
	return Vector2i(int(s.pos[0]), int(s.pos[1]))


func _run(w, dog, minutes: int) -> void:
	for i in minutes:
		w.time += 60
		Animals.ai_tick(w, defs, dog)
		Animals.catch_up(w)


func hungry_it_raids_a_store() -> String:
	var r := _setup()
	if r.is_empty():
		return "couldn't feed it"
	var dog = r[2]
	var q := _raid_setup(r, false)
	if q.is_empty():
		return "no store at home"
	var w: World = q[0]
	_run(w, dog, 120)
	if Inventory.count(q[1].storage, "raw_meat") != 2:
		return "it should have taken one meat (left %d)" % Inventory.count(q[1].storage, "raw_meat")
	if float(dog.needs.food) < 90.0:
		return "the theft should have fed it"
	for note in Invariants.check(w, defs):
		if note.contains("raw_meat") or note.contains("ledger"):
			return "invariants: " + note
	return ""


func someone_near_sees_it_off() -> String:
	var r := _setup()
	if r.is_empty():
		return "couldn't feed it"
	var dog = r[2]
	var q := _raid_setup(r, true)
	if q.is_empty():
		return "no store at home"
	var w: World = q[0]
	_run(w, dog, 120)
	if Inventory.count(q[1].storage, "raw_meat") != 3:
		return "with someone beside the store it should take nothing"
	return ""
