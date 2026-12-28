extends SceneTree
## 0.91 (the designer's UI pass, the first half), on the real screen (411 x 888):
##   1. Folds coloured by type: an ordinary group blue, what can't be done red; red folds at the foot.
##   2. No greyed row in the open: on any sheet a row that can't be done is inside a red fold.
##   3. Every action row has a picture.
##   4. The map: Menu the three bars alone, Zoom's size; Zoom's sign (- to zoom out, + to zoom in);
##      the pad's tall buttons keep picture and word together in their middle; "Pack & Storage".
##   5. The bell: empty with nothing unread, lit when something comes, empty again once opened.
##   6. Settings: a page of its own (sound, the name in green, the performance log); the name in
##      green kept in the settings file and drawn so.
##   7. Words: a band takes a verb for one, "they" a verb for many.
##   8. The ember is orange, not the teeth's red.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_ui091a_check.gd -- --world-dir /abs/dir --no-new-world

const FoldStyle := preload("res://view/fold_style.gd")
const Palette := preload("res://view/palette.gd")
const Sheet := preload("res://view/sheet.gd")
const ScreenSettings := preload("res://view/screen_settings.gd")
const Hud := preload("res://view/hud.gd")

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
	if n > 40000:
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


## Inside a red fold (a container marked "cant"), or not.
func _in_cant(c: Node) -> bool:
	var p := c.get_parent()
	while p != null:
		if p.has_meta("cant"):
			return true
		p = p.get_parent()
	return false


## A greyed row anywhere on the sheet that isn't inside a red fold, or "".
func _greyed_in_open(s) -> String:
	for b in s._rows.find_children("*", "Button", true, false):
		if b.disabled and not b.has_meta("fold") and not _in_cant(b) and b.get_parent() != null:
			return "'%s'" % b.text
	return ""


## The list's top level: a red fold's part before an ordinary row, or "" (on every sheet: 1.3.1).
func _cant_not_last(s) -> String:
	var seen_cant := ""
	for c in s._rows.get_children():
		if c.is_queued_for_deletion() or c.has_meta("pad_bottom"):
			continue
		if c.has_meta("cant_part"):
			if seen_cant == "" and c is Button:
				seen_cant = c.text
		elif seen_cant != "":
			return "'%s' after the red fold '%s'" % [String(c.get("text")) if c.get("text") != null else c.get_class(), seen_cant]
	return ""


## An action row (a Sheet.action button, a compact row) with no picture, or "".
func _no_picture(s) -> String:
	for b in s._rows.find_children("*", "Button", true, false):
		if b.has_meta("fold") or b.text == "" or not (b.get_parent() is Container):
			continue
		var row: bool = b.has_meta("compact") or (b.alignment == HORIZONTAL_ALIGNMENT_LEFT and b.size_flags_horizontal & Control.SIZE_EXPAND != 0)
		if row and b.icon == null and not b.has_meta("icon_of"):
			return "'%s'" % b.text
	return ""


func _sheet_rules(name: String) -> void:
	await _frames(4)
	check("%s: nothing greyed in the open" % name, _greyed_in_open(m.sheet) == "", _greyed_in_open(m.sheet))
	check("%s: red folds at the foot" % name, _cant_not_last(m.sheet) == "", _cant_not_last(m.sheet))
	check("%s: every action row has a picture" % name, _no_picture(m.sheet) == "", _no_picture(m.sheet))


func _run() -> void:
	var w = m.world
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(3)
	if m.season_card.visible:
		m.season_card.hide()
	for c in ["away_card", "year_card"]:
		var card = m.get(c)
		if card != null and card is CanvasItem and card.visible:
			card.hide()
	await _frames(4)

	# --- 1-3. a sheet built for the purpose ---
	var s = m.sheet
	s.open("Fold check")
	s.action("Can do A", "", true, func(): pass)
	s.action("Can't do B", "Not now.", false, func(): pass)
	s.begin_fold("Group (2)", "group")
	s.action("Can do C", "", true, func(): pass)
	s.action("Can't do D", "Not now.", false, func(): pass)
	s.end_fold()
	s.begin_fold("Can't X (1)", "cantx", false, true)
	s.action("Can't do E", "Not now.", false, func(): pass)
	s.end_fold()
	s.action("Can do F", "", true, func(): pass)
	s.fit()
	await _frames(4)
	var heads: Array = s._rows.get_children().filter(func(c): return c is Button and c.has_meta("fold") and not c.is_queued_for_deletion())
	var words: Array = heads.map(func(b): return String(b.text))
	check("1: the folds in order, red ones at the foot", words == ["Group (2)", "Can't X (1)", "Can't do now (1)"], str(words))
	if heads.size() == 3:
		var sb_group: StyleBoxFlat = heads[0].get_theme_stylebox("normal")
		var sb_cant: StyleBoxFlat = heads[1].get_theme_stylebox("normal")
		check("1: an ordinary group is blue", sb_group.bg_color.is_equal_approx(FoldStyle.BG) and sb_group.border_color.is_equal_approx(Palette.COLD) and not bool(heads[0].get_meta("fold_cant")), str(sb_group.bg_color))
		check("1: a group of what can't be done is red", sb_cant.bg_color.is_equal_approx(FoldStyle.CANT_BG) and sb_cant.border_color.is_equal_approx(Palette.DANGER) and bool(heads[1].get_meta("fold_cant")), str(sb_cant.bg_color))
		check("1: the sheet's own fold of greyed rows is red", bool(heads[2].get_meta("fold_cant")), "")
	var tops: Array = s._rows.get_children().filter(func(c): return not c.is_queued_for_deletion() and c is Button and not c.has_meta("fold")).map(func(b): return String(b.text))
	check("2: what can be done stays in the open, in order", tops == ["Can do A", "Can do F"], str(tops))
	check("2: nothing greyed in the open", _greyed_in_open(s) == "", _greyed_in_open(s))
	var d: Button = null
	for b in s._rows.find_children("*", "Button", true, false):
		if b.text == "Can't do D":
			d = b
	check("2: a greyed row in an ordinary group is in a red fold inside it", d != null and _in_cant(d) and FoldStyle.header(d.get_parent().get_parent().get_parent()).text.begins_with("Can't do now"), "")
	check("3: every action row has a picture", _no_picture(s) == "", _no_picture(s))
	check("3: a row with no picture given gets one by its verb", Sheet.verb_icon("Eat the bread") == load("res://view/pictures.gd").stat("food") and Sheet.verb_icon("Frobnicate") == load("res://view/pictures.gd").stat("do"), "")
	s.close()
	await _frames(3)
	# the game's own sheets
	m._open_do()
	await _sheet_rules("Do")
	m._open_craft()
	await _sheet_rules("Craft")
	m._open_build_list()
	await _sheet_rules("Build")
	m._open_pack()
	await _frames(3)
	check("4: the Pack's sheet is Pack & Storage", String(s._title.text).begins_with("Pack & Storage"), s._title.text)
	await _sheet_rules("Pack & Storage")
	var pc = w.pc_entity()
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.id != pc.id:
			m._open_talk(e)
			await _sheet_rules("Talk")
			break
	s.close()
	await _frames(3)

	# --- 4. the map's buttons ---
	var hud = m.hud
	var menu_b: Button = hud.menu_button
	var zoom_b: Button = hud.zoom_button
	check("4: Menu is Zoom's size", menu_b.size.is_equal_approx(zoom_b.size), "%s vs %s" % [menu_b.size, zoom_b.size])
	check("4: Menu shows no word", menu_b.get_theme_color("font_color").a == 0.0 and menu_b.get_theme_color("font_hover_color").a == 0.0 and String(menu_b.tooltip_text) == "Menu", "")
	var glyph = null
	for g in zoom_b.get_children():
		if g is Hud.IconButton.Glyph:
			glyph = g
	var zi: int = m.map_view.zoom_index
	check("4: Zoom says -, a tap zooms out", glyph != null and not glyph.zoom_in and zi == 0, "index %d" % zi)
	zoom_b.pressed.emit()
	await _frames(2)
	check("4: ...then +, a tap zooms in", glyph != null and glyph.zoom_in and m.map_view.zoom_index == 1, "")
	zoom_b.pressed.emit()
	await _frames(2)
	check("4: ...and - again", glyph != null and not glyph.zoom_in and m.map_view.zoom_index == 0, "")
	check("4: Pack & Storage on the map", String(hud._pack_button.text) == "Pack & Storage", hud._pack_button.text)
	var off := ""
	for b in [hud.hold_button, hud._stance_button, hud.realm_button, hud._pack_button]:
		var word: Label = b.get_meta("centre_word") if b.has_meta("centre_word") else null
		if word == null:
			off = "%s: no face" % b.text
			continue
		var pic: Control = word.get_parent().get_child(0)
		var top: float = pic.get_global_rect().position.y
		var bottom: float = word.get_global_rect().end.y
		var mid: float = (top + bottom) * 0.5
		var bmid: float = (b as Control).get_global_rect().get_center().y
		if absf(mid - bmid) > 4.0 or word.text != b.text or b.get_theme_color("font_color").a != 0.0 or (pic as TextureRect).texture != b.icon:
			off = "%s: picture and word centred at %.0f, the button at %.0f ('%s')" % [b.text, mid, bmid, word.text]
		if pic.get_global_rect().position.y - b.get_global_rect().position.y < 6.0:
			off = "%s: the picture still at the top" % b.text
	check("4: the pad's buttons keep picture and word in their middle", off == "", off)

	# --- 5. the bell ---
	var bell_g = null
	for g in hud.history_button.get_children():
		if g is Hud.IconButton.Glyph:
			bell_g = g
	hud.mark_read()
	check("5: the bell is empty with nothing unread", hud.unread == 0 and bell_g != null and not bell_g.lit, "")
	hud.toast("Something happened.")
	await _frames(2)
	check("5: something unread lights it", hud.unread > 0 and bell_g.lit, "%d" % hud.unread)
	hud.history_button.pressed.emit()
	await _frames(3)
	check("5: opening it marks all read", hud.unread == 0 and not bell_g.lit, "%d" % hud.unread)
	s.close()
	hud.to_bell("Kept for the bell.")
	check("5: a line kept only for the bell lights it too", bell_g.lit, "")
	m._open_history()
	await _frames(2)
	check("5: the notifications' sheet marks them read", not bell_g.lit, "")
	s.close()
	await _frames(2)

	# --- 6. Settings ---
	ScreenSettings.settings_path = m.store.dir.path_join("settings091.cfg")
	DirAccess.remove_absolute(ScreenSettings.settings_path)   # (a new player's phone: no settings yet)
	ScreenSettings.load_setting()
	m._open_menu()
	await _frames(6)
	var mp = m.menu
	var sounds: Array = mp.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("sound"))
	check("6: the menu itself has no sound switches showing", sounds.size() == 2 and sounds.all(func(b): return not b.is_visible_in_tree()), "%d" % sounds.size())
	check("6: the menu has Settings, with a picture", mp.settings_button.is_visible_in_tree() and mp.settings_button.has_meta("menu_icon"), "")
	mp.settings_button.pressed.emit()
	await _frames(4)
	check("6: Settings shows the sound switches", sounds.all(func(b): return b.is_visible_in_tree()), "")
	# 0.99 (green_name_default; the designer: "on by default for new players")
	check("6: ...and the name in green, on for a new player", mp.pc_green_button.is_visible_in_tree() and String(mp.pc_green_button.text).ends_with("on"), String(mp.pc_green_button.text))
	var pb_seen := false
	for b in mp.find_children("*", "Button", true, false):
		if String(b.text).begins_with("Performance log") and b.is_visible_in_tree():
			pb_seen = true
	check("6: ...and the performance log", pb_seen, "")
	check("6: the name is green from the start", m.map_view.name_colour(pc) == Palette.ON_MAP_PC, "")
	mp.pc_green_button.pressed.emit()
	await _frames(2)
	check("6: off, the name is drawn as ever", String(mp.pc_green_button.text).ends_with("off") and m.map_view.name_colour(pc) != Palette.ON_MAP_PC, "")
	ScreenSettings.pc_green = true
	ScreenSettings.load_setting()
	check("6: ...and the choice is kept in the settings file", not ScreenSettings.pc_green, "")
	mp.pc_green_button.pressed.emit()
	check("6: on again", ScreenSettings.pc_green and m.map_view.name_colour(pc) == Palette.ON_MAP_PC, "")
	mp.closed.emit()
	await _frames(2)
	m._open_menu()
	await _frames(4)
	check("6: the menu opens on itself, not on Settings", not mp.settings_shown() and mp.settings_button.is_visible_in_tree(), "")
	mp.closed.emit()
	await _frames(2)

	# --- 7. words ---
	check("7: one follower: they gather", m._order_gist("feed", 1) == "they gather food when packs run short", m._order_gist("feed", 1))
	check("7: a band: the band gathers", m._order_gist("feed", 3) == "the band gathers food when packs run short", m._order_gist("feed", 3))
	check("7: their own time", m._order_gist("free", 1) == "their own time, within call" and m._order_gist("free", 2) == "the band's own time, within call", m._order_gist("free", 1))
	for o in ["follow", "wait", "board"]:
		var one: String = m._order_gist(o, 1)
		check("7: '%s' agrees" % one, one.begins_with("they ") and not one.get_slice(" ", 1).ends_with("s"), one)

	# --- 8. the ember ---
	check("8: the ember is orange (hue 25-40 degrees)", Palette.HEARTH.h * 360.0 >= 25.0 and Palette.HEARTH.h * 360.0 <= 40.0, "%.0f" % (Palette.HEARTH.h * 360.0))

	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
