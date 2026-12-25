extends SceneTree
## The designer's notes on the screen (branch ui0721), on the real screen:
##  - petitions: "Move petitions to Talk, not the main menu": the menu has no petition entry; a
##    waiting petition heads every Talk tab (view/main.gd `_petition_row`: who brings it, the hours
##    it waits, Answer) and opens its own sheet with its answers as before; the Talk button is in
##    the hearth's colour while one waits (hud.mark_talk), and the status line points to Talk
##  - borders: "The colour highlights for tiles within village borders breaks immersion, keep the
##    border line but remove the highlight on the main map. the highlight can stay on the minimap":
##    the main map draws every village's line and no fill (MapView.area_drawn); the land map keeps
##    both (Minimap.ground_drawn)
##  - Help's words for both
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_ui0721_check.gd -- --world-dir /abs/dir [--shots /abs/dir]
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_ui_ui0721.py runs it.

const Places := preload("res://sim/systems/places.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Help := preload("res://view/help.gd")
const Palette := preload("res://view/palette.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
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
	if n > 20000:
		print("FAIL timed out")
		quit(1)
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _sheet_buttons() -> Array:
	var out := []
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			out.append(b)
	return out


func _labels() -> String:
	var out := PackedStringArray()
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			out.append(String(l.text))
	for b in _sheet_buttons():
		out.append(String(b.text))
	return " | ".join(out)


func _petition_row():
	for b in _sheet_buttons():
		if b.has_meta("petition_row"):
			return b
	return null


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(2)
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	var home := Places.home_id(w, pc)

	# --- petitions: Talk, not the menu ---
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	await _frames(3)
	check("no petition: Talk's button in its own colour", not m.hud.talk_button.has_theme_color_override("font_color"), "")
	m._open_people()
	await _frames(3)
	check("no petition: no petition row in Talk", _petition_row() == null, _labels().substr(0, 300))
	m.sheet.close()
	pc.ai["petition"] = {"kind": "plea", "far": -1, "far_name": "Marrowdale", "food": 1.0, "nm": "A stranger", "from": -1, "place": home, "t": w.time, "until": w.time + 6 * 3600}
	await _frames(3)
	check("a petition waits: Talk's button in the hearth's colour", m.hud.talk_button.get_theme_color("font_color") == Palette.HEARTH, "%s" % m.hud.talk_button.get_theme_color("font_color"))
	check("...and the status line says to tap Talk", String(m.hud._status.text).contains("Tap Talk to answer") and not String(m.hud._status.text).contains("Menu"), m.hud._status.text)
	m._open_menu()
	await _frames(3)
	var in_menu := []
	for b in m.menu.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and String(b.text).to_lower().contains("petition"):
			in_menu.append(b.text)
	for l in m.menu.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and String(l.text).to_lower().contains("petition"):
			in_menu.append(l.text)
	check("the menu has no petition entry", in_menu.is_empty() and not ("petition_button" in m.menu) and not m.menu.has_signal("petition_pressed"), "%s" % [in_menu])
	await _shot("01_menu")
	m.menu.hide()
	await _frames(2)
	for tab in ["about", "need", "band"]:
		if tab == "about":
			m._open_people()
		elif tab == "need":
			m._open_need_you()
		else:
			m._open_band()
		await _frames(3)
		var row = _petition_row()
		check("Talk (%s): the petition heads it" % tab, row != null and String(row.text).contains("A stranger has a petition"), _labels().substr(0, 400))
		if tab == "about":
			var t := _labels()
			check("...with the hours it waits and Answer", t.contains("6h") and t.contains("Answer") and t.contains("Waits"), t.substr(0, 400))
			await _shot("02_talk")
		m.sheet.close()
		await _frames(1)
	m._open_need_you()
	await _frames(3)
	var r = _petition_row()
	if r != null:
		r.pressed.emit()
		await _frames(4)
	check("tapping it opens the petition's own sheet over Talk", m.sheet.visible and String(m.sheet._title.text).begins_with("A petition · A stranger"), m.sheet._title.text)
	var t2 := _labels()
	check("...its words say it waits at the top of Talk, not the menu", t2.contains("at the top of Talk") and not t2.contains("Menu"), t2.substr(0, 500))
	var answers := 0
	for b in _sheet_buttons():
		if b.has_meta("sure"):
			answers += 1
	check("...with its answers, each behind a second tap", answers >= 1, t2.substr(0, 500))
	await _shot("03_petition")
	m.sheet.close()
	pc.ai.erase("petition")
	await _frames(3)
	check("answered: Talk's button back to its own colour", not m.hud.talk_button.has_theme_color_override("font_color"), "")

	# --- borders: the line on the main map, the fill on the land map ---
	m.map_view.refresh()
	await _frames(12)
	check("the main map draws the home's ground", m.map_view.home_line_rect() == Places.area(w, home), "%s vs %s" % [m.map_view.home_line_rect(), Places.area(w, home)])
	var other := ""
	for p in w.map.places:
		var pid := String(p.id)
		if pid != home and w.place_ids.has(pid) and not Places.members(w, pid).is_empty():
			other = pid
			break
	check("another village", other != "", "")
	if other != "":
		Explore.reveal(w, defs, Places.area(w, other).get_center(), 12)
		var a: Rect2i = Places.area(w, other)
		var stand := a.get_center()
		for k in range(0, 8):
			if w.map.walkable(stand + Vector2i(k, 0)) and w.structure_at(stand + Vector2i(k, 0)) == null:
				stand += Vector2i(k, 0)
				break
		var home_at: Vector2i = pc.pos
		pc.pos = stand
		for k in 3:
			m.map_view.refresh()
			m.map_view._camera.reset_smoothing()
			await _frames(6)
		var drawn := false
		for p in m.map_view.area_lines():
			if p.id == other:
				drawn = true
		check("the main map: another village's ground has its line", drawn and int(m.map_view.area_drawn.line) >= 1, "%s" % [m.map_view.area_drawn])
		check("...and no fill inside it (nor the home's)", int(m.map_view.area_drawn.fill) == 0, "%s" % [m.map_view.area_drawn])
		await _shot("04_main_map")
		m.minimap.toggle()
		await _frames(8)
		check("the land map keeps the fill and the line", m.minimap.visible and int(m.minimap.ground_drawn.fill) >= 2 and int(m.minimap.ground_drawn.line) >= 2, "%s" % [m.minimap.ground_drawn])
		await _shot("05_land_map")
		m.minimap.toggle()
		pc.pos = home_at

	# --- Help ---
	var hh: String = Help.text("household", defs)
	check("Help: the map's grounds are lines, the land map shades them", hh.contains("a line in a colour of its own") and hh.contains("the land map shades"), hh.substr(0, 200))
	var said := PackedStringArray()
	for topic in Help.TITLES:
		var tx: String = Help.text(topic, defs)
		if tx.contains("Answer the petition"):
			said.append(topic)
	check("Help: no petition sent to the menu", said.is_empty(), "%s" % [said])
	check("Help: an ask waits at the top of Talk", Help.text("talking", defs).contains("it heads Talk"), "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
