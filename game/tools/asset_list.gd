extends RefCounted
## 1.4 (asset_manager): every picture the game shows, by id, with who made it: read from the game's own
## tables, art/sources.json (the files), and art/made/index.json (what artists have made since).
## `all(defs)`: [{id, type, label, size, slot, parts: [{by, band, licence, ...}], image: Callable -> Image}].
## `slot`: an artist's picture can be sent for it (all are asked for by view/assets.gd; a landscape may be too large to send).

const Assets := preload("res://view/assets.gd")
const Pictures := preload("res://view/pictures.gd")
const TileArt := preload("res://view/tile_art.gd")
const GodArt := preload("res://view/god_art.gd")
const GearArt := preload("res://view/gear_art.gd")

const OURS := {"by": "foreverhome", "band": "ai", "licence": "GPL-3.0"}
const LAND := {"by": "kenney", "band": "adapted", "licence": "CC0", "work": "Roguelike/RPG pack"}
const FOLK := {"by": "kenney_people", "band": "adapted", "licence": "CC0", "work": "Roguelike Characters"}
const SENDABLE := 64 * 1024   # pixels: the most a picture sent through the site may have (artists/intake/png.mjs, MOST_PIXELS)
const PATH_NOTE := "One sheet of 16-pixel squares, clear where the ground shows. Top left, three by three: the corners, sides, and middle of a wide path. Down the right: three more middles. Along the bottom: the four inside corners."
const FOREST_NOTE := "One sheet of 16-pixel squares, one for each way the track can join the squares beside it. Keep each square's openings where they are."
const WORN_NOTE := "Drawn over a person, where it lies on them. The game dyes it for things of another colour, so keep it to a few shades of one colour."
const FOLK_NOTES := {
	"bodies": "Two faces across, for each of three skins. The game tints them for other peoples.",
	"trousers": "Trousers on the left and the shoes that go with them on the right, in two shades. The game dyes the trousers.",
	"shirts": "Four cuts across, in four styles. Keep them pale: the game dyes them.",
	"hair": "Blocks of four by four squares, a colour to each: cuts of hair, then beards. Keep the face clear.",
	"hats": "A wide-brimmed hat and a peaked cap. The game dyes them.",
}
const WINTER_GROUND_NOTE := "Snow and frost over the same ground as its other seasons. The game puts its own banks and edges round it."
const UNLIT_NOTE := "As it stands with its fire or light out: the same size as when it is lit."
const WINTER_BUILDING_NOTE := "As it stands in winter: the same size as the building in the other seasons."
const FIELD_STAGES := ["bare", "sprouting", "growing", "ripe", "failed"]
const SCENES := {"title": ["country-platform-back", "country-platform-forest", "country-platform-tileset"],
		"credits": ["parallax-forest-back-trees", "parallax-forest-lights", "parallax-forest-middle-trees", "parallax-forest-front-trees"],
		"lands": ["town-at-dusk", "magic-cliffs", "mountain-dusk"]}

static var _sources = null


static func sources() -> Array:
	if _sources == null:
		_sources = JSON.parse_string(FileAccess.get_file_as_string("res://art/sources.json"))
	return _sources


## Who made a file of ours ({} for one no row names).
static func source(file: String) -> Dictionary:
	for r in sources():
		if file.trim_prefix("res://").match(String(r.files)):
			return r
	return {}


static var _makers = null

static func makers() -> Dictionary:
	if _makers == null:
		_makers = JSON.parse_string(FileAccess.get_file_as_string("res://art/makers.json"))
	return _makers


static func all(defs) -> Array:
	var out := []
	for id: String in defs.ids("items"):
		var d: Dictionary = defs.get_def("items", id)
		_file(out, "item:" + id, "Item", d.label, "res://art/icons/%s.png" % d.get("icon", ""))
	for f: String in _pngs("res://art/stats"):
		var id := f.trim_prefix("FH_stat_").trim_suffix(".png")
		_file(out, "stat:" + id, "Button and reading", _named(id), "res://art/stats/" + f)
	for f: String in _pngs("res://art/spells"):
		var id := f.trim_prefix("FH_spell_").trim_suffix(".png")
		_file(out, "spell:" + id, "Spell", defs.get_def("spells", id).get("label", id), "res://art/spells/" + f)
	for id: String in defs.ids("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if bool(d.get("loose", false)) or d.has("crop") or id == "field":
			continue   # (a pile is its first thing's icon; a field has its own stages)
		_drawn(out, "structure:" + id, "Building", d.label, _structure_parts(d), func(): return TileArt.structure(d).get_image())
		if burns(d):
			_drawn(out, "structure:%s:unlit" % id, "Building, unlit", d.label + ", unlit", _structure_parts(d), func(): return TileArt.structure(d, false).get_image())
			out[-1]["note"] = UNLIT_NOTE
		if TileArt.takes_snow(d):
			_drawn(out, "structure:%s:winter" % id, "Building in winter", d.label + ", in winter", _snowed(_structure_parts(d)), func(): return TileArt.in_winter(d, TileArt.structure(d)).get_image())
			out[-1]["note"] = WINTER_BUILDING_NOTE
	for stage: String in FIELD_STAGES:
		var key: String = "" if stage == "bare" else stage
		_drawn(out, "field:" + stage, "Field", "Field, " + stage, [LAND, OURS], func(): return TileArt.field({"footprint": [1, 1]}, key).get_image())
	for id: String in defs.ids("animals"):
		var d: Dictionary = defs.get_def("animals", id)
		if TileArt.ANIMALS.has(id):
			_drawn(out, "animal:" + id, "Animal", d.label, [OURS], func(): return TileArt.animal(d, Color.WHITE).get_image())
			for way in [["front", "coming"], ["back", "going"]]:   # 1.5 (cow_up_and_down): in a cart's shafts
				var turned := "%s:%s" % [id, way[0]]
				if TileArt.ANIMALS.has(turned):
					_drawn(out, "animal:" + turned, "Animal", "%s in harness, %s" % [d.label, way[1]], [OURS], func(): return TileArt.animal({"id": turned}, Color.WHITE).get_image())
	var seen := {}
	for id: String in defs.ids("terrain"):
		var t: Dictionary = defs.get_def("terrain", id)
		var lid := TileArt.look_id(t)
		if lid == "" or seen.has(lid):
			continue
		seen[lid] = true
		var look := TileArt._look(t)
		for v in mini(TileArt.VARIANTS, look.v.size()):
			_drawn(out, "terrain:%s:%d" % [lid, v], "Ground", "%s, %d" % [t.label, v + 1], _ground_parts(look, v), func(): return TileArt._terrain_image(look, v, 0))
	seen.clear()
	for id: String in defs.ids("terrain"):
		var t: Dictionary = defs.get_def("terrain", id)
		var lid := TileArt.look_id(t)
		if lid == "" or seen.has(lid):
			continue
		seen[lid] = true
		var look := TileArt._look(t)
		for v in mini(TileArt.VARIANTS, look.v.size()):
			_drawn(out, "winter:%s:%d" % [lid, v], "Ground in winter", "%s in winter, %d" % [t.label, v + 1], _snowed(_ground_parts(look, v)), func(): return winter_tile(defs, id, v))
			out[-1]["note"] = WINTER_GROUND_NOTE
	for id: String in defs.ids("paths"):
		_drawn(out, "path:" + id, "Path", defs.get_def("paths", id).label, [LAND, OURS], func(): return TileArt.path_sheet(defs, id))
		out[-1]["note"] = FOREST_NOTE if bool(TileArt.path_look(defs, id).get("forest", false)) else PATH_NOTE
	for g: String in GodArt.DISC:
		_drawn(out, "god:" + g, "God", g, [OURS], func(): return GodArt.card(g).get_image())
	for s: String in GearArt.SHAPES:
		var sh: Dictionary = GearArt.SHAPES[s]
		if sh.get("draw", "-") != "":   # (plain clothes are the shirt itself)
			_drawn(out, "worn:" + s, "Worn and held", _named(s), [FOLK if sh.has("cell") else OURS], func(): return GearArt.shape_picture(s))
			out[-1]["note"] = WORN_NOTE
			out[-1]["layer"] = sh.layer   # (where the page lays it on a person)
	for part: String in TileArt.FOLK_PARTS:
		_drawn(out, "folk:" + part, "People", _named(part), [FOLK], func(): return TileArt.folk_part(part))
		out[-1]["note"] = FOLK_NOTES[part]
	for where: String in SCENES:
		for f: String in SCENES[where]:
			_file(out, "scene:%s_%s" % [where, f.replace("-", "_")], "Scenery", f.replace("-", " "), "res://art/%s/%s.png" % [where, f])
			var size := (load("res://art/%s/%s.png" % [where, f]) as Texture2D).get_size()
			out[-1].slot = size.x * size.y <= SENDABLE   # (a wide landscape is arranged with its artist)
	for f: String in _pngs("res://art/pad"):
		_file(out, "pad:" + f.trim_prefix("FH_pad_").trim_suffix(".png"), "Direction pad", f.trim_prefix("FH_pad_").trim_suffix(".png").replace("_", " "), "res://art/pad/" + f)
	return out


## Whether a structure looks another way with its fire or light out.
static func burns(d: Dictionary) -> bool:
	return d.has("burns") and TileArt.structure(d).get_image().get_data() != TileArt.structure(d, false).get_image().get_data()


## What isn't to be had in winter: the ground is drawn without it then (TileArt.dress).
static func off_in_winter(defs) -> Array:
	var off := []
	for lid: String in TileArt.SHOWS:
		var pid := String(TileArt.SHOWS[lid].by)
		var req: Dictionary = defs.get_def("processes", pid).get("requires", {})
		if req.has("season") and not "winter" in req.season:
			off.append(pid)
	return off


static var _winter: Image = null   # every ground's tiles under snow, a row to each terrain, as the map has them

static func winter_tile(defs, terrain: String, v: int) -> Image:
	if _winter == null:
		var ts := TileArt.tileset(defs)
		TileArt.dress(ts, defs, off_in_winter(defs), "winter")
		_winter = ts.get_meta("img")
	return _winter.get_region(Rect2i(v * TileArt.TILE, defs.ids("terrain").find(terrain) * TileArt.TILE, TileArt.TILE, TileArt.TILE))


## The same picture with the game's snow on it.
static func _snowed(parts: Array) -> Array:
	return parts if OURS in parts else parts + [OURS]


static func _named(id: String) -> String:
	return id.left(1).to_upper() + id.substr(1).replace("_", " ")


static func _file(out: Array, id: String, type: String, label: String, file: String, slot := true) -> void:
	if not ResourceLoader.exists(file):
		return
	_drawn(out, id, type, label, [source(file)], func(): return (load(file) as Texture2D).get_image(), slot)
	out[-1]["file"] = file.trim_prefix("res://")


static func _drawn(out: Array, id: String, type: String, label: String, parts: Array, image: Callable, slot := true) -> void:
	var made := Assets.row(id)
	if not made.is_empty():   # an artist's now: theirs alone
		parts = [{"by": made.by, "band": makers().get(made.by, {}).get("band", "human"), "licence": made.licence}]
		image = func(): return Assets.image(id)
	out.append({"id": id, "type": type, "label": label, "slot": slot, "parts": parts, "image": image})


## Whose a building's picture is: the sheet's tiles set together, drawings of ours, or both.
static func _structure_parts(d: Dictionary) -> Array:
	var r := TileArt._structure_look(d)
	if r.is_empty() or d.has("finds") or bool(d.get("fallen", false)):
		return [OURS]
	var list: Array = []
	for k in ["all", "lit", "unlit"]:
		list.append_array(r.get(k, []))
	var sheet := list.any(func(p): return not p[0] is String)
	var ours := list.any(func(p): return p[0] is String)
	return ([LAND] if sheet else []) + ([OURS] if ours or not sheet else [])


## Whose a ground's tile is: its layers', and (1.7) ours too where we draw on the earth (`TileArt._earth`).
static func _ground_parts(look: Dictionary, v: int) -> Array:
	var parts := _tile_parts(look.v[v])
	return parts + [OURS] if String(look.get("blob", "")) == "dirt" and not OURS in parts else parts


static func _tile_parts(layers: Array) -> Array:
	return [LAND, OURS] if layers.any(func(l): return l is String) else [LAND]


static func _pngs(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".png"):
			out.append(f)
	out.sort()
	return out


## One band for a picture of several parts: human or AI-made when all of it is; else a person's work
## adapted by code.
static func band_of(parts: Array) -> String:
	var first := String(parts[0].band)
	return first if parts.all(func(p): return String(p.band) == first) else "adapted"
