extends SceneTree
## 0.95 (playtest: "Whenever I tend plantings, the little droplet icon for the planting i just tended
## stays there until I move, because the game pauses before clearing the icon. It should clear the
## icon then pause."): on the real screen, headless: a young planting and a field want tending beside
## you; Do's Tend runs; when the job ends and time stops, the map's drops (map_fx's marks) are gone
## without moving. tests/test_fixes095.py runs it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_tend095_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Clock := preload("res://sim/core/clock.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Building := preload("res://sim/systems/building.gd")

var m
var n := 0
var failed := 0
var at := Vector2i(-1, -1)
var plant = null
var field = null
var phase := 0
var waited := 0
var stage := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _open_ground(w, size: int, terrain := "grass") -> Vector2i:
	var pc = w.pc_entity()
	for r in range(2, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				var ok := true
				for y in range(-1, size + 1):
					for x in range(-1, size + 1):
						var q := p + Vector2i(x, y)
						if w.map.terrain_at(q) != terrain or w.structure_at(q) != null or Building.plan_at(w, m.defs, q) != null:
							ok = false
				if ok:
					return p
	return Vector2i(-1, -1)


## The drop on the structure at `p` now, as the map would draw it ("" none).
func _drop_at(p: Vector2i) -> String:
	for mk in m.map_view._fx._crop_marks():
		if Vector2i(int(mk[0].position.x / 16.0), int(mk[0].position.y / 16.0)) == p:
			return String(mk[1])
	return ""


func _tend(pid: String, where: Vector2i, what: String) -> bool:
	var w = m.world
	var pc = w.pc_entity()
	match phase:
		0:
			m.map_view._fx._marks_key = []
			check("the %s is marked as wanting tending" % what, _drop_at(where) != "", "no drop")
			m._start_work(pid, true)
			check("Tend starts (%s)" % pid, pc.action != null, "%s" % [w.events.slice(-3)])
			phase = 1
			waited = 0
			return false
		1:
			waited += 1
			# a few frames to draw the marks with time running, as the play screen does
			if waited < 2000 and (pc.action != null or m.hud.hold_button.button_pressed):
				return false
			check("the job ended and time stopped (%s)" % what, pc.action == null and not m.hud.hold_button.button_pressed, "%d frames" % waited)
			phase = 2
			waited = 0
			return false
		_:
			waited += 1
			if waited < 3:
				return false   # (a frame or two of the play screen standing still)
			check("the %s's drop is gone once time stops, without moving" % what, _drop_at(where) == "", "still %s" % _drop_at(where))
			phase = 0
			return true


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	if n == 5:
		for id in w.entity_ids():
			if id != w.pc:
				w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY   # (no offers over the screen)
		w.time = (0 * int(defs.config.calendar.season_days) + 3) * Clock.DAY + 10 * Clock.HOUR + 30   # spring, half a minute in
		at = _open_ground(w, 5)
		check("there's open ground near", at.x >= 0, "none")
		if at.x < 0:
			return true
		plant = w.add_structure(defs, "young_bush", at + Vector2i(2, 3), 0.0)
		plant["planted"] = w.time - 3 * Clock.DAY
		plant["by"] = pc.id
		plant["tended"] = w.time - 6 * Clock.DAY   # past its time
		var pid := String(Farming.sow_processes(defs)[0])
		var crop_id := String(defs.get_def("processes", pid).plants)
		var every := float(defs.get_def("crops", crop_id).needs_tending_every_days)
		field = w.add_structure(defs, "field", at, 0.0)
		field["crop"] = {"id": crop_id, "sown": w.time - int((every - 0.5) * Clock.DAY), "progress": 3.0, "tended": w.time - int((every - 0.5) * Clock.DAY), "neglect": 0, "failed": ""}
		pc.pos = at + Vector2i(1, 3)   # beside the bush only (the field's footprint is at..at+1)
		pc.action = null
		return false
	if n < 8:
		return false
	if stage == 0:
		if _tend("tend_planting", Vector2i(int(plant.pos[0]), int(plant.pos[1])), "planting"):
			stage = 1
			pc.pos = at + Vector2i(2, 1)   # beside the field (and the bush, tended now)
			pc.action = null
		return false
	if _tend("tend_field", at, "field"):
		print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
		quit(0 if failed == 0 else 1)
		return true
	return false
