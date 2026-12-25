extends SceneTree
## 0.99 (the phone's logs after 0.97: 860 "Lambda capture at index 0/1 was freed" errors in a day's
## play, each from a row whose words sit inside its button, `Sheet.inside`): a sheet redrawn over and
## over, its rows freed while they are still being laid out, logs no freed capture. The Do sheet is
## opened and redrawn as the screen does (Do, its tabs, a redraw a frame or two apart), and a wide
## then narrow viewport makes every row's face resize as it goes. tests/test_ui_freed099.py fails on
## any "Lambda capture" line in the output. (It did not reproduce the phone's errors on the dev PC, headless
## or under xvfb, with 0.98's code either: a guard, and the next phone logs are the proof.)
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_freed099_check.gd -- --world-dir /abs/dir --no-new-world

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


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var pc = m.world.pc_entity()
	pc.action = null
	for id in m.defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	m._announce_events()
	for c in m.find_children("*", "Control", true, false):   # (any card up at the start: a fresh world's apprenticeship, a dream)
		if c != m.sheet and c.has_method("close") and c.visible and c.get_script() != null and String(c.get_script().resource_path).ends_with("_card.gd"):
			c.hide()
	var rows := 0
	for round in 60:   # a sheet of rows with their words inside, redrawn a frame or none apart, some of them greyed to the foot
		m.sheet.open("Freed")
		for k in 14:
			var b = m.sheet.action("Row %d of round %d" % [k, round], "a line of words under it, long enough to wrap at the phone's width and want a second line", k % 3 != 0, func(): pass)
			if b != null and b.has_meta("inside"):
				rows += 1
		m.sheet.fit()
		await _frames(round % 3)
		if round % 7 == 6:
			root.size = Vector2i(411 if round % 2 == 0 else 300, 888)
	root.size = Vector2i(411, 888)
	check("the sheets had rows with their words inside (%d)" % rows, rows > 0)
	for round in 20:   # and the Do sheet itself, as the phone's backtraces had it
		m._open_do()
		await _frames(round % 2)
	m.sheet.close()
	await _frames(10)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
