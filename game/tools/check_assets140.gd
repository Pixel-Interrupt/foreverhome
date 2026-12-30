extends SceneTree
## 1.4 (asset_manager): an artist's picture stands in for the game's own wherever the game shows it, and
## with none nothing changes (view/assets.gd). tests/test_assets140.py runs it.
##   godot --headless --path game --script res://tools/check_assets140.gd

const Defs := preload("res://sim/defs/defs.gd")
const Assets := preload("res://view/assets.gd")
const Pictures := preload("res://view/pictures.gd")
const TileArt := preload("res://view/tile_art.gd")
const GodArt := preload("res://view/god_art.gd")
const UI := preload("res://view/ui_theme.gd")
const GearArt := preload("res://view/gear_art.gd")
const AssetList := preload("res://tools/asset_list.gd")
const DPad := preload("res://view/dpad.gd")

var defs: Defs
var failed := 0


func _initialize() -> void:
	defs = Defs.new()
	defs.load_dir("res://data")
	for name in ["the_rows_and_the_files_agree", "a_made_picture_shows", "a_tall_building_stands_on_its_foot", "winter_and_an_unlit_fire", "the_credits_name_an_artist", "winter_ground_takes_made_tiles",
			"a_field_is_laid_tile_by_tile", "a_path_is_one_sheet", "people_are_made_of_an_artists_parts", "what_is_worn_is_an_artists", "landscapes_and_the_pad", "ground_takes_made_tiles", "taken_off_all_is_as_it_was", "what_cant_stand_in_is_refused", "ids_are_plain_words"]:
		_fresh()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _fresh() -> void:
	Assets.take_off()
	Assets.on = true
	TileArt._cache.clear()
	TileArt._sheets.clear()
	TileArt._season_cache.clear()
	UI._icons.clear()
	Pictures._stats.clear()
	Pictures._spells.clear()
	GodArt._cards.clear()


func _plain(w: int, h: int, c := Color("c040c0")) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return img


func _is(tex: Texture2D, c := Color("c040c0")) -> bool:
	return tex != null and tex.get_image().get_pixel(1, 1).is_equal_approx(c)


func the_rows_and_the_files_agree() -> String:
	var makers = JSON.parse_string(FileAccess.get_file_as_string("res://art/makers.json"))
	for id: String in Assets.rows():
		var row := Assets.row(id)
		if Assets.path(id) == "" or not FileAccess.file_exists(Assets.path(id)) or not FileAccess.file_exists(Assets.path(id) + ".import"):
			return "%s has a row and no picture (or no .import beside it)" % id
		if not makers.has(String(row.get("by", ""))) or String(row.get("licence", "")) == "":
			return "%s says nothing of who made it, or its licence" % id
		var why := Assets.problem(Assets.image(id), Vector2i(int(row.size[0]), int(row.size[1])))
		if why != "":
			return "%s: %s" % [id, why]
	return ""


func a_made_picture_shows() -> String:
	for id in ["item:axe", "stat:food", "spell:glimmer", "animal:wolf"]:
		Assets.try_on(id, _plain(16, 16) if id.begins_with("animal") else _plain(34, 34))
	Assets.try_on("god:sower", _plain(28, 40))
	if not _is(UI.icon(defs, "axe")) or not _is(Pictures.of(defs, "item:axe")):
		return "the axe is still ours"
	if _is(UI.icon(defs, "hammer")):
		return "the hammer took the axe's picture"
	if not _is(Pictures.stat("food")) or not _is(Pictures.of(defs, "spell:glimmer")) or not _is(Pictures.of(defs, "animal:wolf")):
		return "a stat, a spell, or an animal is still ours"
	return "" if _is(GodArt.card("sower")) else "the god's card is still ours"


func a_tall_building_stands_on_its_foot() -> String:
	var d: Dictionary = defs.get_def("structures", "hut")
	var ours := TileArt.rise(d)
	var w := int(d.footprint[0]) * 16
	var h := int(d.footprint[1]) * 16
	Assets.try_on("structure:hut", _plain(w, h + 48))
	if TileArt.rise(d) != 3 or not _is(TileArt.structure(d)):
		return "a hut three tiles taller than its foot rises %d (ours %d)" % [TileArt.rise(d), ours]
	return "" if _is(Pictures.of(defs, "structure:hut")) else "the build list's is still ours"


func winter_and_an_unlit_fire() -> String:
	var d: Dictionary = defs.get_def("structures", "hut")
	var w := int(d.footprint[0]) * 16
	var h := int(d.footprint[1]) * 16
	Assets.try_on("structure:hut", _plain(w, h))
	if not _is(TileArt.structure(d, false)):
		return "with no unlit picture it isn't the plain one"
	if TileArt.in_winter(d, TileArt.structure(d)) == TileArt.structure(d):
		return "no snow on a made hut with no winter of its own"
	_fresh()
	Assets.try_on("structure:hut", _plain(w, h))
	Assets.try_on("structure:hut:unlit", _plain(w, h, Color("204060")))
	Assets.try_on("structure:hut:winter", _plain(w, h, Color("f0f0f0")))
	if not _is(TileArt.structure(d, false), Color("204060")) or not _is(TileArt.structure(d, true)):
		return "lit and unlit are mixed up"
	return "" if _is(TileArt.in_winter(d, TileArt.structure(d)), Color("f0f0f0")) else "the artist's winter isn't shown"


## An artist with pictures in the game is in its credits, with their site and how many; and nobody is with none.
func the_credits_name_an_artist() -> String:
	var Credits := load("res://view/credits_screen.gd")
	var names := func() -> Array: return Credits.blocks().filter(func(b): return b[0] == "Pictures")
	Assets.rows().clear()
	if not names.call().is_empty():
		return "a heading with nobody under it"
	for id in ["item:axe", "item:hammer"]:
		Assets.rows()[id] = {"by": "kenney_people", "licence": "CC-BY 4.0", "size": [34, 34]}
	var said: Array = names.call()
	return "" if said.size() == 1 and said[0][1] == ["Kenney|kenney.nl · 2 pictures · CC-BY 4.0"] else "the credits say %s" % [said]


func a_field_is_laid_tile_by_tile() -> String:
	Assets.try_on("field:ripe", _plain(16, 16))
	var d: Dictionary = defs.get_def("structures", "field")
	var tex := TileArt.field(d, "ripe")
	if tex.get_size() != Vector2(int(d.footprint[0]) * 16, int(d.footprint[1]) * 16):
		return "the field is %s" % tex.get_size()
	return "" if _is(tex) and not _is(TileArt.field(d, "growing")) else "ripe isn't the artist's, or growing is"


## The sheet an artist is given, sent back as it is, draws every joining of every path as it was; and
## another one shows.
func a_path_is_one_sheet() -> String:
	for kind: String in defs.ids("paths"):
		_fresh()
		var sheet := TileArt.path_sheet(defs, kind)
		var ours := {}
		for mask in 256:
			ours[mask] = TileArt.path_tile(defs, kind, Vector2i(1, 3), mask).get_image().get_data()
		_fresh()
		Assets.try_on("path:" + kind, sheet)
		for mask in 256:
			if TileArt.path_tile(defs, kind, Vector2i(1, 3), mask).get_image().get_data() != ours[mask]:
				return "%s joined %d isn't as it was" % [kind, mask]
		_fresh()
		Assets.try_on("path:" + kind, _plain(64, 64))
		if not _is(TileArt.path_tile(defs, kind, Vector2i(1, 3), 0)):
			return "%s is still ours" % kind
	return ""


func people_are_made_of_an_artists_parts() -> String:
	var ours := []
	for id in 40:
		ours.append(TileArt.villager_image(id).get_data())
	var parts := {}
	for p: String in TileArt.FOLK_PARTS:
		parts[p] = TileArt.folk_part(p)
	_fresh()
	for p: String in parts:
		Assets.try_on("folk:" + p, parts[p])
	for id in 40:
		if TileArt.villager_image(id).get_data() != ours[id]:
			return "with the same parts handed back, person %d is drawn differently" % id
	_fresh()
	Assets.try_on("folk:hair", _plain(128, 192))
	var changed := 0
	for id in 40:
		changed += int(TileArt.villager_image(id).get_data() != ours[id])
	return "" if changed == 40 else "only %d of 40 wear the new hair" % changed


func what_is_worn_is_an_artists() -> String:
	for s: String in GearArt.SHAPES:
		var img := GearArt.shape_picture(s)
		if img == null:
			continue
		var lk := {"layer": GearArt.SHAPES[s].layer, "shape": s, "colour": GearArt._colour(GearArt.SHAPES[s].get("colour", "")), "trim": null, "rise": 0}
		Assets.try_on("worn:" + s, _plain(img.get_width(), img.get_height()))
		var on := Image.create(GearArt.W, GearArt.H, false, Image.FORMAT_RGBA8)
		GearArt._lay(on, on.duplicate(), lk)
		if not on.get_pixel(8, 12).is_equal_approx(Color("c040c0")):
			return "%s is still ours" % s
		lk.colour = Color("204060")   # (an item with a colour of its own dyes it)
		on.fill(Color(0, 0, 0, 0))
		GearArt._lay(on, on.duplicate(), lk)
		if not on.get_pixel(8, 12).is_equal_approx(Color("204060")):
			return "%s isn't dyed" % s
	return ""


func landscapes_and_the_pad() -> String:
	var ids := {}
	for a in AssetList.all(defs):
		ids[a.id] = a.slot
	for f in ["res://art/title/country-platform-back.png", "res://art/credits/parallax-forest-lights.png", "res://art/lands/town-at-dusk.png"]:
		var id := "scene:%s_%s" % [f.get_base_dir().get_file(), f.get_file().get_basename().replace("-", "_")]
		if not ids.has(id):
			return "%s isn't listed" % id
		if Assets.scene(f) != load(f):
			return "%s isn't its own file" % id
		Assets.try_on(id, _plain(8, 8))
		if not _is(Assets.scene(f)):
			return "%s is still ours" % id
	if not ids.has("pad:oak") or not ids.has("pad:oak_lit") or ids["scene:lands_town_at_dusk"]:
		return "the pad isn't listed, or a landscape too large to send is offered"
	Assets.try_on("pad:oak", _plain(150, 150))
	var pad := DPad.new()
	var got := _is(pad._pad) and pad._lit == DPad.PAD_LIT
	pad.free()
	return "" if got else "the pad is still ours"


func ground_takes_made_tiles() -> String:
	var t: Dictionary = defs.get_def("terrain", "grass")
	var lid := TileArt.look_id(t)
	var ours := TileArt._terrain_image(TileArt._look(t), 0, 0)
	Assets.try_on("terrain:%s:0" % lid, _plain(16, 16))
	Assets.try_on("terrain:%s:1" % lid, _plain(16, 16, Color("204060")))
	var look := TileArt._look(t)
	for v in 8:
		var c := TileArt._terrain_image(look, v, 0).get_pixel(1, 1)
		if not c.is_equal_approx(Color("c040c0") if v % 2 == 0 else Color("204060")):
			return "variant %d isn't the artist's (%s)" % [v, c]
	if Assets.stamp() == "":
		return "the kept atlas would be used again"
	_fresh()
	return "" if TileArt._terrain_image(TileArt._look(t), 0, 0).get_data() == ours.get_data() else "ours changed"


func winter_ground_takes_made_tiles() -> String:
	var ids: Array = defs.ids("terrain")
	var row: int = ids.find("grass")
	var off := AssetList.off_in_winter(defs)
	var ts := TileArt.tileset(defs)
	TileArt.dress(ts, defs, off, "winter")
	var ours: Image = ts.get_meta("img").duplicate()
	Assets.try_on("winter:grass:0", _plain(16, 16))
	Assets.try_on("winter:grass:1", _plain(16, 16, Color("204060")))
	ts = TileArt.tileset(defs)
	TileArt.dress(ts, defs, off, "summer")
	if ts.get_meta("img").get_pixel(1, row * 16 + 1).is_equal_approx(Color("c040c0")):
		return "the winter tile shows in summer"
	TileArt.dress(ts, defs, off, "winter")
	var now: Image = ts.get_meta("img")
	for v in 8:
		if not now.get_pixel(v * 16 + 1, row * 16 + 1).is_equal_approx(Color("c040c0") if v % 2 == 0 else Color("204060")):
			return "variant %d under snow isn't the artist's" % v
	for i in ids.size():
		if TileArt.look_id(defs.get_def("terrain", ids[i])) != "grass" and now.get_region(Rect2i(0, i * 16, 128, 16)).get_data() != ours.get_region(Rect2i(0, i * 16, 128, 16)).get_data():
			return "%s changed with the grass" % ids[i]
	return ""


func taken_off_all_is_as_it_was() -> String:
	var d: Dictionary = defs.get_def("structures", "hut")
	var before := TileArt.structure(d).get_image().get_data()
	_fresh()
	Assets.try_on("structure:hut", _plain(int(d.footprint[0]) * 16, int(d.footprint[1]) * 16))
	Assets.on = false
	if TileArt.structure(d).get_image().get_data() != before:
		return "turned off, the made one still shows"
	return ""


func what_cant_stand_in_is_refused() -> String:
	var half := _plain(34, 34)
	half.set_pixel(3, 2, Color8(10, 10, 10, 254))
	for c in [[_plain(34, 34), ""], [_plain(32, 34), "32 x 34"], [half, "3, 2"], [Image.create(34, 34, false, Image.FORMAT_RGBA8), "nothing"], [null, "isn't"]]:
		var why := Assets.problem(c[0], Vector2i(34, 34))
		if (why == "") != (c[1] == "") or (why != "" and not c[1] in why):
			return "said \"%s\", wanted \"%s\"" % [why, c[1]]
	return ""


func ids_are_plain_words() -> String:
	for id in ["item", "item:", "item:../x", "item:a/b", "a:b:c:d", "item:Axe", "item:a.b"]:
		if Assets.path(id) != "":
			return "%s has a path: %s" % [id, Assets.path(id)]
	return "" if Assets.path("structure:hut:winter") == "res://art/made/structure/hut.winter.png" else Assets.path("structure:hut:winter")
