## 1.1 (social_minigame; the designer: "A practice minigame for Social (it has none)") on the real
## screen, a_social_lesson_shows_practise: standing by at a Social lesson, the HUD offers Practise (it
## didn't: Social had no game), named for Social's game; Practise opens that game; a round played
## becomes lesson time through `practise` (Sim.practise), as every other skill's does. And a chat in
## a Social lesson still counts as its practice (Sim.chatting_counts). tests/test_ui_skills110.py.
extends SceneTree

const Requests := preload("res://sim/systems/requests.gd")
const Sim := preload("res://sim/sim.gd")
const Minigames := preload("res://view/minigames.gd")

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
	teacher.skills["social"] = maxf(float(teacher.skills.get("social", 0.0)), 12.0)
	var whole := Requests.lesson_seconds(Requests.PROMISE_HOURS)
	teacher.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "social", "since": w.time, "until": w.time + whole, "left": whole, "of": whole}
	teacher.action = {"type": "teach", "student": pc.id, "skill": "social", "since": w.time}
	m._refresh_hud()
	await _frames(3)
	var btn = m.hud.practise_button
	var want := "Practise: %s" % Minigames.game_name("social").to_lower()
	check("a_social_lesson_shows_practise: standing by at a Social lesson, the HUD offers Practise", btn.visible, "hidden")
	check("...named for Social's game (%s)" % btn.text, btn.text == want and Minigames.game_name("social") != "", "%s, want %s" % [btn.text, want])
	m._open_practice()
	await _frames(6)
	var g = m.minigames
	check("Practise opens Social's game", g.visible and g._board.game == "talk", "visible %s, game %s" % [g.visible, g._board.game])
	var before := float(pc.skills.get("social", 0.0))
	var events: int = w.events.size()
	m._on_practice_round(1.0)
	var practised := false
	for i in range(events, w.events.size()):
		if w.events[i].kind == "practised" and String(w.events[i].data.get("skill", "")) == "social" and float(w.events[i].data.get("hours", 0.0)) > 0.0:
			practised = true
	check("a round played well is Social lesson time (practise)", practised, "no practised event for social")
	await _frames(240)
	check("...and the player's Social grows by it", float(pc.skills.get("social", 0.0)) > before, "%s -> %s" % [before, pc.skills.get("social", 0.0)])
	check("a chat in a Social lesson still counts as practising it", Sim.chatting_counts("social") and not Sim.chatting_counts("foraging"), "")
	g.close()
	await _frames(2)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
