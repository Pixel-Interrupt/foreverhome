extends SceneTree
## 0.84 (art): pictures for the designer to choose from and to compare, drawn from the map's own
## art (view/tile_art.gd), nothing wired in by drawing them.
##   godot --headless --path game --script res://tools/mock_art084.gd -- --out /abs/dir [--lamps before|after]
## Writes, into --out:
##  - forge_A.png, forge_B.png, forge_C.png: each of TileArt.FORGE_LOOKS on grass at the map's own
##    scale (2x: its normal zoom), between a hut and the forge as it is now with someone standing by
##    for size, and below that at 3x the map's scale (6x), lit and out;
##  - forge_mockups.png: the three side by side, the current forge's panel first;
##  - with --lamps <name>: glow_lamp_<name>.png, the glow-lantern charged and spent beside a
##    standing lantern and a hut, at 2x and 6x (run it before a change and after).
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
	if a.has("ref"):   # the buildings the options sit among, at 4x (for drawing them)
		var parts := []
		for id in String(a.ref).split(","):
			var r: Dictionary = TileArt.STRUCTURES[id]
			var g := _grass(int(r.size[0]) + 1, int(r.size[1]) + int(r.get("rise", 0)) + 1)
			_stand(g, TileArt.look_image(r, true, true), Vector2i(0, int(r.get("rise", 0))), int(r.get("rise", 0)))
			parts.append(_scaled(g, 4))
		_save(_side_by_side(parts, 8), out.path_join("ref.png"))
		quit(0)
		return
	if a.has("lamps"):
		_save(_lamps(), out.path_join("glow_lamp_%s.png" % String(a.lamps)))
		quit(0)
		return
	var panels := [_forge_panel("")]
	for k in ["A", "B", "C"]:
		if not TileArt.FORGE_LOOKS.has(k):
			print("FAIL no FORGE_LOOKS[%s]" % k)
			quit(1)
			return
		var p := _forge_panel(k)
		_save(p, out.path_join("forge_%s.png" % k))
		panels.append(p)
	_save(_side_by_side(panels, 12), out.path_join("forge_mockups.png"))
	quit(0)


func _save(img: Image, path: String) -> void:
	img.save_png(path)
	print("wrote " + path)


## Grass `cols` x `rows` tiles, each its map variant.
func _grass(cols: int, rows: int) -> Image:
	var look: Dictionary = TileArt._look(defs.get_def("terrain", "grass"))
	var img := Image.create(cols * T, rows * T, false, Image.FORMAT_RGBA8)
	for y in rows:
		for x in cols:
			img.blit_rect(TileArt._terrain_image(look, TileArt.variant(x + 40, y + 17), 0), Rect2i(0, 0, T, T), Vector2i(x, y) * T)
	return img


func _forge_image(look: String, lit: bool) -> Image:
	if look == "":
		return TileArt.look_image(TileArt.STRUCTURES.forge, lit, true)
	return TileArt.look_image(TileArt.FORGE_LOOKS[look], lit, true)


func _rise(look: String) -> int:
	return int((TileArt.STRUCTURES.forge if look == "" else TileArt.FORGE_LOOKS[look]).get("rise", 0))


## A structure picture on `img`, its footprint's top-left at tile `at` (it stands `rise` above).
func _stand(img: Image, pic: Image, at: Vector2i, rise: int) -> void:
	img.blend_rect(pic, Rect2i(Vector2i.ZERO, pic.get_size()), (at - Vector2i(0, rise)) * T)


func _person(img: Image, at: Vector2i, tunic: Color, who: String) -> void:
	var tex: Texture2D = TileArt.person(tunic, who)
	var p := tex.get_image() if tex != null else null
	if p == null or p.is_empty():
		return
	p.convert(Image.FORMAT_RGBA8)
	img.blend_rect(p, Rect2i(Vector2i.ZERO, p.get_size()), at * T + Vector2i((T - p.get_width()) / 2, T - p.get_height()))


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


## The context row (a hut, the forge as it is, someone, this look) at the map's scale, then this
## look lit and out at three times that. `look` "" is the current forge (its own panel).
func _forge_panel(look: String) -> Image:
	var scene := _grass(11, 5)
	_stand(scene, TileArt.look_image(TileArt.STRUCTURES.hut, true, true), Vector2i(0, 1), 0)
	_stand(scene, _forge_image("", true), Vector2i(4, 2), _rise(""))
	_person(scene, Vector2i(6, 3), Color("7a4a8a"), "smith")
	_stand(scene, _forge_image(look, true), Vector2i(8, 2), _rise(look))
	var near := []
	for lit in [true, false]:
		var g := _grass(4, 2 + _rise(look))
		_stand(g, _forge_image(look, lit), Vector2i(1, _rise(look)), _rise(look))
		near.append(_scaled(g, NEAR))
	return _stack([_scaled(scene, GAME), _side_by_side(near, 8)], 8)


## The lamps: a hut, a standing lantern, the glow-lantern charged and spent, someone beside them;
## then the glow-lantern charged and spent at three times the map's scale.
func _lamps() -> Image:
	var gd: Dictionary = defs.get_def("structures", "glow_lantern")
	var ld: Dictionary = defs.get_def("structures", "standing_lantern")
	var hd: Dictionary = defs.get_def("structures", "hut")
	var rise := TileArt.rise(gd)
	var scene := _grass(10, 4)
	_stand(scene, _tex_image(TileArt.structure(hd, true)), Vector2i(0, 0), 0)
	_stand(scene, _tex_image(TileArt.structure(ld, true)), Vector2i(4, 2), TileArt.rise(ld))
	_stand(scene, _tex_image(TileArt.structure(gd, true)), Vector2i(6, 2), rise)
	_person(scene, Vector2i(7, 2), Color("3a6a8a"), "lamplighter")
	_stand(scene, _tex_image(TileArt.structure(gd, false)), Vector2i(8, 2), rise)
	var near := []
	for lit in [true, false]:
		var g := _grass(2, 1 + rise)
		_stand(g, _tex_image(TileArt.structure(gd, lit)), Vector2i(0, rise), rise)
		_person(g, Vector2i(1, rise), Color("3a6a8a"), "lamplighter")
		near.append(_scaled(g, NEAR))
	return _stack([_scaled(scene, GAME), _side_by_side(near, 8)], 8)


func _tex_image(tex: Texture2D) -> Image:
	var i := tex.get_image()
	i.convert(Image.FORMAT_RGBA8)
	return i
