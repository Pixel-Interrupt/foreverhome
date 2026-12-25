extends SceneTree
## 0.84 (words) on the real screen, at the phone's portrait size: the Mood sheet says whose weights
## they are ("What's weighing on <name>"); the Character sheet has no "Where your nature comes from"
## row (Help has the Nature topic) and calls the life aim a purpose ("Change your purpose"); and
## every sheet.more card (a "… ›" line: a tap opens a card at the sheet's top) is measured once
## opened: the sheet's top, the card's top and its foot on the screen, its words in full (scrolled
## inside the card when they are taller than the room). Each card prints a CARD line: its natural
## height (its words at the card's width), the height shown and the sheet's top.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_words084_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Inventory := preload("res://sim/systems/inventory.gd")
const News := preload("res://sim/systems/news.gd")
const Places := preload("res://sim/systems/places.gd")
const Sheet := preload("res://view/sheet.gd")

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
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _labels(hidden := false) -> Array:
	var out := []
	for nd in m.sheet.find_children("*", "Label", true, false):
		if nd.is_queued_for_deletion() or (not hidden and not nd.is_visible_in_tree()):
			continue
		out.append(nd)
	return out


func _sheet_text(hidden := false) -> String:
	var out := PackedStringArray()
	for nd in m.sheet.find_children("*", "", true, false):
		if not hidden and nd is CanvasItem and not nd.is_visible_in_tree():
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button:
			out.append(String(nd.text))
	return "\n".join(out)


## The sheet's "… ›" lines (Sheet.more): labels in the list ending in the chevron.
func _more_lines() -> Array:
	var out := []
	for l in _labels(true):
		if String(l.text).ends_with("  ›") and m.sheet._rows.is_ancestor_of(l):
			out.append(l)
	return out


func _tap(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		c.gui_input.emit(ev)


## Opens each "… ›" card on the sheet that is up and measures it.
func _cards(sheet_name: String) -> int:
	var found := 0
	var lines := _more_lines()
	for i in lines.size():
		var ls := _more_lines()   # (afresh: a card shown redraws nothing, but be sure)
		if i >= ls.size():
			break
		var l: Label = ls[i]
		var line := String(l.text)
		m.sheet._scroll.ensure_control_visible(l)
		await _frames(3)
		_tap(l)
		await _frames(6)
		found += 1
		_measure(sheet_name, line.trim_suffix("  ›"))
		await _shot("card_%s_%d" % [sheet_name.to_lower().replace(" ", "_"), i])
		_tap(m.sheet._detail)   # (put away: the list's height comes back)
		await _frames(4)
		check("%s: '%s' is put away by a tap" % [sheet_name, line], not m.sheet._detail.visible, "")
	return found


## The card up now: on the screen whole, under the top bar; its words scrolled inside it if taller.
func _measure(sheet_name: String, line: String) -> void:
	var vh: float = m.get_viewport().get_visible_rect().size.y
	var card: Rect2 = m.sheet._detail.get_global_rect()
	var panel_top: float = m.sheet._panel.get_global_rect().position.y
	var limit := 0.0
	if m.sheet.top_bar != null and m.sheet.top_bar.is_visible_in_tree():
		limit = m.sheet.top_bar.get_global_rect().end.y
	var body: Label = m.sheet._detail_body
	var natural: float = Sheet.label_height(body, card.size.x - 16.0)
	var sc = body.get_parent()
	var shown: float = sc.size.y if sc is ScrollContainer else body.size.y
	var title := String(m.sheet._detail_title.text)
	print("CARD %s · %s: natural body %d px, body shown %d px, card %d px (top %d, foot %d), sheet top %d, top bar foot %d, screen %d" % [
			sheet_name, line, roundi(natural), roundi(shown), roundi(card.size.y), roundi(card.position.y), roundi(card.end.y), roundi(panel_top), roundi(limit), roundi(vh)])
	check("%s: the card '%s' is open" % [sheet_name, title], m.sheet._detail.visible, line)
	check("%s: '%s' fits the screen" % [sheet_name, title], panel_top >= limit - 1.0 and card.position.y >= limit - 1.0 and card.end.y <= vh + 1.0,
			"sheet top %d, card %d..%d, top bar foot %d, screen %d" % [roundi(panel_top), roundi(card.position.y), roundi(card.end.y), roundi(limit), roundi(vh)])
	# 0.87 (playtest: "Make the help text page the size of the entire sheet"): the card is the sheet while it
	# is up (was: it sat over the list and left it some room); the list waits, hidden, where it was
	check("%s: '%s' is the sheet while it is up (the list hidden)" % [sheet_name, title], not m.sheet._scroll.visible and m.sheet._panel.get_global_rect().grow(1.0).encloses(card),
			"list shown %s, card %s, panel %s" % [m.sheet._scroll.visible, card, m.sheet._panel.get_global_rect()])
	if natural > shown + 2.0:
		check("%s: '%s' scrolls inside the card" % [sheet_name, title], sc is ScrollContainer and sc.get_v_scroll_bar().max_value >= natural - 2.0,
				"natural %d, shown %d, scroll to %d" % [roundi(natural), roundi(shown), roundi(sc.get_v_scroll_bar().max_value) if sc is ScrollContainer else -1])


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	print("screen %s" % m.get_viewport().get_visible_rect().size)
	# --- the Mood sheet: whose weights
	m._open_mood()
	await _frames(10)
	var want := "What's weighing on %s" % pc.name
	check("the_mood_heading_names_them", _labels().any(func(l): return String(l.text) == want), _sheet_text().left(300))
	check("no_bare_heading", not _labels().any(func(l): return String(l.text) == "What's weighing"), "")
	await _shot("mood")
	m.sheet.close()
	await _frames(4)
	# --- the Character sheet: no nature row; purpose, not aim
	pc.ai["aim"] = {"id": "friends", "skill": "", "since": w.time}
	m._open_character()
	await _frames(10)
	var t := _sheet_text(true)
	check("no_nature_row", not t.contains("Where your nature comes from"), "")
	check("change_your_purpose", t.contains("Change your purpose") and not t.contains("Change your aim"), t.substr(maxi(0, t.find("Change")), 80))
	check("no_aim_word_on_the_sheet", not t.to_lower().contains(" aim ") and not t.to_lower().contains(" aim.") and not t.to_lower().contains("aims"), t.substr(maxi(0, t.to_lower().find(" aim")), 80))
	var on_char := await _cards("Character")
	# a card taller than the screen (what the nature row showed, now Help's Nature topic): capped, scrolled inside
	m.sheet.describe("Your nature", load("res://view/help.gd").nature_words(defs, false))
	await _frames(6)
	_measure("Character", "a card taller than the screen")
	check("the_tall_card_is_capped", m.sheet._detail_scroll.size.y < Sheet.label_height(m.sheet._detail_body, m.sheet._detail.size.x - 16.0) - 100.0, "")
	await _shot("card_tall")
	m.sheet._detail_scroll.scroll_vertical = 100000
	await _frames(4)
	check("the_tall_card_scrolls_to_its_end", m.sheet._detail_scroll.scroll_vertical > 100, "%d" % m.sheet._detail_scroll.scroll_vertical)
	await _shot("card_tall_end")
	_tap(m.sheet._detail)
	await _frames(4)
	check("the_tall_card_is_put_away", not m.sheet._detail.visible, "")
	m.sheet.close()
	await _frames(4)
	pc.ai.erase("aim")
	m._open_character()
	await _frames(10)
	t = _sheet_text(true)
	check("no_purpose_yet", t.contains("no purpose in life yet") and t.contains("Choose what you're living for"), t.substr(maxi(0, t.find("Purpose")), 160))
	m.sheet.close()
	await _frames(4)
	# --- every other sheet with a "… ›" card
	var total := on_char
	m._open_skills()
	await _frames(10)
	total += await _cards("Skills")
	m.sheet.close()
	await _frames(4)
	m._open_need_you()
	await _frames(10)
	total += await _cards("Need you")
	m.sheet.close()
	await _frames(4)
	m._open_build_list()
	await _frames(10)
	total += await _cards("Build")
	m.sheet.close()
	await _frames(4)
	var had_spells: Array = pc.spells.duplicate()
	pc.spells.clear()
	m._open_magic()
	await _frames(10)
	total += await _cards("Cast (no spells)")
	m.sheet.close()
	await _frames(4)
	for sp in ["firebolt", "dark_art", "warmth_weave"]:
		if defs.has("spells", sp) and not sp in pc.spells:
			pc.spells.append(sp)
	Inventory.add(pc.inventory, "staff", 1)
	w.ledger_change("staff", 1)
	m._open_magic()
	await _frames(10)
	total += await _cards("Cast")
	m.sheet.close()
	await _frames(4)
	pc.spells = had_spells
	var home := Places.home_id(w, pc)
	var heard := false
	for pid in ["brackenford", "eastmere", "hermitage"]:
		if pid != home:
			var it: Dictionary = News.prices_of(w, defs, pid)
			if not it.is_empty():
				News.learn(w, pc, it)
				heard = true
	m._open_news("prices")
	await _frames(10)
	if heard:
		total += await _cards("Prices")
	m.sheet.close()
	await _frames(4)
	print("cards measured: %d" % total)
	check("every_kind_of_card_was_measured", total >= 7, "%d" % total)   # (0.99, skills_no_how: the Skills page lost its "How skills grow" card)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
