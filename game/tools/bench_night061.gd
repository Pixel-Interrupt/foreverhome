extends SceneTree
## 0.61 (the small hours): what the night costs the screen to draw. main.tscn on a world dir,
## time standing still, the frame's interval timed in turns: by day (the clock set to noon),
## at night as the world has it, and at night with parts of the night's picture taken away
## (the fires' lights, the carried light, the shade), so what each costs shows.
##   godot --headless --path game --script res://tools/bench_home057.gd -- --world FILE --make-dir DIR   (once)
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 \
##       --script res://tools/bench_night061.gd -- --world-dir COPY --no-title [--frames 60] [--rounds 2] [--at HH]
##       [--cases day,night,...] [--shot PREFIX]
## Cases: day, night, no_fire_lights, no_lights, no_shade, one_light, terrain_unlit, overlays_unlit,
## fx_unlit, spent_unlit, paths_unlit, built_unlit, people_unlit; any with "fair" (the sky cleared),
## "quadN" (the terrain drawn in N-tile quadrants), "z1" (zoomed out), "cull" (lights out of sight
## hidden), "small" (a dwelling's light 1.3 wide, not 3.4). --shot: each case's last frame of the first round saved as PREFIX_case.png.
## Under xvfb the drawing is Mesa's llvmpipe (on the CPU), so a light's cost shows in the
## frame's interval as the phone's GPU pays it. The clock is moved for the picture only
## (nothing is stepped); the run doesn't save. Tools only.

const Args := preload("res://tools/args.gd")

var m
var n := 0
var phase := "boot"
var frames := 60
var rounds := 2
var cases: Array = []
var ci := 0
var round_i := 0
var k := 0
var last := 0
var night_time := 0
var res := {}   # case -> [intervals]
var procs := {}
var sky0 := ""
var settle := {}   # case -> the worst frame of those just after changing to it


func _initialize() -> void:
	var a := Args.parse()
	frames = int(a.get("frames", "60"))
	rounds = int(a.get("rounds", "2"))
	cases = String(a.get("cases", "day,night,no_fire_lights,no_lights,no_shade")).split(",")
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _set_case(c: String) -> void:
	var w = m.world
	var day_start: int = (night_time / 86400) * 86400
	w.time = day_start + 12 * 3600 if c.begins_with("day") else night_time
	var zi := 1 if c.contains("z1") else 0
	if m.map_view.zoom_index != zi:
		m.map_view.zoom_index = zi
		m.map_view._camera.zoom = Vector2.ONE * m.map_view.ZOOMS[zi]
	_apply(c)


## Each frame (draw_built makes the lights afresh): a light hidden draws nothing.
func _apply(c: String) -> void:
	for pair in m.map_view._lights:
		pair[1].visible = not (c in ["no_fire_lights", "no_lights"])
	m.map_view._pc_light.visible = c != "no_lights"
	m.map_view._shade.visible = c != "no_shade"
	for pair in m.map_view._lights:   # "small": 0.61's softer hearth light (polish061: a dwelling's 3.4 -> 1.3), for the picture
		if is_equal_approx(pair[1].texture_scale, 3.4) or pair[1].has_meta("was"):
			pair[1].set_meta("was", 3.4)
			pair[1].texture_scale = 1.3 if c.contains("small") else 3.4
	if c.begins_with("one_light"):
		for i in m.map_view._lights.size():
			m.map_view._lights[i][1].visible = i == 0
	var q := -1   # (the screen's own unless a case says)
	if c.contains("quad"):
		var digits := ""
		for ch in c.substr(c.find("quad") + 4):
			if not ch.is_valid_int():
				break
			digits += ch
		q = int(digits)
	m.map_view.quadrant_held = maxi(q, 0)
	for k in m.map_view._chunks:
		var lay: TileMapLayer = m.map_view._chunks[k]
		lay.light_mask = 0 if c == "terrain_unlit" else 1
	for node in [m.map_view._fx, m.map_view._spent, m.map_view._paths]:
		node.light_mask = 0 if c == "overlays_unlit" else 1
	m.map_view._fx.light_mask = 0 if c in ["overlays_unlit", "fx_unlit"] else 1
	if m.map_view._fx.get("_haze") != null:   # (0.61: the weather's veil, unlit; "haze_lit" lights it as before)
		m.map_view._fx._haze.light_mask = 1 if c.contains("haze_lit") else 0
	m.map_view._spent.light_mask = 0 if c in ["overlays_unlit", "spent_unlit"] else 1
	m.map_view._paths.light_mask = 0 if c in ["overlays_unlit", "paths_unlit"] else 1
	m.world.weather["sky"] = "fair" if c.contains("fair") else sky0
	if c.contains("cull"):
		var vis: Rect2 = m.map_view.get_viewport().get_canvas_transform().affine_inverse() * Rect2(Vector2.ZERO, m.map_view.get_viewport_rect().size)
		var shown := 0
		for pair in m.map_view._lights:
			var l: PointLight2D = pair[1]
			var half: float = 48.0 * l.texture_scale
			var r := Rect2(l.global_position - Vector2(half, half), Vector2(half, half) * 2.0)
			l.visible = r.intersects(vis)
			shown += 1 if l.visible else 0
		if k == 0:
			print("cull: %d of %d lights touch %s" % [shown, m.map_view._lights.size(), vis])
	m.map_view._people_root.light_mask = 1
	for spr in m.map_view._people_root.get_children():
		spr.light_mask = 0 if c == "people_unlit" else 1
	for spr in m.map_view._built.get_children():
		if spr is CanvasItem and not (spr is PointLight2D):
			spr.light_mask = 0 if c == "built_unlit" else 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m.hud == null or m._booting:
		return false
	var now := Time.get_ticks_usec()
	match phase:
		"boot":
			if n > 20:
				night_time = m.world.time
				sky0 = String(m.world.weather.get("sky", "fair"))
				if Args.parse().has("at"):
					night_time = (night_time / 86400) * 86400 + int(Args.parse().at) * 3600
				var pc = m.world.pc_entity()
				print("day %d %02d:%02d, %s at %s; lights drawn %d" % [night_time / 86400, night_time % 86400 / 3600, night_time % 3600 / 60, pc.name, pc.pos, m.map_view._lights.size()])
				m._warming = false
				phase = "run"
				_set_case(cases[0])
				k = -10
				last = now
		"run":
			var c: String = cases[ci]
			_apply(c)
			if k < 0:   # the frames just after the case changed (a dusk's or dawn's own work among them)
				settle[c] = maxf(float(settle.get(c, 0.0)), (now - last) / 1000.0)
			if k >= 0:
				res[c] = res.get(c, []) + [(now - last) / 1000.0]
				var f: Array = m.get("frame_ms")
				procs[c] = procs.get(c, []) + [f[0]]
			k += 1
			last = now
			if k >= frames:
				if Args.parse().has("shot") and round_i == 0:   # the case's last frame as a picture
					var img: Image = root.get_viewport().get_texture().get_image()
					img.save_png("%s_%s.png" % [Args.parse().shot, c])
				ci += 1
				if ci >= cases.size():
					ci = 0
					round_i += 1
					if round_i >= rounds:
						_report()
						return true
				_set_case(cases[ci])
				k = -10   # a few frames to settle after the change
	return false


func _report() -> void:
	for c in cases:
		var xs: Array = res[c]
		xs.sort()
		var ps: Array = procs[c]
		ps.sort()
		var tot := 0.0
		for x in xs:
			tot += x
		print("NIGHT %-16s frame mean %6.1f  median %6.1f  p90 %6.1f ms   process median %5.1f   (%d frames; worst on changing to it %.1f)" % [c, tot / xs.size(), xs[xs.size() / 2], xs[int(xs.size() * 0.9)], ps[ps.size() / 2], xs.size(), float(settle.get(c, 0.0))])
