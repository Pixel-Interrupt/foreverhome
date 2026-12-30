extends SceneTree
## 0.99 (start099) on the real screen:
##  1. the apprenticeship card after the dream's "No, wake now": modal, a row an apprenticeship with
##     its own picture (never the spade), Choose for me; a pick says the title, the first use, and the
##     master; the character sheet shows the title;
##  2. the hollow art warns first (the god leaving them), Back returns to the choices;
##  3. a card's picture: the editor's Picture row, the picker, kept with the card, shown in the list
##     and on the Stance sheet;
##  4. Sing with the tree: the oak's own game, played with real taps, shoots out of the bark.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_start099_check.gd -- --world-dir /abs/dir --no-new-world

const Pictures := preload("res://view/pictures.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Cards := preload("res://sim/systems/cards.gd")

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


func _title() -> String:
	return String(m.sheet._title.text) if m.sheet.visible else ""


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			bits.append("[%s]" % b.text)
	return " | ".join(bits)


func _button(words: String) -> Button:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if not nd.is_queued_for_deletion() and nd.is_visible_in_tree() and String(nd.text).begins_with(words):
			return nd
	return null


func _rows_with(meta: String) -> Array:
	return m.sheet.find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion() and b.is_visible_in_tree() and b.has_meta(meta))


func _press(b: Button) -> void:
	if b != null:
		b.pressed.emit()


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
	var spade = Pictures.stat("do")

	# --- 1. after the dream's offer, the apprenticeship ---
	Apprentice.mark_due(pc)
	m._dream().offer()
	await _frames(3)
	check("1: the dream is offered first", String(m.sheet.close_button.text) == "No, wake now", m.sheet.close_button.text)
	m.sheet.dismiss()
	await _frames(4)
	check("1: the apprenticeship follows No, wake now", _title() == "Your apprenticeship", _title())
	var rows: Array = _rows_with("appr")
	var ids: Array = rows.map(func(b): return String(b.get_meta("appr")))
	check("1: a row each, the hollow art last", rows.size() == Apprentice.choices(defs, pc).size() and ids[-1] == Apprentice.ART, str(ids))
	check("1: every row has its own picture, never the spade", rows.all(func(b): return _pic(b) != null and _pic(b) != spade), "")
	check("1: Choose for me", String(m.sheet.close_button.text) == "Choose for me", m.sheet.close_button.text)
	m.sheet._dim_tapped()
	await _frames(2)
	check("1: modal: a tap beside it does nothing", _title() == "Your apprenticeship", _title())
	var oak: Button = null
	for b in rows:
		if String(b.get_meta("appr")) == "oaksinging":
			oak = b
	check("1: Oaksinging is offered as \"Apprentice oaksinger\"", oak != null and String(oak.text).begins_with("Apprentice oaksinger"), str(oak.text if oak else ""))
	_press(oak)
	await _frames(4)
	check("1: taken: the title", _title() == "Apprentice oaksinger" and Apprentice.taken(pc) == "oaksinging" and not Apprentice.due(pc), _title())
	check("1: level 1 in it", float(pc.skills.get("oaksinging", 0.0)) >= 0.999, str(pc.skills.get("oaksinging")))
	var said := _sheet_text()
	check("1: says the first use and the master", said.find("You can now") >= 0 and (said.find("Your old master") >= 0), said)
	m.sheet.dismiss()
	await _frames(2)
	check("1: Into the world closes it", not m.sheet.visible, _title())
	m._open_character()
	await _frames(3)
	check("1: the character sheet shows the title", _sheet_text().find("Apprentice oaksinger") >= 0, _sheet_text().left(300))
	m.sheet.close()
	await _frames(2)

	# --- 2. the hollow art warns first ---
	pc.ai.erase(Apprentice.KEY)
	pc.skills.erase("oaksinging")
	var g := String(Gods.ids(defs)[0])
	Gods.chosen(w, defs, pc, g)
	Apprentice.mark_due(pc)
	m._after_dream()
	await _frames(3)
	var art: Button = null
	for b in _rows_with("appr"):
		if String(b.get_meta("appr")) == Apprentice.ART:
			art = b
	check("2: the hollow art is a choice", art != null and _pic(art) == Pictures.spell(defs, Apprentice.ART), "")
	_press(art)
	await _frames(3)
	check("2: it warns first", _title().find("the hollow art") >= 0 and _sheet_text().find("god") >= 0 and not _knows_art(pc), _sheet_text().left(300))
	m.sheet.dismiss()
	await _frames(3)
	check("2: Back returns to the choices", _title() == "Your apprenticeship" and Gods.of(pc) == g, _title())
	_press(_rows_with("appr").filter(func(b): return String(b.get_meta("appr")) == Apprentice.ART)[0])
	await _frames(3)
	var sure := _button("Take up the hollow art")
	_press(sure)   # (a sure_action: the second tap takes it)
	await _frames(3)
	check("2: one tap only asks again", Apprentice.taken(pc) == "", Apprentice.taken(pc))
	_press(sure)
	await _frames(3)
	check("2: taken, the god gone", Apprentice.taken(pc) == Apprentice.ART and Gods.of(pc) == "", "%s %s" % [Apprentice.taken(pc), Gods.of(pc)])
	m.sheet.close()
	await _frames(2)

	# --- 3. a card's picture ---
	pc.ai.erase("cards")
	pc.ai.erase("card")
	var ui = m._cards()
	ui.edit(-1)
	await _frames(3)
	var pic: Array = _rows_with("picture")
	check("3: the editor has a Picture row", pic.size() == 1 and _pic(pic[0]) != spade, _sheet_text().left(300))
	if pic.size() == 1:
		_press(pic[0])
		await _frames(3)
	var icons: Array = _rows_with("icon")
	check("3: the picker offers the set, each with its picture", icons.size() == Cards.ICONS.size() and icons.all(func(b): return _pic(b) == Pictures.stat(String(b.get_meta("icon")))), "%d" % icons.size())
	var bow: Array = icons.filter(func(b): return String(b.get_meta("icon")) == "ranged")
	if not bow.is_empty():
		_press(bow[0])
		await _frames(3)
	check("3: back in the editor, the bow chosen", _sheet_text().find("Picture: a bow") >= 0, _sheet_text().left(300))
	_press(_button("Keep this card"))
	await _frames(3)
	var kept: Array = Cards.cards(pc)
	check("3: kept with the card", kept.size() == 1 and String(kept[0].get("icon", "")) == "ranged", str(kept))
	m.sheet.close()
	ui.open_list()
	await _frames(3)
	var listed: Array = m.sheet.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and _pic(b) == Pictures.stat("ranged"))
	check("3: the list shows the card's picture", not listed.is_empty(), _sheet_text().left(300))
	m.sheet.close()
	m._open_stance()
	await _frames(3)
	listed = m.sheet.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and _pic(b) == Pictures.stat("ranged"))
	check("3: the Stance sheet shows it too", not listed.is_empty(), _sheet_text().left(300))
	m.sheet.close()
	await _frames(2)

	# --- 4. Sing with the tree ---
	m.minigames.open("oaksinging", "Maud", 0.0)
	await _frames(4)
	var board = m.minigames._board
	check("4: the oak's own game", m.minigames.visible and String(board.game) == "grow", String(board.game))
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = board.size * 0.5
	check("4: it waits for a tap first", board.waiting, "")   # 0.99.1: tap to start
	board._gui_input(tap)
	var sung := 0
	for k in 600:
		await process_frame
		if not board.playing:
			break
		if sung < board._marks.size() and absf(float(board._mark) - float(board._marks[sung])) < 0.01:
			board._gui_input(tap)
			sung += 1
	check("4: real taps sing shoots out of the bark", board._shoots.size() >= 1, "%d shoots, %d taps" % [board._shoots.size(), sung])
	await _frames(2)
	var img: Image = root.get_texture().get_image() if DisplayServer.get_name() != "headless" else null
	if img != null:
		img.save_png("user://ui_start099_oak.png")
	m.minigames.close()
	await _frames(2)
	check("4: closed", not m.minigames.visible)

	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A button's picture (Sheet.button_icon keeps it as meta), or null.
func _pic(b):
	return b.get_meta("icon_of") if b.has_meta("icon_of") else null


func _knows_art(pc) -> bool:
	return Apprentice.ART in pc.spells
