extends SceneTree
## 0.80: what the first crossing east costs on the designer's world, and what the land found there
## looks like: (a) the crossing's time by stage, (b) each built village's people from its founding,
## through the founding days, at arrival and after more days, with why people went (deaths by cause,
## moves, exodus), (c) the same at another FOLK_MOST, and the cost of live play once there.
##   godot --headless --path game --script res://tools/measure_worlds080.gd -- --playtest /abs/world.json
##       [--folk 8] [--days 30] [--after 30] [--live-hours 24] [--every 5]
## `--after` days pass by the day step (as a frozen map would) after arrival; `--live-hours` game
## hours of the full simulation with the player standing at the edge they came in by, timed.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Places := preload("res://sim/systems/places.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const V := "0.80.0-measure"

var defs: Defs
var every := 5
var _day_ms := []
var _last_ms := 0
var _build_at := 0
var prof := false


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var playtest := String(args.get("playtest", ""))
	if playtest == "":
		print("--playtest <world.json> is needed")
		quit(1)
		return
	Atlas.folk_most = int(args.get("folk", Atlas.FOLK_MOST))
	Atlas.build_days = int(args.get("days", Atlas.BUILD_DAYS))
	Atlas.far_div = float(args.get("div", Atlas.far_div))
	var at_village := String(args.get("at", ""))
	every = maxi(1, int(args.get("every", 5)))
	prof = args.has("prof")
	Chronicle.profiling = prof
	var after := int(args.get("after", 0))
	var live_hours := int(args.get("live-hours", 0))
	var dir := ProjectSettings.globalize_path("user://measure_worlds080")
	_rm(dir)
	var st := Store.new(dir)
	Store.write_text(dir.path_join("world.json"), FileAccess.get_file_as_string(playtest))
	var t0 := Time.get_ticks_msec()
	var l := st.load_world(defs)
	if l.world == null:
		print("didn't load: %s" % l.fatal)
		quit(1)
		return
	var w: World = l.world
	print("loaded in %d ms: day %d (%s), map %s; FOLK_MOST %d, BUILD_DAYS %d" % [Time.get_ticks_msec() - t0, Clock.day(w.time) + 1, _season(w), w.cell, Atlas.folk_most, Atlas.build_days])
	var to := Atlas.neighbour(w.atlas, String(w.cell), Atlas.EAST)
	print("map %s's villages (summary -> wish):" % to)
	var ws := Atlas.wishes(defs, w.atlas, to)
	var vs: Array = w.atlas.maps[to].villages
	for i in vs.size():
		print("  %s %s: %d people, food %d -> folk %d, food x%.2f" % [vs[i].name, vs[i].kind, int(vs[i].people), int(vs[i].food), int(ws[i].folk), float(ws[i].food)])
	var shift := int(args.get("shift", 0))
	if shift > 0:
		w.time += shift * Clock.DAY   # (the clock moved on untold: the crossing's land is founded in another season)
		print("the clock moved on %d days to day %d (%s)" % [shift, Clock.day(w.time) + 1, _season(w)])
	# (a) the crossing, by stage
	_to_east_edge(w)
	Atlas.watch = _watch
	var stages := {}
	var first_of := func(stage, _i, _n):
		if not stages.has(stage):
			stages[stage] = Time.get_ticks_msec()
			if stage == "build":
				_build_at = Time.get_ticks_msec()
	t0 = Time.get_ticks_msec()
	_last_ms = t0
	var r := Atlas.cross(st, w, defs, Atlas.EAST, V, first_of)
	var cross_ms := Time.get_ticks_msec() - t0
	Atlas.watch = Callable()
	if String(r.get("error", "")) != "":
		print("crossing: %s" % r.error)
		quit(1)
		return
	var marks := PackedStringArray()
	var was := t0
	for k in ["freeze", "build", "catch_up", "arrive"]:
		if stages.has(k):
			marks.append("%s->%d" % [k, int(stages[k]) - was])
			was = int(stages[k])
	marks.append("end->%d" % (Time.get_ticks_msec() - was))
	var sorted := _day_ms.duplicate()
	sorted.sort()
	print("CROSSING %d ms (%d days): %s; a day: first %d ms, median %d ms, most %d ms" % [cross_ms, int(r.days), ", ".join(marks),
			int(_day_ms[0]) if not _day_ms.is_empty() else 0, int(sorted[sorted.size() / 2]) if not sorted.is_empty() else 0, int(sorted.back()) if not sorted.is_empty() else 0])
	var w2: World = r.world
	_counts(w2, "ARRIVAL")
	_why(w2, 0, "founding days")
	var since := w2.events.size()
	var mark := int(w2.time)
	# live play there
	if at_village != "":
		for p in w2.map.places:
			if Villages.name_of(w2, String(p.id)).to_lower() == at_village.to_lower():
				w2.pc_entity().pos = Atlas.open_near(w2, Places.area(w2, String(p.id)).get_center())
				w2.pc_entity().action = null
				print("the player stands in %s at %s" % [at_village, w2.pc_entity().pos])
	if live_hours > 0:
		Sim.run(w2, defs, 5 * 60)
		print("  (%d in tier 1 after five minutes, at %02d:00)" % [_tier1(w2), Clock.hour(w2.time)])
		var hours := []
		for h in live_hours:
			var ht := Time.get_ticks_usec()
			Sim.run(w2, defs, Clock.HOUR)
			hours.append((Time.get_ticks_usec() - ht) / 1000.0)
		var hs := hours.duplicate()
		hs.sort()
		var total := 0.0
		for x in hours:
			total += x
		print("  each hour (ms): %s" % ", ".join(hours.map(func(x): return "%.0f" % x)))
		print("LIVE %d game hours: %.0f ms in all, %.0f ms an hour (median %.0f, most %.0f); %d living, %d in tier 1" % [live_hours, total, total / live_hours, hs[hs.size() / 2], hs.back(), w2.living_people().size(), _tier1(w2)])
		_counts(w2, "AFTER LIVE")
	if after > 0:
		var from := int(w2.time)
		Atlas.catch_up_begin(w2, defs)
		var at := Time.get_ticks_msec()
		for d in after:
			Chronicle.day(w2, defs)
			if (d + 1) % every == 0:
				_counts(w2, "  +%d days" % (d + 1), true)
		Atlas.catch_up_end(w2, defs, from + after * Clock.DAY, from, after)
		print("AFTER %d days by the day step: %d ms" % [after, Time.get_ticks_msec() - at])
		_counts(w2, "AFTER %d DAYS" % after)
	_why(w2, since, "after arrival")
	print("from arrival day %d to day %d" % [Clock.day(mark) + 1, Clock.day(w2.time) + 1])
	quit(0)


func _watch(w, stage: String, day: int) -> void:
	var now := Time.get_ticks_msec()
	if stage == "catch_up":
		_day_ms.append(now - _last_ms)
	_last_ms = now
	if stage == "begin":
		print("BUILT in %d ms (mapgen, found, arrivals, catch_up_begin)" % (now - _build_at))
		_counts(w, "FOUNDED (day %d, %s)" % [Clock.day(w.time) + 1, _season(w)])
		Chronicle.PROF.clear()
	elif prof and (day == 1 or day == Atlas.build_days):
		_prof("day %d" % day if day == 1 else "days 2-%d" % day)
	elif day % every == 0:
		_counts(w, "  day %d" % day, true)
	_last_ms = Time.get_ticks_msec()


func _prof(head: String) -> void:
	var ks: Array = Chronicle.PROF.keys()
	ks.sort_custom(func(a, b): return int(Chronicle.PROF[a]) > int(Chronicle.PROF[b]))
	var parts := PackedStringArray()
	for k in ks.slice(0, 14):
		parts.append("%s %.0f" % [k, int(Chronicle.PROF[k]) / 1000.0])
	print("PROF %s (ms): %s" % [head, ", ".join(parts)])
	Chronicle.PROF.clear()


func _season(w) -> String:
	var cal: Dictionary = defs.config.calendar
	return String(cal.seasons[(Clock.day(w.time) / int(cal.season_days)) % cal.seasons.size()])


## Each made village's people and days of food a head; with `short`, one line.
func _counts(w, head: String, short := false) -> void:
	var per_day: float = Chronicle._per_person_day(defs)
	var ids: Array = w.made_kinds.keys()
	ids.sort()
	var parts := PackedStringArray()
	var total := 0
	for p in ids:
		if not w.place_ids.has(String(p)):
			continue
		var fd: Dictionary = Places.food_days(w, defs, String(p), per_day)
		total += int(fd.people)
		parts.append(("%s %d" % [Villages.name_of(w, String(p)), fd.people]) + ("" if short else " (%.0f d food)" % float(fd.days)))
	print("%s: %d in villages, %d living: %s" % [head, total, w.living_people().size(), ", ".join(parts)])


## Why people went: deaths by cause, moves, exodus, from event `from` on.
func _why(w, from: int, what: String) -> void:
	var tally := {}
	for i in range(from, w.events.size()):
		var ev = w.events[i]
		match String(ev.kind):
			"died":
				var k := "died:" + String(ev.data.get("cause", "?"))
				tally[k] = int(tally.get(k, 0)) + 1
			"moved", "exodus", "left_home", "left_quarter":
				tally[ev.kind] = int(tally.get(ev.kind, 0)) + ev.who.size()
			"born", "came_of_age", "migrant_joined", "moved_in", "joined":
				tally[ev.kind] = int(tally.get(ev.kind, 0)) + 1
	print("WHY (%s; %d events, %d purged): %s" % [what, w.events.size() - from, w.events_purged, tally])


func _tier1(w) -> int:
	var n := 0
	for e in w.living_people():
		if e.tier == 1:
			n += 1
	return n


func _to_east_edge(w) -> void:
	var pc = w.pc_entity()
	var at := Vector2i(w.map.width - 1, w.map.height / 3)
	for i in 400:
		for s in [1, -1]:
			var p: Vector2i = at + Vector2i(0, 1) * i * s
			if p.y >= 0 and p.y < w.map.height and w.map.walkable(p) and w.structure_at(p) == null:
				pc.pos = p
				pc.action = null
				return


func _rm(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	for sub in DirAccess.get_directories_at(d):
		_rm(d.path_join(sub))
