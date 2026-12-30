extends SceneTree
## 0.57 on the real screen, headless: a pen's sheet says its room and that it's crowded
## (playtest: "clicking a pen should show info about over-capacity"); the progress bar fills at a
## workshop's pace (playtest: the 25% "cuts the time off the end"); every store has a fill bar on
## the map; a cat can be given a name from its sheet.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_herd057_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Livestock := preload("res://sim/systems/livestock.gd")
const Places := preload("res://sim/systems/places.gd")
const Work := preload("res://sim/systems/work.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const PEN_AT := Vector2i(52, 133)

var m
var n := 0
var failed := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	var defs = m.defs
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			var pen: Dictionary = w.add_structure(defs, "pen", PEN_AT)
			for i in 8:
				Livestock.keep(w, defs, "goat", "homestead", PEN_AT + Vector2i(i % 3, i / 3))
			m._open_building(pen)
			var t := _sheet_text()
			check("the pen's sheet says its pasture", "32 of 16 pasture used" in t, t.substr(0, 400))
			check("and that it's over it", "Over its pasture" in t, t.substr(0, 400))
			m.sheet.close()
		8:
			var pc = w.pc_entity()
			var shop: Dictionary = w.add_structure(defs, "workshop", PEN_AT + Vector2i(-6, 0))
			pc.pos = Places.free_beside(w, Rect2i(PEN_AT + Vector2i(-6, 0), Vector2i(2, 2)), PEN_AT + Vector2i(-7, 0))
			Inventory.add(pc.inventory, "poles", 2)
			w.ledger_change("poles", 2)
			pc.skills["crafting"] = 2.0
			Knowledge.learn(w, defs, pc, Knowledge.process_key("make_spindle"), "taught")   # (0.68: a spindle is a learned recipe; this is about the workshop's pace)
			var why: String = Work.start(w, defs, pc, "make_spindle", false)
			check("a craft starts beside the workshop", why == "" and pc.action != null, why)
			if pc.action != null:
				var need: int = Work.labour_seconds(defs, pc, "make_spindle", w)
				pc.action.progress = need / 2
				var p: float = m._progress_of(pc, null)
				check("half its time beside the workshop is half the bar", absf(p - 0.5) < 0.03, "%.3f" % p)
			pc.action = null
		11:
			var store = Places.store(w, defs, w.pc_entity(), Places.area(w, "homestead"))
			m.map_view.draw_built()
			var bars := 0
			for c in m.map_view._built.get_children():
				if c is ColorRect:
					bars += 1
			check("no fill bars on the map (0.58: on the store's sheet)", bars == 0 and store != null, "%d" % bars)
			w.pc_entity().pos = Places.beside(w, defs, store, w.pc_entity().pos)
			m._pack_tab = "store"
			m._open_pack()
			var fb = m.sheet.find_child("FillBar", true, false)
			check("the store's sheet shows how full it is", fb != null and absf(float(fb.get_meta("share")) - m.map_view.fill_share(defs, store)) < 0.001, "%s" % [fb])
			m.sheet.close()
			var share: float = m.map_view.fill_share(defs, store)
			var slots := int(defs.get_def("structures", store.type).storage.slots)
			check("the bar is the share of its kinds taken", absf(share - float(store.storage.size()) / slots) < 0.001, "%.2f" % share)
		14:
			var area := Places.area(w, "homestead")
			var cat = Livestock.keep(w, defs, "cat", "homestead", area.get_center() + Vector2i(0, 3))
			m._open_animal(cat)
			var t := _sheet_text()
			check("your cat's sheet offers a name (0.98: a pet is them)", "Give them a name" in t, t.substr(0, 300))
			m._open_name_animal(cat.id)
			var edit = _find_edit()
			check("with a line to type it", edit != null, "no LineEdit")
			if edit != null:
				edit.text = "Moss"
				var b = _button("Name it")
				if b != null:
					b.pressed.emit()
			check("and it's called that", cat.name == "Moss", cat.name)
			m.sheet.close()
		17:
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _find_edit():
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is LineEdit and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _button(prefix: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd is Button and String(nd.text).begins_with(prefix) and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)
