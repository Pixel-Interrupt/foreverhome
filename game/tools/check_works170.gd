extends SceneTree
## 1.7: shields come plain, good, and fine (fine_shields), and a quarry works does good where it should: a made
## world's stands at stone (made_quarry_on_stone), one beside a pit is as good as one on stone (pit_by_quarry), and
## one in a village's influence counts for it (quarry_in_influence). tests/test_works170.py runs it.
##   godot --headless --path game --script res://tools/check_works170.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Building := preload("res://sim/systems/building.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Places := preload("res://sim/systems/places.gd")
const Children := preload("res://sim/systems/children.gd")

const CHECKS := ["whatever_blocks_is_graded", "a_better_one_protects_better", "they_take_up_a_finer_one", "an_old_shield_is_plain",
		"a_made_worlds_works_stands_at_stone", "beside_a_pit_is_as_good_as_on_it", "in_influence_it_counts"]

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var failed := 0
	for name in CHECKS:
		if args.has("--only") and not name in args:
			continue
		var t0 := Time.get_ticks_msec()
		var got = call(name)
		var msg: String = got if got is String else "it stopped part way"   # (a script error returns nothing)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> Variant:
	return Walk.world(defs, "fresh")


func _shields() -> Array:
	return defs.ids("items").filter(func(i): return int(defs.get_def("items", String(i)).get("block", 0)) > 0)


func _folk(w, pid: String) -> Array:
	return Places.members(w, pid).filter(func(m): return m.kind == "person" and m.alive and m.id != w.pc and not Children.is_child(m))


## Every item with a `block`, and one thought up here (a steel one, "any future shields"), comes off a master's
## bench in all three grades.
func whatever_blocks_is_graded():
	var steel: Dictionary = defs.get_def("items", "shield").duplicate(true)
	steel["id"] = "steel_shield"
	steel["block"] = 3
	defs.by_kind["items"]["steel_shield"] = steel
	var w = _world()
	var e = w.pc_entity()
	e.skills["crafting"] = 60.0
	var seen := _shields()
	if not "steel_shield" in seen:
		seen.append("steel_shield")
	var bad := ""
	for item in seen:
		var made := []
		Quality.add_made(w, defs, e, {"kind": "craft", "skill": "crafting"}, made, String(item), 300)
		for q in 3:
			if not made.any(func(s): return int(s.get("q", 0)) == q):
				bad = "none of 300 %ss came out %s" % [item, Quality.WORDS[q] if q > 0 else "plain"]
	defs.by_kind["items"].erase("steel_shield")
	return bad if seen.size() >= 3 else "only %s block" % [seen]


## The same arms and blows, a plain shield and a better one: a fine one turns more of a blow, and every grade stops
## more shots.
func a_better_one_protects_better():
	var w = _world()
	var pc = w.pc_entity()
	pc.stance = {"intent": "defensive", "method": "melee"}
	for item in _shields():
		var armour := []
		var shots := []
		for q in 3:
			pc.inventory = []
			Inventory.add(pc.inventory, "spear", 1)
			Inventory.add(pc.inventory, String(item), 1, 0.0, q)
			armour.append(Combat.armour_of(defs, pc))
			shots.append(Combat.shot_block_of(w, defs, pc, {"kind": "ranged"}))
		if not (armour[2] > armour[0] and armour[1] >= armour[0]):
			return "%s: armour %s by grade" % [item, armour]
		if not (shots[2] > shots[1] and shots[1] > shots[0] and shots[0] > 0.0):
			return "%s: shots stopped %s by grade" % [item, shots]
		print("  %s: armour %s, shots stopped %s" % [item, armour, shots])
	return ""


## Somebody armed in each village, a plain shield on their arm and a fine one in a store at home: three days on, those
## still fighting with a hand free for one carry the fine one, and only it; nobody tells them to.
func they_take_up_a_finer_one():
	var w = _world()
	var had := []
	for pid in w.place_ids:
		var store = null
		for s in Places.in_area(w, Places.area(w, String(pid))):
			if Places.is_store(defs, s):
				store = s
				break
		var folk := _folk(w, String(pid)).filter(func(m): return not Arms.ranged_minded(m))
		if store == null or folk.is_empty():
			continue
		var who = folk[0]
		for st in who.inventory.duplicate():
			var d: Dictionary = defs.get_def("items", st.item)
			if d.has("weapon") or int(d.get("block", 0)) > 0:
				w.ledger_change(String(st.item), -int(st.qty))
				who.inventory.erase(st)
		for item in ["iron_spear", "shield"]:
			Inventory.add(who.inventory, item, 1)
			w.ledger_change(item, 1)
		Inventory.add(store.storage, "shield", 1, 0.0, 2)
		w.ledger_change("shield", 1)
		had.append(who)
	Sim.run(w, defs, 2 * Clock.DAY)
	var two := had.filter(func(m): return Inventory.count(m.inventory, "shield") > 1)
	Sim.run(w, defs, Clock.DAY)
	var finer := 0
	var plain := 0
	for who in had:
		var sh: Dictionary = Arms.shield(defs, who)
		if sh.is_empty() or not who.alive:
			continue
		finer += 1 if int(sh.q) == 2 else 0
		plain += 0 if int(sh.q) == 2 else 1
		if who in two and Inventory.count(who.inventory, "shield") > 1:
			return "%s has carried two for a day: %s, spare %s, %s, tier %d, %s" % [who.name, who.inventory, Arms.spare(defs, who), who.stance, who.tier, who.ai.get("hand")]
	print("  of %d, %d carry the fine one and %d still the plain" % [had.size(), finer, plain])
	return "" if finer >= 1 and finer > plain else "%d took up the finer one, %d kept the plain" % [finer, plain]


func an_old_shield_is_plain():
	var w = _world()
	var pc = w.pc_entity()
	pc.inventory = [{"item": "shield", "qty": 1, "spoil": 0.0}, {"item": "tower_shield", "qty": 1, "spoil": 0.0, "q": 2}]
	var got: Dictionary = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "1.0.0"))), defs)
	if got.get("world") == null:
		return "it didn't load: %s" % [got.get("error", "")]
	var back: Array = got.world.pc_entity().inventory
	var plain = back.filter(func(s): return s.item == "shield")[0]
	if Inventory.grade(plain) != 0 or Arms.block_of(defs, "shield", Inventory.grade(plain)) != 1:
		return "an old shield loads as %s" % [plain]
	return "" if Inventory.grade(back.filter(func(s): return s.item == "tower_shield")[0]) == 2 else "a fine one lost its grade: %s" % [back]


## Ten made worlds: every quarry works one begins with gives what it should, on or beside stone.
func a_made_worlds_works_stands_at_stone():
	var n := 0
	var laid := 0
	for seed in [1, 2, 3, 5, 7, 11, 23, 42, 77, 101]:
		var w = World.new()
		w.found(defs, seed, "2026-11-19T00:00:00Z", true, {"map": "made"})
		for s in w.structures:
			if String(s.type) != "quarry":
				continue
			n += 1
			if not Buildings.works_ground(w, defs, s):
				return "seed %d: the works at %s touches no stone" % [seed, s.pos]
			var home := ""
			for pid in w.place_ids:
				if Places.area(w, String(pid)).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
					home = String(pid)
			var folk := _folk(w, home)
			if folk.is_empty():
				return "seed %d: nobody lives by the works at %s" % [seed, s.pos]
			if absf(Buildings.works_mult(w, defs, folk[0], defs.get_def("processes", "quarry_stone")) - 1.5) > 0.001:
				return "seed %d: its village gets nothing by it" % seed
			for d in [Vector2i(0, 2), Vector2i(1, 2)]:
				laid += 1 if w.map.walkable(Vector2i(int(s.pos[0]), int(s.pos[1])) + d) else 0
	print("  %d works, %d of %d front tiles open" % [n, laid, n * 2])
	return "" if n >= 5 and laid > 0 else "only %d works in ten worlds" % n


## A patch of open ground about 6 x 6 in the wilds near `near`, no stone within reach of it: its middle.
func _open(w, r: Rect2i) -> Vector2i:
	for y in range(r.position.y + 4, r.end.y - 5):
		for x in range(r.position.x + 4, r.end.x - 5):
			var ok := true
			for dy in range(-3, 5):
				for dx in range(-3, 5):
					var p := Vector2i(x + dx, y + dy)
					ok = ok and w.map.in_bounds(p) and w.map.terrain_at(p) in ["grass", "meadow"] and w.structure_at(p) == null and Building.plan_at(w, defs, p) == null
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func beside_a_pit_is_as_good_as_on_it():
	var w = _world()
	var pid := "brackenford"
	var at := _open(w, Places.area(w, pid).grow(12))
	if at.x < 0:
		return "no open ground"
	var s: Dictionary = w.add_structure(defs, "quarry", at)
	var who = _folk(w, pid)[0]
	who.tier = 1
	who.pos = at + Vector2i(0, 3)
	var qd: Dictionary = defs.get_def("processes", "quarry_stone")
	if Buildings.works_ground(w, defs, s) or Buildings.pit_head_by(w, defs, Rect2i(at, Vector2i.ONE)) != 1.0:
		return "it gives something on plain grass"
	w.map.set_terrain(at + Vector2i(3, 0), "spoil")
	if Buildings.works_ground(w, defs, s):
		return "a pit a tile away counts"
	w.map.set_terrain(at + Vector2i(2, 0), "spoil")
	if not Buildings.works_ground(w, defs, s):
		return "a pit beside it doesn't count"
	if absf(Buildings.works_mult(w, defs, who, qd) - 1.5) > 0.001:
		return "stone by it x%.2f" % Buildings.works_mult(w, defs, who, qd)
	if Buildings.pit_head_by(w, defs, Rect2i(at, Vector2i.ONE)) <= 1.0:
		return "digging by it is no quicker"
	# and it may be raised there
	var at2 := at + Vector2i(3, 1)
	w.map.set_terrain(at + Vector2i(2, 0), "grass")
	return "" if Building.placement_problem(w, defs, "quarry", at2) == "" else "beside a pit: " + Building.placement_problem(w, defs, "quarry", at2)


## Outside the village's own ground, with one tile in its influence: whoever of it works far from the works (out of
## sight of the player) gets its yield; with the influence short of it by a tile, nobody does.
func in_influence_it_counts():
	var w = _world()
	var pid := "brackenford"
	var area: Rect2i = Places.area(w, pid)
	var who = _folk(w, pid)[0]
	who.tier = 2
	var qd: Dictionary = defs.get_def("processes", "quarry_stone")
	w.structures = w.structures.filter(func(s): return String(s.type) != "quarry")
	w.index_structures(defs)
	var at := Vector2i(area.end.x + 14, area.get_center().y)   # (further than a village's ground grows round its buildings)
	for y in range(at.y - 1, at.y + 3):
		for x in range(at.x - 1, at.x + 3):
			w.map.set_terrain(Vector2i(x, y), "rock")
	w.add_structure(defs, "quarry", at)
	area = Places.area(w, pid)
	var out := at.x - area.end.x
	Culture._st(Culture._pe(w, pid))["r"] = out
	Culture.touch()
	if out < 3:
		return "its ground grew over it"
	if Buildings.works_mult(w, defs, who, qd) != 1.0:
		return "outside the influence it gives x%.2f" % Buildings.works_mult(w, defs, who, qd)
	Culture._st(Culture._pe(w, pid))["r"] = out + 1
	Culture.touch()
	if absf(Buildings.works_mult(w, defs, who, qd) - 1.5) > 0.001:
		return "a tile of it in the influence gives x%.2f" % Buildings.works_mult(w, defs, who, qd)
	return ""
