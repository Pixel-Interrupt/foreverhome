extends SceneTree
## The Lead sheet (slice 6) through the real screen, headless. 0.79: companies are gone: no menu
## button and no talk-sheet row to found one or ask to join one; the sheet of a group the player
## belongs to lists its members with their loyalty and nothing to order them about; when someone
## else leads it, it says who and offers Leave. tests/test_ui_groups.py runs it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_groups_check.gd -- --world-dir /abs/dir

const Groups := preload("res://sim/systems/groups.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Tiers := preload("res://sim/systems/tiers.gd")

var m
var n := 0
var failed := 0
var hale
var tamsin


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _person(name: String):
	for id in m.world.entity_ids():
		var e = m.world.entities[id]
		if e.kind == "person" and e.name == name:
			return e
	return null


## The list's rows, a grid's cells counted as rows (1.3, talk_sheet_redo: Talk's asks two to a line).
func _row_items() -> Array:
	var out := []
	for c in m.sheet._rows.get_children():
		if c is GridContainer:
			out.append_array(c.get_children())
		else:
			out.append(c)
	return out


func _sheet_text() -> String:
	var out := PackedStringArray()
	for c in _row_items():
		if c is Label or c is Button:
			out.append(c.text)
		else:
			for cc in c.get_children():
				if cc is Label or cc is Button:
					out.append(cc.text)
	return "\n".join(out)


func _button(text_start: String) -> Button:
	for c in _row_items():
		if c is Button and c.text.begins_with(text_start):
			return c
	return null


func _press(text_start: String) -> bool:
	var b := _button(text_start)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	return true


func _layout_ok() -> String:
	var view: Vector2 = m.sheet.get_viewport_rect().size
	var p: Control = m.sheet._panel
	var r: Rect2 = p.get_global_rect()
	if r.position.y < 0.0 or r.end.y > view.y + 0.5 or r.end.x > view.x + 0.5:
		return "panel %s outside the %s viewport" % [r, view]
	for c in m.sheet._rows.get_children():
		if c is Label and (c.autowrap_mode == TextServer.AUTOWRAP_OFF or c.size.x > p.size.x):
			return "label '%s' doesn't wrap or overflows (%s > %s)" % [c.text.substr(0, 30), c.size.x, p.size.x]
		if c is Button and c.custom_minimum_size.y < 44.0:
			return "button '%s' is only %s px tall" % [c.text, c.custom_minimum_size.y]
	return ""


func _process(_delta: float) -> bool:
	n += 1
	var w = m.world
	var pc = w.pc_entity()
	match n:
		3:
			hale = _person("Hale")
			tamsin = _person("Tamsin")
			check("the cast is here", hale != null and tamsin != null)
			m._open_menu()
			check("the menu has no group button with no group", not m.menu.lead_button.visible)
			m.menu.hide()
			hale.pos = pc.pos + Vector2i(1, 0)
			hale.action = null
			Social.form(w, "friend", pc.id, hale.id)
			w.opinions[Vector2i(hale.id, pc.id)] = 100.0
			pc.skills["social"] = 20.0
			w.entities[pc.id].inventory.append({"item": "coin", "qty": 50, "spoil": 0.0})
			w.ledger_change("coin", 50)
			m._open_talk(hale)
		5:
			var text := _sheet_text()
			check("a friend's talk sheet offers no company, however well placed you are", not "Found a company" in text and _button("Found") == null and _button("Ask to join") == null, text)
			check("it fits the screen", _layout_ok() == "", _layout_ok())
			m.sheet.close()
			# A group of the player's that isn't a trip's band (none can be made in play now: set up by hand).
			var g = Groups._new_group(w, m.defs, "trip", "Wren's band", null)
			Groups._bind(w, m.defs, pc, g, true)
			Groups._bind(w, m.defs, hale, g, false)
			Groups._bind(w, m.defs, tamsin, g, false)
			w._home_cache = {}
			tamsin.pos = Places.area(w, "brackenford").get_center()
			Tiers.demote(w, m.defs, tamsin)
			m._refresh_menu()
			check("the menu button names the group", m.menu.lead_button.visible and m.menu.lead_button.text == "Wren's band", m.menu.lead_button.text)
			m._open_lead()
		7:
			var text := _sheet_text()
			check("the Lead sheet lists the members with their loyalty and where they are", m.sheet._title.text == "Wren's band" and "Hale" in text and "right here" in text and ("loyal" in text or "devoted" in text) and "Tamsin" in text and "tiles" in text, text)
			check("nothing to order them about", _button("Assign") == null and _button("Summon") == null and _button("Expel") == null and _button("Ask") == null and not "Invite" in text, text)
			check("it fits the screen", _layout_ok() == "", _layout_ok())
			m.sheet.close()
			# Hale takes over: the sheet shows who leads now and offers Leave.
			var g = Groups.group_of(w, pc)
			Groups._make_leader(w, m.defs, g, hale, pc, "coup")
			m._open_lead()
		9:
			var text := _sheet_text()
			check("when Hale leads, the sheet says so and offers Leave", "Hale leads now" in text and _button("Leave Wren's band") != null, text)
			check("it fits the screen", _layout_ok() == "", _layout_ok())
			check("Leave takes the player out", _press("Leave Wren's band"))
		11:
			check("the player is in no group, at home as before", Groups.group_of(w, pc) == null and Places.home_id(w, pc) != "", "%s" % [Groups.group_of(w, pc)])
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false
