extends SceneTree
## 0.84 (roof): the hut's ridge options (TileArt.ROOF_LOOK / ROOF_LOOKS in view/tile_art.gd).
##  - the hut draws as it did until the designer's pick is wired in (ROOF_LOOK ""), and today's
##    ridge is the path's brown (the designer's complaint, held so the margin below means something);
##  - each of A, B and C composes at the hut's footprint, changes nothing but the ridge's strip, keeps
##    the chimney over it, and its apex stands clear of the path's colour by a margin;
##  - the three are three pictures, each with its own snow along the ridge in winter, and the pick is
##    the one constant;
##  - the other buildings that lay the sheet's ridge tile recolour it away from the path.
##   godot --headless --path game --script res://tools/check_roof084.gd
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n". tests/test_roof084.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const TileArt := preload("res://view/tile_art.gd")

## How far (RGB, 0..1, straight-line) a ridge's mean colour must stand from the path's.
const MARGIN := 0.15
## A ridge pixel this near a colour of the path's counts as the path's...
const NEAR_PATH := 0.08
## ...and no more than this share of the apex may be.
const MOST_NEAR := 0.1
const CHIMNEY_XS := Vector2i(34, 40)   # the hut's stone chimney stands over the ridge here
const STRIP_ROWS := Vector2i(2, 13)    # the rows a ridge option may draw on

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["the_hut_is_as_it_was_till_picked", "today_s_ridge_is_the_path_s_brown", "each_option_composes_at_the_hut_s_size",
			"each_ridge_stands_off_the_path", "the_options_are_three_pictures", "snow_lies_on_each_ridge",
			"the_pick_is_one_constant", "the_other_ridges_are_recoloured"]:
		TileArt._cache.clear()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _hut() -> Dictionary:
	return defs.get_def("structures", "hut")


## Every opaque colour of the path's eight looks, and their mean.
func _path() -> Dictionary:
	var look: Dictionary = TileArt._look(defs.get_def("terrain", "path"))
	var colours := {}
	var sum := Color(0, 0, 0, 0)
	var n := 0
	for v in TileArt.VARIANTS:
		var img := TileArt._terrain_image(look, v, 0)
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a < 0.5:
					continue
				colours[c.to_html(false)] = c
				sum += c
				n += 1
	return {"mean": sum / float(n), "colours": colours.values()}


func _dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


## The apex of a hut picture (RIDGE_ROWS, less the chimney's columns): its mean colour, and the
## share of its pixels near one of the path's colours.
func _apex(img: Image, path: Dictionary) -> Dictionary:
	var r: Rect2i = TileArt.RIDGE_ROWS
	var sum := Color(0, 0, 0, 0)
	var n := 0
	var near := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if x >= CHIMNEY_XS.x and x < CHIMNEY_XS.y:
				continue
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			sum += c
			n += 1
			for p in path.colours:
				if _dist(c, p) < NEAR_PATH:
					near += 1
					break
	var mean := sum / float(maxi(n, 1))
	return {"mean": mean, "off": _dist(mean, path.mean), "near": float(near) / float(maxi(n, 1)), "n": n}


func the_hut_is_as_it_was_till_picked() -> String:
	if TileArt.ROOF_LOOK != "":
		return ""   # (wired in: the_pick_is_one_constant holds what it draws)
	if TileArt.structure(_hut(), true).get_image().get_data() != TileArt.look_image(TileArt.STRUCTURES.hut, true, true).get_data():
		return "with ROOF_LOOK \"\" the hut isn't STRUCTURES.hut"
	if TileArt.hut_look("") != TileArt.STRUCTURES.hut:
		return "hut_look(\"\") isn't the hut as it is"
	var tex := TileArt.structure(_hut(), true)
	if TileArt.winter_dress(_hut(), tex) != tex:
		return "with no ridge picked, winter_dress changes the hut"
	for id in ["stone_house", "forge", "storehouse"]:   # (0.87: the chapel taken out; 1.2: the temple has its own snow, tools/ui_temple120_check.gd)
		var d: Dictionary = defs.get_def("structures", id)
		var t := TileArt.structure(d, true)
		if TileArt.winter_dress(d, t) != t:
			return "winter_dress changes the %s" % id
	return ""


func today_s_ridge_is_the_path_s_brown() -> String:
	var a := _apex(TileArt.look_image(TileArt.STRUCTURES.hut, true, true), _path())
	if float(a.off) >= 0.05:
		return "today's ridge is %.3f from the path's mean (the designer saw them as one colour)" % a.off
	return ""


func each_option_composes_at_the_hut_s_size() -> String:
	var fp: Array = _hut().footprint
	var now := TileArt.look_image(TileArt.STRUCTURES.hut, true, true)
	for k in ["A", "B", "C"]:
		if not TileArt.ROOF_LOOKS.has(k):
			return "no option %s" % k
		var r := TileArt.hut_look(k)
		if int(r.size[0]) != int(fp[0]) or int(r.size[1]) != int(fp[1]):
			return "%s is composed for %s, the hut stands on %s" % [k, r.size, fp]
		for p in TileArt.ROOF_LOOKS[k].ridge + TileArt.ROOF_LOOKS[k].get("winter", []):
			if not (p[0] is String and p[0] == "draw" and TileArt.DRAWN.has(String(p[2]))):
				return "%s lays %s, which isn't drawn" % [k, p]
		for p in r.all:
			if p in TileArt.HUT_RIDGE:
				return "%s keeps the sheet's ridge tile" % k
		var img := TileArt.look_image(r, true, true)
		var want := Vector2i(int(fp[0]), int(fp[1])) * TileArt.TILE
		if img.get_size() != want or img.is_invisible():
			return "%s is drawn %s (want %s), or as nothing" % [k, img.get_size(), want]
		if TileArt.look_image(r, false, true).get_data() == img.get_data():
			return "%s looks the same with the hearth lit and out" % k
		for y in want.y:
			for x in want.x:
				var strip := y >= STRIP_ROWS.x and y < STRIP_ROWS.y
				var chim := x >= CHIMNEY_XS.x and x < CHIMNEY_XS.y and y < 8
				if (not strip or chim) and img.get_pixel(x, y) != now.get_pixel(x, y):
					return "%s changes the hut at (%d, %d), outside its ridge (or the chimney)" % [k, x, y]
		var strip_px := 0
		for y in range(STRIP_ROWS.x, STRIP_ROWS.y):
			for x in want.x:
				if img.get_pixel(x, y) != now.get_pixel(x, y):
					strip_px += 1
		if strip_px < 200:
			return "%s hardly changes the ridge (%d px)" % [k, strip_px]
	return ""


func each_ridge_stands_off_the_path() -> String:
	var path := _path()
	var said := []
	for k in ["A", "B", "C"]:
		var a := _apex(TileArt.look_image(TileArt.hut_look(k), true, true), path)
		said.append("%s %.2f off, %d%% near" % [k, a.off, roundi(100.0 * float(a.near))])
		if int(a.n) < 150:
			return "%s's apex is mostly empty (%d px)" % [k, a.n]
		if float(a.off) < MARGIN:
			return "%s's ridge is %.3f from the path's mean colour (want %.2f+)" % [k, a.off, MARGIN]
		if float(a.near) > MOST_NEAR:
			return "%.0f%% of %s's apex is the path's colour (at most %.0f%%)" % [100.0 * float(a.near), k, 100.0 * MOST_NEAR]
	print("  " + ", ".join(said))
	return ""


func the_options_are_three_pictures() -> String:
	var seen := {hash(TileArt.look_image(TileArt.STRUCTURES.hut, true, true).get_data()): "the hut now"}
	for k in ["A", "B", "C"]:
		var hsh := hash(TileArt.look_image(TileArt.hut_look(k), true, true).get_data())
		if seen.has(hsh):
			return "%s looks just like %s" % [k, seen[hsh]]
		seen[hsh] = k
	return ""


## In winter the map lays a look's own snow (`winter_dress`), then `snowcapped`'s: each ridge has
## snow along its top in most of its columns, and the ridge still shows below it.
func snow_lies_on_each_ridge() -> String:
	var snow := Color(0.94, 0.96, 1.0)
	for k in ["A", "B", "C"]:
		var r := TileArt.hut_look(k)
		var summer := TileArt.look_image(r, true, true)
		var img := TileArt.snowcapped(ImageTexture.create_from_image(TileArt.winter_image(r, summer.duplicate())), true).get_image()
		img.convert(Image.FORMAT_RGBA8)
		var cols := 0
		for x in 48:
			for y in range(2, 7):
				if _dist(img.get_pixel(x, y), snow) < 0.12:
					cols += 1
					break
		if cols < 36:
			return "%s has snow on its ridge in %d of 48 columns" % [k, cols]
		var tex := ImageTexture.create_from_image(summer)
		var dressed := TileArt.winter_dress(_hut(), tex)
		if TileArt.ROOF_LOOK == k and dressed.get_image().get_data() == summer.get_data():
			return "%s is picked but winter_dress lays no snow on it" % k
	return ""


## What `ROOF_LOOK := "B"` would draw: `_structure_look` takes the hut's look from `hut_look` by that
## constant, so the look it builds is what the map would get.
func the_pick_is_one_constant() -> String:
	var src := FileAccess.get_file_as_string("res://view/tile_art.gd")
	if src.count("\nconst ROOF_LOOK := ") != 1:
		return "ROOF_LOOK isn't one constant line"
	if not src.contains("r = hut_look(ROOF_LOOK)"):
		return "_structure_look doesn't take the hut's look from ROOF_LOOK"
	var mv := FileAccess.get_file_as_string("res://view/map_view.gd")
	if not mv.contains("TileArt.in_winter(d, spr.texture)") or not src.contains("return snowcapped(winter_dress(def, tex), roofed(def))"):   # (1.4: or an artist's own winter)
		return "the map doesn't lay a picked ridge's own snow in winter"
	if TileArt.ROOF_LOOK != "":
		var r := TileArt.hut_look(TileArt.ROOF_LOOK)
		if TileArt.structure(_hut(), true).get_image().get_data() != TileArt.look_image(r, true, true).get_data():
			return "ROOF_LOOK %s isn't what the hut draws" % TileArt.ROOF_LOOK
		if TileArt.chimney(_hut()) != Vector2(TileArt.HUT_CHIMNEY) or TileArt.rise(_hut()) != 0:
			return "the hut's chimney or rise moved with the pick"
	return ""


## The stone house, the infirmary and the granaries lay the same ridge tile but recolour it (slate,
## moss, straw): none of theirs is the path's brown, so the pick is the hut's alone.
func the_other_ridges_are_recoloured() -> String:
	var path := _path()
	for id in ["stone_house", "infirmary", "granary", "stone_granary"]:
		var r: Dictionary = TileArt.STRUCTURES[id]
		var lays := false
		for p in r.all:
			if p[0] is Vector2i and p[0] == Vector2i(23, 22):
				lays = true
		if not lays:
			return "%s no longer lays the ridge tile (update this check)" % id
		if not String(r.get("swap", {}).get("b88453", "")).length():
			return "%s lays the ridge in the sheet's b88453, the path's brown" % id
		var c := Color(String(r.swap.b88453))
		if _dist(c, path.mean) < 0.1:
			return "%s's ridge colour %s is near the path's" % [id, r.swap.b88453]
		print("  %s ridge %s, %.2f off the path" % [id, r.swap.b88453, _dist(c, path.mean)])
	return ""
