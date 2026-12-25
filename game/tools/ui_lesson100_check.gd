## 1.0 (lessons_half; designer: "Halve lesson length... Show a total lesson length progress bar
## somewhere in the minigame (and label it)") on the real screen: a lesson's practice game shows the
## whole lesson's bar above the board, labelled "Lesson" with the games left, filling as the lesson
## goes; a lesson with one game left says it is the last; a round played and the lesson over says so.
extends SceneTree

const Requests := preload("res://sim/systems/requests.gd")
const Sim := preload("res://sim/sim.gd")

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
	await _frames(60)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var pc = w.pc_entity()
	pc.action = null
	for id in m.defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	var teacher = null
	for e in w.living_people():
		if e != pc and e.kind == "person" and e.pos != null:
			teacher = e
			break
	check("someone to teach", teacher != null, "")
	if teacher == null:
		quit(1)
		return
	teacher.pos = pc.pos + Vector2i(1, 0)
	var whole := Requests.lesson_seconds(Requests.PROMISE_HOURS)
	check("a lesson is half its promised hours", whole * 2 == int(Requests.PROMISE_HOURS * 3600), str(whole))
	teacher.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "construction", "since": w.time, "until": w.time + whole, "left": whole, "of": whole}
	teacher.action = {"type": "teach", "student": pc.id, "skill": "construction", "since": w.time}
	m._open_practice()
	await _frames(6)
	var g = m.minigames
	check("the game is up", g.visible, "")
	check("the lesson's bar shows over the board", g._lesson_bar.visible and g._lesson_words.visible, "")
	check("...labelled Lesson, with the games left", g._lesson_words.text.begins_with("Lesson") and g._lesson_words.text.contains("about 4 games left"), g._lesson_words.text)
	check("...empty at the start", g._lesson_bar.value < 0.01, str(g._lesson_bar.value))
	var top_bar: float = g._lesson_bar.get_global_rect().position.y
	var top_board: float = g._board.get_global_rect().position.y
	check("...above the board", top_bar < top_board and g._lesson_bar.get_global_rect().size.x > 200, "%s %s %s" % [top_bar, top_board, g._lesson_bar.get_global_rect().size])
	teacher.ai.commit["left"] = Sim.PRACTICE_SECONDS
	m._show_lesson_bar(teacher)
	check("one game left: the last, and the bar three quarters full", g._lesson_words.text.contains("this is the last game") and absf(g._lesson_bar.value - 0.75) < 0.01, "%s %s" % [g._lesson_words.text, g._lesson_bar.value])
	teacher.ai.commit["left"] = 0
	teacher.ai.commit["until"] = w.time
	teacher.action = null
	m._on_practice_round(1.0)
	await _frames(4)
	check("the lesson over: said so", g._lesson_words.text.contains("over") or g._result.text.contains("over"), "%s | %s" % [g._lesson_words.text, g._result.text])
	g.close()
	await _frames(2)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
