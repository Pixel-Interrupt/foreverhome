extends SceneTree
## 1.6 (rumour_one_toast) on the real screen: what one person tells the player in a breath is one notification, the rumour
## and the one that doesn't ring true together; what someone else says is their own.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_told160_check.gd -- --world-dir DIR --new-world [--shots DIR]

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
	var pc = w.pc_entity()
	var others: Array = w.entities.values().filter(func(e): return e.kind == "person" and e.alive and e.id != pc.id)
	var a: int = others[0].id
	var b: int = others[1].id
	var at: Vector2i = pc.pos
	m.hud.toast("")
	var heard := {"k": "ore", "p": String(w.place_ids.keys()[0]), "t": w.time, "x": at.x + 30, "y": at.y, "v": 1, "loud": true}
	w.record("tale_seen_through", [pc.id, a], {"what": "ore", "x": at.x, "y": at.y + 40})
	w.record("heard", [pc.id, a], heard)
	w.record("tale_seen_through", [pc.id, b], {"what": "an old ruin", "x": at.x, "y": at.y + 60})
	await _frames(4)
	var said: Array = m.hud._stack.map(func(t): return String(t.text))
	print("   ", said)
	var nm := String(w.entities[a].name)
	var one: Array = said.filter(func(t): return t.contains(nm))
	check("one person's telling is one notification", one.size() == 1 and String(one[0]).contains("ring true") and String(one[0]).contains(nm + ":"), "%s" % [one])
	check("another's is their own", said.filter(func(t): return t.contains(String(w.entities[b].name))).size() == 1 and said.size() >= 2)
	await _shot("told")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
