extends SceneTree
## 1.1 (import_paths; the Appsec session's review of the 1.1 export): an imported world file can't write
## outside the world's folder. Its maps' names must be real map keys that its own world map lists, each
## map must be a world, and at start-up only a journal of the game's own trial moves is obeyed.
## sim/save/store.gd `maps_refusal`, `map_file`; sim/save/trial.gd `_steps_ours`.
##   godot --headless --path game --script res://tools/check_import110.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Export := preload("res://sim/save/export.gd")
const Trial := preload("res://sim/save/trial.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-24T00:00:00Z"
const V := "1.1-check"

var defs
var top := ""
var _doc := {}


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	top = ProjectSettings.globalize_path("user://check_import110")
	_rm(top)
	DirAccess.make_dir_recursive_absolute(top)
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["a_sound_file_still_imports", "a_map_named_to_climb_out_is_refused", "a_map_off_its_world_map_is_refused",
			"a_map_that_isnt_a_world_is_refused", "a_map_file_name_is_never_a_path", "only_the_games_own_journal_is_obeyed",
			"the_games_own_journal_is_still_finished"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	_rm(top)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

## A whole-world export of a fresh made world, with one other land ("1,1") frozen in it.
func _export() -> Dictionary:
	if _doc.is_empty():
		var w := World.new()
		w.found(defs, 5, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(5, "0,1")})
		Atlas.begin_world(w, defs, "0,1")
		w._defs = defs
		_doc = Export.build(w, defs, V, {})
		_doc["maps"] = {"1,1": Codec.to_dict(w, defs, V)}
	return _doc.duplicate(true)


func _read(doc: Dictionary, name: String) -> Dictionary:
	var path := top.path_join(name + ".json")
	Store.write_text(path, Codec.to_json(doc))
	return Store.read_world_file(path, defs)


## Every file under `dir`, as paths relative to it.
func _files(dir: String, rel := "") -> Array:
	var out := []
	var d := DirAccess.open(dir.path_join(rel))
	if d == null:
		return out
	for f in d.get_files():
		out.append(rel.path_join(f))
	for sub in d.get_directories():
		out.append_array(_files(dir, rel.path_join(sub)))
	return out


func _rm(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(dir.path_join(f))
	for sub in d.get_directories():
		_rm(dir.path_join(sub))
	DirAccess.remove_absolute(dir)


# --- scenarios ------------------------------------------------------------------------------

func a_sound_file_still_imports() -> String:
	var got := _read(_export(), "sound")
	if got.world == null or String(got.error) != "":
		return "a real export should import: %s" % got.error
	if (got.maps as Dictionary).size() != 1 or not got.maps.has("1,1"):
		return "its other map should come with it: %s" % [got.maps.keys()]
	return ""


func a_map_named_to_climb_out_is_refused() -> String:
	for bad in ["../../trial_journal", "../world/world", "1,1/../../x", "/tmp/x", "1,1\n", " 1,1", "1,1.json"]:
		var doc := _export()
		doc.maps[bad] = doc.maps["1,1"].duplicate(true)
		var got := _read(doc, "climb")
		if got.world != null or String(got.error) == "":
			return "a map named %s should refuse the whole file" % JSON.stringify(bad)
		if (got.get("maps", {}) as Dictionary).size() != 0:
			return "and hand on no maps (%s)" % JSON.stringify(bad)
	# end to end: the importer the screen uses has nothing to write, and the world folder is untouched
	var st := Store.new(top.path_join("importer/world"))
	var doc2 := _export()
	doc2.maps["../../trial_journal"] = {"format": Codec.FORMAT, "op": "begin", "steps": [["world", "trials/1/world"]]}
	var got2 := _read(doc2, "journal")
	if got2.world != null:
		return "the planted journal's file should be refused"
	if FileAccess.file_exists(top.path_join("importer/trial_journal.json")) or not _files(top.path_join("importer")).is_empty():
		return "nothing should be written beside the world: %s" % [_files(top.path_join("importer"))]
	st = null
	return ""


func a_map_off_its_world_map_is_refused() -> String:
	var doc := _export()
	doc.maps["99,99"] = doc.maps["1,1"].duplicate(true)
	var got := _read(doc, "off")
	if got.world != null or String(got.error) == "":
		return "a map its own world map doesn't list should refuse the file"
	return ""


func a_map_that_isnt_a_world_is_refused() -> String:
	for v in [{"op": "begin", "steps": []}, "text", 3, [], {"format": Codec.FORMAT + "-not"}]:
		var doc := _export()
		doc.maps["1,1"] = v
		var got := _read(doc, "notworld")
		if got.world != null or String(got.error) == "":
			return "a map that isn't a world (%s) should refuse the file" % JSON.stringify(v)
	return ""


func a_map_file_name_is_never_a_path() -> String:
	for k in ["../../trial_journal", "..\\..\\x", "a/b", "1,1"]:
		var f := Store.map_file(k)
		if "/" in f or "\\" in f or ".." in f:
			return "map_file(%s) = %s should be one plain file name" % [JSON.stringify(k), f]
	if Store.map_file("3,-1") != "3_-1.json":
		return "a real key's file name should be as before: %s" % Store.map_file("3,-1")
	return ""


## A journal that isn't the game's own (a step naming some other place, an op it never writes) is set
## aside and nothing is moved.
func only_the_games_own_journal_is_obeyed() -> String:
	for j in [{"op": "begin", "steps": [["world", "../elsewhere"]]}, {"op": "begin", "steps": [["world", "trials/1/../../x"]]},
			{"op": "wipe", "steps": [["world", "kept_world"]]}, {"op": "begin", "steps": [["world"]]},
			{"op": "begin", "steps": [[1, "kept_world"]]}, {"op": "back", "steps": [["../world", "world"]]}]:
		var base := top.path_join("journal")
		_rm(base)
		var wd := base.path_join("world")
		DirAccess.make_dir_recursive_absolute(wd)
		Store.write_text(wd.path_join("world.json"), "{}")
		Store.write_text(base.path_join(Trial.JOURNAL), JSON.stringify(j))
		var said := Trial.recover(wd)
		if not FileAccess.file_exists(wd.path_join("world.json")):
			return "a journal not the game's own moved the world (%s)" % JSON.stringify(j)
		if FileAccess.file_exists(base.path_join(Trial.JOURNAL)) or not FileAccess.file_exists(base.path_join(Trial.JOURNAL + ".bad")):
			return "and should be set aside as .bad (%s; said '%s')" % [JSON.stringify(j), said]
	return ""


## The game's own half-done switch is still finished at start-up.
func the_games_own_journal_is_still_finished() -> String:
	var base := top.path_join("own")
	_rm(base)
	var wd := base.path_join("world")
	DirAccess.make_dir_recursive_absolute(wd)
	Store.write_text(wd.path_join("world.json"), "{}")
	Store.write_text(base.path_join(Trial.JOURNAL), JSON.stringify({"op": "begin", "steps": [["world", Trial.KEPT], [Trial.ARENA, Trial.KEPT_ARENA]]}))
	var said := Trial.recover(wd)
	if not FileAccess.file_exists(base.path_join(Trial.KEPT).path_join("world.json")) or FileAccess.file_exists(base.path_join(Trial.JOURNAL)):
		return "the game's own begin should be finished: '%s'" % said
	return ""
