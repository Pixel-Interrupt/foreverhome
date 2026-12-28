extends SceneTree
## The Trade sheet (Slice 5) through the real screen, headless: the talk sheet offers Trade
## beside a villager; the sheet lists the pack against their pack and store with their
## valuations; adding to each side moves the verdict; Offer sends the trade and the goods
## move; a stingy table is refused in words and the sheet stays open.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_trade_check.gd -- --world-dir /abs/dir

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

var m
var n := 0
var failed := 0
var orrin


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


## Every label's and button's text in the sheet, in order (0.62: the pinned rows over the list first).
## The pinned rows and the list's, a grid's cells counted as rows (1.3, talk_sheet_redo: Talk's asks two to a line).
func _row_items() -> Array:
	var out := []
	for c in m.sheet._pinned.get_children() + m.sheet._rows.get_children():
		if c is GridContainer:
			out.append_array(c.get_children())
		else:
			out.append(c)
	return out


func _sheet_text() -> String:
	var out := PackedStringArray()
	for c in _row_items():
		if c.is_queued_for_deletion():
			continue
		if c is Label or c is Button:
			out.append(c.text)
		else:
			for cc in c.get_children():
				if cc is Label or cc is Button:
					out.append(cc.text)
		if c is Button and c.has_meta("inside"):   # 0.82: a row's lines are inside its button
			out.append(String(c.get_meta("inside")))
	return "\n".join(out)


func _press(text_start: String) -> bool:
	for c in _row_items():
		if c is Button and c.text.begins_with(text_start) and not c.disabled:
			c.pressed.emit()
			return true
	return false


## The "+" or "−" on the counter row whose label starts with `row_start`.
func _press_in_row(row_start: String, button: String) -> bool:
	for c in m.sheet._rows.get_children():
		if c is HBoxContainer and c.find_children("*", "Label", false, false).any(func(l): return l.text.begins_with(row_start)):  # an icon may come first
			for cc in c.get_children():
				if cc is Button and cc.text == button and not cc.disabled:
					cc.pressed.emit()
					return true
	return false


## 0.62: how many of a row's thing are on the table (the number between its − and +), or -1.
func _count_in_row(row_start: String) -> int:
	for c in m.sheet._rows.get_children():
		if c is HBoxContainer and not c.is_queued_for_deletion() and c.find_children("*", "Label", false, false).any(func(l): return l.text.begins_with(row_start)):
			for cc in c.get_children():
				if cc.has_meta("count"):
					return int(cc.get_meta("count"))
	return -1


## Nothing clipped: the panel inside the viewport, labels wrapping, buttons thumb-sized.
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
		if c is HBoxContainer:
			for cc in c.get_children():
				if cc is Button and cc.custom_minimum_size.y < 44.0:
					return "button '%s' is only %s px tall" % [cc.text, cc.custom_minimum_size.y]
	return ""


func _process(_delta: float) -> bool:
	n += 1
	var w = m.world
	var pc = w.pc_entity()
	match n:
		3:
			orrin = _person("Orrin")
			check("the cast is here", orrin != null)
			pc.pos = orrin.pos + Vector2i(1, 0) if w.map.walkable(orrin.pos + Vector2i(1, 0)) else orrin.pos + Vector2i(-1, 0)
			orrin.action = null
			Inventory.add(pc.inventory, "roots", 6)
			w.ledger_change("roots", 6)
			m._open_talk(orrin)
			var text := _sheet_text()
			check("the talk sheet offers Trade beside a villager", "Trade" in text and "What you carry" in text, text)
			check("Trade opens the sheet", _press("Trade"))
		5:
			var text := _sheet_text()
			check("the Trade sheet names them", m.sheet._title.text == "Trade with Orrin", m.sheet._title.text)
			check("it lists the pack with their valuations", "You offer ·" in text and "Roots ×6 ·" in text and " each" in text, text)
			# 0.58: what they have is their pack and every store at home (the trader reads them all,
			# Trade.sources), not the store by the bed alone: his dried berries are in two huts (40 and 24).
			var dried: int = Inventory.count(orrin.inventory, "dried_berries") + Places.count_at(w, m.defs, Places.home_area(w, orrin), "dried_berries")
			check("it lists their pack and store", "You ask ·" in text and "(pack and store)" in text and ("Dried berries ×%d" % dried) in text and dried > 40 and "Coin ×20" in text, "%d dried berries: %s" % [dried, text])
			check("nothing on the table yet", "Nothing on the table yet." in text, text)
			check("the sheet fits the screen", _layout_ok() == "", _layout_ok())
			check("a root goes on the table", _press_in_row("Roots", "+"))
		7:
			var text := _sheet_text()
			check("the offer is shown on its line and a gift is welcome", _count_in_row("Roots") == 1 and "would take that gladly" in text, text)
			check("a dried berry is asked for", _press_in_row("Dried berries", "+"))
		9:
			var text := _sheet_text()
			check("the verdict moves with the table", _count_in_row("Dried berries") == 1 and "Orrin would be pleased" in text, text)
			check("Offer says what each side is worth to them", "Worth to Orrin: you give" in text, text)
			check("Offer is sent", _press("Offer"))
		11:
			check("an accepted trade closes the sheet", not m.sheet.visible)
			check("the goods moved", Inventory.count(pc.inventory, "roots") == 5 and Inventory.count(pc.inventory, "dried_berries") == 1, "%s" % [pc.inventory])
			check("his words are toasted", "takes 1 root and hands over 1 dried berry" in m.hud._toast.text, m.hud._toast.text)
			check("the trade is in the history", w.events.any(func(e): return e.kind == "traded"))
			m._trade = {"of": orrin.id, "give": {}, "take": {"dried_berries": 20}}
			m._open_trade(orrin)
		13:
			var text := _sheet_text()
			check("a stingy table is called out before offering", "Orrin wants more" in text, text)
			check("the sheet fits the screen", _layout_ok() == "", _layout_ok())
			check("Offer can still be tried", _press("Offer"))
		15:
			var text := _sheet_text()
			# 0.54: the words name the pack's most valued thing; peasant clothes are made now (worth 8.6), above the roots
			check("a refusal keeps the sheet open with his words", m.sheet.visible and "Orrin wants more: about" in text and "more sets of peasant clothes" in text, text)   # (0.59: counted plurals)
			check("the refusal is toasted", "Orrin wants more" in m.hud._toast.text, m.hud._toast.text)
			check("nothing moved", Inventory.count(pc.inventory, "dried_berries") == 1, "%s" % [pc.inventory])
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false
