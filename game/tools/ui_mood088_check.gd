extends SceneTree
## 0.88 (mood above content) on the real screen, at the phone's portrait size: the Mood sheet says
## plainly that 60 is content, lists what is lifting the player (needs well met) under its own
## heading above what weighs on them, and a well-met person reads "thriving".
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_mood088_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]
## (headless too, without the pictures). tests/test_ui_mood088.py runs it.

const Needs := preload("res://sim/systems/needs.gd")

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
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _sheet_text() -> String:
	var out := PackedStringArray()
	for nd in m.sheet.find_children("*", "", true, false):
		if nd is CanvasItem and not nd.is_visible_in_tree():
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button:
			out.append(String(nd.text))
	return "\n".join(out)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	# everything met, nothing well met: content
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	for id in ["safety", "esteem", "comfort", "belonging", "purpose"]:
		pc.needs[id] = 50.0
	pc.moodlets = []
	pc.conditions = []
	pc._stages = {}
	m._open_mood()
	await _frames(10)
	var t := _sheet_text()
	check("sixty_is_content", t.contains("60 is content") and t.to_lower().contains("content"), t.left(400))
	check("nothing_lifting_yet", not t.contains("What's lifting"), t.left(400))
	check("weighing_heading_stays", t.contains("What's weighing on %s" % pc.name), t.left(400))
	await _shot("mood_content")
	m.sheet.close()
	await _frames(4)
	# every upper need well met: thriving, and what lifts them listed
	for id in ["safety", "esteem", "comfort", "belonging", "purpose"]:
		pc.needs[id] = float(defs.get_def("needs", id).well.at_or_above)
	pc._stages = {}
	var mood := Needs.mood(defs, pc)
	m._open_mood()
	await _frames(10)
	t = _sheet_text()
	check("thriving_word", t.contains("thriving"), "mood %.0f: %s" % [mood, t.left(400)])
	check("lifting_heading", t.contains("What's lifting %s" % pc.name), t.left(600))
	var lifted := true
	for id in ["safety", "esteem", "comfort", "belonging", "purpose"]:
		var wl: Dictionary = defs.get_def("needs", id).well
		if not t.contains("%s %+d" % [String(wl.label), int(wl.mood)]):
			lifted = false
			print("  missing chip: %s %+d" % [String(wl.label), int(wl.mood)])
	check("every_lift_a_chip", lifted, t.left(800))
	check("lifting_before_weighing", t.find("What's lifting") >= 0 and t.find("What's lifting") < t.find("What's weighing"), "")
	await _shot("mood_thriving")
	m.sheet.close()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
