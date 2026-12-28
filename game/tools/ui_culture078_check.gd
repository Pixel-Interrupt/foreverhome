extends SceneTree
## 0.78 Culture War on the real screen (411 x 888): Realm's "Borders and draw" rows (a row a village,
## its draw as a number and a bar with its three biggest reasons, a trend arrow, the border in tiles,
## how it stands; home's row with what would raise it), the borders drawn on the map and the land map,
## and the petitions: take a village in or let it be, yield or rebel, stay or leave.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_culture078_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Culture := preload("res://sim/systems/culture.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")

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
	if m.season_card.visible:   # (the clock moved on past a season's turn to clear a new world's grace)
		m.season_card.hide()
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


## 0.82: a Realm stat row (Sheet.stat, meta "stat" its title) by its title.
func _stat_row(title: String) -> Control:
	for nd in m.sheet._rows.find_children("*", "VBoxContainer", true, false):
		if nd.has_meta("stat") and String(nd.get_meta("stat")) == title and nd.is_visible_in_tree():
			return nd
	return null


## 0.82: the chips under a stat row's bar: [stat picture id, words, texture] each.
func _stat_chips(title: String) -> Array:
	var out := []
	var row := _stat_row(title)
	if row == null:
		return out
	for c in row.find_children("*", "HBoxContainer", true, false):
		if c.has_meta("chip"):
			var tex: Texture2D = null
			for k in c.get_children():
				if k is TextureRect:
					tex = k.texture
					break
			out.append([String(c.get_meta("stat", "")), String(c.get_meta("chip")), tex])
	return out


func _said(chips: Array) -> String:
	return str(chips.map(func(c): return [c[0], c[1]]))


## The same picture (the very texture, or one drawn alike).
func _same(a: Texture2D, b: Texture2D) -> bool:
	if a == null or b == null:
		return false
	if a == b:
		return true
	return a.get_size() == b.get_size() and a.get_image().get_data() == b.get_image().get_data()


## 0.82: a tap on a stat row; the card it shows ("" if none).
func _tapped(title: String) -> String:
	var row := _stat_row(title)
	if row == null:
		return ""
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = row.get_global_rect().get_center()
		ev.position = ev.global_position
		row.gui_input.emit(ev)
	await _frames(3)
	return String(m.sheet._detail_body.text) if m.sheet._detail.visible else ""


## Nothing of the sheet's ends past the screen's right edge.
func _fits() -> String:
	var wide: float = root.get_visible_rect().size.x
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Control and nd.is_visible_in_tree() and (nd is Label or nd is Button):
			var r: Rect2 = nd.get_global_rect()
			if r.end.x > wide + 1.0:
				return "%s ends at %.0f" % [nd.name, r.end.x]
		for c in nd.get_children():
			stack.append(c)
	return ""


func _setdraw(w, pid: String, d: int, r: int, f: Array) -> void:
	var pe = Trouble.place_entity(w, pid)
	if not pe.ai.has(Culture.KEY):
		pe.ai[Culture.KEY] = {}
	var st: Dictionary = pe.ai[Culture.KEY]
	st["d"] = d
	st["w"] = d - 4
	st["r"] = r
	st["f"] = f
	Culture.touch()


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(240)
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	load("res://sim/systems/trouble.gd").place_entity(w, load("res://sim/systems/places.gd").home_id(w, pc)).ai["head"] = pc.id   # 0.97: a new world's start village chooses its own head; these steps are the head's
	var home := Places.home_id(w, pc)
	w.time += (Culture.FIRST_DAYS + 1) * Clock.DAY
	# the realm as it might stand: home the biggest, a neighbour drawn toward it, one far village rebelling against another
	_setdraw(w, home, 62, 21, [9, 15, 18, 12, 8])
	_setdraw(w, "hermitage", 18, 6, [3, 7, 4, 3, 1])
	var others := []   # (the screen's own world: whichever lived villages it has, after home and the hermitage)
	for pl in w.map.places:
		var pid := String(pl.id)
		if pid != home and pid != "hermitage" and Trouble.place_entity(w, pid) != null and not Culture.people(w, pid).is_empty():
			others.append(pid)
	check("two_more_villages", others.size() >= 2, "%s" % [others])
	if others.size() < 2:
		_end()
		return
	var big: String = others[0]
	var small: String = others[1]
	_setdraw(w, big, 44, 15, [6, 12, 14, 9, 3])
	_setdraw(w, small, 25, 9, [9, 6, 5, 4, 1])
	Trouble.place_entity(w, small).ai[Culture.KEY]["rb"] = {"on": big, "t": w.time, "w": 0, "seen": w.time}
	m._refresh_hud()
	await _frames(10)
	# 1.3 (realm_tabs): home's border and draw on Your village, the others' on Elsewhere
	m._open_realm("home")
	await _frames(10)
	var t_home := _sheet_text()
	var hc := _stat_chips(Places.label(w, home))
	var card: String = await _tapped(Places.label(w, home))
	m._open_realm("elsewhere")
	await _frames(10)
	var t := _sheet_text()
	var bc := _stat_chips(Places.label(w, big))
	check("realm_has_borders_and_draw", t_home.to_lower().contains("border and draw") and t.to_lower().contains("borders and draw"), t_home.left(300) + " || " + t.left(300))
	t = t_home + " | " + t
	for pid in [home, "hermitage", big, small]:
		check("a_row_for_" + pid, t.contains(Places.label(w, pid)), t.left(600))
	# 0.82 (the designer: Realm "all that text man. Use more icons and colour"): under each row's bar,
	# chips in place of the words: the border's reach in tiles beside the range picture, each of the
	# top reasons as its picture and its points; the words, and what would raise home's draw, are in
	# the card a tap on the row shows
	check("rows_say_the_border_in_tiles", hc.any(func(c): return c[0] == "range" and c[1] == "21") and bc.any(func(c): return c[0] == "range" and c[1] == "15"),
			"%s %s | %s" % [_said(hc), _said(bc), t.left(800)])
	check("rows_say_the_reasons", hc.any(func(c): return c[1] == "18" and _same(c[2], m._reason_picture("wealth")))
			and hc.any(func(c): return c[1] == "15" and _same(c[2], m._reason_picture("kinds of building"))), "%s | %s" % [_said(hc), t.left(800)])
	check("home_says_what_would_raise_it", card.contains("To raise it:") and card.contains("wealth") and card.contains("21 tiles"), card)
	m._open_realm("elsewhere")   # (the card put away: the sheet as it opens)
	await _frames(10)
	check("a_status_rebelling", t.contains("Rebelling against"), t.left(900))
	var trends := 0
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Control and nd.get("way") != null and nd.get("frac") == null:
			trends += 1
		for c in nd.get_children():
			stack.append(c)
	check("each_row_has_a_trend_arrow", trends >= 3, "%d" % trends)   # (1.3: home's row is on its own tab)
	check("the_realm_fits", _fits() == "", _fits())
	await _shot("realm_borders")
	# scroll to the borders' rows for the picture
	var sc = [m.sheet._scroll]   # (0.84: the list's own; the card has a scroller of its own above it)
	if not sc.is_empty():
		for nd in m.sheet.find_children("*", "Label", true, false):
			if nd.text.to_lower() == "borders and draw":
				sc[0].ensure_control_visible(nd)
		await _frames(5)
		await _shot("realm_borders_rows")
	m.sheet.close()
	await _frames(5)
	# the map and the land map draw the borders
	if m.season_card.visible:
		m.season_card.hide()
	var was_at: Vector2i = pc.pos   # (stood near home's border, so the picture shows it)
	var bd: Rect2i = Culture.border(w, home)
	var c: Vector2i = Places.area(w, home).get_center()
	for k in range(0, 12):
		var p := Vector2i(c.x + k, maxi(1, bd.position.y + 5))
		if w.map.walkable(p) and w.structure_at(p) == null:
			pc.pos = p
			break
	m._refresh_hud()
	await _frames(20)
	m.map_view._refresh_home_line()
	m.map_view._home_line.queue_redraw()
	await _frames(5)
	check("the_map_draws_a_border", int(m.map_view.area_drawn.get("border", 0)) >= 1, "%s" % [m.map_view.area_drawn])
	await _shot("map_border")
	m.minimap.toggle()
	await _frames(10)
	await _shot("land_map_borders")
	m.minimap.toggle()
	await _frames(5)
	pc.pos = was_at
	m._refresh_hud()
	await _frames(5)
	# home takes a village in, or lets it be
	_setdraw(w, home, 140, 70, [45, 30, 25, 20, 20])
	_setdraw(w, "hermitage", 20, 4, [3, 7, 4, 3, 1])
	var lived := {}
	for pl in w.map.places:
		var f := Culture.people(w, String(pl.id))
		if not f.is_empty():
			lived[String(pl.id)] = f
	Trouble.place_entity(w, small).ai[Culture.KEY].erase("rb")
	Culture._pairs(w, defs, lived)
	var p: Dictionary = Petitions.pending(w)
	check("home_is_asked_to_take_them_in", String(p.get("k", "")) == "eat", "%s" % [p])
	m._open_petition()
	await _frames(10)
	t = _sheet_text()
	check("eat_or_let_be_on_the_sheet", t.contains("Take them in") and t.contains("Let them be") and t.contains("they're let be"), t.left(500))
	check("the_eat_petition_fits", _fits() == "", _fits())
	await _shot("petition_eat")
	m.sheet.close()
	pc.ai.erase("petition")
	await _frames(5)
	# a bigger neighbour comes for home
	_setdraw(w, home, 20, 4, [9, 3, 4, 3, 1])
	_setdraw(w, "hermitage", 140, 70, [45, 30, 25, 20, 20])
	var maud = Trouble.decider(w, defs, "hermitage")
	maud.ai["traits"] = ["ambitious", "bold"]
	var pe = Trouble.place_entity(w, "hermitage")
	pe.ai[Culture.KEY]["ask"] = {}
	Trouble.place_entity(w, home).ai[Culture.KEY].erase("ask")
	Culture._pairs(w, defs, lived)
	p = Petitions.pending(w)
	check("home_is_asked_to_yield", String(p.get("k", "")) == "yield", "%s" % [p])
	m._open_petition()
	await _frames(10)
	t = _sheet_text()
	check("yield_or_rebel_on_the_sheet", t.contains("Yield") and t.contains("Rebel") and t.contains("that is yielding"), t.left(500))
	check("the_yield_petition_fits", _fits() == "", _fits())
	await _shot("petition_yield")
	m.sheet.close()
	await _frames(3)
	Commands.apply(w, defs, {"type": "petition", "choice": "accept"})
	p = Petitions.pending(w)
	check("then_stay_or_leave", String(p.get("k", "")) == "stay", "%s" % [p])
	m._open_petition()
	await _frames(10)
	t = _sheet_text()
	check("stay_or_leave_on_the_sheet", t.contains("Stay") and t.contains("Leave") and t.contains("you stay"), t.left(500))
	check("the_stay_petition_fits", _fits() == "", _fits())
	await _shot("petition_stay")
	m.sheet.close()
	await _frames(3)
	m._open_realm("home")
	await _frames(10)
	t = _sheet_text()
	m._open_realm("elsewhere")
	await _frames(10)
	t += " | " + _sheet_text()
	check("realm_says_home_is_a_quarter", t.contains("A quarter of"), t.left(900))
	await _shot("realm_quarter")
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
