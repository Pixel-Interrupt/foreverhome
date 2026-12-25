extends SceneTree
## Taking things down (0.23, systems/dismantle.gd). tests/test_dismantle.py runs it.
##   godot --headless --path game --script res://tools/check_dismantle.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Codec := preload("res://sim/save/codec.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["a_campfire_comes_down", "half_the_materials_come_back_in_a_pile", "not_from_afar_and_not_a_pile",
			"not_a_full_store_or_someones_bed", "not_in_someone_elses_village", "the_world_is_whole_after"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Something built on open ground east of the homestead, the player beside it.
func _built(w: World, type: String) -> Dictionary:
	var pc = w.pc_entity()
	var at: Vector2i = w.map.spawn + Vector2i(8, 6)
	for r in 12:
		var p := at + Vector2i(r, 0)
		if Building_ok(w, type, p):
			at = p
			break
	var s: Dictionary = w.add_structure(defs, type, at, 1.0)
	pc.pos = Vector2i(at.x - 1, at.y)
	return s


func Building_ok(w: World, type: String, p: Vector2i) -> bool:
	return load("res://sim/systems/building.gd").placement_problem(w, defs, type, p) == ""


func _has(w: World, id: int) -> bool:
	return w.structures.any(func(s): return int(s.id) == id)


func a_campfire_comes_down() -> String:
	var w := _world()
	var s := _built(w, "campfire")
	var why := _go(w, {"type": "dismantle", "structure": s.id})
	if why != "":
		return why
	if _has(w, s.id) or w.structure_at(Vector2i(s.pos[0], s.pos[1])) != null:
		return "the campfire should be gone, and its tile free"
	if w.events.filter(func(ev): return ev.kind == "dismantled").size() != 1:
		return "it should be in the record"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func half_the_materials_come_back_in_a_pile() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var s := _built(w, "drying_rack")  # 4 poles, 2 thatch
	if Dismantle.returns(defs, s) != {"poles": 2, "thatch": 1}:
		return "half of 4 poles and 2 thatch: %s" % [Dismantle.returns(defs, s)]
	var poles_before: int = int(w.ledger.get("poles", 0))
	if _go(w, {"type": "dismantle", "structure": s.id}) != "":
		return "couldn't take the rack down"
	var pile = Commands.pile_at(w, defs, pc.pos)
	if pile == null or Inventory.count(pile.storage, "poles") != 2 or Inventory.count(pile.storage, "thatch") != 1:
		return "the half should be in a pile where you stand"
	if int(w.ledger.get("poles", 0)) != poles_before + 2:
		return "what comes back enters the ledger"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else str(p)


func not_from_afar_and_not_a_pile() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var s := _built(w, "campfire")
	pc.pos = Vector2i(s.pos[0] - 4, s.pos[1])
	if not _go(w, {"type": "dismantle", "structure": s.id}).contains("beside"):
		return "from four tiles off it should say to stand beside it"
	if not _has(w, s.id):
		return "and leave it standing"
	Inventory.add(pc.inventory, "stone", 2)
	w.ledger_change("stone", 2)
	_go(w, {"type": "drop", "item": "stone", "qty": 2})
	var pile = Commands.pile_at(w, defs, pc.pos)
	if pile == null or not _go(w, {"type": "dismantle", "structure": pile.id}).contains("pile"):
		return "a pile isn't dismantled: it's picked up"
	return "" if _go(w, {"type": "dismantle", "structure": 999999}) != "" else "nothing there should be refused"


func not_a_full_store_or_someones_bed() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hut = Places.store(w, defs, pc, Places.home_area(w, pc))
	pc.pos = Places.free_beside(w, Dismantle.footprint(defs, hut), pc.pos)
	var why := _go(w, {"type": "dismantle", "structure": hut.id})
	if why == "" or not _has(w, hut.id):
		return "the home hut, full and slept in, should stand"
	hut.storage = []
	w.ledger = Invariants.count_items(w)
	why = _go(w, {"type": "dismantle", "structure": hut.id})
	if not why.contains("sleep"):
		return "emptied, it's still where Hale and Tamsin sleep: '%s'" % why
	return "" if _has(w, hut.id) else "and it should stand"


func not_in_someone_elses_village() -> String:
	var w := _world()
	var pc = w.pc_entity()
	for st in w.structures:
		var d: Dictionary = defs.get_def("structures", st.type)
		if st.type == "pen" and String(w.map.place_at(Vector2i(st.pos[0], st.pos[1])).get("id", "")) == "brackenford":
			pc.pos = Places.free_beside(w, Dismantle.footprint(defs, st), pc.pos)
			var why := _go(w, {"type": "dismantle", "structure": st.id})
			return "" if why.contains("not yours") and _has(w, st.id) else "Brackenford's pen is theirs: '%s'" % why
	return "Brackenford has no pen"


func the_world_is_whole_after() -> String:
	var w := _world()
	var pc = w.pc_entity()
	# The homestead's own pen, which the map gave it: the hard case (a load puts the map's
	# pens up where none stands, with their animals).
	var s = null
	for st in w.structures:
		if st.type == "pen" and String(w.map.place_at(Vector2i(st.pos[0], st.pos[1])).get("id", "")) == "homestead":
			s = st
	if s == null:
		s = _built(w, "pen")
	pc.pos = Places.free_beside(w, Dismantle.footprint(defs, s), pc.pos)
	var animals: int = w.entity_ids().filter(func(id): return w.entities[id].kind == "animal").size()
	if _go(w, {"type": "dismantle", "structure": s.id}) != "":
		return "couldn't take the pen down"
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	if r.world.structures.any(func(x): return int(x.id) == int(s.id)):
		return "a pen taken down stays down after a save (the map's own pens aren't put back over it)"
	if r.world.structures.any(func(x): return x.type == "pen" and x.pos == s.pos):
		return "the map's pen shouldn't be put back up on load"
	if r.world.entity_ids().filter(func(id): return r.world.entities[id].kind == "animal").size() > animals:
		return "and no fresh animals should come with it"
	var p := Invariants.check(r.world, defs)
	return "" if p.is_empty() else str(p)
