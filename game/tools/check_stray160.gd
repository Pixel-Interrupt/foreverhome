extends SceneTree
## 1.6 (stray_at_home; systems/companion.gd): a stray is taken in by whoever of the village is shortest of company and has
## no pet, in the player's own village too once the player has let it go a day unfed; nobody well off for company
## takes one in; and it does the one who takes it in some good.
##   godot --headless --path game --script res://tools/check_stray160.gd [-- --only NAME]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Companion := preload("res://sim/systems/companion.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	defs.load_dir("res://data")
	var names := ["the_loneliest_at_home_takes_it_in", "the_player_has_the_first_go", "left_unfed_it_is_anybodys", "nobody_who_wants_for_nothing"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += int(msg != "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The player's village with food in store, everyone content but one, and a stray by its border: [world, the lonely one, the dog].
func _home() -> Array:
	var w := World.new()
	w.found(defs, 7, "2026-12-31T00:00:00Z", true)
	w._defs = defs
	w.time = 3 * Clock.DAY + 1
	var home: String = Places.home_id(w, w.pc_entity())
	var area := Places.area(w, home)
	for s in Places.stores(w, defs, area):
		Inventory.add(s.storage, "raw_meat", 40)
		Inventory.add(s.storage, "cheese", 60)
		w.ledger_change("raw_meat", 40)
		w.ledger_change("cheese", 60)
	var lonely = null
	for o in Places.members(w, home):
		if o.id == w.pc:
			continue
		o.needs["belonging"] = 98.0
		if lonely == null:
			lonely = o
	lonely.needs["belonging"] = 30.0
	var at := Vector2i(area.end.x + 3, area.get_center().y)
	while not w.map.walkable(at):
		at += Vector2i(0, 1)
	var dog = Animals.spawn_at(w, defs, "dog", at)
	return [w, lonely, dog]


func _days(w, n: int) -> void:
	for i in n:
		w.time += Clock.DAY
		Companion.day(w, defs)


func the_loneliest_at_home_takes_it_in() -> String:
	var g := _home()
	var w = g[0]
	var n := 0
	while Companion.keeper(w, g[2]) == null and n < 20:
		_days(w, 1)
		n += 1
	var k = Companion.keeper(w, g[2])
	if k != g[1]:
		return "after %d days it follows %s, not %s who is lonely" % [n, "nobody" if k == null else k.name, g[1].name]
	print("   %s, lonely, has a dog in %d days" % [k.name, n])
	return ""


func the_player_has_the_first_go() -> String:
	var g := _home()
	var w = g[0]
	w.time += 6 * Clock.HOUR
	Companion.day(w, defs)
	if g[2].ai.has("fed_by"):
		return "fed before the player had a chance"
	var pc = w.pc_entity()
	for i in 3:
		Companion.eat(w, defs, pc, g[2], "raw_meat")
		_days(w, 1)
		if int(g[2].ai.get("fed_by", -1)) != pc.id:
			return "taken from under the player's nose"
	return ""


func left_unfed_it_is_anybodys() -> String:
	var g := _home()
	var w = g[0]
	Companion.eat(w, defs, w.pc_entity(), g[2], "raw_meat")
	_days(w, 3)
	return "" if int(g[2].ai.get("fed_by", -1)) == g[1].id else "three days unfed, nobody else feeds it"


func nobody_who_wants_for_nothing() -> String:
	var g := _home()
	g[1].needs["belonging"] = 98.0
	_days(g[0], 3)
	return "" if not g[2].ai.has("fed_by") else "somebody with company enough feeds a stray"
