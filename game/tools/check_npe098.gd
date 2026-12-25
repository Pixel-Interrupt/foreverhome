extends SceneTree
## 0.98 (npe_switch): "Try as a new player" on the files (sim/save/trial.gd). The real world's folder
## goes aside whole and comes back byte for byte; a trial goes to trials/<n>/ with its logs (and its
## Arena matches); a trial from inside a trial never touches the kept world; never two worlds aside;
## the trials are capped; a switch killed half-way is finished on the next start; a move that fails
## changes nothing. Worked in a scratch folder under user://npe098_check (the real user://world is
## never touched). tests/test_npe098.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or
## "FAILED n". `-- --only <name> ...`.
## 0.98 (oak_lantern, the designer's option B): an oaksinger sings a lantern-staff from a living tree
## and the tree stands; the staff builds a sung glow-lantern; any glow-lantern is woken by song (about
## three days' light, from the singer's rest, any season, not while it shines long already); a
## villager oaksinger wakes a glow-lantern of home at dusk (the bubble and the hourly tier).

const Trial := preload("res://sim/save/trial.gd")
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Places := preload("res://sim/systems/places.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

var root_dir := ""
var defs: Defs


func _initialize() -> void:
	root_dir = ProjectSettings.globalize_path("user://npe098_check")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	if only.has("--only"):
		only.erase("--only")
	for name in ["the_world_goes_aside_whole", "back_restores_it_byte_for_byte", "a_trial_from_a_trial_keeps_the_kept_world",
			"never_two_worlds_aside", "trials_are_capped_the_kept_world_never", "a_switch_killed_half_way_is_finished",
			"a_move_that_fails_changes_nothing", "an_empty_trial_goes_back_too",
			"a_lantern_staff_leaves_the_tree_standing", "the_staff_wants_a_living_tree_in_the_growing_months",
			"the_staff_builds_a_sung_glow_lantern", "the_waking_song_lights_a_glow_lantern", "a_villager_sings_home_s_lantern_awake"]:
		if only.size() > 0 and not name in only:
			continue
		_wipe_tree(root_dir.path_join(name))
		var r = call(name, root_dir.path_join(name))
		var msg: String = r if r is String else "no answer (a script error)"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	_wipe_tree(root_dir)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- a phone's files, in small ----------------------------------------------------------------------

func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## A real world's folder (the live map, its triple's prev, the atlas, a frozen map, an import backup),
## the Arena's log, and Godot's logs, under `base`. The world folder's path.
func _phone(base: String) -> String:
	var w := base.path_join("world")
	_put(w.path_join("world.json"), "{\"format\": 99, \"who\": \"the real one\", \"save_seq\": 4242}")
	_put(w.path_join("world.prev.json"), "{\"format\": 99, \"save_seq\": 4241}")
	_put(w.path_join("atlas.json"), "{\"atlas\": 1}")
	_put(w.path_join("maps/1_1.json"), "{\"map\": \"east\"}")
	_put(w.path_join("backups/before-import-x.json"), "{}")
	_put(base.path_join("arena/matches.jsonl"), "{\"match\": \"real\"}\n")
	_put(base.path_join("logs/godot.log"), "the real world's log\n")
	return w


## Every file under `dir`: relative path -> md5.
func _sums(dir: String, rel := "") -> Dictionary:
	var out := {}
	var d := DirAccess.open(dir.path_join(rel))
	if d == null:
		return out
	d.include_hidden = true
	for f in d.get_files():
		out[rel.path_join(f)] = FileAccess.get_md5(dir.path_join(rel).path_join(f))
	for sub in d.get_directories():
		out.merge(_sums(dir, rel.path_join(sub)))
	return out


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _wipe_tree(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	d.include_hidden = true
	for f in d.get_files():
		DirAccess.remove_absolute(dir.path_join(f))
	for sub in d.get_directories():
		_wipe_tree(dir.path_join(sub))
	DirAccess.remove_absolute(dir)


# --- scenarios -----------------------------------------------------------------------------------

func the_world_goes_aside_whole(base: String) -> String:
	var w := _phone(base)
	var before := _sums(w)
	if Trial.active(w):
		return "a trial before any switch"
	var why := Trial.begin(w)
	if why != "":
		return "begin refused: " + why
	if not Trial.active(w):
		return "no trial after begin"
	if DirAccess.dir_exists_absolute(w) and not _sums(w).is_empty():
		return "the world folder isn't empty for the first start: %s" % _sums(w)
	if _sums(base.path_join(Trial.KEPT)) != before:
		return "the kept world differs from the world: %s vs %s" % [_sums(base.path_join(Trial.KEPT)), before]
	if _text(base.path_join("kept_arena/matches.jsonl")) != "{\"match\": \"real\"}\n" or DirAccess.dir_exists_absolute(base.path_join("arena")):
		return "the real world's Arena log wasn't kept apart"
	if not FileAccess.file_exists(base.path_join(Trial.NOW)) or Trial.pending(w):
		return "the trial's begin isn't written down, or the journal is left"
	return ""


func back_restores_it_byte_for_byte(base: String) -> String:
	var w := _phone(base)
	var before := _sums(w)
	Trial.begin(w)
	# the trial plays: a world founded and saved, an Arena match, the log written to
	_put(w.path_join("world.json"), "{\"who\": \"a trial\"}")
	_put(w.path_join("maps/0_1.json"), "{\"map\": \"trial\"}")
	_put(base.path_join("arena/matches.jsonl"), "{\"match\": \"trial\"}\n")
	_put(base.path_join("logs/godot.log"), "the real world's log\nTRIAL: a trial start\n")
	var why := Trial.back(w)
	if why != "":
		return "back refused: " + why
	if Trial.active(w) or Trial.pending(w) or FileAccess.file_exists(base.path_join(Trial.NOW)):
		return "still a trial (or a journal) after going back"
	if _sums(w) != before:
		return "the world came back changed: %s vs %s" % [_sums(w), before]
	if _text(base.path_join("arena/matches.jsonl")) != "{\"match\": \"real\"}\n":
		return "the real Arena log didn't come back"
	var t := base.path_join("trials/1")
	if _text(t.path_join("world/world.json")) != "{\"who\": \"a trial\"}" or _text(t.path_join("world/maps/0_1.json")) == "":
		return "the trial's world isn't in trials/1: %s" % _sums(t)
	if _text(t.path_join("arena/matches.jsonl")) != "{\"match\": \"trial\"}\n":
		return "the trial's Arena matches aren't kept with it"
	if not "TRIAL: a trial start" in _text(t.path_join("logs/godot.log")):
		return "the trial's log wasn't copied into trials/1/logs"
	var meta = JSON.parse_string(_text(t.path_join("trial.json")))
	if typeof(meta) != TYPE_DICTIONARY or int(meta.get("trial", 0)) != 1 or int(meta.get("ended", 0)) <= 0:
		return "trials/1/trial.json: %s" % _text(t.path_join("trial.json"))
	if _text(base.path_join("logs/godot.log")) == "":
		return "the live log was moved, not copied"
	return ""


func a_trial_from_a_trial_keeps_the_kept_world(base: String) -> String:
	var w := _phone(base)
	var before := _sums(w)
	Trial.begin(w)
	_put(w.path_join("world.json"), "{\"who\": \"trial one\"}")
	var why := Trial.begin(w)
	if why != "":
		return "a second trial refused: " + why
	if _sums(base.path_join(Trial.KEPT)) != before:
		return "the kept world changed"
	if _text(base.path_join("trials/1/world/world.json")) != "{\"who\": \"trial one\"}":
		return "the first trial wasn't put aside"
	if DirAccess.dir_exists_absolute(w) and not _sums(w).is_empty():
		return "the world folder isn't empty for the second first start"
	_put(w.path_join("world.json"), "{\"who\": \"trial two\"}")
	why = Trial.back(w)
	if why != "" or _sums(w) != before:
		return "back after two trials: %s %s" % [why, _sums(w)]
	if _text(base.path_join("trials/2/world/world.json")) != "{\"who\": \"trial two\"}":
		return "the second trial isn't trials/2"
	return ""


func never_two_worlds_aside(base: String) -> String:
	var w := _phone(base)
	var before := _sums(w)
	Trial.begin(w)
	# a stray real-looking world where the kept one is must never be landed on: a move onto it refuses
	_put(base.path_join("stray/world.json"), "{\"who\": \"stray\"}")
	if Trial._step(Trial.base_of(w), ["stray", Trial.KEPT]) != ERR_ALREADY_EXISTS:
		return "a move onto the kept world wasn't refused"
	if _sums(base.path_join(Trial.KEPT)) != before:
		return "the kept world changed"
	# with no world of its own kept (its files gone), back moves nothing
	var w2 := _phone(base.path_join("other"))
	Trial.begin(w2)
	for f in ["world.json", "world.prev.json"]:
		DirAccess.remove_absolute(base.path_join("other/kept_world").path_join(f))
	_put(w2.path_join("world.json"), "{\"who\": \"trial\"}")
	if Trial.back(w2) == "" or _text(w2.path_join("world.json")) != "{\"who\": \"trial\"}":
		return "back went ahead with no kept world"
	# beginning with no world at all moves nothing
	var w3 := base.path_join("bare/world")
	DirAccess.make_dir_recursive_absolute(w3)
	if Trial.begin(w3) == "" or Trial.active(w3):
		return "a trial began with no world to keep"
	return ""


func trials_are_capped_the_kept_world_never(base: String) -> String:
	var w := _phone(base)
	var before := _sums(w)
	Trial.begin(w)
	for i in Trial.KEEP + 3:
		_put(w.path_join("world.json"), "{\"who\": \"trial %d\"}" % (i + 1))
		var why := Trial.begin(w)
		if why != "":
			return "trial %d refused: %s" % [i + 2, why]
	var t := Trial.trials(w)
	if t.size() != Trial.KEEP or int(t[-1]) != Trial.KEEP + 3 or int(t[0]) != 4:
		return "kept trials %s" % [t]
	if _text(base.path_join("trials/%d/world/world.json" % (Trial.KEEP + 3))) != "{\"who\": \"trial %d\"}" % (Trial.KEEP + 3):
		return "the newest trial isn't the newest kept"
	if _sums(base.path_join(Trial.KEPT)) != before:
		return "the kept world changed while trials were let go"
	if Trial.back(w) != "" or _sums(w) != before:
		return "the world didn't come back whole after the cap"
	return ""


func a_switch_killed_half_way_is_finished(base: String) -> String:
	var b := Trial.base_of(base.path_join("world"))
	# (1) killed going back, after the trial was moved and before the kept world was: finished forward
	var w := _phone(base)
	var before := _sums(w)
	Trial.begin(w)
	_put(w.path_join("world.json"), "{\"who\": \"a trial\"}")
	var steps := [["world", "trials/1/world"], ["arena", "trials/1/arena"], [Trial.KEPT, "world"], [Trial.KEPT_ARENA, "arena"]]
	Trial._write(b.path_join(Trial.JOURNAL), JSON.stringify({"op": "back", "steps": steps}))
	Trial._step(b, steps[0])
	if DirAccess.dir_exists_absolute(w):
		return "(setup) the world folder is still there"
	var did := Trial.recover(w)
	if did == "" or Trial.pending(w) or Trial.active(w):
		return "recover: %s; pending %s, active %s" % [did, Trial.pending(w), Trial.active(w)]
	if _sums(w) != before or _text(b.path_join("trials/1/world/world.json")) != "{\"who\": \"a trial\"}":
		return "after recovering, the world %s" % _sums(w)
	# (2) killed beginning, journal written and nothing moved: finished forward, the world kept whole
	Trial._write(b.path_join(Trial.JOURNAL), JSON.stringify({"op": "begin", "steps": [["world", Trial.KEPT], ["arena", Trial.KEPT_ARENA]]}))
	Trial.recover(w)
	if not Trial.active(w) or _sums(b.path_join(Trial.KEPT)) != before or Trial.pending(w):
		return "a begin killed before its first move wasn't finished"
	# (3) the next start made the world folder again (empty) before the journal was read: let go
	Trial._write(b.path_join(Trial.JOURNAL), JSON.stringify({"op": "back", "steps": [["world", "trials/2/world"], [Trial.KEPT, "world"], [Trial.KEPT_ARENA, "arena"]]}))
	DirAccess.make_dir_recursive_absolute(w)
	DirAccess.make_dir_recursive_absolute(b.path_join("trials/2/world"))
	Trial.recover(w)
	if Trial.active(w) or _sums(w) != before:
		return "an empty world folder blocked the way back: %s" % _sums(w)
	# (4) an unreadable journal is set aside, never acted on
	_put(b.path_join(Trial.JOURNAL), "not json")
	Trial.recover(w)
	if Trial.pending(w) or not FileAccess.file_exists(b.path_join(Trial.JOURNAL + ".bad")) or _sums(w) != before:
		return "an unreadable journal"
	return ""


func a_move_that_fails_changes_nothing(base: String) -> String:
	var w := _phone(base)
	var before := _sums(w)
	var b := Trial.base_of(w)
	_put(b.path_join("blocked/x.txt"), "in the way")
	var why := Trial._run(b, "begin", [["world", Trial.KEPT], ["arena", "blocked"]])
	if why == "" or Trial.pending(w) or Trial.active(w) or _sums(w) != before:
		return "a failed second move: %s, pending %s, active %s, world %s" % [why, Trial.pending(w), Trial.active(w), _sums(w)]
	# an old kept Arena folder in the way: refused before anything moves
	DirAccess.make_dir_recursive_absolute(b.path_join(Trial.KEPT_ARENA))
	if Trial.begin(w) == "" or Trial.active(w) or _sums(w) != before:
		return "began with a kept Arena folder in the way"
	return ""


func an_empty_trial_goes_back_too(base: String) -> String:
	# back from the title before any trial world was founded: the empty folder goes too
	var w := _phone(base)
	var before := _sums(w)
	Trial.begin(w)
	DirAccess.make_dir_recursive_absolute(w)   # (Store makes the folder when the game starts)
	var why := Trial.back(w)
	if why != "" or Trial.active(w) or _sums(w) != before:
		return "%s %s" % [why, _sums(w)]
	return ""


# --- 0.98 (oak_lantern) --------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = 2 * Clock.DAY + 9 * Clock.HOUR   # spring, by day
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	return w


func _singer(e, level := 2.0) -> void:
	e.skills[Oaksong.SKILL] = level
	for k in e.needs:
		e.needs[k] = 100.0


func _run(w: World, seconds: int) -> void:
	var stop := w.time + seconds
	while w.time < stop:
		Sim.step(w, defs)


## A living tree near `from` with open ground beside it: [where to stand, the tree].
func _tree(w: World, from: Vector2i) -> Array:
	for r in range(1, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t := from + Vector2i(dx, dy)
				if not w.map.in_bounds(t) or w.map.terrain_at(t) != "forest" or w.structure_at(t) != null or w.built_over(t):
					continue
				if ["fell_timber", "cut_poles", "chop_firewood"].any(func(pid): return Work.depleted(w, t, pid)):
					continue
				for off in Work.AROUND:
					var q: Vector2i = t + off
					if off != Vector2i.ZERO and w.map.in_bounds(q) and w.map.walkable(q) and w.structure_at(q) == null and not w.built_over(q):
						return [q, Oaksong.tree_beside(w, defs, q)]
	return [Vector2i(-1, -1), Vector2i(-1, -1)]


## A `type` set down on open ground near `near` (nothing round it), or {}.
func _set_down(w: World, type: String, near: Vector2i) -> Dictionary:
	for r in range(0, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var at := near + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) != r or Building.placement_problem(w, defs, type, at) != "":
					continue
				var clear := true
				for oy in range(-2, 3):
					for ox in range(-2, 3):
						var p := at + Vector2i(ox, oy)
						if w.structure_at(p) != null or not w.map.walkable(p):
							clear = false
				if clear:
					return w.add_structure(defs, type, at, 0.0)
	return {}


func _last(w: World, kind: String) -> Dictionary:
	for i in range(w.events.size() - 1, -1, -1):
		if String(w.events[i].kind) == kind:
			return w.events[i]
	return {}


func _problems(w: World) -> String:
	var bad: Array = Array(Invariants.check(w, defs))
	return "" if bad.is_empty() else "invariants: %s" % [bad.slice(0, 3)]


func a_lantern_staff_leaves_the_tree_standing(_dir: String) -> String:
	var w := _world()
	var pc = w.pc_entity()
	_singer(pc, 1.0)
	var a: Rect2i = Places.area(w, Places.home_id(w, pc))
	var bt: Array = _tree(w, a.position + a.size / 2)
	if bt[0].x < 0:
		return "no tree"
	pc.pos = bt[0]
	var t: Vector2i = bt[1]
	var place := Strain.place_of(w, defs, pc)
	var s0 := Strain.strain_of(w, place) if place != "" else 0.0
	var why := Commands.apply(w, defs, {"type": "work", "process": "sing_lantern_staff", "repeat": false})
	if why != "":
		return "refused: %s" % why
	_run(w, 65 * 60)
	if Inventory.count(pc.inventory, "lantern_staff") != 1:
		return "no lantern-staff: %s" % [pc.inventory]
	if w.map.terrain_at(t) != "forest" or w.structure_at(t) != null:
		return "the tree didn't stand: %s, %s" % [w.map.terrain_at(t), w.structure_at(t)]
	if Oaksong.tree_beside(w, defs, pc.pos) != t:
		return "the tree is no longer a living tree to sing from"
	if absf((100.0 - float(pc.needs.rest)) - 10.0) > 6.0:
		return "the song's price: rest %.1f (data 10, and an hour's own tiring)" % float(pc.needs.rest)
	if place != "" and Strain.strain_of(w, place) <= s0:
		return "the land not strained"
	var ev := _last(w, "made")
	if ev.is_empty() or String(ev.data.get("process", "")) != "sing_lantern_staff" or ev.data.has("tree"):
		return "the made event: %s" % [ev]
	# the Cast tab reckons it a song, and the made line says nothing of a sapling
	var EventText = load("res://view/event_text.gd")
	var line: String = EventText.line(ev, w, defs)
	if line.contains("sapling"):
		return "the event's words: %s" % line
	return _problems(w)


func the_staff_wants_a_living_tree_in_the_growing_months(_dir: String) -> String:
	var w := _world()
	var pc = w.pc_entity()
	var d: Dictionary = defs.get_def("processes", "sing_lantern_staff")
	if not d.get("requires", {}).get("taught", false) or not d.get("sings_tree", false) or not d.get("tree_stands", false):
		return "the data: %s" % [d]
	if Work.check(w, defs, pc, "sing_lantern_staff").why == "":
		return "sung without Oaksinging"
	_singer(pc, 1.0)
	var bt: Array = _tree(w, pc.pos)
	pc.pos = bt[0]
	if Work.check(w, defs, pc, "sing_lantern_staff").why != "":
		return "refused beside a tree in spring: %s" % Work.check(w, defs, pc, "sing_lantern_staff").why
	w.time = int(defs.config.calendar.season_days) * 3 * Clock.DAY + 2 * Clock.DAY + 9 * Clock.HOUR   # winter
	if Work.check(w, defs, pc, "sing_lantern_staff").why == "":
		return "sung in winter"
	return ""


func the_staff_builds_a_sung_glow_lantern(_dir: String) -> String:
	var d: Dictionary = defs.get_def("structures", "sung_lantern")
	var g: Dictionary = defs.get_def("structures", "glow_lantern")
	if d.is_empty() or not d.get("lamp", false) or not d.get("burns", {}).get("magic", false):
		return "the sung lantern isn't a glow-lantern: %s" % [d]
	if d.build.inputs.filter(func(x): return String(x.item) == "lantern_staff").is_empty():
		return "it isn't built from a lantern-staff: %s" % [d.build]
	if float(d.burns.fuel_per_hour) != float(g.burns.fuel_per_hour) or float(d.light_scale) != float(g.light_scale):
		return "it shines unlike a glow-lantern"
	var w := _world()
	var s := _set_down(w, "sung_lantern", w.pc_entity().pos)
	if s.is_empty() or not Oaksong.is_glow(defs, s) or Fire.lit(s):
		return "set down: %s" % [s]
	if not Places.lamps(w, defs, Places.area(w, "homestead")).filter(func(x): return int(x.id) == int(s.id)).is_empty():
		return "the household feeds it wood"
	return ""


func the_waking_song_lights_a_glow_lantern(_dir: String) -> String:
	for type in ["sung_lantern", "glow_lantern"]:
		var w := _world()
		w.time = int(defs.config.calendar.season_days) * 3 * Clock.DAY + 2 * Clock.DAY + 14 * Clock.HOUR   # winter: the waking song wants no tree
		var pc = w.pc_entity()
		var s := _set_down(w, type, pc.pos)
		if s.is_empty():
			return "no ground for %s" % type
		if Work.check(w, defs, pc, Oaksong.WAKE).why == "":
			return "woken without Oaksinging"
		_singer(pc, 1.0)
		pc.action = null
		pc.pos = Vector2i(int(s.pos[0]), int(s.pos[1])) + Vector2i(4, 0)
		if Work.check(w, defs, pc, Oaksong.WAKE).why != Oaksong.NOT_BESIDE:
			return "away from it: %s" % Work.check(w, defs, pc, Oaksong.WAKE).why
		pc.pos = Places.beside(w, defs, s, Vector2i(int(s.pos[0]), int(s.pos[1])) + Vector2i(-2, 0))
		var rest := float(pc.needs.rest)
		var why := Commands.apply(w, defs, {"type": "work", "process": Oaksong.WAKE, "repeat": false})
		if why != "":
			return "%s: refused in winter: %s" % [type, why]
		_run(w, 20 * 60)
		var hours := Fire.hours_left(defs, s)
		if not Fire.lit(s) or absf(hours - 72.0) > 1.0:
			return "%s: woken to %.1f hours (data 72)" % [type, hours]
		var ev := _last(w, "lantern_charged")
		if ev.is_empty() or not ev.data.has("song") or int(ev.who[0]) != pc.id:
			return "%s: the event %s" % [type, ev]
		if absf((rest - float(pc.needs.rest)) - 15.0) > 5.0:
			return "%s: the price %.1f rest (data 15)" % [type, rest - float(pc.needs.rest)]
		var EventText = load("res://view/event_text.gd")
		if not EventText.line(ev, w, defs).contains("sang the glow-lantern awake"):
			return "the words: %s" % EventText.line(ev, w, defs)
		if not Work.check(w, defs, pc, Oaksong.WAKE).why.begins_with("It shines already"):
			return "%s: sung awake again at once: %s" % [type, Work.check(w, defs, pc, Oaksong.WAKE).why]
		s["fuel"] = 0.25 * 30.0   # 30 hours left: under half a waking's
		if Work.check(w, defs, pc, Oaksong.WAKE).why != "":
			return "%s: refused with 30 hours left: %s" % [type, Work.check(w, defs, pc, Oaksong.WAKE).why]
		pc.needs["rest"] = 20.0
		if not Work.check(w, defs, pc, Oaksong.WAKE).why.begins_with("Too worn"):
			return "worn out, still sung: %s" % Work.check(w, defs, pc, Oaksong.WAKE).why
		var p := _problems(w)
		if p != "":
			return p
	return ""


func a_villager_sings_home_s_lantern_awake(_dir: String) -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var mates: Array = Places.members(w, home).filter(func(o): return o.id != pc.id and o.kind == "person")
	if mates.is_empty():
		return "nobody at home"
	var v = mates[0]
	for o in w.living_people():
		if o.id != pc.id and o.id != v.id:
			o.skills.erase(Oaksong.SKILL)
	_singer(v, 2.0)
	var a: Rect2i = Places.area(w, home)
	var s := _set_down(w, "glow_lantern", a.position + a.size / 2)
	if s.is_empty() or not a.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
		return "no ground at home"
	# by day, nothing to wake
	if Oaksong.lantern_to_wake(w, defs, v, a) != null:
		return "woken by day"
	if Oaksong.lantern_to_wake(w, defs, pc, a) != null:
		return "the player's done for them"
	# dusk: the singer goes and sings it awake
	var dl: Array = Clock.daylight_hours(w.time, defs.config.calendar)
	w.time = (w.time / Clock.DAY) * Clock.DAY + int((float(dl[1]) - 1.0) * Clock.HOUR)
	if Oaksong.lantern_to_wake(w, defs, v, a) == null:
		return "not wanted at dusk"
	for k in 12:
		for o in w.living_people():
			for n in o.needs:
				if n != "rest":
					o.needs[n] = maxf(float(o.needs[n]), 90.0)
		_run(w, 15 * 60)
		if Fire.lit(s):
			break
	if not Fire.lit(s):
		return "not woken by dusk's end (goal %s, action %s)" % [v.ai.get("goal", ""), v.action]
	var ev := _last(w, "lantern_charged")
	if ev.is_empty() or int(ev.who[0]) != v.id or not ev.data.has("song"):
		return "the event: %s" % [ev]
	if float(v.needs.rest) > 95.0:
		return "no price paid"
	if Oaksong.lantern_to_wake(w, defs, v, a) != null:
		return "wanted again once shining"
	# away (the hourly tier): at once, beside it
	s["fuel"] = 0.0
	w.index_structures(defs)
	var h := Oaksong.wake_away(w, defs, v, a)
	if h <= 0.0 or not Fire.lit(s) or not Fire.touches(defs, s, v.pos):
		return "away: %.2f h, lit %s" % [h, Fire.lit(s)]
	# one who doesn't know the song never does
	s["fuel"] = 0.0
	v.skills.erase(Oaksong.SKILL)
	if Oaksong.lantern_to_wake(w, defs, v, a) != null:
		return "woken without the song"
	return _problems(w)
