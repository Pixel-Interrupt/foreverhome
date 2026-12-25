extends SceneTree
## 0.82 UI (history-type screens): how long the Menu's reading screens take to open on a world,
## the call that fills the sheet and the frames until it is laid out. The designer: History and
## Obituaries "load slowly". Copy a world's folder (world.json, atlas.json) to a scratch dir first:
## the game saves into the folder it is given.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/bench_history082.gd -- --world-dir /abs/scratch/world --no-new-world [--rounds 3]

const HistoryScreens := preload("res://view/history_screens.gd")

var m
var n := 0
var started := false
var rounds := 3


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--rounds")
	if i >= 0 and i + 1 < args.size():
		rounds = int(args[i + 1])
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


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


func _time(label: String, open: Callable) -> void:
	var calls := []
	var totals := []
	for r in rounds:
		m.sheet.close()
		await _frames(3)
		var t0 := Time.get_ticks_usec()
		open.call()
		var t1 := Time.get_ticks_usec()
		await _frames(2)   # laid out and drawn
		var t2 := Time.get_ticks_usec()
		calls.append((t1 - t0) / 1000.0)
		totals.append((t2 - t0) / 1000.0)
	print("BENCH %s: fill %s ms, to drawn %s ms (rows %d)" % [label, ", ".join(calls.map(func(x): return "%.0f" % x)),
			", ".join(totals.map(func(x): return "%.0f" % x)), m.sheet._rows.get_child_count()])


func _run() -> void:
	var w = m.world
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(3)
	if m.season_card.visible:
		m.season_card.hide()
	print("BENCH world: %d history, %d events, %d obituaries" % [w.homestead_history.size(), w.events.size(), w.obituaries.size()])
	var kinds := {}
	for ev in w.homestead_history:
		kinds[ev.kind] = int(kinds.get(ev.kind, 0)) + 1
	print("BENCH history kinds: %s" % JSON.stringify(kinds))
	await _time("history", func(): HistoryScreens.homestead(m.sheet, m.world, m.defs))
	await _time("obituaries", func(): HistoryScreens.obituaries(m.sheet, m.world, m.defs))
	await _time("fights", func(): HistoryScreens.fights(m.sheet, m.world, m.defs))
	await _time("story", func(): m._open_story(m.world.pc))
	print("ALL PASS")
	quit(0)
