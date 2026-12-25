extends SceneTree
## 0.61 (the small hours): the map at night as drawn, for comparing one build's pixels with
## another's (tools/compare_shots055.gd): at each spot the player set down there, the camera on
## them, time stopped at the night's hour, near and far zoom; the fires' flicker held still (each
## light's energy set as at its beat's zero, just before the drawing) and the moving things
## (people, animals, the player, map_fx) and the screen's panels hidden, so the ground, the
## overlays, the buildings and the lights are what is in the picture.
##   xvfb-run -a -s "-screen 0 540x1200x24" godot --path game --rendering-driver opengl3 --resolution 540x1200
##       --script res://tools/shots061.gd -- --world-dir /abs/dir --no-title --shots /abs/out [--spots "x,y;x,y"] [--at HH]
## --veil: instead, at the first spot, the weather's veil drawn lit by the fires and then unlit
## (map_fx frozen between the two), saved as veil_lit.png and veil_unlit.png: what 0.61's unlit
## veil changes.

const Clock := preload("res://sim/core/clock.gd")
const Args := preload("res://tools/args.gd")

var m
var n := 0
var shots := ""
var wait := 0
var spots: Array = []
var si := 0
var phase := 0   # 0 near, 1 far
var stage := 0
var at := 2


func _initialize() -> void:
	var a := Args.parse()
	shots = String(a.get("shots", ""))
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	at = int(a.get("at", "2"))
	var list := String(a.get("spots", "59,128;51,121;46,126;55,132;64,96;200,122"))
	for bit in list.split(";"):
		var xy := bit.split(",")
		spots.append(Vector2i(int(xy[0]), int(xy[1])))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)
	RenderingServer.frame_pre_draw.connect(_hold_flicker)


## Each lit fire's light as at the zero of its beat (no flicker), the carried one likewise.
func _hold_flicker() -> void:
	if m == null or m.map_view == null or m.world == null or stage == 0:
		return
	var v = m.map_view
	var day: float = Clock.daylight(m.world.time, m.defs.config.calendar)
	for i in v._lights.size():
		var l: PointLight2D = v._lights[i][1]
		if l.enabled:
			l.energy = v.FIRE_ENERGY * (1.0 - day) / float(v._shares[i])
	v._pc_light.energy = v.CARRIED_ENERGY * (1.0 - day)


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _hide(fx: bool) -> void:
	var v = m.map_view
	v._fx.visible = fx
	v._people_root.visible = false
	v._pc.visible = false
	v._route.visible = false
	v._goal.visible = false
	for c in m.find_children("*", "CanvasLayer", true, false):
		c.visible = false


func _process(_d: float) -> bool:
	n += 1
	if n > 20000:
		print("FAIL timed out")
		quit(1)
		return false
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 4:
		return false
	if wait > 0:
		wait -= 1
		if wait == 0 and stage > 0:
			_hide(Args.parse().has("veil"))
		return false
	var w = m.world
	if stage == 0:
		m._stop_time()
		w.time = (w.time / Clock.DAY) * Clock.DAY + at * Clock.HOUR
		stage = 1
		_go(w)
		return false
	if Args.parse().has("veil"):
		return _veil(w)
	var names := ["near", "far"]
	_shot("%03d_%d_%d_%s" % [si, spots[si].x, spots[si].y, names[phase]])
	si += 1
	if si >= spots.size():
		si = 0
		phase += 1
		m.map_view.cycle_zoom()
		if phase >= 2:
			print("DONE %d shots" % (spots.size() * 2))
			quit(0)
			return false
	_go(w)
	return false


func _veil(w) -> bool:
	var fx = m.map_view._fx
	if stage == 1:
		w.weather["sky"] = "rain"
		stage = 2
		wait = 6
		return false
	if stage == 2:   # what was drawn is kept as it is: only the veil's lighting differs between the two
		fx.process_mode = Node.PROCESS_MODE_DISABLED
		if fx.get("_haze") == null:
			print("FAIL no veil of its own in this build")
			quit(1)
			return false
		fx._haze.light_mask = 1
		stage = 3
		wait = 3
		return false
	if stage == 3:
		_shot("veil_lit")
		fx._haze.light_mask = 0
		stage = 4
		wait = 3
		return false
	_shot("veil_unlit")
	print("DONE veil")
	quit(0)
	return false


func _go(w) -> void:
	var pc = w.pc_entity()
	pc.action = null
	pc.pos = spots[si]
	m.map_view.centre()
	m.map_view.refresh()
	wait = 24
