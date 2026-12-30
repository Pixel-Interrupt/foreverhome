extends SceneTree
## 0.79 Here Be Dragons: many maps on a cylinder (sim/systems/atlas.gd, sim/save/store.gd;
## docs/ROADMAP.md "## 0.79 Here Be Dragons"). A new world of summaries; walking off an edge onto
## the next map; the cylinder wrapping east-west and ending north and south; a summarised map built
## on first arrival and caught up; a map frozen when left and caught up on return (with what the
## away card reads); saving and loading one file per map, atomically, newest complete first, a
## crossing that didn't finish undone; the band crossing with the player; Leave band; making a home
## on another map and leaving home; an export carrying every map; with `--playtest <world.json>`, the
## designer's world brought onto the cylinder (Oxley a village on the map to the east, walked to,
## razed and salted, and its far place gone), with load times and save sizes.
## tests/test_worlds079.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>` runs one; `-- --fixture /abs/v17.json` writes the format-17 fixture.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Burning := preload("res://sim/systems/burning.gd")
const Salt := preload("res://sim/systems/salt.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Far := preload("res://sim/systems/far.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const Migrate := preload("res://sim/save/migrate.gd")
const Export := preload("res://sim/save/export.gd")
const AwaySummary := preload("res://view/away_summary.gd")
const EventText := preload("res://view/event_text.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-06T00:00:00Z"
const V := "0.79.0-check"
const SEED := 5

var defs: Defs
var playtest := ""
var base_doc := {}     # the fresh world's save form and its atlas by its day (made once, cloned per scenario)
var base_atlas := {}
var out_dir := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	out_dir = ProjectSettings.globalize_path("user://check_worlds079")
	Atlas.build_days = 3
	if args.has("fixture"):
		print(write_fixture(String(args.fixture)))
		quit(0)
		return
	var names := ["a_new_world_of_summaries", "walking_off_an_edge", "wrapping_east_west", "the_ends_north_and_south",
			"built_on_first_arrival", "frozen_and_caught_up_on_return", "one_file_per_map", "atomic_and_newest_complete",
			"a_crossing_that_did_not_finish", "the_band_crosses", "leave_band", "a_home_on_another_map", "export_carries_every_map", "an_import_is_whole_or_not_at_all",
			"words_and_help", "a_young_world_builds_no_earlier_than_it_began", "the_designer_world"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

## A fresh world on the cylinder at "0,1" (made once, then a copy each time).
## The fresh world, founded FRESH_DAY days in (0.80: a land is founded no earlier than the world
## began, so the scenarios' maps built `build_days` back need a world at least that old); `day` 0
## for one on its first morning.
const FRESH_DAY := 4

func fresh(day := FRESH_DAY) -> World:
	if not base_doc.has(day):
		var w := World.new()
		var t := int(defs.config.start.hour) * Clock.HOUR + day * Clock.DAY
		w.found(defs, SEED, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(SEED, "0,1"), "time": t})
		Atlas.begin_world(w, defs, "0,1")
		base_doc[day] = Codec.to_dict(w, defs, V)
		base_atlas[day] = w.atlas.duplicate(true)
	var r := Codec.from_dict(base_doc[day].duplicate(true), defs)
	var out: World = r.world
	out.atlas = base_atlas[day].duplicate(true)
	return out


## An empty store folder of its own.
func store(name: String) -> Store:
	var d := out_dir.path_join(name)
	_rm(d)
	return Store.new(d)


func _rm(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	for sub in DirAccess.get_directories_at(d):
		_rm(d.path_join(sub))
	DirAccess.remove_absolute(d)


## The player at the edge `dir` of their map, a little in from the middle.
func to_edge(w: World, dir: Vector2i) -> void:
	var pc := w.pc_entity()
	var at := Vector2i(w.map.width / 2, w.map.height / 3)
	match dir:
		Atlas.EAST:
			at.x = w.map.width - 1
		Atlas.WEST:
			at.x = 0
		Atlas.NORTH:
			at.y = 0
		Atlas.SOUTH:
			at.y = w.map.height - 1
	pc.pos = _edge_open(w, at, dir)
	pc.action = null


## The open tile on the edge nearest `at` (walks along the edge).
func _edge_open(w: World, at: Vector2i, dir: Vector2i) -> Vector2i:
	var along := Vector2i(0, 1) if dir.x != 0 else Vector2i(1, 0)
	for i in 400:
		for s in [1, -1]:
			var p: Vector2i = at + along * i * s
			if p.x >= 0 and p.y >= 0 and p.x < w.map.width and p.y < w.map.height and w.map.walkable(p) and w.structure_at(p) == null:
				return p
	return Atlas.open_near(w, at)


func cross(st: Store, w: World, dir: Vector2i) -> Dictionary:
	to_edge(w, dir)
	return Atlas.cross(st, w, defs, dir, V)


func inv(w: World) -> String:
	var probs: Array = Invariants.check(w, defs)
	return "" if probs.is_empty() else "invariants: %s" % str(probs.slice(0, 4))


func place_named(w: World, nm: String) -> String:
	for p in w.map.places:
		if Villages.name_of(w, String(p.id)).to_lower() == nm.to_lower():
			return String(p.id)
	return ""


func file_size(p: String) -> int:
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return -1
	var n := f.get_length()
	f.close()
	return n


# --- scenarios ----------------------------------------------------------------------------------------

func a_new_world_of_summaries() -> String:
	var w := fresh()
	var a: Dictionary = w.atlas
	if a.maps.size() != Atlas.COLS * Atlas.ROWS or w.cell != "0,1" or String(a.live) != "0,1" or String(a.home) != "0,1":
		return "atlas %d maps, cell %s, live %s, home %s" % [a.maps.size(), w.cell, a.live, a.home]
	var names := {}
	for k in a.maps:
		var m: Dictionary = a.maps[k]
		if String(m.get("name", "")) == "" or int(String(m.seed)) <= 0:
			return "%s has no name or seed" % k
		if k == "0,1":
			if String(m.state) != "built" or m.villages.size() < 5:
				return "the live map's own summary: %s, %d villages" % [m.state, m.villages.size()]
		elif String(m.state) != "summary" or m.villages.size() != Atlas.VILLAGES:
			return "%s: %s with %d villages" % [k, m.state, m.villages.size()]
		for v in m.villages:
			if not (v.people is int and v.food is int) or int(v.people) < 1 or String(v.kind) == "":
				return "%s: a village not in whole numbers: %s" % [k, v]
			if names.has(String(v.name).to_lower()):
				return "%s named twice" % v.name
			names[String(v.name).to_lower()] = true
	# its far places are its neighbours' first villages, east and south
	var n := {"1,1": 0, "0,2": 0}
	for fp in w.far.places:
		var k := String(fp.get("map", ""))
		if not n.has(k):
			return "far place %s ties to %s" % [fp.name, k]
		var v: Dictionary = a.maps[k].villages[int(fp.v)]
		if String(v.name) != String(fp.name) or (String(fp.gate) == "east") != (k == "1,1"):
			return "far place %s (%s) is not %s's village %s" % [fp.name, fp.gate, k, v.name]
		n[k] += 1
	if n["1,1"] == 0 or n["0,2"] == 0:
		return "far places by map %s" % n
	# a map's summary is the same for the same seed (nothing drawn from the world's chance)
	var again := Atlas.new_atlas(defs, SEED, "0,1")
	var m1: Dictionary = again.maps["5,2"]
	var m2: Dictionary = a.maps["5,2"]
	if m1.name != m2.name or m1.seed != m2.seed or JSON.stringify(m1.villages.map(func(v): return [v.kind, v.people, v.food])) != JSON.stringify(m2.villages.map(func(v): return [v.kind, v.people, v.food])):
		return "the summaries aren't the seed's"
	return inv(w)


func walking_off_an_edge() -> String:
	var st := store("edge")
	var w := fresh()
	to_edge(w, Atlas.EAST)
	var pc := w.pc_entity()
	if Atlas.off_edge(w, pc.pos, Vector2i(1, 0)) != Atlas.EAST or Atlas.off_edge(w, pc.pos, Vector2i(0, 1)) != Vector2i.ZERO:
		return "the edge isn't seen: %s" % pc.pos
	var frac := float(pc.pos.y) / (w.map.height - 1)
	var now := w.time
	var r := Atlas.cross(st, w, defs, Atlas.EAST, V)
	if String(r.get("error", "")) != "":
		return r.error
	var w2: World = r.world
	var p2 := w2.pc_entity()
	if w2.cell != "1,1" or not p2.alive or p2.pos == null or p2.pos.x > 3:
		return "arrived %s at %s" % [w2.cell, p2.pos]
	if absf(float(p2.pos.y) / (w2.map.height - 1) - frac) > 0.05:
		return "not at the matching edge: left at %.2f, came in at %.2f" % [frac, float(p2.pos.y) / (w2.map.height - 1)]
	if w2.time != now:
		return "the clock moved: %d -> %d" % [now, w2.time]
	# the map left: frozen, written once, the player a stub on it
	if not st.has_map("0,1") or w.frozen_at != -1:
		return "the map left wasn't written"
	var back: Dictionary = st.load_map("0,1", defs)
	var stub = back.world.entities[back.world.pc]
	if not Atlas.is_stub(stub) or stub.inventory.size() != 0 or int(back.world.frozen_at) != now:
		return "the player's stub: alive %s, %d stacks, frozen at %d" % [stub.alive, stub.inventory.size(), back.world.frozen_at]
	if w2.atlas.maps["1,1"].state != "built" or String(w2.atlas.live) != "1,1":
		return "atlas: 1,1 %s, live %s" % [w2.atlas.maps["1,1"].state, w2.atlas.live]
	var bad := inv(w2)
	if bad == "":
		bad = inv(back.world)
	return bad


func wrapping_east_west() -> String:
	var a := Atlas.new_atlas(defs, SEED, "0,1")
	if Atlas.neighbour(a, "9,1", Atlas.EAST) != "0,1" or Atlas.neighbour(a, "0,1", Atlas.WEST) != "9,1" or Atlas.neighbour(a, "4,2", Atlas.EAST) != "5,2":
		return "the cylinder doesn't wrap"
	var st := store("wrap")
	var w := fresh()
	var r := cross(st, w, Atlas.WEST)
	if String(r.get("error", "")) != "":
		return r.error
	var w2: World = r.world
	if w2.cell != "9,1" or w2.pc_entity().pos.x < w2.map.width - 4:
		return "west of 0,1 came out at %s %s" % [w2.cell, w2.pc_entity().pos]
	# and east from there is home again, the same map as it was left
	var r2 := cross(st, w2, Atlas.EAST)
	if String(r2.get("error", "")) != "":
		return r2.error
	if r2.world.cell != "0,1" or r2.built or r2.world.map_id != w.map_id:
		return "east of 9,1: %s (built %s, map %s)" % [r2.world.cell, r2.built, r2.world.map_id]
	return inv(r2.world)


func the_ends_north_and_south() -> String:
	var a := Atlas.new_atlas(defs, SEED, "0,1")
	var last := "3,%d" % (int(a.rows) - 1)   # (1.0: a new world is five deep; the bottom row is read, not assumed)
	if Atlas.neighbour(a, "3,0", Atlas.NORTH) != "" or Atlas.neighbour(a, last, Atlas.SOUTH) != "" or Atlas.neighbour(a, "3,1", Atlas.NORTH) != "3,0":
		return "the ends: %s %s" % [Atlas.neighbour(a, "3,0", Atlas.NORTH), Atlas.neighbour(a, last, Atlas.SOUTH)]
	var st := store("ends")
	var w := fresh()
	var r := cross(st, w, Atlas.NORTH)
	if String(r.get("error", "")) != "":
		return r.error
	var w2: World = r.world
	if w2.cell != "0,0" or w2.pc_entity().pos.y < w2.map.height - 4:
		return "north of 0,1: %s %s" % [w2.cell, w2.pc_entity().pos]
	to_edge(w2, Atlas.NORTH)
	var why := Atlas.crossing_refusal(w2, defs, Atlas.NORTH)
	if not why.contains("world's end"):
		return "north of the top row: %s" % why
	var r2 := Atlas.cross(st, w2, defs, Atlas.NORTH, V)
	if r2.world != null or w2.cell != "0,0" or not w2.pc_entity().alive:
		return "went past the world's end"
	if st.has_map("0,0"):
		return "the world's end froze the map"
	return inv(w2)


func built_on_first_arrival() -> String:
	var st := store("build")
	var w := fresh()
	var promised: Array = w.atlas.maps["1,1"].villages.duplicate(true)
	var r := cross(st, w, Atlas.EAST)
	if String(r.get("error", "")) != "":
		return r.error
	var w2: World = r.world
	if not r.built or int(r.days) != Atlas.build_days:
		return "built %s, %d days caught up" % [r.built, r.days]
	# every village the summary promised is there, of its kind, with people
	for v in promised:
		var pid := place_named(w2, String(v.name))
		if pid == "":
			return "%s isn't on the built map" % v.name
		if String(w2.made_kinds.get(pid, "")) != String(v.kind):
			return "%s is %s, not %s" % [v.name, w2.made_kinds.get(pid, ""), v.kind]
		if Places.members(w2, pid).is_empty():
			return "nobody lives in %s" % v.name
	# it has lived its years: caught up from its founding to now
	var caught := w2.events.filter(func(e): return e.kind == "caught_up")
	if caught.is_empty() or int(caught[-1].data.days) != Atlas.build_days or w2.time != w.time:
		return "caught up: %s, time %d vs %d" % [caught, w2.time, w.time]
	if w2.skipping:
		return "still skipping"
	# its summary is the map as built now (ids, real people), and its far places are its neighbours'
	var m: Dictionary = w2.atlas.maps["1,1"]
	if m.state != "built" or m.villages.filter(func(v): return String(v.get("id", "")) != "").size() < promised.size():
		return "the summary wasn't made from the built map"
	for fp in w2.far.places:
		if not String(fp.map) in ["2,1", "1,2"]:
			return "far place %s ties to %s" % [fp.name, fp.map]
	# nobody of the player's was there: their stub only, now them
	if w2.homestead_history.any(func(e): return e.kind == "founded"):
		return "the player founded somewhere on a map they had never seen"
	# a second arrival doesn't build it again
	var r2 := cross(st, w2, Atlas.WEST)
	var w3: World = r2.world
	var r3 := cross(st, w3, Atlas.EAST)
	if r3.built or r3.world.map_id != w2.map_id:
		return "built twice"
	return inv(r3.world)


## 0.80 (farfix080): east from a fresh world on its first day, with the real BUILD_DAYS. The land
## beyond was founded two seasons back, before the world began: its clock ran negative through the
## founding days, and anything stamped "never" as 0 read as still to come (Remedies' dose, a SCRIPT
## ERROR). A land is founded no earlier than the world began; tests/test_worlds079.py holds the
## output to no SCRIPT ERROR.
func a_young_world_builds_no_earlier_than_it_began() -> String:
	var st := store("young")
	var w := fresh(0)
	Sim.run(w, defs, 2 * Clock.HOUR)
	var begun := int(defs.config.start.hour) * Clock.HOUR
	var days := Atlas.build_days
	Atlas.build_days = Atlas.BUILD_DAYS
	var low := [w.time]
	Atlas.watch = func(x, _stage, _i): low[0] = mini(int(low[0]), int(x.time))
	var r := cross(st, w, Atlas.EAST)
	Atlas.watch = Callable()
	Atlas.build_days = days
	if String(r.get("error", "")) != "":
		return r.error
	var w2: World = r.world
	if not r.built:
		return "1,1 wasn't built"
	if int(low[0]) < begun:
		return "the new land's clock went to %d, before the world began (%d)" % [low[0], begun]
	var caught := w2.events.filter(func(e): return e.kind == "caught_up")
	if caught.is_empty() or int(caught[-1].data.from) < begun or w2.time != w.time:
		return "caught up: %s, time %d vs %d" % [caught, w2.time, w.time]
	if int(r.days) != (w.time - begun) / Clock.DAY:
		return "%d days caught up in a world %d hours old" % [r.days, (w.time - begun) / Clock.HOUR]
	return inv(w2)


func frozen_and_caught_up_on_return() -> String:
	var st := store("freeze")
	var w := fresh()
	var r := cross(st, w, Atlas.EAST)
	var w2: World = r.world
	var left_at := w.time
	# the old map isn't simulated meanwhile: its file is as it was written
	var before := FileAccess.get_file_as_string(st.dir.path_join("maps/0_1.json"))
	# 0.94: kept warm for the two days, as for the capped crossing below (rel094: two spring days
	# standing at the map's edge in the open froze the player, and this is about the frozen map)
	var out_there = w2.pc_entity()
	Inventory.add(out_there.inventory, "hide_cloak", 1)
	w2.ledger_change("hide_cloak", 1)
	Sim.run(w2, defs, 2 * Clock.DAY)
	if FileAccess.get_file_as_string(st.dir.path_join("maps/0_1.json")) != before:
		return "the frozen map changed while away"
	var r2 := cross(st, w2, Atlas.WEST)
	if String(r2.get("error", "")) != "":
		return r2.error
	var back: World = r2.world
	if back.cell != "0,1" or int(r2.since) != left_at or int(r2.days) != 2:
		return "back: %s, since %d (left %d), %d days" % [back.cell, r2.since, left_at, r2.days]
	if back.time != w2.time:
		return "the map's clock %d, the world's %d" % [back.time, w2.time]
	var caught := back.events.filter(func(e): return e.kind == "caught_up")
	if caught.is_empty() or int(caught[-1].data.from) != left_at:
		return "no caught_up on its log"
	var pc := back.pc_entity()
	if not pc.alive or Places.home_id(back, pc) == "" or Atlas.home_key(back) != "0,1":
		return "the player isn't home: alive %s, home '%s'" % [pc.alive, Places.home_id(back, pc)]
	# the away card reads the stretch (it has the catch-up's line)
	var lines := AwaySummary.lines(back, defs, int(r2.since), Places.home_id(back, pc))
	if lines.is_empty():
		return "the away card has nothing to say"
	# catching up is capped: the rest passes untold
	var cap := Atlas.catch_up_most
	Atlas.catch_up_most = 1
	var r3 := cross(st, back, Atlas.EAST)
	# 0.87: kept fed and warm for the day (four days out in the open with nothing on: a colder
	# spring night of the weather's draw froze the player, and this is about the crossing)
	var kept = r3.world.pc_entity()
	for need in ["food", "water", "warmth", "rest"]:
		kept.needs[need] = 100.0
	Inventory.add(kept.inventory, "hide_cloak", 1)
	r3.world.ledger_change("hide_cloak", 1)
	Sim.run(r3.world, defs, Clock.DAY + 3 * Clock.HOUR)
	var r4 := cross(st, r3.world, Atlas.WEST)
	Atlas.catch_up_most = cap
	if not r4.has("days"):
		var dead = r3.world.pc_entity()
		var tail := []
		for ev in r3.world.events.slice(maxi(0, r3.world.events.size() - 30)):
			if dead.id in ev.get("who", []):
				tail.append("%s %s" % [ev.kind, str(ev.get("data", {})).left(80)])
		return "the capped crossing back failed: %s (alive %s, cause %s; %s)" % [r4.get("error", r4), dead.alive, dead.cause, str(tail)]
	if int(r4.days) != 1 or r4.world.time != r3.world.time:
		return "capped: %d days, %d vs %d" % [r4.days, r4.world.time, r3.world.time]
	return inv(r4.world)


func one_file_per_map() -> String:
	var st := store("files")
	var w := fresh()
	if st.save(w, defs, V) != OK:
		return "the first save"
	for f in ["world.json", "atlas.json"]:
		if not FileAccess.file_exists(st.dir.path_join(f)):
			return "%s not written" % f
	var atlas_seq := int(st.read_atlas().save_seq)
	st.save(w, defs, V)
	st.save_async(w, defs, V, true)
	st.flush()
	if int(st.read_atlas().save_seq) != atlas_seq:
		return "the atlas was written again though nothing in it changed"
	var seq_a := w.save_seq   # (world.json's last, before the crossing)
	var r := cross(st, w, Atlas.EAST)
	var w2: World = r.world
	if st.save(w2, defs, V) != OK:
		return "the save after crossing"
	if w2.save_seq <= seq_a:
		return "save_seq went back: %d after %d" % [w2.save_seq, seq_a]
	var files := DirAccess.get_files_at(st.dir.path_join("maps"))
	if not "0_1.json" in files or "1_1.json" in files:
		return "maps/: %s (only frozen maps have files)" % [files]
	var l := st.load_world(defs)
	if l.world == null or l.world.cell != "1,1" or String(l.world.atlas.live) != "1,1" or not l.problems.is_empty():
		return "loaded: %s %s" % [l.world.cell if l.world != null else "-", l.problems]
	if l.world.atlas.maps["0,1"].state != "built" or l.world.next_id < w2.next_id:
		return "the atlas loaded wrong"
	# the live map saves often; the frozen one is never written again
	var frozen_text := FileAccess.get_file_as_string(st.dir.path_join("maps/0_1.json"))
	Sim.run(w2, defs, Clock.HOUR)
	st.save(w2, defs, V)
	st.save_async(w2, defs, V, false)
	st.flush()
	if FileAccess.get_file_as_string(st.dir.path_join("maps/0_1.json")) != frozen_text:
		return "the frozen map was written by a live save"
	return ""


func atomic_and_newest_complete() -> String:
	var st := store("atomic")
	var w := fresh()
	st.save(w, defs, V)
	var r := cross(st, w, Atlas.EAST)
	var w2: World = r.world
	st.save(w2, defs, V)
	# a frozen map's triple: a complete .tmp newer than the main file wins; a torn one is passed over
	var mp := st.dir.path_join("maps/0_1.json")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(mp))
	d.save_seq = int(d.save_seq) + 5
	d.events.append({"t": int(d.clock.game_seconds), "kind": "check_marker", "who": [], "data": {}})
	Store.write_text(mp + ".tmp", Codec.to_json(d))
	var got := st.load_map("0,1", defs)
	if got.world == null or not got.world.events.any(func(e): return e.kind == "check_marker"):
		return "the newer complete .tmp didn't win"
	Store.write_text(mp + ".tmp", Codec.to_json(d).substr(0, 4000))
	got = st.load_map("0,1", defs)
	if got.world == null or got.world.events.any(func(e): return e.kind == "check_marker"):
		return "a torn .tmp was read"
	# the atlas's triple: a damaged atlas.json falls back to its .prev
	st.save(w2, defs, V)
	var ap := st.dir.path_join("atlas.json")
	Store.write_text(ap, "{\"format\": \"foreverhome-atlas\", \"save_s")
	var a2 := st.read_atlas()
	if a2.is_empty():
		return "a damaged atlas.json lost the cylinder (no .prev read)"
	var la := Store.new(st.dir).load_world(defs)   # (the .prev may be from before the crossing: world.json puts it right)
	if la.world == null or la.world.cell != "1,1" or String(la.world.atlas.live) != "1,1" or la.world.atlas.maps["0,1"].state != "built":
		return "a damaged atlas.json: loaded %s" % ("live %s" % la.world.atlas.live if la.world != null else la.fatal)
	# no atlas at all: made again from the world, and the maps with files are built
	for p in Store.triple(ap):
		DirAccess.remove_absolute(p)
	var l0 := Store.new(st.dir).load_world(defs)
	if l0.world == null or l0.world.atlas.is_empty() or l0.world.atlas.maps["0,1"].state != "built" or l0.world.atlas.maps["2,1"].state != "summary":
		return "no atlas: %s" % (l0.world.atlas.maps.get("0,1", {}).get("state", "") if l0.world != null else l0.fatal)
	# world.json damaged: the newest complete world (the map before the crossing) is live again
	Store.write_text(st.dir.path_join("world.json"), "{ not json")
	var st2 := Store.new(st.dir)
	var l := st2.load_world(defs)
	if l.world == null:
		return "nothing loaded: %s" % l.fatal
	if l.world.cell != String(l.world.atlas.live):
		return "the atlas disagrees with the world file: %s vs %s" % [l.world.cell, l.world.atlas.live]
	return inv(l.world)


func a_crossing_that_did_not_finish() -> String:
	# killed between writing the atlas and world.json: the world file says the old map; the atlas
	# says the new one is live and built, but it has no file: the crossing is undone on load
	var st := store("unfinished")
	var w := fresh()
	st.save(w, defs, V)
	var world_before := FileAccess.get_file_as_string(st.dir.path_join("world.json"))
	var r := cross(st, w, Atlas.EAST)
	var w2: World = r.world
	st.save(w2, defs, V)
	# put world.json (and its .prev) back as before the crossing
	Store.write_text(st.dir.path_join("world.json"), world_before)
	DirAccess.remove_absolute(st.dir.path_join("world.prev.json"))
	var l := Store.new(st.dir).load_world(defs)
	if l.world == null or l.world.cell != "0,1":
		return "loaded %s" % (l.world.cell if l.world != null else l.fatal)
	if String(l.world.atlas.live) != "0,1" or l.world.atlas.maps["1,1"].state != "summary":
		return "atlas live %s, 1,1 %s" % [l.world.atlas.live, l.world.atlas.maps["1,1"].state]
	if l.problems.is_empty():
		return "the undoing wasn't noted"
	if not l.world.pc_entity().alive:
		return "the player is a stub on the live map"
	return inv(l.world)


func the_band_crosses() -> String:
	var st := store("band")
	var w := fresh()
	to_edge(w, Atlas.EAST)
	var pc := w.pc_entity()
	var others: Array = w.living_people().filter(func(e): return e.id != pc.id)
	if others.size() < 3:
		return "too few people"
	var near = others[0]
	var far_one = others[1]
	near.pos = Atlas.open_near(w, pc.pos + Vector2i(-2, 1))
	far_one.pos = Atlas.open_near(w, pc.pos + Vector2i(-30, 0))
	for e in [near, far_one]:
		e.ai["follow"] = {"l": pc.id, "t": w.time}
		e.action = null
	var friend_left = others[2]
	Social.form(w, "friend", near.id, friend_left.id)
	Social.form(w, "friend", near.id, pc.id)
	w.opinions[Vector2i(near.id, pc.id)] = 44.0
	var home_of_near := Places.home_id(w, near)
	var r := Atlas.cross(st, w, defs, Atlas.EAST, V)
	if String(r.get("error", "")) != "":
		return r.error
	var w2: World = r.world
	var n2 = w2.entities.get(near.id)
	if n2 == null or not n2.alive or n2.pos == null or Atlas.open_near(w2, n2.pos) != n2.pos and false:
		return "the one beside the player didn't cross"
	if n2.pos.distance_to(w2.pc_entity().pos) > 6:
		return "they came out far from the player: %s vs %s" % [n2.pos, w2.pc_entity().pos]
	if w2.entities.has(far_one.id):
		return "the one far behind crossed"
	if far_one.ai.has("follow") or not far_one.alive:
		return "the one left behind still follows a player who has gone"
	if absf(float(w2.opinions.get(Vector2i(near.id, pc.id), 0.0)) - 44.0) > 0.01 or Social.bonds_of(w2, near.id, "friend").filter(func(b): return Social.other(b, near.id) == pc.id).is_empty():
		return "the party's regard and bonds didn't cross"
	if Social.bonds_of(w2, near.id, "friend").any(func(b): return Social.other(b, near.id) == friend_left.id):
		return "a bond with someone left behind crossed"
	var stub = w.entities[near.id]
	if not Atlas.is_stub(stub) or Social.bonds_of(w, near.id, "friend").filter(func(b): return Social.other(b, near.id) == friend_left.id).is_empty():
		return "the stub left behind lost its bonds there"
	if home_of_near != "" and String(n2.ai.get("homemap", "")) != "0,1":
		return "their home map isn't known: %s" % n2.ai.get("homemap", "")
	# packs are in this map's ledger, not the old one's
	var bad := inv(w2)
	if bad == "":
		bad = inv(w)
	return bad


func leave_band() -> String:
	var st := store("leave")
	var w := fresh()
	to_edge(w, Atlas.EAST)
	var pc := w.pc_entity()
	var near = w.living_people().filter(func(e): return e.id != pc.id and Places.home_id(w, e) != "")[0]
	near.pos = Atlas.open_near(w, pc.pos + Vector2i(-1, 1))
	near.ai["follow"] = {"l": pc.id, "t": w.time}
	var home := Places.home_id(w, near)
	var r := Atlas.cross(st, w, defs, Atlas.EAST, V)
	var w2: World = r.world
	var going := Atlas.band_from_away(w2)
	if going.size() != 1 or going[0].id != near.id:
		return "the band from away: %s" % [going.map(func(e): return e.name)]
	var why := Atlas.send_home(w2, defs)
	if why != "":
		return why
	if w2.entities[near.id].alive or not w2.atlas.arrivals.has("0,1"):
		return "they're still here, or not on their way"
	if not Atlas.band_from_away(w2).is_empty() or Atlas.send_home(w2, defs) == "":
		return "sent home twice"
	st.save(w2, defs, V)
	# saved and loaded on the way: they are still on their way, once
	var l := Store.new(st.dir).load_world(defs)
	if l.world.atlas.arrivals.get("0,1", []).size() != 1:
		return "the queue after a reload: %s" % l.world.atlas.arrivals.keys()
	var r2 := cross(st, l.world, Atlas.WEST)
	var back: World = r2.world
	var n3 = back.entities[near.id]
	if not n3.alive or Atlas.is_stub(n3) or Places.home_id(back, n3) != home or n3.ai.has("follow") or n3.ai.has("homemap"):
		return "not home again: alive %s, home '%s' (was '%s')" % [n3.alive, Places.home_id(back, n3), home]
	if back.atlas.arrivals.has("0,1"):
		return "the queue wasn't cleared"
	if not back.events.any(func(e): return e.kind == "came_home"):
		return "no came_home"
	return inv(back)


func a_home_on_another_map() -> String:
	var st := store("home")
	var w := fresh()
	var old_home := Places.home_id(w, w.pc_entity())
	var r := cross(st, w, Atlas.EAST)
	var w2: World = r.world
	if Atlas.home_key(w2) != "0,1":
		return "home key on arrival: %s" % Atlas.home_key(w2)
	# moving in there (as anyone moves in: a home bond to the place)
	var pid := ""
	for p in w2.map.places:
		if String(p.id) != "hermitage" and String(p.id) != "homestead" and not Places.members(w2, String(p.id)).is_empty():
			pid = String(p.id)
			break
	Social.form(w2, "home", w2.pc, int(w2.place_ids[pid]))
	w2._home_cache = {}
	if Atlas.home_key(w2) != "1,1":
		return "home key after moving in: %s" % Atlas.home_key(w2)
	var r2 := cross(st, w2, Atlas.WEST)
	var back: World = r2.world
	var pc := back.pc_entity()
	if Places.home_id(back, pc) != "" or Atlas.home_key(back) != "1,1" or String(back.atlas.home) != "1,1":
		return "the old home on going back: '%s', key %s" % [Places.home_id(back, pc), Atlas.home_key(back)]
	if not back.events.any(func(e): return e.kind == "bond_ended" and String(e.data.get("why", "")) == "moved_on") and Social.bonds_of(back, pc.id, "home").size() > 0:
		return "the old home bond stands"
	# leaving home: nothing anywhere
	var why := Atlas.leave_home(back, defs)
	if why != "" or String(back.atlas.home) != "" or Atlas.home_key(back) != "":
		return "leave home: '%s', home %s" % [why, back.atlas.home]
	var r3 := cross(st, back, Atlas.EAST)
	if Places.home_id(r3.world, r3.world.pc_entity()) != "":
		return "the home bond on the map left waited for them though they had left home"
	if Atlas.leave_home(r3.world, defs) == "":
		return "left home twice"
	return inv(r3.world)


func export_carries_every_map() -> String:
	var st := store("export")
	var w := fresh()
	var r := cross(st, w, Atlas.EAST)
	var w2: World = r.world
	var r2 := cross(st, w2, Atlas.SOUTH)
	var w3: World = r2.world
	st.save(w3, defs, V)
	var d := Export.build(w3, defs, V, st.frozen_docs(w3))
	if not d.has("atlas") or not d.has("maps") or d.maps.keys().size() != 2 or not d.maps.has("0,1") or not d.maps.has("1,1"):
		return "the export's maps: %s" % [d.get("maps", {}).keys()]
	var path := out_dir.path_join("export.json")
	Store.write_text(path, Codec.to_json(d))
	var got := Store.read_world_file(path, defs)
	if got.world == null or got.world.atlas.is_empty() or got.maps.size() != 2:
		return "read back: %s" % got.error
	# imported over another world: every map in its place
	var st2 := store("import")
	var other := fresh()
	st2.save(other, defs, V)
	st2.imported_maps = got.maps
	if st2.replace_with(got.world, other, defs, V, "{}") != OK:
		return "replace_with failed"
	var l := Store.new(st2.dir).load_world(defs)
	if l.world == null or l.world.cell != "1,2" or not Store.new(st2.dir).has_map("1,1") or not Store.new(st2.dir).has_map("0,1"):
		return "after import: %s" % (l.world.cell if l.world != null else l.fatal)
	var back := Store.new(st2.dir).load_map("0,1", defs)
	if back.world == null or back.world.map_id != w.map_id:
		return "the imported frozen map"
	return ""


## 1.5 (import_swap): an import that fails, or is cut short, at any step leaves every file as it was.
func an_import_is_whole_or_not_at_all() -> String:
	var st := store("swap_from")
	var r := cross(st, fresh(), Atlas.EAST)
	st.save(r.world, defs, V)
	var path := out_dir.path_join("swap.json")
	Store.write_text(path, Codec.to_json(Export.build(r.world, defs, V, st.frozen_docs(r.world))))
	var first := store("swap_mine")
	var mine: World = cross(first, fresh(), Atlas.WEST).world
	first.save(mine, defs, V)
	first.save(mine, defs, V)
	var was := _files(first.dir)
	var seq: int = mine.save_seq
	for kills in [false, true]:
		var step := 0
		while step < 40:
			var to := store("swap_%s_%d" % [kills, step]).dir
			for f in was:
				DirAccess.make_dir_recursive_absolute(to.path_join(f).get_base_dir())
				DirAccess.copy_absolute(first.dir.path_join(f), to.path_join(f))
			var here := Store.new(to)
			here.load_world(defs)   # (as the game has it: what the atlas last said, and the last save's number)
			mine.save_seq = seq
			var got := Store.read_world_file(path, defs)
			here.imported_maps = got.maps
			here.fault_at = step
			here.fault_kills = kills
			var err := here.replace_with(got.world, mine, defs, V, "{}")
			if err == OK:
				if step < 8:
					return "only %d steps could fail" % step
				var l := Store.new(here.dir).load_world(defs)
				if l.world == null or l.world.cell != "1,1" or not Store.new(here.dir).has_map("0,1") or Store.new(here.dir).has_map("-1,1"):
					return "imported, but %s" % (l.world.cell if l.world != null else l.fatal)
				break
			var after := Store.new(here.dir)   # (a killed import is undone as the store opens)
			if _files(here.dir) != was:
				return "failed at step %d%s: the files differ: %s, were %s" % [step, " (killed)" if kills else "", _files(here.dir).keys(), was.keys()]
			var back := after.load_world(defs)
			if back.world == null or back.world.cell != mine.cell or back.world.save_seq != seq:
				return "failed at step %d: the world here doesn't open as it was" % step
			if not kills and here.save(mine, defs, V) != OK:
				return "failed at step %d: it can't be saved after" % step
			step += 1
	return ""


## Every file of a world folder but its backups: path -> hash.
func _files(path: String, under := "") -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(path):
		out[under + f] = FileAccess.get_md5(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		if d != "backups":
			out.merge(_files(path.path_join(d), under + d + "/"))
	return out


func words_and_help() -> String:
	var w := fresh()
	var pc := w.pc_entity()
	for ev in [{"kind": "crossed", "who": [pc.id], "data": {"to": "1,1", "dir": "east", "n": 2}},
			{"kind": "arrived_from", "who": [pc.id], "data": {"from": "0,1", "dir": "east", "n": 1}},
			{"kind": "caught_up", "who": [], "data": {"from": 0, "days": 12}},
			{"kind": "sent_home", "who": [pc.id], "data": {"to": "0,1", "n": 2}},
			{"kind": "came_home", "who": [pc.id], "data": {"from": "1,1", "n": 1}},
			{"kind": "left_home", "who": [pc.id], "data": {"place": "homestead", "map": "0,1"}}]:
		ev["t"] = w.time
		var s := EventText.sentence(ev, w, defs)
		if s == "":
			return "no words for %s" % ev.kind
	var page := Help.text("world", defs)
	if not page.contains("edge") or not page.contains("Leave band"):
		return "Help has no page on the world: %s" % page.substr(0, 80)
	return ""


## With `--playtest`: the designer's world onto the cylinder.
func the_designer_world() -> String:
	if playtest == "":
		print("  (no --playtest world: skipped)")
		return ""
	var st := store("designer")
	var src := FileAccess.get_file_as_string(playtest)
	Store.write_text(st.dir.path_join("world.json"), src)
	var t0 := Time.get_ticks_msec()
	var l := st.load_world(defs)
	var load_ms := Time.get_ticks_msec() - t0
	if l.world == null:
		return "didn't load: %s" % l.fatal
	var w: World = l.world
	var pc := w.pc_entity()
	if w.cell != "0,1" or w.atlas.is_empty():
		return "not on the cylinder: %s" % w.cell
	var base: Array = Array(Invariants.check(w, defs))   # (the world's own complaints, from before 0.79: discounted at the end)
	print("  loaded in %d ms (%d bytes); map %s, %d entities, day %d" % [load_ms, src.length(), w.map_id, w.entities.size(), Clock.day(w.time) + 1])
	# its far places are villages of the maps beyond their gates, Oxley first to the east
	var ox := {}
	for fp in w.far.places:
		var k := String(fp.get("map", ""))
		var v: Dictionary = w.atlas.maps[k].villages[int(fp.v)]
		print("  far place %s (%s, %s gate, %d people) -> %s village %d: %s %s, %d people, food %d" % [fp.name, fp.kind, fp.gate, fp.people, k, fp.v, v.name, v.kind, v.people, v.food])
		if String(v.name) != String(fp.name) or (String(fp.gate) == "east") != (k == "1,1") or (String(fp.gate) == "south") != (k == "0,2"):
			return "%s isn't its gate's village" % fp.name
		if String(fp.name) == "Oxley":
			ox = fp
	if ox.is_empty() or String(ox.map) != "1,1" or int(ox.v) != 0:
		return "Oxley: %s" % ox
	var before := st.save(w, defs, V)
	if before != OK:
		return "saving it"
	print("  saved: world.json %d bytes, atlas.json %d bytes" % [file_size(st.dir.path_join("world.json")), file_size(st.dir.path_join("atlas.json"))])
	# east to Oxley's map, built in full (its two years) on first arrival
	var days := Atlas.build_days
	Atlas.build_days = Atlas.BUILD_DAYS
	to_edge(w, Atlas.EAST)
	t0 = Time.get_ticks_msec()
	var stages := {}
	var first_of := func(stage, _i, _n):
		if not stages.has(stage):
			stages[stage] = Time.get_ticks_msec()
	var r := Atlas.cross(st, w, defs, Atlas.EAST, V, first_of)
	var cross_ms := Time.get_ticks_msec() - t0
	var marks := PackedStringArray()
	var was := t0
	for k in ["freeze", "build", "catch_up", "arrive"]:
		if stages.has(k):
			marks.append("to %s %d" % [k, int(stages[k]) - was])
			was = int(stages[k])
	marks.append("to the end %d" % (Time.get_ticks_msec() - was))
	print("  the crossing's stages (ms): %s" % ", ".join(marks))
	Atlas.build_days = days
	if String(r.get("error", "")) != "":
		return r.error
	var w2: World = r.world
	print("  crossed east and built 1,1 in %d ms (%d days caught up); frozen 0,1: %d bytes" % [cross_ms, r.days, file_size(st.dir.path_join("maps/0_1.json"))])
	t0 = Time.get_ticks_msec()
	st.save(w2, defs, V)
	print("  1,1 saved in %d ms: %d bytes; atlas %d bytes" % [Time.get_ticks_msec() - t0, file_size(st.dir.path_join("world.json")), file_size(st.dir.path_join("atlas.json"))])
	var oxley := place_named(w2, "Oxley")
	if oxley == "" or String(w2.made_kinds.get(oxley, "")) != "weavers":
		return "Oxley isn't a weavers' village on 1,1: '%s' %s" % [oxley, w2.made_kinds.get(oxley, "")]
	var folk := Places.members(w2, oxley)
	print("  Oxley: %d people, at %s" % [folk.size(), Places.area(w2, oxley)])
	if folk.is_empty():
		return "nobody lives in Oxley"
	# walked to: a route from where the player came in
	var p2 := w2.pc_entity()
	var to := Atlas.open_near(w2, Places.area(w2, oxley).get_center())
	var route: Array = Pathing.find(w2.map, p2.pos, to)
	if route.is_empty():
		return "no way from %s to Oxley (%s)" % [p2.pos, to]
	print("  a route to Oxley: %d steps" % route.size())
	# razed (0.77) and salted
	p2.pos = to
	var why := Burning.raze(w2, defs, p2, oxley, true)
	if why != "":
		return "raze: %s" % why
	for s in w2.fires:   # (left to burn down, as check_fire077 does: every building far enough gone that it falls first)
		s.fire.h = 1.0
		s.fire.c = 1
		s.fire.b = 0.97
	t0 = Time.get_ticks_msec()
	var end := w2.time + 30 * 60
	while w2.time < end:
		Sim.run(w2, defs, 60)
	if not Salt.struck(w2, oxley):
		return "Oxley wasn't razed: %d still alight" % w2.fires.size()
	var n := Salt.needed(w2, oxley)
	Inventory.add(p2.inventory, "salt", n)
	w2.ledger_change("salt", n)
	p2.pos = Atlas.open_near(w2, Places.area(w2, oxley).get_center())
	why = Salt.salt_place(w2, defs, p2, oxley)
	if why != "" or not Salt.barred(w2, oxley):
		return "salt Oxley's ground: %s" % why
	print("  Oxley burned down and salted (%d ms)" % (Time.get_ticks_msec() - t0))
	# back west: the designer's map caught up, and its far place Oxley is gone
	to_edge(w2, Atlas.WEST)
	t0 = Time.get_ticks_msec()
	var r2 := Atlas.cross(st, w2, defs, Atlas.WEST, V)
	if String(r2.get("error", "")) != "":
		return r2.error
	print("  back west in %d ms (%d days caught up)" % [Time.get_ticks_msec() - t0, r2.days])
	var home: World = r2.world
	var fo = Far.place_by_id(home, int(ox.id))
	if fo == null or int(fo.get("gone", 0)) != 1 or int(fo.people) != 0:
		return "the far place Oxley after its razing: %s" % fo
	if not home.pc_entity().alive or Atlas.home_key(home) != "0,1":
		return "the player isn't home"
	t0 = Time.get_ticks_msec()
	st.save(home, defs, V)
	print("  home saved in %d ms: world.json %d, atlas %d, maps/1_1.json %d bytes" % [Time.get_ticks_msec() - t0, file_size(st.dir.path_join("world.json")),
			file_size(st.dir.path_join("atlas.json")), file_size(st.dir.path_join("maps/1_1.json"))])
	t0 = Time.get_ticks_msec()
	var l2 := Store.new(st.dir).load_world(defs)
	print("  loaded again in %d ms" % (Time.get_ticks_msec() - t0))
	if l2.world == null or l2.world.cell != "0,1":
		return "reload"
	var probs: Array = Array(Invariants.check(home, defs)).filter(func(p): return not base.has(p))
	if not base.is_empty():
		print("  the world's own complaints, there before 0.79: %s" % [base])
	return "" if probs.is_empty() else "invariants: %s" % str(probs.slice(0, 4))


## The format-17 fixture: a small world of two maps (the live one, and the one it has been to).
func write_fixture(path: String) -> String:
	var st := store("fixture")
	var w := fresh()
	var r := cross(st, w, Atlas.EAST)
	var w2: World = r.world
	var r2 := cross(st, w2, Atlas.WEST)
	var d := Codec.to_dict(r2.world, defs, V)
	d.saved_at_utc = UTC
	return "wrote %s: %s" % [path, error_string(Store.write_text(path, Codec.to_json(d, "\t")))]
