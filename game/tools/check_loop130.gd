extends SceneTree
## 1.3 (fetch_best; playtest: "a bit of a loop of taking a spear out/putting it away/decision
## paralysis"): gear fetched to use is the finest at home, whichever store it is in, in every tier,
## and nobody takes out a thing only to put it back.
## - The phone's world: Ottrek took an axe 42 times and put one back 40. `Arms.want` weighed the
##   fine axe, the fetch took the plainest, no better than their own, and it went back.
## - Four villagers did it with a net: wanted as a fisher's aid (Arms._tool_take), put back as the
##   household's (Tools.spares). The net is fetched when they fish (Tools.fetch).
## Small built scenarios on a fresh world. tests/test_loop130.py runs it.
##   godot --headless --path game --script res://tools/check_loop130.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const TripKit := preload("res://sim/systems/trip_kit.gd")
const AI := preload("res://sim/systems/ai.gd")
const Args := preload("res://tools/args.gd")

const HOME := "homestead"
const UTC := "2026-12-28T00:00:00Z"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["beside_you_the_finest_axe_is_taken_and_kept", "away_the_finest_axe_is_taken_and_kept",
			"in_the_day_step_the_finest_axe_is_taken_and_kept", "on_a_trip_the_finest_is_packed",
			"the_finer_of_two_same_tools_is_fetched", "a_net_stays_in_the_store_till_they_fish", "the_chore_names_no_weapons",
			"materials_still_go_plainest_first"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _add(w: World, stacks: Array, item: String, q := 0) -> void:
	Inventory.add(stacks, item, 1, 0.0, q)
	w.ledger_change(item, 1)


func _is_gear(it: String) -> bool:
	var d: Dictionary = defs.get_def("items", it)
	return d.has("weapon") or int(d.get("block", 0)) > 0 or int(d.get("armour", 0)) > 0 or "tool" in d.get("tags", [])


func _strip(w: World, stacks: Array) -> void:
	for st in stacks.duplicate():
		if _is_gear(String(st.item)):
			var got := Inventory.take(stacks, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(got.qty))


## Someone at home with a plain axe in hand, all other gear out of the home; two stores there, a
## plain axe in the first they look in and a fine one in the other. {w, e, near, far} or {why}.
func _home() -> Dictionary:
	var w := World.new()
	w.found(defs, 7, UTC)
	w._defs = defs
	w.time = 10 * Clock.HOUR
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40
	var home := Places.area(w, HOME)
	var e = null
	for o in Places.members(w, HOME):
		_strip(w, o.inventory)
		if o.id != w.pc and e == null:
			e = o
	var first = Places.store(w, defs, e, home)
	if first == null:
		return {"why": "the homestead has a store"}
	var other = null
	for s in Places.stores(w, defs, home):
		_strip(w, s.storage)
		if int(s.id) != int(first.id) and other == null:
			other = s
	if other == null:
		other = _build(w, home, "storehouse")
	if other == null:
		return {"why": "room for a second store"}
	if not Places.stores(w, defs, home).any(func(s): return int(s.id) == int(other.id)):
		return {"why": "the second store is one of the household's"}
	e.stance = {"intent": "aggressive", "method": "melee"}
	e.attributes["strength"] = 14
	e.skills["melee"] = 5.0
	_add(w, e.inventory, "axe")
	_add(w, first.storage, "axe")
	_add(w, other.storage, "axe", 2)
	return {"w": w, "e": e, "home": home, "first": first, "other": other}


func _build(w: World, home: Rect2i, type: String):
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(home.position.y, home.end.y - int(fp[1])):
		for x in range(home.position.x, home.end.x - int(fp[0])):
			var ok := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := Vector2i(x + dx, y + dy)
					ok = ok and w.map.walkable(p) and w.structure_at(p) == null
			if ok:
				var s = w.add_structure(defs, type, Vector2i(x, y))
				w.index_structures(defs)
				return s
	return null


func _stock(v: Dictionary) -> Array:
	return Places.stock_from(v.w, defs, v.home, v.first)


## What is wrong with how it ended, "" when they carry the fine axe and want no other.
func _settled(v: Dictionary) -> String:
	if Inventory.count_grade(v.e.inventory, "axe", 2) != 1:
		return "carries %s, not the fine axe" % [v.e.inventory.filter(func(s): return s.item == "axe")]
	for sp in Arms.spare(defs, v.e):   # what they would put away, put away: the plainest first
		Inventory.move(v.e.inventory, v.first.storage, String(sp[0]), int(sp[1]))
	if Inventory.count_grade(v.e.inventory, "axe", 2) != 1:
		return "the fine axe went back to the store"
	var again: Dictionary = Arms.want(defs, v.e, _stock(v))
	return "" if String(again.get("item", "")) != "axe" else "still wants an axe: %s" % [again]


func beside_you_the_finest_axe_is_taken_and_kept() -> String:
	var v := _home()
	if v.has("why"):
		return v.why
	if String(Arms.want(defs, v.e, _stock(v)).get("item", "")) != "axe":
		return "the scene: they want the fine axe (%s)" % [Arms.want(defs, v.e, _stock(v))]
	for i in 4:   # (they walk to the store it is in, then take it)
		AI._arm(v.w, defs, v.e)
		if Inventory.count(v.e.inventory, "axe") > 1:
			break
		if v.e.action == null or String(v.e.action.get("type", "")) != "walk":
			return "they set off for a store (%s)" % [v.e.action]
		var to = v.e.action.path[v.e.action.path.size() - 1]
		v.e.pos = Vector2i(int(to[0]), int(to[1]))
		v.e.action = null
	return _settled(v)


func away_the_finest_axe_is_taken_and_kept() -> String:
	var v := _home()
	if v.has("why"):
		return v.why
	Tiers._arm_hour(v.w, defs, v.e, v.home)
	return _settled(v)


func in_the_day_step_the_finest_axe_is_taken_and_kept() -> String:
	var v := _home()
	if v.has("why"):
		return v.why
	Arms.take_from(v.w, defs, v.e, v.first)
	return _settled(v)


func on_a_trip_the_finest_is_packed() -> String:
	var v := _home()
	if v.has("why"):
		return v.why
	TripKit._take(v.w, defs, v.e, v.home, "axe", 1, {})
	return _settled(v)


func the_finer_of_two_same_tools_is_fetched() -> String:
	var v := _home()
	if v.has("why"):
		return v.why
	_add(v.w, v.first.storage, "net")
	_add(v.w, v.other.storage, "net", 2)
	if not Tools.fetch(v.w, defs, v.e, defs.get_def("processes", "catch_fish")):
		return "a net is fetched to fish with"
	return "" if Inventory.count_grade(v.e.inventory, "net", 2) == 1 else "took the plain net"


func the_chore_names_no_weapons() -> String:   # 1.3.2 (arming_words): it named a spear, a sling, and a shield whatever they were after
	var t := String(load("res://sim/systems/chore_list.gd").WANTS.arms[0])
	return "" if t == "Arming before the wolves" else t


func a_net_stays_in_the_store_till_they_fish() -> String:
	var v := _home()
	if v.has("why"):
		return v.why
	v.e.skills["hunting"] = 19.0
	v.e.skills["foraging"] = 15.0
	_add(v.w, v.other.storage, "net")
	var stock := [{"item": "net", "qty": 1, "spoil": 0.0}]
	if String(Arms.want(defs, v.e, stock).get("item", "")) == "net":
		return "wants to carry a net that would go straight back"
	if not Tools.fetch(v.w, defs, v.e, defs.get_def("processes", "catch_fish")):
		return "fetches it when they fish"
	return "" if Inventory.count(v.e.inventory, "net") == 1 else "fishes with the net in hand"


## A craft's inputs are fetched as before: the plain one, never the fine.
func materials_still_go_plainest_first() -> String:
	var v := _home()
	if v.has("why"):
		return v.why
	_add(v.w, v.first.storage, "axe", 2)
	v.e.pos = AI._beside(v.w, defs, v.first, v.e.pos)
	AI._fetch(v.w, defs, v.e, v.first, "axe", 1)
	return "" if Inventory.count_grade(v.e.inventory, "axe", 0) == 2 else "a fetch with no grade asked took a finer one"
