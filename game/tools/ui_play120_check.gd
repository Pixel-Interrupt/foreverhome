extends SceneTree
## 1.2: the designer's playtest notes of 2026-12-25 (playtest of 1.1), on the real screen (411 x 888):
##  - status_full_text: the weather line is cut off by the clock ("Snowstorm · Isolation · for…"); a tap
##    on it opens The year, and that sheet's first line is the whole line, statuses and all
##  - season_no_cat_grazes: The year has no "Cat grazes" row (the cat grazes in no season)
##  - season_sheet_text: The year's words read to docs/WRITING.md (no numbers in brackets, no code
##    words, Oxford commas, no "X about" rows)
##  - health_effects_meaning: the Health sheet says what each effect on the player means now
##    (Drenched, a lost eye), and nothing for what isn't on them
##  - wait_button_next: the big left button shows its word (Wait, Build, Work's verb, Pause) under a
##    picture to match, legible, and the word never moves the d-pad
##  - menu_icons_right: the main menu's pictures sit further in from the left edge, the words clear of them
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_play120_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]
##       [--only name] [--mockups DIR]
## --mockups DIR: the menu shot at each candidate inset (MOCKUP_INSETS) into DIR, then the check goes on.

const Drench := preload("res://sim/systems/drench.gd")
const MenuPanel := preload("res://view/menu_panel.gd")
const YearCard := preload("res://view/year_card.gd")
const Palette := preload("res://view/palette.gd")

const SCENARIOS := ["status_full_text", "season_no_cat_grazes", "season_sheet_text", "health_effects_meaning", "wait_button_next", "menu_icons_right"]
const MOCKUP_INSETS := [0, 4, 8, 12]

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var mockups := ""
var only := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--mockups")
	if i >= 0 and i + 1 < args.size():
		mockups = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(mockups)
	i = args.find("--only")
	if i >= 0 and i + 1 < args.size():
		only = String(args[i + 1])
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 90000:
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


func _shot(name: String, dir := "") -> void:
	var d := dir if dir != "" else shots
	if d == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(d.path_join(name + ".png"))


func _going(c: Node) -> bool:
	while c != null:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


## Every shown text in the sheet, in order (labels, buttons, rich text).
func _sheet_texts() -> Array:
	var out := []
	for c in m.sheet.find_children("*", "Control", true, false):
		if _going(c) or not c.is_visible_in_tree():
			continue
		if c is Label or c is Button:
			out.append(String(c.text))
		elif c is RichTextLabel:
			out.append(String(c.get_parsed_text()))
	return out


func _find(node: Node, meta: String) -> Array:
	return node.find_children("*", "Control", true, false).filter(func(c): return c.has_meta(meta) and not _going(c))


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(60)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var pc = m.world.pc_entity()
	for nid in m.defs.ids("needs"):
		pc.needs[nid] = 100.0
	if only != "" and not only in SCENARIOS:
		check("--only names a scenario (%s)" % ", ".join(SCENARIOS), false, only)
	if mockups != "":
		await _menu_mockups()
	for s in SCENARIOS:
		if only != "" and s != only:
			continue
		print("--- %s" % s)
		await call(s)
		m.sheet.close()
		await _frames(2)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- the weather line, whole, atop The year -----------------------------------------------------

func status_full_text() -> void:
	var pc = m.world.pc_entity()
	pc.ai[Drench.KEY] = Drench.DRENCHED_AT + 10   # a status after the weather
	var inj: String = "lost_eye" if m.defs.has("injuries", "lost_eye") else String(m.defs.ids("injuries")[0])
	pc.injuries.append({"id": inj, "treated": false, "at": m.world.time})
	m._refresh_hud()
	await _frames(3)
	var full: String = m.full_status_line()
	check("the full line holds the weather line and the statuses (%s)" % full, full.begins_with(String(m.hud._place.text)) and full.contains("Drenched") \
			and full.contains(String(m.defs.get_def("injuries", inj).label)), full)
	m.hud.date_tapped.emit()   # the tap on the date and weather lines
	await _frames(4)
	var line: Array = _find(m.sheet, "full_line")
	check("a tap on the line opens The year", String(m.sheet._title.text).begins_with("The year"), String(m.sheet._title.text))
	check("...its first line is the whole line", not line.is_empty() and String(line[0].text) == full, str(line.map(func(l): return l.text)))
	if not line.is_empty():
		var first: Control = null
		for c in _sheet_texts_controls():
			first = c
			break
		check("...at its top", first == line[0], first.name if first != null else "nothing")
		var lab: Label = line[0]
		check("...and none of it cut off", lab.autowrap_mode != TextServer.AUTOWRAP_OFF and lab.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING and lab.get_visible_line_count() == lab.get_line_count(),
				"%d of %d lines" % [lab.get_visible_line_count(), lab.get_line_count()])
	await _shot("play120_year_top")
	pc.ai.erase(Drench.KEY)
	pc.injuries = pc.injuries.filter(func(x): return String(x.get("id", "")) != inj)
	m._refresh_hud()


func _sheet_texts_controls() -> Array:
	return m.sheet._rows.find_children("*", "Control", true, false).filter(func(c): return not _going(c) and c.is_visible_in_tree() and (c is Label or c is Button or c is RichTextLabel))


# --- no "Cat grazes" ----------------------------------------------------------------------------

func season_no_cat_grazes() -> void:
	m._open_year()
	await _frames(4)
	var cards: Array = m.sheet.find_children("*", "Control", true, false).filter(func(c): return c is YearCard and not _going(c))
	check("The year has its card", not cards.is_empty(), "")
	if cards.is_empty():
		return
	var labels: Array = cards[0].rows.map(func(r): return String(r.label))
	check("no cat row (%s)" % ", ".join(labels), not labels.any(func(l): return l.to_lower().contains("cat")), str(labels))
	var grazers := []
	for aid in m.defs.ids("animals"):
		var a: Dictionary = m.defs.get_def("animals", aid)
		if a.has("livestock") and not a.livestock.get("grazes", []).is_empty():
			grazers.append(String(a.label))
	check("...every kind that grazes still has its row (%s)" % ", ".join(grazers), grazers.all(func(g): return labels.any(func(l): return l.begins_with(g))), str(labels))
	check("...and every row has a bar", cards[0].rows.all(func(r): return not r.spans.is_empty()), str(cards[0].rows.filter(func(r): return r.spans.is_empty()).map(func(r): return r.label)))


# --- The year's words --------------------------------------------------------------------------

func season_sheet_text() -> void:
	m._open_year()
	await _frames(4)
	var texts: Array = _sheet_texts().filter(func(t): return t != "Close" and t != "")
	var cards: Array = m.sheet.find_children("*", "Control", true, false).filter(func(c): return c is YearCard and not _going(c))
	var labels: Array = cards[0].rows.map(func(r): return String(r.label)) if not cards.is_empty() else []
	var all: Array = texts + labels + (cards[0].drawn_words() if not cards.is_empty() else [])
	var bad := []
	var bracket := RegEx.create_from_string("\\([^)]*\\d[^)]*\\)")
	var code := RegEx.create_from_string("[a-z]+_[a-z]+")
	var two_and := RegEx.create_from_string("\\w+, \\w+ and ")   # a list of three missing its serial comma
	for t in all:
		if bracket.search(t) != null or code.search(t) != null or two_and.search(t) != null:
			bad.append(t)
	check("no numbers in brackets, code words, or lists missing their serial comma", bad.is_empty(), str(bad))
	check("the rows say what is about plainly, not \"X about\"", not labels.any(func(l): return l.ends_with(" about")), str(labels))
	check("...nor the work's own words (\"Gather\", \"Dig\")", not labels.any(func(l): return l.begins_with("Gather ") or l.begins_with("Dig ")), str(labels))
	var key: String = texts.filter(func(t): return t.begins_with("Green"))[0] if texts.any(func(t): return t.begins_with("Green")) else ""
	check("the key under the card reads short (%s)" % key, key != "" and key.length() <= 240 and not key.contains(";") and not key.contains("°"), key)
	await _shot("play120_year")


# --- what each effect means ---------------------------------------------------------------------

func health_effects_meaning() -> void:
	var pc = m.world.pc_entity()
	pc.ai.erase(Drench.KEY)
	pc.ai.erase("ward")
	var injuries_was: Array = pc.injuries.duplicate(true)
	var conditions_was: Array = pc.conditions.duplicate(true)
	pc.injuries.clear()
	pc.conditions.clear()
	m._open_health()
	await _frames(4)
	check("nothing on you: no \"On you now\"", not _sheet_texts().has("On you now") and _find(m.sheet, "effect").is_empty(), str(_find(m.sheet, "effect").map(func(e): return e.get_meta("effect"))))
	pc.ai[Drench.KEY] = Drench.DRENCHED_AT + 10
	pc.injuries.append({"id": "lost_eye", "treated": true, "at": m.world.time})
	pc.injuries.append({"id": "scar", "treated": true, "at": m.world.time})
	m._open_health()
	await _frames(4)
	var rows: Array = _find(m.sheet, "effect")
	var said: Array = rows.map(func(r): return String(r.get_meta("words")))
	var names: Array = rows.map(func(r): return String(r.get_meta("effect")))
	check("Drenched and a lost eye each say what they mean (%s)" % " / ".join(said), names == ["Drenched", "Lost eye"] \
			and said[0].contains("cold") and said[1].contains("shots"), str(said))
	check("...a scar, which changes nothing, isn't listed; nor a ward that isn't there", not names.has("Scar") and not names.has("Warded"), str(names))
	check("...short and plain: no numbers, no brackets", said.all(func(s): return s.length() <= 120 and not s.contains("(") and RegEx.create_from_string("\\d").search(s) == null), str(said))
	var head_at := -1
	var texts: Array = _sheet_texts()
	head_at = texts.find("On you now")
	check("...under \"On you now\", before the injuries", head_at >= 0 and (texts.find("Injuries") < 0 or head_at < texts.find("Injuries")), str(texts.slice(0, 8)))
	await _shot("play120_health")
	pc.ai.erase(Drench.KEY)
	pc.injuries = injuries_was
	pc.conditions = conditions_was


# --- the big left button's word and picture --------------------------------------------------------

func wait_button_next() -> void:
	var pc = m.world.pc_entity()
	var hud = m.hud
	var b: Button = hud.hold_button
	pc.action = null
	hud.hold_button.set_pressed_no_signal(false)
	m._refresh_hud()
	await _frames(4)
	var word: Label = b.get_meta("centre_word")
	var pad_at: Vector2 = hud.pad.global_position
	check("idle: the button says Wait, legibly (%s)" % _seen(word, b), b.text == "Wait" and _legible(word, b), _seen(word, b))
	check("...under the hourglass", String(b.get_meta("hold_icon", "stat:time")) == "stat:time", String(b.get_meta("hold_icon", "")))
	await _shot("play120_wait")
	# at work: the work's own verb, and its skill's picture
	var proc := ""
	for pid in m.defs.ids("processes"):
		var d: Dictionary = m.defs.get_def("processes", pid)
		if String(d.get("kind", "")) == "gather" and String(d.get("skill", "")) == "foraging":
			proc = String(pid)
			break
	pc.action = {"type": "work", "process": proc, "progress": 0, "repeat": true}
	m._refresh_hud()
	await _frames(4)
	var verb: String = m.hold_verb(pc)
	check("at work (%s): the button says %s (%s)" % [proc, verb, _seen(word, b)], verb != "" and b.text == verb and _legible(word, b), _seen(word, b))
	var made: String = String(m.defs.get_def("processes", proc).outputs[0].item)
	check("...under what it makes (%s)" % made, String(b.get_meta("hold_icon", "")) == "item:" + made, String(b.get_meta("hold_icon", "")))
	check("...and the line above names the button (\"Tap %s\")" % verb, not String(hud._status.text).contains("Tap Work") and (not String(hud._status.text).contains(" Tap ") or String(hud._status.text).contains("Tap %s" % verb)), String(hud._status.text))
	check("...and the d-pad hasn't moved", hud.pad.global_position == pad_at, "%s -> %s" % [pad_at, hud.pad.global_position])
	await _shot("play120_work")
	# the picture for each thing a tap may do
	var keys := {}
	for act in ["wait", "build", "talk", "learn", "fight", "walk"]:
		keys[act] = m.hold_icon_key(pc, act) if act != "work" else ""
	check("a picture for each: %s" % str(keys), keys.wait == "stat:time" and keys.build == "stat:tool" and keys.talk == "stat:talk" and keys.learn == "stat:skills" and keys.fight == "stat:melee", str(keys))
	# running: Pause, with the pause bars
	hud.hold_button.set_pressed_no_signal(true)
	m._refresh_hud()
	await _frames(4)
	check("running: Pause, legibly (%s)" % _seen(word, b), b.text == "Tap to pause" and _legible(word, b), _seen(word, b))
	check("...with the pause picture", String(b.get_meta("hold_icon", "")) == "pause", String(b.get_meta("hold_icon", "")))
	await _shot("play120_pause")
	hud.hold_button.set_pressed_no_signal(false)
	# the longest word any process gives still fits the word's line
	var longest := ""
	for pid in m.defs.ids("processes"):
		var v := String(m.defs.get_def("processes", pid).get("label", "")).get_slice(" ", 0)
		if v.length() > longest.length():
			longest = v
	pc.action = null
	m._refresh_hud()
	await _frames(2)
	var f: Font = word.get_theme_font("font")
	var lw: float = f.get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, word.get_theme_font_size("font_size")).x
	check("the longest verb (%s, %.0f px) fits the word's line (%.0f px)" % [longest, lw, word.size.x], lw <= word.size.x and hud.pad.global_position == pad_at, "")


func _seen(word: Label, b: Button) -> String:
	return "\"%s\" at %s in %s, %d line(s), shown %s" % [word.text, word.get_global_rect(), b.get_global_rect(), word.get_visible_line_count(), word.is_visible_in_tree()]


## The word is shown, whole, inside the button, at a readable height, and under the picture.
func _legible(word: Label, b: Button) -> bool:
	var r: Rect2 = word.get_global_rect()
	var br: Rect2 = b.get_global_rect()
	var pic: Control = word.get_parent().get_child(0)
	var f: Font = word.get_theme_font("font")
	var tw: float = f.get_string_size(word.text, HORIZONTAL_ALIGNMENT_LEFT, -1, word.get_theme_font_size("font_size")).x
	return word.is_visible_in_tree() and word.text == b.text and r.size.y >= 10.0 and br.encloses(r) and tw <= r.size.x + 0.5 \
			and pic.get_global_rect().end.y <= r.position.y + 1.0 and word.get_visible_line_count() >= 1


# --- the menu's pictures, further in ------------------------------------------------------------

func menu_icons_right() -> void:
	m._open_menu()
	await _frames(4)
	var bad := []
	var seen := 0
	for b in m.menu.find_children("*", "Button", true, false):
		if not b.has_meta("menu_pic") or not b.is_visible_in_tree():
			continue
		seen += 1
		var tr: TextureRect = b.get_meta("menu_pic")
		var m0: Vector2 = b.get_meta("menu_m0", Vector2.ZERO)
		var sb: StyleBox = b.get_theme_stylebox("normal")
		if absf(tr.position.x - (m0.x + MenuPanel.icon_inset)) > 0.5 or sb.content_margin_left < tr.position.x + tr.size.x:
			bad.append("%s: picture at %.0f, words from %.0f" % [b.text, tr.position.x, sb.content_margin_left])
	check("the menu's pictures sit %d px further in, the words clear of them (%d buttons)" % [MenuPanel.icon_inset, seen], seen > 5 and bad.is_empty() and MenuPanel.icon_inset > 0, str(bad))
	await _shot("play120_menu")
	m.menu.hide()


## The menu at each candidate inset (the mockups the designer asked for), then back as built.
func _menu_mockups() -> void:
	var built: int = MenuPanel.icon_inset
	m._open_menu()
	for v in MOCKUP_INSETS:
		MenuPanel.icon_inset = v
		for b in m.menu.find_children("*", "Button", true, false):
			if b.has_meta("menu_pic"):
				b.remove_meta("menu_laid")
				MenuPanel._lay_out(b)
		await _frames(4)
		await _shot("menu_inset_%02d%s" % [v, "_built" if v == built else ""], mockups)
	MenuPanel.icon_inset = built
	for b in m.menu.find_children("*", "Button", true, false):
		if b.has_meta("menu_pic"):
			b.remove_meta("menu_laid")
			MenuPanel._lay_out(b)
	m.menu.hide()
