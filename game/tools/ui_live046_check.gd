extends SceneTree
## 0.46 through the real screen (headless, --fixed-fps 60): a practice round's end no longer
## runs its half hour in the frame (playtest: "Lag when flipping last card in Right Remedy
## minigame... always the last one"): the clock runs on a slice a frame, the round's result is
## said once the half hour has passed, and nothing else moves the clock meanwhile.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_live046_check.gd -- --world-dir DIR

var m
var n := 0
var failed := 0
var t0 := 0
var start_frame := 0
var said_meanwhile := ""


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m.hud == null:
		return false
	var w = m.world
	match n:
		5:
			var pc = w.pc_entity()
			var hale = null
			for id in w.entity_ids():
				if w.entities[id].name == "Hale":
					hale = w.entities[id]
			pc.action = null
			pc.needs["rest"] = 90.0
			hale.pos = pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos + Vector2i(0, 1)
			hale.action = {"type": "teach", "student": pc.id, "skill": "smithing"}
			hale.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "smithing", "since": w.time, "until": w.time + 4 * 3600}
			m._open_practice() if m.has_method("_open_practice") else null
			t0 = w.time
			var f0 := Time.get_ticks_usec()
			m._on_practice_round(0.8)
			var ms := (Time.get_ticks_usec() - f0) / 1000.0
			check("the round's end doesn't run the half hour in its frame", w.time - t0 < 30 * 60 and not m._busy.is_empty(), "%d game s in the frame (%.0f ms)" % [w.time - t0, ms])
			said_meanwhile = m.minigames._result.text
			start_frame = n
		_:
			if n > 5 and n < 5000 and not m._busy.is_empty():
				return false
			if n > 5:
				check("meanwhile the minigame says the time is passing", said_meanwhile.find("Resting between lessons") >= 0, said_meanwhile)
				check("the half hour passes, over several frames", w.time - t0 >= 30 * 60 and n - start_frame >= 2, "%d game s over %d frames" % [w.time - t0, n - start_frame])
				check("then the round's result is said", m.minigames._result.text.find("lesson") >= 0 or m.minigames._result.text.find("round") >= 0 or m.minigames._result.text.find("xp") >= 0, m.minigames._result.text)
				print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
				quit(0 if failed == 0 else 1)
	return false
