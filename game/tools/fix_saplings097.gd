extends SceneTree
## One-off (the designer's world, 2026-12-21): young plantings on a forest path, or sung onto ground a
## stump song shouldn't take (a berry thicket), removed; a stump sung on woods gets the forest floor
## the song now leaves. FIX_IN, FIX_OUT (unset: list only).
const Defs := preload("res://sim/defs/defs.gd")
const Codec := preload("res://sim/save/codec.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Work := preload("res://sim/systems/work.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

func _initialize() -> void:
	var defs = Defs.new()
	defs.load_dir("res://data")
	var d = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("FIX_IN")))
	var ver := String(d.get("game_version", ""))
	var w = Codec.from_dict(d, defs).world
	var out := OS.get_environment("FIX_OUT")
	var gone := []
	var floored := []
	var by := {}
	for s in w.structures.duplicate():
		var sd: Dictionary = defs.get_def("structures", String(s.type))
		if not sd.has("grows"):
			continue
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		var ter := String(w.map.terrain_at(p))
		var pk := Paths.at(w, p)
		var key := "%s on %s%s" % [s.type, ter, (" + " + pk) if pk != "" else ""]
		by[key] = int(by.get(key, 0)) + 1
		var why := ""
		if pk != "" and defs.get_def("paths", pk).has("looks"):
			why = "on a %s" % pk
		elif String(s.type) == "young_tree" and ter == "berry_thicket":
			why = "sung onto a berry thicket"
		if why != "":
			gone.append("%s %s at %s (%s)" % [s.type, s.id, p, why])
			w.structures.erase(s)
		elif String(s.type) == "young_tree" and ter == "forest":
			floored.append("%s at %s" % [s.id, p])
			Work.work_out(w, defs, p, "forest_floor")
	w.index_structures(defs)
	print("PLANTINGS: ", by)
	print("REMOVE: ", gone)
	print("FLOOR: ", floored)
	if out != "":
		w.save_seq = int(w.save_seq) + 1
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(Codec.to_json(Codec.to_dict(w, defs, ver)))
		f.close()
		print("WROTE save_seq ", w.save_seq)
		var r = Codec.from_dict(JSON.parse_string(FileAccess.get_file_as_string(out)), defs).world
		print("RELOADED structures ", r.structures.size(), " invariants: ", Invariants.check(r, defs))
		print("ORIGINAL invariants: ", Invariants.check(Codec.from_dict(JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("FIX_IN"))), defs).world, defs))
	quit(0)
