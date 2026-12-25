extends SceneTree
## 0.64 on the real screen: a stray cat taken in and named is called by its name on the map
## (playtest: "named cats are still 'Stray cat' on the map"), and a line to type in sits above the
## phone's keyboard (playtest: "Keyboard obscures name when typing cat name"): the cat's name, a
## village's, Help's search. the dev PC has no keyboard: `Keyboard.fake` stands in for one.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_small064_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Livestock := preload("res://sim/systems/livestock.gd")
const Places := preload("res://sim/systems/places.gd")
const Keyboard := preload("res://view/keyboard.gd")

const KB := 420.0   # a phone keyboard's height in screen units with its suggestion strip, about (411 x 888 portrait)

var m
var n := 0
var failed := 0
var cat_id := -1
var edit: LineEdit = null
var grey: Button = null
var tapped := 0
const WHY := "You'd need a forge at home, iron to hand and smithing taught before you could do this; none of that is here yet, so it waits."


func _press(b: Control, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = b.get_global_rect().get_center()
	ev.global_position = ev.position
	m.get_viewport().push_input(ev)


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
	var vh: float = m.get_viewport().get_visible_rect().size.y
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			# A stray come for the mice, as Vermin.day brings one, beside the player.
			var Feral = load("res://sim/systems/feral.gd")
			var spot: Vector2i = Places.free_beside(w, Rect2i(w.pc_entity().pos, Vector2i.ONE), w.pc_entity().pos + Vector2i(2, 0))
			var c = Feral._feral_at(w, defs, "cat", spot, spot, -1)
			c.name = "Stray cat"
			c.ai["stray_at"] = "homestead"
			c.ai["stray_until"] = w.time + 7 * 86400
			cat_id = c.id
		10:
			var l = m.map_view._labels.get(cat_id)
			check("the stray is drawn with its name", l != null and l.text == "Stray cat", str(l.text if l != null else null))
			# taken in (as Livestock.tame does), then named from its sheet
			var c = w.entities[cat_id]
			Livestock._lead_away(w, c, "homestead", defs)
			w.record("tamed_animal", [w.pc, c.id], {"animal": "cat", "from": "", "place": "homestead", "lure": ""}, true)
		14:
			var l = m.map_view._labels.get(cat_id)
			check("taken in, it is a cat (not a stray) on the map", l != null and l.text == "Cat", str(l.text if l != null else null))
			check("a kept cat with no name of its own shows none", not bool(m.map_view._label_on.get(cat_id, true)))
			m._open_name_animal(cat_id)
			edit = _find_edit()
			check("the name sheet has a line to type in", edit != null)
		16:
			if edit != null:
				edit.text = "Moss"
				var b = _button("Name it")
				if b != null:
					b.pressed.emit()
		20:
			var l = m.map_view._labels.get(cat_id)
			check("named, the map calls it Moss", l != null and l.text == "Moss", str(l.text if l != null else null))
			check("and shows its name", bool(m.map_view._label_on.get(cat_id, false)))
			var t := _sheet_text()
			check("its sheet is Moss's", t.contains("Moss"), t.substr(0, 200))
			# an older world's named cat (saved with its name): drawn fresh, it is called by it
			m.map_view._labels[cat_id].text = "Stray cat"
			if m.map_view.has_method("refresh_names"):
				m.map_view.refresh_names()
			check("a stale label is set right on the hour's refresh", m.map_view._labels[cat_id].text == "Moss", m.map_view._labels[cat_id].text)
			m.sheet.close()
		# --- the keyboard ------------------------------------------------------------------------
		24:
			Keyboard.fake = KB
			m._open_animal(w.entities[cat_id])   # (from its sheet, as the player does)
			m._open_name_animal(cat_id)
			edit = _find_edit()
		26:
			check("no keyboard till the line has the focus", _foot() > vh - KB, "foot %.0f" % _foot())
			if edit != null:
				edit.grab_focus()
		32:
			check("typing the cat's name, the sheet stands above the keyboard", _foot() <= vh - KB + 1.0, "foot %.0f of %.0f" % [_foot(), vh - KB])
			check("and the line is in sight above it", edit != null and edit.get_global_rect().end.y <= vh - KB and edit.get_global_rect().position.y >= 0.0 and edit.is_visible_in_tree(),
					"%s, the keyboard from %.0f" % [str(edit.get_global_rect() if edit != null else null), vh - KB])
			check("the sheet's top is on the screen", m.sheet.top_edge() >= 0.0, "%.0f" % m.sheet.top_edge())
			edit.release_focus()
		36:
			check("the keyboard put away, the sheet sits down again", _foot() > vh - KB + 100.0, "foot %.0f" % _foot())
			m.sheet.close()
			m._open_rename("homestead")
			edit = _find_edit()
			if edit != null:
				edit.grab_focus()
		42:
			check("renaming the village: the line above the keyboard", edit != null and edit.get_global_rect().end.y <= vh - KB and _foot() <= vh - KB + 1.0,
					"%s foot %.0f" % [str(edit.get_global_rect() if edit != null else null), _foot()])
			if edit != null:
				edit.release_focus()
			m.sheet.close()
			m.help_screen.open()
		44:
			m.help_screen._search.grab_focus()
		48:
			var page: Control = m.help_screen._page_scroll
			check("Help's search: the page stands above the keyboard", page.get_global_rect().end.y <= vh - KB + 1.0, "%.0f" % page.get_global_rect().end.y)
			check("and the search box is in sight", m.help_screen._search.get_global_rect().end.y <= vh - KB)
			m.help_screen._search.release_focus()
		52:
			var page: Control = m.help_screen._page_scroll
			check("put away, the page reaches down again", page.get_global_rect().end.y > vh - KB + 100.0, "%.0f" % page.get_global_rect().end.y)
			m.help_screen.hide()
			Keyboard.fake = -1.0
		# --- a greyed button's hold card (playtest: "hold for more text doesn't work if the button
		# is disabled") ---------------------------------------------------------------------------
		54:
			m.sheet.open("Greyed")
			grey = m.sheet.action("Something you can't do yet", WHY, false, func(): tapped += 1, "And more besides, said only in the card.")
			m.sheet.fit()
		60:
			check("the greyed button is still disabled (and counted so)", grey != null and grey.disabled)
			# 0.91: a greyed row lives in the sheet's red fold ("Can't do now"): opened, as a player would
			for h in m.sheet._rows.get_children():
				if h is Button and h.has_meta("fold") and not bool(h.get_meta("fold_open", false)):
					h.pressed.emit()
			_press(grey, true)
		64:
			check("a tap's worth of holding shows nothing yet", not m.sheet._detail.visible)
		100:
			check("held, a greyed button opens its card", m.sheet._detail.visible and m.sheet._detail_title.text == "Something you can't do yet"
					and m.sheet._detail_body.text.contains("only in the card"), "%s / %s" % [m.sheet._detail.visible, m.sheet._detail_title.text])
			_press(grey, false)
		104:
			check("and its tap still does nothing", tapped == 0, str(tapped))
			m.sheet._detail.visible = false
			_press(grey, true)
		108:
			_press(grey, false)   # a quick tap
		150:
			check("a quick tap on it opens no card and does nothing", not m.sheet._detail.visible and tapped == 0)
			m.sheet.close()
		152:
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _foot() -> float:   # where the sheet's panel ends on the screen
	return m.sheet._panel.get_global_rect().end.y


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
	return " | ".join(out)
