extends SceneTree
## 1.5 (cascading_trade; the designer: "If I walk up the road and sell the next village more iron tools they
## need, they should be trading their surplus to the next village for what they DO need, and so on. Does that
## happen today?"): a made world where the village nearest the player's is handed --n of --items, then --days
## skipped; every 15 days how many of each stand in each village, by how far it is from the first.
##   godot-4.8 --headless --path game --script res://tools/census_cascade150.gd -- --seed 5 --n 12 --days 90 [--none]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Args := preload("res://tools/args.gd")


func _count(w: World, pid: String, item: String) -> int:
	var n := 0
	for st in Places.stores(w, w._defs, Places.area(w, pid)):
		n += Inventory.count(st.storage, item)
	for e in Places.members(w, pid):
		n += Inventory.count(e.inventory, item)
	return n


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	var w := World.new()
	w.found(defs, int(args.get("seed", "5")), "2026-12-24T00:00:00Z", true, {"map": "made"})
	w._defs = defs
	Skip.begin(w, defs)
	Chronicle.day(w, defs)
	var home := Places.home_id(w, w.pc_entity())
	var at := Vector2(Places.area(w, home).get_center())
	var ps := []
	for p in w.map.places:
		var pid := String(p.id)
		if pid != home and Places.members(w, pid).size() >= 2:
			ps.append(pid)
	var mid := func(pid): return Vector2(Places.area(w, pid).get_center())
	ps.sort_custom(func(a, b): return mid.call(a).distance_to(at) < mid.call(b).distance_to(at))
	var first := String(ps[0])
	ps.sort_custom(func(a, b): return mid.call(a).distance_to(mid.call(first)) < mid.call(b).distance_to(mid.call(first)))
	var items: Array = Array(String(args.get("items", "axe,pickaxe,hoe,sickle")).split(",")).filter(func(i): return defs.has("items", i))
	var st = Places.fullest_store(w, defs, Places.area(w, first))
	if not args.has("none"):
		for it in items:
			Inventory.add(st.storage, it, int(args.get("n", "12")))
			w.ledger_change(it, int(args.get("n", "12")))
	var mark := w.events.size()
	var moved := {}
	var rounds := 0
	for d in int(args.get("days", "90")) + 1:
		if d % 15 == 0:
			var bits := []
			for pid in ps:
				bits.append("%s(%d) %s" % [pid, int(mid.call(pid).distance_to(mid.call(first))), "/".join(items.map(func(i): return str(_count(w, pid, i))))])
			print("DAY %d %s: %s" % [d, items, "; ".join(bits)])
		var last: int = w.events_purged + w.events.size()
		Chronicle.day(w, defs)
		for ev in w.events.slice(maxi(0, last - w.events_purged)):
			if String(ev.kind) == "round_dealt":
				rounds += 1
				for side in ["sold", "paid", "bought", "got"]:
					var stuff = ev.data.get(side, {})
					for it in (stuff if stuff is Dictionary else {}):
						if String(it) in items:
							var k := "%s %s %s->%s" % [it, side, ev.data.from, ev.data.to]
							moved[k] = int(moved.get(k, 0)) + int(stuff[it])
	print("MOVED %s\nrounds %d, alive %d" % [moved, rounds, w.living_people().size()])
	quit(0)
