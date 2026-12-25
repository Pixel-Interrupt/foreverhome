extends SceneTree
## 0.53 (playtest: "the ability to rip up tree stumps so the trees don't grow back. It would make
## room for more buildings and make sense for the mining/industrialised villages"): Grub out
## stumps, where a tree has been felled: the ground is grass for good, quicker underfoot, kept
## through a save; only on felled ground; the roots burn. tests/test_stumps053.py runs it.
##   godot --headless --path game --script res://tools/check_stumps053.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["stumps_are_grubbed_out_for_good", "only_where_a_tree_was_felled", "it_survives_a_save",
			"rock_worked_away_from_the_map_is_rubble", "grubbing_is_never_a_gathering"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0


## A walkable tile with forest all round it (so the one worked is the one we look at), near the start.
func _in_woods(w: World) -> Vector2i:
	var pc = w.pc_entity()
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(maxi(1, pc.pos.y - 60), mini(w.map.height - 1, pc.pos.y + 60)):
		for x in range(maxi(1, pc.pos.x - 60), mini(w.map.width - 1, pc.pos.x + 60)):
			var p := Vector2i(x, y)
			if w.map.terrain_at(p) != "forest" or w.structure_at(p) != null:
				continue
			var all := true
			for off in Work.AROUND:
				if w.map.terrain_at(p + off) != "forest":
					all = false
			var d: int = absi(x - pc.pos.x) + absi(y - pc.pos.y)
			if all and d < best_d:
				best = p
				best_d = d
	return best


func _do(w: World, pid: String) -> String:
	var pc = w.pc_entity()
	var err := Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": false})
	if err != "":
		return err
	for i in 40:
		_feed(pc)
		Sim.run(w, defs, 600)
		if pc.action == null:
			break
	return ""


func _felled_spot(w: World, pid: String) -> Vector2i:
	for p in w.depleted.get(pid, {}):
		return p
	return Vector2i(-1, -1)


func stumps_are_grubbed_out_for_good() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _in_woods(w)
	if at.x < 0:
		return "no woods near the start"
	pc.pos = at
	Inventory.add(pc.inventory, "axe", 1)
	w.ledger_change("axe", 1)
	var why := _do(w, "fell_timber")
	if why != "":
		return "felling: " + why
	var stump := _felled_spot(w, "fell_timber")
	if stump.x < 0:
		return "no felled spot"
	var cost0: float = w.map.move_cost(stump)
	var wood0 := Inventory.count(pc.inventory, "firewood")
	why = _do(w, "grub_stumps")
	if why != "":
		return "grubbing: " + why
	if w.map.terrain_at(stump) != "grass":
		return "the felled spot is %s, not grass" % w.map.terrain_at(stump)
	if Inventory.count(pc.inventory, "firewood") <= wood0:
		return "the roots should burn: firewood %d -> %d" % [wood0, Inventory.count(pc.inventory, "firewood")]
	if w.map.move_cost(stump) >= cost0:
		return "cleared ground should be quicker underfoot: %.2f -> %.2f" % [cost0, w.map.move_cost(stump)]
	# a year on, still grass: no tree grows back
	for d in 4:
		Sim.run(w, defs, 0)
	w.time += 400 * Clock.DAY
	Work.purge_regrown(w)
	if w.map.terrain_at(stump) != "grass":
		return "a tree grew back"
	var errs := Invariants.check(w, defs)
	return "" if errs.is_empty() else "invariants: %s" % [errs]


func only_where_a_tree_was_felled() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _in_woods(w)
	pc.pos = at
	var why := Commands.apply(w, defs, {"type": "work", "process": "grub_stumps", "repeat": false})
	if why.find("Fell a tree first") < 0:
		return "grubbing standing forest should be refused: '%s'" % why
	if Work.placed(w, defs, pc, "grub_stumps"):
		return "grubbing is offered with no stump about"
	return ""


func it_survives_a_save() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _in_woods(w)
	pc.pos = at
	Inventory.add(pc.inventory, "axe", 1)
	w.ledger_change("axe", 1)
	_do(w, "fell_timber")
	var stump := _felled_spot(w, "fell_timber")
	_do(w, "grub_stumps")
	if w.map.terrain_at(stump) != "grass":
		return "not grubbed"
	var r = Codec.from_dict(Codec.to_dict(w, defs, "0.53.0"), defs)
	var w2 = r.world
	if w2 == null:
		return "didn't load: %s" % [r]
	if w2.map.terrain_at(stump) != "grass":
		return "after a reload the felled spot is %s" % w2.map.terrain_at(stump)
	return ""


## 0.53 (playtest: "the stone tiles are a bit buggy... mined stone showing as stone, not-mined stone
## showing as rubble"): rock quarried by a band away from the player (Groups._rounds) was left
## rock and marked picked clean, so it was drawn as rubble for a month and then as rock again.
## It is worked out for good, as the player's own quarrying is.
func rock_worked_away_from_the_map_is_rubble() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var rock := Vector2i(-1, -1)
	for y in w.map.height:
		for x in w.map.width:
			if rock.x < 0 and w.map.terrain_at(Vector2i(x, y)) == "rock":
				rock = Vector2i(x, y)
	if rock.x < 0:
		return "no rock on the map"
	var Groups = load("res://sim/systems/groups.gd")
	var used: float = Groups._rounds(w, defs, pc, "quarry_stone", rock, 6.0, 8)
	if used <= 0.0:
		return "no rounds quarried near %s" % [rock]
	var spots: Dictionary = w.depleted.get("quarry_stone", {})
	if spots.is_empty():
		return "nothing marked quarried"
	for q in spots:
		if w.map.terrain_at(q) == "rock":
			return "a quarried tile is still rock at %s" % [q]
	return ""


func grubbing_is_never_a_gathering() -> String:
	if String(defs.get_def("processes", "grub_stumps").kind) == "gather":
		return "grubbing stumps changes the ground: it isn't a gathering anything seeks for firewood"
	var AI = load("res://sim/systems/ai.gd")
	if AI.gather_for(defs, "firewood") == "grub_stumps":
		return "firewood is sought by grubbing stumps"
	return ""
