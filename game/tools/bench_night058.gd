extends SceneTree
## 0.58 (the 0.57 perf pass's "left to do"): the small hours on a world file, minute by minute.
##   godot --headless --path game --script res://tools/bench_night058.gd -- --world FILE --save-at OUT.json [--at HH:MM]
## runs the world (untimed) to just before HH:MM (default 00:59:55) of its next night and saves it;
##   godot ... -- --world OUT.json [--sleep] [--from HH:MM:SS] --minutes N [--deep] [--runs R] [--out FILE]
## times each of the next N game minutes' steps (Sim.step: each step timed, the night's parts by
## `Sim.PROF`, `--deep` the insides by `Prof`), R times from a fresh load (the median step and
## each run's), and `--out` the saved form after the last run (keys sorted) for a byte compare.
## `--think` instead times every villager's think in the bubble over the N minutes (AI.last_think).
## Every script is loaded first as the game's boot does (`Lazy.warm`; `--cold` doesn't: 0.57's
## bench_home057 didn't, so its first night paid compiling sight.gd and others inside the 01:00 step).
## Tools only: nothing in sim/ or view/ is changed by it.

const Defs := preload("res://sim/defs/defs.gd")
const Sim := preload("res://sim/sim.gd")
const Args := preload("res://tools/args.gd")
const AI := preload("res://sim/systems/ai.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Prof := preload("res://sim/core/prof.gd")
const Commands := preload("res://sim/core/commands.gd")
const Lazy := preload("res://sim/core/lazy.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	if not args.has("cold"):
		print("warm: %d scripts loaded first, as the game's boot does (Lazy.warm)" % Lazy.warm())
	var path := String(args.get("world", ""))
	if args.has("save-at"):
		var w = _load(path)
		if w == null:
			quit(1)
			return
		var hm := String(args.get("at", "00:59:55")).split(":")
		var into: int = int(hm[0]) * 3600 + int(hm[1]) * 60 + (int(hm[2]) if hm.size() > 2 else 0)
		var to: int = (w.time / Clock.DAY) * Clock.DAY + into
		if to <= w.time:
			to += Clock.DAY
		var t0 := Time.get_ticks_msec()
		while w.time < to:
			Sim.step(w, defs)
		var d: Dictionary = Codec.to_dict(w, defs, "x")
		var f := FileAccess.open(String(args["save-at"]), FileAccess.WRITE)
		f.store_string(Codec.to_json(d))
		f.close()
		print("saved %s at day %d %s (%.1f s)" % [args["save-at"], Clock.day(w.time), _hms(w.time), (Time.get_ticks_msec() - t0) / 1000.0])
		quit(0)
		return
	var minutes := int(args.get("minutes", "3"))
	var runs := int(args.get("runs", "1"))
	var per_step := {}   # "HH:MM:SS" -> [usec per run]
	var last = null
	for r in runs:
		var w = _load(path)
		if w == null:
			quit(1)
			return
		while AI.prewarm(w, defs):
			pass
		if args.has("sleep"):   # the player asleep from the start (everyone else then in tier 2, as on a night's rest)
			print("sleep: '%s'" % Commands.apply(w, defs, {"type": "sleep", "begin": true}))
		if args.has("from"):   # untimed to this time of day first (the session's caches warm, as on the phone)
			var fm := String(args["from"]).split(":")
			var into: int = int(fm[0]) * 3600 + int(fm[1]) * 60 + (int(fm[2]) if fm.size() > 2 else 0)
			var to: int = (w.time / Clock.DAY) * Clock.DAY + into
			if to < w.time:
				to += Clock.DAY
			while w.time < to:
				Sim.step(w, defs)
		Sim.PROF.clear()
		Sim.profiling = true
		Prof.on = args.has("deep")
		Prof.acc.clear()
		Prof.calls.clear()
		var end: int = w.time + minutes * 60
		var thinks := {}
		while w.time < end:
			var before: Dictionary = Sim.PROF.duplicate()
			var t := Time.get_ticks_usec()
			AI.last_think = AI.NO_THINK
			Sim.step(w, defs)
			var us := Time.get_ticks_usec() - t
			var k := _hms(w.time)
			if not per_step.has(k):
				per_step[k] = []
			per_step[k].append(us)
			if us > 15000 and r == runs - 1:
				var parts := []
				for key in Sim.PROF:
					var dt: int = int(Sim.PROF[key]) - int(before.get(key, 0))
					if dt > 2000:
						parts.append([dt, key])
				parts.sort()
				parts.reverse()
				print("STEP %s %.1f ms: %s" % [k, us / 1000.0, ", ".join(parts.slice(0, 8).map(func(pp): return "%s %.1f" % [pp[1], pp[0] / 1000.0]))])
		Sim.profiling = false
		if args.has("deep") and r == runs - 1:
			Prof.report(40)
		last = w
	var ks: Array = per_step.keys()
	ks.sort()
	var worst := 0
	var tot := 0
	for k in ks:
		var l: Array = per_step[k].duplicate()
		l.sort()
		var med: int = l[l.size() / 2]
		tot += med
		worst = maxi(worst, med)
		if med > 8000:
			print("MED %s %.1f ms (runs: %s)" % [k, med / 1000.0, ", ".join(per_step[k].map(func(x): return "%.1f" % (x / 1000.0)))])
	print("NIGHT %d steps over %d game minutes: median step summed %.0f ms, worst step (median of runs) %.1f ms" % [ks.size(), minutes, tot / 1000.0, worst / 1000.0])
	if args.has("out") and last != null:
		var d: Dictionary = Codec.to_dict(last, defs, "x")
		d.erase("saved_at_utc")
		var text := JSON.stringify(JSON.parse_string(Codec.to_json(d)), "", true)
		var f := FileAccess.open(String(args.out), FileAccess.WRITE)
		f.store_string(text)
		f.close()
		print("saved %s (sha256 %s)" % [args.out, text.sha256_text()])
	quit(0)


func _load(path: String):
	var r: Dictionary = Store.read_world_file(path, defs)
	if r.world == null:
		print("no world: %s" % r.error)
		return null
	r.world._defs = defs
	return r.world


static func _hms(t: int) -> String:
	return "%02d:%02d:%02d" % [t % 86400 / 3600, t % 3600 / 60, t % 60]
