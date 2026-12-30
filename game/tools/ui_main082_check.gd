extends SceneTree
## 0.82 UI overhaul, the main screens, on the real screen (411 x 888):
##   1. The map's buttons (Menu, Do, Talk, Eat, Drink, Rest, Wait, Stance, Realm, Pack) each have a
##      picture over their word, and no button is taller than its own height for it.
##   2. The menu: every button has a picture; Music and Effects are small picture switches.
##   3. Folds (Build's Paths and Raise what stands, Craft's) look unlike buttons: their own colour,
##      the sideways arrow, ink words.
##   4. No clickable button's words are grey, anywhere looked at.
##   5. Craft and Build: what's missing is a picture and a number in red inside the row's button.
##   6. Headings are full size (ink, 15 px and up), not tiny capitals.
##   7. Progress bars are blue: the status's, the skills'.
##   8. Character sheet in sections, Who I am first; Skills a picture a skill; News a picture a piece
##      under a heading a day; Realm's rows chips; the band's kinds two to a row.
##   9. Everything visible fits 411 wide.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_main082_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const FoldStyle := preload("res://view/fold_style.gd")
const Palette := preload("res://view/palette.gd")
const News := preload("res://sim/systems/news.gd")
const Places := preload("res://sim/systems/places.gd")
const MenuPanel := preload("res://view/menu_panel.gd")

const PHONE_W := 411.0
const MAP_WORDS := ["Menu", "Do", "Talk", "Eat", "Drink", "Rest", "Stance", "Realm", "Pack & Storage"]   # 0.91: Pack & Storage

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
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


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(4)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _text(top: Node) -> String:
	var out := PackedStringArray()
	for c in top.find_children("*", "Control", true, false):
		if (c is Label or c is Button) and c.is_visible_in_tree():
			out.append(c.text)
	return "\n".join(out)


## Something visible running past the phone's right edge, or "".
func _over(top: Node) -> String:
	for c in top.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not (c is ScrollBar) and c.get_global_rect().end.x > PHONE_W + 1.0:
			return "%s '%s' ends at %.0f" % [c.get_class(), String(c.get("text")) if c.get("text") != null else "", c.get_global_rect().end.x]
	return ""


## A clickable button whose words are grey, or "". A button whose words are labels of its own (a
## compact row, lines inside) is read by those labels.
func _grey(top: Node) -> String:
	for b in top.find_children("*", "Button", true, false):
		if not b.is_visible_in_tree() or b.disabled or b.text == "" and b.get_child_count() == 0:
			continue
		if b.has_meta("tab_greyed"):
			continue   # 1.3 (do_tab_icons; the designer: "an empty tab is greyed, and a tap on it toasts why")
		if b.has_meta("compact") or b.has_meta("inside"):
			for l in b.find_children("*", "Label", true, false):
				if l.is_visible_in_tree() and (l.has_meta("words") or l.has_meta("inside_title")) and _is_grey(l.get_theme_color("font_color")):
					return "'%s': its words are grey" % b.text
		elif b.text != "" and _is_grey(b.get_theme_color("font_color")):
			return "'%s' is grey" % b.text
	return ""


func _is_grey(c: Color) -> bool:
	return c.is_equal_approx(Palette.MUTED) or (absf(c.r - c.g) < 0.06 and absf(c.g - c.b) < 0.06 and c.v > 0.35 and c.v < 0.8)


func _folds(top: Node) -> Array:
	return top.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("fold") and b.is_visible_in_tree())


func _fold_look(b: Button) -> String:
	var sb = b.get_theme_stylebox("normal")
	if not sb is StyleBoxFlat or (sb as StyleBoxFlat).bg_color.is_equal_approx(Palette.BUTTON) or (sb as StyleBoxFlat).bg_color.is_equal_approx(Palette.PANEL):
		return "'%s' is drawn like a button" % b.text
	if b.get_theme_color("font_color") != Palette.TEXT:
		return "'%s': its words are not ink" % b.text
	if b.text.begins_with("+") or b.text.begins_with("−"):
		return "'%s' still has the old sign" % b.text
	for c in b.get_children():
		if c is FoldStyle.Arrow:
			return ""
	return "'%s' has no arrow" % b.text


func _open_folds(top: Node) -> void:
	for b in _folds(top):
		if not bool(b.get_meta("fold_open", false)):
			b.pressed.emit()


## Headings under `top` that aren't full size or ink, or "".
func _small_heads(top: Node) -> String:
	for l in top.find_children("*", "Label", true, false):
		if l.has_meta("heading") and l.is_visible_in_tree():
			if l.get_theme_font_size("font_size") < 15 or l.get_theme_color("font_color") != Palette.TEXT or (l.text == l.text.to_upper() and l.text.length() > 3):
				return "'%s' at %d px" % [l.text, l.get_theme_font_size("font_size")]
	return ""


## Every rule that holds on any sheet: no grey, folds the fold look, headings full size, fits.
func _sheet_rules(name: String) -> void:
	var s: Control = m.sheet
	check("%s: nothing grey to tap" % name, _grey(s) == "", _grey(s))
	var bad := ""
	for b in _folds(s):
		if _fold_look(b) != "":
			bad = _fold_look(b)
	check("%s: folds look like folds" % name, bad == "", bad)
	check("%s: headings full size" % name, _small_heads(s) == "", _small_heads(s))
	check("%s: fits 411 wide" % name, _over(s) == "", _over(s))
	var tall := ""
	for b in s.find_children("*", "Button", true, false):
		if b.has_meta("inside") and b.is_visible_in_tree() and b.size.y > 130.0:
			tall = "'%s' is %.0f px tall" % [b.text, b.size.y]
	check("%s: a button with lines inside is only as tall as they need" % name, tall == "", tall)


func _run() -> void:
	var w = m.world
	var defs = m.defs
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(3)
	if m.season_card.visible:
		m.season_card.hide()
	var pc = w.pc_entity()

	# --- 1. the map's buttons ---
	await _frames(4)
	var hud_buttons: Array = m.hud.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("map_icon") and b.is_visible_in_tree())
	var words: Array = hud_buttons.map(func(b): return String(b.text))
	var missing := MAP_WORDS.filter(func(x): return not x in words)
	check("1: the map's buttons have pictures", missing.is_empty() and hud_buttons.size() >= 10, "without: %s (have %s)" % [missing, words])
	check("1: each has its picture", hud_buttons.all(func(b): return b.icon != null or b == m.hud.menu_button), "")   # 0.91: Menu is the bars alone (drawn), Zoom's size
	var tall := ""
	for b in hud_buttons:
		# its picture and word need no more than the button's own height (a stretched button may be taller)
		var tex_h: float = b.get_theme_constant("icon_max_width")
		if tex_h > 30.0 or b.get_minimum_size().y > maxf(b.custom_minimum_size.y, 48.0) + 0.5:
			tall = "%s: needs %.0f px (its height %.0f), picture %.0f" % [b.text, b.get_minimum_size().y, b.custom_minimum_size.y, tex_h]
	check("1: no button taller for its picture", tall == "", tall)
	check("1: the map fits 411 wide", _over(m.hud) == "", _over(m.hud))
	check("1: nothing grey to tap on the map", _grey(m.hud) == "", _grey(m.hud))
	var fill = m.hud._progress.get_theme_stylebox("fill")
	check("7: the status's progress bar is blue", fill is StyleBoxFlat and (fill as StyleBoxFlat).bg_color.is_equal_approx(Palette.PROGRESS), "")
	await _shot("main082_map")

	# --- 2. the menu ---
	m._open_menu()
	await _frames(8)
	var mp: Control = m.menu
	var plain: Array = mp.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and b.text != "" and not b.has_meta("menu_icon") and not b.has_meta("sound") and not b.text in ["Close"])
	check("2: every menu button has a picture", plain.is_empty(), "%s" % [plain.map(func(b): return b.text)])
	# 0.99 (menu_help_centred; the designer: ""Help" text on the help button isn't centered... might need
	# to apply that to other buttons as well"): every menu button's words fit whole, clear of its
	# picture, and sit in the middle of the button wherever there is room for that
	var off := []
	for mb in mp.find_children("*", "Button", true, false):
		if not mb.is_visible_in_tree() or not mb.has_meta("menu_pic"):
			continue
		var sb: StyleBox = mb.get_theme_stylebox("normal")
		var fpx: int = mb.get_theme_font_size("font_size")
		var tw: float = mb.get_theme_font("font").get_string_size(mb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fpx).x
		var l: float = sb.get_margin(SIDE_LEFT)
		var r: float = sb.get_margin(SIDE_RIGHT)
		var pic_end: float = (mb.get_meta("menu_pic") as Control).position.x + (mb.get_meta("menu_pic") as Control).size.x
		var room: float = mb.size.x - l - r
		var mid: float = l + room * 0.5   # the words' middle
		if tw > room + 0.5 or l < pic_end:
			off.append("%s: cut or over its picture" % mb.text)
		elif mb.size.x - 2.0 * l >= tw and absf(mid - mb.size.x * 0.5) > 1.0:
			off.append("%s: %.0f px off the middle" % [mb.text, mid - mb.size.x * 0.5])
	check("2: menu words whole, clear of the picture, centred where there's room", off.is_empty(), str(off))
	var sounds: Array = mp.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("sound"))
	# 1.5 (settings_switches; the designer: "Make it an actual toggle, like in the smelter, and change any other
	# settings toggles (like the helmet) to a toggle as well"): each setting is a sliding switch, and stands as its setting does
	var switches: Array = mp._settings_page.find_children("*", "Button", true, false)
	check("2: every_setting_is_a_sliding_switch", switches.size() >= 7 and switches.all(func(b): return b.has_meta("switch")), "%s" % [switches.map(func(b): return b.text)])
	check("2: Music and Effects among them", sounds.size() == 2, "%d" % sounds.size())
	if sounds.size() == 2:
		var was: bool = sounds[0].button_pressed
		sounds[0].pressed.emit()
		await _frames(2)
		check("2: a tap slides it, and its setting with it", sounds[0].button_pressed != was and String(sounds[0].text) == "Music: %s" % ("off" if was else "on"), sounds[0].text)
		sounds[0].pressed.emit()
		sounds[0].set_pressed_no_signal(not was)   # (as a drag begun on it leaves it: slid, and nothing heard)
		mp._scroll.scroll_ended.emit()
		await _frames(3)
		check("2: a drag that began on one leaves it as its setting stands", sounds[0].button_pressed == was, sounds[0].text)
	check("2: the menu fits 411 wide", _over(mp) == "", _over(mp))
	check("6: the menu's card headings are full size", _small_heads(mp) == "", _small_heads(mp))
	# 1.3.2 (menu_close_low): Close runs across the foot of the screen, out of the list, which still fits
	var cr: Rect2 = mp.close_button.get_global_rect()
	var ps: Vector2 = mp.size
	check("2: Close is right across the foot of the menu", cr.size.x >= ps.x - 30.0 and cr.end.y <= ps.y and cr.end.y >= ps.y - 40.0, "%s in %s" % [cr, ps])
	var bar: VScrollBar = mp._scroll.get_v_scroll_bar()
	check("2: the menu fits the screen without scrolling", bar.max_value <= bar.page + 0.5, "%d of %d px" % [int(bar.page), int(bar.max_value)])
	check("2: one Close", mp.find_children("*", "Button", true, false).filter(func(b): return b.text == "Close").size() == 1)
	await _shot("main082_menu")
	mp.show_settings(true)
	await _frames(3)
	var sc: Rect2 = mp.close_button.get_global_rect()
	var sb: Rect2 = mp.settings_back.get_global_rect()
	check("2: Settings: the way back and Close share the foot, half each", mp.settings_back.is_visible_in_tree() and sb.position.y == cr.position.y and sc.position.y == cr.position.y
			and absf(sb.size.x - sc.size.x) <= 1.0 and sb.end.x < sc.position.x and sc.end.x == cr.end.x, "%s, %s" % [sb, sc])
	check("2: Settings fits 411 wide, and the screen without scrolling", _over(mp) == "" and bar.max_value <= bar.page + 0.5, "%s %d of %d px" % [_over(mp), int(bar.page), int(bar.max_value)])
	await _shot("main082_settings")
	mp.settings_back.pressed.emit()
	await _frames(3)
	check("2: back to the menu, Close its full width again", not mp.settings_shown() and not mp.settings_back.is_visible_in_tree() and mp.close_button.get_global_rect() == cr, str(mp.close_button.get_global_rect()))
	mp.close_button.pressed.emit()
	await _frames(2)
	check("2: Close closes the menu", not mp.is_visible_in_tree())
	m.menu.hide()
	await _frames(2)

	# --- 5. Craft and Build: what's missing inside the button ---
	var keep: Array = pc.inventory.duplicate(true)
	pc.inventory.clear()
	m._open_build_list()
	await _frames(8)
	_open_folds(m.sheet)
	await _frames(4)
	var miss: Array = m.sheet.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("missing") and h.is_visible_in_tree())
	check("5: Build: what's missing is a picture and a number", not miss.is_empty(), "none")
	check("5: Build: in red, inside the row's button", miss.all(func(h): return String(h.get_meta("tone", "")) == "bad" and _in_button(h)), "")
	var bt := _text(m.sheet)
	check("5: Build: no 'Needs 1 stone (have 0)' on a row", not bt.contains("(have "), bt.substr(maxi(0, bt.find("(have ") - 300), 400))
	_sheet_rules("Build")
	var folds := _folds(m.sheet).map(func(b): return String(b.text))
	check("3: Build: Paths and Raise what stands are folds where shown", not _text(m.sheet).contains("\nPaths\n") and not _text(m.sheet).contains("\nRaise what stands\n"), "%s" % [folds])
	await _shot("main082_build")
	m._open_craft()
	await _frames(8)
	_open_folds(m.sheet)
	await _frames(4)
	miss = m.sheet.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("missing") and h.is_visible_in_tree())
	check("5: Craft: what's missing is a picture and a number, red, in the button", not miss.is_empty() and miss.all(func(h): return String(h.get_meta("tone", "")) == "bad" and _in_button(h)), "%d" % miss.size())
	check("3: Craft has folds", not _folds(m.sheet).is_empty(), "")
	_sheet_rules("Craft")
	await _shot("main082_craft")
	pc.inventory.clear()
	pc.inventory.append_array(keep)

	# --- 8. Character ---
	m._open_character()
	await _frames(8)
	var heads: Array = m.sheet.find_children("*", "Label", true, false).filter(func(l): return l.has_meta("heading") and l.is_visible_in_tree()).map(func(l): return String(l.text))
	check("8: the Character sheet starts with Who I am", not heads.is_empty() and heads[0] == "Who I am", "%s" % [heads])
	var order := ["Who I am", "Needs and mood", "Body and health", "Gear"]
	var at := -1
	var in_order := true
	for h in order:
		var i: int = heads.find(h)
		in_order = in_order and i > at
		at = i
	check("8: then needs and mood, body and health, ..., gear", in_order, "%s" % [heads])
	_sheet_rules("Character")
	await _shot("main082_character")

	# --- 8, 7. Skills ---
	pc.skills["foraging"] = maxf(2.4, float(pc.skills.get("foraging", 0.0)))
	m._open_skills()
	await _frames(8)
	var icons: Array = m.sheet.find_children("*", "TextureRect", true, false).filter(func(t): return t.has_meta("skill_icon") and t.is_visible_in_tree())
	var cards: int = defs.listed("skills").filter(func(sk): return pc.skills.has(sk) and float(pc.skills[sk]) > 0.0).size()
	check("8: Skills: a picture a skill", icons.size() >= cards and icons.all(func(t): return t.texture != null), "%d pictures, %d skills" % [icons.size(), cards])
	var bars: Array = m.sheet.find_children("*", "ProgressBar", true, false).filter(func(b): return b.has_meta("progress") and b.is_visible_in_tree())
	check("7: Skills: the bar to the next level is blue", not bars.is_empty() and bars.all(func(b): return (b.get_theme_stylebox("fill") as StyleBoxFlat).bg_color.is_equal_approx(Palette.PROGRESS)), "%d" % bars.size())
	_sheet_rules("Skills")
	await _shot("main082_skills")

	# --- 8. News ---
	var others: Array = w.living_people().filter(func(e): return e.id != pc.id and e.kind == "person")
	if others.size() >= 2:
		News.learn(w, pc, {"k": "fell_ill", "p": "", "t": w.time, "a": others[0].id, "nm": others[0].name, "s": "fever"}, others[1].id)
		News.learn(w, pc, {"k": "died", "p": "", "t": w.time - 3 * 86400, "a": others[1].id, "nm": others[1].name, "s": "old_age"}, others[0].id)
	m._open_news("all")
	await _frames(8)
	var rows: Array = m.sheet.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("news_icon") and h.is_visible_in_tree())
	var nh: Array = m.sheet.find_children("*", "Label", true, false).filter(func(l): return l.has_meta("heading") and l.is_visible_in_tree()).map(func(l): return String(l.text))
	check("8: News: a picture a piece", rows.size() >= 2, "%d rows" % rows.size())
	check("8: News: a heading a day", nh.has("Today") and (nh.has("This week") or nh.has("Earlier")), "%s" % [nh])
	_sheet_rules("News")
	await _shot("main082_news")
	m._open_news("prices")
	await _frames(6)
	check("8: Prices: no how-to line", not _text(m.sheet).contains("Green is cheap"), "")

	# --- 8. Realm ---
	m._open_realm()
	await _frames(8)
	_sheet_rules("Realm")
	var chipped: Array = m.sheet.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("stat_chips") and c.is_visible_in_tree())
	check("8: Realm: borders say their reasons as pictures", not chipped.is_empty() or not _text(m.sheet).contains("Borders and draw"), "")
	check("8: Realm: no how-to note", not _text(m.sheet).contains("Talk to another village's head to make a pact"), "")
	await _shot("main082_realm")

	# --- 8. The band ---
	m._open_band()
	await _frames(8)
	var pairs: Array = m.sheet.find_children("*", "GridContainer", true, false).filter(func(g): return g.has_meta("pairs") and g.is_visible_in_tree())
	check("8: Band: the kinds two to a row", not pairs.is_empty() and pairs[0].get_child_count() >= 4, "%d" % pairs.size())
	check("8: Band: no how-to note", not _text(m.sheet).contains("Set what you're going to do"), "")
	_sheet_rules("Band")
	await _shot("main082_band")

	# --- Talk ---
	if not others.is_empty():
		var o = others[0]
		if pc.pos != null:
			o.pos = pc.pos + Vector2i(1, 0)
			o.action = null
		m._open_talk(o)
		await _frames(8)
		_sheet_rules("Talk")
		await _shot("main082_talk")
	m.sheet.close()
	await _frames(2)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _in_button(c: Node) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is Button:
			return true
		p = p.get_parent()
	return false
