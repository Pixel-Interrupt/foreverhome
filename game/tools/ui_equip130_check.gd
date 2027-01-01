extends SceneTree
## 1.3: the designer's later notes on 1.2.1 (2026-12-26), on the real screen, headless, on any world
## (an empty dir founds one):
##  1. belt_swap: a good leather belt worn over a plain one shows as the good one in the belt slot,
##     with the plain one under Carried; put the good one in a store and the plain one is worn, in
##     the slot (it was drawn plain whatever was worn, and the slot went empty).
##  2. axe_equip: Equip on a second axe of the same kind says why each place is taken, in plain
##     sight, rather than only a closed "Can't do now"; another grade of it can go in hand.
##  3. transport_slot: the handcart or sumpter pack that counts sits in a Transport slot, not under
##     Carried (a second one stays there); with none, the slot shows empty; its row puts it down.
##  4. unequip_gap: Unequip on a row of the open Equipped fold redraws the Pack with no blank space at
##     the list's top (the designer saw the fold's height left empty above the rows).
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_equip130_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Belt := preload("res://sim/systems/belt.gd")
const Pouch := preload("res://sim/systems/pouch.gd")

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
	if m.world == null or m._booting:
		return false
	var w = m.world
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
		8:
			_belt_a()
		12:
			_belt_b()
		16:
			_axe()
		18:
			_transport()
		22:
			_gap_a()
		40:
			_gap_b()
		60:
			_gap_c()
		64:
			_gap_d()
		90:
			_gap_e()
		100:
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _buttons() -> Array:
	return m.sheet.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not _going(b))


## A row of a sheet closed this frame (freed at its end) is not on the sheet.
func _going(nd: Node) -> bool:
	while nd != null and nd != m.sheet:
		if nd.is_queued_for_deletion():
			return true
		nd = nd.get_parent()
	return false


func _texts(b: Button) -> String:
	var t := String(b.text)
	for l in b.find_children("*", "Label", true, false):
		t += " " + String(l.text)
	return t


func _sheet_text() -> String:
	var t := ""
	for l in m.sheet.find_children("*", "", true, false):
		if (l is Label or l is Button or l is RichTextLabel) and l.is_visible_in_tree() and not _going(l) and String(l.text) != "":
			t += String(l.text) + " | "
	return t


## The pack's text between the belt slot and the end of Carried: "Leather belt · belt" or "Empty · belt".
func _belt_slot(t: String) -> String:
	for part in t.split(" | "):
		if part.ends_with("· belt"):
			return part
	return ""


func _carried(t: String) -> String:
	var at := t.find("Carried")
	return t.substr(at) if at >= 0 else ""


func _strip(pc, item: String) -> void:
	for i in range(pc.inventory.size() - 1, -1, -1):
		if String(pc.inventory[i].item) == item:
			pc.inventory.remove_at(i)


func _belt_a() -> void:
	var w = m.world
	var pc = w.pc_entity()
	for b in Belt.belts(m.defs):
		_strip(pc, String(b))
	pc.ai.erase("wear")
	# the designer's own case (their world: one belt, the good one they sewed): it was drawn plain in the
	# slot and listed again under Carried with Equip, so it looked like two
	Inventory.add(pc.inventory, "leather_belt", 1, 0.0, 1)
	w.ledger_change("leather_belt", 1)
	m._pack_tab = "pack"
	m.sheet._open_folds["Pack & Storage|pack:equipped"] = true   # (the Equipped fold open, as the designer had it)
	m._open_pack()
	var t := _sheet_text()
	print("  one good belt: slot '%s'; %s" % [_belt_slot(t), _carried(t).substr(0, 200)])
	check("belt_swap: a good belt alone is in the slot as the good one", _belt_slot(t).begins_with("Good leather belt"), _belt_slot(t))
	check("belt_swap: ...and not listed again under Carried", not _carried(t).contains("leather belt") and not _carried(t).contains("Leather belt"), _carried(t).substr(0, 200))
	check("belt_swap: its row in the pack says worn", m._held_mark(pc, "leather_belt", 1) == " · worn" and m._held_mark(pc, "leather_belt", 0) == "", "%s / %s" % [m._held_mark(pc, "leather_belt", 1), m._held_mark(pc, "leather_belt", 0)])
	# two belts: the plain one worn first (the biggest carried, the best grade of it: the good one)
	Inventory.add(pc.inventory, "leather_belt", 1, 0.0, 0)
	w.ledger_change("leather_belt", 1)
	m._command({"type": "wear", "item": "leather_belt", "q": 0})
	m._open_pack()
	t = _sheet_text()
	print("  plain worn of two: slot '%s'; %s" % [_belt_slot(t), _carried(t).substr(0, 200)])
	check("belt_swap: the plain one chosen is in the slot, the good one under Carried", _belt_slot(t).begins_with("Leather belt") and _carried(t).contains("Good leather belt"), "%s / %s" % [_belt_slot(t), _carried(t).substr(0, 200)])
	m._command({"type": "wear", "item": "leather_belt", "q": 1})
	m._open_pack()
	t = _sheet_text()
	print("  good worn of two: slot '%s'; %s" % [_belt_slot(t), _carried(t).substr(0, 200)])
	check("belt_swap: the good one worn swaps: in the slot, the plain one under Carried", _belt_slot(t).begins_with("Good leather belt") and _carried(t).contains("Leather belt") and not _carried(t).contains("Good leather belt"), "%s / %s" % [_belt_slot(t), _carried(t).substr(0, 200)])


func _belt_b() -> void:
	var w = m.world
	var pc = w.pc_entity()
	# the good one put in a store (as the pack's Store does: by item and grade)
	var box: Array = []
	Inventory.move(pc.inventory, box, "leather_belt", 1, 1)
	m._open_pack()
	var t := _sheet_text()
	print("  good stored: slot '%s'; %s" % [_belt_slot(t), _carried(t).substr(0, 200)])
	check("belt_swap: the good one stored, the plain one is worn, in the slot", _belt_slot(t).begins_with("Leather belt") and not _carried(t).contains("eather belt"), "%s / %s" % [_belt_slot(t), _carried(t).substr(0, 200)])
	# a good pouch is drawn as itself too
	for p in Pouch.pouches(m.defs):
		_strip(pc, String(p))
	Inventory.add(pc.inventory, "hide_purse", 1, 0.0, 1)
	w.ledger_change("hide_purse", 1)
	check("belt_swap: a good purse worn reads as good", Pouch.worn(m.defs, pc) == "hide_purse" and Pouch.worn_q(m.defs, pc) == 1 and m._held_mark(pc, "hide_purse", 1) == " · worn", "%s %d" % [Pouch.worn(m.defs, pc), Pouch.worn_q(m.defs, pc)])


func _find(words: String) -> Button:
	for b in _buttons():
		if _texts(b).contains(words):
			return b
	return null


func _axe() -> void:
	var w = m.world
	var pc = w.pc_entity()
	for t in ["axe"]:
		_strip(pc, t)
	# the designer's: a fine axe in hand and as the tool, a good one carried
	Inventory.add(pc.inventory, "axe", 1, 0.0, 2)
	Inventory.add(pc.inventory, "axe", 1, 0.0, 1)
	w.ledger_change("axe", 2)
	m._command({"type": "equip_tool", "item": "axe"})
	m._command({"type": "wield", "item": "axe", "q": 2})
	m._open_equip_choice("axe", 1)
	var tool_b := _find("As a tool")
	var hand_b := _find("As a weapon")
	print("  good axe: tool '%s' %s; hand '%s' %s; sheet %s" % [_texts(tool_b) if tool_b else "-", tool_b.disabled if tool_b else "-", _texts(hand_b) if hand_b else "-", hand_b.disabled if hand_b else "-", _sheet_text().substr(0, 300)])
	check("axe_equip: the tool place shows, greyed, saying the fine one is the tool already", tool_b != null and tool_b.disabled and _texts(tool_b).contains("fine iron axe is your tool already"), _texts(tool_b) if tool_b else "not shown")
	check("axe_equip: the good one can go in hand, in place of the fine one", hand_b != null and not hand_b.disabled and _texts(hand_b).contains("in place of the fine iron axe"), _texts(hand_b) if hand_b else "not shown")
	check("axe_equip: nothing folded away", _find("Can't do now") == null, _sheet_text().substr(0, 300))
	m._open_equip_choice("axe", 2)
	hand_b = _find("As a weapon")
	check("axe_equip: the fine one in hand already says so, in sight", hand_b != null and hand_b.disabled and _texts(hand_b).contains("in your hand already"), _texts(hand_b) if hand_b else "not shown")
	m._open_equip_choice("axe", 1)
	hand_b = _find("As a weapon")
	if hand_b != null:
		hand_b.pressed.emit()
	var h: Dictionary = load("res://sim/systems/arms.gd").hand(m.defs, pc, "melee")
	check("axe_equip: In hand puts the good one in hand", String(h.get("item", "")) == "axe" and int(h.get("q", 0)) == 1, str(h))
	m.sheet.close()


func _slot(t: String, role: String) -> String:
	for part in t.split(" | "):
		if part.ends_with("· " + role):
			return part
	return ""


func _transport() -> void:
	var w = m.world
	var pc = w.pc_entity()
	for c in ["handcart", "sumpter_pack"]:
		_strip(pc, c)
	m._pack_tab = "pack"
	m.sheet._open_folds["Pack & Storage|pack:equipped"] = true
	m._open_pack()
	var t := _sheet_text()
	check("transport_slot: with no cart the Transport slot shows empty", _slot(t, "transport") == "Empty · transport", _slot(t, "transport"))
	Inventory.add(pc.inventory, "handcart", 1, 0.0, 0)
	Inventory.add(pc.inventory, "sumpter_pack", 1, 0.0, 0)
	w.ledger_change("handcart", 1)
	w.ledger_change("sumpter_pack", 1)
	m._open_pack()
	t = _sheet_text()
	print("  carts: slot '%s'; %s" % [_slot(t, "transport"), _carried(t).substr(0, 200)])
	check("transport_slot: the handcart (the one that counts) is in the slot", _slot(t, "transport") == "Handcart · transport", _slot(t, "transport"))
	check("transport_slot: ...not under Carried, where the sumpter pack stays", not _carried(t).contains("Handcart") and _carried(t).contains("Sumpter pack"), _carried(t).substr(0, 200))
	var verb: Button = null   # (the Drop beside the slot's row: the nearest Drop whose row holds the words)
	for b in _buttons():
		if String(b.text) != "Drop" or verb != null:
			continue
		var up: Node = b.get_parent()
		for i in 3:
			if up == null:
				break
			var hit := false
			for l in up.find_children("*", "", true, false):
				if (l is Label or l is Button) and String(l.text).contains("Handcart · transport"):
					hit = true
			if hit:
				verb = b
				break
			up = up.get_parent()
	check("transport_slot: its row puts it down (Drop away from a store)", verb != null, _sheet_text().substr(0, 400))
	if verb != null:
		verb.pressed.emit()
	m._open_pack()
	t = _sheet_text()
	check("transport_slot: dropped, the sumpter pack takes the slot", Inventory.count(pc.inventory, "handcart") == 0 and _slot(t, "transport") == "Sumpter pack · transport" and not _carried(t).contains("Sumpter pack"), "%s / %s" % [_slot(t, "transport"), _carried(t).substr(0, 200)])
	m.sheet.close()


# --- unequip_gap -------------------------------------------------------------------------------

func _gap_report(tag: String) -> float:
	var rows: VBoxContainer = m.sheet._rows
	var top := rows.get_global_rect().position.y
	var first := INF
	var pads := []
	for c in rows.get_children():
		if c.is_queued_for_deletion() or not c.visible:
			continue
		if c.get_child_count() == 0 and c.mouse_filter == Control.MOUSE_FILTER_IGNORE and not (c is Label):
			pads.append(int(c.custom_minimum_size.y))
			continue
		first = minf(first, c.get_global_rect().position.y)
	var scr: ScrollContainer = m.sheet._scroll
	var gap := first - scr.get_global_rect().position.y
	print("  %s: rows top %d, first row at %d below the list's top, scroll %d, pads %s, fold %s, list %dx%d at %d, viewport %s, anchor %s" % [tag, int(top), int(gap), scr.scroll_vertical, str(pads), str(m.sheet._open_folds.get("Pack & Storage|pack:equipped", false)), int(scr.size.x), int(scr.size.y), int(scr.get_global_rect().position.y), str(m.get_viewport().get_visible_rect().size), str(m.sheet._anchor)])
	return gap


func _gap_a() -> void:   # a pack like the designer's: worn clothes, the axe, and three things carried
	root.size = Vector2i(411, 959)   # (the phone's shape, as the screen lays it out: the headless window is square)
	var w = m.world
	var pc = w.pc_entity()
	for st in pc.inventory.duplicate():
		var d: Dictionary = m.defs.get_def("items", st.item)
		if not ("clothing" in d.get("tags", [])):
			w.ledger_change(String(st.item), -int(st.qty))
			pc.inventory.erase(st)
	for it in [["axe", 1, 2], ["charcoal", 10, 0], ["sumpter_pack", 1, 0], ["shield", 1, 0]]:
		Inventory.add(pc.inventory, it[0], it[1], 0.0, it[2])
		w.ledger_change(it[0], it[1])
	print("  pack: %s" % str(pc.inventory.map(func(st): return "%s x%d" % [st.item, st.qty])))
	m._command({"type": "equip_tool", "item": "axe"})
	m._command({"type": "wield", "item": "axe", "q": 2})
	m._pack_tab = "pack"
	m.sheet._open_folds["Pack & Storage|pack:equipped"] = true
	m._open_pack()


func _gap_b() -> void:
	_gap_report("before")
	var press: Button = null   # the Unequip beside the axe in hand
	for b in _buttons():
		if String(b.text) != "Unequip":
			continue
		for l in b.get_parent().get_children():
			if l is Label and String(l.text).contains("axe · in hand"):
				press = b
	check("unequip_gap: the axe in hand has its Unequip", press != null, _sheet_text().substr(0, 300))
	if press != null:
		m.sheet._note_press(press)
		press.pressed.emit()


func _gap_c() -> void:
	var gap := _gap_report("after")
	check("unequip_gap: after Unequip, no blank space above the Pack's rows", gap < 40.0, "%d px blank at the top" % int(gap))
	check("unequip_gap: ...and the list doesn't jump to the tool's row (the Equipped header stays in sight)", absf(gap) < 60.0 and m.sheet._scroll.scroll_vertical < 60, "the list's top %d px off, scrolled %d" % [int(gap), m.sheet._scroll.scroll_vertical])
	check("unequip_gap: a row's key keeps the x of a word, drops a count's", m.sheet._anchor_key("Fine iron axe · in hand") == "Fine iron axe" and m.sheet._anchor_key("Berries x6") == "Berries" and m.sheet._anchor_key("Flax ×3") == "Flax", "%s / %s" % [m.sheet._anchor_key("Fine iron axe · in hand"), m.sheet._anchor_key("Berries x6")])


func _gap_d() -> void:   # then the fold closed, as the designer's screen shows it
	var head: Button = null
	for b in _buttons():
		if _texts(b).begins_with("Equipped"):
			head = b
	check("unequip_gap: the Equipped fold's header", head != null, _sheet_text().substr(0, 200))
	if head != null:
		m.sheet._note_press(head)
		head.pressed.emit()


func _gap_e() -> void:
	var gap := _gap_report("fold closed")
	check("unequip_gap: closing the fold after, no blank space above the rows", gap < 40.0, "%d px blank at the top" % int(gap))
	m.sheet.close()
