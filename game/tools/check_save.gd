extends SceneTree
## The save layer's guarantees, one scenario each. tests/test_save.py runs it.
##   godot --headless --path game --script res://tools/check_save.gd -- \
##       --dir /abs/empty/tmp --fixtures /abs/fixtures/saves
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const Migrate := preload("res://sim/save/migrate.gd")
const Export := preload("res://sim/save/export.gd")
const Commands := preload("res://sim/core/commands.gd")
const Args := preload("res://tools/args.gd")

const V := "test"

var defs: Defs
var out_root := ""
var fixtures := ""
var _n := 0


func _initialize() -> void:
	var args := Args.parse()
	out_root = args.get("dir", "")
	fixtures = args.get("fixtures", "")
	if out_root == "":
		print("--dir is required")
		quit(2)
		return
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["round_trip_is_exact", "float_precision", "rng_continues", "deterministic",
			"save_seq_rises", "killed_between_renames", "partial_tmp_ignored", "damaged_main_uses_prev",
			"all_damaged_is_fatal", "no_files_means_new_world", "newer_format_refused_untouched",
			"missing_definitions_reported", "aliases_resolve", "new_need_starts_full",
			"export_carries_definitions", "import_replaces_and_backs_up", "wipe_moves_aside", "fixtures_load",
			"background_saves_land_in_order", "background_then_sync_in_order", "v1_world_moves_onto_the_map",
			"walk_in_progress_survives_a_save"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers -------------------------------------------------------------------------

func _fresh_dir() -> String:
	_n += 1
	var d := out_root.path_join("case%d" % _n)
	DirAccess.make_dir_recursive_absolute(d)
	return d


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	return w


## The save form minus the wall-clock stamp, for comparing two worlds.
func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, V)
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _write(path: String, text: String) -> void:
	Store.write_text(path, text)


# --- scenarios: each returns "" or what went wrong -----------------------------------

func round_trip_is_exact() -> String:
	var s := Store.new(_fresh_dir())
	var w := _world()
	Commands.apply(w, defs, {"type": "wait", "hours": 5})
	s.save(w, defs, V)
	var r := s.load_world(defs)
	for k in ["world", "fatal", "problems", "source"]:
		if not r.has(k):
			return "load result has no \"%s\"" % k
	if r.world == null:
		return "didn't load: " + r.fatal
	return "" if _form(r.world) == _form(w) else "loaded world differs from the saved one"


func float_precision() -> String:
	var s := Store.new(_fresh_dir())
	var w := _world()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 200:  # Godot's float parsing isn't exact: quantizing must make every value survive
		w.entities[w.pc].needs["food"] = rng.randf_range(0.0, 100.0) / 3.0
		w.entities[w.pc].health = rng.randf_range(0.0, 100.0)
		s.save(w, defs, V)
		var got = s.load_world(defs).world.entities[w.pc]
		if got.needs["food"] != w.entities[w.pc].needs["food"] or got.health != w.entities[w.pc].health:
			return "a float changed across save and load: %.17f vs %.17f" % [got.needs["food"], w.entities[w.pc].needs["food"]]
	return ""


func rng_continues() -> String:
	var s := Store.new(_fresh_dir())
	var w := _world()
	for i in 3:
		w.rng.randi()
	s.save(w, defs, V)
	var w2: World = s.load_world(defs).world
	for i in 20:
		if w.rng.randi() != w2.rng.randi():
			return "draw %d differs after loading" % i
	return ""


func deterministic() -> String:
	var a := _world(42)
	var b := _world(42)
	for w in [a, b]:
		for h in [1, 8, 3]:
			Commands.apply(w, defs, {"type": "wait", "hours": h})
	return "" if _form(a) == _form(b) else "same seed and commands gave different worlds"


func save_seq_rises() -> String:
	var dir := _fresh_dir()
	var s := Store.new(dir)
	var w := _world()
	for i in 3:
		s.save(w, defs, V)
	if w.save_seq != 3:
		return "save_seq is %d after 3 saves" % w.save_seq
	var prev := Store.read_world_file(dir.path_join(Store.PREV), defs)
	return "" if prev.world != null and prev.world.save_seq == 2 else "world.prev.json isn't the save before"


func killed_between_renames() -> String:
	# Killed after world.json became world.prev.json but before the new file moved in.
	var dir := _fresh_dir()
	var s := Store.new(dir)
	var w := _world()
	s.save(w, defs, V)
	Commands.apply(w, defs, {"type": "wait", "hours": 2})
	w.save_seq += 1
	_write(dir.path_join(Store.TMP), Codec.to_json(Codec.to_dict(w, defs, V)))
	DirAccess.rename_absolute(dir.path_join(Store.MAIN), dir.path_join(Store.PREV))
	var r := s.load_world(defs)
	if r.world == null or r.source != Store.TMP:
		return "expected the complete newer tmp file, got %s" % r.source
	return "" if r.world.time == w.time else "loaded the older state"


func partial_tmp_ignored() -> String:
	var dir := _fresh_dir()
	var s := Store.new(dir)
	var w := _world()
	s.save(w, defs, V)
	var full := Codec.to_json(Codec.to_dict(w, defs, V))
	_write(dir.path_join(Store.TMP), full.substr(0, full.length() / 2))  # killed mid-write
	var r := s.load_world(defs)
	if r.world == null or r.source != Store.MAIN:
		return "a half-written tmp file should be skipped, got %s" % r.source
	return "" if not r.problems.is_empty() else "the damaged tmp file wasn't reported"


func damaged_main_uses_prev() -> String:
	var dir := _fresh_dir()
	var s := Store.new(dir)
	var w := _world()
	s.save(w, defs, V)
	s.save(w, defs, V)
	_write(dir.path_join(Store.MAIN), "{\"format\": \"foreverhome-world\", \"format_ver")
	var r := s.load_world(defs)
	return "" if r.world != null and r.source == Store.PREV else "didn't fall back to world.prev.json"


func all_damaged_is_fatal() -> String:
	var dir := _fresh_dir()
	var s := Store.new(dir)
	_write(dir.path_join(Store.MAIN), "garbage")
	var r := s.load_world(defs)
	if r.world != null or r.fatal == "":
		return "unreadable files must stop the game, not found a new world over them"
	return ""


func no_files_means_new_world() -> String:
	var r := Store.new(_fresh_dir()).load_world(defs)
	return "" if r.world == null and r.fatal == "" else "an empty folder should mean 'found a world'"


func newer_format_refused_untouched() -> String:
	var dir := _fresh_dir()
	var s := Store.new(dir)
	var d := Codec.to_dict(_world(), defs, V)
	d.format_version = Migrate.LATEST + 1
	var text := Codec.to_json(d)
	_write(dir.path_join(Store.MAIN), text)
	var r := s.load_world(defs)
	if r.world != null or r.fatal.find("newer version") < 0:
		return "a newer world must be refused with a reason, got: %s" % r.fatal
	return "" if FileAccess.get_file_as_string(dir.path_join(Store.MAIN)) == text else "the newer world was modified"


func missing_definitions_reported() -> String:
	var d := Codec.to_dict(_world(), defs, V)
	d.entities[1].needs["ghost_need"] = 50.0
	d.entities[1].inventory.append({"item": "ghost_item", "qty": 2, "spoil": 0.0})
	var r := Codec.from_dict(d, defs)
	if r.world == null:
		return "should still load: " + r.error
	var p := " | ".join(r.problems)
	return "" if p.find("ghost_need") >= 0 and p.find("ghost_item") >= 0 else "problems not reported: " + p


func aliases_resolve() -> String:
	var d := Codec.to_dict(_world(), defs, V)
	d.entities[1].inventory.append({"item": "old_berries", "qty": 3, "spoil": 0.0})
	var saved: Dictionary = defs.aliases
	defs.aliases = {"items": {"old_berries": "berries"}}
	var r := Codec.from_dict(d, defs)
	defs.aliases = saved
	var inv: Array = r.world.entities[r.world.pc].inventory
	return "" if inv[-1].item == "berries" and r.problems.is_empty() else "renamed item didn't resolve"


func new_need_starts_full() -> String:
	var d := Codec.to_dict(_world(), defs, V)
	d.entities[1].needs.erase("belonging")  # as if belonging was added to the data after this save
	var r := Codec.from_dict(d, defs)
	return "" if r.world.entities[r.world.pc].needs.get("belonging") == 100.0 else "a new need wasn't added"


func export_carries_definitions() -> String:
	var dir := _fresh_dir()
	var w := _world()
	var paths := Export.write(w, defs, V, [dir])
	if paths.size() != 1:
		return "export wasn't written"
	var doc = JSON.parse_string(FileAccess.get_file_as_string(paths[0]))
	if doc.data_fingerprint != defs.fingerprint:
		return "fingerprint missing"
	for k in defs.counts():
		if doc.definitions[k].size() != defs.counts()[k]:
			return "export is missing %s definitions" % k
	var r := Store.read_world_file(paths[0], defs)
	return "" if r.world != null and _form(r.world) == _form(w) else "the export doesn't read back as the same world"


func import_replaces_and_backs_up() -> String:
	var dir := _fresh_dir()
	var s := Store.new(dir)
	var current := _world(1)
	for i in 5:
		s.save(current, defs, V)  # save_seq 5
	var other := _world(2)
	Commands.apply(other, defs, {"type": "wait", "hours": 20})
	other.save_seq = 2  # an old backup: its seq is lower than the world it replaces
	var backup := Export.text(current, defs, V)
	if s.replace_with(other, current, defs, V, backup) != OK:
		return "replace failed"
	var r := s.load_world(defs)
	if r.world == null or r.world.world_seed != 2:
		return "the imported world didn't win on load"
	if r.world.save_seq <= 5:
		return "imported save_seq %d isn't past the old world's" % r.world.save_seq
	return "" if DirAccess.get_files_at(dir.path_join("backups")).size() == 1 else "no backup of the replaced world"


func wipe_moves_aside() -> String:
	var dir := _fresh_dir()
	var s := Store.new(dir)
	s.save(_world(), defs, V)
	var to := s.wipe()
	if to == "" or s.has_world():
		return "files still in place"
	return "" if FileAccess.file_exists(to.path_join(Store.MAIN)) else "files weren't kept"


## Every old-format save in fixtures/saves must still load: the Foreverhome rule.
func fixtures_load() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var names := DirAccess.get_files_at(fixtures)
	if names.is_empty():
		return "no fixtures found"
	for n in names:
		if not n.ends_with(".json"):
			continue
		var r := Store.read_world_file(fixtures.path_join(n), defs)
		if r.world == null:
			return "%s: %s" % [n, r.error]
	return ""


func background_saves_land_in_order() -> String:
	var s := Store.new(_fresh_dir())
	var w := _world()
	for h in [1, 2, 3]:
		Commands.apply(w, defs, {"type": "wait", "hours": h})
		s.save_async(w, defs, V)
	s.flush()
	if s.busy() or s.last_error != OK:
		return "flush left work undone (error %d)" % s.last_error
	var r := s.load_world(defs)
	if r.world == null or r.world.save_seq != 3:
		return "expected the third save on disk, got %s" % (r.world.save_seq if r.world else "nothing")
	return "" if r.world.time == w.time else "the newest state wasn't the one written"


func background_then_sync_in_order() -> String:
	var s := Store.new(_fresh_dir())
	var w := _world()
	s.save_async(w, defs, V)
	Commands.apply(w, defs, {"type": "wait", "hours": 1})
	s.save(w, defs, V)  # must not be overtaken by the background save
	var r := s.load_world(defs)
	return "" if r.world.save_seq == 2 and r.world.time == w.time else "an older save landed last"


func v1_world_moves_onto_the_map() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v1_founded_day2.json"), defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	if w.map_id != "grown_region" or w.map == null:   # (0.56: the slice map grown, where every world saved before it moves)
		return "not attached to the slice map"
	if w.pc_entity().pos != w.map.spawn:
		return "the character should arrive at the spawn, is at %s" % w.pc_entity().pos
	var laid: Array = w.structures.filter(func(s): return not String(s.type) in ["cairn", "wooden_gate", "stone_gate"])   # (0.95: cairns over the hidden caches and gates where walls cross roads come on load)
	if laid.size() != defs.maps["grown_region"].meta.structures.size():
		return "the map's structures weren't laid out (%d of %d)" % [laid.size(), defs.maps["grown_region"].meta.structures.size()]
	var ids := {}
	for s in w.structures:
		if ids.has(s.id) or w.entities.has(s.id):
			return "structure id %d collides" % s.id
		ids[s.id] = true
	return ""


func walk_in_progress_survives_a_save() -> String:
	var s := Store.new(_fresh_dir())
	var w := _world()
	var to: Vector2i = w.pc_entity().pos + Vector2i(6, 0)
	var err := Commands.apply(w, defs, {"type": "walk_to", "x": to.x, "y": to.y})
	if err != "":
		return err
	Commands.apply(w, defs, {"type": "advance", "seconds": 55})
	s.save(w, defs, V)
	var w2: World = s.load_world(defs).world
	for i in 40:
		Commands.apply(w, defs, {"type": "advance", "seconds": 5})
		Commands.apply(w2, defs, {"type": "advance", "seconds": 5})
	return "" if _form(w) == _form(w2) else "the walk went differently after loading"
