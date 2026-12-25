extends SceneTree
## 0.55 (E): the map as drawn at fixed spots, for comparing one build's pixels with another's
## (the terrain in chunks near the view and the structures near it, against the whole map's layer
## and every structure's sprite): at each spot, the player set down there, the camera on them,
## time stopped at noon, summer then winter, near and far zoom; the moving things (people,
## animals, the player, map_fx's glints and smoke) and the screen's panels hidden, so only the
## ground, the spent and path overlays and the buildings are in the picture.
##   xvfb-run -a -s "-screen 0 540x1200x24" godot --path game --resolution 540x1200
##       --script res://tools/shots055.gd -- --world-dir /abs/dir --no-new-world --no-title --shots /abs/out [--spots "x,y;x,y"]
## Then tools/compare_shots055.gd compares two such folders.

const Clock := preload("res://sim/core/clock.gd")

var m
var n := 0
var shots := ""
var stage := 0
var wait := 0
var spots: Array = []
var si := 0
var phase := 0   # 0 summer near, 1 summer far, 2 winter far, 3 winter near


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[args.find("--shots") + 1] if args.find("--shots") >= 0 else ""
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	var list := "45,123;200,122;77,71;304,113;64,96;96,128;160,160;5,5;380,315;250,250"
	if args.find("--spots") >= 0:
		list = args[args.find("--spots") + 1]
	for bit in list.split(";"):
		var xy := bit.split(",")
		spots.append(Vector2i(int(xy[0]), int(xy[1])))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _season(w, season_index: int) -> void:
	var defs = m.defs
	w.time = (season_index * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 12 * Clock.HOUR
	var s: String = Clock.season(w.time, defs.config.calendar)
	m._season_seen = s
	m._season_due = ""
	m.map_view._paths_sig = ""
	m.map_view.refresh()


func _hide() -> void:
	var v = m.map_view
	v._fx.visible = false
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
			_hide()
		return false
	var w = m.world
	if stage == 0:
		m._stop_time()
		_season(w, 1)
		stage = 1
		_go(w)
		return false
	var names := ["summer_near", "summer_far", "winter_far", "winter_near"]
	_shot("%03d_%d_%d_%s" % [si, spots[si].x, spots[si].y, names[phase]])
	si += 1
	if si >= spots.size():
		si = 0
		phase += 1
		if phase == 1 or phase == 3:
			m.map_view.cycle_zoom()
		if phase == 2:
			_season(w, 3)
		if phase >= 4:
			print("DONE %d shots" % (spots.size() * 4))
			quit(0)
			return false
	_go(w)
	return false


func _go(w) -> void:
	var pc = w.pc_entity()
	pc.action = null
	pc.pos = spots[si]
	m.map_view.centre()
	m.map_view.refresh()
	wait = 24
