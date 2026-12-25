extends SceneTree
## 0.57 (perf057; playtest: "with six villagers plus a couple dozen animals it's getting a bit
## slow... progress bars and movement are a bit choppy; a full night of rest takes a good 10-12
## seconds; my current world is laggy"): time at home on a world file, as the screen runs it.
## The player stays where the world was saved (not set down anywhere).
##
##   godot --headless --path game --script res://tools/bench_home057.gd -- --world FILE
##       [--warm H] [--hours H] [--night] [--at HH] [--prof] [--kinds] [--needs] [--deep] [--out FILE] [--make-dir DIR]
## --hours H: H game hours of waiting at home, a tick a frame (the design's rate), each tick
##   timed; the spread, the minute ticks, the worst minutes and (--prof) the step's parts.
## --night: the clock run (untimed, a tick a step) to --at (22) o'clock, then a night's sleep
##   as the screen runs it (sleep {begin}, Commands.rest_some to Commands.night_limit): the CPU it
##   took, its steps, minute steps, the worst step and (--prof) its parts.
## --kinds: every turn of a step timed by what took it (person by tier, animal by tier and
##   kept/wild) a tick, a minute and an hour (Sim's own turns, wrapped here: nothing changes).
## --out FILE: the world's saved form after the run (saved_at_utc dropped), to compare two
##   builds byte for byte (the 0.49/0.55 way of proving a speed-up exact).
## Tools only: nothing in sim/ or view/ is changed by it.

const Defs := preload("res://sim/defs/defs.gd")
const Sim := preload("res://sim/sim.gd")
const Args := preload("res://tools/args.gd")
const AI := preload("res://sim/systems/ai.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Commands := preload("res://sim/core/commands.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Prof := preload("res://sim/core/prof.gd")

const WORLD4 := "user://playtest/world4.json"

var defs: Defs
var kinds := {}     # "who" -> [turns, usec]

func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var path := String(args.get("world", WORLD4))
	var r: Dictionary = Store.read_world_file(path, defs)
	if r.world == null:
		print("no world: %s" % r.error)
		quit(1)
		return
	var w = r.world
	w._defs = defs
	var pc = w.pc_entity()
	print("world %s: day %d %02d:%02d, %s at %s; %s" % [path.get_file(), Clock.day(w.time), w.time % 86400 / 3600, w.time % 3600 / 60, pc.name, pc.pos, _census(w)])
	if args.has("make-dir"):   # a world dir of it as it stands, for the screen's benchmark (tools/bench_view057.gd)
		DirAccess.make_dir_recursive_absolute(String(args["make-dir"]))
		print("world dir %s: %s" % [args["make-dir"], Store.new(String(args["make-dir"])).save(w, defs, "0.57.0")])
		quit(0)
		return
	var wt := Time.get_ticks_usec()
	while AI.prewarm(w, defs):
		pass
	print("prewarm %.0f ms" % ((Time.get_ticks_usec() - wt) / 1000.0))
	var warm := float(args.get("warm", "0"))
	if warm > 0.0:
		wt = Time.get_ticks_usec()
		for k in int(warm * 720):
			Sim.step(w, defs)
		print("warmed %.1f game hours in %.1f s" % [warm, (Time.get_ticks_usec() - wt) / 1e6])
	Sim.PROF.clear()
	Sim.profiling = args.has("prof")
	var Tier3 = load("res://sim/systems/tier3.gd")   # each far village's day and coming back, timed
	Tier3.PROF.clear()
	Tier3.profiling = true
	var Chronicle = load("res://sim/systems/chronicle.gd")   # --chron: the day step's parts (a far member's day is one)
	Chronicle.PROF.clear()
	Chronicle.profiling = args.has("chron")
	Needs.profiling = args.has("needs")
	Needs.PROF.clear()
	Prof.on = args.has("deep")
	if args.has("hours"):
		_idle(w, float(args.hours), args.has("kinds"))
	if args.has("night"):
		_night(w, int(args.get("at", "22")))
	Sim.profiling = false
	if args.has("prof"):
		_top(36)
	if args.has("chron"):
		var cks: Array = Chronicle.PROF.keys()
		cks.sort_custom(func(a, b): return int(Chronicle.PROF[a]) > int(Chronicle.PROF[b]))
		for k in cks.slice(0, 30):
			print("CHRON %-34s %9.1f ms" % [k, int(Chronicle.PROF[k]) / 1000.0])
	var t3keys: Array = Tier3.PROF.keys()
	t3keys.sort()
	for k in t3keys:
		var pr: Array = Tier3.PROF[k]
		print("TIER3 %s: %d, mean %.1f ms, worst %.1f ms" % [k, int(pr[0]), int(pr[1]) / 1000.0 / maxi(1, int(pr[0])), int(pr[2]) / 1000.0])
	if args.has("needs"):
		for k in Needs.PROF:
			print("  need %-20s %8.1f ms" % [k, int(Needs.PROF[k]) / 1000.0])
	if args.has("deep"):
		Prof.report(60)
	if args.has("kinds"):
		var ks: Array = kinds.keys()
		ks.sort()
		for k in ks:
			print("KIND %-22s %7d turns %9.1f ms  %.3f ms a turn" % [k, int(kinds[k][0]), int(kinds[k][1]) / 1000.0, int(kinds[k][1]) / 1000.0 / maxi(1, int(kinds[k][0]))])
	print("after: day %d %02d:%02d; %s" % [Clock.day(w.time), w.time % 86400 / 3600, w.time % 3600 / 60, _census(w)])
	if args.has("out"):
		var d: Dictionary = Codec.to_dict(w, defs, "x")
		d.erase("saved_at_utc")
		var f := FileAccess.open(String(args.out), FileAccess.WRITE)
		f.store_string(Codec.to_json(d))
		f.close()
		print("saved %s (sha256 %s)" % [args.out, Codec.to_json(d).sha256_text()])
	quit(0)


func _who(w, e) -> String:
	if e.kind == "person":
		return "person t%d%s" % [e.tier, " pc" if e.id == w.pc else ""]
	if e.kind == "animal":
		return "animal t%d %s %s" % [e.tier, "kept" if int(e.owner) >= 0 else "wild", String(e.animal)]
	return e.kind


## A step, its turns each timed by who (the loop Sim.step_some runs, an entity at a time: the
## same turns in the same order, as step_some with a budget of 0 stops after each).
func _step_kinds(w) -> void:
	var st = Sim.step_begin(w, defs)
	var tag := "begin" + (" hour" if st.hour else (" minute" if st.minute else ""))
	var t0 := Time.get_ticks_usec()
	while true:
		var i0: int = st.i
		var t := Time.get_ticks_usec()
		var whole: bool = Sim.step_some(w, defs, st, 0)
		var dt := Time.get_ticks_usec() - t
		if st.i > i0:
			var e = w.entities.get(st.ids[st.i - 1])
			var who: String = _who(w, e) if e != null else "gone"
			who += " h" if st.hour else (" m" if st.minute else " t")
			var a: Array = kinds.get(who, [0, 0])
			kinds[who] = [int(a[0]) + 1, int(a[1]) + dt]
		if whole:
			break
	var _u := t0


func _idle(w, hours: float, by_kind: bool) -> void:
	var ticks: Array = []
	var minute_us := 0
	var minutes := 0
	var slow := []
	for k in int(hours * 720):
		var before: Dictionary = Sim.PROF.duplicate() if Sim.profiling else {}
		var minute: bool = (w.time + Sim.TICK) % Needs.EVERY == 0
		var t0 := Time.get_ticks_usec()
		if by_kind:
			_step_kinds(w)
		else:
			Sim.step(w, defs)
		var us := Time.get_ticks_usec() - t0
		ticks.append(us)
		if minute:
			minute_us += us
			minutes += 1
		if Sim.profiling and us > 8000:
			var parts := []
			for key in Sim.PROF:
				var dt: int = int(Sim.PROF[key]) - int(before.get(key, 0))
				if dt > 1500:
					parts.append([dt, key])
			parts.sort()
			parts.reverse()
			var words := PackedStringArray()
			for pp in parts.slice(0, 6):
				words.append("%s %.1f" % [pp[1], pp[0] / 1000.0])
			slow.append([us, "%02d:%02d:%02d %.1f ms: %s" % [w.time % 86400 / 3600, w.time % 3600 / 60, w.time % 60, us / 1000.0, ", ".join(words)]])
	var sorted := ticks.duplicate()
	sorted.sort()
	var n := ticks.size()
	var tot := 0
	for t in ticks:
		tot += int(t)
	print("IDLE %d ticks: mean %.2f ms, p50 %.2f, p95 %.2f, p99 %.2f, worst %.1f; minute ticks %.2f ms each (%d), others %.3f ms" % [
			n, tot / 1000.0 / n, sorted[n / 2] / 1000.0, sorted[int(n * 0.95)] / 1000.0, sorted[int(n * 0.99)] / 1000.0, sorted[-1] / 1000.0,
			minute_us / 1000.0 / maxi(1, minutes), minutes, (tot - minute_us) / 1000.0 / maxi(1, n - minutes)])
	var over := [0, 0, 0]
	for t in ticks:
		if t > 4000: over[0] += 1
		if t > 8000: over[1] += 1
		if t > 16000: over[2] += 1
	print("IDLE ticks over 4 / 8 / 16 ms (the dev PC; the phone ~2-2.5x): %d / %d / %d" % over)
	var hrs := []
	for j in n:
		if j % 720 == 0:
			hrs.append(0)
		hrs[-1] += int(ticks[j])
	print("IDLE per game hour: %s ms" % ", ".join(hrs.map(func(x): return "%.0f" % (x / 1000.0))))
	slow.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
	for s in slow.slice(0, 12):
		print("SLOW " + String(s[1]))


func _night(w, at: int) -> void:
	var to: int = (w.time / 86400) * 86400 + at * 3600
	if to <= w.time:
		to += 86400
	var prof: bool = Sim.profiling
	Sim.profiling = false
	while w.time < to:
		Sim.step(w, defs)
	Sim.profiling = prof
	Sim.PROF.clear()
	Needs.PROF.clear()
	var pc = w.pc_entity()
	var why := Commands.sleep_refusal(w, defs)
	var err := Commands.apply(w, defs, {"type": "sleep", "begin": true})
	print("NIGHT at %02d:%02d: refusal '%s', sleep '%s', %s" % [w.time % 86400 / 3600, w.time % 3600 / 60, why, err, pc.action.type if pc.action != null else "awake"])
	if pc.action == null or pc.action.type != "sleep":
		return
	var limit: int = Commands.night_limit(w, defs)
	var since: int = w.time
	var steps := 0
	var minutes := 0
	var worst := 0
	var worst_at := 0
	var tot := 0
	var by_min := {}
	var t_all := Time.get_ticks_usec()
	# Commands.rest_some's loop, a step at a time, each timed (the same steps, in the same order)
	while pc.alive and pc.action != null and pc.action.type == "sleep" and w.time < limit:
		Sim.skip_idle(w, limit)
		var minute: bool = (w.time + Sim.TICK) % Needs.EVERY == 0
		var before: Dictionary = Sim.PROF.duplicate() if Sim.profiling else {}
		var t0 := Time.get_ticks_usec()
		Sim.step(w, defs)
		var us := Time.get_ticks_usec() - t0
		if Sim.profiling and us > 40000:
			var parts := []
			for key in Sim.PROF:
				var dt: int = int(Sim.PROF[key]) - int(before.get(key, 0))
				if dt > 3000:
					parts.append([dt, key])
			parts.sort()
			parts.reverse()
			print("NIGHT SLOW %02d:%02d %.1f ms: %s" % [w.time % 86400 / 3600, w.time % 3600 / 60, us / 1000.0, ", ".join(parts.slice(0, 6).map(func(pp): return "%s %.1f" % [pp[1], pp[0] / 1000.0]))])
		tot += us
		steps += 1
		if minute:
			minutes += 1
		if us > worst:
			worst = us
			worst_at = w.time
		var hk: int = w.time % 86400 / 3600
		by_min[hk] = int(by_min.get(hk, 0)) + us
	var wall := Time.get_ticks_usec() - t_all
	print("NIGHT slept %.2f game hours to %02d:%02d: %d steps (%d on a minute), %.0f ms of steps (%.0f ms wall): %.2f ms a step, %.2f ms a game minute; worst step %.1f ms at %02d:%02d" % [
			(w.time - since) / 3600.0, w.time % 86400 / 3600, w.time % 3600 / 60, steps, minutes, tot / 1000.0, wall / 1000.0, tot / 1000.0 / maxi(1, steps),
			tot / 1000.0 / maxf(1.0, (w.time - since) / 60.0), worst / 1000.0, worst_at % 86400 / 3600, worst_at % 3600 / 60])
	var hs: Array = by_min.keys()
	hs.sort_custom(func(a, b): return (int(a) + 12) % 24 < (int(b) + 12) % 24)
	print("NIGHT by hour: %s" % ", ".join(hs.map(func(h): return "%02d %.0f" % [h, int(by_min[h]) / 1000.0])))
	print("NIGHT at the screen's 12 ms a frame: %.0f frames, %.1f s at 60 fps (the dev PC); x2-2.5 on the phone" % [tot / 12000.0, tot / 12000.0 / 60.0])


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


func _census(w) -> String:
	var c := {}
	for id in w.entity_ids():
		var e = w.entities[id]
		if not e.alive or not e.kind in ["person", "animal"]:
			continue
		var k := "%s t%d" % [e.kind, e.tier]
		c[k] = int(c.get(k, 0)) + 1
	var ks: Array = c.keys()
	ks.sort()
	return ", ".join(ks.map(func(k): return "%s %d" % [k, c[k]]))
