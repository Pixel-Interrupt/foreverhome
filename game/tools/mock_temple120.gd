extends SceneTree
## 1.2 (shrine_art; the designer: "the giant pillared building looks out of place beside the rest of
## the map"): pictures of the god's temple to choose from, drawn from the map's own art
## (view/tile_art.gd), nothing wired in by drawing them.
##   godot --headless --path game --script res://tools/mock_temple120.gd -- --out /abs/dir
## Writes, into --out:
##  - temple_now.png: the 0.94 portico (STRUCTURES.god_temple) in a village, at the map's normal
##    zoom (2x): a hut, a stone house, a granary, the god's sticks and shrine (the levels before it), and
##    folk for size; the same scene in winter beneath;
##  - temple_a.png, temple_b.png, temple_c.png: each of TileArt.TEMPLE_LOOKS in that scene;
##  - temple_<x>_4x.png: each (and now) alone on grass at 4x, summer and winter, so the pixels show;
##  - temple_mockups.png: the four scenes side by side, now first.
## TileArt.TEMPLE_LOOK is the one-line change that wires a pick in ("" is the portico).
## A look, not a check: it prints what it wrote.

const Defs := preload("res://sim/defs/defs.gd")
const TileArt := preload("res://view/tile_art.gd")
const Args := preload("res://tools/args.gd")

const T := 16
const BG := Color("272822")
const GAME := 2     # the map's normal zoom (MapView.ZOOMS[0])
const NEAR := 4

var defs: Defs


func _initialize() -> void:
	var a := Args.parse()
	var out := String(a.get("out", ""))
	if out == "":
		print("FAIL --out /abs/dir is needed")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	if not TileArt.has_sheets():
		print("FAIL the tile sheets did not load")
		quit(1)
		return
	var scenes := []
	for k in ["now"] + _looks():
		var name := "temple_%s" % k.to_lower()
		var sc := _scene(k)
		_save(sc, out.path_join(name + ".png"))
		_save(_near(k), out.path_join(name + "_4x.png"))
		scenes.append(sc)
	_save(_side_by_side(scenes, 12), out.path_join("temple_mockups.png"))
	quit(0)


func _looks() -> Array:
	var ks := []
	for k in ["A", "B", "C"]:
		if TileArt.TEMPLE_LOOKS.has(k):
			ks.append(k)
	return ks


func _look(k: String) -> Dictionary:
	return TileArt.STRUCTURES.god_temple if k == "now" else TileArt.TEMPLE_LOOKS[k]


func _temple(k: String, winter: bool) -> Image:
	var img := TileArt.look_image(_look(k), true, false)
	if not winter:
		return img
	return _snowy(TileArt.winter_image(_look(k), img), String(_look(k).get("snow", "")) != "tops")


func _snowy(img: Image, roofed: bool) -> Image:
	return TileArt.snowcapped(ImageTexture.create_from_image(img), roofed).get_image()


func _save(img: Image, path: String) -> void:
	img.save_png(path)
	print("wrote " + path)


## Ground `cols` x `rows` tiles of a terrain, each its map variant (snowy in winter).
func _ground(cols: int, rows: int, winter: bool, terrain := "grass") -> Image:
	var look: Dictionary = TileArt._look(defs.get_def("terrain", terrain))
	var img := Image.create(cols * T, rows * T, false, Image.FORMAT_RGBA8)
	for y in rows:
		for x in cols:
			var t := TileArt._terrain_image(look, TileArt.variant(x + 40, y + 17), 0)
			if winter:
				t = TileArt.seasonal(t, "winter")
			img.blit_rect(t, Rect2i(0, 0, T, T), Vector2i(x, y) * T)
	return img


func _path(img: Image, cells: Array, winter: bool) -> void:
	var look: Dictionary = TileArt._look(defs.get_def("terrain", "path"))
	for c in cells:
		var t := TileArt._terrain_image(look, TileArt.variant(c.x + 40, c.y + 17), 0)
		if winter:
			t = TileArt.seasonal(t, "winter")
		img.blit_rect(t, Rect2i(0, 0, T, T), c * T)


## A structure picture on `img`, its footprint's top-left at tile `at` (it stands `rise` above).
func _stand(img: Image, pic: Image, at: Vector2i, rise: int) -> void:
	pic.convert(Image.FORMAT_RGBA8)
	img.blend_rect(pic, Rect2i(Vector2i.ZERO, pic.get_size()), (at - Vector2i(0, rise)) * T)


func _building(img: Image, id: String, at: Vector2i, winter: bool) -> void:
	var d: Dictionary = defs.get_def("structures", id)
	var tex: Texture2D = TileArt.structure(d, true)
	if winter:
		tex = TileArt.snowcapped(TileArt.winter_dress(d, tex), TileArt.roofed(d))
	_stand(img, tex.get_image(), at, TileArt.rise(d))


func _person(img: Image, at: Vector2i, tunic: Color, who: String) -> void:
	var tex: Texture2D = TileArt.person(tunic, who)
	var p := tex.get_image() if tex != null else null
	if p == null or p.is_empty():
		return
	p.convert(Image.FORMAT_RGBA8)
	img.blend_rect(p, Rect2i(Vector2i.ZERO, p.get_size()), at * T + Vector2i((T - p.get_width()) / 2, T - p.get_height()))


## A village street, summer over winter: hut, stone house, the god's sticks and shrine, this temple,
## a granary, folk on the path between.
func _street(k: String, winter: bool) -> Image:
	var sc := _ground(19, 7, winter)
	var path := []
	for x in 19:
		path.append(Vector2i(x, 6))
	path.append(Vector2i(9, 5))
	_path(sc, path, winter)
	_building(sc, "hut", Vector2i(0, 2), winter)
	_building(sc, "stone_house", Vector2i(3, 2), winter)
	_building(sc, "god_sticks", Vector2i(6, 4), winter)
	_building(sc, "god_shrine", Vector2i(7, 4), winter)
	var r := int(_look(k).get("rise", 0))
	_stand(sc, _temple(k, winter), Vector2i(8, 2), r)
	_building(sc, "god_shrine", Vector2i(11, 4), winter)
	_building(sc, "granary", Vector2i(12, 2), winter)
	_building(sc, "hut", Vector2i(15, 2), winter)
	_person(sc, Vector2i(9, 5), Color("7a4a8a"), "priest")
	_person(sc, Vector2i(6, 6), Color("3a6a8a"), "walker")
	_person(sc, Vector2i(14, 6), Color("8a5a2a"), "farmer")
	return sc


func _scene(k: String) -> Image:
	return _stack([_scaled(_street(k, false), GAME), _scaled(_street(k, true), GAME)], 6)


func _near(k: String) -> Image:
	var r := int(_look(k).get("rise", 0))
	var parts := []
	for winter in [false, true]:
		var g := _ground(5, 4 + r, winter)
		_path(g, [Vector2i(2, 3 + r)], winter)
		_stand(g, _temple(k, winter), Vector2i(1, r), r)
		_person(g, Vector2i(2, 3 + r), Color("7a4a8a"), "priest")
		parts.append(_scaled(g, NEAR))
	return _side_by_side(parts, 8)


func _scaled(img: Image, k: int) -> Image:
	var c := img.duplicate() as Image
	c.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
	return c


func _canvas(w: int, h: int) -> Image:
	var c := Image.create(w, h, false, Image.FORMAT_RGBA8)
	c.fill(BG)
	return c


func _stack(parts: Array, gap: int) -> Image:
	var w := 0
	var h := 0
	for p in parts:
		w = maxi(w, p.get_width())
		h += p.get_height() + gap
	var c := _canvas(w + 2 * gap, h + gap)
	var y := gap
	for p in parts:
		c.blit_rect(p, Rect2i(Vector2i.ZERO, p.get_size()), Vector2i(gap + (w - p.get_width()) / 2, y))
		y += p.get_height() + gap
	return c


func _side_by_side(parts: Array, gap: int) -> Image:
	var w := 0
	var h := 0
	for p in parts:
		w += p.get_width() + gap
		h = maxi(h, p.get_height())
	var c := _canvas(w + gap, h + 2 * gap)
	var x := gap
	for p in parts:
		c.blit_rect(p, Rect2i(Vector2i.ZERO, p.get_size()), Vector2i(x, gap))
		x += p.get_width() + gap
	return c
