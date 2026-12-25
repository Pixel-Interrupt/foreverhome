extends SceneTree
## 0.87: the d-pad's look, the designer's pick of six mock-ups ("A: Carved oak round"): an end-grain
## oak slab with growth rings and a bark rim, the four arrows carved in as grooves with a lit lip, four
## iron studs on the diagonals, and the folded parchment map on a raised boss in the middle. Drawn per
## pixel at 1x, 150 x 150 (view/dpad.gd SIZE), on pixel centres; the pad's centre is the corner between
## pixels 74 and 75, so a quarter turn maps the picture onto its own pixels.
##   art/pad/FH_pad_oak.png       the pad, idle
##   art/pad/FH_pad_oak_lit.png   what holding the right arm adds: its groove in ember (Palette HEARTH,
##                                lit HEARTH_HI, shaded HEARTH_LO), and a faint warm tint (HEARTH at
##                                TINT) over that quarter of the wood. view/dpad.gd turns it a quarter
##                                at a time for the arm held, over the idle pad
##   godot --headless --path game --script res://tools/make_dpad.gd [-- --preview /abs/dir]
## then `godot --headless --path game --import`, and commit the PNGs with their .import files.
## --preview also writes the pad idle and held each way at 3x on grass and at night.

const S := 150
const TINT := 0.22

# palette.gd, and a shade either side of a hue for the bevels
const PANEL := Color("f7ecd0")
const PANEL_HI := Color("e3d0a4")
const PAD := Color("7a4a26")
const PAD_ARM := Color("b07840")
const MUTED := Color("7d6548")
const HEARTH := Color("c2541a")
const HEARTH_HI := Color("f08a3a")
const HEARTH_LO := Color("8f3a10")
const DANGER := Color("b0222e")
const OUTLINE := Color("2a1a10")
const WOOD_DK := Color("5a3418")
const WOOD_LT := Color("d9a066")
const RING := Color("a06a36")       # the darker growth rings
const FLECK := Color("c48a4c")      # pale flecks in the grain
const BARK_LIT := Color("94603a")   # where the light catches the bark and the boss
const IRON := Color("6b6f78")
const IRON_HI := Color("c9ccd2")
const IRON_LO := Color("3a3d44")

const DIRS := {"R": Vector2(1, 0), "D": Vector2(0, 1), "L": Vector2(-1, 0), "U": Vector2(0, -1)}

var img: Image
var noise := PackedFloat32Array()


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()   # (a tool, not the world: a fixed seed, the same pad every run)
	rng.seed = 7
	noise.resize(S * S)
	for i in S * S:
		noise[i] = rng.randf()
	var idle := pad("")
	var held := pad("R")
	var lit := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var groove := _tri("R", 38, 62, 13)
	for y in S:
		for x in S:
			var a := idle.get_pixel(x, y)
			var b := held.get_pixel(x, y)
			if a.is_equal_approx(b):
				continue
			# the groove as it is held; the rest of the difference is the tint, laid over as a glaze
			lit.set_pixel(x, y, b if groove[y * S + x] else Color(HEARTH, TINT))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art/pad"))
	idle.save_png(ProjectSettings.globalize_path("res://art/pad/FH_pad_oak.png"))
	lit.save_png(ProjectSettings.globalize_path("res://art/pad/FH_pad_oak_lit.png"))
	var args := OS.get_cmdline_user_args()
	var i := args.find("--preview")
	if i >= 0 and i + 1 < args.size():
		_preview(idle, lit, args[i + 1])
	quit(0)


## The pad, idle ("") or with one arm held ("R", "D", "L", "U").
func pad(held: String) -> Image:
	img = Image.create(S, S, false, Image.FORMAT_RGBA8)
	var disc := _mask(func(x, y, r, ang): return r < 73.0)
	var bark := _mask(func(x, y, r, ang): return r < 73.0 and r >= 66.0)
	var face := _and(disc, _not(bark))
	# end-grain growth rings, wobbled a little by angle; pale flecks; the pith
	var band := _mask(func(x, y, r, ang): return posmod(int(floor((r + 1.2 * sin(ang * 3.0 + 1.0) + 0.8 * sin(ang * 7.0)) / 5.5)), 2) == 0)
	_paint(face, PAD_ARM)
	_paint(_and(face, band), RING)
	_paint(_and(face, _mask(func(x, y, r, ang): return noise[y * S + x] < 0.06)), FLECK)
	_paint(_and(face, _mask(func(x, y, r, ang): return r < 4.0)), RING)
	# the bark: dark, cracked, lit along the top
	_paint(bark, PAD)
	_paint(_and(bark, _mask(func(x, y, r, ang): return posmod(int(floor(ang * 40.0 / PI + (1.0 if fmod(r, 3.0) == 0.0 else 0.0))), 5) == 0)), WOOD_DK)
	_paint(_and(bark, _mask(func(x, y, r, ang): return r < 67.0)), WOOD_DK)
	_paint(_and(bark, _mask(func(x, y, r, ang): return r >= 72.0 and ang > 0.6 and ang < 2.6)), BARK_LIT)
	if held != "":
		_tint(_and(face, _sector(held)), HEARTH, TINT)
	# the arrows carved in: a groove with a shadowed top edge and a lit lip below
	for d: String in DIRS:
		var g := _tri(d, 38, 62, 13)
		var on := held == d
		_paint(g, HEARTH if on else WOOD_DK)
		_paint(_or(_top_edge(g), _left_edge(g)), HEARTH_LO if on else OUTLINE)
		if on:
			_paint(_tri(d, 43, 57, 6), HEARTH_HI)
		_paint(_and(_and(_ring_out(g), _or(_shift(g, 1, 0), _shift(g, 0, 1))), face), WOOD_LT)
	# iron studs on the diagonals
	for k in 4:
		var a := PI / 4.0 + k * PI / 2.0
		var sx := 54.0 * cos(a)
		var sy := -54.0 * sin(a)
		var st := _mask(func(x, y, r, ang): return Vector2(_cx(x) - sx, _cx(y) - sy).length() < 4.2)
		_paint(_ring_out(st), OUTLINE)
		_paint(st, IRON)
		_paint(_and(st, _mask(func(x, y, r, ang): return _cx(x) - sx < -0.5 and _cx(y) - sy < -0.5 and Vector2(_cx(x) - sx, _cx(y) - sy).length() < 3.0)), IRON_HI)
		_paint(_and(st, _mask(func(x, y, r, ang): return _cx(x) - sx > 1.0 and _cx(y) - sy > 1.0)), IRON_LO)
	# the raised boss, and the map on it (tap for the map)
	var boss := _mask(func(x, y, r, ang): return r < 15.0)
	_paint(_ring_out(boss), OUTLINE)
	_paint(boss, PAD)
	_paint(_or(_top_edge(boss), _left_edge(boss)), BARK_LIT)
	_put_map()
	_paint(_ring_out(_opaque()), OUTLINE)
	return img


## The folded parchment map, 22 x 18: three panels with zig-zag folds, the middle one in shade, a
## dotted way across and a red mark where you're going.
func _put_map() -> void:
	var w := 22
	var h := 18
	var m := PackedByteArray()
	m.resize(w * h)   # 0 none, 1 panel, 2 panel in shade, 3 edge
	var tops := []
	for x in w:
		var t: float
		if x <= 7:
			t = 3.0 - 3.0 * x / 7.0
		elif x <= 14:
			t = 3.0 * (x - 7) / 7.0
		else:
			t = 3.0 - 3.0 * (x - 14) / 7.0
		var ti := roundi(t)
		tops.append(ti)
		for y in range(ti, ti + 15):
			m[y * w + x] = 2 if x > 7 and x < 14 else 1
	for x in w:
		m[int(tops[x]) * w + x] = 3
		m[(int(tops[x]) + 14) * w + x] = 3
	for x in [0, w - 1, 7, 14]:
		for y in h:
			if m[y * w + x] > 0:
				m[y * w + x] = 3
	var cols := {1: PANEL, 2: PANEL_HI, 3: OUTLINE}
	var y0 := S / 2 - h / 2
	var x0 := S / 2 - w / 2
	for y in h:
		for x in w:
			if m[y * w + x] > 0:
				img.set_pixel(x0 + x, y0 + y, cols[m[y * w + x]])
	for p in [Vector2i(3, 12), Vector2i(5, 10), Vector2i(8, 10), Vector2i(10, 9), Vector2i(12, 8), Vector2i(15, 7)]:
		img.set_pixel(x0 + p.x, y0 + p.y, MUTED)
	for p in [Vector2i(17, 4), Vector2i(18, 5), Vector2i(19, 6), Vector2i(19, 4), Vector2i(17, 6)]:
		img.set_pixel(x0 + p.x, y0 + p.y, DANGER)


# --- masks: a byte a pixel, row by row ------------------------------------------------------------

static func _cx(i: int) -> float:   # a pixel's centre from the pad's centre
	return i + 0.5 - S / 2.0


## Every pixel where `f(x, y, r, ang)` holds: r from the centre, ang counter-clockwise from the right.
func _mask(f: Callable) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(S * S)
	for y in S:
		for x in S:
			var px := _cx(x)
			var py := _cx(y)
			if f.call(x, y, sqrt(px * px + py * py), atan2(-py, px)):
				out[y * S + x] = 1
	return out


## Along the arm `d` (u) and across it (v).
func _uv(d: String, x: int, y: int) -> Vector2:
	var dv: Vector2 = DIRS[d]
	var px := _cx(x)
	var py := _cx(y)
	return Vector2(px * dv.x + py * dv.y, -px * dv.y + py * dv.x)


func _sector(d: String) -> PackedByteArray:   # the arm's quarter
	return _mask(func(x, y, r, ang):
		var w := _uv(d, x, y)
		return w.x > 0.0 and absf(w.y) <= w.x)


func _tri(d: String, r0: float, r1: float, hw: float) -> PackedByteArray:   # an arrow pointing out along the arm
	return _mask(func(x, y, r, ang):
		var w := _uv(d, x, y)
		return w.x >= r0 and w.x <= r1 and absf(w.y) <= hw * (r1 - w.x) / (r1 - r0))


static func _and(a: PackedByteArray, b: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(S * S)
	for i in S * S:
		out[i] = 1 if a[i] and b[i] else 0
	return out


static func _or(a: PackedByteArray, b: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(S * S)
	for i in S * S:
		out[i] = 1 if a[i] or b[i] else 0
	return out


static func _not(a: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(S * S)
	for i in S * S:
		out[i] = 0 if a[i] else 1
	return out


## m moved down `dy` and right `dx` (what lies above / left of each pixel, for 1).
static func _shift(m: PackedByteArray, dy: int, dx: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(S * S)
	for y in S:
		for x in S:
			var sy := y - dy
			var sx := x - dx
			if sy >= 0 and sx >= 0 and sy < S and sx < S:
				out[y * S + x] = m[sy * S + sx]
	return out


## The pixel's width just outside m (its four neighbours).
static func _ring_out(m: PackedByteArray) -> PackedByteArray:
	var grown := _or(_or(m, _shift(m, 1, 0)), _or(_shift(m, -1, 0), _or(_shift(m, 0, 1), _shift(m, 0, -1))))
	return _and(grown, _not(m))


static func _top_edge(m: PackedByteArray) -> PackedByteArray:   # (the light comes from the top left)
	return _and(m, _not(_shift(m, 1, 0)))


static func _left_edge(m: PackedByteArray) -> PackedByteArray:
	return _and(m, _not(_shift(m, 0, 1)))


func _opaque() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(S * S)
	for y in S:
		for x in S:
			out[y * S + x] = 1 if img.get_pixel(x, y).a > 0.0 else 0
	return out


func _paint(m: PackedByteArray, c: Color) -> void:
	for y in S:
		for x in S:
			if m[y * S + x]:
				img.set_pixel(x, y, c)


func _tint(m: PackedByteArray, c: Color, k: float) -> void:   # blended into what is there, its alpha kept
	for y in S:
		for x in S:
			if m[y * S + x]:
				var was := img.get_pixel(x, y)
				var to := was.lerp(c, k)
				to.a = was.a
				img.set_pixel(x, y, to)


# --- the preview ------------------------------------------------------------------------------------

## The pad idle and held each way, as dpad.gd lays them, on grass and at night, at 3x.
func _preview(idle: Image, lit: Image, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var pad_n := 5
	var gap := 10
	var sheet := Image.create(pad_n * (S + gap) + gap, 2 * (S + gap) + gap, false, Image.FORMAT_RGBA8)
	for row in 2:
		var bg := Color("86c13a") if row == 0 else Color("1b2e1a")
		sheet.fill_rect(Rect2i(0, row * (S + gap), sheet.get_width(), S + 2 * gap), bg)
		for k in pad_n:
			var at := Vector2i(gap + k * (S + gap), gap + row * (S + gap))
			sheet.blend_rect(idle, Rect2i(0, 0, S, S), at)
			if k > 0:
				var turned: Image = lit.duplicate()
				for q in k - 1:   # R, then D, L, U: a quarter turn clockwise each
					turned.rotate_90(CLOCKWISE)
				sheet.blend_rect(turned, Rect2i(0, 0, S, S), at)
	sheet.resize(sheet.get_width() * 3, sheet.get_height() * 3, Image.INTERPOLATE_NEAREST)
	sheet.save_png(dir.path_join("dpad_oak.png"))
