extends SceneTree
## The brochure site's screenshots: main.tscn on a world folder (site_world.gd), lights and all,
## a still taken once it has settled.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 \
##       --script res://tools/site_shot.gd -- --world-dir DIR --no-title --shot FILE.png [--frames 240]

const Args := preload("res://tools/args.gd")

var m
var n := 0
var frames := 240
var shot := ""


func _initialize() -> void:
	var a := Args.parse()
	shot = String(a.get("shot", "/tmp/site_shot.png"))
	frames = int(a.get("frames", "240"))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m.hud == null or m._booting or n < frames:
		return false
	root.get_texture().get_image().save_png(shot)
	print("shot " + shot)
	return true
