extends SceneTree
## 0.79, the save policy (designer, 2026-12-06), on the real screen: never a save while time runs or
## the pad is held, nor on the pad's lift; a save when the game pauses itself (Wait off, a sheet
## opening) or by the safety net (five real minutes, at the next still moment); a snapshot under
## way let go when time starts and made again at the next stop; a change made while time stands
## still is on disk by the next of those.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_save079_check.gd -- --world-dir /abs/dir --no-new-world
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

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


func _finger(down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = down
	ev.position = Vector2(200, 800)
	m._input(ev)


func _pad(down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = Vector2(m.hud.pad.SIZE - 12.0, m.hud.pad.SIZE * 0.5)   # the right arm
	m.hud.pad._gui_input(ev)


func _until_still(most: int) -> void:
	for i in most:
		if not m.holding and not m._finishing_step:
			return
		await process_frame


func _settled(most := 600) -> void:   # (a save under way written)
	for i in most:
		if not m.store.snapshotting():
			break
		await process_frame
	m.store.flush()


func _on_disk() -> int:
	var d = JSON.parse_string(FileAccess.get_file_as_string(m.store.dir.path_join("world.json")))
	return int(d.save_seq) if d is Dictionary else -1


func _state() -> String:
	return "seq %d, disk %d, dirty %s, wanted %s, snapshotting %s, holding %s, may change %s (pad %s, finishing %s, button %s, sleeping %s, night %s, busy %s, step %s, run_to %d/%d)" % [m.world.save_seq, _on_disk(), m.dirty, m._save_wanted, m.store.snapshotting(), m.holding,
			m._world_may_change(), m._pad_held, m._finishing_step, m.hud.hold_button.button_pressed, m._sleeping, not m._night.is_empty(), not m._busy.is_empty(), m._step != null, m._run_to, m.world.time]


func _run() -> void:
	var w = m.world
	await _frames(10)
	await _settled()

	# The pad held: time runs, and nothing is saved, even with the safety net long past.
	var seq0: int = w.save_seq
	_finger(true)
	_pad(true)
	await _frames(30)
	m.dirty = true
	m._saved_msec = Time.get_ticks_msec() - 400000
	var t0: int = w.time
	await _frames(90)
	check("time runs with the pad held", w.time > t0, _state())
	check("nothing is saved while the pad is held (the safety net waits too)", w.save_seq == seq0, _state())

	# The lift: nothing saved on it; the safety net (long past) saves at the still moment after.
	m._saved_msec = Time.get_ticks_msec()
	_pad(false)
	_finger(false)
	await _until_still(600)
	await _frames(20)
	check("time stops on the lift", not m.holding, _state())
	check("the pad's lift saves nothing", w.save_seq == seq0 and m.dirty, _state())
	m._saved_msec = Time.get_ticks_msec() - 300001
	await _frames(2)
	check("the safety net saves at the next still moment", w.save_seq == seq0 + 1, _state())
	await _settled()
	check("...and it is on disk", _on_disk() == w.save_seq and not m.dirty, _state())

	# The Wait toggle: nothing saved while it runs; a save as it goes off.
	seq0 = w.save_seq
	m._on_hold_started()
	await _frames(60)
	m.dirty = true
	await _frames(60)
	check("nothing is saved while Wait runs", w.save_seq == seq0, _state())
	m._on_hold_ended()
	await _frames(2)
	check("Wait going off saves", w.save_seq == seq0 + 1, _state())
	await _settled()
	check("...and it is on disk", _on_disk() == w.save_seq, _state())

	# A snapshot under way is let go when time starts, and made again at the next stop.
	m.dirty = true
	m._save_async()
	var dropped: int = m.store.snapshots_dropped
	var whole: int = m.store.snapshots_taken_whole
	m._on_hold_started()
	await _frames(30)
	check("a snapshot under way is let go when time starts (not finished whole)", m.store.snapshots_dropped == dropped + 1 and m.store.snapshots_taken_whole == whole and m._save_wanted and m.dirty, _state())
	m._on_hold_ended()
	await _frames(3)
	await _settled()
	check("...and made again at the next stop", _on_disk() == w.save_seq and not m.dirty and not m._save_wanted, _state())

	# A change made while time stands still (a command): not saved at once, but on disk by the next
	# pause (a sheet opening).
	seq0 = w.save_seq
	var pc = w.pc_entity()
	pc.needs["water"] = 41.5
	m.dirty = true   # (what _command leaves)
	await _frames(10)
	check("a command while still waits for a pause", w.save_seq == seq0 and m.dirty, _state())
	m._open_menu()
	await _frames(3)
	await _settled()
	check("a sheet opening saves it", _on_disk() == w.save_seq and w.save_seq > seq0 and not m.dirty, _state())
	var d = JSON.parse_string(FileAccess.get_file_as_string(m.store.dir.path_join("world.json")))
	var on_disk_water := -1.0
	for e in d.get("entities", []):
		if int(e.get("id", -1)) == int(pc.id):
			on_disk_water = float(e.get("needs", {}).get("water", -1.0))
	check("...with the change in it", absf(on_disk_water - 41.5) < 0.01, "water on disk %s" % on_disk_water)
	m.menu.closed.emit()
	await _frames(5)

	# 0.79 (designer): the Performance log, the menu's switch: off by default, nothing profiled;
	# on, the laps run; the choice kept in the settings file.
	var PerfLog = load("res://view/perf_log.gd")
	var Sim = load("res://sim/sim.gd")
	var Prof = load("res://sim/core/prof.gd")
	PerfLog.settings_path = m.store.dir.path_join("settings_check.cfg")
	PerfLog.load_setting()
	m.set_perf_log(PerfLog.is_on())
	check("the Performance log is off by default: no laps", not PerfLog.on and not Sim.profiling and not Prof.on, "on %s, Sim.profiling %s, Prof.on %s" % [PerfLog.on, Sim.profiling, Prof.on])
	m._on_hold_started()
	await _frames(30)
	check("...and time running records nothing", Sim.PROF.is_empty() and Prof.acc.is_empty() and m._sec.is_empty(), "%d sim parts, %d view parts" % [Sim.PROF.size(), Prof.acc.size()])
	m._on_hold_ended()
	var pb = null
	for b in m.menu.find_children("*", "Button", true, false):
		if String(b.text).begins_with("Performance log"):
			pb = b
	check("the menu has the switch", pb != null and String(pb.text).ends_with("off"), "none" if pb == null else String(pb.text))
	if pb != null:
		pb.pressed.emit()
		check("the switch turns it on", PerfLog.on and Sim.profiling and String(pb.text).ends_with("on"), String(pb.text))
		PerfLog.load_setting()
		check("...and the choice is kept", PerfLog.on, "")
		m._on_hold_started()
		await _frames(30)
		check("...and time running is timed again", not m._sec.is_empty() or not Sim.PROF.is_empty(), "")
		m._on_hold_ended()
		pb.pressed.emit()
		check("and off again", not PerfLog.on and not Sim.profiling and not Prof.on, "")

	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
