extends "res://tools/check_stone086.gd"
## 1.5 (rubble_runs_out, ruin_salvage, maul_weapon, hide_leather_hands_feet): rubble is picked over twice
## and is plain ground; a ruin gives up a third of its stone, to whoever wants stone and nobody else; the
## day step uses up the same ground; a village with none left digs; and boots and gloves of hide and
## leather. tests/test_stone150.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_stone150.gd [-- <name> ...]

const Stone := preload("res://sim/systems/stone.gd")
const Work := preload("res://sim/systems/work.gd")
const Wear := preload("res://sim/systems/wear.gd")
const Spoil := preload("res://sim/systems/spoil.gd")
const Codec := preload("res://sim/save/codec.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Tailoring := preload("res://sim/systems/tailoring.gd")
const CASES := ["rubble_is_picked_twice_then_plain_ground", "a_save_remembers_the_first_picking", "a_ruin_gives_a_third_of_its_stone",
		"a_ruin_is_picked_for_a_plan_near", "a_ruin_is_picked_for_a_plan_away", "no_want_and_the_ruin_stands", "not_a_living_villages_ruin",
		"clearing_gives_what_is_left", "the_day_step_uses_the_ground_up", "with_none_left_they_dig", "the_maul_is_a_weapon", "boots_and_gloves"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in CASES:
		if only.size() > 0 and not name in only:
			continue
		var msg = call(name)
		msg = msg if msg is String else "did not finish"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The village with no stone in its ground, its stores, or its plans.
func _bare() -> World:
	var w := _world()
	Chronicle._supply = {}   # (kept by the land: this one's stone is moved about by hand)
	Chronicle._felled = {}
	Stone._lists = {}
	Stone._left = {}
	_clear_stone(w, _home(w).get_center(), 90)
	_no_plans(w)
	_take_all(w, "stone")
	return w


## A fallen stone house (30 stone to build) `d` tiles from the village's middle, nobody's.
func _ruin(w: World, d := 24, was := "stone_house") -> Dictionary:
	var at := _block_at(w, _home(w).get_center(), d, "grass")
	if at.x < 0:
		return {}
	var s: Dictionary = w.add_structure(defs, "ruined_stone_house", at)
	s["was"] = was
	return s


func _again(w: World) -> World:
	return Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world


func rubble_is_picked_twice_then_plain_ground() -> String:
	var w := _bare()
	var pc := w.pc_entity()
	var p := _block_at(w, _home(w).get_center(), 16, "rubble", 1)
	pc.pos = p
	var got := []
	for i in 2:
		var c: Dictionary = Work.check(w, defs, pc, "pick_rubble")
		if c.why != "" or c.source != p:
			return "picking %d can be done, straight after the last (%s)" % [i + 1, c]
		var had := Inventory.count(pc.inventory, "stone")
		Work._complete(w, defs, pc, "pick_rubble", p)
		got.append(Inventory.count(pc.inventory, "stone") - had)
		if w.map.terrain_at(p) != ["rubble", "grass"][i]:
			return "after picking %d it is %s" % [i + 1, w.map.terrain_at(p)]
	if Work.check(w, defs, pc, "pick_rubble").why == "":
		return "and there is no third"
	if w.entities[w.homestead].ai.has("picked"):
		return "the count goes with the rubble"
	if Work.check(w, defs, pc, "dig_out_ground").why != "":
		return "plain ground, that can be dug: %s" % Work.check(w, defs, pc, "dig_out_ground").why
	print("  the two pickings gave %s stone" % [got])
	return _problems(w)


func a_save_remembers_the_first_picking() -> String:
	var w := _bare()
	var pc := w.pc_entity()
	var p := _block_at(w, _home(w).get_center(), 16, "rubble", 1)
	pc.pos = p
	Work.work_out(w, defs, p, "rubble")   # (as a quarried rock is kept)
	Work._complete(w, defs, pc, "pick_rubble", p)
	var b := _again(w)
	var d: Dictionary = defs.get_def("processes", "pick_rubble")
	if b.map.terrain_at(p) != "rubble" or Stone.uses_left(b, d, p) != 1:
		return "one picking left after a load: %s, %d" % [b.map.terrain_at(p), Stone.uses_left(b, d, p)]
	Work._complete(b, defs, b.pc_entity(), "pick_rubble", p)
	if b.map.terrain_at(p) != "grass" or _again(b).map.terrain_at(p) != "grass":
		return "then grass, and grass after a load"
	return _problems(b)


func a_ruin_gives_a_third_of_its_stone() -> String:
	var w := _bare()
	var s := _ruin(w)
	if s.is_empty():
		return "no room for a ruin"
	if Stone.in_ruin(defs, s) != 10:
		return "a stone house of 30 holds 10 (%d)" % Stone.in_ruin(defs, s)
	var pc := w.pc_entity()
	pc.pos = Vector2i(int(s.pos[0]) - 1, int(s.pos[1]) + 1)
	var n := 0
	while Work.check(w, defs, pc, "pick_rubble").why == "" and n < 20:
		Work._complete(w, defs, pc, "pick_rubble", Work.check(w, defs, pc, "pick_rubble").source)
		n += 1
		if n == 2:
			var b := _again(w)
			if Stone.left_in(defs, b.structure_at(Vector2i(int(s.pos[0]), int(s.pos[1])))) != Stone.left_in(defs, s):
				return "a save keeps what was taken"
	if n != 5 or Stone.left_in(defs, s) != 0 or w.structure_at(Vector2i(int(s.pos[0]), int(s.pos[1]))) == null:
		return "five rounds of two, and the ruin still stands (%d rounds, %d left)" % [n, Stone.left_in(defs, s)]
	return _problems(w)


## A cellar plan (15 stone) and a ruin of 13 the only stone about: days of it, the bubble or away.
func _picked_for_a_plan(near: bool, plan: bool, days := 3) -> Dictionary:
	var w := _bare()
	var s := _ruin(w, 24, "stone_storehouse")
	if s.is_empty():
		return {"error": "no room for a ruin"}
	if plan and _plan(w, "root_cellar").is_empty():
		return {"error": "no plan"}
	_pc_near(w, near)
	var step := 10 * Clock.MINUTE if near else Clock.HOUR
	for i in int(days * Clock.DAY / step):
		Sim.run(w, defs, step)
		var pc = w.pc_entity()
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		if Stone.left_in(defs, s) == 0:
			break
	return {"left": Stone.left_in(defs, s), "had": Stone.in_ruin(defs, s), "problems": _problems(w)}


func a_ruin_is_picked_for_a_plan_near() -> String:
	var r := _picked_for_a_plan(true, true)
	print("  %s" % r)
	return String(r.get("error", r.get("problems", ""))) if r.has("error") or int(r.left) == 0 else "the household short of stone picks the ruin over: %s" % r


func a_ruin_is_picked_for_a_plan_away() -> String:
	var r := _picked_for_a_plan(false, true)
	print("  %s" % r)
	return String(r.get("error", r.get("problems", ""))) if r.has("error") or int(r.left) == 0 else "and out of sight: %s" % r


func no_want_and_the_ruin_stands() -> String:
	for near in [true, false]:
		var r := _picked_for_a_plan(near, false, 2)
		if r.has("error") or int(r.left) != int(r.had):
			return "nobody touches it with nothing to build: %s" % r
	return ""


func not_a_living_villages_ruin() -> String:
	var w := _bare()
	var other := ""
	for p in w.map.places:
		if String(p.id) != HOME and Places.members(w, String(p.id)).size() > 2:
			other = String(p.id)
			break
	var a := Places.area(w, other)
	var s := {}
	for y in range(a.position.y, a.end.y - 3):
		for x in range(a.position.x, a.end.x - 3):
			var ok := s.is_empty()
			for q in 9:
				var t := Vector2i(x + q % 3, y + q / 3)
				ok = ok and w.map.walkable(t) and w.structure_at(t) == null
			if ok:
				s = w.add_structure(defs, "ruined_stone_house", Vector2i(x, y))
				s["was"] = "stone_house"
	if s.is_empty():
		return "no room at %s" % other
	if Stone.may_pick(w, defs, s, HOME) or not Stone.may_pick(w, defs, s, other):
		return "theirs to pick, not ours"
	s["burned"] = 1
	return "" if not Stone.may_pick(w, defs, s, other) else "and one that burned is theirs to raise again, not to pick over"


func clearing_gives_what_is_left() -> String:
	var w := _bare()
	var s := _ruin(w)
	s["salv"] = 4
	var pc := w.pc_entity()
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	pc.pos = at + Vector2i(-1, 1)
	var had := int(w.ledger.get("stone", 0)) if "ledger" in w else 0
	Wear._cleared(w, defs, pc, s)
	var n := 0
	for t in w.structures:
		if t.has("storage") and Rect2i(at - Vector2i(2, 2), Vector2i(7, 7)).has_point(Vector2i(int(t.pos[0]), int(t.pos[1]))):
			n += Inventory.count(t.storage, "stone")
	return _problems(w) if n == 6 else "the six left lie in a pile (%d; %d)" % [n, had]


func the_day_step_uses_the_ground_up() -> String:
	var w := _bare()
	var c := _home(w).get_center()
	var at := _block_at(w, c, 20, "rock", 2)   # four rocks: 16 stone quarried, 16 more in the rubble
	var place := {}
	for p in w.map.places:
		if String(p.id) == HOME:
			place = p
	var before: Dictionary = Chronicle._supply_for(w, defs, place)
	if int(before.get("quarry_stone", 0)) <= 0 or int(before.get("pick_rubble", 0)) != 0:
		return "rock to quarry, no rubble yet: %s" % [[before.get("quarry_stone"), before.get("pick_rubble")]]
	if Stone.take(w, defs, HOME, "quarry_stone", 9) != 4:
		return "four rounds of rock, no more"
	for q in 4:
		if w.map.terrain_at(at + Vector2i(q % 2, q / 2)) != "rubble":
			return "and they are rubble"
	var mid: Dictionary = Chronicle._supply_for(w, defs, place)
	if int(mid.quarry_stone) != 0 or int(mid.pick_rubble) <= 0:
		return "now rubble to pick, no rock: %s" % [[mid.quarry_stone, mid.pick_rubble]]
	if Stone.take(w, defs, HOME, "pick_rubble", 3) != 3 or Stone.take(w, defs, HOME, "pick_rubble", 9) != 5:
		return "eight pickings"
	var after: Dictionary = Chronicle._supply_for(w, defs, place)
	if int(after.quarry_stone) != 0 or int(after.pick_rubble) != 0 or w.map.terrain_at(at) != "grass":
		return "and then none: %s" % [[after.quarry_stone, after.pick_rubble]]
	var s := _ruin(w)
	if int(Chronicle._supply_for(w, defs, place).pick_rubble) <= 0 or Stone.take(w, defs, HOME, "pick_rubble", 9) != 5 or Stone.left_in(defs, s) != 0:
		return "a ruin counts, and is used up"
	return _problems(w)


func with_none_left_they_dig() -> String:
	var w := _bare()
	if Spoil.short_of_stone(w, defs, HOME):
		return "short of nothing with nothing planned"
	if _plan(w, "root_cellar").is_empty():
		return "no plan"
	if not Spoil.short_of_stone(w, defs, HOME):
		return "a plan short of stone, and none to be had"
	_pc_near(w, false)
	for o in _members(w):
		o.tier = 2
	var dug := -1
	for day in 40:
		w.time += Clock.DAY
		if Spoil.digs_today(w, defs, HOME, _members(w)):
			dug = day
			break
	if dug < 0:
		return "they dig within forty days"
	print("  a village with no stone left would dig on day %d" % (dug + 1))
	_fresh_caches()
	for s in Places.stores(w, defs, _home(w)):
		Inventory.add(s.storage, "stone", 20)
		w.ledger_change("stone", 20)
		break
	if Spoil.short_of_stone(w, defs, HOME):
		return "not with twenty in the store"
	return _problems(w)


func the_maul_is_a_weapon() -> String:
	for pid in defs.listed("processes"):
		if defs.get_def("processes", pid).get("tools", {}).has("maul"):
			return "no work is quicker with a maul: %s" % pid
	if Tools.takes_slot(defs, "maul") or String(defs.get_def("items", "maul").notes).contains("ford"):
		return "nor asked for as a tool, nor said to be one"
	return "" if defs.get_def("items", "maul").has("weapon") else "and it is a weapon"


func boots_and_gloves() -> String:
	var warm := {}
	for id in ["felt_boots", "hide_boots", "leather_boots", "wool_mittens", "hide_gloves", "leather_gloves"]:
		warm[id] = int(defs.get_def("items", id).properties.insulation)
		if not defs.get_def("items", id).has("icon") or not ResourceLoader.exists("res://art/icons/%s.png" % defs.get_def("items", id).icon):
			return "%s has a picture" % id
	if not (warm.hide_boots > warm.leather_boots and warm.hide_gloves > warm.leather_gloves):
		return "hide is the warmer: %s" % warm
	var w := _bare()
	var o = _members(w)[0]
	o.inventory.clear()
	var none := Needs.carried_armour(defs, o)
	Inventory.add(o.inventory, "leather_boots", 1)
	if Needs.carried_armour(defs, o) != none + 1:
		return "leather boots turn a point of a blow"
	Inventory.add(o.inventory, "hide_boots", 1)
	if String(Needs.worn(defs, o).get("feet", "")) != "hide_boots":
		return "the warmest is worn: %s" % Needs.worn(defs, o)
	Tailoring._learn(defs)
	for id in ["hide_boots", "hide_gloves", "leather_boots", "leather_gloves"]:
		if not Tailoring._fine_ids.has(id):
			return "households make %s for their own" % id
	var pc := w.pc_entity()
	pc.inventory.clear()
	pc.skills["crafting"] = 5.0
	Inventory.add(pc.inventory, "hide", 3)
	Inventory.add(pc.inventory, "leather", 3)
	for pid in ["sew_hide_boots", "sew_hide_gloves", "sew_leather_boots", "sew_leather_gloves"]:
		var c: Dictionary = Work.check(w, defs, pc, pid)
		if c.why != "":
			return "%s: %s" % [pid, c.why]
		Work._complete(w, defs, pc, pid, c.source)
	return "" if Inventory.count(pc.inventory, "hide") == 0 and Inventory.count(pc.inventory, "leather") == 0 else "the makings are used"
