extends SceneTree
## The almanac (0.28, systems/almanac.gd): what goes in the book and when, once each, kept
## across a save, and that the screen has a picture and words for everything there is.
## tests/test_almanac.py runs it.
##   godot --headless --path game --script res://tools/check_almanac.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Almanac := preload("res://sim/systems/almanac.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Codec := preload("res://sim/save/codec.gd")
const Screen := preload("res://view/almanac_screen.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["a_new_world_knows_nothing_until_it_looks", "what_is_carried_and_seen_goes_in", "each_thing_once", "the_book_survives_a_save", "everything_has_a_name_and_a_picture"]:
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


func a_new_world_knows_nothing_until_it_looks() -> String:
	var w := _world()
	if not Almanac.known(w).is_empty():
		return "a new world's book should be empty"
	Almanac.look(w, defs)
	var book := Almanac.known(w)
	if book.is_empty():
		return "a look should fill in what's around"
	var pc = w.pc_entity()
	for st in pc.inventory:
		if not book.has("item:" + String(st.item)):
			return "what's carried should be in the book: %s" % st.item
	if not book.has("terrain:" + w.map.terrain_at(pc.pos)):
		return "the ground underfoot should be in the book"
	if not book.has("structure:hut"):
		return "the hut beside the start should be in the book"
	if book.has("animal:wolf") or book.has("item:iron"):
		return "what hasn't been met shouldn't be"
	return "" if w.events.filter(func(ev): return ev.kind == "discovered").size() == 1 else "one event for the look"


func what_is_carried_and_seen_goes_in() -> String:
	var w := _world()
	Almanac.look(w, defs)
	var pc = w.pc_entity()
	Inventory.add(pc.inventory, "spear", 1)
	w.ledger_change("spear", 1)
	Sim.run(w, defs, 20 * 60)   # (the look is the simulation's, every ten game minutes)
	if not Almanac.knows(w, "item:spear"):
		return "a spear picked up should be noted within twenty minutes"
	var ev: Array = w.events.filter(func(e): return e.kind == "discovered")
	if not "item:spear" in ev[-1].data.keys:
		return "and said to be new: %s" % [ev[-1].data]
	# A field of barley near by.
	for s in w.structures:
		if s.type == "field":
			s["crop"] = {"id": "barley", "sown": w.time, "progress": 1.0, "tended": w.time, "neglect": 0, "failed": ""}
			pc.pos = Vector2i(int(s.pos[0]) - 1, int(s.pos[1]))
			break
	Almanac.look(w, defs)
	return "" if Almanac.knows(w, "crop:barley") and Almanac.knows(w, "structure:field") else "a crop seen growing, and its field, should be noted"


func each_thing_once() -> String:
	var w := _world()
	Almanac.look(w, defs)
	var n: int = Almanac.known(w).size()
	var day: int = int(Almanac.known(w).values()[0])
	w.time += 5 * Clock.DAY
	Almanac.look(w, defs)
	Almanac.look(w, defs)
	if Almanac.known(w).size() != n or w.events.filter(func(ev): return ev.kind == "discovered").size() != 1:
		return "looking again at the same things adds nothing"
	if int(Almanac.known(w).values()[0]) != day:
		return "the day first met stays"
	if Almanac.note(w, ["animal:wolf", "animal:wolf"]) != ["animal:wolf"]:
		return "a thing named twice is new once"
	w.skipping = true
	Almanac.note(w, [])
	var pc = w.pc_entity()
	Inventory.add(pc.inventory, "iron", 1)
	w.ledger_change("iron", 1)
	Almanac.look(w, defs)
	return "" if not Almanac.knows(w, "item:iron") else "nothing is noted during a skip"


func the_book_survives_a_save() -> String:
	var w := _world()
	Almanac.look(w, defs)
	Almanac.note(w, ["animal:hen"])
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r.world == null:
		return str(r.error)
	if Almanac.known(r.world).size() != Almanac.known(w).size() or not Almanac.knows(r.world, "animal:hen"):
		return "the book should come back as it was"
	for k in Almanac.known(r.world):
		if not Almanac.known(r.world)[k] is int:
			return "days come back as whole numbers"
	return ""


func everything_has_a_name_and_a_picture() -> String:
	var screen := Screen.new()
	screen.defs = defs
	var keys := Almanac.all_keys(defs)
	if keys.size() < 60:
		return "there should be sixty things and more to find: %d" % keys.size()
	for key in keys:
		var k := String(key)
		if screen.label(k) == "" or screen.label(k) == k.get_slice(":", 1) and not k.get_slice(":", 1).contains(" ") and screen.label(k)[0] == screen.label(k)[0].to_lower():
			return "%s has no proper name" % k
		var pic = screen.picture(k)
		if pic == null and k.begins_with("item:") and String(defs.get_def("items", k.get_slice(":", 1)).get("icon", "")) == "":
			continue  # (an item without an icon is words only, as in the pack)
		if pic == null:
			return "%s has no picture" % k
	screen.free()
	return ""
