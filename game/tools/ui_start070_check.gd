extends SceneTree
## 0.70 on the real screen (view/new_world_screen.gd's village cards; main.gd `_open_start_picker`,
## `_start_row`): a new world lists every map village, each a card with its people,
## food and a bed as chips and its names, ways and dangers under them; one chosen and begun, the
## player lives there with a bed. A new character's picker (0.94: from Begin again, after the creation pages: "Where <name> begins" → Arrive in a village): a row a village (the line's first),
## held for its whole card; a tap brings the newcomer there with a bed. (0.80: the skip ahead and its
## picker are gone.)
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_start070_check.gd -- --world-dir /abs/dir --new-world [--shots /abs/dir]
## `--shots` (under xvfb-run at 411x888): pictures for the review. Prints PASS/FAIL per step, then
## "ALL PASS" or "FAILED n".

const Places := preload("res://sim/systems/places.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Villages := preload("res://sim/systems/villages.gd")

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
	if n > 60000:
		print("FAIL timed out")
		quit(1)
	if m.world == null or m.hud == null or n < 5 or started:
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


func _text(nd: Node) -> String:
	var out := PackedStringArray()
	var stack: Array = [nd]
	while not stack.is_empty():
		var x = stack.pop_back()
		if x is CanvasItem and not x.visible:
			continue
		if x.is_queued_for_deletion():
			continue
		if x is Label or x is Button or x is RichTextLabel or x is LineEdit:
			out.append(x.text)
		for c in x.get_children():
			stack.append(c)
	return " ".join(out)


func _button(under: Node, text: String):
	var stack: Array = [under]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd is Button and String(nd.text) == text and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _press(under: Node, text: String) -> bool:
	var b = _button(under, text)
	if b == null:
		return false
	b.button_down.emit()
	b.pressed.emit()
	b.button_up.emit()
	return true


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _run() -> void:
	# --- the new world's villages ---
	for i in 12000:   # (the flow opens once the title has gone; a loaded machine is slow to it)
		if m.new_world != null:
			break
		await process_frame
	await _frames(3)
	var nw = m.new_world
	check("no world saved: the flow opens", nw != null and nw.visible, "flow %s" % nw)
	if nw == null:
		_finish()
		return
	var f: LineEdit = nw.fields.seed
	f.text = "7070"
	f.text_changed.emit("7070")
	nw.make_map_now()
	nw.make_cards_now()
	var places: Array = nw._meta().places.map(func(p): return String(p.id))
	check("every map village is a start, the hermitage too", places.all(func(p): return nw._choices.has("start:" + p)) and "hermitage" in places, str(nw._choices.keys()))
	check("each village has its card", nw.cards_ready() and places.all(func(p): return nw._village_cards.has(p)), str(nw._village_cards.keys()))
	var pick := ""
	for p in places:
		if p != "homestead" and p != "hermitage" and String(nw._village_cards[p].bed) == "bed":
			pick = p
			break
	var card: Control = nw._cards.get("start:" + pick)
	var t := _text(card) if card != null else ""
	var c: Dictionary = nw._village_cards[pick]
	check("a card shows its people and food as numbers", card != null and str(int(c.n)) in t and ("%dd" % int(c.days)) in t and "bed" in t, t)
	check("and its names and ways", String(c.names[0]) in t and (String(c.bent) == "" or String(c.bent).substr(1) in t), t)
	nw._scroll.ensure_control_visible(card)
	await _frames(4)
	await _shot("newworld_villages")
	nw.tap("start:" + pick)
	check("a village is chosen", String(nw.choice.start_place) == pick, String(nw.choice.start_place))
	nw.next()
	var nf: LineEdit = nw.fields.name   # a name nobody on the map has (the suggested one may be taken)
	var free_name := "Ysolde"   # (1.2: a random world had a Ysolde of its own, so the page refused it)
	for cand in ["Ysolde", "Wynflaed", "Aelfgifu", "Osgyth", "Merewen", "Eadburh"]:
		if not (String(cand).to_lower() in nw._cast_names()):
			free_name = cand
			break
	nf.text = free_name
	nf.text_changed.emit(free_name)
	for i in nw.pages.size():   # (every page as it comes: 0.96 the god's, 1.6 what you're like)
		if String(nw.pages[nw.page]) != "ready":
			nw.next()
	check("ready to begin", String(nw.pages[nw.page]) == "ready", "page %d: %s" % [nw.page, nw.problem()])   # (why a page wouldn't be left, when it wouldn't)
	nw.next()   # Begin
	for i in 3600:
		if m.new_world == null:
			break
		await process_frame
	var pc = m.world.pc_entity()
	check("begun: the player lives at the village chosen", Places.home_id(m.world, pc) == pick, Places.home_id(m.world, pc))
	check("with a bed there", pc.bed != null and Places.area(m.world, pick).has_point(pc.bed), str(pc.bed))
	await _frames(10)
	# --- a new character's picker ---
	m._confirm_new_character()   # 0.94: Begin again, Make a new character first; the picker comes after the creation pages
	await _frames(3)
	check("Begin again offers Make a new character", m.sheet.visible and _button(m.sheet, "Make a new character") != null, _text(m.sheet).substr(0, 300))
	m._begin_pc = {"name": "Talorc"}   # (as the creation pages hand it over: ui_death094_check goes through them)
	# 1.2.1: a world of atlas lands picks where on the pages (ui_death094_check); the picker stays for a
	# world of one land and a new land whose village is gone, opened as main opens it there
	m._open_start_picker("Where do you start?", "Talorc arrives as a newcomer.", func(place: String): m._new_character(place, m._begin_pc), false, m._open_begin_again)
	await _frames(3)
	var st: String = _text(m.sheet)
	var starts: Array = Newcomer.start_places(m.world, m.defs)
	check("the picker lists every village", m.sheet.visible and starts.all(func(p): return _button(m.sheet, Villages.name_of(m.world, p)) != null), st.substr(0, 400))
	check("the line's village first", starts[0] == Villages.line_home(m.world), str(starts))
	check("Back is there (to where they begin)", m.sheet.close_button.text == "Back", m.sheet.close_button.text)
	await _shot("picker_new_character")
	var old_id: int = pc.id
	var to := ""
	for p in starts:
		if p != pick and p != "hermitage" and Newcomer.bed_at(m.world, m.defs, p) == "bed":
			to = p
			break
	check("tapping a village row brings the newcomer there", _press(m.sheet, Villages.name_of(m.world, to)), "no row %s" % to)
	await _frames(4)
	var e = m.world.pc_entity()
	check("a new character", e.id != old_id and e.name == "Talorc", e.name)
	check("living at the village tapped, with a bed", Places.home_id(m.world, e) == to and e.bed != null, "%s %s" % [Places.home_id(m.world, e), e.bed])
	check("the picker is down, \"Dream first?\" up for the newcomer", m.sheet.visible and m.sheet._name == "Dream first?", m.sheet._name)   # (0.94: the pick closed what it opened before)
	m.sheet.dismiss()
	await _frames(10)
	await _shot("after_new_character")
	_finish()
