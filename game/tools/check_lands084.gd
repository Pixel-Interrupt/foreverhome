extends SceneTree
## 0.84 (lands): the player's own records follow them across the lands (sim/systems/lands.gd,
## view/lands_digest.gd, view/history_screens.gd). A built two-map world: discover on A, cross to B
## (built there and then), the book kept; B's explored map blank but for where the player has stood;
## A's fights, history and dead listed on B with A's name; back on A, B's finds in the book and A's
## own explored map as it was left; a reload identical. Then the designer's saves when they are here
## (`--pulls DIR`: the pull folders, else build/logs/phone above the checkout): brought onto the line
## once, the home map's history and obituaries shown while on 9,1, the book the union of both lands,
## the explored map of 9,1 without the roads Explore's start handed over, and a reload identical.
##   godot --headless --path game --script res://tools/check_lands084.gd [-- --only NAME] [--pulls DIR]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Lands := preload("res://sim/systems/lands.gd")
const Almanac := preload("res://sim/systems/almanac.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Places := preload("res://sim/systems/places.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const LandsDigest := preload("res://view/lands_digest.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-11T00:00:00Z"
const V := "0.84.0-check"
const SEED := 5
const FRESH_DAY := 4

var defs: Defs
var pulls := ""
var out_dir := ""
var two := {}    # the built two-map world, made once: {a, b, st, before_seen, keys}


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	pulls = String(args.get("pulls", ""))
	out_dir = ProjectSettings.globalize_path("user://check_lands084")
	Atlas.build_days = 3
	var names := ["the_book_crosses_with_them", "a_new_land_starts_unseen", "the_other_lands_on_the_screens",
			"back_home_both_kept", "a_reload_is_identical", "a_world_of_one_map_is_untouched", "the_designer_world"]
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


func fresh() -> World:
	var w := World.new()
	var t := int(defs.config.start.hour) * Clock.HOUR + FRESH_DAY * Clock.DAY
	w.found(defs, SEED, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(SEED, "0,1"), "time": t})
	Atlas.begin_world(w, defs, "0,1")
	return w


## The player at the edge `dir` of their map.
func to_edge(w: World, dir: Vector2i) -> void:
	var pc := w.pc_entity()
	var at := Vector2i(w.map.width - 1 if dir.x > 0 else 0, w.map.height / 3)
	for i in 400:
		for s in [1, -1]:
			var p: Vector2i = at + Vector2i(0, i * s)
			if p.y >= 0 and p.y < w.map.height and w.map.walkable(p) and w.structure_at(p) == null:
				pc.pos = p
				pc.action = null
				return


func _home(w: World):
	return w.entities.get(w.homestead)


func _json(w: World) -> String:
	var d: Dictionary = Codec.to_dict(w, defs, V)
	d.erase("saved_at_utc")
	d.erase("save_seq")
	return Codec.to_json(d)


func _atlas_json(w: World) -> String:
	var d: Dictionary = Store.atlas_doc(w)
	d.erase("saved_at_utc")
	d.erase("save_seq")
	return Codec.to_json(d)


## The screen's digest, as main.gd hands it to the crossing.
func _digest(w, d) -> Dictionary:
	return LandsDigest.make(w, d)


func inv(w: World) -> String:
	var probs: Array = Invariants.check(w, defs)
	return "" if probs.is_empty() else "invariants: %s" % str(probs.slice(0, 4))


## A fight on map `w`: the player against `foe`, written down as Fights does (a `fight` event).
func _fight(w: World, foe) -> void:
	var pc := w.pc_entity()
	var now := int(w.time)
	w.record("fight", [pc.id, foe.id], {"place": "", "start": now - 600, "end": now,
			"names": {str(pc.id): pc.name, str(foe.id): foe.name}, "beasts": {}, "sides": [[pc.id], [foe.id]],
			"lines": [["struck", pc.id, foe.id, "melee", 2], ["fled", foe.id, -1, ""]]}, true)


## The built two-map world, made once: a fresh world at "0,1" (A) with something found, a fight and
## a death, crossed east to "1,1" (B), built there and then.
func _two() -> Dictionary:
	if not two.is_empty():
		return two
	var st := store("two")
	var a := fresh()
	LandsDigest.migrate(a, defs, st)   # (as the app does on every load: a new world has nothing to bring in)
	var pc := a.pc_entity()
	Almanac.note(a, ["animal:wolf", "item:coin"])
	var foe = null
	var dead = null
	for e in a.living_people():
		if e.id == pc.id:
			continue
		if foe == null:
			foe = e
		elif dead == null and Places.home_id(a, e) != Places.home_id(a, pc):
			dead = e
	_fight(a, foe)
	Needs.die(a, defs, dead, "cold")
	Sim.run(a, defs, Clock.HOUR)
	var a_seen := String(_home(a).ai.get("seen", ""))
	var a_book: Dictionary = (_home(a).ai.get("almanac", {}) as Dictionary).duplicate()
	var a_hist := a.homestead_history.size()
	to_edge(a, Atlas.EAST)
	a_seen = String(_home(a).ai.get("seen", ""))
	var t0 := Time.get_ticks_msec()
	var r := Atlas.cross(st, a, defs, Atlas.EAST, V, Callable(), _digest)
	if String(r.get("error", "")) != "":
		two = {"error": r.error}
		return two
	two = {"a": a, "b": r.world, "st": st, "a_seen": a_seen, "a_book": a_book, "a_hist": a_hist, "dead": dead.name, "foe": foe.name,
			"ms": Time.get_ticks_msec() - t0, "built": bool(r.built)}
	return two


# --- scenarios ----------------------------------------------------------------------------------------

func the_book_crosses_with_them() -> String:
	var t := _two()
	if t.has("error"):
		return t.error
	var b: World = t.b
	if not t.built:
		return "B wasn't built on arrival"
	var book: Dictionary = Almanac.known(b)
	for k in t.a_book:
		if not book.has(k) or int(book[k]) != int(t.a_book[k]):
			return "%s: A's day %s, B's %s" % [k, t.a_book[k], book.get(k)]
	if not book.has("animal:wolf"):
		return "the wolf found on A isn't in the book on B"
	# the line holds the union, earliest day kept
	var ln := Lands.line(b)
	for k in t.a_book:
		if int(ln.almanac.get(k, -1)) != int(t.a_book[k]):
			return "the line's book lacks %s" % k
	var x := {"a": 5, "b": 9}
	Lands.merge_book(x, {"a": 7, "b": 2, "c": 4})
	if x != {"a": 5, "b": 2, "c": 4}:
		return "merge: %s" % x
	# a discovery on B is in the book there (and noted as new only if it is new to the player)
	var before := Almanac.known(b).size()
	var fresh_keys := Almanac.note(b, ["animal:wolf", "terrain:snow_test_none"])
	if fresh_keys != ["terrain:snow_test_none"] or Almanac.known(b).size() != before + 1:
		return "noting on B: %s" % [fresh_keys]
	print("  the book: %d on A, %d on B after crossing; crossing %d ms" % [t.a_book.size(), before, t.ms])
	return inv(b)


func a_new_land_starts_unseen() -> String:
	var t := _two()
	if t.has("error"):
		return t.error
	var b: World = t.b
	var pc := b.pc_entity()
	# nothing but what the player has seen from where they stand (arrived, then looked)
	Explore.look(b, defs)
	var g: PackedByteArray = Explore.grid(b, defs)
	var cw := Explore.cells_w(b.map)
	for i in g.size():
		if g[i] == 0:
			continue
		var c := Vector2i((i % cw) * Explore.CELL + Explore.CELL / 2, (i / cw) * Explore.CELL + Explore.CELL / 2)
		var more: int = Explore.sight_at(b, defs, pc.pos) - Explore.SIGHT + Explore.CELL * 2   # (0.91.1: what the main map shows, a box)
		if absi(c.x - pc.pos.x) > Explore.VIEW_X + more or absi(c.y - pc.pos.y) > Explore.VIEW_Y + more:
			return "seen on arrival far from the player: %s (player at %s)" % [c, pc.pos]
	var villages := 0
	for p in b.map.places:
		var c: Vector2i = (p.area as Rect2i).get_center()
		if Explore.seen(b, defs, c) and (c - pc.pos).length() > Explore.SIGHT + 20:
			villages += 1
	if villages > 0:
		return "%d villages already uncovered on a land never seen" % villages
	if Explore.share(b, defs) > 0.01:
		return "%.3f of the land seen at once" % Explore.share(b, defs)
	# A's explored map is the player's, kept on the line under A's key
	var ln := Lands.line(b)
	if String(ln.seen.get("0,1", "")) != String(t.a_seen) or String(t.a_seen) == "":
		return "A's explored map wasn't kept on the line"
	print("  B seen on arrival: %.2f%% (A's %d letters kept)" % [Explore.share(b, defs) * 100.0, String(t.a_seen).length()])
	return ""


func the_other_lands_on_the_screens() -> String:
	var t := _two()
	if t.has("error"):
		return t.error
	var b: World = t.b
	var lands := Lands.other_lands(b)
	if lands.size() != 1 or lands[0][0] != "0,1":
		return "other lands: %s" % [lands.map(func(l): return l[0])]
	var d: Dictionary = lands[0][1]
	var a_name := Atlas.map_name(b.atlas, "0,1")
	if String(d.name) != a_name or a_name == "":
		return "the digest's land '%s', A is '%s'" % [d.name, a_name]
	if d.history.size() != mini(t.a_hist, LandsDigest.HISTORY_MOST) or d.history.is_empty():
		return "history: %d of A's %d" % [d.history.size(), t.a_hist]
	if not d.obits.any(func(o): return String(o[1]).begins_with(String(t.dead))):
		return "the dead of A (%s) not in the digest: %s" % [t.dead, d.obits]
	if not d.fights.any(func(f): return String(f[1]).contains(String(t.foe))):
		return "the fight against %s not in the digest: %s" % [t.foe, d.fights]
	# nothing of B's own is in it, and B's own isn't one of the others
	if Lands.line(b).lands.has("1,1"):
		return "B has a digest of its own while it is live"
	var size := Codec.to_json(d).length()
	print("  A's digest: %d history, %d fights, %d dead, %d bytes" % [d.history.size(), d.fights.size(), d.obits.size(), size])
	return ""


func back_home_both_kept() -> String:
	var t := _two()
	if t.has("error"):
		return t.error
	var b: World = t.b
	Explore.look(b, defs)
	Almanac.note(b, ["item:b_land_find"])
	var b_seen := String(_home(b).ai.seen)
	Sim.run(b, defs, Clock.HOUR)
	b_seen = String(_home(b).ai.seen)
	to_edge(b, Atlas.WEST)
	var r := Atlas.cross(t.st, b, defs, Atlas.WEST, V, Callable(), _digest)
	if String(r.get("error", "")) != "":
		return r.error
	var a2: World = r.world
	if a2.cell != "0,1":
		return "back on %s" % a2.cell
	if not Almanac.knows(a2, "item:b_land_find"):
		return "what was found on B isn't in the book back on A"
	if String(_home(a2).ai.seen) != String(t.a_seen):
		return "A's explored map isn't as it was left"
	if String(Lands.line(a2).seen.get("1,1", "")) != b_seen:
		return "B's explored map wasn't kept"
	var lands := Lands.other_lands(a2)
	if lands.size() != 1 or lands[0][0] != "1,1":
		return "back on A, other lands: %s" % [lands.map(func(l): return l[0])]
	two["a2"] = a2
	return inv(a2)


func a_reload_is_identical() -> String:
	var t := _two()
	if t.has("error"):
		return t.error
	var w: World = t.get("a2", t.b)
	var st: Store = t.st
	if st.save(w, defs, V) != OK:
		return "save failed"
	var r := Store.new(st.dir).load_world(defs)
	if r.world == null:
		return "reload: %s" % r.get("fatal", "")
	var w2: World = r.world
	if LandsDigest.migrate(w2, defs, Store.new(st.dir)) != 0:
		return "a world already on the line was brought onto it again"
	if _json(w2) != _json(w):
		return "the world differs after a reload"
	if _atlas_json(w2) != _atlas_json(w):
		return "the atlas differs after a reload"
	return ""


func a_world_of_one_map_is_untouched() -> String:
	var w := World.new()
	w.found(defs, 11, UTC, true)
	if Atlas.on(w) or not Lands.other_lands(w).is_empty():
		return "a world of one map is on the cylinder"
	if LandsDigest.migrate(w, defs, null) != 0 or w.atlas.has("line"):
		return "a world of one map gained a line"
	return ""


# --- the designer's saves -------------------------------------------------------------------------------

## The pull folders: the newest whose world.json is on 9,1 and the newest with maps/0_1.json and atlas.json.
func _pulls() -> Array:
	var base := pulls
	if base == "":
		var here := ProjectSettings.globalize_path("res://").get_base_dir()
		for up in 6:
			var p := here.path_join("build/logs/phone")
			if DirAccess.dir_exists_absolute(p):
				base = p
				break
			here = here.get_base_dir()
	if base == "" or not DirAccess.dir_exists_absolute(base):
		return []
	var dirs := Array(DirAccess.get_directories_at(base))
	dirs.sort()
	var live := ""
	var maps := ""
	for i in range(dirs.size() - 1, -1, -1):
		var d := base.path_join(dirs[i])
		if maps == "" and FileAccess.file_exists(d.path_join("maps/0_1.json")) and FileAccess.file_exists(d.path_join("atlas.json")):
			maps = d
		if live == "" and FileAccess.file_exists(d.path_join("world.json")):
			var head := FileAccess.get_file_as_string(d.path_join("world.json")).right(400)
			if head.contains("\"cell\": \"9,1\"") or head.contains("\"cell\":\"9,1\""):
				live = d
	return [] if live == "" or maps == "" else [live, maps]


func _copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	DirAccess.copy_absolute(from, to)


func the_designer_world() -> String:
	var found := _pulls()
	if found.is_empty():
		print("  (the designer's pulls aren't here: skipped)")
		return ""
	print("  the designer's: %s (live), %s (atlas, home map)" % [found[0].get_file(), found[1].get_file()])
	var st := store("designer")
	_copy(String(found[0]).path_join("world.json"), st.dir.path_join("world.json"))
	_copy(String(found[1]).path_join("atlas.json"), st.dir.path_join("atlas.json"))
	_copy(String(found[1]).path_join("maps/0_1.json"), st.dir.path_join("maps/0_1.json"))
	var t0 := Time.get_ticks_msec()
	var r := st.load_world(defs)
	if r.world == null:
		return "load: %s" % r.get("fatal", "")
	var w: World = r.world
	var load_ms := Time.get_ticks_msec() - t0
	if w.cell != "9,1":
		return "the live map is %s" % w.cell
	if int(Lands.line(w).get("v", 0)) >= Lands.V:   # (a pull from a phone already on 0.84: brought onto the line there)
		print("  the designer's world is already on the line (v%d): nothing left to bring over" % int(Lands.line(w).v))
		return ""
	var before_book: Dictionary = (_home(w).ai.get("almanac", {}) as Dictionary).duplicate()
	var before_share := Explore.share(w, defs)
	var home_doc = JSON.parse_string(FileAccess.get_file_as_string(st.dir.path_join("maps/0_1.json")))
	var home_hist: int = (home_doc.homestead_history as Array).size()
	var home_obits: int = (home_doc.obituaries as Array).size()
	var home_book: Dictionary = {}
	var home_seen := ""
	for e in home_doc.entities:
		if int(e.id) == int(home_doc.homestead):
			home_book = e.ai.get("almanac", {})
			home_seen = String(e.ai.get("seen", ""))
	home_doc = null
	var c0 := Time.get_ticks_usec()
	for i in 20:
		Store.atlas_doc(w)
	var copy_before := (Time.get_ticks_usec() - c0) / 20
	t0 = Time.get_ticks_msec()
	var read := LandsDigest.migrate(w, defs, st)
	var mig_ms := Time.get_ticks_msec() - t0
	if read != 1:
		return "%d other lands read (the home map is the one)" % read
	var ln := Lands.line(w)
	var d: Dictionary = ln.lands.get("0,1", {})
	if d.is_empty():
		return "no digest of the home map"
	if d.history.size() != mini(home_hist, LandsDigest.HISTORY_MOST) or d.obits.size() != mini(home_obits, LandsDigest.OBITS_MOST):
		return "the home map's history %d of %d, obituaries %d of %d" % [d.history.size(), home_hist, d.obits.size(), home_obits]
	# the book: the union of both lands, the earlier day kept
	var book: Dictionary = Almanac.known(w)
	for src in [before_book, home_book]:
		for k in src:
			if not book.has(k) or int(book[k]) > int(src[k]):
				return "%s missing or later in the book (%s)" % [k, book.get(k)]
	# the explored maps: the home map's kept as it was; 9,1's without the start's roads
	if String(ln.seen.get("0,1", "")) != home_seen:
		return "the home map's explored map wasn't kept as it was"
	var after_share := Explore.share(w, defs)
	# (Lands.recover_seen reads the log from the player's arrival: past World.KEEP_DAYS of it the
	# log is pruned and the explored map is left as it is. The designer's later pulls are past it.)
	var arrived := -1
	for ev in w.events:
		if ev.kind == "arrived_from" and not ev.who.is_empty() and int(ev.who[0]) == int(w.pc):
			arrived = int(ev.t)
			break
	var recent: bool = arrived >= 0 and int(w.time) - arrived <= World.KEEP_DAYS * Clock.DAY
	if not recent:
		if after_share != before_share:
			return "an arrival past the log's days, yet 9,1's explored map changed (%.4f -> %.4f)" % [before_share, after_share]
		print("  (the arrival on 9,1 is past the log's %d days: its explored map kept as it was)" % World.KEEP_DAYS)
	elif after_share >= before_share:
		return "nothing of 9,1's handed-over roads was taken out (%.4f -> %.4f)" % [before_share, after_share]
	var pc := w.pc_entity()
	var been := {}
	for ev in w.events:
		if ev.kind == "entered_place" and not ev.who.is_empty() and int(ev.who[0]) == int(w.pc):
			been[String(ev.data.get("place", ""))] = true
	var hidden := []
	for p in w.map.places:
		var c: Vector2i = (p.area as Rect2i).get_center()
		if been.has(String(p.id)) and not Explore.seen(w, defs, c):
			return "%s, where the player has been, is no longer seen" % Villages.name_of(w, String(p.id))
		if not been.has(String(p.id)) and not Explore.seen(w, defs, c):
			hidden.append(Villages.name_of(w, String(p.id)))
	if not Explore.seen(w, defs, pc.pos):
		return "where the player stands is no longer seen"
	print("  load %d ms, migration %d ms; 9,1 seen %.2f%% -> %.2f%%; villages never entered now unseen: %s" % [load_ms, mig_ms, before_share * 100.0, after_share * 100.0, ", ".join(hidden)])
	print("  the home map's digest: %d history, %d fights, %d dead, %d bytes; the book %d (9,1 %d, home %d); atlas %d bytes" % [
			d.history.size(), d.fights.size(), d.obits.size(), Codec.to_json(d).length(), book.size(), before_book.size(), home_book.size(), _atlas_json(w).length()])
	# what it costs: the atlas copied on every save (the main thread's part), the digest made as a land is left
	var u0 := Time.get_ticks_usec()
	for i in 20:
		Store.atlas_doc(w)
	var copy_us := (Time.get_ticks_usec() - u0) / 20
	u0 = Time.get_ticks_usec()
	var live_d := LandsDigest.make(w, defs)
	print("  the atlas copied for a save %d us (%d us before the line); 9,1's own digest made in %d ms (%d bytes)" % [copy_us, copy_before, (Time.get_ticks_usec() - u0) / 1000, Codec.to_json(live_d).length()])
	# a reload of the migrated world is the same world, and isn't migrated again
	if st.save(w, defs, V) != OK:
		return "save failed"
	var r2 := Store.new(st.dir).load_world(defs)
	if r2.world == null:
		return "reload: %s" % r2.get("fatal", "")
	var w2: World = r2.world
	if LandsDigest.migrate(w2, defs, Store.new(st.dir)) != 0:
		return "migrated again on a reload"
	if _json(w2) != _json(w):
		return "the world differs after a reload"
	if _atlas_json(w2) != _atlas_json(w):
		return "the atlas differs after a reload"
	return ""
