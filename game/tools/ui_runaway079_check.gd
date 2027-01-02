extends SceneTree
## 0.79, the runaway clock (the designer: "occasionally I've had the game keep running even though
## I wasn't pressing the dpad and didn't have wait or build toggled"), on the real screen with the
## phone's touch guard on (`touch_guard`, as on a touchscreen):
##  - a thumb on the pad with a finger down runs time, and nothing is let go;
##  - the pad hidden under the thumb lets it go (its lift would never reach it) and time stops;
##  - a lift the pad never saw, seen by the screen (no finger down), lets it go and time stops;
##  - a lift nobody saw (the pad still held, no finger down): the guard lets it go and time stops,
##    with one RUNAWAY line;
##  - the clock held with nothing holding it stops at once;
##  - a step left finishing after the lift (a tile laid as you walk, hours of labour) stops after
##    `lay_most_ms` (0.85: not FINISH_MOST_MS: a tapped step's tile is let finish) with the tile still owed;
##  - the Wait toggle on runs time on with no finger anywhere, and the guard leaves it alone.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_runaway079_check.gd -- --world-dir /abs/dir --no-new-world
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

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


func _finger(down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = down
	ev.position = Vector2(200, 800)
	m._input(ev)


func _press_pad() -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(m.hud.pad.SIZE - 12.0, m.hud.pad.SIZE * 0.5)   # the right arm
	m.hud.pad._gui_input(ev)


func _until_still(most: int) -> void:
	for i in most:
		if not m.holding:
			return
		await process_frame


func _state() -> String:
	return "holding %s, pad held %s (pad %s), finishing %s, runaways %d" % [m.holding, m._pad_held, m.hud.pad.held, m._finishing_step, m.runaways]


func _run() -> void:
	m.touch_guard = 1
	var w = m.world
	await _frames(10)

	# A thumb on the pad with a finger down: time runs, nothing is let go.
	_finger(true)
	_press_pad()
	var t0: int = w.time
	await _frames(20)
	check("a thumb on the pad with a finger down holds the clock", m._pad_held and m.holding and m.runaways == 0, _state())

	# The pad hidden under the thumb lets it go.
	m.hud.pad.visible = false
	await _frames(1)
	check("the pad hidden under the thumb lets it go", not m._pad_held and not m.hud.pad.held, _state())
	await _until_still(240)
	check("and time stops", not m.holding, _state())
	m.hud.pad.visible = true
	_finger(false)
	await _frames(5)

	# A lift the pad never saw, seen by the screen.
	_finger(true)
	_press_pad()
	await _frames(5)
	_finger(false)   # (only the screen's _input hears it, not the pad)
	await _frames(1)
	check("a lift the pad never saw lets it go", not m._pad_held and not m.hud.pad.held, _state())
	await _until_still(240)
	check("and time stops", not m.holding, _state())
	await _frames(5)

	# A lift nobody saw: the guard.
	var before: int = m.runaways
	_finger(true)
	_press_pad()
	await _frames(5)
	m._touches.clear()   # (the finger gone with no word of it anywhere)
	await _frames(2)
	check("the pad still held with no finger down is let go by the guard", m.runaways == before + 1 and not m._pad_held and not m.hud.pad.held, _state())
	await _until_still(240)
	check("and time stops", not m.holding, _state())
	await _frames(5)

	# Held with nothing holding it.
	before = m.runaways
	m.holding = true
	await _frames(2)
	check("the clock held with nothing holding it stops at once", m.runaways == before + 1 and not m.holding, _state())

	# A tile laid as you walk, left finishing after the lift.
	var pc = w.pc_entity()
	before = m.runaways
	pc.action = {"type": "walk", "path": [], "progress": 0, "dir": [1, 0], "lay": [pc.pos.x, pc.pos.y], "lay_left": 50000000}
	m._finishing_step = true
	m.holding = true
	m.lay_most_ms = m.FINISH_MOST_MS + 2000   # 0.85: a tile being laid finishes for lay_most_ms (30 s on the phone), not FINISH_MOST_MS
	var waited := 0
	var t_lay := Time.get_ticks_msec()
	while m.runaways == before and Time.get_ticks_msec() - t_lay < m.lay_most_ms * 3:   # (the guard reads the wall's clock: on a fast machine 6000 frames were over before it)
		await process_frame
		waited += 1
	var took := Time.get_ticks_msec() - t_lay
	m.lay_most_ms = 30000
	check("a tile being laid outlasts FINISH_MOST_MS (0.85: no stop as a tapped step lays its tile)", took >= m.FINISH_MOST_MS + 1500, "%d ms" % took)
	check("a step left finishing for hours stops after lay_most_ms", m.runaways == before + 1 and not m.holding and not m._finishing_step, _state() + ", %d frames" % waited)
	check("with the tile still owed", pc.action != null and pc.action.has("lay"), str(pc.action))
	pc.action = null
	await _frames(5)

	# The Wait toggle runs time with no finger anywhere.
	before = m.runaways
	t0 = w.time
	m.hud.hold_button.button_pressed = true
	await _frames(60)
	check("the Wait toggle runs time with no finger down, left alone", m.holding and m.runaways == before and w.time > t0, _state() + ", %d s run" % (w.time - t0))
	m.hud.hold_button.button_pressed = false
	await _frames(5)
	check("and the toggle off stops it", not m.holding, _state())

	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
