extends SceneTree
## 0.83 Strike Out on the real screen (411 x 888; view/found_card.gd, sim/systems/strikeout.gd):
##   1. A founder's lot out past every border, a night slept there: the card comes up by itself, modal
##      (a tap outside leaves it up), its name line filled with a suggestion.
##   2. Suggest another gives another name; typing one relabels "Found <name>".
##   3. Not yet closes it, puts the asking off a week, and it doesn't come back up.
##   4. Realm has "Found a village here"; it opens the same card (Back to Realm); Found (a second tap)
##      founds it: the player's home is the new village, by the name typed; Realm's row is gone.
## Nothing visible runs past the right edge. Screenshots to --shots.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_strikeout083_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Strikeout := preload("res://sim/systems/strikeout.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Clock := preload("res://sim/core/clock.gd")
const Tiers := preload("res://sim/systems/tiers.gd")

const PHONE_W := 411.0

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
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await _frames(4)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text).begins_with(words) and b.is_visible_in_tree():
			return b
	return null


## Whether a visible label on the sheet says `words`.
func _has_text(words: String) -> bool:
	for c in m.sheet.find_children("*", "", true, false):
		if (c is Label or c is RichTextLabel) and c.is_visible_in_tree() and String(c.text).contains(words):
			return true
	return false


func _edit() -> LineEdit:
	var got: Array = m.sheet.find_children("*", "LineEdit", true, false).filter(func(c): return c.is_visible_in_tree())
	return got[0] if not got.is_empty() else null


func _title() -> String:
	return m.sheet._title.text if m.sheet.visible else "(closed)"


## Something visible running past the phone's right edge, or "".
func _over(top: Node) -> String:
	for c in top.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not (c is ScrollBar) and c.get_global_rect().end.x > PHONE_W + 1.0:
			return "%s '%s' ends at %.0f" % [c.get_class(), String(c.get("text")) if c.get("text") != null else "", c.get_global_rect().end.x]
	return ""


func _room(w, p: Vector2i, size: Vector2i) -> bool:
	for dy in size.y:
		for dx in size.x:
			var q := p + Vector2i(dx, dy)
			if not w.map.in_bounds(q) or not w.map.walkable(q) or w.structure_at(q) != null or w.map.has_tag(q, "water"):
				return false
	return true


## The open ground nearest home past every village's ground and border.
func _site(w, defs, pc) -> Vector2i:
	var home := Places.area(w, Places.home_id(w, pc)).get_center()
	var best := Vector2i(-1, -1)
	var bd := INF
	for y in range(4, int(w.map.height) - 12, 3):
		for x in range(4, int(w.map.width) - 14, 3):
			var p := Vector2i(x, y)
			var d := (Vector2(p) - Vector2(home)).length()
			if d >= bd or Strikeout.place_refusal(w, defs, pc, p + Vector2i(2, 2), Rect2i(p, Vector2i(10, 8)).grow(16)) != "" or not _room(w, p, Vector2i(10, 8)):
				continue
			best = p
			bd = d
	return best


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
	if m.sheet.visible:
		m.sheet.close()
	var pc = w.pc_entity()
	var old: String = Places.home_id(w, pc)
	var site := _site(w, defs, pc)
	if site.x < 0:
		check("a site out past every border", false)
		_end()
		return
	# --- 0. (0.83.3) out there with nothing built: Realm's row says why not yet, and its card says it plainly ---
	pc.action = null
	pc.pos = site + Vector2i(1, 1)
	Tiers.update(w, defs)
	Strikeout.woke(w, defs, pc)
	check("0: nothing built: not asked", not Strikeout.asking(pc), "%s" % [Strikeout.state(pc)])
	m._open_realm()
	await _frames(4)
	var short_row = _button("A village here? Not yet")
	check("0: Realm has the row, not yet", short_row != null and _button("Found a village here") == null)
	if short_row != null:
		short_row.pressed.emit()
		await _frames(4)
	check("0: its card says what's missing", _title() == "A village here?" and _has_text("Not a start yet"), _title())
	await _shot("realm_not_yet")
	m.sheet.close()
	await _frames(2)
	# 1.5 (realm_already_village): back in the village, the spot slept at is not "here"
	var out_there: Vector2i = pc.pos
	pc.pos = Places.home_area(w, pc).get_center()
	Tiers.update(w, defs)
	m._open_realm()
	await _frames(4)
	check("a_village_already_stands_here", _button("A village here? Not yet") == null and _button("Found a village here") == null
			and _has_text("%s already stands here" % Places.label(w, old)), _title())
	await _shot("realm_already_village")
	m.sheet.close()
	await _frames(2)
	pc.pos = out_there
	Tiers.update(w, defs)
	# --- 1. the lot, a night there: the card comes up ---
	var hut: Dictionary = w.add_structure(defs, "hut", site, 8.0)
	w.add_structure(defs, "campfire", site + Vector2i(4, 1), 8.0)
	w.add_structure(defs, "field", site + Vector2i(0, 4))
	var q := ceili(10.0 * Raids.per_day_food(defs) / float(defs.get_def("items", "dried_meat").properties.nutrition))
	Inventory.add(hut.storage, "dried_meat", q)
	w.ledger_change("dried_meat", q)
	pc.action = null
	pc.pos = site + Vector2i(1, 1)
	Tiers.update(w, defs)
	m.map_view.refresh()
	Strikeout.woke(w, defs, pc)
	check("1: the lot is asked about as they wake", Strikeout.asking(pc), Strikeout.refusal(w, defs, pc))
	m._refresh_hud()
	await _frames(8)
	check("1: the card comes up by itself", _title() == "A village here?", _title())
	var edit := _edit()
	check("1: a name line, filled with a suggestion", edit != null and edit.text != "" and Strikeout.name_refusal(w, defs, edit.text) == "", str(edit.text if edit != null else null))
	check("1: nothing runs past the right edge", _over(m.sheet) == "", _over(m.sheet))
	# 0.82's rules: numbers and pictures, not sentences; no lines under the buttons
	var r: Dictionary = Strikeout.reckon(w, defs, pc)
	var bars: Array = m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("bar_row") and String(h.get_meta("bar_row")) == "Draw")
	var shows := ""
	if not bars.is_empty():
		for l in bars[0].find_children("*", "Label", true, false):
			if l.has_meta("value"):
				shows = String(l.get_meta("value"))
	check("1: the draw as a bar, draw / enough", shows == "%d/%d" % [int(r.draw), Strikeout.FOUND_DRAW], shows)
	var chips: Array = m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("chip") and h.has_meta("stat"))
	var want := 0
	for v in r.parts:
		if roundi(float(v)) > 0:
			want += 1
	check("1: the parts as icon + number chips", chips.size() == want and chips.all(func(c): return c.get_child(0) is TextureRect and String(c.get_meta("chip")).is_valid_int()), "%d chips, %d parts" % [chips.size(), want])
	var texts: Array = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return String(l.text))
	var leave_line := "You leave %s; you head %s." % [Places.mid(w, old), edit.text]
	check("1: one short line: who you leave, what you head", texts.has(leave_line), "%s" % [texts])
	check("1: no heading over the name, no how-to", not texts.any(func(t): return t.to_lower() == "its name" or t.length() > 60), "%s" % [texts])
	var fb0 = _button("Found ")
	check("1: no line under Found", fb0 != null and fb0.get_index() == fb0.get_parent().get_child_count() - 1 or (fb0 != null and not (fb0.get_parent().get_child(fb0.get_index() + 1) is Label)))
	var sa = _button("Suggest another")
	check("1: Suggest another beside the name, half the row or less", sa != null and edit != null and sa.get_parent() == edit.get_parent() and sa.size.x <= 411.0 / 2.0, str(sa.size.x if sa != null else -1))
	await _shot("card")
	m.sheet._dim_tapped()
	await _frames(3)
	check("1: modal: a tap outside leaves it up", _title() == "A village here?", _title())
	# --- 2. Suggest another, typing a name ---
	var first := edit.text if edit != null else ""
	var sug = _button("Suggest another")
	check("2: Suggest another", sug != null)
	if sug != null:
		sug.pressed.emit()
		await _frames(3)
	check("2: another name", edit != null and edit.text != first and edit.text != "", "%s -> %s" % [first, edit.text if edit != null else ""])
	check("2: Found <the suggestion>", _button("Found " + edit.text) != null, edit.text)
	edit.text = "hollin ford"
	edit.text_changed.emit(edit.text)
	await _frames(2)
	check("2: typing relabels it, tidied", _button("Found Hollin Ford") != null)
	check("2: ...and the line under the name", m.sheet._rows.find_children("*", "Label", true, false).any(func(l): return String(l.text) == "You leave %s; you head Hollin Ford." % Places.mid(w, old)))
	await _shot("card_named")
	# --- 3. Not yet ---
	check("3: one Not yet: the bar, no row as well", _button("Not yet") == null and m.sheet.close_button.text == "Not yet", m.sheet.close_button.text)
	m.sheet.close_button.pressed.emit()
	await _frames(3)
	check("3: Not yet closes it", not m.sheet.visible, _title())
	check("3: ...and puts the asking off a week", not Strikeout.asking(pc) and int(Strikeout.state(pc).get("r", 0)) == Clock.day(w.time) + Strikeout.ASK_REST_DAYS, "%s" % [Strikeout.state(pc)])
	m._refresh_hud()
	await _frames(5)
	check("3: it doesn't come back up", not m.sheet.visible, _title())
	# --- 4. Realm: Found a village here ---
	m._open_realm()
	await _frames(4)
	var row = _button("Found a village here")
	check("4: Realm has Found a village here", row != null)
	check("4: Realm runs past no edge", _over(m.sheet) == "", _over(m.sheet))
	await _shot("realm")
	if row != null:
		row.pressed.emit()
		await _frames(4)
	check("4: it opens the same card", _title() == "A village here?", _title())
	check("4: Back to Realm", m.sheet.close_button.text == "Back to Realm", m.sheet.close_button.text)
	check("4: from Realm, a Not yet row", _button("Not yet") != null)
	edit = _edit()
	if edit != null:
		edit.text = "Hollin Ford"
		edit.text_changed.emit(edit.text)
		await _frames(2)
	var fb = _button("Found Hollin Ford")
	check("4: Found Hollin Ford", fb != null)
	if fb != null:
		fb.pressed.emit()
		await _frames(2)
		check("4: the first tap only asks", Places.home_id(w, pc) == old and m.sheet.visible)
		fb.pressed.emit()
		await _frames(4)
	var home: String = Places.home_id(w, pc)
	check("4: founded: home is the new village", home != old and Places.label(w, home) == "Hollin Ford", "%s %s" % [home, Places.label(w, home)])
	check("4: the card closed", not m.sheet.visible, _title())
	await _frames(20)
	await _shot("founded")
	m._open_realm()
	await _frames(4)
	check("4: Realm's row is gone once founded", _button("Found a village here") == null)
	await _shot("realm_after")
	m.sheet.close()
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
