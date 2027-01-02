extends SceneTree
## 1.7 (village_stutter, what_not_to_simulate; the designer: "getting a fair amount of stutter in" two
## villages, and of what needn't be worked out at all, "yep, do all seven along with my three"): what ran for
## every village in one instant is a village a minute, or every few days, and nothing of it is left out or done
## twice. tests/test_spread170.py runs it. (The draw once in seven days: check_culture078; the ways between
## villages: check_ways150; the snares: check_lines130; the picture: check_mapprep079.)
##   godot --headless --path game --script res://tools/check_spread170.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Night := preload("res://sim/systems/night.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Projects := preload("res://sim/systems/projects.gd")
const Places := preload("res://sim/systems/places.gd")
const DayLog := preload("res://view/day_log.gd")

const CHECKS := ["every_village_hears_twice_a_week", "the_land_is_looked_over_every_few_days", "a_village_a_minute_at_seven",
		"a_villages_ways_weekly", "a_project_a_village_is_all_of_them", "the_day_log_in_pieces_says_the_same"]

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var failed := 0
	for name in CHECKS:
		if args.has("--only") and not name in args:
			continue
		var t0 := Time.get_ticks_msec()
		var got = call(name)
		var msg: String = got if got is String else "it stopped part way"   # (a script error returns nothing)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> Variant:
	return Walk.world(defs, "fresh")


func _pe(w, pid: String):
	return w.entities.get(int(w.place_ids.get(pid, -1)))


func every_village_hears_twice_a_week():
	var w = _world()
	for k in w.map.places.size():
		for start in [0, 3, 12]:
			var n := 0
			for d in 7:
				w.time = (start + d) * Clock.DAY
				n += 1 if Explore.told_tonight(w, k) else 0
			if n != 2:
				return "the %d-th village heard on %d nights of the seven from day %d" % [k, n, start]
	return ""


## Asked every morning, the land is looked over on the first and the third after; a village that stops asking has it
## forgotten in the night, one that goes on has it done again there; a new season doesn't wait.
func the_land_is_looked_over_every_few_days():
	var w = _world()
	var pid := "hermitage"
	var area: Rect2i = Places.area(w, pid)
	w.time = 20 * Clock.DAY + 7 * Clock.HOUR
	var first: float = Rounds.forage_kept(w, defs, area, pid)
	if absf(first - Rounds.forage(w, defs, area, pid)) > 0.001:
		return "what is kept (%.4f) is not what the land gives (%.4f)" % [first, Rounds.forage(w, defs, area, pid)]
	var day0 := int(_pe(w, pid).ai[Rounds.FORAGE][0])
	w.time += Clock.DAY
	Rounds.forage_kept(w, defs, area, pid)
	if int(_pe(w, pid).ai[Rounds.FORAGE][0]) != day0:
		return "looked over again the next morning"
	w.time = (day0 + Rounds.FORAGE_DAYS) * Clock.DAY + 2 * Clock.HOUR
	Rounds.forage_night(w, defs, pid)
	if int(_pe(w, pid).ai.get(Rounds.FORAGE, [0])[0]) != day0 + Rounds.FORAGE_DAYS:
		return "asked of lately, and not looked over again in the night"
	w.time += Rounds.FORAGE_DAYS * Clock.DAY
	Rounds.forage_night(w, defs, pid)
	if _pe(w, pid).ai.has(Rounds.FORAGE):
		return "nobody asked since, and still it was looked over"
	while Clock.season(w.time, defs.config.calendar) == Clock.season(w.time + Clock.DAY, defs.config.calendar):
		w.time += Clock.DAY
	Rounds.forage_kept(w, defs, area, pid)
	var d := int(_pe(w, pid).ai[Rounds.FORAGE][0])
	w.time += Clock.DAY
	Rounds.forage_kept(w, defs, area, pid)
	if int(_pe(w, pid).ai[Rounds.FORAGE][0]) != d + 1:
		return "the season turned, and the old one's pickings were kept"
	return ""


## Lived through, every carrier's morning is at their village's own minute after seven and none before; the villages
## that sent somebody are found by the events.
func a_village_a_minute_at_seven():
	var w = _world()
	var at := {}   # the village's place in the map's order -> its minute
	for i in w.map.places.size():
		at[String(w.map.places[i].id)] = i + 1
	var mine: String = Places.home_id(w, w.pc_entity())
	var n := 0
	for d in 6:
		var day: int = Clock.day(w.time) + 1
		Sim.run(w, defs, day * Clock.DAY + 6 * Clock.HOUR + 55 * 60 - w.time)
		var n0: int = w.events.size()
		Sim.run(w, defs, 65 * 60)
		for ev in w.events.slice(n0):
			if ev.kind != "round_set":
				continue
			var c = w.entities.get(int(ev.who[0]))
			var from := String(c.ai.get("round", {}).get("from", "")) if c != null else ""
			if from == "" or from == mine or not at.has(from):
				continue
			n += 1
			var m := int(ev.t % Clock.DAY) / 60 - 7 * 60
			if m != int(at[from]):
				return "%s's carrier set out at %d minutes past seven, not its own %d" % [from, m, int(at[from])]
	print("  %d set out in six mornings" % n)
	return "" if n > 0 else "nobody set out in six mornings: nothing was tested"


## Each village's ways are worked out once in seven nights, on its own night, sooner when who lives there changes.
func a_villages_ways_weekly():
	var w = _world()
	Sim.run(w, defs, 9 * Clock.DAY)
	var was := {}
	var did := {}
	for p in w.map.places:
		was[String(p.id)] = int(_pe(w, String(p.id)).ai.get(Bent.DAY, -1))
	for d in 7:
		var folk := {}
		for pid in was:
			folk[pid] = int(_pe(w, pid).ai.get(Bent.BY, -1))
		Sim.run(w, defs, Clock.DAY)
		for pid in was:
			var now := int(_pe(w, pid).ai.get(Bent.DAY, -1))
			if now != int(was[pid]):
				did[pid] = did.get(pid, []) + [[now, folk[pid] != int(_pe(w, pid).ai.get(Bent.BY, -1))]]
				was[pid] = now
	for pid in did:
		var plain: Array = did[pid].filter(func(r): return not r[1])
		if plain.size() > 1:
			return "%s: worked out on days %s, its people the same" % [pid, plain]
	for pid in was:
		if not Bent._people(w, pid).is_empty() and not did.has(pid):
			return "%s was never worked out in seven nights" % pid
	print("  %s" % [did])
	return ""


## The villages' projects one after another by name are what all at once gives.
func a_project_a_village_is_all_of_them():
	var w = _world()
	Sim.run(w, defs, 3 * Clock.DAY)
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	var a = Codec.from_dict(d.duplicate(true), defs).world
	var b = Codec.from_dict(d.duplicate(true), defs).world
	a._defs = defs
	b._defs = defs
	Projects.day(a, defs)
	for p in b.map.places:
		Projects.day(b, defs, String(p.id))
	if Walk.digest(a, defs) != Walk.digest(b, defs):
		return "the world came out otherwise a village at a time"
	var job: Array = Night.BY_PLACE[0]
	for i in w.map.places.size():
		if int(job[1]) + i % int(job[2]) >= int(Night.BY_PLACE[1][1]) and String(job[0]) == "project":
			return "a project's minute runs into the lines'"
	return ""


## The day's lines made a piece a look are those made at once.
func the_day_log_in_pieces_says_the_same():
	var w = _world()
	var whole := DayLog.new()
	var bits := DayLog.new()
	bits.spread = true
	var want := []
	var got := []
	var looks := 0
	for m in range(0, 50 * 60, 10):   # (fifty hours, a look each ten minutes)
		Sim.run(w, defs, 600)
		want.append_array(whole.tick(w, defs))
		var out: Array = bits.tick(w, defs)
		if not out.is_empty():
			got.append_array(out)
		elif not bits._job.is_empty():
			looks += 1
	if want.is_empty() or looks < 2 * DayLog.villages(w).size():
		return "%d lines, in %d looks: not in pieces" % [want.size(), looks]
	var ids := func(ls: Array) -> Array: return ls.map(func(l): return [l.d, l.p])
	if ids.call(want) != ids.call(got):
		return "the lines are not the same ones: %s and %s" % [ids.call(want), ids.call(got)]
	for i in want.size():
		# (the stores are read at a village's own look, some minutes on: only what happened must agree)
		for k in ["ns", "nc", "gn", "rk", "rs", "gs", "bo", "di", "bu", "cr", "ro", "ri", "rv", "s"]:
			if want[i].get(k) != got[i].get(k):
				return "%s, day %d: %s is %s in pieces, %s at once" % [want[i].p, int(want[i].d), k, got[i].get(k), want[i].get(k)]
	return ""
