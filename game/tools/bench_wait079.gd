extends SceneTree
## 0.79 (perf079): time running with the player standing in the village, as the phone's `wait1`
## log had it (the Wait toggle on, nobody's job: the village's own life is the cost). Loads a world
## file with the player where the save has them, then steps the world tick by tick (`Sim.step`,
## each tick whole) for --hours game hours, timing each tick on this thread's processor and, with
## --prof, the step's parts (`Sim.PROF`) per real second at the design's 60 ticks a second.
## --digest prints the sha256 of the saved form after the run (the speed work is exact: base and
## branch must match).
##   godot --headless --path game --script res://tools/bench_wait079.gd -- --world FILE [--hours 2] [--warm 0.25] [--prof] [--digest]

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Args := preload("res://tools/args.gd")
const AI := preload("res://sim/systems/ai.gd")
const Sim := preload("res://sim/sim.gd")


static func cpu_ns() -> int:
	var f := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	if f == null:
		return 0
	return int(f.get_line().split(" ")[0])


func _initialize() -> void:
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var w = Walk.world(defs, String(args.get("world", "playtest")), 5, true)
	if w == null:
		print("no world")
		quit(1)
		return
	Lazy.warm()
	while AI.prewarm(w, defs):
		pass
	var warm := int(float(args.get("warm", "0.25")) * 3600.0 / Sim.TICK)
	for i in warm:
		Sim.step(w, defs)
	var ticks := int(float(args.get("hours", "2")) * 3600.0 / Sim.TICK)
	Sim.profiling = args.has("prof")
	Sim.PROF.clear()
	Sim.NAMED.clear()
	var Prof = preload("res://sim/core/prof.gd")
	Prof.on = args.has("deep")   # (--deep: the profiler's inner laps too, Prof.report)
	Prof.acc.clear()
	Prof.calls.clear()
	var per := PackedInt64Array()
	per.resize(ticks)
	var minute_cpu := 0
	var minutes := 0
	var cpu0 := cpu_ns()
	for i in ticks:
		var c0 := cpu_ns()
		var on_minute: bool = (w.time + Sim.TICK) % 60 == 0
		Sim.step(w, defs)
		var dc := cpu_ns() - c0
		per[i] = dc
		if on_minute:
			minute_cpu += dc
			minutes += 1
	var cpu := cpu_ns() - cpu0
	var s := per.duplicate()
	s.sort()
	var secs := ticks / 60.0   # real seconds at the design's rate
	print("WAIT %d ticks (%.1f real s at 60 a second): CPU %.2f ms a tick mean, %.1f ms a real second; p50 %.2f p95 %.2f p99 %.2f worst %.1f ms; minute ticks %.2f ms mean" % [
			ticks, secs, cpu / 1e6 / ticks, cpu / 1e6 / secs, s[ticks / 2] / 1e6, s[int(ticks * 0.95)] / 1e6, s[int(ticks * 0.99)] / 1e6, s[ticks - 1] / 1e6,
			minute_cpu / 1e6 / maxi(1, minutes)])
	if Sim.profiling:
		var keys: Array = Sim.PROF.keys()
		var tot := {}
		for k in keys:
			var name := String(k)
			if name.begins_with("think "):
				name = "think"
			elif name.begins_with("tier2 "):
				name = "tier2"
			tot[name] = int(tot.get(name, 0)) + int(Sim.PROF[k])
		var names: Array = tot.keys()
		names.sort_custom(func(a, b): return int(tot[a]) > int(tot[b]))
		for k in names.slice(0, 24):
			print("  %-22s %7.2f ms a real second" % [k, int(tot[k]) / 1000.0 / secs])
	if Sim.profiling:   # (the long turns, by who and what)
		var nk: Array = Sim.NAMED.keys()
		nk.sort_custom(func(a, b): return int(Sim.NAMED[a]) > int(Sim.NAMED[b]))
		for k in nk.slice(0, 15):
			print("  NAMED %-50s %7.1f ms" % [k, int(Sim.NAMED[k]) / 1000.0])
	if Prof.on:
		Prof.report(30)
	if args.has("digest"):
		print("DIGEST " + Walk.digest(w, defs))
	quit(0)
