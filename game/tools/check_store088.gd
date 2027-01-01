extends SceneTree
## 0.88 (playtest: "If I'm standing on the storehouse but adjacent to the hut, and I hit pack, I get
## the hut store. I should get the storehouse store"): Commands.store_near gives the store you stand
## on before one beside you; standing beside two and on neither, the first in the world's order.
## 1.6: what is paid to a village, sent back from a plan, or given it goes into a store that takes it, or
## a pile beside one, never into whatever store is first (nothing_goes_where_it_isnt_taken).
## tests/test_store088.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["the_store_underfoot_comes_first", "nothing_goes_where_it_isnt_taken"]:
		if only.size() > 0 and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func the_store_underfoot_comes_first() -> String:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	var hut = null
	for s in w.structures:
		if String(s.type) == "hut" and s.has("storage"):
			hut = s
			break
	if hut == null:
		return "no hut with a store in a fresh world"
	var hfp: Array = defs.get_def("structures", "hut").footprint
	var at := Vector2i(int(hut.pos[0]) + int(hfp[0]), int(hut.pos[1]))   # just east of the hut, touching it
	var house: Dictionary = w.add_structure(defs, "storehouse", at)
	if not house.has("storage"):
		return "a storehouse has no store"
	var got = Commands.store_near(w, defs, at)
	if got == null or int(got.id) != int(house.id):
		return "on the storehouse beside the hut, got %s" % (String(got.type) if got != null else "nothing")
	var inside := Vector2i(int(hut.pos[0]), int(hut.pos[1]))
	got = Commands.store_near(w, defs, inside)
	if got == null or int(got.id) != int(hut.id):
		return "in the hut, got %s" % (String(got.type) if got != null else "nothing")
	var sfp: Array = defs.get_def("structures", "storehouse").footprint
	var above := at + Vector2i(0, -1)   # beside both, on neither (if no other store is there)
	if not Rect2i(int(hut.pos[0]), int(hut.pos[1]), int(hfp[0]), int(hfp[1])).has_point(above) and sfp.size() == 2:
		got = Commands.store_near(w, defs, above)
		if got == null or int(got.id) != int(hut.id):
			return "beside both, the first in the world's order should win: got %s" % (String(got.type) if got != null else "nothing")
	return ""


## A village whose only stores left are an armoury and a forge (its huts gone): coin paid to it, a dropped
## plan's thatch, and a protector's due go on a pile beside them, all of it, and the world holds together.
func nothing_goes_where_it_isnt_taken() -> String:
	var Places = load("res://sim/systems/places.gd")
	var Inventory = load("res://sim/systems/inventory.gd")
	var Supply = load("res://sim/systems/supply.gd")
	var Pacts = load("res://sim/systems/pacts.gd")
	var Far = load("res://sim/systems/far.gd")
	var Invariants = load("res://sim/systems/invariants.gd")
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	var pid := "brackenford"
	var home: Rect2i = Places.area(w, pid)
	for s in Places.stores(w, defs, home).duplicate():
		for st in s.storage:
			w.ledger_change(String(st.item), -int(st.qty))
		w.structures.erase(s)
	w.index_structures(defs)
	var kept := []
	for kind in ["armoury", "forge"]:
		for y in range(home.position.y, home.end.y):
			var put := false
			for x in range(home.position.x, home.end.x):
				if w.structure_at(Vector2i(x, y)) == null and w.structure_at(Vector2i(x + 2, y + 2)) == null and w.map.walkable(Vector2i(x, y)):
					kept.append(w.add_structure(defs, kind, Vector2i(x, y)))
					put = true
					break
			if put:
				break
	w.index_structures(defs)
	home = Places.area(w, pid)
	var coin: String = Far._coin(defs)
	var first = Places.stores(w, defs, home)[0]
	Inventory.add(Far._into(w, defs, null, home, first, coin).storage, coin, 7)
	w.ledger_change(coin, 7)
	var pl := {"id": w.new_id(), "type": "hut", "pos": [home.position.x, home.position.y], "delivered": {"thatch": 5}, "home": pid}
	w.plans.append(pl)
	w.ledger_change("thatch", 5)
	Supply.drop(w, defs, pl, pid)
	var sent := []
	Inventory.add(sent, "thatch", 3)
	Pacts._into_stores(w, defs, pid, "thatch", Inventory.take(sent, "thatch", 3))
	w.ledger_change("thatch", 3)
	var lying := {}
	for s in w.structures:
		if s.has("storage") and Commands.is_loose(defs, s):
			for st in s.storage:
				lying[String(st.item)] = int(lying.get(String(st.item), 0)) + int(st.qty)
	for k in kept:
		for st in k.storage:
			if not Places.accepts(defs, k, String(st.item)):
				return "the %s was given %s" % [k.type, st.item]
	if int(lying.get(coin, 0)) < 7 or int(lying.get("thatch", 0)) < 8:
		return "seven coins and eight thatch should lie by the stores: %s" % lying
	var bad: Array = Array(Invariants.check(w, defs)).filter(func(b): return "take" in String(b))
	return "" if bad.is_empty() else "%s" % [bad]
