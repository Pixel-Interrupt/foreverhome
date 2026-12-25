extends SceneTree
## 0.47 speed (playtest: "walking around the map with this many villagers isn't as crisp as it was
## with 4 villagers"): a repeatable walking benchmark, headless. The player walks a fixed route
## with the d-pad's `walk_dir` steps, a tick a frame (the design's rate: 60 ticks a real second),
## as the screen issues them; each tick is timed.
##   godot --headless --path game --script res://tools/bench_snap047.gd -- \
##       [--world playtest|fresh|<file>] [--seed 5] [--route loop|brackenford|home|here] [--hours 3] [--prof] [--digest]
##       [--stay] (a world file's player left where they stand: with --route here) [--fed] (needs met first)
##       [--frames [--slice 8000] [--slice-behind 12000] [--nodefer]] (the screen's frames, sliced: Walk.walk_frames)
##       [--split] (0.72.1: each step a part at a time, Walk.walk's split: its digest is the unsplit walk's)
## playtest: his day-6132 export (63 alive), Garrick set down at the homestead (45,123); fresh: a
## new world founded on --seed, the player at the spawn. Prints the per-tick spread (mean,
## p95/p99, worst), the minute ticks' mean, the simulation's share of real time at the design
## rate, and with --prof the step's costliest parts (Sim.PROF). --digest prints the sha256 of the
## world's saved form after the run (what check_snap047 compares).
## The view's own benchmark is tools/bench_view047.gd (--make-dir DIR writes its world dir).

const Defs := preload("res://sim/defs/defs.gd")
const Sim := preload("res://sim/sim.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Args := preload("res://tools/args.gd")
const AI := preload("res://sim/systems/ai.gd")
const Prof := preload("res://sim/core/prof.gd")
const Needs := preload("res://sim/systems/needs.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var which := String(args.get("world", "playtest"))
	var w = Walk.world(defs, which, int(args.get("seed", "5")), args.has("stay"))
	if w == null:
		print("no world (the export is missing?)")
		quit(1)
		return
	if args.has("save"):   # what an autosave costs the main thread: the snapshot (Codec.to_dict, shared log)
		var Codec = load("res://sim/save/codec.gd")
		for k in 3:
			var st := Time.get_ticks_usec()
			var snap: Dictionary = Codec.to_dict(w, defs, "x", true)
			print("SAVE snapshot %.1f ms (%d entities, %d events)" % [(Time.get_ticks_usec() - st) / 1000.0, snap.entities.size(), w.events.size()])
	if args.has("make-dir"):   # a world dir for the screen's benchmark (tools/bench_view047.gd)
		var Store = load("res://sim/save/store.gd")
		DirAccess.make_dir_recursive_absolute(String(args["make-dir"]))
		print("world dir %s: %s" % [args["make-dir"], Store.new(String(args["make-dir"])).save(w, defs, "0.46.0")])
		quit(0)
		return
	if args.has("fed"):   # 0.72.1: the player's needs met, so a long walk stays a walk (no collapse)
		for k in w.pc_entity().needs.keys():
			w.pc_entity().needs[k] = 100.0
	var route: Array = Walk.route(w, String(args.get("route", "loop")))
	var hours := float(args.get("hours", "3"))
	print("world %s: %s, route %s (%d steps)" % [which, Walk.census(w), args.get("route", "loop"), route.size()])
	# the screen does the simulation's map groundwork in idle frames before a walk (AI.prewarm)
	var wt := Time.get_ticks_usec()
	Lazy.warm()   # 0.74: and loads the scripts first at its boot (view/main.gd), so a first use isn't timed as a slow frame
	while AI.prewarm(w, defs):
		pass
	print("prewarm %.0f ms" % ((Time.get_ticks_usec() - wt) / 1000.0))
	# --warm H: walk H game hours untimed first (scripts loaded, caches filled: a session under way)
	var warm := float(args.get("warm", "0"))
	if warm > 0.0:
		wt = Time.get_ticks_usec()
		var wr: Dictionary = Walk.walk(w, defs, route, int(warm * 720))
		route = route.slice(wr.at) + route.slice(0, wr.at)
		print("warmed %.1f game hours in %.1f s" % [warm, (Time.get_ticks_usec() - wt) / 1e6])
	Sim.PROF.clear()
	Sim.profiling = args.has("prof")
	var Tier3 = load("res://sim/systems/tier3.gd")   # 0.49: each far village's day and coming back, timed
	Tier3.PROF.clear()
	Tier3.profiling = true
	Prof.on = args.has("deep")
	Needs.profiling = args.has("needs")
	Needs.PROF.clear()
	if args.has("frames"):   # 0.72.1: the screen's frames, sliced as main.gd slices them (see Walk.walk_frames)
		var slice := int(args.get("slice", "8000"))
		Sim.profiling = args.has("prof")
		var fr: Dictionary = Walk.walk_frames(w, defs, route, int(hours * 720), slice, int(args.get("slice-behind", "12000")), not args.has("nodefer"))
		Sim.profiling = false
		var fs: Array = fr.frames
		var fsorted := fs.duplicate()
		fsorted.sort()
		var ftot := 0
		var over := {4: 0, 8: 0, 12: 0, 16: 0, 33: 0}
		for t in fs:
			ftot += int(t)
			for k in over:
				if int(t) > k * 1000:
					over[k] += 1
		var fn := fs.size()
		print("FRAMES %d (slice %.0f ms%s): sim mean %.2f ms, p50 %.2f, p95 %.2f, p99 %.2f, worst %.1f; over 4 ms %d, 8 ms %d, 12 ms %d, 16 ms %d, 33 ms %d; %d ticks behind at the end" % [
				fn, slice / 1000.0, ", no deferring" if args.has("nodefer") else "", ftot / 1000.0 / fn, fsorted[fn / 2] / 1000.0, fsorted[int(fn * 0.95)] / 1000.0,
				fsorted[int(fn * 0.99)] / 1000.0, fsorted[-1] / 1000.0, over[4], over[8], over[12], over[16], over[33], fr.behind])
		print("walked %d steps, now at %s, %s" % [fr.steps, w.pc_entity().pos, Walk.census(w)])
		if args.has("digest"):
			print("DIGEST " + Walk.digest(w, defs))
		quit(0)
		return
	var r: Dictionary = Walk.walk(w, defs, route, int(hours * 720), true, args.has("split"))
	if args.has("split"):
		print("SPLIT %d frames' breaks inside steps" % int(r.get("parts", 0)))
	Sim.profiling = false
	var ts: Array = r.ticks
	var sorted := ts.duplicate()
	sorted.sort()
	var tot := 0
	for t in ts:
		tot += int(t)
	var n := ts.size()
	print("TICKS %d: mean %.2f ms, p50 %.2f, p95 %.2f, p99 %.1f, worst %.1f ms; minute ticks %.1f ms each, others %.2f ms" % [
			n, tot / 1000.0 / n, sorted[n / 2] / 1000.0, sorted[int(n * 0.95)] / 1000.0, sorted[int(n * 0.99)] / 1000.0, sorted[-1] / 1000.0,
			r.minute_us / 1000.0 / maxi(1, r.minutes), (tot - r.minute_us) / 1000.0 / maxi(1, n - r.minutes)])
	print("SHARE %.1f s of simulation for %.1f game hours: %.0f%% of real time at the design rate (%.1f ms a real second)" % [
			tot / 1e6, hours, 100.0 * tot / 1e6 / (hours * 12.0), tot / 1000.0 / (hours * 12.0)])
	# 0.49: the simulation's cost a game minute (12 ticks) and a game hour (720), summed
	var mins := []
	var hrs := []
	for j in n:
		if j % 12 == 0:
			mins.append(0)
		if j % 720 == 0:
			hrs.append(0)
		mins[-1] += int(ts[j])
		hrs[-1] += int(ts[j])
	print("PER GAME MINUTE mean %.1f ms, worst %.1f ms; PER GAME HOUR mean %.0f ms, worst %.0f ms (%d hours)" % [
			tot / 1000.0 / maxi(1, mins.size()), mins.max() / 1000.0, tot / 1000.0 / maxi(1, hrs.size()), hrs.max() / 1000.0, hrs.size()])
	var idx := range(n)
	idx.sort_custom(func(a, b): return int(ts[a]) > int(ts[b]))
	var worst := PackedStringArray()
	for j in idx.slice(0, 6):
		worst.append("#%d %.0f ms" % [j, ts[j] / 1000.0])
	print("worst ticks: " + ", ".join(worst))
	print("walked %d steps, now at %s, %s" % [r.steps, w.pc_entity().pos, Walk.census(w)])
	var t3keys: Array = Tier3.PROF.keys()
	t3keys.sort()
	for k in t3keys:
		var pr: Array = Tier3.PROF[k]
		print("TIER3 %s: %d, mean %.1f ms, worst %.1f ms" % [k, int(pr[0]), int(pr[1]) / 1000.0 / maxi(1, int(pr[0])), int(pr[2]) / 1000.0])
	if args.has("prof"):
		_top(30)
	if args.has("needs"):
		for k in Needs.PROF:
			print("  need %-20s %8.1f ms" % [k, int(Needs.PROF[k]) / 1000.0])
	if args.has("deep"):
		Prof.report(int(args.get("deep", "60")) if String(args.get("deep")) != "true" else 60)
	if args.has("digest"):
		print("DIGEST %s" % Walk.digest(w, defs))
	quit(0)


func _top(n: int) -> void:
	var agg := {}
	for k in Sim.PROF.keys():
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
		print("  %-34s %8.1f ms" % [k, int(agg[k]) / 1000.0])
