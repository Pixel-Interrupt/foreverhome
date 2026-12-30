extends SceneTree
## The map's art (view/tile_art.gd): the two sheets load, every coordinate in its table is
## a real tile, everything in the data draws at the right size, a fire lit and out differ,
## the crop stages differ, each person keeps their look, and content the table doesn't
## know (or a missing sheet) still draws, the generated way.
##   godot --headless --path game --script res://tools/check_art.gd

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const TileArt := preload("res://view/tile_art.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_sheets_load", "the_table_names_real_tiles", "every_terrain_has_a_look", "structures_fit_their_footprints", "the_new_buildings_have_looks",
			"fires_show_lit_and_out", "crop_stages_differ", "animals_and_people", "variants_are_spread",
			"a_map_is_painted_with_banks", "unknown_content_still_draws", "no_sheets_still_draws", "dead_reeds_stand_out_in_the_snow", "a_pit_in_winter", "pixels_stay_sharp",
			"every_ore_tile_shows_ore", "a_broken_ford_repaints_as_water"]:
		TileArt._sheets.clear()
		TileArt._cache.clear()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func the_sheets_load() -> String:
	if not TileArt.has_sheets():
		return "a sheet didn't load"
	var land := TileArt._sheet(TileArt.LAND)
	var folk := TileArt._sheet(TileArt.FOLK)
	if land.get_size() != Vector2i(968, 526) or folk.get_size() != Vector2i(918, 203):
		return "sizes %s %s" % [land.get_size(), folk.get_size()]
	for path in [TileArt.LAND, TileArt.FOLK]:   # the phone has no PNGs, only what the import made of them
		var text := FileAccess.get_file_as_string(path + ".import")
		if not 'importer="image"' in text:
			return "%s.import should import as Image (importer=\"image\"): the art is cut from the pixels" % path
	return ""


func _blank(path: String, at: Vector2i) -> bool:
	var sheet := TileArt._sheet(path)
	var r := TileArt._region(at)
	if at.x < 0 or at.y < 0 or r.end.x > sheet.get_width() + 1 or r.end.y > sheet.get_height() + 1:
		return true
	return sheet.get_region(r).is_invisible()


func _layer_tile(layer) -> Vector2i:
	if layer is Vector2i:
		return layer
	return layer[0]


func the_table_names_real_tiles() -> String:
	for id in TileArt.TERRAIN:
		var look: Dictionary = TileArt.TERRAIN[id]
		if look.v.size() != TileArt.VARIANTS:
			return "%s has %d looks, not %d" % [id, look.v.size(), TileArt.VARIANTS]
		if look.has("blob") and not TileArt.BLOBS.has(look.blob):
			return "%s: no blob family %s" % [id, look.blob]
		for v in look.v:
			for layer in v:
				if layer is String:
					continue   # 0.36: a drawn layer ("rubble"), not a tile of the sheet
				if _blank(TileArt.LAND, _layer_tile(layer)):
					return "terrain %s: tile %s is blank or off the sheet" % [id, _layer_tile(layer)]
	for pair in TileArt.TERRAIN_BY_TAG:
		if not TileArt.TERRAIN.has(pair[1]):
			return "tag %s points at %s, which isn't in the table" % pair
	for id in TileArt.BLOBS:
		var b: Dictionary = TileArt.BLOBS[id]
		var tiles: Array = [b.under]
		if not b.has("drawn"):   # 1.3 (pit_look): a drawn family (the pit) has no sheet pieces, only what's under it
			tiles.append_array([b.nw, b.ne, b.sw, b.se])
			for dy in 3:
				for dx in 3:
					tiles.append(b.slice + Vector2i(dx, dy))
		for at in tiles:
			if _blank(TileArt.LAND, at):
				return "blob %s: tile %s is blank or off the sheet" % [id, at]
	for id in TileArt.STRUCTURES:
		var r: Dictionary = TileArt.STRUCTURES[id]
		for part in ["all", "lit", "unlit"]:
			for p in r.get(part, []):
				if p[0] is String:   # 0.40: a drawn part (DRAWN) or a wisp of smoke
					if p[0] == "draw" and not TileArt.DRAWN.has(p[2]):
						return "structure %s draws '%s', which DRAWN doesn't have" % [id, p[2]]
					if p[0] != "draw" and p[0] != "smoke":
						return "structure %s: '%s' is neither a tile, a drawing nor smoke" % [id, p[0]]
					continue
				if _blank(TileArt.LAND, p[0]):
					return "structure %s: tile %s is blank or off the sheet" % [id, p[0]]
	for id in TileArt.DRAWN:   # 0.40: drawn a pixel a letter, like the animals
		var dr: Dictionary = TileArt.DRAWN[id]
		var w := String(dr.rows[0]).length()
		for r in dr.rows:
			if String(r).length() != w:
				return "drawing %s: its rows aren't all %d wide" % [id, w]
			for ch in String(r):
				if ch != "." and not dr.pal.is_empty() and not dr.pal.has(ch):   # (1.5: a fruit tree's is by its kind, FRUIT_LOOKS)
					return "drawing %s uses '%s', which its palette doesn't have" % [id, ch]
	for stage in ["sprouting", "growing", "ripe", "failed"]:
		if _blank(TileArt.LAND, TileArt.FIELD[stage].plant):
			return "field %s: its plant is blank" % stage
	for id in TileArt.ANIMALS:  # 0.26: drawn in the table, a pixel a letter
		var a: Dictionary = TileArt.ANIMALS[id]
		if a.rows.size() != 16 or a.rows.any(func(r): return String(r).length() != 16):
			return "animal %s should be 16 rows of 16" % id
		for r in a.rows:
			for ch in String(r):
				if ch != "." and ch != "o" and not a.pal.has(ch):
					return "animal %s uses '%s', which its palette doesn't have" % [id, ch]
	# People (0.24): a body, trousers and shoes, a shirt and hair, each a tile on the folk sheet.
	for at in TileArt.FOLK_BODIES + TileArt.FOLK_LEGS:
		if _blank(TileArt.FOLK, at):
			return "a person's body or trousers %s is blank" % at
	for leg in TileArt.FOLK_LEGS:
		if _blank(TileArt.FOLK, leg + Vector2i(1, 0)):
			return "the shoes beside %s are blank" % leg
	for dy in 4:
		for dx in 4:
			if _blank(TileArt.FOLK, TileArt.FOLK_SHIRT_AT + Vector2i(dx, dy)):
				return "shirt %s is blank" % (TileArt.FOLK_SHIRT_AT + Vector2i(dx, dy))
	for block in TileArt.FOLK_HAIR_BLOCKS + [TileArt.FOLK_HAIR_WHITE]:
		for dy in 2:
			for dx in 4:
				if _blank(TileArt.FOLK, block + Vector2i(dx, dy)):
					return "hair %s is blank" % (block + Vector2i(dx, dy))
	return ""


func every_terrain_has_a_look() -> String:
	for id in defs.ids("terrain"):
		if TileArt._look(defs.get_def("terrain", id)).is_empty():
			return "%s has no tile in the table (it would be drawn the generated way)" % id
	var ts := TileArt.tileset(defs)
	var src := ts.get_source(0) as TileSetAtlasSource
	if src.get_tiles_count() != defs.ids("terrain").size() * TileArt.VARIANTS:
		return "the plain tile set has %d tiles" % src.get_tiles_count()
	return ""


## 0.40 (agent B): the new buildings, drawn by the generator until agent W's tiles land in
## TileArt.STRUCTURES (W's piece). Whoever merges W's art empties this.
const PENDING_ART := []   # (0.40: emptied once the art branch landed; 0.54: the themed villages' two, drawn the generated way until 0.54.1 drew them)


func structures_fit_their_footprints() -> String:
	for id in defs.ids("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		var want := Vector2i(int(d.footprint[0]), int(d.footprint[1])) * TileArt.TILE
		var tall := want + Vector2i(0, TileArt.rise(d) * TileArt.TILE)   # 0.40: a watchtower stands above its footprint
		for tex in [TileArt.structure(d, true), TileArt.structure(d, false)]:
			if Vector2i(tex.get_size()) != tall:
				return "%s is drawn %s, its footprint (and rise) is %s" % [id, tex.get_size(), tall]
		if Vector2i(TileArt.field(d, "").get_size()) != want:
			return "%s is drawn %s as a field, its footprint is %s" % [id, TileArt.field(d, "").get_size(), want]
		if TileArt.structure(d).get_image().is_invisible():
			return "%s is drawn as nothing" % id
		if id != "field" and id != "cairn" and id != "snare_trap" and id != "fish_trap" and not bool(d.get("chest", false)) and not bool(d.get("loose", false)) and not d.has("finds") and not bool(d.get("fallen", false)) and not TileArt.STRUCTURES.has(id) and not id in PENDING_ART:  # (1.1: a fish trap, TileArt.fish_trap_image; 0.99: a chest too, TileArt._chest_art; 0.95: a cairn has its own drawing, TileArt._cairn_image; 0.96: a snare too, TileArt.snare_image) a pile is drawn as the icon of what's in it (map_view); a ruin has its own drawing (0.34; 0.47 a fallen building, TileArt.fallen_image)
			return "%s has no tiles in the table (it would be drawn the generated way)" % id
	return ""


## 0.40: the buildings found by exploring (agent B's ids; the footprints agreed in
## docs/RELEASE_040_PLAN.md). Each has a look of its own at that footprint, drawn even
## before its data is in the tree; data with another footprint is caught here rather than
## falling back to generated art unnoticed.
const NEW_BUILDINGS := {"storehouse": [3, 3], "stone_storehouse": [3, 3], "granary": [3, 3], "stone_granary": [3, 3], "infirmary": [3, 3],
	"root_cellar": [2, 2], "smokehouse": [2, 2], "workshop": [2, 2], "watchtower": [2, 2],
	"stone_watchtower": [2, 2]}   # 0.72: the stone watchtower, its own look (not the timber one's)


func the_new_buildings_have_looks() -> String:
	var seen := {}
	for id in ["hut", "stone_house"]:
		seen[hash(TileArt.structure(defs.get_def("structures", id)).get_image().get_data())] = id
	for id in NEW_BUILDINGS:
		var fp: Array = NEW_BUILDINGS[id]
		if not TileArt.STRUCTURES.has(id) or TileArt.STRUCTURES[id].size != fp:
			return "%s has no look composed for %s in the table" % [id, fp]
		var d: Dictionary = {"id": id, "footprint": fp, "station_tags": []}
		if defs.has("structures", id):
			d = defs.get_def("structures", id)
			if [int(d.footprint[0]), int(d.footprint[1])] != fp:
				return "%s's data has footprint %s; its look was composed for %s (the plan's)" % [id, d.footprint, fp]
		var img := TileArt.structure(d).get_image()
		var want := Vector2i(int(fp[0]), int(fp[1]) + TileArt.rise(d)) * TileArt.TILE
		if img.get_size() != want or img.is_invisible():
			return "%s is drawn %s (want %s), or as nothing" % [id, img.get_size(), want]
		var h := hash(img.get_data())
		if seen.has(h):
			return "%s looks just like %s" % [id, seen[h]]
		seen[h] = id
	if TileArt.rise({"id": "watchtower", "footprint": [2, 2]}) < 1:
		return "the watchtower isn't drawn tall"
	if TileArt.rise({"id": "stone_watchtower", "footprint": [2, 2]}) < 1:
		return "the stone watchtower isn't drawn tall"   # 0.72
	# The smokehouse smokes: 0.46, no still wisp in its look at all, burning or not: map_fx's
	# smoke rises from its chimney (while lit, or with no fire of its own while its place is
	# lived in), so the picture is the same either way.
	var cold := {"id": "smokehouse", "footprint": [2, 2], "station_tags": []}
	var still := TileArt.structure(cold).get_image().get_data()
	TileArt._cache.clear()
	var burning := cold.duplicate()
	burning["burns"] = {"fuel_per_hour": 0.2}
	if still != TileArt.structure(burning).get_image().get_data():
		return "the smokehouse's look has a painted wisp (0.46: map_fx's smoke rises instead)"
	if not TileArt.has_chimney(burning) or TileArt.chimney(burning).y >= 0.0:
		return "the smokehouse's chimney isn't above its footprint: %s" % TileArt.chimney(burning)
	# Playtest: "the well looks entirely 2d": it's a shape standing up now, not a square tile.
	var well := TileArt.structure(defs.get_def("structures", "well")).get_image()
	if well.get_pixel(0, 0).a > 0.0 or well.get_pixel(15, 0).a > 0.0 or well.get_pixel(0, 15).a > 0.0:
		return "the well is a flat square again"
	# 0.54.1 (playtest: "the forge looks pretty average, the rounded corners are weird"): it
	# stands square on its floor, its chimney above the footprint; the themed villages' quarry
	# works and market stall are drawn, snow lying only on their tops.
	var forge: Dictionary = defs.get_def("structures", "forge")
	var fimg := TileArt.structure(forge).get_image()
	# 0.84: a picked FORGE_LOOK (the smithy) stands on the grass by design, so only the old look is held to it.
	if TileArt.FORGE_LOOK == "" and (fimg.get_pixel(0, fimg.get_height() - 1).a < 1.0 or fimg.get_pixel(fimg.get_width() - 1, fimg.get_height() - 1).a < 1.0):
		return "the forge's floor has rounded corners again"
	if not TileArt.has_chimney(forge) or TileArt.chimney(forge).y >= 0.0:
		return "the forge's chimney isn't above its footprint: %s" % TileArt.chimney(forge)
	for id in ["quarry", "market_stall"]:
		var td: Dictionary = defs.get_def("structures", id)
		if TileArt._structure_look(td).is_empty() or TileArt.roofed(td):
			return "%s isn't drawn from the table, or takes snow as a roof does" % id
	return ""


func fires_show_lit_and_out() -> String:
	for id in defs.ids("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if d.has("burns") and TileArt.structure(d, true).get_image().get_data() == TileArt.structure(d, false).get_image().get_data():
			return "%s looks the same lit and out" % id
	return ""


func crop_stages_differ() -> String:
	var d: Dictionary = defs.get_def("structures", "field")
	var seen := {}
	for stage in ["", "sprouting", "growing", "ripe", "failed"]:
		var h := hash(TileArt.field(d, stage).get_image().get_data())
		if seen.has(h):
			return "stage '%s' looks like '%s'" % [stage, seen[h]]
		seen[h] = stage
	return ""


func animals_and_people() -> String:
	for id in defs.ids("animals"):
		var d: Dictionary = defs.get_def("animals", id)
		var tex := TileArt.animal(d, Color(String(d.get("colour", "#888888"))))
		if Vector2i(tex.get_size()) != Vector2i(16, 16) or tex.get_image().is_invisible():
			return "%s isn't a 16 x 16 sprite" % id
		if not TileArt.ANIMALS.has(id):
			return "%s has no tile in the table (it would be drawn the generated way)" % id
	var tunic := Color("4f6b8a")
	var a := TileArt.person(tunic, "Orrin").get_image()
	TileArt._cache.clear()
	if a.get_data() != TileArt.person(tunic, "Orrin").get_image().get_data():
		return "the same person was drawn two ways"
	var has_tunic := false
	for y in 16:
		for x in 16:
			if a.get_pixel(x, y).is_equal_approx(tunic):
				has_tunic = true
	if not has_tunic:
		return "a person's own colour isn't in their sprite"
	var looks := {}
	for who in ["Hale", "Tamsin", "Orrin", "Bree", "Maud", "Ash", "Fen", "Ivo", "Una", "Odo"]:
		looks[hash(TileArt.person(Color("8a7a5a"), who).get_image().get_data())] = true
	if looks.size() < 4:
		return "ten people in the same colour have only %d looks between them" % looks.size()
	var pc := TileArt.player().get_image()
	if pc.get_data() == a.get_data() or pc.is_invisible():
		return "the player has no look of their own"
	return ""


func variants_are_spread() -> String:
	var counts: Array = []
	counts.resize(TileArt.VARIANTS)
	counts.fill(0)
	var runs := 0   # same variant as the tile to the left: a wallpaper would be all or none
	for y in 128:
		for x in 128:
			var v := TileArt.variant(x, y)
			counts[v] += 1
			if x > 0 and TileArt.variant(x - 1, y) == v:
				runs += 1
	for c in counts:
		if c < 1600 or c > 2500:   # 2048 each if perfectly even
			return "uneven: %s" % [counts]
	if runs < 1500 or runs > 2600:   # about an eighth of 16256
		return "%d of 16256 neighbours share a variant" % runs
	return ""


func a_map_is_painted_with_banks() -> String:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", false)
	var layer := TileMapLayer.new()
	root.add_child(layer)
	TileArt.paint(layer, defs, w.map)
	var n := defs.ids("terrain").size()
	var src := layer.tile_set.get_source(0) as TileSetAtlasSource
	var msg := ""
	if layer.get_used_cells().size() != w.map.width * w.map.height:
		msg = "%d cells painted" % layer.get_used_cells().size()
	elif src.get_tiles_count() <= n * TileArt.VARIANTS:
		msg = "no banked tiles: the stream has no banks"
	else:
		var grass: int = defs.ids("terrain").find("grass")
		var stream: int = defs.ids("terrain").find("stream")
		var banked := 0
		for y in w.map.height:
			for x in w.map.width:
				var t: int = w.map.cells[y * w.map.width + x]
				var at := layer.get_cell_atlas_coords(Vector2i(x, y))
				if not src.has_tile(at):
					msg = "tile (%d, %d) points outside the atlas" % [x, y]
				if t == grass and at != Vector2i(TileArt.variant(x, y), grass):
					msg = "grass at (%d, %d) isn't its variant" % [x, y]
				if t == stream and at.y >= n:
					banked += 1
		if msg == "" and banked == 0:
			msg = "no stream tile has a bank"
	layer.free()
	return msg


class Odd:
	## The real definitions plus a few the table has never heard of.
	var real
	const EXTRA := {
		"bog": {"id": "bog", "walkable": true, "tags": ["reeds", "water"], "colour": "#556644"},
		"mystery": {"id": "mystery", "walkable": true, "colour": "#aa44aa"},
	}
	func ids(kind: String) -> Array:
		var a: Array = real.ids(kind).duplicate()
		if kind == "terrain":
			a.append_array(["bog", "mystery"])
		return a
	func get_def(kind: String, id: String) -> Dictionary:
		return EXTRA[id] if EXTRA.has(id) else real.get_def(kind, id)


func unknown_content_still_draws() -> String:
	var odd := Odd.new()
	odd.real = defs
	if TileArt._look(odd.get_def("terrain", "bog")) != TileArt.TERRAIN["reeds"]:
		return "a new terrain tagged reeds doesn't borrow the reeds"
	if not TileArt._look(odd.get_def("terrain", "mystery")).is_empty():
		return "a terrain with no known tag got a sheet tile"
	var atlas := (TileArt.tileset(odd).get_source(0) as TileSetAtlasSource).texture.get_image()
	var row: int = odd.ids("terrain").find("mystery")
	if not atlas.get_pixel(0, row * 16).is_equal_approx(Color("#aa44aa")) and not atlas.get_pixel(5, row * 16 + 5).is_equal_approx(Color("#aa44aa")):
		return "a terrain with no tile isn't drawn in its own colour"
	var shed := TileArt.structure({"id": "shed", "footprint": [2, 2], "station_tags": []})
	if Vector2i(shed.get_size()) != Vector2i(32, 32) or shed.get_image().is_invisible():
		return "an unknown structure isn't drawn"
	var wide: Dictionary = defs.get_def("structures", "hut").duplicate(true)
	wide.footprint = [4, 3]
	if Vector2i(TileArt.structure(wide).get_size()) != Vector2i(64, 48):
		return "a hut with another footprint isn't drawn to it"
	var boar := TileArt.animal({"id": "wyvern", "hostile": true, "tags": []}, Color("6b4a2e"))   # (0.48: the boar has its own now)
	if boar.get_image().is_invisible():
		return "an unknown animal isn't drawn"
	if Vector2i(TileArt.field({"id": "strip", "footprint": [3, 1]}, "ripe").get_size()) != Vector2i(48, 16):
		return "a field of another shape isn't drawn to it"
	return ""


func no_sheets_still_draws() -> String:
	TileArt._sheets = {TileArt.LAND: null, TileArt.FOLK: null}
	if TileArt.has_sheets():
		return "the sheets are still there"
	var src := TileArt.tileset(defs).get_source(0) as TileSetAtlasSource
	if src.get_tiles_count() != defs.ids("terrain").size() * TileArt.VARIANTS or src.texture.get_image().is_invisible():
		return "no terrain without the sheets"
	for id in defs.ids("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if TileArt.structure(d).get_image().is_invisible() or TileArt.field(d, "ripe").get_image().is_invisible():
			return "%s isn't drawn without the sheets" % id
	for id in defs.ids("animals"):
		if TileArt.animal(defs.get_def("animals", id), Color("808080")).get_image().is_invisible():
			return "%s isn't drawn without the sheets" % id
	if TileArt.person(Color("808080"), "Hale").get_image().is_invisible() or TileArt.player().get_image().is_invisible():
		return "people aren't drawn without the sheets"
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", false)
	var layer := TileMapLayer.new()
	root.add_child(layer)
	TileArt.paint(layer, defs, w.map)
	var cells := layer.get_used_cells().size()
	layer.free()
	return "" if cells == w.map.width * w.map.height else "the map isn't painted without the sheets"


func dead_reeds_stand_out_in_the_snow() -> String:   # 1.3.2 (reeds_in_winter)
	var look: Dictionary = TileArt.TERRAIN["reeds"]
	var water := {"blob": "water", "v": [[TileArt.W0]]}
	for v in TileArt.VARIANTS:
		var pads: bool = TileArt.LILY in look.v[v]
		for mask in [0, 1, 6]:
			var dead: Image = TileArt._seasonal(TileArt._withered(look, v, mask), "winter")
			var bare: Image = TileArt._terrain_image(water, 0, mask)
			var full: Image = TileArt._terrain_image(look, v, mask)
			var brown := 0
			var green := 0
			for y in TileArt.TILE:
				for x in TileArt.TILE:
					var c := dead.get_pixel(x, y)
					var b := bare.get_pixel(x, y)
					if c.r > c.b * 1.6 and c.r > c.g * 1.1:
						brown += 1   # a stalk, its own dead brown
						if full.get_pixel(x, y).is_equal_approx(b):   # (no plant there: bank or water)
							return "variant %d, edge %d: the bank went brown at %d, %d" % [v, mask, x, y]
					elif c.g > c.r * 1.05 and c.g > c.b * 1.05:
						green += 1
			if brown < 20:
				return "variant %d, edge %d: %d pixels of dead stalk to see" % [v, mask, brown]
			if mask == 0 and green > 0:
				return "variant %d: green reeds in winter" % v
			if mask == 0 and pads and brown > 60:
				return "variant %d: a lily pad left, browned (%d pixels)" % [v, brown]
	return ""


func a_pit_in_winter() -> String:   # 1.3.2 (pit_in_winter)
	for v in TileArt.VARIANTS:
		for mask in [0, 1, 6, 15]:
			var summer: Image = TileArt._terrain_image(TileArt.TERRAIN["spoil"], v, mask)
			var winter: Image = TileArt._seasonal(summer, "winter")
			var caps := 0
			var dark := 0
			var green := 0
			for y in TileArt.TILE:
				for x in TileArt.TILE:
					var c := winter.get_pixel(x, y)
					var lum := c.get_luminance()
					if c.a < 1.0:
						return "variant %d, edge %d: see-through at %d, %d" % [v, mask, x, y]
					if c.g > c.r * 1.15 and c.g > c.b * 1.15:
						green += 1
					if TileArt.pit_zone(mask, x, y) == TileArt.PIT_FLOOR_ZONE:
						caps += int(lum > 0.75)
						dark += int(lum < 0.5)
			if green > 8:
				return "variant %d, edge %d: %d green pixels round a pit in winter" % [v, mask, green]
			if mask == 0 and (caps < 8 or dark < 80):
				return "variant %d: %d pixels of snow on the stones, %d of dark between" % [v, caps, dark]
	return ""


func pixels_stay_sharp() -> String:
	var f: int = ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")
	return "" if f == 0 else "the default texture filter is %d, not 0 (Nearest): pixel art would blur" % f


## 0.54.2 (playtest: "I haven't obviously seen any iron"): every variant of ore ground has the ore
## layer, and draws rust in its stone that bare stone hasn't; mined out it is still rubble.
func every_ore_tile_shows_ore() -> String:
	var look: Dictionary = TileArt.TERRAIN["ore_outcrop"]
	if look.v.size() != TileArt.VARIANTS:
		return "ore has %d variants" % look.v.size()
	for v in look.v.size():
		if not "ore" in look.v[v]:
			return "ore variant %d has no ore layer" % v
		var img := TileArt._terrain_image(look, v, 0)
		var plain := TileArt._terrain_image({"blob": "stone", "v": [[look.v[v][0]]]}, 0, 0)
		var rust := 0
		for y in TileArt.TILE:
			for x in TileArt.TILE:
				var c := img.get_pixel(x, y)
				var p := plain.get_pixel(x, y)
				if c.r > c.b * 1.4 and not p.r > p.b * 1.4:
					rust += 1
		if rust < 8:
			return "ore variant %d shows only %d rust pixels" % [v, rust]
		var banked := TileArt._terrain_image(look, v, 1 | 2 | 4 | 8)   # a lone tile: its grass stays grass
		if banked.get_pixel(0, 0) != TileArt._terrain_image(look, v, 0).get_pixel(0, 0) and banked.get_pixel(0, 0).g < banked.get_pixel(0, 0).r:
			return "ore variant %d paints its veins over the grass of a bank" % v
	for layers in TileArt.SPENT["ore_outcrop"].v:
		if "ore" in layers or not "rubble" in layers:
			return "mined-out ore is not plain rubble"
	return ""


## 0.73 (playtest: "Breaking up the ford doesn't change the icons to water"): a ford tile turned to
## the stream and planned again in place (TileArt.replan_cells) looks as a whole fresh plan of the
## changed map would: each tile the same terrain, variant and banks.
func a_broken_ford_repaints_as_water() -> String:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", false)
	var map = w.map
	var ford := Vector2i(-1, -1)
	for y in map.height:
		for x in map.width:
			if ford.x < 0 and map.has_tag(Vector2i(x, y), "ford"):
				ford = Vector2i(x, y)
	if ford.x < 0:
		return "no ford on the map"
	var pl := TileArt.plan(defs, map)
	map.set_terrain(ford, "stream")
	var cells := []
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			cells.append(ford + Vector2i(dx, dy))
	TileArt.replan_cells(pl, defs, map, cells)
	var fresh := TileArt.plan_coords(defs, map)
	var n := defs.ids("terrain").size()
	for q in cells:
		var a := _look_at(pl.coords, pl.tile_set.get_meta("extra"), n, map, q)
		var b := _look_at(fresh.coords, fresh.extra, n, map, q)
		if a != b:
			return "%s looks %s after the repaint, %s in a fresh plan" % [q, a, b]
	var t: int = map.cells[ford.y * map.width + ford.x]
	if map.terrain_ids[t] != "stream":
		return "the ford didn't become stream"
	return ""


## [terrain, variant, banks] a plan's coord stands for.
func _look_at(coords: PackedInt32Array, extra: Array, n: int, map, q: Vector2i) -> Array:
	var c: int = coords[q.y * map.width + q.x]
	var row := c >> 16
	if row < n:
		return [row, c & 0xffff, 0]
	var e: Array = extra[(row - n) * TileArt.VARIANTS + (c & 0xffff)]
	return [int(e[0]), int(e[1]), int(e[2])]
