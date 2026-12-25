extends SceneTree
## 0.46 speed: measures the live game on the player's post-skip export (63 people).
##   godot --headless --path game --script res://tools/bench_live046.gd -- [--sleep] [--play]
## --sleep: from the export, the day runs on to 22:00, then the player sleeps till rested
## (the Rest sheet's "Sleep"), timed, with the step's parts (Sim.PROF).
## --play: one game hour of live play a frame's ticks at a time (one tick a frame at the
## design rate), timed per frame.

const Defs := preload("res://sim/defs/defs.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Needs := preload("res://sim/systems/needs.gd")
const EXPORT := "user://playtest/ex046/foreverhome-2026-11-19-day6132.json"

var defs: Defs

const Codec := preload("res://sim/save/codec.gd")
const AT22 := "user://playtest/live046/day6131_2200.json"

func _world(path := EXPORT):
	var r := Store.read_world_file(path, defs)
	var w = r.world
	w._defs = defs
	return w


## The export run on to 22:00 that day, once (a reloaded world continues exactly).
func _world22():
	if not FileAccess.file_exists(AT22):
		var w = _world()
		var to: int = (22 * 3600 - w.time % 86400 + 86400) % 86400
		Commands.apply(w, defs, {"type": "advance", "seconds": to - to % Sim.TICK})
		Store.write_text(AT22, Codec.to_json(Codec.to_dict(w, defs, "0.46.0")))
	return _world(AT22)


func _initialize() -> void:
	defs = Defs.new()
	defs.load_dir("res://data")
	var args := OS.get_cmdline_user_args()
	var w = _world()
	var pc = w.pc_entity()
	print("time day %d sec %d  pc %s at %s" % [Clock.day(w.time), w.time % 86400, pc.name, pc.pos])
	_census(w)
	if args.has("--play"):
		_play(w)
	if args.has("--play-sliced"):
		_play_sliced(w)
	if args.has("--sleep"):
		_sleep(_world22())
	if args.has("--make-dir"):
		# --make-dir <dir> [--from22]: the export (or it at 22:00) as a world dir for the screen
		var i := args.find("--make-dir")
		var mw = _world22() if args.has("--from22") else _world()
		DirAccess.make_dir_recursive_absolute(args[i + 1])
		var err = Store.new(args[i + 1]).save(mw, defs, "0.46.0")
		print("world dir %s: %s" % [args[i + 1], err])
	if args.has("--dump"):
		# --dump <file> <hours> [--from22] [--slept]: the world after that many hours of play
		# a tick a frame (and, with --slept, a night's sleep after), as JSON, to compare builds.
		var i := args.find("--dump")
		var dw = _world22() if args.has("--from22") else _world()
		var t0 := Time.get_ticks_usec()
		for k in int(args[i + 2]) * 720:
			Commands.apply(dw, defs, {"type": "advance", "seconds": Sim.TICK})
		if args.has("--slept"):
			var dpc = dw.pc_entity()
			dpc.needs["rest"] = minf(float(dpc.needs["rest"]), 40.0)
			print("sleep: '%s'" % Commands.apply(dw, defs, {"type": "sleep"}))
		print("dump ran in %.1f s" % ((Time.get_ticks_usec() - t0) / 1e6))
		var d: Dictionary = Codec.to_dict(dw, defs, "x")
		d.erase("saved_at_utc")
		Store.write_text(args[i + 1], Codec.to_json(d, " "))
	quit(0)


func _census(w) -> void:
	var t1 := 0
	var t2 := 0
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive:
			if e.tier == 1: t1 += 1
			elif e.tier == 2: t2 += 1
	print("people tier1 %d tier2 %d, entities %d" % [t1, t2, w.entities.size()])


func _top(n: int) -> void:
	var parts: Array = Sim.PROF.keys()
	var agg := {}
	for k in parts:
		var key: String = String(k)
		if key.begins_with("ai "):
			var bits := key.split(" ")
			key = "ai " + bits[2] if bits.size() > 2 else key
		elif key.begins_with("tier2 "):
			key = "tier2"
		agg[key] = int(agg.get(key, 0)) + int(Sim.PROF[k])
	var ks: Array = agg.keys()
	ks.sort_custom(func(x, y): return int(agg[x]) > int(agg[y]))
	var tot := 0
	for k in ks:
		tot += int(agg[k])
	print("  parts total %.0f ms" % (tot / 1000.0))
	for k in ks.slice(0, n):
		print("  %-28s %8.1f ms" % [k, int(agg[k]) / 1000.0])


func _play(w) -> void:
	Sim.PROF.clear()
	Sim.profiling = not OS.get_cmdline_user_args().has("--noprof")
	var t0 := Time.get_ticks_usec()
	var worst := 0
	var slow := 0
	var frames := 0
	var minute_us := 0
	var other_us := 0
	var worst_other := 0
	for i in 720:
		var f0 := Time.get_ticks_usec()
		Commands.apply(w, defs, {"type": "advance", "seconds": Sim.TICK})
		var f := Time.get_ticks_usec() - f0
		worst = maxi(worst, f)
		if f > 16000: slow += 1
		frames += 1
		if w.time % 60 == 0:
			minute_us += f
		else:
			other_us += f
			worst_other = maxi(worst_other, f)
	var tot := Time.get_ticks_usec() - t0
	Sim.profiling = false
	print("PLAY one game hour, %d frames: %.0f ms, %.2f ms a frame, worst %.1f ms, %d over 16 ms" % [frames, tot / 1000.0, tot / 1000.0 / frames, worst / 1000.0, slow])
	print("  minute frames %.2f ms each; other frames %.2f ms each (worst %.1f)" % [minute_us / 60000.0, other_us / 660000.0, worst_other / 1000.0])
	_top(14)
	_census(w)


## As the screen runs it since 0.46: a tick a frame owed, run in slices of 12 ms (a step's
## turns can go on into the next frame); the frame's simulation time, and how far behind.
func _play_sliced(w) -> void:
	var run_to: int = w.time
	var st = null
	var worst := 0
	var tot := 0
	var frames := 0
	var behind := 0
	for f in 720:
		var f0 := Time.get_ticks_usec()
		run_to += Sim.TICK
		while true:
			if st != null:
				if not Sim.step_some(w, defs, st, maxi(0, 12000 - (Time.get_ticks_usec() - f0))):
					break
				st = null
			if w.time >= run_to or Time.get_ticks_usec() - f0 >= 12000:
				break
			Sim.skip_idle(w, run_to)
			st = Sim.step_begin(w, defs)
		var us := Time.get_ticks_usec() - f0
		worst = maxi(worst, us)
		tot += us
		frames += 1
		behind = maxi(behind, run_to - w.time)
	print("PLAY SLICED %d frames: %.2f ms a frame, worst %.1f ms, at most %d game s behind" % [frames, tot / 1000.0 / frames, worst / 1000.0, behind])


func _sleep(w) -> void:
	var pc = w.pc_entity()
	print("at day %d sec %d" % [Clock.day(w.time), w.time % 86400])
	_census(w)
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).change.driver == "awake":
			pc.needs[id] = minf(float(pc.needs[id]), 40.0)
	Sim.PROF.clear()
	Sim.profiling = not OS.get_cmdline_user_args().has("--noprof")
	var before: int = w.time
	var t0 := Time.get_ticks_usec()
	Needs.profiling = Sim.profiling
	var err: String = Commands.apply(w, defs, {"type": "sleep"})
	var tot := Time.get_ticks_usec() - t0
	Sim.profiling = false
	Needs.profiling = false
	for k in Needs.PROF:
		print("  need %-20s %8.1f ms" % [k, int(Needs.PROF[k]) / 1000.0])
	var hours: float = float(w.time - before) / 3600.0
	print("SLEEP %s: %.2f game hours in %.2f s: %.2f s a game hour" % [err, hours, tot / 1e6, tot / 1e6 / maxf(hours, 0.01)])
	_top(34)
	_census(w)
