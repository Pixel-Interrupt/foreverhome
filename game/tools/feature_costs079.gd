extends SceneTree
## 0.79 (costs079; the designer: "is it possible to break down what's consuming all of the
## performance? so we can measure performance vs actual enjoyability and potentially descope or
## deprioritise features"): what each player-facing feature costs, on a world file.
##
## Headless (the simulation): the world is run for --seconds of real play at the design's rate
## (config clock.game_minutes_per_real_second: 60 ticks a real second, a step a tick as the screen
## runs them), in a scenario, three ways turn about: the profiler off (the cost itself, this thread's
## processor time), as the phone runs it (Sim.PROF: what the PERF log costs), and deep (Prof, the
## needs one by one: the breakdown). Every label is a feature by tools/feature_map079.json; the deep
## run's shares are scaled to the profiler-off run's processor time. Then, with --ablate, features
## are taken away (sim/core/features.gd) and the same stretch run again, turn about with the base:
## what removing each would save, caches and all.
##   godot --headless --path game --script res://tools/feature_costs079.gd -- --world FILE
##       [--scenario wait|walk|away|night|all] [--seconds 60] [--warm 30] [--rounds 2] [--phone-tick-ms 5.27 | --phone-x X]
##       [--ablate "news,wild animals,..."|top] [--ablate-only] [--off "a,b"] [--start-at HH:MM] [--list] [--json OUT]
## Phone-scale: the phone's own simulation milliseconds a tick (its PERF log, profiler on, as the
## coarse run here) over this machine's in the same scenario: --phone-tick-ms is the phone's (5.27
## from the designer's Wait log, live-perf4/wait1.txt), the factor worked out in the first scenario
## run and kept for the rest of the run (the dev PC's speed moves with its load); --phone-x sets it.
## Scenarios: wait (time running, the player still where the save has them), walk (the d-pad round
## the player's spot: snap047_walk's "here"), away (the player set down out in the wilds, ~80 tiles
## from home, the village away), night (run on to 23:30, the player rested, waiting awake).
##
## On the screen (xvfb): main.tscn on --world-dir (the --world file copied in first), the Wait
## toggle on, --frames frames; the map's, the HUD's and the effects' parts from Prof, the rest of the
## frame's processor time as the engine's drawing; then the view's layers taken away in turn
## (fx life, fx weather, fx smoke, lights, floaters), segment by segment against the base.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/feature_costs079.gd -- --view --world FILE --world-dir DIR --no-title --no-new-world [--frames 600]

const Defs := preload("res://sim/defs/defs.gd")
const Sim := preload("res://sim/sim.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Args := preload("res://tools/args.gd")
const AI := preload("res://sim/systems/ai.gd")
const Prof := preload("res://sim/core/prof.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Commands := preload("res://sim/core/commands.gd")
const Features := preload("res://sim/core/features.gd")
const FeatureMap := preload("res://tools/feature_map079.gd")
const Animals := preload("res://sim/systems/animals.gd")

const BUDGET_MS := 1000.0 / 60.0
const FPS := 60.0
## The ablation's candidates when --ablate top: the biggest features that can be taken away.
const TOP := ["upper needs", "warmth", "household wants", "think plantings", "think crafts", "think calls", "think aim",
		"news", "wild animals", "feral herds", "livestock", "fellowship", "worship", "asks"]
## The systems' own switches (their `off`, for benchmarks and older checks), by Features name.
const OFF_SWITCHES := {"news": ["res://sim/systems/news.gd"], "worship": ["res://sim/systems/worship.gd"],
		"asks": ["res://sim/systems/asks.gd", "res://sim/systems/services.gd"], "story bands": ["res://sim/systems/story.gd", "res://sim/systems/bands.gd"],
		"gods": ["res://sim/systems/gods.gd"]}   # 0.81

var defs: Defs
var fmap: FeatureMap
var args := {}
var world_file := ""
var phone_x := 0.0          # phone ms per dev PC ms (0: worked out from the first scenario)
var phone_tick_ms := 5.27
var report := {}


static func cpu_ns() -> int:
	var f := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	return int(f.get_line().split(" ")[0]) if f != null else Time.get_ticks_usec() * 1000


## The whole process's processor time (every thread: the renderer's, the save's), in usec.
static func proc_cpu_us() -> int:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return 0
	var bits := f.get_line().split(") ")[1].split(" ")
	return (int(bits[11]) + int(bits[12])) * 10000   # utime + stime, in clock ticks of 10 ms


func _initialize() -> void:
	args = Args.parse()
	fmap = FeatureMap.new()
	if args.has("list"):
		for k in Features.FEATURES:
			print("%-18s %s" % [k, Features.FEATURES[k]])
		quit(0)
		return
	world_file = String(args.get("world", ""))
	phone_x = float(args.get("phone-x", "0"))
	phone_tick_ms = float(args.get("phone-tick-ms", "5.27"))
	if args.has("view"):
		_view_init()
		return
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	if world_file != "fresh" and (world_file == "" or not FileAccess.file_exists(world_file)):
		print("no world file: --world FILE (or --world fresh: a new world on --seed)")
		quit(1)
		return
	var scen := String(args.get("scenario", "wait"))
	var list: Array = ["wait", "walk", "away", "night"] if scen == "all" else scen.split(",")
	for s in list:
		_scenario(s)
	if args.has("json"):
		var f := FileAccess.open(String(args.json), FileAccess.WRITE)
		f.store_string(JSON.stringify(report, "  "))
		print("json " + String(args.json))
	quit(0)


# --- the simulation ------------------------------------------------------------------------------

func _load():
	if world_file == "fresh":
		return Walk.world(defs, "fresh", int(args.get("seed", "5")))
	return Walk.world(defs, world_file, 5, true)


## Takes away what a switched-off feature is made of at the start (the animals); the rest is read
## at the features' entry points (Features.off, News.off).
func _apply_off(w, off: Array) -> void:
	Features.off = {}
	for k in off:
		Features.off[k] = true
	for k in OFF_SWITCHES:
		for path in OFF_SWITCHES[k]:
			Lazy.l(path).off = off.has(k)
	var gone := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "animal":
			continue
		var kept: bool = int(e.owner) >= 0
		var feral: bool = not kept and e.ai.has("herd")
		if (off.has("livestock") and kept) or (off.has("feral herds") and feral) or (off.has("wild animals") and not kept and not feral):
			gone.append(e)
	for e in gone:
		Animals.remove(w, e)


## Sets the world up for the scenario: where the player is, the time of day.
func _setup(w, scen: String) -> Array:
	var pc = w.pc_entity()
	if args.has("start-at") and scen != "night":   # (run on, untimed, to a quieter hour)
		_run_to(w, String(args["start-at"]))
	match scen:
		"walk":
			return Walk.route(w, "here")
		"away":
			pc.pos = _away_spot(w)
			pc.action = null
		"night":
			_run_to(w, "23:30")
			for k in pc.needs.keys():
				if k in ["rest", "food", "water"]:
					pc.needs[k] = 100.0
	return []


## Runs the world on, untimed, to the next HH:MM.
func _run_to(w, hhmm: String) -> void:
	var bits := hhmm.split(":")
	var to := int(bits[0]) * 3600 + int(bits[1]) * 60
	var ahead: int = (to - w.time % 86400 + 86400) % 86400
	ahead -= ahead % Sim.TICK
	Sim.run(w, defs, ahead)


## A walkable tile 70-100 tiles from home, as far from every place as can be found.
func _away_spot(w) -> Vector2i:
	var home: Vector2i = w.pc_entity().pos
	var best := home
	var best_d := -1.0
	for a in 72:
		var ang := a * TAU / 72.0
		for r in [70, 80, 90, 100]:
			var p := home + Vector2i(int(cos(ang) * r), int(sin(ang) * r))
			if p.x < 1 or p.y < 1 or p.x >= w.map.width - 1 or p.y >= w.map.height - 1 or not w.map.walkable(p):
				continue
			var near := 1e9
			for pl in w.map.places:
				var area: Rect2i = pl.area
				var c := Vector2(area.position) + Vector2(area.size) * 0.5
				near = minf(near, c.distance_to(Vector2(p)))
			if near > best_d:
				best_d = near
				best = p
	return best


## One run: the world loaded, set up, warmed, then `seconds` of play timed. mode: "off" (no
## profiler), "coarse" (Sim.PROF, as the phone), "deep" (and Prof, the needs one by one).
func _run(scen: String, mode: String, off: Array, seconds: float) -> Dictionary:
	var w = _load()
	if w == null:
		print("could not read " + world_file)
		quit(1)
		return {}
	Sim.profiling = false
	Prof.on = false
	Needs.profiling = false
	_apply_off(w, off)
	var route := _setup(w, scen)
	Lazy.warm()
	while AI.prewarm(w, defs):
		pass
	var warm_ticks := int(float(args.get("warm", "30")) * 60.0 / Sim.TICK)
	var ri := [0]
	_play(w, route, ri, warm_ticks, null)
	Sim.profiling = mode != "off"
	Prof.on = mode == "deep"
	Needs.profiling = mode == "deep"
	Sim.PROF.clear()
	Sim.NAMED.clear()
	Prof.acc.clear()
	Prof.calls.clear()
	Needs.PROF.clear()
	var rec := {"sim": {}, "prof": {}, "needs": {}, "tool": {}, "count": {}, "worst": {}, "fworst": {}, "steps": 0, "sim_wall": 0, "cpu": 0, "wall": 0, "t0": w.time}
	var ticks := int(seconds * FPS)
	var c0 := cpu_ns()
	var w0 := Time.get_ticks_usec()
	_play(w, route, ri, ticks, rec)
	rec.cpu = (cpu_ns() - c0) / 1000
	rec.wall = Time.get_ticks_usec() - w0
	rec.t1 = w.time
	rec.census = Walk.census(w)
	Features.off = {}
	for k in OFF_SWITCHES:
		for path in OFF_SWITCHES[k]:
			Lazy.l(path).off = false
	Sim.profiling = false
	Prof.on = false
	Needs.profiling = false
	return rec


## `ticks` steps, one a tick as the screen runs them (Sim.skip_idle's check, then the step), the
## player driven along `route` (the d-pad's steps) when there is one. With `rec`, each step is timed
## and its labels gathered.
func _play(w, route: Array, ri: Array, ticks: int, rec) -> void:
	for k in ticks:
		var pc = w.pc_entity()
		if not route.is_empty() and pc.alive:
			if pc.pos == route[ri[0] % route.size()]:
				ri[0] += 1
			var dir_walk: bool = pc.action != null and pc.action.type == "walk" and pc.action.has("dir")
			if pc.action == null or (dir_walk and pc.action.path.is_empty()):
				var next: Vector2i = route[ri[0] % route.size()]
				var d: Vector2i = next - pc.pos
				if absi(d.x) + absi(d.y) != 1:
					var way: Array = Walk._bfs(w.map, pc.pos, next)
					d = (way[0] - pc.pos) if not way.is_empty() else Vector2i(1, 0)
				Commands.apply(w, defs, {"type": "walk_dir", "dx": d.x, "dy": d.y})
		var t0 := Time.get_ticks_usec() if rec != null else 0
		Sim.skip_idle(w, w.time + Sim.TICK)   # (the screen asks each frame; a tick ahead, it skips nothing)
		var t1 := Time.get_ticks_usec() if rec != null else 0
		var st = Sim.step_begin(w, defs)
		Sim.step_some(w, defs, st)
		if rec == null:
			continue
		var t2 := Time.get_ticks_usec()
		rec.steps += 1
		rec.sim_wall += t2 - t0
		var lapped := 0
		var step_f := {}
		_take(rec, "tool", {"skip check": t1 - t0}, step_f)
		lapped += _take(rec, "sim", Sim.PROF, step_f)
		if Sim.profiling:
			_take(rec, "tool", {"unlapped": maxi(0, t2 - t1 - lapped)}, step_f)
		_take(rec, "prof", Prof.acc, null)
		_take(rec, "needs", Needs.PROF, null)
		Sim.PROF.clear()
		Sim.NAMED.clear()
		Prof.acc.clear()
		Prof.calls.clear()
		Needs.PROF.clear()
		for f in step_f:
			rec.fworst[f] = maxi(int(rec.fworst.get(f, 0)), int(step_f[f]))


var _f_of := {}   # label -> feature (cached rule)

func _take(rec: Dictionary, src: String, acc: Dictionary, step_f) -> int:
	var sum := 0
	var into: Dictionary = rec[src]
	for k in acc:
		var us: int = int(acc[k])
		sum += us
		into[k] = int(into.get(k, 0)) + us
		var ck := src + "|" + String(k)
		rec.count[ck] = int(rec.count.get(ck, 0)) + 1
		rec.worst[ck] = maxi(int(rec.worst.get(ck, 0)), us)
		if not _f_of.has(ck):
			var r = fmap.rule_for(String(k), src)
			_f_of[ck] = "skip" if r != null and bool(r.get("skip", false)) else (String(r.f) if r != null else "unknown")
		if step_f != null:
			var f: String = _f_of[ck]
			if f != "skip":
				step_f[f] = int(step_f.get(f, 0)) + us
	return sum


func _scenario(scen: String) -> void:
	var seconds := float(args.get("seconds", "60"))
	var rounds := int(args.get("rounds", "2"))
	print("\n=== %s: %s, %.0f s of play (%.0f game minutes) a run, %d rounds ===" % [scen, world_file.get_file(), seconds, seconds * float(defs.config.clock.game_minutes_per_real_second), rounds])
	if args.has("ablate-only"):   # (a second process for the ablations alone: one phone-like run to scale by)
		var cal := _cpu_sim(_run(scen, "coarse", [], seconds)) / 1000.0 / seconds
		if phone_x <= 0.0:
			phone_x = phone_tick_ms / maxf(0.01, cal / FPS)
		print("  phone-scale x%.2f (the dev PC %.1f ms a real second, profiler on)" % [phone_x, cal])
		var abl0 := String(args.get("ablate", "top"))
		_ablate(scen, TOP if abl0 == "top" else Array(abl0.split(",")), seconds, rounds, cal)
		return
	var runs := {"off": [], "coarse": [], "deep": []}
	for r in rounds:
		for mode in ["off", "coarse", "deep"]:
			var rec := _run(scen, mode, _always_off(), seconds)
			runs[mode].append(rec)
			print("  %s round %d: %.1f ms cpu a real second (%d steps, cpu/wall %.2f), %s" % [mode, r + 1, _cpu_sim(rec) / 1000.0 / seconds, rec.steps, float(rec.cpu) / maxf(1.0, rec.wall), rec.census])
	var off_ms: float = _mean(runs.off.map(func(x): return _cpu_sim(x) / 1000.0 / seconds))
	var coarse_ms: float = _mean(runs.coarse.map(func(x): return _cpu_sim(x) / 1000.0 / seconds))
	if phone_x <= 0.0:
		phone_x = phone_tick_ms / maxf(0.01, coarse_ms / FPS)
		print("  phone-scale: the phone's %.2f ms a tick (profiler on) / the dev PC's %.2f here = x%.2f" % [phone_tick_ms, coarse_ms / FPS, phone_x])
	var deep := _merge(runs.deep)
	var att: Dictionary = fmap.attribute({"sim": deep.sim, "prof": deep.prof, "needs": deep.needs, "tool": deep.tool})
	var lab_total := 0.0
	for f in att.f:
		lab_total += float(att.f[f].total)
	var scale: float = off_ms * seconds * 1000.0 / maxf(1.0, lab_total)   # the deep run's shares, as the profiler-off run's processor time (usec of label -> usec cpu)
	var rows := []
	for f in att.f:
		var ms_s: float = float(att.f[f].total) * scale / 1000.0 / seconds
		rows.append({"f": f, "name": fmap.name_of(f), "ms_s": ms_s, "subs": att.f[f].subs, "when": _when(deep, f), "worst": float(deep.fworst.get(f, 0)) * scale * rounds / 1000.0})
	var prof_ms: float = maxf(0.0, coarse_ms - off_ms)
	rows.append({"f": "profiler", "name": fmap.name_of("profiler"), "ms_s": prof_ms, "subs": {}, "when": "every tick", "worst": 0.0})
	rows.sort_custom(func(a, b): return a.ms_s > b.ms_s)
	print("\nThe simulation, %s: %.1f ms of processor a real second without the profiler, %.1f with it (as on the phone)" % [scen, off_ms, coarse_ms])
	print("Phone-scale = dev PC cpu x %.2f. Budget: %.1f ms a frame at 60 fps.\n" % [phone_x, BUDGET_MS])
	print("%-62s %8s %8s %7s %9s  %-14s %s" % ["feature", "ms/s", "ms/frame", "budget", "phone ms/f", "when", "worst step (phone ms)"])
	for row in rows:
		var per_frame: float = row.ms_s / FPS
		print("%-62s %8.2f %8.3f %6.1f%% %9.2f  %-14s %.1f" % [String(row.name).left(62), row.ms_s, per_frame, per_frame / BUDGET_MS * 100.0, per_frame * phone_x, row.when, row.worst * phone_x])
		var subs: Array = row.subs.keys()
		subs.sort_custom(func(a, b): return float(row.subs[a]) > float(row.subs[b]))
		for s in subs:
			if String(s) == "" or float(row.subs[s]) * scale / 1000.0 / seconds < 0.05:
				continue
			var sm: float = float(row.subs[s]) * scale / 1000.0 / seconds
			print("    %-58s %8.2f %8.3f %6.1f%% %9.2f" % [String(s).left(58), sm, sm / FPS, sm / FPS / BUDGET_MS * 100.0, sm / FPS * phone_x])
	if not att.unknown.is_empty():
		print("  labels no rule knows: %s" % [att.unknown])
	report[scen] = {"seconds": seconds, "off_ms_s": off_ms, "coarse_ms_s": coarse_ms, "phone_x": phone_x, "rows": rows,
			"scale": scale, "runs": rounds, "labels": {"sim": deep.sim, "prof": deep.prof, "needs": deep.needs, "tool": deep.tool}}
	var abl := String(args.get("ablate", ""))
	if abl != "" and scen in String(args.get("ablate-in", "wait")).split(","):
		_ablate(scen, TOP if abl == "top" else Array(abl.split(",")), seconds, rounds, off_ms)


## --off "a,b": features taken away for the whole table (where an ablation's time went instead).
func _always_off() -> Array:
	var s := String(args.get("off", ""))
	return [] if s == "" else Array(s.split(","))


func _cpu_sim(rec: Dictionary) -> float:
	return float(rec.cpu) * float(rec.sim_wall) / maxf(1.0, float(rec.wall))   # the loop's processor time, the steps' share of it (the tool's gathering left out)


func _merge(recs: Array) -> Dictionary:
	var out := {"sim": {}, "prof": {}, "needs": {}, "tool": {}, "count": {}, "fworst": {}, "steps": 0, "t0": recs[0].t0, "t1": recs[0].t1}
	for r in recs:
		for src in ["sim", "prof", "needs", "tool", "count"]:
			for k in r[src]:
				out[src][k] = int(out[src].get(k, 0)) + int(r[src][k])
		for f in r.fworst:
			out.fworst[f] = maxi(int(out.fworst.get(f, 0)), int(r.fworst[f]))
		out.steps += r.steps
	out.runs = recs.size()
	return out


## When a feature costs: how often its biggest label shows in a step, as a game hour's count.
func _when(deep: Dictionary, f: String) -> String:
	var hours: float = float(deep.t1 - deep.t0) / 3600.0 * int(deep.runs)
	var best := ""
	var best_us := -1
	for ck in deep.count:
		if String(_f_of.get(ck, "")) == f:
			var src_label: PackedStringArray = String(ck).split("|", true, 1)
			var us: int = int(deep[src_label[0]].get(src_label[1], 0))
			if us > best_us:
				best_us = us
				best = ck
	if best == "":
		return "?"
	var per_h: float = float(deep.count[best]) / maxf(0.01, hours)
	if per_h >= 360.0:
		return "every tick"
	if per_h >= 40.0:
		return "every minute"
	if per_h >= 4.0:
		return "every 10 min"
	if per_h >= 0.7:
		return "hourly"
	return "daily"


static func _mean(xs: Array) -> float:
	var t := 0.0
	for x in xs:
		t += float(x)
	return t / maxf(1.0, xs.size())


func _ablate(scen: String, names: Array, seconds: float, rounds: int, base_ms: float) -> void:
	print("\nAblation (%s): each feature taken away, the same stretch run again, turn about with the base (profiler off)" % scen)
	print("%-18s %10s %10s %10s %12s %10s" % ["taken away", "base ms/s", "without", "saves ms/s", "phone ms/f", "budget"])
	var out := []
	for name in names:
		var base := []
		var without := []
		for r in rounds:
			base.append(_cpu_sim(_run(scen, "off", [], seconds)) / 1000.0 / seconds)
			without.append(_cpu_sim(_run(scen, "off", [name], seconds)) / 1000.0 / seconds)
		var b: float = _mean(base)
		var wo: float = _mean(without)
		var saves := b - wo
		print("%-18s %10.1f %10.1f %10.2f %12.2f %9.1f%%   (base %s, without %s)" % [name, b, wo, saves, saves / FPS * phone_x, saves / FPS / BUDGET_MS * 100.0, _fmt(base), _fmt(without)])
		out.append({"name": name, "base": b, "without": wo, "saves_ms_s": saves, "base_runs": base, "without_runs": without})
	report[scen + " ablation"] = out
	report[scen + " ablation phone_x"] = phone_x


static func _fmt(xs: Array) -> String:
	return "/".join(xs.map(func(x): return "%.1f" % x))


# --- the screen ----------------------------------------------------------------------------------

var m
var n := 0
var phase := "boot"
var frames := 600
var seg := 0
var seg_frames := 0
var plan: Array = []         # the segments: "" the base, else a layer taken away
var seg_rec: Array = []      # per segment: {off, cpu, pcpu, n, parts}
var cur := {}
var vacc := {}               # the attribution run's sums: process parts (wall) and Prof's labels
var c_last := 0
var p_last := 0
const VIEW_OFF := ["fx life", "fx weather", "fx smoke", "lights", "floaters"]


func _view_init() -> void:
	var dir := String(args.get("world-dir", ""))
	if dir == "" or world_file == "":
		print("--view needs --world FILE and --world-dir DIR")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	for f in ["world.json", "world.prev.json"]:
		if FileAccess.file_exists(dir.path_join(f)):
			DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.copy_absolute(world_file, dir.path_join("world.json"))
	frames = int(args.get("frames", "600"))
	var seg_n := int(args.get("segment", "300"))
	plan = [{"off": "", "n": frames}]   # the attribution segment
	for r in int(args.get("rounds", "2")):
		for k in VIEW_OFF:
			plan.append({"off": "", "n": seg_n})
			plan.append({"off": k, "n": seg_n})
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _process(_delta: float) -> bool:
	if not args.has("view"):
		return false
	n += 1
	if m.world == null or m.hud == null or m._booting:
		return false
	match phase:
		"boot":
			if m.get("title") != null and is_instance_valid(m.title):
				m.title.queue_free()
			if not m._warming and n > 60 or n > 3000:
				Prof.on = true
				m.hud.hold_button.button_pressed = true   # Wait: time runs at the design's rate
				phase = "settle"
				n = 0
		"settle":
			if n > 120:
				phase = "run"
				_seg_begin()
		"run":
			var f: Array = m.frame_ms
			cur.n += 1
			for i in 5:
				cur.parts[i] = float(cur.parts[i]) + float(f[i])
			if seg == 0:
				for k in Prof.acc:
					vacc[k] = float(vacc.get(k, 0.0)) + float(Prof.acc[k])
			Prof.acc.clear()
			Prof.calls.clear()
			if not m.hud.hold_button.button_pressed:
				m.hud.hold_button.button_pressed = true   # (a job's end or a card turned it off)
			if cur.n >= int(plan[seg].n):
				_seg_end()
				seg += 1
				if seg >= plan.size():
					_view_report()
					return true
				_seg_begin()
	return false


func _seg_begin() -> void:
	Features.off = {}
	var k := String(plan[seg].off)
	if k != "":
		Features.off[k] = true
	cur = {"off": k, "n": 0, "parts": [0.0, 0.0, 0.0, 0.0, 0.0], "c0": cpu_ns(), "p0": proc_cpu_us(), "w0": Time.get_ticks_usec(), "t0": m.world.time}
	Prof.acc.clear()


func _seg_end() -> void:
	cur.cpu = (cpu_ns() - int(cur.c0)) / 1000.0 / cur.n          # usec a frame, this thread
	cur.pcpu = float(proc_cpu_us() - int(cur.p0)) / cur.n         # usec a frame, every thread
	cur.wall = float(Time.get_ticks_usec() - int(cur.w0)) / cur.n
	cur.game_min = (m.world.time - int(cur.t0)) / 60
	seg_rec.append(cur)
	print("  segment %d%s: %d frames, %.2f ms cpu a frame (all threads %.2f), wall %.2f, %d game minutes" % [seg, (" without " + cur.off) if cur.off != "" else "", cur.n, cur.cpu / 1000.0, cur.pcpu / 1000.0, cur.wall / 1000.0, cur.game_min])


func _view_report() -> void:
	Features.off = {}
	var a: Dictionary = seg_rec[0]
	var nf := float(a.n)
	var r: float = float(a.cpu) / maxf(1.0, float(a.wall))   # processor per wall on this thread (the frames run unthrottled)
	var p: Array = a.parts.map(func(x): return float(x) / nf)   # ms a frame: process total, sim, map, hud, save
	var view := {}
	var draw_ms := 0.0
	var map_lab := 0.0
	var hud_lab := 0.0
	for k in vacc:
		var ms: float = float(vacc[k]) / 1000.0 / nf
		if not FeatureMap.is_view_label(String(k)):
			continue
		view[k] = ms
		if String(k).begins_with("fx ") and not ":" in String(k) or String(k).begins_with("draw "):
			draw_ms += ms
		elif String(k).begins_with("map "):
			map_lab += ms
		elif String(k).begins_with("hud "):
			hud_lab += ms
	var engine: float = maxf(0.0, float(a.cpu) / 1000.0 - r * (float(p[0]) + draw_ms))
	var tool := {"map other": maxf(0.0, float(p[2]) - map_lab), "hud other": maxf(0.0, float(p[3]) - hud_lab), "engine drawing": engine / maxf(0.01, r)}   # (as wall, scaled by r below with the rest)
	var att: Dictionary = fmap.attribute({"prof": view, "tool": tool})
	print("\nThe screen (Wait on, %d frames): %.2f ms processor a frame on the main thread (%.2f all threads); _process %.2f ms wall (sim %.2f, map %.2f, hud %.2f, save %.2f); the effects' and overlays' drawing %.2f; cpu/wall %.2f" % [a.n, a.cpu / 1000.0, a.pcpu / 1000.0, p[0], p[1], p[2], p[3], p[4], draw_ms, r])
	if phone_x <= 0.0:   # the phone's map ms a frame (wait1.txt: 210 ms a second at 46.5 frames) over this machine's
		phone_x = float(args.get("phone-map-ms", "4.52")) / maxf(0.01, float(p[2]) * r)
	print("Phone-scale = dev PC cpu x %.2f, from the map's ms a frame (the engine's drawing on the phone is its GPU's: not comparable).\n" % phone_x)
	print("%-62s %9s %7s %10s" % ["feature (view)", "ms/frame", "budget", "phone ms/f"])
	var rows := []
	for f in att.f:
		rows.append([f, float(att.f[f].total) * r, att.f[f].subs])
	rows.sort_custom(func(x, y): return x[1] > y[1])
	for row in rows:
		var name := fmap.name_of(row[0])
		print("%-62s %9.3f %6.1f%% %10.2f" % [name.left(62), row[1], row[1] / BUDGET_MS * 100.0, row[1] * phone_x])
		var subs: Array = row[2].keys()
		subs.sort_custom(func(x, y): return float(row[2][x]) > float(row[2][y]))
		for s in subs:
			if String(s) != "" and float(row[2][s]) * r >= 0.01:
				print("    %-58s %9.3f %6.1f%% %10.2f" % [String(s).left(58), float(row[2][s]) * r, float(row[2][s]) * r / BUDGET_MS * 100.0, float(row[2][s]) * r * phone_x])
	print("\nThe view's layers taken away (each segment against the base segment just before it; this thread's cpu, then all threads'):")
	var by := {}
	for i in range(1, seg_rec.size()):
		var s: Dictionary = seg_rec[i]
		if s.off == "" or i == 0:
			continue
		var b: Dictionary = seg_rec[i - 1]
		var lst: Array = by.get(s.off, [])
		lst.append([(float(b.cpu) - float(s.cpu)) / 1000.0, (float(b.pcpu) - float(s.pcpu)) / 1000.0])
		by[s.off] = lst
	var vabl := []
	for k in by:
		var d: Array = by[k]
		var main_ms: float = _mean(d.map(func(x): return x[0]))
		var all_ms: float = _mean(d.map(func(x): return x[1]))
		print("  %-12s saves %6.2f ms a frame (main thread; %s), %6.2f all threads; phone ~%.2f" % [k, main_ms, _fmt(d.map(func(x): return x[0])), all_ms, main_ms * phone_x])
		vabl.append({"name": k, "main_ms": main_ms, "all_ms": all_ms, "rounds": d})
	report["view"] = {"phone_x": phone_x, "frames": a.n, "cpu_ms": a.cpu / 1000.0, "parts": p, "rows": rows.map(func(x): return {"f": x[0], "ms": x[1]}), "ablation": vabl, "segments": seg_rec.map(func(s): return {"off": s.off, "cpu": s.cpu, "pcpu": s.pcpu, "n": s.n})}
	if args.has("json"):
		var f := FileAccess.open(String(args.json), FileAccess.WRITE)
		f.store_string(JSON.stringify(report, "  "))
		print("json " + String(args.json))
	m.hud.hold_button.button_pressed = false
