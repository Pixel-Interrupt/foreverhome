extends SceneTree
## 0.79 (perf079): a still of the screen for comparing two builds pixel by pixel. main.tscn on a
## world dir with time standing still; the map's effects held at one moment of their own clock
## (MapFx `_t`, `_lt`: rain, smoke, glints, glows), so two builds that draw alike give the same
## picture. Several stills, each at its own moment (--at 3.0,17.5,...), saved as FILE_N.png.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 \
##       --script res://tools/shot079.gd -- --world-dir DIR --no-title --shot FILE [--at 3.0,17.5]

const Args := preload("res://tools/args.gd")

var m
var n := 0
var ats: Array = []
var k := 0
var wait := 0
var shot := ""


func _initialize() -> void:
	var args := Args.parse()
	shot = String(args.get("shot", "/tmp/shot079"))
	for a in String(args.get("at", "3.0,17.5,41.25")).split(","):
		ats.append(float(a))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m.hud == null or m._booting or n < 120:
		return false
	var fx = m.map_view._fx
	fx.set_process(false)
	if k == 0 and wait == 0:
		# (what follows the wall clock is held too: the screen's own frame (fires' breathing, floaters
		# rising) stops, the lights go out, the words floating over heads are hidden)
		m.set_process(false)
		m.map_view.set_process(false)
		for node in m.map_view.find_children("*", "Light2D", true, false):
			node.enabled = false
		for node in m.map_view.find_children("*", "Label", true, false):
			node.visible = false
	if wait == 0:
		fx._t = float(ats[k])
		fx._lt = float(ats[k]) * 0.5
		fx.queue_redraw()
		for c in ["_haze", "_over", "_glow", "_fires"]:
			if fx.get(c) != null:
				fx.get(c).queue_redraw()
	wait += 1
	if wait < 4:
		return false
	var path := "%s_%d.png" % [shot, k]
	root.get_texture().get_image().save_png(path)
	print("shot " + path)
	wait = 0
	k += 1
	return k >= ats.size()
