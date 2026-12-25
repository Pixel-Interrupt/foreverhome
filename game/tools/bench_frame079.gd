extends SceneTree
## 0.79 (perf079): what a whole frame of the screen costs this thread's processor with time standing
## still: the map's refresh, the HUD, the effects' drawing and the draw calls handed to the
## renderer, all of it, on the wall clock's unsteady machine measured by processor time.
## main.tscn on a world dir; after the boot and the warm-up, --frames frames are counted, in
## --rounds rounds (the median round is the figure).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 \
##       --script res://tools/bench_frame079.gd -- --world-dir DIR --no-title [--frames 300 --rounds 5]

const Args := preload("res://tools/args.gd")

var m
var n := 0
var frames := 300
var rounds := 5
var counted := 0
var c0 := 0
var w0 := 0
var results: Array = []


static func cpu_ns() -> int:
	var f := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	return int(f.get_line().split(" ")[0]) if f != null else 0


func _initialize() -> void:
	var args := Args.parse()
	frames = int(args.get("frames", "300"))
	rounds = int(args.get("rounds", "5"))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m.hud == null or m._booting:
		return false
	if m._warming and n < 1500 or n < 240:
		return false
	if counted == 0:
		c0 = cpu_ns()
		w0 = Time.get_ticks_usec()
	counted += 1
	if counted <= frames:
		return false
	var cpu := (cpu_ns() - c0) / 1000.0 / frames
	var wall := (Time.get_ticks_usec() - w0) / 1000.0 / frames
	results.append(cpu)
	print("FRAME round %d: %.1f us cpu a frame (wall %.1f ms)" % [results.size(), cpu, wall])
	counted = 0
	if results.size() < rounds:
		return false
	var s := results.duplicate()
	s.sort()
	print("FRAME median %.1f us cpu a frame, least %.1f" % [s[s.size() / 2], s[0]])
	return true
