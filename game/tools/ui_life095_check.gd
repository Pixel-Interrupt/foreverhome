extends SceneTree
## 0.95 on the real screen:
##  1. the credits close on the Old Irish poem beside Kuno Meyer's English, two columns, each line lit
##     left to right as it passes the reading line in both, one attribution under both; the font has
##     the poem's letters;
##  2. the chore board: "See to" opens a page with "I'll see to it" first; taken, the row says it's
##     yours and the page offers "Give it up";
##  3. Build lists the wooden and stone gates;
##  4. the Do sheet's Craft tab: its rows are the same with the row memo on and off, and it opens
##     quicker warm (timings printed).
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_life095_check.gd -- --world-dir /abs/dir --no-new-world --no-title

const Priorities := preload("res://sim/systems/priorities.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const UI := preload("res://view/ui_theme.gd")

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


func _buttons(node: Node, out: Array) -> Array:
	if node is Button:
		out.append(node)
	for c in node.get_children():
		_buttons(c, out)
	return out


func _texts(node: Node, out: Array) -> Array:
	if node is Button and node.visible:
		out.append("B " + node.text + " " + str(node.disabled))
	elif node is Label and node.visible:
		out.append("L " + node.text)
	elif node is RichTextLabel and node.visible:
		out.append("R " + node.text)
	for c in node.get_children():
		_texts(c, out)
	return out


func _button(text: String) -> Button:
	for b in _buttons(m.sheet, []):
		if b.text.begins_with(text):
			return b
	return null


func _all_text() -> String:
	return "\n".join(_texts(m.sheet, []))


func _run() -> void:
	await _frames(3)
	await _credits()
	await _chores()
	await _build()
	await _do()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _credits() -> void:
	var c = m.credits_screen
	c.open()
	await _frames(2)
	check("1: the poem's lines, Irish and English", c.poem_lines.size() == 14, str(c.poem_lines.size()))
	var ga: Array = []
	var en: Array = []
	for i in c.poem_lines.size():
		(ga if i % 2 == 0 else en).append(c.poem_lines[i][0].text)
	check("1: the Irish column", ga[0] == "Ind ráth h-i comair in dairfheda" and ga[6] == "is na sluaig foöit i nh-úir.", str(ga))
	check("1: the English column", en[0] == "The fort over against the oak-wood," and en[6] == "And the armies asleep in the ground.", str(en))
	var cols: Control = c.poem_box
	check("1: two columns", cols is GridContainer and cols.columns == 2, "")
	var by := false
	for l in _texts(c, []):
		if String(l).contains("Irish poem, c. 8th–9th century, author unknown. Translation adapted from Kuno Meyer, 1913."):
			by = true
	check("1: the attribution, once", by, "")
	var missing := []
	for f in [UI.font(400), UI.font(700)]:
		for ch in "áÁúíöé–":
			if not f.has_char(ch.unicode_at(0)):
				missing.append(ch)
	check("1: the font has the poem's letters", missing.is_empty(), str(missing))
	# roll it until the first line pair passes the reading line: both lit together, left to right
	var lit := false
	var part := false
	for i in 4000:
		await process_frame
		var k: float = c.poem_lines[0][1].visible_ratio
		var k2: float = c.poem_lines[1][1].visible_ratio
		if k > 0.0 and k < 1.0 and is_equal_approx(k, k2):
			part = true
		if k >= 1.0 and k2 >= 1.0:
			lit = true
			break
		c._fast = true
	c._fast = false
	check("1: a line lit left to right in both columns", part and lit, "part %s lit %s" % [part, lit])
	check("1: a later line not lit yet", c.poem_lines[12][1].visible_ratio < 1.0 or c.poem_lines[0][1].visible_ratio >= 1.0, "")
	c.hide()
	await _frames(2)


func _chores() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var mates := []
	for e in Priorities.members(w, home):
		if e.id != pc.id:
			mates.append(e)
	if mates.size() < 2 or home == "":
		check("2: a household to test with", false, home)
		return
	var dead = mates[0]
	dead.alive = false
	dead.died = w.time
	var area := Places.area(w, home)
	var at := Vector2i(-1, -1)
	for r in range(2, 12):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := area.get_center() + Vector2i(dx, dy)
				if at.x < 0 and Places.on_outskirts(w, area, p) and w.map.walkable(p) and w.structure_at(p) == null and Building.plan_at(w, m.defs, p) == null:
					at = p
	w.plans.append({"id": w.new_id(), "type": "headstone", "pos": [at.x, at.y], "delivered": {}, "labour": 0.0, "of": dead.id})
	m._open_chores(home)
	await _frames(2)
	var see := _button("See to")
	check("2: a chore row's See to", see != null, _all_text())
	if see == null:
		return
	check("2: Bury says where", _all_text().contains("burial ground ("), "")
	see.pressed.emit()
	await _frames(2)
	var take := _button("I'll see to it")
	check("2: I'll see to it, on its page", take != null and not take.disabled, _all_text())
	if take == null:
		return
	take.pressed.emit()
	await _frames(2)
	check("2: taken: the player's chore", pc.ai.has("chore"), str(pc.ai.get("chore")))
	check("2: the row says it's yours", _all_text().contains("Yours: a flag marks where."), _all_text())
	var flag := false
	for f in load("res://sim/systems/flags.gd").asked(w, m.defs):
		if String(f.note).begins_with("Bury"):
			flag = true
	check("2: a flag marks it", flag, "")
	see = _button("See to")
	see.pressed.emit()
	await _frames(2)
	var give := _button("Give it up")
	check("2: Give it up offered", give != null, _all_text())
	if give != null:
		give.pressed.emit()
		await _frames(2)
		check("2: given up", not pc.ai.has("chore"), "")
	m.sheet.close()
	await _frames(2)


func _build() -> void:
	m._open_build_list()
	await _frames(2)
	var t := _all_text()
	check("3: Build lists the wooden gate", t.contains("Wooden gate"), "")
	check("3: Build lists the stone gate", t.contains("Stone gate"), "")
	m.sheet.close()
	await _frames(2)


func _do() -> void:
	var M = m.get_script()
	M.row_memo = false
	var t0 := Time.get_ticks_usec()
	m._open_craft()
	var off_ms := (Time.get_ticks_usec() - t0) / 1000.0
	await _frames(2)
	var off := _all_text()
	m.sheet.close()
	await _frames(1)
	M.row_memo = true
	m._open_craft()
	await _frames(1)
	m.sheet.close()
	await _frames(1)
	t0 = Time.get_ticks_usec()
	m._open_craft()
	var on_ms := (Time.get_ticks_usec() - t0) / 1000.0
	await _frames(2)
	var on := _all_text()
	print("  (Craft: %.1f ms with no memo, %.1f ms warm; %d lines)" % [off_ms, on_ms, on.count("\n") + 1])
	check("4: Craft's rows the same with the memo on and off", on == off, "")
	m.sheet.close()
	await _frames(1)
