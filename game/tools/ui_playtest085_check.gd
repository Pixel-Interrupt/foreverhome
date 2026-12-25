extends SceneTree
## 0.85 playtest notes on the real screen, headless:
##  - a villager's glimmer lights the ground at night, as the player's own does (map_view._carried);
##  - a tap on a hut's tile opens its chore board though someone stands on the next tile; a tap on
##    open ground beside them still finds them;
##  - home, for "good to be home again", reaches out to the home's border (Culture);
##  - no "their doors are shut to you" in the sleep hint.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_playtest085_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Places := preload("res://sim/systems/places.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Clock := preload("res://sim/core/clock.gd")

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


func _title() -> String:
	return String(m.sheet._title.text) if m.sheet.visible else "(closed)"


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	await _frames(10)

	# Home reaches its border.
	var home_id: String = Places.home_id(w, pc)
	var bd: Rect2i = Culture.border(w, home_id)
	var reach: Rect2i = m._home_reach(pc)
	check("home for the away card takes in the home's border", bd.size == Vector2i.ZERO or reach.encloses(bd), "reach %s, border %s" % [reach, bd])

	# A hut's chore board, someone beside its tile.
	var hut = null
	for s in w.structures:
		if int(defs.get_def("structures", s.type).get("capacity", 0)) > 0 and String(w.map.place_at(Vector2i(int(s.pos[0]), int(s.pos[1]))).get("id", "")) != "":
			hut = s
			break
	var other = null
	for e in w.living_people():
		if e.id != pc.id and e.tier == 1:
			other = e
			break
	if hut == null or other == null:
		check("a hut and someone near to tap beside", false, "hut %s, other %s" % [hut != null, other != null])
	else:
		var tile := Vector2i(int(hut.pos[0]), int(hut.pos[1]))
		var beside := tile + Vector2i(0, -1)
		other.action = null
		other.pos = beside
		m.map_view.refresh()
		await _frames(3)
		m.sheet.close()
		m._on_map_tapped(tile)
		await _frames(2)
		check("a tap on the hut opens its chores, not the talk of someone beside it", _title().begins_with("Chores"), _title())
		m.sheet.close()
		await _frames(2)
		# open ground: a near miss still finds them
		var open := beside + Vector2i(0, -1)
		for k in 8:
			if w.structure_at(open) == null and w.map.walkable(open):
				break
			open += Vector2i(1, 0)
		other.pos = open + Vector2i(1, 0)
		m.map_view.refresh()
		await _frames(3)
		if w.structure_at(open) == null:
			m._on_map_tapped(open)
			await _frames(2)
			check("a tap on open ground beside someone still finds them", _title() == other.name or _title() == "Who?", _title())
			m.sheet.close()

	# A villager's glimmer lights the night.
	if other != null:
		var day0: int = w.time - w.time % Clock.DAY
		w.time = day0 + Clock.DAY   # midnight
		other.pos = pc.pos + Vector2i(2, 0)
		other.ai["light"] = {"spell": "glimmer", "radius": 6, "until": w.time + 6 * Clock.HOUR}
		m.map_view.refresh()
		await _frames(50)
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 700:
			await process_frame
		var l = m.map_view._carried.get(other.id)
		check("a villager's glimmer throws a light at night", l != null and is_instance_valid(l) and l.enabled and l.energy > 0.1, "light %s" % [l])
		other.ai.erase("light")
		t0 = Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 700:
			await process_frame
		var l2 = m.map_view._carried.get(other.id)
		check("and none once it is out", l2 == null or not is_instance_valid(l2) or not l2.enabled, "")

	# The sleep hint never says the doors are shut.
	var said: String = m._sleep_hint()
	check("the sleep hint doesn't say their doors are shut", not "doors are shut" in said, said)

	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
