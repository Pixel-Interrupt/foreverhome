extends SceneTree
## 0.79 (perf079): the real screen with the player at work, as the phone's log had it (the
## Wait toggle on a job, a round done every so often, the toggle going off when it is done).
## main.tscn on a world dir (as bench_view047), then the first few processes that can be done
## where the player stands, each started with the toggle, one after another, for --seconds;
## each frame timed with main._process's parts, and with --deep the frames over --slow ms
## (default 30) are listed with their costliest Prof laps and the events the screen announced.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 \
##       --script res://tools/bench_work079.gd -- --world-dir DIR --no-title [--seconds 40] [--deep] [--process ID]
## It saves into the world dir: run it on a copy.

const Args := preload("res://tools/args.gd")
const Prof := preload("res://sim/core/prof.gd")
const Work := preload("res://sim/systems/work.gd")

var m
var n := 0
var phase := "boot"
var seconds := 40.0
var slow := 30.0
var t0 := 0
var last := 0
var frames := []   # [interval, process, sim, map, hud, save]
var jobs: Array = []
var ji := 0
var started := 0
var seen := 0
var prev_acc := {}
var slow_frames := []


func _initialize() -> void:
	var args := Args.parse()
	seconds = float(args.get("seconds", "40"))
	slow = float(args.get("slow", "30"))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _pick_jobs() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var want := String(Args.parse().get("process", ""))
	for pid in m.defs.ids("processes"):
		if want != "" and pid != want:
			continue
		if String(Work.check(w, m.defs, pc, pid).why) == "":
			jobs.append(pid)
	print("can do here: %s" % [jobs])


func _start_next() -> void:
	if jobs.is_empty():
		return
	var pid: String = jobs[ji % jobs.size()]
	ji += 1
	# as the Do sheet's row: the command (which saves, time standing still), then the toggle
	if m._command({"type": "work", "process": pid, "repeat": true}):
		m._begin()
		started += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m.hud == null or m._booting:
		return false
	match phase:
		"boot":
			if not m._warming and n > 30 or n > 2000:
				_pick_jobs()
				phase = "work"
				Prof.on = Args.parse().has("deep")
				t0 = Time.get_ticks_usec()
				last = t0
				seen = m.world.events.size()
				_start_next()
		"work":
			var now := Time.get_ticks_usec()
			var f: Array = m.frame_ms
			var dt := (now - last) / 1000.0
			frames.append([dt, f[0], f[1], f[2], f[3], f[4], float(f[0]) - float(f[1]) - float(f[2]) - float(f[3]) - float(f[4])])
			last = now
			if Prof.on:
				if float(f[0]) > slow:
					var laps := []
					for k in Prof.acc:
						var d := int(Prof.acc[k]) - int(prev_acc.get(k, 0))
						if d > 1000:
							laps.append([d, k])
					laps.sort()
					laps.reverse()
					var kinds := []
					for i in range(mini(seen, m.world.events.size()), m.world.events.size()):
						kinds.append(String(m.world.events[i].kind))
					slow_frames.append("%.1f ms (sim %.1f map %.1f hud %.1f save %.1f) events %s laps %s" % [f[0], f[1], f[2], f[3], f[4], kinds,
							", ".join(laps.slice(0, 8).map(func(x): return "%s %.1f" % [x[1], x[0] / 1000.0]))])
				prev_acc = Prof.acc.duplicate()
			seen = m.world.events.size()
			var pc = m.world.pc_entity()
			# --pause S: the toggle off for S seconds after every S seconds of work (the phone's log:
			# the slow frames came as time ran again after standing still)
			var pause := float(Args.parse().get("pause", "0"))
			if pause > 0.0:
				var on: bool = int((now - t0) / (pause * 1e6)) % 2 == 0
				if not on and m.hud.hold_button.button_pressed:
					m.hud.hold_button.button_pressed = false
				elif on and not m.hud.hold_button.button_pressed and m._step == null:
					if pc.action == null:
						_start_next()
					else:
						m._begin()
			elif not m.hud.hold_button.button_pressed and m._step == null:
				_start_next()
			if now - t0 >= int(seconds * 1e6):
				m._stop_time()
				_report()
				return true
	return false


func _report() -> void:
	var names := ["frame", "process", "sim", "map", "hud", "save", "rest"]
	var k := frames.size()
	print("WORK %d frames in %.1f s (%.1f fps); %d jobs started; day %d" % [k, seconds, k / seconds, started, m.world.time / 86400])
	for c in names.size():
		var xs := []
		var tot := 0.0
		for f in frames.slice(10):
			xs.append(f[c])
			tot += f[c]
		xs.sort()
		var z := xs.size()
		print("  %-8s mean %6.2f  p95 %6.1f  p99 %6.1f  worst %6.1f ms" % [names[c], tot / z, xs[int(z * 0.95)], xs[int(z * 0.99)], xs[-1]])
	var big := 0
	for f in frames:
		if float(f[6]) > 20.0 or float(f[5]) > 20.0:
			big += 1
	print("  frames with rest or save over 20 ms: %d" % big)
	print("  sliced snapshots let go as time ran: %s" % [m.store.get("snapshots_dropped")])   # (0.79; null before it)
	for line in slow_frames:
		print("  SLOW " + line)
	if Prof.on:
		Prof.report(30)
