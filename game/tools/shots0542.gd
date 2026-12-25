extends SceneTree
## 0.54.2: screenshots of an ore outcrop (playtest: "wandering around the map I haven't obviously
## seen any iron"): the patch north-east of Brackenford, summer and winter, near and far zoom,
## and a run of frames for the glints (view/map_fx.gd). A look, not a check: run it with a display
##   xvfb-run -a -s "-screen 0 540x1200x24" godot --path game --resolution 540x1200
##       --script res://tools/shots0542.gd -- --world-dir /abs/dir --no-new-world --no-title --shots /abs/out

const Clock := preload("res://sim/core/clock.gd")

const ORE_AT := Vector2i(226, 82)   # on the grass just south of the patch at (222..231, 72..80)

var m
var n := 0
var shots := ""
var stage := 0
var wait := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[args.find("--shots") + 1] if args.find("--shots") >= 0 else ""
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
	print("shot " + shots.path_join(name + ".png"))


func _season(w, season_index: int) -> void:
	var defs = m.defs
	w.time = (season_index * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 11 * Clock.HOUR
	var s: String = Clock.season(w.time, defs.config.calendar)
	m._season_seen = s
	m._season_due = ""
	m.map_view._paths_sig = ""
	m.map_view.refresh()


func _process(_d: float) -> bool:
	n += 1
	if n > 6000:
		print("FAIL timed out at stage %d" % stage)
		quit(1)
		return false
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 4:
		return false
	if wait > 0:
		wait -= 1
		return false
	var w = m.world
	match stage:
		0:
			m._stop_time()
			w.pc_entity().pos = ORE_AT
			_season(w, 1)
			wait = 30
		1:
			_shot("ore_summer")
			wait = 7
		2, 3, 4, 5, 6, 7:   # frames a few apart, for the glints
			_shot("ore_glint_%d" % (stage - 1))
			wait = 7
		8:
			m.map_view.cycle_zoom()
			m.map_view.refresh()
			wait = 20
		9:
			_shot("ore_far_summer")
			_season(w, 3)
			wait = 30
		10:
			_shot("ore_far_winter")
			m.map_view.cycle_zoom()
			m.map_view.refresh()
			wait = 20
		11:
			_shot("ore_winter")
			print("DONE")
			quit(0)
			return false
	stage += 1
	return false
