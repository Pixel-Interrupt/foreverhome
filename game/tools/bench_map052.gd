extends SceneTree
## 0.52 investigation (branch mapsize052; playtest: "how big we could make the map without a
## complete performance meltdown"): what a world costs as its map and its villages grow.
## Run on a scratch copy of game/ whose data/maps/slice_region is a bigger map
## (scripts/make_big_map.py KX KY DIR); on the real data it measures the map as it is.
##
##   godot --headless --path COPY --script res://tools/bench_map052.gd -- --make DIR [--seed 5] [--years 10]
##       founds a world (data, founding, the route grid, the screen's prewarm, each timed),
##       skips --years years (each year timed, with the census), saves it into DIR (timed, sized).
##   godot --headless --path COPY --script res://tools/bench_map052.gd -- --walk DIR [--hours 3]
##       loads DIR (timed), the route grid and prewarm (timed), the snapshot and a save (timed),
##       then live play as bench_snap047 walks it: untimed to 07:00, --hours timed round the
##       homestead (the 09:00 asks inside), untimed to 23:50, then 20 game minutes timed across
##       midnight (the day's turn). Memory (VmRSS, VmHWM) at each stage. Nothing is saved.
##       DIR may be an export file (.json) instead.
##   godot ... -- --resave EXPORT --out DIR [--at-home]   an export loaded on this map (so it gains the map's new
##       places: World.populate_new_places), saved as a world dir (scripts/clone_villages052.py).
## Tools only: nothing in sim/ or view/ changes for it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Args := preload("res://tools/args.gd")
const AI := preload("res://sim/systems/ai.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Walk := preload("res://tools/snap047_walk.gd")

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	var t0 := Time.get_ticks_usec()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var map_meta: Dictionary = defs.maps["slice_region"].meta
	print("MAP %d x %d (%d tiles), %d places; data loaded in %.0f ms; %s" % [map_meta.size[0], map_meta.size[1],
			int(map_meta.size[0]) * int(map_meta.size[1]), map_meta.places.size(), (Time.get_ticks_usec() - t0) / 1000.0, _mem()])
	if args.has("make"):
		_make(String(args["make"]), int(args.get("seed", "5")), int(args.get("years", "10")))
	elif args.has("resave"):   # an export (or world dir) loaded on this map, saved as a world dir
		var src := String(args["resave"])
		var r: Dictionary = Store.read_world_file(src if src.ends_with(".json") else src.path_join("world.json"), defs)
		if r.world == null:
			print("no world: %s" % r.error)
		else:
			print("LOADED %s" % Walk.census(r.world))
			if args.has("at-home"):   # the player set down at the homestead, as bench_snap047 does (for bench_view047)
				r.world.pc_entity().pos = Walk.HOMESTEAD
				r.world.pc_entity().action = null
			_save_cost(r.world, String(args["out"]), "resaved")
	elif args.has("skip"):
		_skip_from(String(args["skip"]), float(args.get("years", "1")))
	elif args.has("walk"):
		_walk(String(args["walk"]), float(args.get("hours", "3")), int(args.get("night", "20")))
	quit(0)


func _make(dir: String, p_seed: int, years: int) -> void:
	var t := Time.get_ticks_usec()
	var w := World.new()
	w.found(defs, p_seed, "2026-11-22T00:00:00Z")
	print("FOUND %.0f ms; %s; %s" % [_ms(t), Walk.census(w), _mem()])
	Pathing._grids.clear()   # (founding and loading may have built it: timed alone here)
	t = Time.get_ticks_usec()
	Pathing.grid(w.map)
	print("ROUTES %.0f ms; %s" % [_ms(t), _mem()])
	t = Time.get_ticks_usec()
	while AI.prewarm(w, defs):
		pass
	print("PREWARM %.0f ms; %s" % [_ms(t), _mem()])
	_save_cost(w, dir, "founded")
	t = Time.get_ticks_usec()
	Skip.begin(w, defs)
	var per := Clock.year_days(defs.config.calendar)
	var total := 0.0
	for y in years:
		var ty := Time.get_ticks_usec()
		Chronicle.run_days(w, defs, per)
		var ms := _ms(ty)
		total += ms
		print("YEAR %d %.1f s: %s; %s" % [y + 1, ms / 1000.0, _by_place(w), _mem()])
	Skip.finish(w, defs, years)
	print("SKIP %d years %.1f s (%.1f s a year); %s" % [years, total / 1000.0, total / 1000.0 / maxi(1, years), Walk.census(w)])
	_save_cost(w, dir, "skipped")


## A grown world skipped on (the skip screen's years): a day at a time, each timed.
func _skip_from(dir: String, years: float) -> void:
	var path := dir if dir.ends_with(".json") else dir.path_join("world.json")
	var r: Dictionary = Store.read_world_file(path, defs)
	var w = r.world
	if w == null:
		print("no world at %s: %s" % [path, r.error])
		return
	w._defs = defs
	print("LOADED %s; %s" % [Walk.census(w), _mem()])
	var t := Time.get_ticks_usec()
	Skip.begin(w, defs)
	print("SKIP begin %.0f ms" % _ms(t))
	var days := int(years * Clock.year_days(defs.config.calendar))
	var per := []
	var tot := 0.0
	for k in days:
		t = Time.get_ticks_usec()
		Chronicle.run_days(w, defs, 1)
		var ms := _ms(t)
		per.append(ms)
		tot += ms
		if (k + 1) % 60 == 0:
			print("SKIP year %d done: %.1f s so far; %s; %s" % [(k + 1) / 60, tot / 1000.0, _by_place(w), _mem()])
	per.sort()
	print("SKIP %d days %.1f s: a day mean %.0f ms, median %.0f, worst %.0f; %s" % [days, tot / 1000.0, tot / maxi(1, days), per[per.size() / 2], per[-1], Walk.census(w)])


func _walk(dir: String, hours: float, night := 20) -> void:
	var t := Time.get_ticks_usec()
	var path := dir if dir.ends_with(".json") else dir.path_join("world.json")   # a world dir, or an export
	var r: Dictionary = Store.read_world_file(path, defs)
	var w = r.world
	if w == null:
		print("no world at %s: %s" % [path, r.error])
		return
	w._defs = defs
	print("LOAD %.0f ms (%d bytes); %s; %s" % [_ms(t), FileAccess.get_file_as_bytes(path).size(), Walk.census(w), _mem()])
	Pathing._grids.clear()   # (founding and loading may have built it: timed alone here)
	t = Time.get_ticks_usec()
	Pathing.grid(w.map)
	print("ROUTES %.0f ms; %s" % [_ms(t), _mem()])
	t = Time.get_ticks_usec()
	while AI.prewarm(w, defs):
		pass
	print("PREWARM %.0f ms; %s" % [_ms(t), _mem()])
	for k in 2:
		t = Time.get_ticks_usec()
		var snap: Dictionary = Codec.to_dict(w, defs, "x", true)
		var t_snap := _ms(t)
		t = Time.get_ticks_usec()
		var text := Codec.to_json(snap)
		print("SNAPSHOT %.0f ms, text %.0f ms, %d bytes (%d entities, %d structures, %d events, %d bonds, %d opinions)" % [
				t_snap, _ms(t), text.length(), snap.entities.size(), w.structures.size(), w.events.size(), w.bonds.size(), _opinions(w)])
	var pc = w.pc_entity()
	pc.pos = Walk.HOMESTEAD
	pc.action = null
	var route: Array = Walk.route(w, "loop")
	# untimed to 07:00
	var tod: int = w.time % 86400
	var to7: int = (7 * 3600 - tod + 86400) % 86400
	t = Time.get_ticks_usec()
	var wr: Dictionary = Walk.walk(w, defs, route, to7 / Sim.TICK)
	route = route.slice(wr.at) + route.slice(0, wr.at)
	print("WARM %.1f game hours in %.1f s; %s; %s" % [to7 / 3600.0, _ms(t) / 1000.0, Walk.census(w), _mem()])
	Sim.PROF.clear()
	Sim.profiling = true
	var Tier3 = load("res://sim/systems/tier3.gd")
	Tier3.PROF.clear()
	Tier3.profiling = true
	wr = Walk.walk(w, defs, route, int(hours * 720), true)
	route = route.slice(wr.at) + route.slice(0, wr.at)
	_report("PLAY", wr, hours)
	_top("PLAY parts", 14)
	var t3keys: Array = Tier3.PROF.keys()
	t3keys.sort()
	for k in t3keys:
		var pr: Array = Tier3.PROF[k]
		print("TIER3 %s: %d, mean %.1f ms, worst %.1f ms, total %.0f ms" % [k, int(pr[0]), int(pr[1]) / 1000.0 / maxi(1, int(pr[0])), int(pr[2]) / 1000.0, int(pr[1]) / 1000.0])
	Sim.profiling = false
	Tier3.profiling = false
	# untimed to 23:50, then across midnight
	tod = w.time % 86400
	var to_late: int = (int(23.0 * 3600 + 50 * 60) - tod + 86400) % 86400
	t = Time.get_ticks_usec()
	wr = Walk.walk(w, defs, route, to_late / Sim.TICK)
	route = route.slice(wr.at) + route.slice(0, wr.at)
	print("WARM %.1f game hours in %.1f s; %s; %s" % [to_late / 3600.0, _ms(t) / 1000.0, Walk.census(w), _mem()])
	Sim.PROF.clear()
	Sim.profiling = true
	wr = Walk.walk(w, defs, route, night * 12, true)   # 0.55 (perf055a): --night N minutes from 23:50 (the day's turn spread over the night)
	_report("MIDNIGHT", wr, night / 60.0)
	_worst_minutes(wr)
	_top("MIDNIGHT parts", 24)
	Sim.profiling = false
	print("END %s; %s" % [Walk.census(w), _mem()])


func _report(tag: String, r: Dictionary, hours: float) -> void:
	var ts: Array = r.ticks
	var sorted := ts.duplicate()
	sorted.sort()
	var tot := 0
	for x in ts:
		tot += int(x)
	var n := ts.size()
	print("%s %d ticks: mean %.2f ms, p95 %.2f, p99 %.1f, worst %.1f ms; minute ticks %.1f ms; %.1f ms a real second at the design rate" % [
			tag, n, tot / 1000.0 / n, sorted[int(n * 0.95)] / 1000.0, sorted[int(n * 0.99)] / 1000.0, sorted[-1] / 1000.0,
			r.minute_us / 1000.0 / maxi(1, r.minutes), tot / 1000.0 / (hours * 12.0)])


## 0.55 (perf055a): the worst ticks of the night window, with their time of day.
func _worst_minutes(r: Dictionary) -> void:
	var ts: Array = r.ticks
	var idx := range(ts.size())
	idx.sort_custom(func(a, b): return int(ts[a]) > int(ts[b]))
	var words := PackedStringArray()
	for i in idx.slice(0, 8):
		var at: int = int(r.get("t0", 0)) + (i + 1) * Sim.TICK
		words.append("%02d:%02d %.0f" % [(at % 86400) / 3600, (at % 3600) / 60, int(ts[i]) / 1000.0])
	print("MIDNIGHT worst ticks (ms): %s" % ", ".join(words))
	var bs: Array = r.begins
	idx.sort_custom(func(a, b): return int(bs[a]) > int(bs[b]))
	words = PackedStringArray()
	for i in idx.slice(0, 8):
		var at: int = int(r.get("t0", 0)) + (i + 1) * Sim.TICK
		words.append("%02d:%02d %.0f" % [(at % 86400) / 3600, (at % 3600) / 60, int(bs[i]) / 1000.0])
	print("MIDNIGHT worst step_begin (ms, the unsliced part): %s" % ", ".join(words))


func _top(tag: String, n: int) -> void:
	var agg := {}
	for k in Sim.PROF.keys():
		var key: String = String(k)
		if key.begins_with("ai "):
			key = "ai (thinks)"
		elif key.begins_with("tier2 "):
			key = "tier2"
		agg[key] = int(agg.get(key, 0)) + int(Sim.PROF[k])
	var ks: Array = agg.keys()
	ks.sort_custom(func(x, y): return int(agg[x]) > int(agg[y]))
	var words := PackedStringArray()
	for k in ks.slice(0, n):
		words.append("%s %.0f" % [k, int(agg[k]) / 1000.0])
	print("%s (ms): %s" % [tag, ", ".join(words)])


func _save_cost(w, dir: String, what: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var st := Store.new(dir)
	var t := Time.get_ticks_usec()
	var err := st.save(w, defs, "0.52-bench")
	print("SAVE %s %.0f ms (write %.0f ms), %d bytes, %s; %s" % [what, _ms(t), st.last_write_ms, st.last_bytes, error_string(err), _mem()])


func _by_place(w) -> String:
	var Places = load("res://sim/systems/places.gd")
	var n := {}
	var alive := 0
	for e in w.living_people():
		if e.kind != "person" or not e.alive:
			continue
		alive += 1
		var h: String = Places.home_id(w, e)
		n[h] = int(n.get(h, 0)) + 1
	var lived := 0
	for p in w.map.places:
		if int(n.get(p.id, 0)) > 0:
			lived += 1
	return "%d alive, %d of %d places lived in, %d bonds" % [alive, lived, w.map.places.size(), w.bonds.size()]


func _opinions(w) -> int:
	return w.opinions.size()


func _ms(t: int) -> float:
	return (Time.get_ticks_usec() - t) / 1000.0


func _mem() -> String:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return "mem ?"
	var rss := ""
	var hwm := ""
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("VmRSS:"):
			rss = line.split(":")[1].strip_edges()
		elif line.begins_with("VmHWM:"):
			hwm = line.split(":")[1].strip_edges()
	return "rss %s (peak %s), static %.0f MB" % [rss, hwm, OS.get_static_memory_usage() / 1048576.0]
