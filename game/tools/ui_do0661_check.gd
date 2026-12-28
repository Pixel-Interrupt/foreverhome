extends SceneTree
## 0.66.1 (playtest: "Do > Here - if there isn't anything, don't show the Here menu at all.
## Otherwise it defaults to a blank sheet. Default to Craft if there's nothing in Here."), on the
## real screen, headless:
##  - standing where Here has nothing (an empty pack, open ground), Do opens on Craft and its tabs
##    have no Here to open (1.3: its slot is kept, greyed); Do still keeps Here as the tab to come back to;
##  - where Here has rows, Do opens on Here and the tab is there, from every other tab too;
##  - working out whether Here has anything leaves the sheet showing exactly what it showed.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_do0661_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Palette := preload("res://view/palette.gd")
const Rows := preload("res://view/rows.gd")
const Sheet := preload("res://view/sheet.gd")
const UI := preload("res://view/ui_theme.gd")
const Pictures := preload("res://view/pictures.gd")
const ItemChips := preload("res://view/item_chips.gd")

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
	if n > 20000:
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


func _live(list: Array) -> Array:
	return list.filter(func(c): return not _going(c))


func _going(c: Node) -> bool:
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _buttons() -> Array:
	return _live(m.sheet._rows.find_children("*", "Button", true, false))


func _button(start: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start):
			return b
	return null


func _tabs() -> Array:
	# 1.3 (do_tab_icons): the tabs are the bar at the sheet's foot; an empty Here keeps its slot, greyed,
	# so "no Here" reads as no Here that can be opened
	return m.sheet.tab_buttons().filter(func(b): return not b.has_meta("tab_greyed")).map(func(b): return [String(b.text), b.button_pressed])


func _folds() -> Array:
	return _buttons().filter(func(b): return b.has_meta("fold")).map(func(b): return String(b.text).strip_edges())


func _open_fold(word: String) -> void:
	for b in _buttons():
		if b.has_meta("fold") and not bool(b.get_meta("fold_open", false)) and String(b.text).contains(word):
			b.pressed.emit()


func _on_button(c: Node) -> bool:
	var p := c.get_parent()
	while p != null and p != m.sheet._rows:
		if p is Button:
			return true
		p = p.get_parent()
	return false


func _chips(b: Button) -> Array:   # [stat id, text, tone] of a compact row's chips
	var out := []
	for h in b.find_children("*", "HBoxContainer", true, false):
		if h.has_meta("chip"):
			out.append([String(h.get_meta("stat", "")), String(h.get_meta("chip")), String(h.get_meta("tone", ""))])
	return out


## A tap as the finger gives it (held `hold_ms`): down, then up where it went down.
func _tap(c: Control, hold_ms := 0) -> void:
	var p: Vector2 = c.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p
	down.global_position = p
	root.push_input(down, true)
	if hold_ms > 0:
		await create_timer(hold_ms / 1000.0).timeout
	else:
		await process_frame
	var up := down.duplicate()
	up.pressed = false
	root.push_input(up, true)


func _give(item: String, qty: int) -> void:
	Inventory.add(m.world.pc_entity().inventory, item, qty)
	m.world.ledger_change(item, qty)


func _run() -> void:
	await _frames(10)
	var w = m.world
	var pc = w.pc_entity()
	m._stop_time()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400   # (no offers over the sheets)
	for k in pc.needs:
		pc.needs[k] = 90.0
	var start: Vector2i = pc.pos
	var kept: Array = pc.inventory.duplicate(true)

	# --- where Here has rows: a torch to light ---
	_give("torch", 1)
	var kept_torch: Array = pc.inventory.duplicate(true)
	m._do_last = ""
	m.hud.do_pressed.emit()
	await _frames(3)
	var here_rows: bool = m._here_any()
	check("with a torch to light, Here has something", here_rows, "")
	check("and Do opens on Here, its tab first", m.sheet._title.text == "What to do here" and not _tabs().is_empty() and _tabs()[0] == ["Here", true], str(_tabs()))
	m._open_craft()
	await _frames(2)
	check("Craft's tabs have Here while it has rows", _tabs().any(func(t): return t[0] == "Here"), str(_tabs()))

	# --- the probe leaves the sheet as it was ---
	var before: Array = _buttons().map(func(b): return String(b.text))
	var rows_before: int = _live(m.sheet._rows.get_children()).size()
	var t0 := Time.get_ticks_usec()
	m._here_any()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	await _frames(1)
	check("working out Here leaves the sheet's rows as they were", _buttons().map(func(b): return String(b.text)) == before and _live(m.sheet._rows.get_children()).size() == rows_before,
			"%s / %s" % [before, _buttons().map(func(b): return String(b.text))])
	print("  (working out Here took %.1f ms)" % ms)
	m.sheet.close()

	# --- where Here has nothing ---
	pc.inventory.clear()   # (1.2: with no pickaxe on you, open ground offers no digging out either)
	var empty := Vector2i(-1, -1)
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if empty.x >= 0 or (absi(dx) != r and absi(dy) != r):
					continue
				var p := start + Vector2i(dx, dy)
				if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null:
					continue
				pc.pos = p
				if not m._here_any():
					empty = p
		if empty.x >= 0:
			break
	check("there is open ground about with nothing to do", empty.x >= 0, "")
	if empty.x >= 0:
		pc.pos = empty
		m._do_last = ""
		m.hud.do_pressed.emit()
		await _frames(3)
		check("Do opens on Craft where Here has nothing", m.sheet.visible and m.sheet._title.text == "What to make", m.sheet._title.text)
		check("and its tabs have no Here", not _tabs().is_empty() and not _tabs().any(func(t): return t[0] == "Here") and _tabs().any(func(t): return t == ["Craft", true]), str(_tabs()))
		check("Do still means to come back to Here", m._do_last == "here", m._do_last)
		m._open_build_list()
		await _frames(2)
		check("Build's tabs have no Here either", not _tabs().any(func(t): return t[0] == "Here"), str(_tabs()))
		m.sheet.close()

		# back where there's something: Here again
		pc.pos = start
		pc.inventory.clear()
		for s in kept_torch:
			pc.inventory.append(s)
		m._do_last = "here"
		m.hud.do_pressed.emit()
		await _frames(3)
		check("back where Here has rows, Do opens on Here", m.sheet._title.text == "What to do here" and _tabs().any(func(t): return t == ["Here", true]), "%s %s" % [m.sheet._title.text, _tabs()])
		m.sheet.close()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
