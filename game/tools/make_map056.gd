extends SceneTree
## 0.56 (the bigger map): grows the hand-made map (data/maps/slice_region, 384 x 320) to 768 x 640
## round it, into data/maps/grown_region (where every world saved before 0.56 is moved: format 15),
## by the rules new worlds' maps are made by (systems/mapgen.gd `grow`): the
## old block tile for tile, and everything that stood or lived on it where it was; new land east
## and south with eight villages, their people, stores, fields and pens, hills, meres, rivers (the
## old streams run on), roads joining the old east road and south track, ruins, and the gates moved
## to the new edges (their ids kept: the far places' traders find them there).
##
##   godot --headless --path game --script res://tools/make_map056.gd -- [--seed 56] [--avoid-world /abs/world.json] [--write]
##
## Without --write it makes the map and says whether it is what data/ has. The grown map carries
## `grown` (version, seed, the old block's size, the old gates, the names it avoided), so the same
## call makes the same map: tools/check_map056.gd holds that it does. `--avoid-world`: names of a
## world's people (living, dead and pending) given to nobody new. Tools only.

const Defs := preload("res://sim/defs/defs.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Args := preload("res://tools/args.gd")

const SIZE := Vector2i(768, 640)
const FROM := "slice_region"
const TO := "grown_region"
const LISTS := ["structures", "places", "people", "bonds", "opinions", "stores", "livestock"]


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var t := Time.get_ticks_usec()
	var made := grow(defs, args)
	if made.has("error"):
		print("FAIL " + made.error)
		quit(1)
		return
	print("GROWN in %.0f ms: %s" % [(Time.get_ticks_usec() - t) / 1000.0, made.timing])
	var meta: Dictionary = made.meta
	var homes := {}
	for b in meta.bonds:
		if String(b.type) == "home":
			homes[String(b.b)] = int(homes.get(String(b.b), 0)) + 1
	for p in meta.places:
		print("PLACE %s \"%s\" %s: %d people" % [p.id, p.label, p.area, int(homes.get(String(p.id), 0))])
	print("GATES %s" % [meta.gates])
	var rows_text := "\n".join(made.rows) + "\n"
	var meta_text := JSON.stringify({"schema": 1, "map": Mapgen._whole(meta)}, " ", false)
	var dir := ProjectSettings.globalize_path("res://data/maps/" + TO)
	var same: bool = FileAccess.get_file_as_string(dir.path_join("terrain.txt")) == rows_text \
			and FileAccess.get_file_as_string(dir.path_join("map.json")) == meta_text
	print("SAME AS DATA" if same else "DIFFERS FROM DATA")
	if args.has("write"):
		var f := FileAccess.open(dir.path_join("terrain.txt"), FileAccess.WRITE)
		f.store_string(rows_text)
		f.close()
		f = FileAccess.open(dir.path_join("map.json"), FileAccess.WRITE)
		f.store_string(meta_text)
		f.close()
		print("WROTE %s" % dir)
	quit(0)


## {rows, meta, timing} or {error}: the map grown from the old block as data/ has it.
static func grow(defs, args: Dictionary) -> Dictionary:
	var src: Dictionary = defs.maps[FROM]
	var base := {"meta": src.meta, "rows": src.rows}
	var g: Dictionary = defs.maps[TO].meta.get("grown", {}) if defs.maps.has(TO) else {}
	var seed_v := int(args.get("seed", g.get("seed", 56)))
	var avoid: Array = g.get("avoid", []).duplicate()
	if args.has("avoid-world"):
		var d = JSON.parse_string(FileAccess.get_file_as_string(String(args["avoid-world"])))
		if not d is Dictionary:
			return {"error": "can't read %s" % args["avoid-world"]}
		var seen := {}
		for e in d.get("entities", []):
			if String(e.get("kind", "")) == "person":
				seen[String(e.name).get_slice(",", 0)] = true
		for c in d.get("pending", []):
			seen[String(c.get("name", ""))] = true
		avoid = seen.keys()
		avoid.sort()
	# 0.87: drawn with the names it was first drawn with (tools/names_056.json), the data's lists
	# put back after: Gaelic names came into the data for new people, not for this map's
	var frozen = JSON.parse_string(FileAccess.get_file_as_string("res://tools/names_056.json"))
	var kept := {"": defs.config.newcomers.names}
	defs.config.newcomers.names = frozen.newcomers
	for folk in frozen.peoples:
		if defs.has("peoples", folk):
			kept[folk] = defs.get_def("peoples", folk).names
			defs.get_def("peoples", folk).names = frozen.peoples[folk]
	var res: Dictionary = Mapgen.grow(defs, seed_v, base, SIZE.x, SIZE.y, avoid)
	defs.config.newcomers.names = kept[""]
	for folk in kept:
		if folk != "":
			defs.get_def("peoples", folk).names = kept[folk]
	var out := {}
	for k in base.meta:
		out[k] = base.meta[k].duplicate(true) if base.meta[k] is Dictionary or base.meta[k] is Array else base.meta[k]
	out["id"] = TO
	out["notes"] = "The slice region (data/maps/slice_region: Vertical Slice 1's hand-made region, grown east and south in Slice 7) grown again in 0.56 to 768 x 640 round its 384 x 320, which is here tile for tile with everything on it where it was: every world saved before 0.56 moved here (world format 15). The new land was made by tools/make_map056.gd (sim/systems/mapgen.gd, the rules a new world's map is made by), once. Positions are [x, y] tiles from the top-left."
	out["size"] = [SIZE.x, SIZE.y]
	for k in LISTS:
		var list: Array = out.get(k, []).duplicate(true)
		list.append_array(res.meta.get(k, []))
		out[k] = list
	out["gates"] = res.meta.gates
	out["grown"] = {"version": Mapgen.VERSION, "seed": seed_v, "from": [base.meta.size[0], base.meta.size[1]], "gates": base.meta.get("gates", []).duplicate(true), "avoid": avoid}
	# key order as the hand-made map.json has it, `grown` last
	var ordered := {}
	for k in ["id", "label", "notes", "size", "spawn", "structures", "places", "people", "bonds", "opinions", "stores", "livestock", "gates", "passers_by", "grown"]:
		if out.has(k):
			ordered[k] = out[k]
	for k in out:
		if not ordered.has(k):
			ordered[k] = out[k]
	return {"rows": res.rows, "meta": ordered, "timing": res.timing}
