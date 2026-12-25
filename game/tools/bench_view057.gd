extends SceneTree
## 0.57 (perf057; playtest: "progress bars and movement are a bit choppy", "a full night of rest
## takes a good 10-12 seconds"): the real screen at home on a world dir, time running.
##   godot --headless --path game --script res://tools/bench_home057.gd -- --make-dir DIR   (once)
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 \
##       --script res://tools/bench_view057.gd -- --world-dir COPY --no-title [--seconds 30] [--sleep [--at HH]] [--deep]
## Default: the Wait toggle on for --seconds real seconds; each frame timed (its interval and
## main._process's parts) and the game seconds the clock moved in it, so the stalls (frames in
## which time stood still while it ran: a minute's step under way) and the bursts after show.
## --sleep: the player made tired (rest 20) and sent to sleep as the Rest sheet does; the real
## seconds and frames until they are up again, and the worst frame. The run saves into the world
## dir: give it a copy (cp -r DIR COPY) each time.

const Args := preload("res://tools/args.gd")
const Prof := preload("res://sim/core/prof.gd")
const Commands := preload("res://sim/core/commands.gd")

var m
var n := 0
var phase := "boot"
var seconds := 30.0
var t0 := 0
var last := 0
var last_time := 0
var frames := []   # [interval, process, sim, map, hud, save, game seconds moved]

func _initialize() -> void:
	seconds = float(Args.parse().get("seconds", "30"))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m.hud == null or m._booting:
		return false
	var now := Time.get_ticks_usec()
	match phase:
		"boot":
			if not m._warming and n > 30 or n > 3000:
				Prof.on = Args.parse().has("deep")
				var pc = m.world.pc_entity()
				print("at home: day %d %02d:%02d, %s at %s" % [m.world.time / 86400, m.world.time % 86400 / 3600, m.world.time % 3600 / 60, pc.name, pc.pos])
				if Args.parse().has("sleep"):
					if Args.parse().has("at"):   # the clock run on (untimed) to --at o'clock first: a night, not a nap
						var to: int = (m.world.time / 86400) * 86400 + int(Args.parse().at) * 3600
						if to <= m.world.time:
							to += 86400
						Commands.advance_some(m.world, m.defs, to)
						m.map_view.refresh()
						print("clock run on to day %d %02d:%02d" % [m.world.time / 86400, m.world.time % 86400 / 3600, m.world.time % 3600 / 60])
						now = Time.get_ticks_usec()
					pc.needs["rest"] = 20.0
					m._on_sleep()
					phase = "sleep"
				else:
					m.hud.hold_button.button_pressed = true
					m._on_hold_started()
					phase = "wait"
				t0 = now
				last = now
				last_time = m.world.time
		"wait", "sleep":
			var f: Array = m.get("frame_ms")
			frames.append([(now - last) / 1000.0, f[0], f[1], f[2], f[3], f[4], m.world.time - last_time])
			last = now
			last_time = m.world.time
			var over: bool = (phase == "wait" and now - t0 >= int(seconds * 1e6)) or (phase == "sleep" and not m._sleeping and frames.size() > 5) or now - t0 > 120 * 1000000
			if over:
				_report(now)
				if Prof.on:
					Prof.report(40)
				return true
	return false


func _report(now: int) -> void:
	var k := frames.size()
	var real := (now - t0) / 1e6
	print("VIEW %s: %d frames in %.2f s (%.1f fps); day %d %02d:%02d" % [phase, k, real, k / real, m.world.time / 86400, m.world.time % 86400 / 3600, m.world.time % 3600 / 60])
	var names := ["frame", "process", "sim", "map", "hud", "save"]
	for c in names.size():
		var xs := []
		var tot := 0.0
		for f in frames.slice(5):
			xs.append(f[c])
			tot += f[c]
		xs.sort()
		var z := xs.size()
		print("  %-8s mean %6.2f  p95 %6.1f  p99 %6.1f  worst %6.1f ms" % [names[c], tot / z, xs[int(z * 0.95)], xs[int(z * 0.99)], xs[-1]])
	if phase == "wait":   # the clock's steadiness: game seconds a frame (5 is one tick)
		var still := 0
		var run := 0
		var longest := 0
		var most := 0
		var hist := {}
		for f in frames.slice(5):
			var g: int = int(f[6])
			hist[g] = int(hist.get(g, 0)) + 1
			most = maxi(most, g)
			if g == 0:
				still += 1
				run += 1
				longest = maxi(longest, run)
			else:
				run = 0
		var ks: Array = hist.keys()
		ks.sort()
		print("  clock: %d of %d frames stood still (longest %d in a row), most in one frame %d game s; game s a frame: %s" % [still, k - 5, longest, most, ", ".join(ks.map(func(g): return "%d:%d" % [g, hist[g]]))])
