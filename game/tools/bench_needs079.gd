extends SceneTree
## 0.79 (perf079): what a game minute of needs costs, person by person, on a world file (the
## designer's phone world). Loads it with the player where the save has them, then for --minutes
## game minutes moves the clock a minute and runs `Needs.tick` for everyone in the bubble (tier 1),
## as Sim's minute does, timing each need (`Needs.profiling`) and the whole. Nothing else runs, so
## base and branch tick the same people through the same minutes: `--digest` prints a hash of every
## level after the run, which must match between builds (the speed work is exact).
##   godot --headless --path game --script res://tools/bench_needs079.gd -- --world FILE [--minutes 240] [--digest]

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Args := preload("res://tools/args.gd")
const AI := preload("res://sim/systems/ai.gd")
const Needs := preload("res://sim/systems/needs.gd")


## This thread's time on the processor so far, ns (Linux; 0 elsewhere): a shared machine's load
## stretches the wall clock, not this.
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
	var minutes := int(args.get("minutes", "240"))
	var people := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.tier == 1:
			people.append(e)
	print("%d in the bubble, %d minutes" % [people.size(), minutes])
	for k in 5:   # untimed: the per-moment memos made once
		for e in people:
			Needs.tick(w, defs, e, Needs.EVERY)
	Needs.profiling = args.has("parts")
	Needs.PROF.clear()
	var tot := 0
	var per := []
	var cpu0 := cpu_ns()
	for m in minutes:
		w.time += Needs.EVERY
		var t0 := Time.get_ticks_usec()
		for e in people:
			if e.alive:
				Needs.tick(w, defs, e, Needs.EVERY)
		var dt := Time.get_ticks_usec() - t0
		tot += dt
		per.append(dt)
	var cpu := cpu_ns() - cpu0
	per.sort()
	var pm := float(minutes * people.size())
	if cpu > 0:
		print("CPU %.1f us a person-minute (this thread's time on the processor: steadier on a shared machine)" % [cpu / 1000.0 / pm])
	print("NEEDS %.1f us a person-minute (mean); a minute of %d: p50 %.2f ms, p95 %.2f, worst %.2f" % [tot / pm, people.size(),
			per[per.size() / 2] / 1000.0, per[int(per.size() * 0.95)] / 1000.0, per[-1] / 1000.0])
	if args.has("parts"):
		for k in Needs.PROF:
			print("  need %-12s %7.1f us a person-minute" % [k, int(Needs.PROF[k]) / pm])
	if args.has("digest"):
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		for id in w.entity_ids():
			var e = w.entities[id]
			ctx.update(var_to_str([id, e.needs, e.health, e.alive, e.ai.get("hard", {}), e.ai.get("expect", null)]).to_utf8_buffer())
		print("DIGEST " + ctx.finish().hex_encode())
	quit(0)
