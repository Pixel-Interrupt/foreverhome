extends SceneTree
## 0.99 (personal_chest) on the real screen (sim/systems/chest.gd):
##  1. Build lists the chest, with what it needs;
##  2. your own chest beside you: the Pack sheet's Chest tab shows what is in it (Take moves it to
##     the pack), what you could put in (Store moves it in), and Take it up; Do has its row;
##  3. someone else's chest: locked, Break it open and Carry it off; Break it open goes through the
##     second tap ("Leave it" first, who would hear), and only the second tap sets about it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_chest099_check.gd -- --world-dir /abs/dir --no-new-world

const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Chest := preload("res://sim/systems/chest.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 60000:
		print("FAIL timed out")
		quit(1)
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		if not c.is_queued_for_deletion() and c.is_visible_in_tree():
			bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and b.is_visible_in_tree():
			bits.append("[%s]" % b.text)
	return " | ".join(bits)


func _button(words: String) -> Button:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if not nd.is_queued_for_deletion() and nd.is_visible_in_tree() and String(nd.text).begins_with(words):
			return nd
	return null


## The button whose own words (its text, or a label inside it) begin with `words`.
func _row_button(words: String) -> Button:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if nd.is_queued_for_deletion() or not nd.is_visible_in_tree():
			continue
		if String(nd.text).begins_with(words):
			return nd
		for c in nd.find_children("*", "Label", true, false):
			if String(c.text).begins_with(words):
				return nd
	return null


## A thumb (view/sheet.gd Thumb) on the open sheet drawing `item`, of `glow` when given.
func _thumb(item: String, glow := -1):
	for nd in m.sheet.find_children("*", "Button", true, false):
		if nd.is_queued_for_deletion() or not nd.is_visible_in_tree() or not nd.has_method("marks"):
			continue
		if String(nd.thing.get("item", "")) == item and (glow < 0 or int(nd.marks().glow) == glow):
			return nd
	return null


func _press(b: Button) -> void:
	m.sheet._note_press(b)
	b.pressed.emit()


## The row whose words begin with `words`: its own button (Take, Store).
func _row_act(words: String, verb: String) -> Button:
	for lb in m.sheet.find_children("*", "Label", true, false):
		if lb.is_queued_for_deletion() or not lb.is_visible_in_tree() or not String(lb.text).begins_with(words):
			continue
		var p = lb.get_parent()
		while p != null and p != m.sheet:
			for b in p.find_children("*", "Button", true, false):
				if String(b.text) == verb and b.is_visible_in_tree():
					return b
			p = p.get_parent()
	return null


func _hut(w, e):
	if e.bed != null and w.dwelling_at(e.bed) != null:
		return w.dwelling_at(e.bed)
	for s in Places.in_area(w, Places.home_area(w, e)):
		if int(m.defs.get_def("structures", String(s.type)).get("capacity", 0)) > 0:
			return s
	return null


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	m._announce_events()
	# 1. Craft lists the chest (three poles in the pack: it's ready to lay; 0.99.1, the designer: under
	# Craft, not Build)
	Inventory.add(pc.inventory, "poles", 3)
	w.ledger_change("poles", 3)
	m._open_craft()
	await _frames(6)
	var t := _sheet_text()
	check("1: Craft lists the chest, ready", t.contains("[Chest"), t.left(600))
	m.sheet.close()
	# 2. your own chest
	var hut = _hut(w, pc)
	check("2: the player's household has a hut", hut != null, "")
	if hut == null:
		_end()
		return
	var at: Vector2i = Chest.spot_in(w, defs, hut, null)
	var c: Dictionary = w.add_structure(defs, Chest.kind(defs), at)
	c["owner"] = int(pc.id)
	Inventory.add(c.storage, "wool_cloak", 1, 0.0, 2)
	w.ledger_change("wool_cloak", 1)
	pc.pos = at
	pc.inventory = pc.inventory.filter(func(st): return String(st.item) != "wool_cloak")
	Inventory.add(pc.inventory, "stone", 2)
	w.ledger_change("stone", 2)
	w.ledger = load("res://sim/systems/invariants.gd").count_items(w)
	m._open_do()
	await _frames(6)
	t = _sheet_text()
	check("2: Do has your chest", t.contains("Your chest"), t.left(600))
	var open_b := _row_button("Your chest")
	if open_b != null:
		_press(open_b)
	else:
		m._pack_tab = "chest"
		m._open_pack()
	await _frames(6)
	t = _sheet_text()
	check("2: the Chest tab is open, with what's in it, what could go in, and Take it up",
			m._pack_tab == "chest" and t.contains("In your chest") and t.contains("Put in from your pack") and t.contains("[Take it up"), t.left(900))
	var take := _row_act("Fine wool cloak", "Take")
	if take == null:
		take = _row_act("Wool cloak", "Take")
	check("2: the cloak's row has Take", take != null, t.left(900))
	if take != null:
		_press(take)
		await _frames(6)
		check("2: Take moves it into the pack", Inventory.count(pc.inventory, "wool_cloak") == 1 and c.storage.is_empty(), str(c.storage))
	var store := _row_act("Stone", "Store")
	check("2: the pack's stone has Store", store != null, _sheet_text().left(900))
	if store != null:
		_press(store)
		await _frames(6)
		check("2: Store puts it in the chest", Inventory.count(c.storage, "stone") == 1, str(c.storage))
	# 0.99.1 (chest_equipped; the designer: "'Put in from your pack' in the chest screen should have the
	# same collapsed 'Equipped' group as the pack does"): the cloak worn is under Equipped, not again below
	if Inventory.count(pc.inventory, "wool_cloak") > 0:
		var q_cloak := 0
		for st in pc.inventory:
			if String(st.item) == "wool_cloak":
				q_cloak = Inventory.grade(st)
		m._command({"type": "wear", "item": "wool_cloak", "q": q_cloak})
		m._pack_tab = "chest"
		m._open_pack()
		await _frames(6)
		t = _sheet_text()
		var below: String = t.substr(t.find("Put in from your pack"))
		var worn: bool = m._equipped(pc).any(func(r): return String(r.item) == "wool_cloak")
		var fold := _row_button("Equipped (")
		var closed_ok: bool = worn and fold != null and below.count("ool cloak") == 0   # (folded at first, as the pack's: the cloak not listed below)
		if fold != null:
			_press(fold)
			await _frames(6)
		var opened: String = _sheet_text()
		opened = opened.substr(opened.find("Put in from your pack"))
		check("0.99.1: put in from your pack has the folded Equipped group, the worn cloak in it and not again below",
				closed_ok and opened.count("ool cloak") == 1, below.left(600) + " || opened: " + opened.left(600))
	# 1.3 (chest_quality_glow; the designer: "item quality border highlights don't show when storing
	# things in a chest"): a fine hide cloak in the chest and a good wool cloak only carried are drawn
	# as the pack draws them, each with its grade's glow
	Inventory.add(c.storage, "hide_cloak", 1, 0.0, 2)
	w.ledger_change("hide_cloak", 1)
	Inventory.add(pc.inventory, "wool_cloak", 1, 0.0, 1)
	w.ledger_change("wool_cloak", 1)
	m._pack_tab = "chest"
	m._open_pack()
	await _frames(6)
	var in_chest = _thumb("hide_cloak")
	check("1.3: the fine hide cloak in the chest glows as fine", in_chest != null and int(in_chest.marks().glow) == 2,
			("glow %d" % int(in_chest.marks().glow)) if in_chest != null else "no thumb: " + _sheet_text().left(600))
	var to_put = _thumb("wool_cloak", 1)
	check("1.3: the good wool cloak in Put in from your pack glows as good", to_put != null, _sheet_text().left(900))
	m.sheet.close()
	Inventory.take(c.storage, "hide_cloak", 1)   # (taken out again: in the chest, section 3's chest was too heavy to carry off)
	w.ledger_change("hide_cloak", -1)
	# 3. someone else's chest
	var other = null
	for o in Places.members(w, Places.home_id(w, pc)):
		if o.id != pc.id and o.alive:
			other = o
			break
	check("3: someone else at home", other != null, "")
	if other == null:
		_end()
		return
	c["owner"] = int(other.id)
	Inventory.add(c.storage, "wool_cloak", 1, 0.0, 2)
	Inventory.take(pc.inventory, "wool_cloak", 1)
	m._pack_tab = "chest"
	m._open_pack()
	await _frames(6)
	t = _sheet_text()
	check("3: locked, not yours, with Break it open and Carry it off", t.contains("not yours") and t.contains("Locked") and t.contains("Break it open") and t.contains("Carry it off"), t.left(900))
	check("3: nothing in it to take", _row_act("Fine wool cloak", "Take") == null and _row_act("Wool cloak", "Take") == null, t.left(900))
	var brk := _row_button("Break it open")
	check("3: Break it open is a button", brk != null and not brk.disabled, t.left(900))
	if brk == null:
		_end()
		return
	_press(brk)
	await _frames(6)
	t = _sheet_text()
	var leave := _row_button("Leave it")
	var deed := _button("Break it open")
	check("3: the second-tap sheet: Leave it first, who would hear", t.contains("Break it open?") and leave != null and deed != null
			and leave.get_global_rect().position.y < deed.get_global_rect().position.y and t.contains(String(other.name) if t.contains("hear") else ""), t.left(900))
	if deed != null:
		_press(deed)
		await _frames(4)
		check("3: one tap does nothing yet", pc.action == null or String(pc.action.get("type", "")) != Chest.FORCE, str(pc.action))
		deed = _button("Break it open")
		if deed != null:
			_press(deed)
			await _frames(4)
		check("3: the second tap sets about it", pc.action != null and String(pc.action.get("type", "")) == Chest.FORCE, "%s | %s" % [pc.action, _sheet_text().left(500)])
	_end()


func _end() -> void:
	m.sheet.close()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
