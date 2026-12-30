extends SceneTree
## 1.4 (asset_manager): writes every picture the game shows and who made it, for the artists' site:
## <out>/registry.json, <out>/img/<kind>/<id>.png, and <out>/scenes.json: places of a new world to see a
## picture in, each its ground as one image (<out>/scenes/<id>.png), where every ground tile with an id
## lies, and what stands on it, back to front, by its foot. The site draws a draft over these.
##   godot --headless --path game --script res://tools/export_assets.gd -- --out <dir>

const Defs := preload("res://sim/defs/defs.gd")
const AssetList := preload("res://tools/asset_list.gd")
const Assets := preload("res://view/assets.gd")
const World := preload("res://sim/state/world.gd")
const Places := preload("res://sim/systems/places.gd")
const Farming := preload("res://sim/systems/farming.gd")
const TileArt := preload("res://view/tile_art.gd")

const T := 16
const AROUND := 5    # tiles of country round a village


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[args.find("--out") + 1] if args.has("--out") else ""
	if out == "":
		print("say where: --out <dir>")
		quit(1)
		return
	var defs := Defs.new()
	defs.load_dir("res://data")
	var rows := []
	var bands := {}
	for a in AssetList.all(defs):
		var row: Dictionary = a.duplicate()
		row.erase("image")
		if (a.image as Callable).is_valid():
			var img: Image = a.image.call()
			if img == null:
				print("%s: its picture can't be read (one in art/made needs the engine's import first)" % a.id)
				quit(1)
				return
			_solid(img)
			var why: String = Assets.problem(img, Vector2i.ZERO) if a.slot else ""
			if why != "":
				print("%s couldn't be sent back as it is given: %s" % [a.id, why])
				quit(1)
				return
			var at := out.path_join("img").path_join(Assets.path(a.id).trim_prefix(Assets.DIR))
			DirAccess.make_dir_recursive_absolute(at.get_base_dir())
			img.save_png(at)
			row["size"] = [img.get_width(), img.get_height()]
			row["img"] = at.trim_prefix(out).trim_prefix("/")
		rows.append(row)
		var band := AssetList.band_of(a.parts)
		row["band"] = band
		bands[band] = int(bands.get(band, 0)) + 1
	var f := FileAccess.open(out.path_join("registry.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": ProjectSettings.get_setting("application/config/version", ""), "makers": JSON.parse_string(FileAccess.get_file_as_string("res://art/makers.json")), "assets": rows}, "\t"))
	f.close()
	var scenes := _scenes(defs, out)
	f = FileAccess.open(out.path_join("scenes.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(scenes))
	f.close()
	print("%d assets: %s; %d scenes" % [rows.size(), bands, scenes.size()])
	quit(0)


func _scenes(defs, out: String) -> Array:
	DirAccess.make_dir_recursive_absolute(out.path_join("scenes"))
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true, {"founds": true})
	var pl := TileArt.plan(defs, w.map)
	var scenes := []
	for winter in [false, true]:
		if winter:
			TileArt.dress(pl.tile_set, defs, AssetList.off_in_winter(defs), "winter")
		scenes.append(_green(defs, out, winter))
		for p in w.map_meta().places:
			if w.place_ids.has(String(p.id)):
				scenes.append(_place(w, defs, pl, String(p.id), String(p.get("label", p.get("name", p.id))), out, winter))
	return scenes


## The alphas the map's own drawing marks pixels with (Assets.MARKS) made solid: what an artist is given to
## start from is a picture they may send back.
func _solid(img: Image) -> void:
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var px := img.get_data()
	var marked := false
	for i in range(3, px.size(), 4):
		if px[i] in Assets.MARKS:
			px[i] = 255
			marked = true
	if marked:
		img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, px)


## One building's or animal's own scene: open grass, a hut and someone standing by for size, and room
## in the middle (`focus`: its foot's middle, in pixels).
func _green(defs, out: String, winter: bool) -> Dictionary:
	var size := Vector2i(16, 12)
	var img := Image.create(size.x * T, size.y * T, false, Image.FORMAT_RGBA8)
	var look := TileArt._look(defs.get_def("terrain", "grass"))
	var id := "green_winter" if winter else "green"
	var tiles := {}
	for y in size.y:
		for x in size.x:
			var v: int = TileArt.variant(x, y) % look.v.size()
			img.blit_rect(AssetList.winter_tile(defs, "grass", v) if winter else TileArt._terrain_image(look, v, 0), Rect2i(0, 0, T, T), Vector2i(x, y) * T)
			_note(tiles, "%s:grass:%d" % ["winter" if winter else "terrain", v], Vector2i(x, y))
	_solid(img)
	img.save_png(out.path_join("scenes/%s.png" % id))
	var hut: Dictionary = defs.get_def("structures", "hut")
	return {"id": id, "label": "On the green", "winter": winter, "w": size.x * T, "h": size.y * T, "base": "scenes/%s.png" % id, "tiles": tiles, "focus": [8 * T, 9 * T],
			"sprites": [{"id": "structure:hut:winter" if winter else "structure:hut", "x": T, "foot": (3 + int(hut.footprint[1])) * T}, _person(out, 3, Vector2i(11 * T, 9 * T))]}


func _place(w, defs, pl: Dictionary, id: String, label: String, out: String, winter: bool) -> Dictionary:
	var a: Rect2i = Places.area(w, id).grow(AROUND).intersection(Rect2i(0, 0, w.map.width, w.map.height))
	var img := Image.create(a.size.x * T, a.size.y * T, false, Image.FORMAT_RGBA8)
	var atlas: Image = pl.tile_set.get_meta("img")
	var ids: Array = defs.ids("terrain")
	var tiles := {}
	for y in a.size.y:
		for x in a.size.x:
			var c: int = pl.coords[(a.position.y + y) * w.map.width + a.position.x + x]
			var at := Vector2i(c & 0xFFFF, c >> 16)
			img.blit_rect(atlas, Rect2i(at * T, Vector2i(T, T)), Vector2i(x, y) * T)
			if at.y < ids.size():   # (a tile with no bank: one with an id of its own)
				var t: Dictionary = defs.get_def("terrain", ids[at.y])
				var look := TileArt._look(t)
				if not look.is_empty():
					_note(tiles, "%s:%s:%d" % ["winter" if winter else "terrain", TileArt.look_id(t), at.x % look.v.size()], Vector2i(x, y))
	var file := "scenes/%s%s.png" % [id, "_winter" if winter else ""]
	_solid(img)
	img.save_png(out.path_join(file))
	var sprites := []
	for s in w.structures:
		var d: Dictionary = defs.get_def("structures", s.type)
		var at := (Vector2i(int(s.pos[0]), int(s.pos[1])) - a.position)
		var foot := at + Vector2i(int(d.footprint[0]), int(d.footprint[1]))
		if bool(d.get("loose", false)) or at.x < 0 or at.y < 0 or foot.x > a.size.x or foot.y > a.size.y:
			continue
		if Farming.is_field(defs, s):
			var stage: String = Farming.stage(defs, s)
			for ty in range(at.y, foot.y):
				for tx in range(at.x, foot.x):
					sprites.append({"id": "field:" + (stage if stage != "" else "bare"), "x": tx * T, "foot": (ty + 1) * T, "flat": true})
		else:
			sprites.append({"id": "structure:%s%s" % [s.type, ":winter" if winter and TileArt.takes_snow(d) else ""], "x": at.x * T, "foot": foot.y * T})
	for eid in w.entity_ids():
		var e = w.entities[eid]
		if e.pos == null or not a.has_point(e.pos):
			continue
		var at: Vector2i = (e.pos - a.position) * T
		if e.kind == "animal":
			sprites.append({"id": "animal:" + String(e.animal), "x": at.x, "foot": at.y + T})
		elif e.kind == "person":
			sprites.append(_person(out, e.id, at + Vector2i(0, T)))
	sprites.sort_custom(func(p, q): return p.foot < q.foot if p.has("flat") == q.has("flat") else p.has("flat"))
	return {"id": id + ("_winter" if winter else ""), "label": label, "winter": winter, "w": img.get_width(), "h": img.get_height(), "base": file, "tiles": tiles, "sprites": sprites}


func _note(tiles: Dictionary, id: String, at: Vector2i) -> void:
	if not tiles.has(id):
		tiles[id] = []
	tiles[id].append([at.x * T, at.y * T])


## Someone, for size: a picture with no id (nothing stands in for a whole person).
func _person(out: String, id: int, foot: Vector2i) -> Dictionary:
	var img := TileArt.villager(id).get_image()
	var at := "scenes/person_%d.png" % id
	img.save_png(out.path_join(at))
	return {"img": at, "x": foot.x, "foot": foot.y}
