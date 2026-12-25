extends SceneTree
## 0.74, two playtest notes on the real screen:
##  - "add cancel path-laying by moving, just like moving cancels everything else": with "Lay a
##    path as I walk" on and a tile being laid, a fresh press of the pad another way stops laying
##    as you walk (the tile left unlaid, a toast says so) and the step goes on that way; a fresh
##    press the same way, a held thumb, and a held thumb rolled another way all keep laying;
##  - falling asleep in a break (the player's own AI lies them down) froze the phone for 4.9 s: the
##    night now runs inside the step a slice a frame, under the night's picture, the pad idle, and
##    the player wakes as before.
##   godot --path game --fixed-fps 60 --script res://tools/ui_ux074_check.gd -- --world-dir /abs/dir --no-new-world
## tests/test_ui_ux074.py runs it (under xvfb-run where installed).

const Paths := preload("res://sim/systems/paths.gd")
const Breaks := preload("res://sim/systems/breaks.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")

const STOPPED := "Stopped laying paths as you walk."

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


## Frames until `cond` holds (at most `most`); whether it did.
func _until(cond: Callable, most: int) -> bool:
	for i in most:
		if cond.call():
			return true
		await process_frame
	return cond.call()


## A direction from the player whose tile takes an earth path, then one from that tile (not back)
## that is walkable: [d, d2], or [] if none.
func _ways(w, defs, pc) -> Array:
	for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var p: Vector2i = pc.pos + d
		if not w.map.walkable(p) or w.structure_at(p) != null or Paths.lay_refusal(w, defs, pc, "earth_path", p, false) != "":
			continue
		for d2 in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			if d2 != d and d2 != -d and w.map.walkable(p + d2) and w.structure_at(p + d2) == null:
				return [d, d2]
	return []


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._stop_time()
	pc.ai.erase("offer")
	for id in w.entity_ids():   # (no offers to the player while walking: an offer stops the clock)
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	# find open ground to walk on
	var ways := _ways(w, defs, pc)
	for tries in 40:
		if not ways.is_empty():
			break
		pc.pos += Vector2i(1, 1)
		ways = _ways(w, defs, pc)
	check("open ground to lay on", not ways.is_empty(), "%s" % pc.pos)
	if ways.is_empty():
		_end()
		return
	var d: Vector2i = ways[0]
	var d2: Vector2i = ways[1]
	await _frames(5)

	# --- laying as you walk: a fresh press the same way keeps it, another way stops it
	check("paving turned on", m._command({"type": "pave", "path": "earth_path"}) and String(pc.ai.get("pave", "")) == "earth_path")
	var from: Vector2i = pc.pos
	var tile: Vector2i = from + d
	m._on_pad(d)
	var laying := await _until(func(): return pc.pos == tile and pc.action != null and pc.action.has("lay"), 1200)
	check("the step onto the tile waits on its laying", laying, "%s %s" % [pc.pos, pc.action])
	m._on_pad_released()
	await _frames(2)
	check("lifted, the tile is still being laid", pc.action != null and pc.action.has("lay") and pc.ai.has("pave"), "%s" % [pc.action])
	m._on_pad(d)   # a fresh press the same way: a step a tap, the laying goes on
	await _frames(2)
	check("a fresh press the same way keeps laying", pc.ai.has("pave") and pc.action != null and pc.action.has("lay"), "%s %s" % [pc.ai.get("pave"), pc.action])
	check("and says nothing of stopping", not m.hud.toasts_up().has(STOPPED), "%s" % [m.hud.toasts_up()])
	m._on_pad_released()
	m._on_pad(d2)   # a fresh press another way
	check("a fresh press another way stops laying as you walk", not pc.ai.has("pave"), "%s" % [pc.ai.get("pave")])
	check("the tile's laying is dropped", pc.action != null and not pc.action.has("lay") and not pc.action.has("lay_left"), "%s" % [pc.action])
	check("a toast says so", m.hud.toasts_up().has(STOPPED), "%s" % [m.hud.toasts_up()])
	var went := await _until(func(): return pc.pos == tile + d2, 1200)
	m._on_pad_released()
	await _frames(10)
	check("the step goes on the new way", went, "at %s, wanted %s" % [pc.pos, tile + d2])
	check("the tile is left unlaid", Paths.at(w, tile) != "earth_path", Paths.at(w, tile))
	check("and the next tile too", Paths.at(w, tile + d2) != "earth_path", Paths.at(w, tile + d2))

	# --- held steady (and a held thumb rolled), the laying goes on
	m._stop_time()
	await _frames(3)
	ways = _ways(w, defs, pc)
	for tries in 40:
		if not ways.is_empty():
			break
		pc.pos += Vector2i(1, 1)
		ways = _ways(w, defs, pc)
	d = ways[0]
	d2 = ways[1]
	tile = pc.pos + d
	m._command({"type": "pave", "path": "earth_path"})
	m._on_pad(d)
	laying = await _until(func(): return pc.pos == tile and pc.action != null and pc.action.has("lay"), 1200)
	m._on_pad(d2)   # rolled while held
	await _frames(2)
	check("a held thumb rolled another way keeps laying", laying and pc.ai.has("pave") and pc.action != null and pc.action.has("lay"), "%s %s" % [pc.ai.get("pave"), pc.action])
	var laid := await _until(func(): return Paths.at(w, tile) == "earth_path", 2400)
	check("held, the tile is laid", laid, "%s at %s" % [Paths.at(w, tile), tile])
	check("and paving stays on", pc.ai.has("pave"))
	m._on_pad_released()
	await _frames(60)
	m._stop_time()
	m._command({"type": "pave", "path": ""})
	await _frames(5)

	# --- the night their own AI lies them down for, a slice a frame
	pc.needs["rest"] = 30.0
	pc.ai.erase("idle_until")
	pc.ai["next_think"] = 0
	Breaks.start(w, defs, pc, 0.0)
	var t0: int = w.time
	m.hud.hold_button.button_pressed = true
	var owed := await _until(func(): return m._night.has("step"), 6000)
	check("the break's sleep is shown as a night", owed and m._sleeping and m._night_pic.visible, "owed %s sleeping %s (%s)" % [owed, m._sleeping, pc.action])
	if not owed:
		_end()
		return
	var at: Vector2i = pc.pos
	m._on_pad(Vector2i(1, 0))
	m._on_pad_released()
	var frames := 0
	var worst := 0
	var t_last := Time.get_ticks_msec()
	var t_begin := t_last
	var paused := 0
	while not m._night.is_empty() and frames < 20000:
		await process_frame
		var now := Time.get_ticks_msec()
		worst = maxi(worst, now - t_last)
		t_last = now
		frames += 1
		if Sim.in_night(m._step):
			paused += 1
	var whole := Time.get_ticks_msec() - t_begin
	print("  the night: %d frames, %d of them paused in it, %d ms in all, the worst frame %d ms; %.1f game hours" % [frames, paused, whole, worst, (w.time - t0) / 3600.0])
	check("the pad did nothing while asleep", pc.pos == at, "%s -> %s" % [at, pc.pos])
	check("the night ran over many frames", paused >= 5, "%d" % paused)
	check("no frame carried most of it", worst * 2 < whole, "worst %d of %d ms" % [worst, whole])
	var woke := false
	for i in range(w.events.size() - 1, -1, -1):
		var ev: Dictionary = w.events[i]
		if int(ev.get("t", 0)) < t0:
			break
		if ev.kind == "woke" and int(w.pc) in ev.who:
			woke = true
			break
	check("they woke, and the screen with them", woke and not m._sleeping and (pc.action == null or pc.action.type != "sleep") and w.time - t0 >= 4 * 3600,
			"woke %s sleeping %s action %s, %d s" % [woke, m._sleeping, pc.action, w.time - t0])
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
