extends SceneTree
## 1.6 the land on the real screen, in the player's summer noon (stone_path_varied, stone_path_worn,
## soot_and_noise, land_shows_kind):
##  - a long stone path newly laid: no two of its tiles in a row alike;
##  - the same path walked until it is worn (Paths.footstep, as anybody's step counts): greyer, and with less
##    told apart in it, and rough still at the end nobody walks;
##  - a smelter fired for a week blackens the ground about it, and not the ground further off;
##  - a pen with more beasts than it feeds stands in short turf, bare in patches;
##  - a long press says why the hunting is poor there.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_land160_check.gd -- --world-dir DIR --no-new-world [--shots DIR]

const TileArt := preload("res://view/tile_art.gd")
const Clock := preload("res://sim/core/clock.gd")
const Work := preload("res://sim/systems/work.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Imprint := preload("res://sim/systems/imprint.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Pens := preload("res://sim/systems/pens.gd")
const Livestock := preload("res://sim/systems/livestock.gd")

const W := 16
const H := 40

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


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(30)
	var w = m.world
	var defs = m.defs
	var cal: Dictionary = defs.config.calendar
	var day: int = (w.time / Clock.DAY) * Clock.DAY
	while Clock.season(day, cal) != "summer":
		day += Clock.DAY
	w.time = day + 12 * Clock.HOUR
	check("the map is in front", not is_instance_valid(m.title))
	var o := _clear_ground(w, defs)
	var pc = w.pc_entity()

	# --- stone, new and worn
	for x in W:
		for y in 2:
			Paths.set_kind(w, defs, o + Vector2i(x, 3 + y), "stone_path")
	for y in range(5, 9):
		Paths.set_kind(w, defs, o + Vector2i(8, y), "stone_path")
	pc.pos = o + Vector2i(8, 9)
	var new_img: Image = await _look("land160_stone_new")
	var tiles := []
	for x in range(3, 13):
		tiles.append(_tile(new_img, o + Vector2i(x, 3)))
	var same := 0
	for i in range(1, tiles.size()):
		same += int(_unlike(tiles[i], tiles[i - 1]) < 0.02)
	check("a stone path's tiles vary from one to the next", same == 0, "%d of 9 pairs alike" % same)
	for x in W:
		for k in (1600 if x >= 5 else 0):
			Paths.footstep(w, defs, o + Vector2i(x, 3))
			if k < 700:
				Paths.footstep(w, defs, o + Vector2i(x, 4))
	pc.action = {"type": "sleep"}   # (1.6.2: the ground shows its wear by morning)
	Paths.settle(w, defs)
	pc.action = null
	var worn_img: Image = await _look("land160_stone_worn")
	var a := _of(new_img, o + Vector2i(10, 3))
	var b := _of(worn_img, o + Vector2i(10, 3))
	print("   a tile new: colour %.3f, told apart %.3f; walked: %.3f, %.3f" % [a[0], a[1], b[0], b[1]])
	check("worn, it is greyer and smoother", b[0] < a[0] * 0.9 and b[1] < a[1] * 0.7, "%s to %s" % [a, b])
	check("...and rough still where nobody walks", _unlike(_tile(worn_img, o + Vector2i(2, 3)), _tile(new_img, o + Vector2i(2, 3))) < 0.02)

	# --- a smelter, and pits by it
	var at := o + Vector2i(7, 16)
	var s: Dictionary = w.add_structure(defs, "smelter", at, 0.0, false)
	w.index_structures(defs)
	pc.pos = o + Vector2i(8, 20)
	var cold: Image = await _look("")
	for d in 8:
		s.fuel = 50.0
		Fire.warm(w, defs, s, Clock.DAY)
		Imprint.day(w, defs)
	for q in [Vector2i(2, 13), Vector2i(3, 13), Vector2i(2, 14), Vector2i(3, 14), Vector2i(4, 14), Vector2i(3, 15)]:
		Work.work_out(w, defs, o + q, "spoil")
		m.map_view.repaint_tile(o + q)
	var hot: Image = await _look("land160_smelting")
	var by := at + Vector2i(-1, 1)
	var off := at + Vector2i(0, 7)
	print("   beside the smelter %.2f, was %.2f; seven tiles off %.2f, was %.2f" % [_of(hot, by)[2], _of(cold, by)[2], _of(hot, off)[2], _of(cold, off)[2]])
	check("the ground by a working smelter is black with soot", _of(hot, by)[2] < _of(cold, by)[2] * 0.85)
	check("...and not further off", absf(_of(hot, off)[2] - _of(cold, off)[2]) < 0.05)
	m._open_inspect(by)
	await _frames(20)
	check("a long press says the game keeps away", _says("Game keeps away"))
	m.sheet.close()

	# --- a pen with too many in it
	var pen: Dictionary = w.add_structure(defs, "pen", o + Vector2i(6, 28), 0.0, false)
	w.index_structures(defs)
	var home: String = String(w.map.places[0].id)
	for pl in w.map.places:
		if (pl.area as Rect2i).has_point(o):
			home = String(pl.id)
	pc.pos = o + Vector2i(8, 33)
	var before: Image = await _look("")
	var area := Rect2i(o, Vector2i(W, H))
	for pl in w.map.places:   # (the pen's own village: the one whose land it stands in)
		if String(pl.id) == home:
			pl.area = (pl.area as Rect2i).merge(area)
	for i in 9:
		Livestock.keep(w, defs, "goat", home, Livestock.pen_tile(w, defs, pen, o + Vector2i(7, 29)), 1)
	Pens.forget(w, home)
	Imprint.day(w, defs)
	var after: Image = await _look("land160_herding")
	var t: Array = Imprint.turf(w, defs).filter(func(q): return (q[0] as Rect2i).has_point(o + Vector2i(6, 28)))
	check("the beasts keep turf about the pen", not t.is_empty() and float(t[0][2]) > 0.0, "%s" % [t])
	var moved := 0
	for x in range(3, 13):
		moved += int(_unlike(_tile(before, o + Vector2i(x, 32)), _tile(after, o + Vector2i(x, 32))) > 0.03)
	check("...and it shows", moved >= 6, "%d of 10 tiles changed" % moved)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The screen as it is now, cards away, kept as `name` with --shots.
func _look(name: String) -> Image:
	await _frames(30)
	for b in m.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text in ["Carry on", "Close"]:
			b.pressed.emit()
	if m.sheet != null and m.sheet.visible:
		m.sheet.close()
	await _frames(30)
	var img: Image = root.get_texture().get_image()
	if shots != "" and name != "":
		img.save_png(shots.path_join(name + ".png"))
	return img


func _says(words: String) -> bool:
	for l in m.sheet.find_children("*", "", true, false):
		if (l is Label or l is RichTextLabel) and words in l.text:
			return true
	return false


## A stretch near the player laid to grass, with nothing standing in it: its corner.
func _clear_ground(w, defs) -> Vector2i:
	var pc = w.pc_entity()
	for r in range(0, 160, 2):
		for dy in range(-r, r + 1, 2):
			for dx in range(-r, r + 1, 2):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var o: Vector2i = pc.pos + Vector2i(dx, dy)
				var box := Rect2i(o - Vector2i(6, 6), Vector2i(W + 12, H + 12))
				if not Rect2i(0, 0, w.map.width, w.map.height).encloses(box) or w.structures.any(func(s): return box.has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))):
					continue
				var changes := []
				for y in H:
					for x in W:
						changes.append([o + Vector2i(x, y), "grass"])
						w.paths.erase((o.y + y) * w.map.width + o.x + x)
				load("res://sim/systems/wilding.gd")._change(w, defs, changes)
				for c in changes:
					m.map_view.repaint_tile(c[0])
				return o
	return pc.pos


# --- reading the screen ------------------------------------------------------------------------

## A tile's pixels as the screen has them, 8 x 8 of them.
func _tile(img: Image, p: Vector2i) -> Array:
	var out := []
	for y in 8:
		for x in 8:
			var s: Vector2 = m.map_view.get_global_transform_with_canvas() * ((Vector2(p) + Vector2((x + 0.5) / 8.0, (y + 0.5) / 8.0)) * TileArt.TILE)
			out.append(img.get_pixel(clampi(int(s.x), 0, img.get_width() - 1), clampi(int(s.y), 0, img.get_height() - 1)))
	return out


func _unlike(a: Array, b: Array) -> float:
	var sum := 0.0
	for i in a.size():
		sum += absf(a[i].r - b[i].r) + absf(a[i].g - b[i].g) + absf(a[i].b - b[i].b)
	return sum / a.size()


## [how coloured, how told apart, how light] a tile is.
func _of(img: Image, p: Vector2i) -> Array:
	var px := _tile(img, p)
	var sat := 0.0
	var v := 0.0
	for c: Color in px:
		sat += c.s
		v += c.v
	v /= px.size()
	var dev := 0.0
	for c: Color in px:
		dev += absf(c.v - v)
	return [sat / px.size(), dev / px.size(), v]
