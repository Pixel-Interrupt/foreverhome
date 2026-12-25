extends SceneTree
## 0.55 (perf055a): what the day's turn costs, part by part, on a world file (an export or a
## world dir's world.json, as bench_map052 takes). Loads it, sets the clock a tick before the
## next midnight and takes that one step with Sim's profiler on, then times the big parts' own
## pieces (Fellowship's, News's) alone on the same world. Measurement only: nothing is saved.
##
##   godot --headless --path COPY --script res://tools/prof_day055.gd -- --world FILE [--reps 1]

const Defs := preload("res://sim/defs/defs.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Clock := preload("res://sim/core/clock.gd")
const Args := preload("res://tools/args.gd")
const Lazy := preload("res://sim/core/lazy.gd")


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var path := String(args.get("world", ""))
	var r: Dictionary = Store.read_world_file(path if path.ends_with(".json") else path.path_join("world.json"), defs)
	var w = r.world
	if w == null:
		print("no world: %s" % r.error)
		quit(1)
		return
	w._defs = defs
	if args.has("night"):   # the old turn whole against the night's jobs and parts, on twins of the world at 00:00
		_night(w, defs, int(args.get("reps", "2")))
		quit(0)
		return
	if args.has("board"):   # a think's shared lists: the claims board and who farms where, each person's
		_board(w, defs)
		quit(0)
		return
	print("WORLD %d alive, %d opinions, %d bonds, %d places" % [w.living_people().size(), w.opinions.size(), w.bonds.size(), w.map.places.size()])
	for rep in int(args.get("reps", "1")):
		# the parts alone, on the world as loaded
		var people := []
		var F = Lazy.l("res://sim/systems/fellowship.gd")
		for id in w.entity_ids():
			if F._settled(w, w.entities[id]):
				people.append(w.entities[id])
		var Leanings = Lazy.l("res://sim/systems/leanings.gd")
		_t("fellowship people", func(): pass)
		_t("fellowship _friendships", func(): F._friendships(w, defs, people))
		var cen := {}
		_t("leanings census", func(): cen.merge(Leanings.census(w, defs, people)))
		_t("fellowship _hearth", func(): F._hearth(w, defs, people))
		_t("fellowship _lessons", func(): F._lessons(w, defs, people, cen))
		_t("leanings day", func(): Leanings.day(w, defs, people, cen))
		_t("fellowship provide", func(): F.provide(w, defs))
		var News = Lazy.l("res://sim/systems/news.gd")
		_t("news day", func(): News.day(w, defs))
		_t("news _evening", func(): News._evening(w, defs))
		_t("explore rumours", func(): Lazy.l("res://sim/systems/explore.gd").rumours(w, defs))
		# the whole turn
		var midnight: int = (w.time / Clock.DAY + 1) * Clock.DAY
		w.time = midnight - Sim.TICK
		Sim.PROF.clear()
		Sim.profiling = true
		var t := Time.get_ticks_usec()
		var st = Sim.step_begin(w, defs)
		var tb := Time.get_ticks_usec() - t
		Sim.step_some(w, defs, st)
		Sim.profiling = false
		var ks: Array = Sim.PROF.keys()
		ks.sort_custom(func(a, b): return int(Sim.PROF[a]) > int(Sim.PROF[b]))
		var words := PackedStringArray()
		for k in ks.slice(0, 40):
			words.append("%s %.1f" % [k, int(Sim.PROF[k]) / 1000.0])
		print("TURN step_begin %.0f ms: %s" % [tb / 1000.0, ", ".join(words)])
	quit(0)


func _t(name: String, f: Callable) -> void:
	var t := Time.get_ticks_usec()
	f.call()
	print("PART %-28s %8.1f ms" % [name, (Time.get_ticks_usec() - t) / 1000.0])


func _board(w, defs) -> void:
	var Walk = load("res://tools/snap047_walk.gd")
	var pc = w.pc_entity()
	pc.pos = Walk.HOMESTEAD
	pc.action = null
	var tod: int = w.time % 86400
	print("at %02d:%02d" % [tod / 3600, tod % 3600 / 60])
	Walk.walk(w, defs, Walk.route(w, "loop"), 720)   # an hour on, untimed
	var Claims = Lazy.l("res://sim/systems/claims.gd")
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var people: Array = w.living_people().duplicate()
	for rep in 3:
		var t := Time.get_ticks_usec()
		var nk := 0
		for e in people:
			nk += Claims.board(w, defs, e).keys.size()
		var tb := Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for e in people:
			Farming._farming(w)
		var tf := Time.get_ticks_usec() - t
		var calls := 0
		var aj := 0
		var tiers := [0, 0, 0, 0]
		t = Time.get_ticks_usec()
		for o in people:
			tiers[o.tier] += 1
			var cl = o.ai.get("claim")
			if cl is Dictionary and w.time < int(cl.get("until", 0)):
				continue
			if o.action != null or o.ai.has("commit"):
				var t1 := Time.get_ticks_usec()
				Claims.action_job(w, defs, o)
				aj += Time.get_ticks_usec() - t1
				calls += 1
		print("  action_job: %d of %d asked, %.0f us in all; tiers %s" % [calls, people.size(), aj, tiers])
		print("BOARD %d people: board %.0f us a think (%d keys in all), _farming %.0f us" % [people.size(), tb / float(people.size()), nk, tf / float(people.size())])


func _night(w, defs, reps: int) -> void:
	var Codec = load("res://sim/save/codec.gd")
	var Night = load("res://sim/systems/night.gd")
	var midnight: int = (w.time / Clock.DAY + 1) * Clock.DAY
	w.time = midnight - Sim.TICK
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	for rep in reps:
		var a = Codec.from_dict(d.duplicate(true), defs).world
		a._defs = defs
		a.time = midnight
		Sim.PROF.clear()
		Sim.profiling = true
		var t := Time.get_ticks_usec()
		Sim._day_turn(a, defs)
		var whole := Time.get_ticks_usec() - t
		Sim.profiling = false
		var b = Codec.from_dict(d.duplicate(true), defs).world
		b._defs = defs
		b.time = midnight
		Night.begin(b)
		var rows := PackedStringArray()
		var tot := 0
		var worst := 0
		for m in range(1, Night._last_minute() + 1):
			b.time = midnight + m * 60
			Sim.PROF.clear()
			Sim.profiling = true
			t = Time.get_ticks_usec()
			Night._run_minute(b, defs, m)
			var us := Time.get_ticks_usec() - t
			Sim.profiling = false
			if us < 300:
				continue
			tot += us
			worst = maxi(worst, us)
			var ks: Array = Sim.PROF.keys()
			ks.sort_custom(func(x, y): return int(Sim.PROF[x]) > int(Sim.PROF[y]))
			var parts := PackedStringArray()
			for k in ks.slice(0, 6):
				parts.append("%s %.1f" % [String(k).replace("night ", ""), int(Sim.PROF[k]) / 1000.0])
			rows.append("  %02d:%02d %6.1f ms  %s" % [m / 60, m % 60, us / 1000.0, ", ".join(parts)])
		print("NIGHT rep %d: the old turn whole %.0f ms; the night's minutes %.0f ms in all, the worst %.1f ms" % [rep, whole / 1000.0, tot / 1000.0, worst / 1000.0])
		for r in rows:
			print(r)
