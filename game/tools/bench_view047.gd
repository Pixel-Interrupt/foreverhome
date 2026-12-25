extends SceneTree
## 0.47 speed: the real screen walking. main.tscn on a world dir, the d-pad held along the
## benchmark's route (tools/snap047_walk.gd) for --seconds real seconds, each frame timed: the
## frame (interval between frames, drawing included) and main._process's own parts (sim, map,
## hud, save). Prints mean, p95, p99 and worst of each.
##   godot --headless --path game --script res://tools/bench_snap047.gd -- --make-dir DIR   (once)
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 \
##       --script res://tools/bench_view047.gd -- --world-dir DIR --no-title [--seconds 40] [--route loop] [--shot FILE]
## The walk saves into the world dir: run it on a copy (cp -r DIR COPY) to start each run alike.
## 0.73: `--bare` draws everyone as before, without what they have on and in hand (MapView.gear_shown).

const Walk := preload("res://tools/snap047_walk.gd")
const Args := preload("res://tools/args.gd")
const Prof := preload("res://sim/core/prof.gd")

var m
var n := 0
var phase := "boot"
var seconds := 40.0
var route: Array = []
var ri := 0
var t0 := 0
var last := 0
var frames := []   # [interval, process, sim, map, hud, save] ms
var shot := ""
var _boot_at := 0


func _initialize() -> void:
	var args := Args.parse()
	seconds = float(args.get("seconds", "40"))
	shot = String(args.get("shot", ""))
	if args.has("bare"):
		load("res://view/map_view.gd").gear_shown = false
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)
	_boot_at = Time.get_ticks_msec()


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m.hud == null or m._booting:
		return false
	match phase:
		"boot":
			# the screen warms the map's groundwork while time stands still (AI.prewarm), as
			# it would while the player looks around before walking
			if not m._warming and n > 30 or n > 2000:
				route = Walk.route(m.world, String(Args.parse().get("route", "loop")))
				phase = "walk"
				Prof.on = Args.parse().has("deep")
				t0 = Time.get_ticks_usec()
				last = t0
				print("walking from %s: %d steps; %s" % [m.world.pc_entity().pos, route.size(), Walk.census(m.world)])
		"walk":
			var now := Time.get_ticks_usec()
			var f: Array = m.get("frame_ms") if m.get("frame_ms") != null else [0.0, 0.0, 0.0, 0.0, 0.0]   # (0.46 has no frame_ms: the frame alone)
			frames.append([(now - last) / 1000.0, f[0], f[1], f[2], f[3], f[4]])
			last = now
			var pc = m.world.pc_entity()
			if ri < route.size() and pc.pos == route[ri]:
				ri += 1
			var next: Vector2i = route[ri % route.size()]
			var d: Vector2i = next - pc.pos
			if absi(d.x) + absi(d.y) != 1:
				d = Vector2i(signi(d.x), 0) if d.x != 0 else Vector2i(0, signi(d.y))
			if d != m._pad_dir or not m._pad_held:
				m._on_pad(d)
			if Args.parse().has("debug") and frames.size() % 20 == 0:
				print("dbg f%d t=%d pos %s next %s d %s action %s held %s holding %s ms %s" % [frames.size(), m.world.time, pc.pos, next, d, pc.action, m._pad_held, m.holding, f])
			if frames.size() == 200 and shot != "":
				root.get_texture().get_image().save_png(shot)
				print("shot " + shot)
			if now - t0 >= int(seconds * 1e6):
				m._on_pad_released()
				_report()
				if Prof.on:
					Prof.report(40)
				return true
	return false


func _report() -> void:
	var names := ["frame", "process", "sim", "map", "hud", "save"]
	var k := frames.size()
	print("VIEW %d frames in %.1f s (%.1f fps); %s; walked to %s" % [k, seconds, k / seconds, Walk.census(m.world), m.world.pc_entity().pos])
	var st := FileAccess.open("/proc/self/status", FileAccess.READ)   # 0.52 (mapsize052): the process's memory, on Linux
	while st != null and not st.eof_reached():
		var line := st.get_line()
		if line.begins_with("VmRSS:") or line.begins_with("VmHWM:"):
			print("  " + line.replace("\t", " "))
	for c in names.size():
		var xs := []
		var tot := 0.0
		for f in frames.slice(10):
			xs.append(f[c])
			tot += f[c]
		xs.sort()
		var z := xs.size()
		print("  %-8s mean %6.2f  p95 %6.1f  p99 %6.1f  worst %6.1f ms" % [names[c], tot / z, xs[int(z * 0.95)], xs[int(z * 0.99)], xs[-1]])
