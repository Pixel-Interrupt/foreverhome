extends SceneTree
## 0.46 speed in the live game (the player, with 63 people after the century: "Sleep took a good..
## twelve seconds on the phone of just a black screen", "Bit laggy with this many people in the
## homestead"). The night runs a slice at a time (the same world however it is sliced, and the
## same as stepping every tick), the tent picture draws, and the caches added for speed give
## the answers the old scans gave. tests/test_live046.py runs it.
##   godot --headless --path game --script res://tools/check_live046.gd [-- --only <name> ...]
## With the player's export in the scratchpad (EXPORT), the night and an hour of play are also
## checked on their world.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Social := preload("res://sim/systems/social.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Stances := preload("res://sim/systems/stances.gd")
const Places := preload("res://sim/systems/places.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const NightTent := preload("res://view/night_tent.gd")
const Tiers := preload("res://sim/systems/tiers.gd")

const EXPORT := "user://playtest/ex046/foreverhome-2026-11-19-day6132.json"

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in [
			# 1. the night: sliced, skipping idle ticks, the picture
			"a_night_sliced_is_the_night_in_one_go", "skipping_idle_ticks_is_stepping_every_tick", "a_rest_sliced_is_a_rest_in_one_go",
			"the_tent_under_the_stars_passes_the_night",
			"a_practice_half_hour_sliced_is_the_same", "the_screen_runs_no_long_stretch_in_one_frame",
			# 2. play: a step's turns spread over frames
			"a_step_in_slices_is_the_step",
			"the_bubble_closes_in_while_the_player_sleeps", "danger_keeps_the_bubble_open",
			# 2. the caches behind the speed
			"living_people_is_the_filter", "hostiles_is_the_filter", "the_regard_index_is_a_rebuild",
			"field_claims_are_the_scan", "a_stance_is_what_it_was", "a_burial_slot_is_the_scan",
			# The player's world (when the export is there)
			"playtest_night_sliced_and_stepped_agree"]:
		var args := OS.get_cmdline_user_args()
		if args.has("--only") and not name in args:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

## A founded world with the map's people, at `hour` on a spring day, the player tired.
func _world(hour := 22) -> World:
	var w := World.new()
	w.found(defs, 11, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.time = 4 * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	w.pc_entity().needs["rest"] = 40.0
	return w


## The world as its save sees it (the clock of the save left out).
func _text(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, "check")
	d.erase("saved_at_utc")
	d.erase("save_seq")
	return Codec.to_json(d)


## A second world, the same as `w` (through the save: a reloaded world continues exactly).
func _copy(w: World) -> World:
	var r: Dictionary = Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "check"))), defs)
	var c: World = r.world
	c._defs = defs
	return c


## Where two worlds first differ, or "".
func _diff(a: World, b: World) -> String:
	var ta := _text(a)
	var tb := _text(b)
	if ta == tb:
		return ""
	var i := 0
	while i < mini(ta.length(), tb.length()) and ta[i] == tb[i]:
		i += 1
	return "differ at %d: ...%s... vs ...%s..." % [i, ta.substr(maxi(0, i - 80), 160), tb.substr(maxi(0, i - 80), 160)]


## The night as before 0.46: every tick stepped, to max_sleep_hours and an hour.
func _night_stepped(w: World) -> void:
	var pc = w.pc_entity()
	Sim.start_sleep(w, pc, false)
	var limit: int = w.time + int(defs.config.person.max_sleep_hours * Clock.HOUR) + Clock.HOUR
	while pc.alive and pc.action != null and pc.action.type == "sleep" and w.time < limit:
		Sim.step(w, defs)


## The night as the screen runs it: begun, then a slice of `budget` microseconds at a time
## (0: a step a slice).
func _night_sliced(w: World, budget: int) -> int:
	var err := Commands.apply(w, defs, {"type": "sleep", "begin": true})
	if err != "":
		return -1
	var limit := Commands.night_limit(w, defs)
	var slices := 1
	while not Commands.rest_some(w, defs, w.pc_entity(), limit, budget):
		slices += 1
	return slices


# --- 1. the night ------------------------------------------------------------------------------

func a_night_sliced_is_the_night_in_one_go() -> String:
	var a := _world()
	var b := _copy(a)
	var err := Commands.apply(a, defs, {"type": "sleep"})
	if err != "":
		return "sleep: " + err
	var slices := _night_sliced(b, 0)
	if slices < 100:
		return "a step a slice should take many slices: %d" % slices
	if a.time - 4 * Clock.DAY - 22 * Clock.HOUR < 5 * Clock.HOUR:
		return "slept only %d s" % (a.time - 4 * Clock.DAY - 22 * Clock.HOUR)
	var d := _diff(a, b)
	if d != "":
		return "the sliced night differs: " + d
	var c := _copy(a)
	return "; ".join(Invariants.check(c, defs))


func skipping_idle_ticks_is_stepping_every_tick() -> String:
	for hour in [22, 13]:   # a night, and a nap by day (people about, walking)
		var a := _world(hour)
		var b := _copy(a)
		if hour == 13:
			Commands.apply(a, defs, {"type": "sleep", "hours": 2.0})
			var pc = b.pc_entity()
			Sim.start_sleep(b, pc, false)
			pc.action["until"] = b.time + 2 * Clock.HOUR
			var limit: int = b.time + int(defs.config.person.max_sleep_hours * Clock.HOUR) + Clock.HOUR
			while pc.alive and pc.action != null and pc.action.type == "sleep" and b.time < limit:
				Sim.step(b, defs)
		else:
			Commands.apply(a, defs, {"type": "sleep"})
			_night_stepped(b)
		var d := _diff(a, b)
		if d != "":
			return "at %d:00, the night skipping idle ticks differs from stepping each: %s" % [hour, d]
	return ""


func a_rest_sliced_is_a_rest_in_one_go() -> String:
	var a := _world(15)
	var b := _copy(a)
	var err := Commands.apply(a, defs, {"type": "relax", "hours": 1.0})
	if err != "":
		return "relax: " + err
	if Commands.apply(b, defs, {"type": "relax", "hours": 1.0, "begin": true}) != "":
		return "relax begin"
	var pc = b.pc_entity()
	var n := 0
	while not Commands.rest_some(b, defs, pc, int(pc.action.until), 0):
		n += 1
	if n < 10:
		return "a step a slice: %d slices" % n
	if a.pc_entity().moodlets.filter(func(m): return String(m.get("why", "")) == "a quiet rest").is_empty():
		return "the quiet rest's moodlet"
	return _diff(a, b)


## Playtest: "Lag when flipping last card in Right Remedy minigame... always the last one": the
## round's end ran half an hour of the world in one frame. The screen now runs it a slice a
## frame (Commands.advance_some); the same world as Sim.run.
func a_practice_half_hour_sliced_is_the_same() -> String:
	var a := _world(14)
	a.pc_entity().needs["rest"] = 90.0
	var b := _copy(a)
	Sim.run(a, defs, 30 * 60)
	var end: int = b.time + 30 * 60
	var slices := 1
	while not Commands.advance_some(b, defs, end, 0):
		slices += 1
	if slices < 30:
		return "a step a slice should take many slices: %d" % slices
	return _diff(a, b)


## The bubble's minute spread over frames: a step begun and its turns taken a few at a time
## (one a slice here) is the step taken whole. By day, people about; an afternoon.
func a_step_in_slices_is_the_step() -> String:
	for hour in [10, 22]:
		var a := _world(hour)
		a.pc_entity().needs["rest"] = 90.0
		var b := _copy(a)
		Sim.run(a, defs, Clock.HOUR)
		var end: int = b.time + Clock.HOUR
		var slices := 0
		while b.time < end:
			Sim.skip_idle(b, end)
			var st = Sim.step_begin(b, defs)
			while not Sim.step_some(b, defs, st, 0):
				slices += 1
		if slices < 100:
			return "a turn a slice should take many slices: %d" % slices
		var d := _diff(a, b)
		if d != "":
			return "at %d:00 an hour in slices differs: %s" % [hour, d]
	return ""


## The screen asks the world for nothing longer than a frame's worth at a time: the practice
## round's half hour goes through the sliced advance (main.gd's source says so).
func the_screen_runs_no_long_stretch_in_one_frame() -> String:
	var src := FileAccess.get_file_as_string("res://view/main.gd")
	if src.find('{"type": "advance", "seconds": PRACTICE_MINUTES') >= 0:
		return "the practice round still advances in one go"
	if src.count('"type": "advance"') != 0:
		return "main.gd still advances the world in one go somewhere"
	if src.find("Sim.step_some(world, defs, _step") < 0:
		return "the frame's ticks are not run a slice at a time"
	if src.find("Commands.advance_some(world, defs, int(_busy.end), NIGHT_SLICE_USEC)") < 0:
		return "the sliced advance is not run from _process"
	return ""


## The picture: drawn at every stage of the night (onto an Image-backed recorder), the sky
## darkest in the small hours and pale at dawn, the moon from east to west.
class Recorder extends RefCounted:
	var rects := 0
	func draw_rect(_r: Rect2, _c: Color, _filled := true, _w := -1.0, _aa := false) -> void:
		rects += 1

func the_tent_under_the_stars_passes_the_night() -> String:
	var r := Recorder.new()
	for p in [0.0, 0.3, 0.6, 0.9, 1.0]:
		var before := r.rects
		NightTent.draw(r, Vector2(411, 888), 1.7, p)
		if r.rects - before < 80:
			return "at %.1f the picture drew only %d cells" % [p, r.rects - before]
	var mid := NightTent.sky(0.5)
	var dawn := NightTent.sky(1.0)
	if not (dawn.get_luminance() > mid.get_luminance() + 0.1):
		return "dawn should be paler than the small hours: %s vs %s" % [dawn, mid]
	if NightTent.sky(0.0).get_luminance() <= mid.get_luminance():
		return "the evening sky should darken into the night"
	return ""


func _tier1(w: World) -> Array:
	return _people_scan(w).filter(func(e): return e.tier == 1 and e.id != w.pc)


func the_bubble_closes_in_while_the_player_sleeps() -> String:
	var w := _world()
	w.checks = true   # every tier move checked (Invariants)
	Sim.run(w, defs, 60)   # (the tiers settle: the far villages' people go to their own)
	var near := _tier1(w)
	if near.size() < 2:
		return "the map's people should start near: %d" % near.size()
	Sim.start_sleep(w, w.pc_entity(), false)
	Sim.run(w, defs, 60)
	if not _tier1(w).is_empty():
		return "asleep, the bubble should close in: %s still near" % [_tier1(w).map(func(e): return e.name)]
	var err := Commands.apply(w, defs, {"type": "sleep"})   # the rest of the night
	if err != "" or w.pc_entity().action != null:
		return "the night: '%s' %s" % [err, w.pc_entity().action]
	Sim.run(w, defs, 60)
	var back := _tier1(w)
	if back.size() < near.size():
		return "awake, everyone near should be back: %d of %d" % [back.size(), near.size()]
	return "; ".join(Invariants.check(w, defs))


func danger_keeps_the_bubble_open() -> String:
	var w := _world()
	Sim.run(w, defs, 60)
	var near := _tier1(w)
	var pc = w.pc_entity()
	var wolf = null
	for id in defs.ids("animals"):
		if bool(defs.get_def("animals", id).get("hostile", false)):
			wolf = id
			break
	if wolf == null:
		return "no hostile animal in the data"
	var a = load("res://sim/systems/animals.gd").spawn_at(w, defs, wolf, pc.pos + Vector2i(20, 0))
	a.hostile = true
	Sim.start_sleep(w, pc, false)
	if Tiers.closed_in(w, defs, pc):
		return "a wolf 20 tiles off should keep it open"
	Sim.run(w, defs, 60)
	return "" if _tier1(w).size() == near.size() else "people demoted with a wolf about: %d of %d near" % [_tier1(w).size(), near.size()]


# --- 2. the caches -----------------------------------------------------------------------------

func _people_scan(w: World) -> Array:
	var out := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive:
			out.append(e)
	return out


func living_people_is_the_filter() -> String:
	var w := _world(10)
	if w.living_people() != _people_scan(w):
		return "at the start"
	var first: Array = w.living_people()
	if not is_same(first, w.living_people()):
		return "kept between calls while nothing changes"
	var victim = _people_scan(w)[2]
	victim.alive = false
	if w.living_people() != _people_scan(w) or w.living_people().has(victim):
		return "a death"
	victim.alive = true
	if w.living_people() != _people_scan(w):
		return "back (as the raised are)"
	var e := Entity.new()
	e.id = w.new_id()
	e.name = "Newcomer"
	w.add(e)
	if w.living_people() != _people_scan(w) or not w.living_people().has(e):
		return "an arrival"
	e.kind = "animal"
	if w.living_people() != _people_scan(w):
		return "a kind changed"
	w.entities.erase(e.id)
	if w.living_people() != _people_scan(w):
		return "a removal"
	Sim.run(w, defs, 2 * Clock.HOUR)
	return "" if w.living_people() == _people_scan(w) else "after two hours"


func hostiles_is_the_filter() -> String:
	var w := _world(10)
	var scan := func() -> Array:
		var out := []
		for id in w.entity_ids():
			if w.entities[id].hostile:
				out.append(w.entities[id])
		return out
	if w.hostiles() != scan.call():
		return "at the start"
	var p = _people_scan(w)[1]
	p.hostile = true
	if w.hostiles() != scan.call() or not w.hostiles().has(p):
		return "turned hostile"
	p.hostile = true
	p.hostile = false
	return "" if w.hostiles() == scan.call() else "back"


## The index as built from scratch (the cache forgotten).
func _fresh_index(w: World, respect: float) -> Dictionary:
	Standing._index_at = [-1, -1]
	Standing._built_respect = NAN
	return Standing._regard_index(w, respect).duplicate(true)


func the_regard_index_is_a_rebuild() -> String:
	var w := _world(10)
	var c: Dictionary = defs.get_def("needs", "esteem").change
	var respect := float(c.respect_at)
	var people := _people_scan(w)
	var steps := [
		func(): pass,
		func(): Social.shift(w, people[0].id, people[1].id, 7.0),
		func(): w.opinions[Vector2i(people[2].id, people[0].id)] = 90.0,   # a direct write, as the checks do
		func(): w.opinions.erase(w.opinions.keys()[0]),
		func():   # the same values in another order (the sums run in order)
			var k = w.opinions.keys()[0]
			var v = w.opinions[k]
			w.opinions.erase(k)
			w.opinions[k] = v,
		func(): people[3].alive = false,
		func(): Social.drift(w, defs),
	]
	for i in steps.size():
		steps[i].call()
		w.time += 60
		var cached: Dictionary = Standing._regard_index(w, respect).duplicate(true)
		var fresh := _fresh_index(w, respect)
		if cached != fresh:
			return "after step %d the kept index differs from a rebuild" % i
		w.time += 60
		var again: Dictionary = Standing._regard_index(w, respect).duplicate(true)
		if again != fresh:
			return "after step %d, a moment on, unchanged: differs" % i
	return ""


func field_claims_are_the_scan() -> String:
	var w := _world(10)
	var fields: Array = []
	for s in w.structures:
		if Farming.is_field(defs, s):
			fields.append(s)
	if fields.is_empty():
		var at := Places.area(w, "homestead").get_center() + Vector2i(4, 4)
		fields.append(w.add_structure(defs, "field", at))
		fields.append(w.add_structure(defs, "field", at + Vector2i(2, 0)))
	var people := _people_scan(w)
	for i in people.size():   # some at fields, some on other goals
		if i % 2 == 0 and people[i].id != w.pc:
			people[i].ai["goal"] = "farm"
			people[i].ai["farm_field"] = int(fields[i % fields.size()].id)
	people[0].alive = false
	var farming := Farming._farming(w)
	for e in people:
		for f in fields:
			if Farming._claimed_by_another(w, e, f) != Farming._claimed_by_another(w, e, f, farming):
				return "%s at field %d" % [e.name, int(f.id)]
	return ""


func a_stance_is_what_it_was() -> String:
	var w := _world(10)
	for e in _people_scan(w):
		var s := Stances.method_scores(defs, e)
		if Stances._best_of(s) != Stances.best_method(defs, e):
			return e.name
		var p := Stances.preferred(w, defs, e)
		if String(p.method) != Stances.best_method(defs, e):
			return "%s: preferred's method" % e.name
	return ""


## Graves.ground_slot's planned tiles, gathered once, answer as open_tile did slot by slot.
func a_burial_slot_is_the_scan() -> String:
	var w := _world(10)
	var Graves = load("res://sim/systems/graves.gd")
	var place := "homestead"
	for k in 8:
		var fast: Vector2i = Graves.ground_slot(w, defs, place)
		var pe = w.entities.get(int(w.place_ids.get(place, -1)))
		if not pe.ai.has("graves_at"):
			return "no burial ground at home"
		var slow := Vector2i(-1, -1)
		for p in Graves.slots(pe):   # (0.48: the ground's slots in the order they fill)
			if slow.x < 0 and Graves.open_tile(w, defs, p):
				slow = p
		if fast != slow:
			return "slot %d: %s vs %s" % [k, fast, slow]
		if fast.x < 0:
			break
		if k % 2 == 0:
			load("res://sim/systems/building.gd").place(w, defs, "grave_marker" if defs.has("structures", "grave_marker") else Graves.markers(defs)[0], fast, w.pc)
		else:
			w.add_structure(defs, Graves.markers(defs)[0], fast)
	return ""


# --- the player's world -----------------------------------------------------------------------------

func playtest_night_sliced_and_stepped_agree() -> String:
	if not FileAccess.file_exists(EXPORT):
		print("  (the player's export is not here: skipped)")
		return ""
	var r := Store.read_world_file(EXPORT, defs)
	if r.world == null:
		return "the export: " + r.error
	var a: World = r.world
	a._defs = defs
	a.time += 8 * Clock.HOUR - a.time % Clock.HOUR   # (13:40 -> about 21:00: no need to run the evening)
	a.time -= a.time % Sim.TICK
	a.pc_entity().needs["rest"] = 40.0
	var b := _copy(a)
	var t0 := Time.get_ticks_usec()
	var slices := _night_sliced(a, 12000)
	var sliced_s := (Time.get_ticks_usec() - t0) / 1e6
	t0 = Time.get_ticks_usec()
	_night_stepped(b)
	var stepped_s := (Time.get_ticks_usec() - t0) / 1e6
	print("  the player's night: sliced (12 ms slices, %d of them) %.1f s, stepped every tick %.1f s" % [slices, sliced_s, stepped_s])
	return _diff(a, b)
