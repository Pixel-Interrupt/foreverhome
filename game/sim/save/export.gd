extends RefCounted
## World exports: the save document plus every definition it was played with, so a file
## is a self-contained backup and a self-contained piece of balance data
## (scripts/analyse_export.py reads it). Import reads the same file back.

const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")


## 0.79: `frozen` (Store.frozen_docs: each frozen map's document, by key) and the world's atlas
## ride along (`maps`, `atlas`), so an export is the whole world, every map of it. The live map is
## the document itself, as before (scripts/analyse_export.py reads it as it always did).
static func build(w, defs, game_version: String, frozen := {}) -> Dictionary:
	var d := Codec.to_dict(w, defs, game_version)
	d["exported_at_utc"] = Codec.utc_now()
	if "atlas" in w and not w.atlas.is_empty():
		var Store = load("res://sim/save/store.gd")
		d["atlas"] = Store.atlas_doc(w)
		d["maps"] = frozen
	d["definitions"] = defs.snapshot()
	return d


static func text(w, defs, game_version: String, frozen := {}) -> String:
	return Codec.to_json(build(w, defs, game_version, frozen), "\t")


static func file_name(w) -> String:
	return "foreverhome-%s-day%d.json" % [Time.get_date_string_from_system(), Clock.day(w.time) + 1]


## Writes the export into each folder that will take it. Returns the paths written.
static func write(w, defs, game_version: String, dirs: Array, frozen := {}) -> Array:
	if ("arena" in w and not w.arena.is_empty()) or ("dreaming" in w and not w.dreaming.is_empty()):
		return []   # 0.66: an Arena's world is never written out (0.84: nor a dream)
	var body := text(w, defs, game_version, frozen)
	var name := file_name(w)
	var out := []
	for d: String in dirs:
		if d == "":
			continue
		var abs_dir := ProjectSettings.globalize_path(d)
		DirAccess.make_dir_recursive_absolute(abs_dir)
		var path := abs_dir.path_join(name)
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			continue
		f.store_string(body)
		f.close()
		out.append(path)
	return out
