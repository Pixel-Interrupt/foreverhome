extends SceneTree
## 0.62: two ways to travel. A tent (systems/tents.gd): made, carried, pitched, slept in, struck,
## the ledger exact, its pitcher's door, never a village's. A raft (systems/rafts.gd): built by the
## water, boarded, taken across a river and a tile up the far bank, stepped off, saved and loaded
## mid-river, taken by someone else, set ashore when its rider leaves the bubble or dies.
## tests/test_travel062.py runs it:
##   godot --headless --path game --script res://tools/check_travel062.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Places := preload("res://sim/systems/places.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Hospitality := preload("res://sim/systems/hospitality.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Work := preload("res://sim/systems/work.gd")
const Social := preload("res://sim/systems/social.gd")
const Tents := preload("res://sim/systems/tents.gd")
const Rafts := preload("res://sim/systems/rafts.gd")
const Movement := preload("res://sim/systems/movement.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["a_tent_is_made_and_carried", "pitched_where_you_stand", "not_just_anywhere", "a_roof_to_sleep_under",
			"its_pitchers_door", "never_a_villages", "struck_back_into_the_pack", "the_save_keeps_a_tent", "anyone_can_pitch_one",
			"a_raft_is_built_by_the_water", "walkers_still_cant_cross", "across_the_river_and_up_the_bank",
			"saved_and_loaded_mid_river", "someone_else_takes_it", "a_route_over_the_water", "set_ashore_leaving_the_bubble",
			"set_ashore_dying", "two_rafts_never_share"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	w.checks = true
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


func _reload(w: World) -> World:
	var d := Codec.to_dict(w, defs, "t")
	var back: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(d)), defs)
	var w2: World = back.world
	w2._defs = defs
	w2.checks = true
	return w2


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _feed(w: World, e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _run(w: World, seconds: int, fed := []) -> void:
	while seconds > 0:
		var s := mini(Clock.MINUTE * 10, seconds)
		Sim.run(w, defs, s)
		for e in fed:
			_feed(w, e)
		seconds -= s


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].alive:
			return w.entities[id]
	return null


func _other(w: World):
	for e in w.living_people():
		if e.id != w.pc and e.kind == "person":
			return e
	return null


func _dry(w: World, p: Vector2i) -> bool:
	return w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null and not w.bridge_at(p)


## Open dry ground near `near` with a ring of the same round it, for a tent.
func _open_ground(w: World, near: Vector2i) -> Vector2i:
	for r in range(0, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := near + Vector2i(dx, dy)
				var ok := true
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						ok = ok and _dry(w, p + Vector2i(ox, oy)) and Building.plan_at(w, defs, p + Vector2i(ox, oy)) == null
				if ok and Tents.ground_refusal(w, defs, p) == "":
					return p
	return Vector2i(-1, -1)


## A river crossing near `near`, east to west: dry bank, two tiles of water nobody can walk on,
## dry bank, dry ground beyond: {west, water: [a, b], east, beyond}.
func _crossing(w: World, near: Vector2i) -> Dictionary:
	var best := {}
	var best_d := 1 << 30
	for y in range(near.y - 60, near.y + 60):
		for x in range(near.x - 60, near.x + 60):
			var a := Vector2i(x, y)
			var e := Vector2i(1, 0)
			if not (_dry(w, a) and _dry(w, a - e) and Rafts.floatable(w, a + e) and Rafts.floatable(w, a + 2 * e) and not w.map.walkable(a + e) and not w.map.walkable(a + 2 * e)
					and _dry(w, a + 3 * e) and _dry(w, a + 4 * e)):
				continue
			var d := (a - near).length_squared()
			if d < best_d:
				best = {"west": a, "water": [a + e, a + 2 * e], "east": a + 3 * e, "beyond": a + 4 * e}
				best_d = d
	return best


## One step of a d-pad walk by `e` (the screen's walk_dir, re-issued each step) run to its end.
func _pad(w: World, e, dir: Vector2i) -> String:
	var why := Commands.apply(w, defs, {"type": "walk_dir", "dx": dir.x, "dy": dir.y, "who": e.id})
	if why != "":
		return why
	var at: Vector2i = e.pos
	for i in 40:
		Sim.run(w, defs, Sim.TICK)
		_feed(w, e)
		if e.pos != at:
			break
	if e.action != null and e.action.type == "walk":
		e.action = null
	return ""


# --- the tent -------------------------------------------------------------------------------

func a_tent_is_made_and_carried() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	pc.ai["recipes"] = ["make_tent"]   # 0.68: known (systems/knowledge.gd): this checks the tent
	var d: Dictionary = defs.get_def("processes", "make_tent")
	if d.is_empty() or String(d.get("kind", "")) != "craft":
		return "a craft makes the tent"
	var ins := {}
	for i in d.inputs:
		ins[String(i.item)] = int(i.qty)
	if not (ins.has("linen") and ins.has("poles")):
		return "from linen and poles: %s" % [ins]
	if float(defs.get_def("items", "tent").get("weight", 0.0)) <= 0.0:
		return "a tent has weight"
	pc.skills["crafting"] = 1.0
	_give(w, pc.inventory, "linen", 3)
	_give(w, pc.inventory, "poles", 2)
	if Work.check(w, defs, pc, "make_tent").why == "":
		return "crafting 1 is too little"
	pc.skills["crafting"] = 3.0
	var why := Commands.apply(w, defs, {"type": "work", "process": "make_tent"})
	if why != "":
		return why
	_run(w, 6 * Clock.HOUR, [pc])
	if Inventory.count(pc.inventory, "tent") != 1 or Inventory.count(pc.inventory, "linen") != 0:
		return "made: a tent in the pack (%d), the linen used (%d)" % [Inventory.count(pc.inventory, "tent"), Inventory.count(pc.inventory, "linen")]
	return _problems(w)


func _pitched(w: World, e) -> Dictionary:
	for s in w.structures:
		if Tents.is_tent(defs, s) and int(s.get("pitched_by", -1)) == e.id:
			return s
	return {}


func pitched_where_you_stand() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	pc.pos = _open_ground(w, pc.pos)
	_give(w, pc.inventory, "tent", 1)
	var why := Commands.apply(w, defs, {"type": "pitch"})
	if why != "" or pc.action == null or pc.action.type != "pitch":
		return "pitching begins: %s" % why
	var mins := int(defs.get_def("structures", "tent").tent.pitch_minutes)
	if mins < 15 or mins > 30:
		return "a short job: %d minutes" % mins
	_run(w, (mins - 5) * Clock.MINUTE, [pc])
	if not _pitched(w, pc).is_empty() or Inventory.count(pc.inventory, "tent") != 1:
		return "not up before its time"
	_run(w, 10 * Clock.MINUTE, [pc])
	var s := _pitched(w, pc)
	if s.is_empty() or Vector2i(int(s.pos[0]), int(s.pos[1])) != pc.pos:
		return "the tent stands where they stood"
	if Inventory.count(pc.inventory, "tent") != 0 or w.ledger.has("tent"):
		return "the item is gone from the pack and the ledger: %d, %s" % [Inventory.count(pc.inventory, "tent"), w.ledger.get("tent")]
	if w.structure_at(pc.pos) != s or w.dwelling_at(pc.pos) != s:
		return "indexed as a structure and a dwelling"
	if defs.get_def("structures", "tent").has("burns"):
		return "no hearth"
	return _problems(w)


func not_just_anywhere() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	if Commands.apply(w, defs, {"type": "pitch"}) != "You have no tent with you.":
		return "no tent, no pitching"
	_give(w, pc.inventory, "tent", 1)
	var hut = null
	for s in w.structures:
		if s.type == "hut":
			hut = s
	pc.pos = Vector2i(int(hut.pos[0]), int(hut.pos[1]))
	if Commands.apply(w, defs, {"type": "pitch"}).find("Something is already here") < 0:
		return "not in a hut"
	var cross := _crossing(w, pc.pos)
	var reeds := Vector2i(-1, -1)
	for y in range(pc.pos.y - 80, pc.pos.y + 80):
		for x in range(pc.pos.x - 80, pc.pos.x + 80):
			var p := Vector2i(x, y)
			if reeds.x < 0 and w.map.walkable(p) and w.map.has_tag(p, "water") and w.structure_at(p) == null:
				reeds = p
	if reeds.x >= 0:
		pc.pos = reeds
		if Commands.apply(w, defs, {"type": "pitch"}).find("water") < 0:
			return "not in the reeds or a ford"
	if cross.is_empty():
		return "(a crossing)"
	var raft := w.add_structure(defs, "raft", cross.west)
	pc.pos = cross.west + Vector2i(-1, 0)
	Commands.apply(w, defs, {"type": "board"})
	if Commands.apply(w, defs, {"type": "pitch"}).find("raft") < 0:
		return "not on a raft"
	return _problems(w)


func a_roof_to_sleep_under() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	pc.pos = _open_ground(w, pc.pos)
	var t := w.add_structure(defs, "tent", pc.pos)
	t["pitched_by"] = pc.id
	w.weather["sky"] = "rain"
	var inside := Needs.felt_temperature(w, defs, pc)
	pc.pos += Vector2i(1, 0)
	var outside := Needs.felt_temperature(w, defs, pc)
	if inside <= outside:
		return "warmer and drier in it: %.1f against %.1f" % [inside, outside]
	var tp: Dictionary = defs.get_def("structures", "tent").properties
	var hut: Dictionary = defs.get_def("structures", "hut").properties
	if not (float(tp.comfort) > 0.0 and float(tp.insulation) < float(hut.insulation) and float(tp.weatherproofing) < float(hut.weatherproofing)):
		return "some comfort, less than a hut: %s against %s" % [tp, hut]
	pc.pos -= Vector2i(1, 0)
	if Doors.sleep_refusal(w, defs, pc) != "":
		return "the pitcher sleeps in it"
	for id in defs.ids("needs"):
		if String(defs.get_def("needs", id).change.driver) == "awake":
			pc.needs[id] = 40.0
	var nap := Commands.apply(w, defs, {"type": "sleep", "hours": 1.0, "begin": true})
	if nap != "":
		return "a nap in it: " + nap
	return _problems(w)


func its_pitchers_door() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	pc.pos = _open_ground(w, Vector2i(100, 100))
	var t := w.add_structure(defs, "tent", pc.pos)
	t["pitched_by"] = pc.id
	var at: Vector2i = pc.pos
	if Doors.is_shut(w, defs, t, pc) or Doors.sleep_refusal(w, defs, pc) != "":
		return "open to its pitcher"
	if Doors.whose_words(w, defs, t) != "%s's tent" % pc.name:
		return "it's %s's: %s" % [pc.name, Doors.whose_words(w, defs, t)]
	var s = null   # a stranger from elsewhere, who knows nobody of the pitcher's household
	for e in w.living_people():
		if e.id != pc.id and Places.home_id(w, e) != Places.home_id(w, pc):
			s = e
			break
	if s == null:
		return "(a stranger)"
	for m in Doors.members(w, Doors.household(w, defs, t)):
		w.opinions[Vector2i(m.id, s.id)] = 0.0
		for b in Social.bonds_between(w, m.id, s.id, "friend") + Social.bonds_between(w, m.id, s.id, "partner"):
			w.bonds.erase(b)
	w.touch_bonds()
	s.pos = at + Vector2i(1, 0)
	if not Doors.is_shut(w, defs, t, s) or Doors.step_refusal(w, defs, s, s.pos, at).find(pc.name) < 0:
		return "shut to %s from elsewhere: %s" % [s.name, Doors.step_refusal(w, defs, s, s.pos, at)]
	s.pos = at
	if Doors.sleep_refusal(w, defs, s) == "":
		return "no sleeping in someone else's tent"
	w.opinions[Vector2i(pc.id, s.id)] = 40.0
	if Doors.is_shut(w, defs, t, s):
		return "open to someone the pitcher thinks well of (%s)" % [Doors.door(w, defs, t, s)]
	w.opinions[Vector2i(pc.id, s.id)] = 0.0
	pc.alive = false
	if Doors.is_shut(w, defs, t, s) or Doors.household(w, defs, t) != "":
		return "nobody's once its pitcher is dead"
	return ""


func never_a_villages() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var area: Rect2i = Places.area(w, "brackenford")
	var at := Vector2i(-1, -1)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if at.x < 0 and _dry(w, Vector2i(x, y)) and Tents.ground_refusal(w, defs, Vector2i(x, y)) == "":
				at = Vector2i(x, y)
	if at.x < 0:
		return "(open ground in Brackenford)"
	var bed_before := Places.free_bed(w, defs, area)
	pc.pos = at
	_give(w, pc.inventory, "tent", 1)
	Commands.apply(w, defs, {"type": "pitch"})
	_run(w, 30 * Clock.MINUTE, [pc])
	var t := _pitched(w, pc)
	if t.is_empty():
		return "pitched in Brackenford"
	if Doors.household(w, defs, t) == "brackenford" or Doors.household(w, defs, t) != (Places.home_id(w, pc) if Places.home_id(w, pc) != "" else "bed:%d" % pc.id):
		return "the pitcher's, not the village's: %s" % Doors.household(w, defs, t)
	if Places.free_bed(w, defs, area) != bed_before or Places.dwelling(defs, t):
		return "no bed of the village's"
	if not Hospitality.keys_for(defs, t).is_empty():
		return "no hospitality settings: %s" % [Hospitality.keys_for(defs, t)]
	if Places.is_store(defs, t) or t.has("storage") or t.has("fuel"):
		return "no store and no fire: raiders and households pass it by"
	if Dismantle.refusal(w, defs, pc, t).find("struck") < 0:
		return "struck, not taken down: %s" % Dismantle.refusal(w, defs, pc, t)
	if Places.home_id(w, pc) == "brackenford":
		return "it settled nobody"
	for e in w.living_people():
		if e.bed != null and Rect2i(at, Vector2i.ONE).has_point(e.bed):
			return "nobody beds in it: %s" % e.name
	_run(w, 2 * Clock.DAY, [pc])
	if _pitched(w, pc).is_empty():
		return "still standing two days on"
	return _problems(w)


func struck_back_into_the_pack() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	pc.pos = _open_ground(w, Vector2i(100, 100))
	_give(w, pc.inventory, "tent", 1)
	Commands.apply(w, defs, {"type": "pitch"})
	_run(w, 30 * Clock.MINUTE, [pc])
	var t := _pitched(w, pc)
	if t.is_empty():
		return "(pitched)"
	var o = null
	for e in w.living_people():
		if e.id != pc.id and Places.home_id(w, e) != Places.home_id(w, pc):
			o = e
			break
	o.pos = pc.pos + Vector2i(1, 0)
	if Commands.apply(w, defs, {"type": "strike", "who": o.id}).find("not yours") < 0:
		return "someone else's isn't theirs to strike"
	pc.pos += Vector2i(0, 1)
	var why := Commands.apply(w, defs, {"type": "strike"})
	if why != "" or pc.action == null or not pc.action.has("strike"):
		return "striking begins: %s" % why
	_run(w, 20 * Clock.MINUTE, [pc])
	if not _pitched(w, pc).is_empty() or Inventory.count(pc.inventory, "tent") != 1 or int(w.ledger.get("tent", 0)) != 1:
		return "struck: gone, in the pack, on the ledger"
	var p := _problems(w)
	if p != "":
		return p
	# nobody's once the pitcher is gone: anyone may take it
	Commands.apply(w, defs, {"type": "pitch"})
	_run(w, 30 * Clock.MINUTE, [pc])
	t = _pitched(w, pc)
	pc.alive = false
	o.pos = Vector2i(int(t.pos[0]) + 1, int(t.pos[1]))
	if Tents.strike_refusal(w, defs, o, t) != "":
		return "a dead pitcher's tent is anyone's: %s" % Tents.strike_refusal(w, defs, o, t)
	return ""


func the_save_keeps_a_tent() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	pc.pos = _open_ground(w, Vector2i(100, 100))
	_give(w, pc.inventory, "tent", 2)
	Commands.apply(w, defs, {"type": "pitch"})
	_run(w, 30 * Clock.MINUTE, [pc])
	pc.pos += Vector2i(2, 0)
	Commands.apply(w, defs, {"type": "pitch"})
	_run(w, 5 * Clock.MINUTE, [pc])   # mid-pitch
	var w2 := _reload(w)
	if _form(w2) != _form(w):
		return "the same world back"
	var t2 := _pitched(w2, w2.pc_entity())
	if t2.is_empty() or int(t2.get("pitched", -1)) <= 0:
		return "the tent and its pitcher kept"
	_run(w, 30 * Clock.MINUTE, [pc])
	_run(w2, 30 * Clock.MINUTE, [w2.pc_entity()])
	if _form(w2) != _form(w):
		return "goes on the same after a reload mid-pitch"
	var n := 0
	for s in w2.structures:
		if s.type == "tent":
			n += 1
	if n != 2:
		return "both up: %d" % n
	return _problems(w2)


func anyone_can_pitch_one() -> String:
	var w := _world(7, true)
	var o = _other(w)
	o.pos = _open_ground(w, w.pc_entity().pos + Vector2i(4, 0))   # (in the bubble)
	o.action = null
	o.ai["next_think"] = w.time + Clock.DAY   # (their own mind elsewhere for the while)
	_give(w, o.inventory, "tent", 1)
	var why := Commands.apply(w, defs, {"type": "pitch", "who": o.id})
	if why != "":
		return why
	for i in 30:
		Sim.run(w, defs, Clock.MINUTE)
		if not _pitched(w, o).is_empty():
			break
	if _pitched(w, o).is_empty() and Inventory.count(o.inventory, "tent") == 1:
		return "%s's tent goes up as anyone's (%s)" % [o.name, o.action]
	return _problems(w)


# --- the raft -------------------------------------------------------------------------------

func a_raft_is_built_by_the_water() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	if cross.is_empty():
		return "(a crossing)"
	if Buildings.purpose(defs, "raft") == "" or not defs.get_def("structures", "raft").has("build") or defs.get_def("structures", "raft").build.get("plan", false):
		return "built as anything is, no plan; the Build tab says what it's for"
	var far := _open_ground(w, Vector2i(100, 100))
	var why := Building.placement_problem(w, defs, "raft", far)
	if why.find("water") < 0:
		return "not far from water: %s" % why
	if Building.placement_problem(w, defs, "raft", cross.west) != "":
		return "on the bank: %s" % Building.placement_problem(w, defs, "raft", cross.west)
	if Building.placement_problem(w, defs, "raft", cross.water[0]) == "":
		return "not on water nobody can stand in to build it"
	pc.pos = cross.west + Vector2i(-1, 0)
	pc.skills["construction"] = 2.0
	why = Commands.apply(w, defs, {"type": "place_plan", "structure": "raft", "x": cross.west.x, "y": cross.west.y})
	if why != "":
		return why
	for i in defs.get_def("structures", "raft").build.inputs:
		_give(w, pc.inventory, String(i.item), int(i.qty))
	why = Commands.apply(w, defs, {"type": "build"})
	if why != "":
		return why
	_run(w, 8 * Clock.HOUR, [pc])
	var r = w.structure_at(cross.west)
	if r == null or r.type != "raft":
		return "built where it was laid"
	if Inventory.count(pc.inventory, "poles") != 0:
		return "its poles went into it"
	return _problems(w)


func walkers_still_cant_cross() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	w.add_structure(defs, "raft", cross.west)
	pc.pos = cross.west
	if w.map.walkable(cross.water[0]):
		return "water stays unwalkable"
	if Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0}) == "":
		return "standing on a raft isn't being aboard: no step into the water"
	var path: Array = Pathing.find(w.map, cross.west, cross.east)
	if path.any(func(p): return w.map.has_tag(p, "water") and not w.map.walkable(p)):
		return "a walker's route keeps off the water"
	return ""


func across_the_river_and_up_the_bank() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	var r := w.add_structure(defs, "raft", cross.west)
	var rid: int = r.id
	pc.pos = cross.west + Vector2i(-1, 0)
	var walked: Array = Pathing.find(w.map, pc.pos, cross.beyond)
	var why := Commands.apply(w, defs, {"type": "board"})
	if why != "":
		return "board: " + why
	if not Rafts.aboard(pc) or pc.pos != cross.west or w.structure_at(cross.west) != null:
		return "aboard, on the raft's tile, the raft carried with them"
	var p := _problems(w)
	if p != "":
		return p
	var t0 := w.time
	for i in 2:
		why = _pad(w, pc, Vector2i(1, 0))
		if why != "" or pc.pos != cross.water[i]:
			return "onto the water %d: %s at %s" % [i, why, pc.pos]
		p = _problems(w)
		if p != "":
			return "on the water: " + p
	var per := float(w.time - t0) / 2.0
	var want := float(defs.config.clock.tile_walk_seconds) * float(defs.get_def("structures", "raft").raft.move_cost)
	if absf(per - want) > Sim.TICK * 2:
		return "a road's pace on the water: %.0f s a tile, want %.0f" % [per, want]
	why = _pad(w, pc, Vector2i(1, 0))
	if why != "" or pc.pos != cross.east or not Rafts.aboard(pc):
		return "beached on the far bank: %s at %s" % [why, pc.pos]
	if Rafts.step_refusal(w, defs, pc, cross.east, cross.beyond) != Rafts.ASHORE:
		return "no further onto land: a step on steps off"
	why = _pad(w, pc, Vector2i(1, 0))
	if why != "" or pc.pos != cross.beyond or Rafts.aboard(pc):
		return "stepped off and walked on: %s at %s" % [why, pc.pos]
	var left = w.structure_at(cross.east)
	if left == null or int(left.id) != rid:
		return "the raft lies beached where it was left: %s" % [left]
	if walked.size() <= 4 and not walked.is_empty():
		return "(the walk round was short anyway: %d)" % walked.size()
	# a beached raft is pushed back off the bank
	pc.pos = cross.beyond
	Commands.apply(w, defs, {"type": "board"})
	why = _pad(w, pc, Vector2i(-1, 0))
	if why == "" and pc.pos != cross.water[1]:
		return "from the beach back onto the water: at %s" % pc.pos
	why = Commands.apply(w, defs, {"type": "leave_raft"})
	if why != "" or Rafts.aboard(pc) or pc.pos != cross.east or w.structure_at(cross.water[1]) == null:
		return "off onto the bank, the raft moored on the water: %s at %s" % [why, pc.pos]
	return _problems(w)


func saved_and_loaded_mid_river() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	w.add_structure(defs, "raft", cross.west)
	pc.pos = cross.west
	Commands.apply(w, defs, {"type": "board"})
	_pad(w, pc, Vector2i(1, 0))
	Commands.apply(w, defs, {"type": "walk_to", "x": cross.east.x, "y": cross.east.y})   # (a route: a d-pad walk is the screen's, let go on loading)
	Sim.run(w, defs, 4 * Sim.TICK)   # mid-step over the water
	if pc.pos != cross.water[0] or int(pc.action.progress) <= 0:
		return "(mid-step on the water: %s %s)" % [pc.pos, pc.action]
	var w2 := _reload(w)
	var p2 = w2.pc_entity()
	if _form(w2) != _form(w) or not Rafts.aboard(p2) or p2.pos != cross.water[0]:
		var a := _form(w).replace("},{", "},\n{").replace(",\"", ",\n\"").split("\n")
		var b := _form(w2).replace("},{", "},\n{").replace(",\"", ",\n\"").split("\n")
		var at := 0
		while at < mini(a.size(), b.size()) and a[at] == b[at]:
			at += 1
		return "the same world back, aboard on the water (%s %s; first difference: %s | %s)" % [Rafts.aboard(p2), p2.pos, a[at] if at < a.size() else "", b[at] if at < b.size() else ""]
	var p := _problems(w2)
	if p != "":
		return p
	for ww: World in [w, w2]:
		for i in 6:
			Sim.run(ww, defs, Sim.TICK)
	if _form(w2) != _form(w) or w2.pc_entity().pos != cross.water[1]:
		return "goes on the same: %s" % w2.pc_entity().pos
	# and through the tiers' checks (a minute's update, everyone placed)
	Tiers.update(w2, defs)
	return _problems(w2)


func someone_else_takes_it() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	w.add_structure(defs, "raft", cross.west)
	var o = _other(w)
	o.pos = cross.west + Vector2i(-1, 0)
	o.action = null
	pc.pos = cross.west + Vector2i(0, -1) if _dry(w, cross.west + Vector2i(0, -1)) else cross.west + Vector2i(-1, 1)
	var why := Commands.apply(w, defs, {"type": "board", "who": o.id})
	if why != "" or not Rafts.aboard(o):
		return "%s boards it: %s" % [o.name, why]
	if Commands.apply(w, defs, {"type": "board"}) == "":
		return "one person a raft"
	why = _pad(w, o, Vector2i(1, 0))
	if why != "" or o.pos != cross.water[0]:
		return "%s takes it onto the water: %s at %s" % [o.name, why, o.pos]
	var p := _problems(w)
	if p != "":
		return p
	# left to the AI, a villager aboard poles for the nearest bank and steps off
	o.ai["next_think"] = 0
	o.ai["idle_until"] = 0
	for i in 60:
		Sim.run(w, defs, Clock.MINUTE)
		_feed(w, o)
		if not Rafts.aboard(o):
			break
	if Rafts.aboard(o) or not w.map.walkable(o.pos) or w.map.has_tag(o.pos, "water") and not w.map.walkable(o.pos):
		return "%s goes ashore by themself: %s at %s" % [o.name, Rafts.aboard(o), o.pos]
	var n := 0
	for s in w.structures:
		if s.type == "raft":
			n += 1
	if n != 1:
		return "the raft is left on the water or a bank: %d" % n
	return _problems(w)


func a_route_over_the_water() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	w.add_structure(defs, "raft", cross.west)
	pc.pos = cross.west
	Commands.apply(w, defs, {"type": "board"})
	var why := Commands.apply(w, defs, {"type": "walk_to", "x": cross.east.x, "y": cross.east.y})
	if why != "":
		return "a route to the far bank: " + why
	var steps: Array = pc.action.path
	for i in range(0, steps.size() - 1):
		if not w.map.has_tag(Vector2i(steps[i][0], steps[i][1]), "water"):
			return "over the water only: %s" % [steps]
	if Vector2i(steps[-1][0], steps[-1][1]) != cross.east:
		return "ends on the bank"
	_run(w, Clock.HOUR, [pc])
	if pc.pos != cross.east or not Rafts.aboard(pc):
		return "there, still aboard: %s" % pc.pos
	if Commands.apply(w, defs, {"type": "walk_to", "x": cross.beyond.x + 3, "y": cross.beyond.y}) == "":
		return "no route inland"
	return _problems(w)


func set_ashore_leaving_the_bubble() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	w.add_structure(defs, "raft", cross.west)
	var o = null
	for e in w.living_people():
		if e.id != pc.id and Places.home_id(w, e) != "":
			o = e
			break
	o.pos = cross.west
	o.action = null
	Commands.apply(w, defs, {"type": "board", "who": o.id})
	_pad(w, o, Vector2i(1, 0))
	if not Rafts.aboard(o) or o.pos != cross.water[0]:
		return "(aboard on the water)"
	Tiers.demote(w, defs, o)
	if Rafts.aboard(o) or not w.map.walkable(o.pos):
		return "set ashore: %s" % o.pos
	var r = w.structure_at(cross.water[0])
	if r == null or r.type != "raft":
		return "the raft left on the water where they were"
	Tiers.promote(w, defs, o)
	return _problems(w)


func set_ashore_dying() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	w.add_structure(defs, "raft", cross.west)
	var o = _other(w)
	o.pos = cross.west
	o.action = null
	Commands.apply(w, defs, {"type": "board", "who": o.id})
	_pad(w, o, Vector2i(1, 0))
	Needs.die(w, defs, o, "wounds")
	if Rafts.aboard(o) or not w.map.walkable(o.pos) or w.structure_at(cross.water[0]) == null:
		return "the body on the bank, the raft on the water"
	return _problems(w)


func two_rafts_never_share() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	w.add_structure(defs, "raft", cross.west)
	var o = _other(w)
	o.pos = cross.west
	o.action = null
	Commands.apply(w, defs, {"type": "board", "who": o.id})
	_pad(w, o, Vector2i(1, 0))
	_pad(w, o, Vector2i(1, 0))   # at water[1]
	w.add_structure(defs, "raft", cross.west)
	pc.pos = cross.west
	Commands.apply(w, defs, {"type": "board"})
	if Rafts.step_refusal(w, defs, pc, cross.water[0], cross.water[1]).find(o.name) < 0:
		return "not onto another's raft: %s" % Rafts.step_refusal(w, defs, pc, cross.water[0], cross.water[1])
	# a moored raft is in the way too
	Commands.apply(w, defs, {"type": "leave_raft", "who": o.id})
	if Rafts.aboard(o):
		return "(off: %s)" % Rafts.leave_refusal(w, defs, o)
	if Rafts.floatable(w, cross.water[1]) or Rafts.step_refusal(w, defs, pc, cross.water[0], cross.water[1]) == "":
		return "a moored raft is in the way"
	return _problems(w)
