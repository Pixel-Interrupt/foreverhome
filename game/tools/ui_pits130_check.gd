extends SceneTree
## 1.3 (pit_look; the designer: "Mak the dug out tile look more like a pit... so it looks like one big
## pit instead of lots of tiny single tile holes"): dug-out ground on the real screen, in the player's
## summer noon:
##  - a lone tile, a 3x3, and an irregular blob dug out beside the player (Work.work_out, the way a dig
##    ends), each tile repainted as the map view does on the `worked_out` event (`repaint_tile`);
##  - what the map paints at every tile of them (and round them) is the plan's look for it made afresh
##    (TileArt.plan_coords): each piece picked from its eight neighbours, the edges from the banked tiles;
##  - on the screen the middle of the 3x3 and of the blob's thick part are the pit's grey rubble floor
##    (look A), the lone tile's middle is a hole and its corners are not, and the grass beside the pits
##    is untouched.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_pits130_check.gd -- --world-dir DIR --no-new-world [--shots DIR]

const TileArt := preload("res://view/tile_art.gd")
const Clock := preload("res://sim/core/clock.gd")
const Work := preload("res://sim/systems/work.gd")
const Spoil := preload("res://sim/systems/spoil.gd")

## The ground dug, by rows, round the player's spot "P" (left undug).
const SHAPES := [
	"..........",
	".w...www..",
	".....www..",
	".....www..",
	"....P.....",
	"..wwww....",
	".wwwwww.w.",
	"..ww.www..",
	"...wwww...",
	"..........",
]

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
	await _frames(30)
	var w = m.world
	var defs = m.defs
	# a summer noon, so the pits are seen as they are drawn
	var cal: Dictionary = defs.config.calendar
	var day: int = (w.time / Clock.DAY) * Clock.DAY
	while Clock.season(day, cal) != "summer":
		day += Clock.DAY
	w.time = day + 12 * Clock.HOUR
	var at = _open_ground(w, defs)
	check("open ground near the player to dig", at != null)
	if at == null:
		_end()
		return
	var pc = w.pc_entity()
	var dug := []
	for y in SHAPES.size():
		for x in String(SHAPES[y]).length():
			var p: Vector2i = at + Vector2i(x, y)
			if String(SHAPES[y])[x] == "P":
				pc.pos = p
			elif String(SHAPES[y])[x] == "w":
				Work.work_out(w, defs, p, "spoil")
				dug.append(p)
	for p in dug:
		m.map_view.repaint_tile(p)
	await _frames(40)
	_close_cards()
	await _frames(20)
	check("every tile dug is spoil", dug.all(func(p): return w.map.terrain_at(p) == "spoil"), "%d tiles" % dug.size())
	_painted(w, defs, at)
	var img: Image = root.get_texture().get_image()
	_on_screen(img, at)
	if shots != "":
		img.save_png(shots.path_join("pits130_screen.png"))
		_crop(img, at, Rect2i(0, 0, 3, 3), "pits130_lone")
		_crop(img, at, Rect2i(4, 0, 5, 5), "pits130_3x3")
		_crop(img, at, Rect2i(0, 4, 10, 6), "pits130_blob")
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The top-left of SHAPES' box near the player: every tile grass or meadow that may be dug, the
## player's spot clear; null if none within reach.
func _open_ground(w, defs):
	var pc = w.pc_entity()
	var h := SHAPES.size()
	var wd := String(SHAPES[0]).length()
	for r in range(0, 120):   # (a wooded start may have none for a long way: the player is set down there)
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var o: Vector2i = pc.pos + Vector2i(dx, dy) - Vector2i(wd / 2, h / 2)
				var ok := true
				for y in h:
					for x in wd:
						var p := o + Vector2i(x, y)
						if not w.map.in_bounds(p) or not w.map.terrain_at(p) in ["grass", "meadow"] or Spoil.refusal(w, defs, p) != "" \
								or w.paths.has(p.y * w.map.width + p.x):
							ok = false
							break
					if not ok:
						break
				if ok:
					return o
	return null


## What the chunks paint over the box is the plan made afresh, piece by piece.
func _painted(w, defs, at: Vector2i) -> void:
	var fresh := TileArt.plan_coords(defs, w.map)
	var pl: Dictionary = m.map_view._paint_plan
	var extra: Array = pl.tile_set.get_meta("extra", [])
	var nt: int = defs.ids("terrain").size()
	var wrong := []
	var banked := 0
	var seen := 0
	for y in range(-1, SHAPES.size() + 1):
		for x in range(-1, String(SHAPES[0]).length() + 1):
			var p := at + Vector2i(x, y)
			var lay = m.map_view._chunks.get(Vector2i(p.x / m.map_view.CHUNK, p.y / m.map_view.CHUNK))
			if lay == null:
				continue
			var ac: Vector2i = lay.get_cell_atlas_coords(p)
			var got := _look_of(ac.x | (ac.y << 16), extra, nt)
			var want := _look_of(fresh.coords[p.y * w.map.width + p.x], fresh.extra, nt)
			seen += 1
			if got != want:
				wrong.append("%s painted %s, should be %s" % [p - at, got, want])
			if w.map.terrain_at(p) == "spoil" and int(want[2]) != 0:
				banked += 1
	check("the map paints each pit tile with the piece its neighbours pick", wrong.is_empty() and seen > 80, "%d tiles seen; %s" % [seen, wrong.slice(0, 4)])
	check("...the pits' edges from the banked pieces", banked >= 20, "%d banked" % banked)


func _look_of(c: int, extra: Array, nt: int) -> Array:
	var row := c >> 16
	var col := c & 0xffff
	if row < nt:
		return [row, col, 0]
	var k := (row - nt) * TileArt.VARIANTS + col
	return extra[k] if k < extra.size() else [-1, k, -1]


func _screen(at: Vector2i, p: Vector2) -> Vector2:
	return m.map_view.get_global_transform_with_canvas() * ((Vector2(at) + p) * TileArt.TILE)


func _px(img: Image, at: Vector2i, p: Vector2) -> Color:
	var s := _screen(at, p)
	var q := Vector2i(clampi(int(s.x), 0, img.get_width() - 1), clampi(int(s.y), 0, img.get_height() - 1))
	return img.get_pixel(q.x, q.y)


func _on_screen(img: Image, at: Vector2i) -> void:
	var floor_3x3 := _px(img, at, Vector2(6.5, 2.5))
	var floor_blob := _px(img, at, Vector2(3.5, 6.5))
	var lone_mid := _px(img, at, Vector2(1.5, 1.6))
	var lone_corner := _px(img, at, Vector2(1.06, 1.06))
	var grass := _px(img, at, Vector2(2.5, 2.5))
	print("   the 3x3's middle %s, the blob's %s, the lone tile's middle %s and corner %s, the grass %s" % [
			floor_3x3.to_html(false), floor_blob.to_html(false), lone_mid.to_html(false), lone_corner.to_html(false), grass.to_html(false)])
	# (look A, the designer 2026-12-26: grey rubble floors under dark scarred edges, not the earlier
	# dark earth: a floor is grey, its colour washed out, where grass is green)
	check("the middle of the 3x3 is the pit's grey rubble floor", floor_3x3.s < 0.2, floor_3x3.to_html(false))
	check("the blob's thick part is floor too", floor_blob.s < 0.2, floor_blob.to_html(false))
	check("the lone tile is a hole in the middle", lone_mid.s < 0.2, lone_mid.to_html(false))
	check("...and its corner is still grass", lone_corner.g > lone_corner.r and lone_corner.g > lone_corner.b and lone_corner.s > 0.3, lone_corner.to_html(false))
	# (a spread of points: the world is a new one each run, and one point may fall on a yellow flower)
	var green := 0
	for y in 5:
		for x in 5:
			var g := _px(img, at, Vector2(2.3 + 0.1 * x, 2.3 + 0.1 * y))
			green += 1 if g.g > g.r and g.g > g.b else 0
	check("the grass beside the pits is grass", green >= 15, "%d of 25 points green; the middle %s" % [green, grass.to_html(false)])


func _crop(img: Image, at: Vector2i, tiles: Rect2i, name: String) -> void:
	var a := _screen(at, Vector2(tiles.position))
	var b := _screen(at, Vector2(tiles.end))
	var r := Rect2i(Vector2i(a), Vector2i(b - a)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if r.has_area():
		var c := img.get_region(r)
		c.resize(r.size.x * 2, r.size.y * 2, Image.INTERPOLATE_NEAREST)
		c.save_png(shots.path_join(name + ".png"))


func _close_cards() -> void:
	for b in m.find_children("*", "Button", true, false):   # the season's card, put away for the picture
		if b.is_visible_in_tree() and b.text in ["Carry on", "Close"]:
			b.pressed.emit()
	if m.sheet != null and m.sheet.visible:
		m.sheet.close()
