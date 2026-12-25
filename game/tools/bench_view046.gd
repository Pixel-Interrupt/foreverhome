extends SceneTree
## 0.46 speed: the real screen on a world dir (the player's post-skip world, 63 people), frame by
## frame: holding time for `--frames` frames, the frame split into the step, the map's refresh
## and the HUD's; then (with --sleep) a night under the tent, its frames timed. Also shots.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 \
##       --script res://tools/bench_view046.gd -- --world-dir DIR --no-title [--frames 600] [--sleep] [--shots DIR]

const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")

var m
var n := 0
var phase := "boot"
var frames := 600
var samples := []        # [total, sim, map, hud] ms per held frame
var night_frames := []   # ms per frame while the night ran
var shots := ""
var _t := 0
var _shot_i := 0


func _arg(name: String, def: String) -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(name)
	return a[i + 1] if i >= 0 and i + 1 < a.size() else def


func _initialize() -> void:
	frames = int(_arg("--frames", "600"))
	shots = _arg("--shots", "")
	m = load("res://view/main.tscn").instantiate()   # (run with -- --no-title: the title is not over the map)
	root.add_child(m)


func _shot(name: String) -> void:
	if shots == "":
		return
	var img := root.get_texture().get_image()
	img.save_png(shots.path_join("%s.png" % name))
	print("shot ", shots.path_join("%s.png" % name))


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m.hud == null:
		return false
	match phase:
		"boot":
			if n > 30:
				m._on_hold_started()
				phase = "hold"
				n = 0
				_t = Time.get_ticks_usec()
		"hold":
			# the frame that just ran: main's own laps are not exposed, so time the parts here
			var now := Time.get_ticks_usec()
			var total := (now - _t) / 1000.0
			_t = now
			var ps := Time.get_ticks_usec()
			m.map_view.refresh()
			var map_ms := (Time.get_ticks_usec() - ps) / 1000.0
			ps = Time.get_ticks_usec()
			m._refresh_hud()
			var hud_ms := (Time.get_ticks_usec() - ps) / 1000.0
			samples.append([total, map_ms, hud_ms])
			if n == 60:
				_shot("play")
			if n >= frames:
				m._on_hold_ended()
				_report()
				if OS.get_cmdline_user_args().has("--sleep"):
					var pc = m.world.pc_entity()
					pc.needs["rest"] = 40.0
					m._on_sleep()
					phase = "night"
					n = 0
					_t = Time.get_ticks_usec()
				else:
					return true
		"night":
			var now := Time.get_ticks_usec()
			night_frames.append((now - _t) / 1000.0)
			_t = now
			if n in [10, 40, 90] or (m._night.get("done", false) and _shot_i == 0):
				if m._night.get("done", false):
					_shot_i = 1
				_shot("night_%d" % n)
			if not m._sleeping:
				var tot := 0.0
				var worst := 0.0
				for f in night_frames:
					tot += f
					worst = maxf(worst, f)
				print("NIGHT %d frames, %.1f s, worst frame %.0f ms, world now %s" % [night_frames.size(), tot / 1000.0, worst, Clock.hour(m.world.time)])
				_shot("woke")
				return true
	return false


func _report() -> void:
	var tot := 0.0
	var mp := 0.0
	var hd := 0.0
	var worst := 0.0
	var over := 0
	for s in samples.slice(5):
		tot += s[0]
		mp += s[1]
		hd += s[2]
		worst = maxf(worst, s[0])
		if s[0] > 33.0:
			over += 1
	var k := float(maxi(1, samples.size() - 5))
	print("VIEW %d frames held: %.1f ms a frame (worst %.0f, %d over 33 ms); map refresh %.2f ms, hud %.2f ms a frame (measured again after the frame)" % [k, tot / k, worst, over, mp / k, hd / k])
