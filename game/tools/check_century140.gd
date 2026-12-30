extends SceneTree
## 1.4 (century_once): the long run, once, for everything it can show. One world with its land strained
## far past full is run `--years` on (20 before a build goes on the phone, 100 before a public release):
## villages still lived in, every invariant, the land healed, and what a person's day costs. Then the world
## as it stands is saved, loaded, and played on, its size and times told. (It took the place of three
## centuries: check_skip's, check_margin050's, and check_price050's.) tests/test_century140.py runs it.
##   godot --headless --path game --script res://tools/check_century140.gd -- --years 20 [--keep <dir>]
## `--keep`: the world is saved there every ten years, and a run that finds one goes on from it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Codec := preload("res://sim/save/codec.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Years := preload("res://sim/systems/years.gd")

const SEED := 11
const STRAINED := 200.0        # (full is about 36)
const PERSON_DAY_MS := 90.0    # the day step's cost a person-day (check_skip's guard until 1.4): what a far village costs the phone
const SAVE_MB := 24.0          # a world's save as text
const LOAD_S := 60.0           # read, checked, and ready, on a loaded PC
const PLAY_HOURS := 24

var defs: Defs
var failed := 0


func _arg(name: String, other: String) -> String:
	var a := OS.get_cmdline_user_args()
	return a[a.find(name) + 1] if a.has(name) and a.find(name) + 1 < a.size() else other


func _initialize() -> void:
	defs = Defs.new()
	defs.load_dir("res://data")
	var years := int(_arg("--years", "20"))
	var keep := _arg("--keep", "")
	var found := _start(keep, years)
	var w: World = found[0]
	var done: int = found[1]
	var year := Clock.year_days(defs.config.calendar)
	var t := {"ms": 0, "lived": 0, "lean": 0, "bad": PackedStringArray()}
	while done < years:
		var n := mini(10 - done % 10, years - done)
		var t0 := Time.get_ticks_msec()
		Chronicle.run_days(w, defs, n * year, func(d):
			t.lived += w.living_people().filter(func(o): return o.kind == "person").size()
			if d % 15 == 0 and Years.word(defs, Years.z_now(w)) == "lean":
				t.lean += 1
			if d % 60 == 59 and t.bad.is_empty():
				t.bad = Invariants.check(w, defs))
		t.ms += Time.get_ticks_msec() - t0
		done += n
		print("  year %d: %s alive, %d s so far" % [done, _by_place(w), t.ms / 1000])
		if keep != "":
			_write(keep.path_join("year_%03d.json" % done), Codec.to_json(Codec.to_dict(w, defs, "century")))
	_say("the_world_holds_together", "" if t.bad.is_empty() else "%s" % t.bad)
	var by := _by_place(w)
	var lived_in: int = by.keys().filter(func(k): return int(by[k]) >= 2).size()
	print("  %d lean half-months" % t.lean)
	_say("villages_are_still_lived_in", "" if lived_in >= 2 else "only %d with two or more people (%s)" % [lived_in, by])
	var sore := PackedStringArray()
	for pl in w.map.places:
		if Strain.severity(w, defs, String(pl.id)) > 0.0:
			sore.append("%s %.1f" % [pl.id, Strain.strain_of(w, String(pl.id))])
	_say("the_land_healed", ", ".join(sore))
	if t.lived > 0:
		var per := float(t.ms) / float(t.lived)
		print("  %.1f ms a person-day over %d" % [per, t.lived])
		_say("a_persons_day_is_cheap", "" if per <= PERSON_DAY_MS else "%.1f ms a person-day (at most %.0f)" % [per, PERSON_DAY_MS])
	Skip.finish(w, defs, years)
	_say("it_saves_loads_and_plays_on", _played_on(w))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _say(name: String, msg: String) -> void:
	print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
	if msg != "":
		failed += 1


## [the world, the years it has had]: the furthest one kept, else a new one, its land strained and its dead by it.
func _start(keep: String, years: int) -> Array:
	if keep != "":
		DirAccess.make_dir_recursive_absolute(keep)
		for n in range(years, 0, -1):
			var at := keep.path_join("year_%03d.json" % n)
			if FileAccess.file_exists(at):
				var r := Codec.from_dict(JSON.parse_string(FileAccess.get_file_as_string(at)), defs)
				if r.world != null:
					r.world.skipping = true
					print("  going on from year %d" % n)
					return [r.world, n]
	var w := World.new()
	w.found(defs, SEED, "2026-01-01T00:00:00Z")
	_buried(w, "brackenford", 6)
	for place in ["homestead", "brackenford"]:
		w.entities[int(w.place_ids[place])].ai["strain"] = int(round(STRAINED * 1000.0))
	Skip.begin(w, defs)
	return [w, 0]


func _buried(w: World, place: String, n: int) -> void:
	var kind := ""
	for id in defs.ids("structures"):
		if bool(defs.get_def("structures", id).get("grave", false)):
			kind = id
			break
	var area: Rect2i = Places.area(w, place)
	for k in 120:
		var p := Vector2i(area.end.x + 2 + k % 6, area.position.y + k / 6)
		if n == 0:
			return
		if not w.map.walkable(p) or w.structure_at(p) != null or Strain.place_at(w, defs, p) != place:
			continue
		var dead := Entity.new()
		dead.id = w.new_id()
		dead.kind = "person"
		dead.name = "Old %d" % n
		dead.alive = false
		dead.born = 0
		w.add(dead)
		var g: Dictionary = w.add_structure(defs, kind, p)
		g["of"] = dead.id
		dead.ai["grave"] = int(g.id)
		n -= 1


func _by_place(w: World) -> Dictionary:
	var by := {}
	for e in w.living_people():
		if e.kind == "person":
			var h := Places.home_id(w, e)
			if h != "" and not Places.is_group_home(h):
				by[h] = int(by.get(h, 0)) + 1
	return by


## Saved, loaded, and a day played by whoever arrives.
func _played_on(w: World) -> String:
	var t0 := Time.get_ticks_msec()
	var text := Codec.to_json(Codec.to_dict(w, defs, "century"))
	var t1 := Time.get_ticks_msec()
	var r := Codec.from_dict(JSON.parse_string(text), defs)
	var t2 := Time.get_ticks_msec()
	if r.world == null:
		return "it doesn't load: %s" % r.error
	if not r.problems.is_empty():
		return "loaded with problems: %s" % [r.problems.slice(0, 5)]
	var mb := text.length() / 1048576.0
	var on: World = r.world
	on.checks = true
	for h in PLAY_HOURS:
		if not on.pc_entity().alive:
			break
		Commands.apply(on, defs, {"type": "wait", "hours": 1})
	var bad := Invariants.check(on, defs)
	print("  its save: %.1f MB, written in %.1f s, loaded in %.1f s; a day played in %.1f s; %d events, %d obituaries" % [mb, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0,
			(Time.get_ticks_msec() - t2) / 1000.0, on.events.size(), on.obituaries.size()])
	if not bad.is_empty():
		return "after a day's play: %s" % bad
	if on.time <= w.time:
		return "time didn't pass"
	if mb > SAVE_MB:
		return "the save is %.1f MB (at most %.0f)" % [mb, SAVE_MB]
	return "" if (t2 - t1) / 1000.0 <= LOAD_S else "it took %.1f s to load" % ((t2 - t1) / 1000.0)


func _write(at: String, text: String) -> void:
	var f := FileAccess.open(at + ".tmp", FileAccess.WRITE)
	f.store_string(text)
	f.close()
	DirAccess.rename_absolute(at + ".tmp", at)
