extends SceneTree
## 0.72.1: one world's burial ground, a tile east (sim/systems/graves.gd `shunt_playtest_ground`;
## playtest: "it's telling me the ground is reserved for the cemetery, but I've built palisades all
## along that line up til that point... just do a one-off change for me and shunt it sideways to
## the right one tile"). On the player's world: the palisade the next stretch down x 67 was
## refused by the block's touching rule; after the load-time move it can be placed, every grave
## and its dead are intact, the invariants hold, and a save and reload is stable (the move runs
## once). A fresh world and the fixtures are untouched. Without --playtest the playtest's scenarios
## skip (they print SKIP and pass).
## tests/test_shunt0721.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_shunt0721.gd -- [--fixtures /abs/dir] [--playtest /abs/world.json] [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Migrate := preload("res://sim/save/migrate.gd")
const Store := preload("res://sim/save/store.gd")
const Building := preload("res://sim/systems/building.gd")
const Graves := preload("res://sim/systems/graves.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const EventText := preload("res://view/event_text.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-05T00:00:00Z"
const REFUSED := Vector2i(67, 135)   # the next palisade_ns down the line (1 x 3: y 135..137)

var defs: Defs
var fixtures := ""
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	fixtures = String(args.get("fixtures", ""))
	playtest = String(args.get("playtest", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["the_refusal_was_the_touching_rule", "the_block_moves_a_tile_east", "the_palisade_can_go_on",
			"it_runs_once", "a_grave_laid_since_moves_too", "a_changed_block_is_left_alone",
			"a_fresh_world_is_untouched", "the_fixtures_are_untouched"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		var skip := msg.begins_with("SKIP")
		print(("PASS " if msg == "" else ("SKIP " if skip else "FAIL ")) + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" or skip else ": " + msg))
		if msg != "" and not skip:
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

## The playtest's world document, brought up to date, `tweak`ed, then loaded ({world, error}).
func _load(tweak := Callable()) -> Dictionary:
	var text := FileAccess.get_file_as_string(playtest)
	var d = JSON.parse_string(text)
	if not d is Dictionary:
		return {"world": null, "error": "not readable"}
	var m := Migrate.run(d)
	if m != "":
		return {"world": null, "error": m}
	if tweak.is_valid():
		tweak.call(d)
	return Codec.from_dict(d, defs)


func _no_playtest() -> String:
	return "SKIP: no --playtest world" if playtest == "" or not FileAccess.file_exists(playtest) else ""


## The place entity's `ai` in a world document.
func _place_ai(d: Dictionary) -> Dictionary:
	for e in d.entities:
		if int(e.id) == Graves.SHUNT_PLACE_ENTITY:
			return e.ai
	return {}


## As it was before the move: stamped, so the pass leaves it be.
func _unmoved(d: Dictionary) -> void:
	_place_ai(d)["graves_shunt"] = 1


func _graves(w) -> Dictionary:
	var out := {}
	for s in w.structures:
		if Graves.is_grave(defs, s):
			out[int(s.id)] = s
	return out


func _buried(w) -> Dictionary:
	var out := {}
	for e in w.entities.values():
		if e.kind == "person" and not e.alive and int(e.ai.get("grave", -1)) >= 0:
			out[int(e.id)] = int(e.ai.grave)
	return out


func _at(s) -> Vector2i:
	return Vector2i(int(s.pos[0]), int(s.pos[1]))


func _east_events(w) -> Array:
	return w.events.filter(func(ev): return ev.kind == "graves_moved" and int(ev.data.get("east", 0)) == 1)


# --- scenarios ------------------------------------------------------------------------------------

## Before the move: the palisade at (67, 135) is refused by the burial ground's touching rule
## (`ground_refusal`), and only that rule: nothing stands there.
func the_refusal_was_the_touching_rule() -> String:
	var skip := _no_playtest()
	if skip != "":
		return skip
	var r := _load(_unmoved)
	if r.world == null:
		return r.error
	var w = r.world
	var pe = w.entities[Graves.SHUNT_PLACE_ENTITY]
	var why := Building.placement_problem(w, defs, "palisade_ns", REFUSED)
	if not why.begins_with("That ground is kept for Hearthfold"):
		return "the refusal before: '%s'" % why
	var rect := Rect2i(REFUSED, Vector2i(1, 3))
	if Graves.ground_refusal(w, rect) != why:
		return "not the touching rule: '%s'" % why
	for y in 3:
		if w.structure_at(REFUSED + Vector2i(0, y)) != null:
			return "something stands at %s" % (REFUSED + Vector2i(0, y))
	if Graves.ground_rect(pe).intersects(rect):
		return "the palisade would stand on the block, not beside it"
	print("  before: block %s, refused '%s' (it touches the block's edge, x 67)" % [Graves.ground_rect(pe), why])
	return ""


## After loading: the block's graves (ids and the dead under them) each a tile east, the corner
## with them, counts unchanged, the history says so, the invariants hold.
func the_block_moves_a_tile_east() -> String:
	var skip := _no_playtest()
	if skip != "":
		return skip
	var r0 := _load(_unmoved)
	var r1 := _load()
	if r0.world == null or r1.world == null:
		return "%s %s" % [r0.error, r1.error]
	var w0 = r0.world
	var w1 = r1.world
	var pe = w1.entities[Graves.SHUNT_PLACE_ENTITY]
	if Vector2i(int(pe.ai.graves_at[0]), int(pe.ai.graves_at[1])) != Graves.SHUNT_FROM + Vector2i(1, 0):
		return "graves_at %s" % [pe.ai.graves_at]
	if int(pe.ai.get("graves_shunt", 0)) != 1 or int(pe.ai.graves_rows) != 4 or int(pe.ai.graves_dir) != 1:
		return "stamp or rows: %s" % [pe.ai]
	var g0 := _graves(w0)
	var g1 := _graves(w1)
	if g0.size() != g1.size() or g0.keys() != g1.keys():
		return "graves %d -> %d" % [g0.size(), g1.size()]
	var old_block := Graves.ground_rect(w0.entities[Graves.SHUNT_PLACE_ENTITY])
	var moved := 0
	for id in g0:
		var a := _at(g0[id])
		var b := _at(g1[id])
		var want := a + Vector2i(1, 0) if old_block.has_point(a) else a
		if b != want:
			return "grave %d at %s -> %s (wanted %s)" % [id, a, b, want]
		if g0[id].get("of") != g1[id].get("of"):
			return "grave %d lost its dead" % id
		if a != b:
			moved += 1
	if moved != Graves.SHUNT_GRAVES.size():
		return "%d graves moved, wanted %d" % [moved, Graves.SHUNT_GRAVES.size()]
	var b0 := _buried(w0)
	if b0 != _buried(w1):
		return "the buried changed: %d -> %d" % [b0.size(), _buried(w1).size()]
	for id in b0:   # each of the dead lies under a grave that names them
		var s = g1.get(b0[id])
		if s != null and int(s.get("of", -1)) != id:
			return "%d's grave %d names %s" % [id, b0[id], s.get("of")]
	var evs := _east_events(w1)
	if evs.size() != 1 or int(evs[0].data.graves) != moved:
		return "history: %s" % [evs]
	var said: String = EventText.sentence(evs[0], w1, defs)
	var p0 := Invariants.check(w0, defs)
	var p1 := Invariants.check(w1, defs)
	for p in p1:
		if not p in p0:
			return "new invariant problem: %s" % p
	print("  %d graves %s -> %s; %d graves, %d buried, unchanged; invariants %d before, %d after%s" % [moved, Graves.SHUNT_FROM, Graves.SHUNT_FROM + Vector2i(1, 0), g1.size(), b0.size(), p0.size(), p1.size(), ("; \"" + said + "\"") if said != "" else ""])
	return ""


## After the move the next palisade down x 67 can be placed, and the block still refuses what
## would touch it (now from x 68).
func the_palisade_can_go_on() -> String:
	var skip := _no_playtest()
	if skip != "":
		return skip
	var r := _load()
	if r.world == null:
		return r.error
	var w = r.world
	var why := Building.placement_problem(w, defs, "palisade_ns", REFUSED)
	if why != "":
		return "still refused: '%s'" % why
	if Building.placement_problem(w, defs, "palisade_ns", Vector2i(68, 137)) == "":
		return "the block no longer kept"
	if Building.placement_problem(w, defs, "palisade_ns", Vector2i(78, 139)) == "":
		return "the block's new east edge is not kept"
	return ""


## Saved and loaded again, nothing moves twice; a second save is the same as the first.
func it_runs_once() -> String:
	var skip := _no_playtest()
	if skip != "":
		return skip
	var r := _load()
	if r.world == null:
		return r.error
	var d1 := Codec.to_dict(r.world, defs, "t")
	var s1 := JSON.stringify(d1)
	var r2 := Codec.from_dict(JSON.parse_string(s1), defs)
	d1.erase("saved_at_utc")   # (the clock on the wall: the one field two saves always differ in)
	s1 = JSON.stringify(d1)
	if r2.world == null:
		return r2.error
	var w2 = r2.world
	if _east_events(w2).size() != 1:
		return "moved again on reload"
	var pe = w2.entities[Graves.SHUNT_PLACE_ENTITY]
	if Vector2i(int(pe.ai.graves_at[0]), int(pe.ai.graves_at[1])) != Graves.SHUNT_FROM + Vector2i(1, 0):
		return "graves_at %s after reload" % [pe.ai.graves_at]
	for id in Graves.SHUNT_GRAVES:
		var s = _graves(w2).get(id)
		if s == null or _at(s) != Graves.SHUNT_GRAVES[id] + Vector2i(1, 0):
			return "grave %d after reload" % id
	var d2 := Codec.to_dict(w2, defs, "t")
	d2.erase("saved_at_utc")
	var s2 := JSON.stringify(d2)
	if s1 != s2:
		return "a save, a load and a save differ (%d vs %d chars)" % [s1.length(), s2.length()]
	if Graves.shunt_playtest_ground(w2, defs) != 0:
		return "the pass ran on a moved world"
	return ""


## A grave laid in the block after the world was pulled (the game went on before the fix came)
## moves with the rest.
func a_grave_laid_since_moves_too() -> String:
	var skip := _no_playtest()
	if skip != "":
		return skip
	var new_id := [0]
	var r := _load(func(d):
		new_id[0] = int(d.next_id)
		d.next_id = new_id[0] + 1
		d.structures.append({"id": new_id[0], "type": "headstone", "pos": [74, 139]}))
	if r.world == null:
		return r.error
	var s = _graves(r.world).get(new_id[0])
	if s == null or _at(s) != Vector2i(75, 139):
		return "the later grave: %s" % [null if s == null else s.pos]
	if int(_east_events(r.world)[0].data.graves) != Graves.SHUNT_GRAVES.size() + 1:
		return "the count in the history"
	return ""


## A world whose block isn't as the playtest's was (a grave elsewhere, another corner) is left as it is.
func a_changed_block_is_left_alone() -> String:
	var skip := _no_playtest()
	if skip != "":
		return skip
	var r := _load(func(d):
		for s in d.structures:
			if int(s.id) == 3175:
				s.pos = [80, 150])
	if r.world == null:
		return r.error
	var pe = r.world.entities[Graves.SHUNT_PLACE_ENTITY]
	if pe.ai.has("graves_shunt") or Vector2i(int(pe.ai.graves_at[0]), int(pe.ai.graves_at[1])) != Graves.SHUNT_FROM:
		return "moved with a grave out of place"
	var r2 := _load(func(d): _place_ai(d)["graves_at"] = [70, 137])
	if r2.world == null:
		return r2.error
	if r2.world.entities[Graves.SHUNT_PLACE_ENTITY].ai.has("graves_shunt"):
		return "moved with another corner"
	return ""


func a_fresh_world_is_untouched() -> String:
	var w := World.new()
	w.found(defs, 7, UTC, true, {})
	w._defs = defs
	if Graves.shunt_match(w, defs) == "":
		return "a fresh world matched"
	var d0 := Codec.to_dict(w, defs, "t")
	if Graves.shunt_playtest_ground(w, defs) != 0:
		return "a fresh world moved"
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(d0)), defs)
	if r.world == null:
		return r.error
	var d1 := Codec.to_dict(r.world, defs, "t")
	d0.erase("saved_at_utc")
	d1.erase("saved_at_utc")
	if not _east_events(r.world).is_empty() or JSON.stringify(d1) != JSON.stringify(d0):
		return "a fresh world changed on reload"
	return ""


func the_fixtures_are_untouched() -> String:
	if fixtures == "":
		return "SKIP: no --fixtures"
	var n := 0
	for f in DirAccess.get_files_at(fixtures):
		if not f.ends_with(".json"):
			continue
		var r := Store.read_world_file(fixtures.path_join(f), defs)
		if r.world == null:
			return "%s: %s" % [f, r.error]
		n += 1
		if Graves.shunt_match(r.world, defs) == "" or not _east_events(r.world).is_empty():
			return "%s matched" % f
		var pe = r.world.entities.get(int(r.world.place_ids.get("homestead", -1)))
		if pe != null and pe.ai.has("graves_shunt"):
			return "%s stamped" % f
	print("  %d fixtures left alone" % n)
	return ""
