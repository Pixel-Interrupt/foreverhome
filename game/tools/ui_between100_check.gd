extends SceneTree
## 1.0 (inbetween_screens; the designer, 2026-12-23: "Before the tutorial dream, we need a few
## in-between screens that explain key points of how the game works... Each point should, ideally,
## have a little animation demonstrating the point"), on the screen, from a true first start (the
## new-world flow, as a trial's is):
##  - "Dream first" brings the screens up before anything of the dream: five of them
##  - each has a heading and words, and its scene draws and moves
##  - Next and Back go between them (no Back on the first); the words fit the phone
##  - time doesn't run while they show (a tap on the Wait button doesn't reach it)
##  - the last one's button goes into the dream's first night
##   xvfb-run -a godot --path game --fixed-fps 60 --script res://tools/ui_between100_check.gd -- --world-dir /abs/empty/dir --new-world [--shots DIR]

const Dreaming := preload("res://sim/systems/dreaming.gd")
const Between := preload("res://view/between_screens.gd")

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


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _button(text: String) -> Button:
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and String(b.text).begins_with(text):
			return b
	return null


## A tap (press and release) at a point on the screen, as a finger's.
func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e)
		await process_frame


func _run() -> void:
	# --- a true first start: the new-world flow, Begin ---
	for i in 12000:   # (the flow opens once the title has gone: under a display it waits for a tap)
		if m.new_world != null:
			break
		if is_instance_valid(m.title):
			m.title.queue_free()
		await process_frame
	await _frames(3)
	var nw = m.new_world
	check("a first start: the new-world flow opens", nw != null and nw.visible, "flow %s" % nw)
	if nw == null:
		_finish()
		return
	var f: LineEdit = nw.fields.seed
	f.text = "10010"
	f.text_changed.emit("10010")
	nw.make_map_now()
	nw.make_cards_now()
	nw.next()
	var nf: LineEdit = nw.fields.name
	nf.text = "Ysolde"
	nf.text_changed.emit("Ysolde")
	for k in 8:
		if m.new_world == null or nw.founding:
			break
		nw.next()
	for i in 3600:
		if m.new_world == null:
			break
		await process_frame
	await _frames(10)
	check("begun: \"Dream first?\" is offered", m.sheet.visible and m.sheet._name == "Dream first?", m.sheet._name)
	check("no notification over it, and the welcome kept for later", m.hud._stack.is_empty() and m._welcome.size() == 3, "%s, kept %s" % [m.hud._stack, m._welcome])   # (1.6.2, npe_toast_off_buttons)
	var real = m.world
	var yes := _button("Dream first")
	check("a Dream first button", yes != null)
	if yes == null:
		_finish()
		return
	yes.pressed.emit()
	await _frames(4)
	var b = m.between_ui
	var vw: float = root.get_visible_rect().size.x
	var vh: float = root.get_visible_rect().size.y
	check("Dream first: the in-between screens come up first", b != null and b.visible and b.page() == 0, "")
	check("...before anything of the dream", m.world == real and not m._in_dream() and not Dreaming.active(m.world), str(m.world.map_id))
	check("there are seven (1.2: magic and balance, and finding out more)", Between.count() == 7 and b._dots != null, str(Between.count()))
	check("magic comes before the dream, finding out more second to last", String(Between.PAGES[1].scene) == "magic" and String(Between.PAGES[Between.count() - 2].scene) == "more", "")
	check("they cover the screen", b.get_global_rect().size.x >= vw - 1.0 and b.get_global_rect().size.y >= vh - 1.0, str(b.get_global_rect()))
	var t0: int = m.world.time

	# --- each page: words, a scene that draws and moves, and fits the phone ---
	var titles := []
	for i in Between.count():
		await _frames(20)
		var d0: int = b.drawn
		var s0: int = b.sig
		await _frames(30)
		var p: Dictionary = Between.PAGES[i]
		titles.append(String(b._title.text))
		check("%d: its heading and words" % (i + 1), String(b._title.text) == String(p.title) and String(b._body.text).length() > 60, b._title.text)
		check("%d: its scene draws" % (i + 1), d0 >= 12 and b.drawn >= 12, "%d %d" % [d0, b.drawn])
		check("%d: and moves" % (i + 1), b.sig != s0, "%d" % b.sig)
		check("%d: the words are large enough to read" % (i + 1), b._body.get_theme_font_size("font_size") >= 20, str(b._body.get_theme_font_size("font_size")))
		var fits := true
		var why := ""
		for c in [b._title, b._scene, b._body, b._next, b._scroll]:
			var r: Rect2 = c.get_global_rect()
			if r.position.x < -0.5 or r.end.x > vw + 0.5 or r.end.y > vh + 0.5 or r.size.x <= 0.0:
				fits = false
				why += "%s %s; " % [c.get_class(), r]
		if b._title.get_line_count() > 2:
			fits = false
			why += "the heading wraps to %d lines; " % b._title.get_line_count()
		check("%d: nothing clipped at the phone's width" % (i + 1), fits, why)
		check("%d: the words show whole, with no scrolling" % (i + 1), b._scroll.get_v_scroll_bar().max_value <= b._scroll.size.y + 1.0, "%s in %s" % [b._scroll.get_v_scroll_bar().max_value, b._scroll.size.y])
		check("%d: Back only from the second" % (i + 1), b._back.visible == (i > 0), str(b._back.visible))
		var last := i == Between.count() - 1
		check("%d: %s" % [i + 1, "the last leads into the dream" if last else "Next"], String(b._next.text) == (Between.LAST_WORDS if last else Between.NEXT_WORDS), b._next.text)
		await _shot("between100_%d" % (i + 1))
		if shots != "":   # (to look at: the scene at other moments of its loop)
			for at in [3.5, 6.0, 8.0]:
				b._t = at
				if i == Between.count() - 1:
					b._world_t = 4.0 + at * 2.0
				await _shot("between100_%d_at%d" % [i + 1, int(at * 10)])
		if i == 1:   # Back, then on again
			b._back.pressed.emit()
			await _frames(3)
			check("Back goes to the one before", b.page() == 0 and String(b._title.text) == String(Between.PAGES[0].title), str(b.page()))
			b._next.pressed.emit()
			await _frames(3)
			check("Next goes on again", b.page() == 1, str(b.page()))
		if i == 2:   # time stands still under them, even if a tap lands where Wait is
			var hb: Button = m.hud.hold_button
			await _tap(hb.get_global_rect().get_center())
			await _frames(30)
			check("a tap on Wait doesn't reach under them", not hb.button_pressed and not m.holding, "pressed %s holding %s" % [hb.button_pressed, m.holding])
		if not last:
			b._next.pressed.emit()
			await _frames(3)
			check("%d: Next moves on" % (i + 1), b.page() == i + 1, str(b.page()))
	check("seven different headings", titles.size() == 7 and titles.duplicate().filter(func(x): return titles.count(x) == 1).size() == 7, str(titles))
	check("time doesn't run while they show", m.world == real and m.world.time == t0 and not m._world_may_change(), "%d -> %d" % [t0, m.world.time])
	check("...nor is the dream begun", not m._in_dream(), "")

	# --- the last one: into the dream ---
	b._next.pressed.emit()
	await _frames(8)
	check("the last one's button goes into the dream", not b.visible and m._in_dream() and Dreaming.night_of(m.world) == "shore", "%s %s" % [b.visible, m.world.map_id])
	check("the real world was put aside as it was", m._dream().real == real and real.time == t0, "")
	await _shot("between100_dream")
	_finish()
