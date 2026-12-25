extends SceneTree
## 0.84 (roof): the hut's ridge options for the designer to choose from, drawn from the map's own art
## (view/tile_art.gd: ROOF_LOOKS, laid in by `hut_look`), nothing wired in by drawing them.
##   godot --headless --path game --script res://tools/mock_roof084.gd -- --out /abs/build/logs/roof084
## Writes, into --out:
##  - roof_A.png, roof_B.png, roof_C.png: a dirt path past two huts on grass at the map's own scale
##    (2x: its normal zoom), today's hut on the left and this ridge on the right, someone on the path
##    for size, in summer and in winter (the ridge's own snow, `winter_dress`, then the map's on roofs,
##    `snowcapped`, and its winter land);
##    below that the hut on the path at 3x the map's scale (6x), summer and winter;
##  - roof_now.png: the same panel with today's ridge on both;
##  - roof_mockups.png: the four side by side, today's first, then A, B, C.
## A look, not a check: it prints what it wrote.

const Defs := preload("res://sim/defs/defs.gd")
const TileArt := preload("res://view/tile_art.gd")
const Args := preload("res://tools/args.gd")

const T := 16
const BG := Color("272822")
const GAME := 2     # the map's normal zoom (MapView.ZOOMS[0])
const NEAR := 6     # three times that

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
	var now := _panel("")
	_save(now, out.path_join("roof_now.png"))
	var panels := [now]
	for k in ["A", "B", "C"]:
		if not TileArt.ROOF_LOOKS.has(k):
			print("FAIL no ROOF_LOOKS[%s]" % k)
			quit(1)
			return
		var p := _panel(k)
		_save(p, out.path_join("roof_%s.png" % k))
		panels.append(p)
	_save(_side_by_side(panels, 12), out.path_join("roof_mockups.png"))
	quit(0)


func _save(img: Image, path: String) -> void:
	img.save_png(path)
	print("wrote " + path)


## The hut with `look`'s ridge ("" today's), as the map draws it in `season`: in winter the look's own
## snow along the ridge (`winter_image`, as `winter_dress` lays it), then `snowcapped`'s.
func _hut(look: String, season := "summer") -> Image:
	var r := TileArt.hut_look(look)
	var img := TileArt.look_image(r, true, true)
	if season != "winter":
		return img
	var i := TileArt.snowcapped(ImageTexture.create_from_image(TileArt.winter_image(r, img)), true).get_image()
	i.convert(Image.FORMAT_RGBA8)
	return i


## Grass `cols` x `rows` tiles, each its map variant, with the dirt path on the cells `path` holds
## (its banks worked out as the map's atlas does: off the picture counts as more path).
func _land(cols: int, rows: int, path: Dictionary, season: String) -> Image:
	var grass: Dictionary = TileArt._look(defs.get_def("terrain", "grass"))
	var dirt: Dictionary = TileArt._look(defs.get_def("terrain", "path"))
	var img := Image.create(cols * T, rows * T, false, Image.FORMAT_RGBA8)
	for y in rows:
		for x in cols:
			var on := path.has(Vector2i(x, y))
			var tile: Image
			if on:
				tile = TileArt._terrain_image(dirt, TileArt.variant(x + 40, y + 17), _mask(path, cols, rows, x, y))
			else:
				tile = TileArt._terrain_image(grass, TileArt.variant(x + 40, y + 17), 0)
			img.blit_rect(tile, Rect2i(0, 0, T, T), Vector2i(x, y) * T)
	return TileArt.seasonal(img, season)


## The blob mask of TileArt._mask, over a set of path cells.
func _mask(path: Dictionary, w: int, h: int, x: int, y: int) -> int:
	var off := func(dx: int, dy: int) -> bool:
		var q := Vector2i(x + dx, y + dy)
		return q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and not path.has(q)
	var n: bool = off.call(0, -1)
	var s: bool = off.call(0, 1)
	var e: bool = off.call(1, 0)
	var wst: bool = off.call(-1, 0)
	var m := (1 if n else 0) | (2 if e else 0) | (4 if s else 0) | (8 if wst else 0)
	if not n and not e and off.call(1, -1):
		m |= 16
	if not s and not e and off.call(1, 1):
		m |= 32
	if not s and not wst and off.call(-1, 1):
		m |= 64
	if not n and not wst and off.call(-1, -1):
		m |= 128
	return m


func _stand(img: Image, pic: Image, at: Vector2i) -> void:
	img.blend_rect(pic, Rect2i(Vector2i.ZERO, pic.get_size()), at * T)


func _person(img: Image, at: Vector2i, tunic: Color, who: String) -> void:
	var tex: Texture2D = TileArt.person(tunic, who)
	var p := tex.get_image() if tex != null else null
	if p == null or p.is_empty():
		return
	p.convert(Image.FORMAT_RGBA8)
	img.blend_rect(p, Rect2i(Vector2i.ZERO, p.get_size()), at * T + Vector2i((T - p.get_width()) / 2, T - p.get_height()))


## Two huts on the grass, the path running behind them and down between them: today's on the left,
## `look`'s on the right, someone on the path.
func _scene(look: String, season: String) -> Image:
	var path := {}
	for x in 11:
		path[Vector2i(x, 1)] = true
	for y in range(1, 6):
		path[Vector2i(5, y)] = true
	for x in range(5, 11):
		path[Vector2i(x, 5)] = true
	var scene := _land(11, 6, path, season)
	_stand(scene, _hut("", season), Vector2i(1, 2))
	_stand(scene, _hut(look, season), Vector2i(7, 2))
	_person(scene, Vector2i(5, 3), Color("7a4a8a"), "walker")
	return scene


## The hut with `look`'s ridge on the path's edge, close up.
func _near(look: String, season: String) -> Image:
	var path := {}
	for x in 5:
		path[Vector2i(x, 0)] = true
		path[Vector2i(x, 4)] = true
	var g := _land(5, 5, path, season)
	_stand(g, _hut(look, season), Vector2i(1, 1))
	return _scaled(g, NEAR)


func _panel(look: String) -> Image:
	var scenes := _side_by_side([_scaled(_scene(look, "summer"), GAME), _scaled(_scene(look, "winter"), GAME)], 8)
	var near := _side_by_side([_near(look, "summer"), _near(look, "winter")], 8)
	return _stack([scenes, near], 8)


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
