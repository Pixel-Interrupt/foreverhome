extends SceneTree
## 1.6 (defenders_wait_alive) on the real screen: a band here to defend the village has a small sign over each name, their
## words say what they're at, and their Talk sheet says why they are here. The world is check_standby160's (`--save`).
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_standby160_check.gd -- --world-dir DIR --no-new-world [--shots DIR]

const StandBy := preload("res://sim/systems/stand_by.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--shots"):
		shots = args[args.find("--shots") + 1]
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	failed += 0 if ok else 1


func _process(_d: float) -> bool:
	n += 1
	if n > 20000:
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
	if shots != "":
		await _frames(3)
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run() -> void:
	await _frames(20)
	var w = m.world
	var here := StandBy.defenders(w)
	check("they are here to defend", here.size() >= 2, "%s" % [here])
	check("the map knows them", m.map_view.guard_marks == here, "%s" % [m.map_view.guard_marks])
	var who = null
	for id in here:
		if m.map_view._labels.has(id) and w.entities[id].tier == 1:
			who = w.entities[id]
			var l = m.map_view._labels[id]
			check("a sign over the name of %s" % who.name, l.has_node("guard") and l.get_node("guard").texture != null)
			print("   %s: %s" % [who.name, m.map_view._doing_words(who)])
	if who != null:
		w.pc_entity().pos = preload("res://sim/systems/places.gd").free_beside(w, Rect2i(who.pos, Vector2i.ONE), who.pos)
		await _frames(30)
		await _shot("map")
		m._open_talk(who)
		await _frames(10)
		var said: Array = m.sheet.find_children("*", "Label", true, false).filter(func(l): return l.has_meta("talk_guard")).map(func(l): return l.text)
		check("their sheet says why", said.size() == 1 and String(said[0]).begins_with("Here to defend"), "%s" % [said])
		await _shot("talk")
		m.sheet.close()
	for c in preload("res://sim/systems/defend.gd").calls(w):
		c["closed"] = w.time
	m._sight_marked_at = -1
	m._sight_marks()
	await _frames(5)
	check("the band gone, the signs with it", who != null and not m.map_view._labels[who.id].has_node("guard"))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
