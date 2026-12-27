extends SceneTree
## 1.2 (shrine_art; the designer: "the giant pillared building looks out of place beside the rest of
## the map"): the god's temple drawn anew, in the village's own manner, on the real screen:
##  - the map draws TileArt.TEMPLE_LOOKS[TEMPLE_LOOK], not 0.94's portico (kept as the "" look);
##  - every option is 3x3 with its rise (48 x 64), has none of the portico's pale marble, is warm,
##    keeps a gilt touch (a god's house), and has a wooden door in the middle of its front;
##  - in winter it wears its own snow on the roof (`winter_dress`) before the map's snowcap;
##  - a temple set down beside the player is drawn on the map with that picture, summer and winter.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_temple120_check.gd -- --world-dir DIR --no-new-world [--shots DIR]

const TileArt := preload("res://view/tile_art.gd")
const Clock := preload("res://sim/core/clock.gd")

const MARBLE := ["c4c4cc", "e0e0e6", "9a9aa2", "6e6e78", "3c3c40"]   # the portico's stone and its line
const GILT := ["ffd84a", "d9b64e"]
const SNOW := ["f0f5ff", "d8dee8", "b8c0cc"]
const WOOD := ["b98b5e", "c8a480", "9c7650", "8f673f", "5e4128", "3e2c1b", "a87e54"]

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 60000:
		print("FAIL timed out")
		quit(1)
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run() -> void:
	await _frames(30)
	var w = m.world
	var defs = m.defs
	var def: Dictionary = defs.get_def("structures", "god_temple")
	_art(def)
	await _on_the_map(w, defs, def)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The pictures themselves.
func _art(def: Dictionary) -> void:
	check("a temple look is picked", TileArt.TEMPLE_LOOKS.has(TileArt.TEMPLE_LOOK), "TEMPLE_LOOK %s" % TileArt.TEMPLE_LOOK)
	if not TileArt.TEMPLE_LOOKS.has(TileArt.TEMPLE_LOOK):
		return
	var look: Dictionary = TileArt.TEMPLE_LOOKS[TileArt.TEMPLE_LOOK]
	var img := _rgba(TileArt.structure(def, true).get_image())
	check("the temple is drawn as the picked look", img.get_data() == TileArt.look_image(look, true, def.has("burns")).get_data())
	check("...not as the old portico", img.get_data() != TileArt.look_image(TileArt.STRUCTURES.god_temple, true, def.has("burns")).get_data())
	check("...standing as tall as its look says", TileArt.rise(def) == int(look.get("rise", 0)) and TileArt.rise(def) == 1)
	for k in ["A", "B", "C"]:
		check("option %s is there to swap in" % k, TileArt.TEMPLE_LOOKS.has(k))
		if not TileArt.TEMPLE_LOOKS.has(k):
			continue
		var r: Dictionary = TileArt.TEMPLE_LOOKS[k]
		var o := TileArt.look_image(r, true, false)
		check("option %s: 3x3 standing a tile above it (48 x 64)" % k, Array(r.size) == [3, 3] and int(r.get("rise", 0)) == 1 and o.get_width() == 48 and o.get_height() == 64, "%s" % [o.get_size()])
		var c := _counts(o)
		check("option %s: none of the portico's pale marble" % k, int(c.marble) == 0, "%d px" % int(c.marble))
		check("option %s: warm, as the village is" % k, float(c.warm) >= 0.9 * float(c.opaque), "%d of %d warm" % [int(c.warm), int(c.opaque)])
		check("option %s: a gilt touch, for a god's house" % k, int(c.gilt) >= 12, "%d px" % int(c.gilt))
		var door := _hex(o.get_pixel(23, 50)) in WOOD or _hex(o.get_pixel(24, 50)) in WOOD
		check("option %s: a wooden door in the middle of its front" % k, door, "%s %s" % [_hex(o.get_pixel(23, 50)), _hex(o.get_pixel(24, 50))])
		var snowy := TileArt.winter_image(r, o.duplicate())
		var s := _counts(snowy)
		check("option %s: its own snow on the roof in winter" % k, int(s.snow) >= 100, "%d px" % int(s.snow))
	var tex := TileArt.structure(def, true)
	check("winter dresses the temple's roof", TileArt.winter_dress(def, tex) != tex)


## A temple set down beside the player, on the map, summer then winter.
func _on_the_map(w, defs, def: Dictionary) -> void:
	var pc = w.pc_entity()
	var at = _room(w, pc.pos + Vector2i(-1, -5), def)
	check("room for a temple by the player", at != null)
	if at == null:
		return
	var t: Dictionary = w.add_structure(defs, "god_temple", at)
	t["god"] = "green"
	m.map_view.draw_built()
	await _frames(20)
	var spr := _sprite_of(at)
	check("the temple is on the map", spr != null and spr.texture != null)
	if spr != null and spr.texture != null:
		check("...drawn as the picked look", _rgba(spr.texture.get_image()).get_data() == _rgba(TileArt.structure(def, true).get_image()).get_data())
	await _shot("temple120_summer")
	var cal: Dictionary = defs.config.calendar
	var day: int = (w.time / Clock.DAY) * Clock.DAY
	while Clock.season(day, cal) != "winter":
		day += Clock.DAY
	w.time = day + 11 * Clock.HOUR
	m.map_view.draw_built()
	await _frames(20)
	spr = _sprite_of(at)
	check("the temple is on the winter map", spr != null and spr.texture != null)
	if spr != null and spr.texture != null:
		var want := TileArt.snowcapped(TileArt.winter_dress(def, TileArt.structure(def, true)), TileArt.roofed(def))
		var got := _rgba(spr.texture.get_image())
		check("...wearing its winter snow", got.get_data() == _rgba(want.get_image()).get_data())
		var roof := 0
		for y in 32:
			for x in got.get_width():
				var p := got.get_pixel(x, y)
				if p.a > 0.5 and p.r > 0.8 and p.g > 0.8 and p.b > 0.85:
					roof += 1
		check("...snow lying on its roof", roof >= 300, "%d px" % roof)
	for b in m.find_children("*", "Button", true, false):   # the season's card, put away for the picture
		if b.is_visible_in_tree() and b.text == "Carry on":
			b.pressed.emit()
	await _frames(20)
	await _shot("temple120_winter")


## A free 3x3 spot near `near`, its tiles walkable and unbuilt, the player off it.
func _room(w, near: Vector2i, def: Dictionary):
	var fp: Array = def.footprint
	var pc = w.pc_entity()
	for r in range(0, 10):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = near + Vector2i(dx, dy)
				var ok := true
				for yy in int(fp[1]):
					for xx in int(fp[0]):
						var q: Vector2i = p + Vector2i(xx, yy)
						if not w.map.walkable(q) or w.structure_at(q) != null or q == pc.pos:
							ok = false
				if ok:
					return p
	return null


func _sprite_of(at: Vector2i) -> Sprite2D:
	var want := Vector2(at.x, at.y - 1) * TileArt.TILE
	for c in m.map_view._built.get_children():
		if c is Sprite2D and not c.is_queued_for_deletion() and c.position == want and c.texture != null and c.texture.get_height() == 64:
			return c
	return null


func _counts(img: Image) -> Dictionary:
	var c := {"opaque": 0, "warm": 0, "marble": 0, "gilt": 0, "snow": 0}
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if p.a < 0.5:
				continue
			var h := _hex(p)
			c.opaque += 1
			if p.r >= p.b:
				c.warm += 1
			if h in MARBLE:
				c.marble += 1
			if h in GILT:
				c.gilt += 1
			if h in SNOW:
				c.snow += 1
	return c


func _hex(p: Color) -> String:
	return p.to_html(false)


func _rgba(img: Image) -> Image:
	var i := img.duplicate() as Image
	if i.is_compressed():
		i.decompress()
	i.convert(Image.FORMAT_RGBA8)
	return i
