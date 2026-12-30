extends SceneTree
## 0.65: the pictures the sheets' rows show beside a figure (a stat, a need) and every spell's
## own picture (playtest: "let's find better icons for the spells. Those are thin and hard to
## see, and all look very similar"). Original pixel art in make_item_icons.gd's style: 34 x 34,
## filled shapes, lit and dark shading, a dark outline round everything drawn.
##   art/stats/FH_stat_<id>.png    a stat or a need (STATS); view/pictures.gd `Pictures.stat(id)`
##   art/spells/FH_spell_<id>.png  a spell (SPELL_ICONS); `Pictures.of(defs, "spell:<id>")`
## Auras wear a ring round their sign, enchantments a small rune stone in the corner.
##   godot --headless --path game --script res://tools/make_ui_icons.gd [-- --sheet /abs/dir]
## then `godot --headless --path game --import`, and commit the PNGs with their .import files.
## --sheet also writes contact sheets (each picture at 1x and 3x on parchment) to that folder.
## tools/check_spell_icons065.gd (tests/test_spell_icons065.py) holds them to being unlike.

const S := 34
const LINE := Color("2b1d14")

## Every stat and need picture, in the contact sheet's order.
const STATS := ["melee", "ranged", "damage", "two_handed", "armour", "warmth", "time", "range", "block", "tool", "light", "reach",
		"food", "water", "rest", "need_warmth", "belonging", "comfort", "safety", "esteem", "purpose", "mood", "hp",
		"people", "mice",   # 0.66.1: the stores' sheet (how many live here, the mice)
		"hurt", "heal",   # 0.67.1: the Arena's card (damage taken, healing given)
		"load",   # 0.69.1: the Trade sheet's loads (a sack: kg carried after the table)
		"intent_aggressive", "intent_defensive", "intent_protect", "intent_subdue", "intent_flee",   # 0.68: the Arena setup's stances
		# 0.82: the main screen's buttons and the menu's (an icon with its word under it)
		"do", "talk", "realm", "pack", "skills", "story", "news", "history", "almanac", "grave", "band",
		"export", "import", "newcomer", "help", "changelog", "music", "effects",
		# 0.83.3 (the designer: "Shrines - make it obvious who the shrine is to... the god name and
		# icon"): each god's sign on a disc of its own colour (`Pictures.stat("god_<id>")`)
		"god_sower", "god_green", "god_shield", "god_quiet", "god_anvil", "god_mender",
		# 0.87: the pace a handcart's load costs (the Pack's chip: [cart] load%, [pace] -n%), and the
		# Stance button's picture (the designer's pick, "Knight in the hawk")
		"pace", "stance",
		# 0.91: the menu's Settings (sound, the name drawn green, the performance log)
		"settings",
		# 1.3 (do_tab_icons): the tab bar's pictures no existing one fitted: the Pack's Store tab (a
		# barrel, hooped) and the Stance sheet's Formations tab (three shields in a wedge)
		"store", "formation",
		# 1.5 (permanent_band_icon; the designer: "like one person leaving many"): the Band sheet's Make it permanent
		"leave_home"]
## Every spell picture: the spells in the data, then those 0.64 is likely to add (ids not final).
const SPELL_ICONS := ["firebolt", "frost_shard", "stone_fist", "thunderbolt", "hearthglow", "mend", "knit", "keep", "glimmer",
		"ward", "quicken", "calm", "far_sight", "tend_land", "dark_art", "raise_thrall",
		"unweave", "dispel", "lay_to_rest", "bulwark", "steadfast", "dread", "flame_edge", "warding", "warmth_weave", "tireless",
		"witchfyre"]   # 0.90

const WOOD := Color("8a5a2e")
const WOOD_LIT := Color("b07a40")
const WOOD_DARK := Color("5e3b1f")
const STEEL := Color("c4ccd4")
const STEEL_LIT := Color("f2f6f8")
const STEEL_DARK := Color("6a7480")
const IRON := Color("7f8a96")
const IRON_LIT := Color("c3ccd6")
const IRON_DARK := Color("4f5862")
const BRASS := Color("d0a83a")
const BRASS_LIT := Color("f4d878")
const BRASS_DARK := Color("8a661c")
const RED := Color("d0342a")
const RED_LIT := Color("ff7a5c")
const RED_DARK := Color("801812")
const ORANGE := Color("f08a24")
const YELLOW := Color("ffd84a")
const SKIN := Color("e8b888")
const SKIN_LIT := Color("f8d8b0")
const SKIN_DARK := Color("b07a50")
const BONE := Color("eee4c8")
const BONE_DARK := Color("b4a47e")
const STONE := Color("8b877c")
const STONE_LIT := Color("b3ae9f")
const STONE_DARK := Color("5a564e")
const EARTH := Color("7a5230")
const EARTH_DARK := Color("4e321c")
const WAX := Color("f2ead0")
const WAX_DARK := Color("cbb98c")
const LASHING := Color("c9a86a")
const RUNE_STONE := Color("2c3a70")
const RUNE_GLOW := Color("8fe8ff")
const FLAME := [Color("c02a14"), Color("f08a24"), Color("ffe070")]

var img: Image


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art/stats"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art/spells"))
	for id: String in STATS:
		_make("res://art/stats/FH_stat_%s.png" % id, Callable(self, "_stat_" + id))
	for id: String in SPELL_ICONS:
		_make("res://art/spells/FH_spell_%s.png" % id, Callable(self, "_spell_" + id))
	var i := args.find("--sheet")
	if i >= 0 and i + 1 < args.size():
		var dir := args[i + 1]
		DirAccess.make_dir_recursive_absolute(dir)
		_sheet(STATS.map(func(id): return "res://art/stats/FH_stat_%s.png" % id), dir.path_join("after_stat_icons.png"))
		_sheet(SPELL_ICONS.map(func(id): return "res://art/spells/FH_spell_%s.png" % id), dir.path_join("after_spell_icons.png"))
	quit(0)


func _make(path: String, draw: Callable) -> void:
	img = Image.create(S, S, false, Image.FORMAT_RGBA8)
	draw.call()
	_outline()
	img.save_png(ProjectSettings.globalize_path(path))


## A contact sheet: each picture at 1x and 3x on the parchment, four to a row.
static func _sheet(paths: Array, out: String) -> void:
	var cw := 34 + 6 + 102 + 14
	var ch := 102 + 14
	var cols := 4
	var rows := int(ceil(paths.size() / float(cols)))
	var sheet := Image.create(cw * cols + 8, ch * rows + 8, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("f7ecd0"))
	for k in paths.size():
		var im := Image.load_from_file(ProjectSettings.globalize_path(paths[k]))
		im.convert(Image.FORMAT_RGBA8)
		var x := 8 + (k % cols) * cw
		var y := 8 + (k / cols) * ch
		sheet.blend_rect(im, Rect2i(0, 0, 34, 34), Vector2i(x, y + 34))
		var big: Image = im.duplicate()
		big.resize(102, 102, Image.INTERPOLATE_NEAREST)
		sheet.blend_rect(big, Rect2i(0, 0, 102, 102), Vector2i(x + 40, y))
	sheet.save_png(out)


# --- drawing (make_item_icons.gd's helpers, and a few more) ------------------------------------

func _px(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < S and y < S:
		img.set_pixel(x, y, c)


func _ell(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
		for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				_px(x, y, c)


func _poly(points: Array, c: Color) -> void:   # a filled polygon, by pixel centres
	var pts := PackedVector2Array(points)
	for y in S:
		for x in S:
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
				_px(x, y, c)


func _pp(xy: Array, c: Color) -> void:   # _poly from a flat list x0, y0, x1, y1, ...
	var pts := []
	for k in range(0, xy.size(), 2):
		pts.append(Vector2(xy[k], xy[k + 1]))
	_poly(pts, c)


func _ring(cx: float, cy: float, r: float, w: float, c: Color) -> void:
	for y in S:
		for x in S:
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
			if d <= r and d > r - w:
				_px(x, y, c)


## A ring's part between two angles (degrees, clockwise from east, y down).
func _arc(cx: float, cy: float, r: float, w: float, a0: float, a1: float, c: Color) -> void:
	for y in S:
		for x in S:
			var v := Vector2(x + 0.5 - cx, y + 0.5 - cy)
			var d := v.length()
			if d > r or d <= r - w:
				continue
			var a := fposmod(rad_to_deg(v.angle()) - a0, 360.0)
			if a <= fposmod(a1 - a0, 360.0):
				_px(x, y, c)


func _box(x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_px(xx, yy, c)


func _line(x0: float, y0: float, x1: float, y1: float, c: Color, w := 1) -> void:
	var n := int(maxf(absf(x1 - x0), absf(y1 - y0))) + 1
	for i in n + 1:
		var t := float(i) / float(n)
		var x := int(round(lerpf(x0, x1, t)))
		var y := int(round(lerpf(y0, y1, t)))
		for dy in w:
			for dx in w:
				_px(x + dx - w / 2, y + dy - w / 2, c)


## Every pixel within r of the segment (ax, ay)-(bx, by): a rod with round ends.
func _cap(ax: float, ay: float, bx: float, by: float, r: float, c: Color) -> void:
	var a := Vector2(ax, ay)
	var b := Vector2(bx, by)
	for y in range(int(minf(ay, by) - r) - 1, int(maxf(ay, by) + r) + 2):
		for x in range(int(minf(ax, bx) - r) - 1, int(maxf(ax, bx) + r) + 2):
			var p := Vector2(x + 0.5, y + 0.5)
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) <= r:
				_px(x, y, c)


func _star(cx: float, cy: float, n: int, r_out: float, r_in: float, rot: float, c: Color) -> void:
	var pts := []
	for k in n * 2:
		var a := deg_to_rad(rot) + k * PI / n
		var r := r_out if k % 2 == 0 else r_in
		pts.append(Vector2(cx + cos(a) * r, cy + sin(a) * r))
	_poly(pts, c)


func _heart(cx: float, cy: float, s: float, c: Color) -> void:   # s: half its width
	_ell(cx - s * 0.48, cy - s * 0.3, s * 0.54, s * 0.54, c)
	_ell(cx + s * 0.48, cy - s * 0.3, s * 0.54, s * 0.54, c)
	_pp([cx - s * 0.98, cy - s * 0.12, cx + s * 0.98, cy - s * 0.12, cx, cy + s * 1.05], c)


## A flame standing on (cx, by), w wide and h high: red outside, orange, a yellow heart.
func _flame(cx: float, by: float, w: float, h: float, cols: Array = FLAME) -> void:
	for k in 3:
		var f: float = [1.0, 0.68, 0.38][k]
		var ww := w * f
		var hh := h * f
		var b := by - h * 0.04 * k
		_ell(cx, b - hh * 0.3, ww * 0.5, hh * 0.3, cols[k])
		_pp([cx - ww * 0.5, b - hh * 0.32, cx - ww * 0.34, b - hh * 0.7, cx - ww * 0.1, b - hh * 0.56, cx + ww * 0.04, b - hh,
				cx + ww * 0.32, b - hh * 0.64, cx + ww * 0.5, b - hh * 0.32], cols[k])


## A leaf from its base to its tip, w at its widest.
func _leaf(bx: float, by: float, tx: float, ty: float, w: float, c: Color, vein: Color) -> void:
	var base := Vector2(bx, by)
	var tip := Vector2(tx, ty)
	var d := tip - base
	var n := Vector2(-d.y, d.x).normalized()
	_poly([base, base + d * 0.3 + n * w, base + d * 0.65 + n * w * 0.8, tip, base + d * 0.65 - n * w * 0.8, base + d * 0.3 - n * w], c)
	_line(bx, by, lerpf(bx, tx, 0.85), lerpf(by, ty, 0.85), vein)


## Recolour what is drawn in one colour by a rule.
func _pattern(from: Color, to: Color, rule: Callable) -> void:
	for y in S:
		for x in S:
			if img.get_pixel(x, y).is_equal_approx(from) and rule.call(x, y):
				img.set_pixel(x, y, to)


## A dark line round everything drawn, as the pack's icons have.
func _outline() -> void:
	var src := img.duplicate()
	for y in S:
		for x in S:
			if src.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p: Vector2i = Vector2i(x, y) + d
				if p.x >= 0 and p.y >= 0 and p.x < S and p.y < S and src.get_pixel(p.x, p.y).a > 0.0:
					img.set_pixel(x, y, LINE)
					break


func _fist(cx: float, cy: float) -> void:   # a fist side on round a haft: four fingers, the thumb over them
	_ell(cx, cy, 8.5, 4.8, SKIN_DARK)
	_ell(cx - 0.3, cy - 0.4, 7.6, 4.0, SKIN)
	for k in 3:
		_box(int(cx - 3.5 + k * 3.5), int(cy - 3), 1, 4, SKIN_DARK)
	for k in 4:
		_px(int(cx - 5.5 + k * 3.5), int(cy - 3), SKIN_LIT)
	_box(int(cx - 7), int(cy + 1), 7, 2, SKIN_LIT)


# --- the stats ---------------------------------------------------------------------------------

## 0.83.3: a god's disc: its colour, a darker rim and a lit upper edge, the sign drawn over it.
func _god_disc(c: Color) -> void:
	_ell(17, 17, 16, 16, c.darkened(0.45))
	_ell(17, 17, 14.2, 14.2, c)
	_arc(17, 17, 13, 2, 200, 300, c.lightened(0.3))


func _stat_god_sower() -> void:   # the Sower (hearth and harvest): a sheaf of grain
	_god_disc(Color("6e8a2c"))
	var stalk := Color("e8c25a")
	for k in [-5, -2.5, 0, 2.5, 5]:
		_line(17 + k * 0.4, 28, 17 + k, 12, Color("b08a2a"), 2)
	for k in [-5, 0, 5]:
		_ell(17 + k, 10, 2.2, 4.4, stalk)
		_ell(17 + k * 0.6, 7.5 + absf(k) * 0.3, 1.2, 2, Color("fff0a0"))
	_box(12, 20, 11, 3, Color("8a5a2e"))   # the band round it


func _stat_god_green() -> void:   # the Green (the wild): an oak leaf
	_god_disc(Color("2e6a3a"))
	_leaf(11, 27, 25, 7, 7.0, Color("8ed05a"), Color("3e7a2a"))
	_ell(13, 14, 2.4, 2.4, Color("8ed05a"))
	_ell(21, 22, 2.4, 2.4, Color("8ed05a"))


func _stat_god_shield() -> void:   # the Shield (war): a round shield, its boss, a spear behind
	_god_disc(Color("8a2a24"))
	_line(7, 27, 27, 7, Color("c4ccd4"), 2)
	_ell(17, 17, 9.5, 9.5, Color("8a5a2e"))
	_ell(17, 17, 8, 8, Color("b07a40"))
	_ring(17, 17, 8.2, 1.4, Color("c4ccd4"))
	_ell(17, 17, 2.8, 2.8, Color("f2f6f8"))


func _stat_god_quiet() -> void:   # the Quiet (the dead and the land): the moon over a barrow
	_god_disc(Color("3a3a6e"))
	for y in S:
		for x in S:
			var p := Vector2(x + 0.5, y + 0.5)
			if p.distance_to(Vector2(15, 13)) <= 7.5 and p.distance_to(Vector2(19, 10)) > 6.5:
				_px(x, y, Color("eeeedc"))
	_ell(17, 28, 10, 5, Color("5a6a4a"))
	_box(16, 20, 2, 6, Color("b3ae9f"))
	_box(14, 21, 6, 2, Color("b3ae9f"))
	_px(25, 9, Color("fff8c0"))
	_px(9, 20, Color("fff8c0"))


func _stat_god_anvil() -> void:   # the Anvil (the forge and oaths): an anvil and a spark
	_god_disc(Color("5a5a62"))
	_pp([7, 13, 27, 13, 24, 17, 10, 17], Color("2c2c32"))
	_pp([5, 13, 9, 13, 9, 15], Color("2c2c32"))
	_box(14, 17, 6, 5, Color("2c2c32"))
	_box(10, 22, 14, 3, Color("2c2c32"))
	_box(8, 13, 18, 1, Color("8a8a96"))
	_star(20, 8, 4, 4.5, 1.4, 0, Color("ffb040"))
	_px(20, 8, Color("fff0a0"))


func _stat_god_mender() -> void:   # the Mender (healing): a pale hand, a green sprig in it
	_god_disc(Color("4a8a8a"))
	_heart(17, 17, 11, Color("f4f8e8"))
	_leaf(17, 24, 17, 9, 4.0, Color("4aa83a"), Color("2a6a22"))
	_leaf(17, 19, 23, 13, 2.6, Color("6ac84a"), Color("2a6a22"))

func _stat_melee() -> void:   # a sword
	_cap(12, 22, 26, 8, 2.4, STEEL_DARK)
	_pp([24.3, 6.3, 31.5, 2.5, 27.7, 9.7], STEEL_DARK)
	_cap(12, 22, 26, 8, 1.5, STEEL)
	_pp([25, 7.2, 30, 4, 26.8, 9], STEEL)
	_line(13, 20, 27, 6, STEEL_LIT)
	_cap(11, 23, 6, 28, 1.5, WOOD)
	_line(10, 23, 6, 27, WOOD_LIT)
	_cap(7.5, 17.5, 16.5, 26.5, 1.7, BRASS)
	_line(8, 17, 16, 25, BRASS_LIT)
	_ell(4.5, 29.5, 2.6, 2.6, BRASS)
	_px(4, 28, BRASS_LIT)


func _stat_ranged() -> void:   # a bow, an arrow on its string
	_arc(8, 17, 15.5, 3.2, -64, 64, WOOD)
	_arc(8, 17, 14.2, 1.0, -58, 58, WOOD_LIT)
	_line(15, 4, 15, 30, Color("efe6cc"))
	_cap(5, 17, 26, 17, 1.0, LASHING)
	_pp([24, 12.5, 33, 17, 24, 21.5], STEEL_DARK)
	_pp([25, 14, 31, 17, 25, 18], STEEL)
	_pp([2, 12, 8, 16, 8, 18, 2, 22, 5, 17], RED)
	_line(3, 13, 7, 16, RED_LIT)


func _stat_damage() -> void:   # a burst: how hard it hits
	_star(17, 17, 8, 16.5, 7.5, 22.5, RED_DARK)
	_star(17, 17, 8, 13, 6, 22.5, RED)
	_star(17, 17, 8, 8.5, 4, 22.5, ORANGE)
	_ell(17, 17, 3, 3, YELLOW)


func _stat_two_handed() -> void:   # two hands, open, side by side
	for side in [-1, 1]:
		var cx: float = 17.0 + side * 8.5
		_box(int(cx - 5), 28, 11, 6, Color("3f6fb5"))
		_box(int(cx - 5), 28, 11, 1, Color("6a96d8"))
		_ell(cx, 22, 6.2, 6.5, SKIN)
		for k in 4:
			var fx: float = cx - 4.5 + k * 3.0
			var top: float = [11.0, 8.0, 8.0, 11.0][k if side < 0 else 3 - k]
			_cap(fx, top, fx, 19, 1.05, SKIN)
		_cap(cx - side * 5.5, 23, cx - side * 8, 17, 1.2, SKIN)
		_pattern(SKIN, SKIN_DARK, func(x, y): return y >= 24 and (x - cx) * side > 2.0)
		_px(int(cx - 2), 19, SKIN_LIT)
		_px(int(cx - 2), 20, SKIN_LIT)


func _stat_armour() -> void:   # a shield
	_pp([5, 3, 29, 3, 29, 15, 27, 22, 23, 27, 17, 32, 11, 27, 7, 22, 5, 15], IRON_DARK)
	_pp([7.5, 5.5, 26.5, 5.5, 26.5, 15, 24.6, 21, 21.2, 25.2, 17, 29, 12.8, 25.2, 9.4, 21, 7.5, 15], Color("3f6fb5"))
	_pattern(Color("3f6fb5"), Color("6a96d8"), func(x, y): return x < 17)
	_pp([8, 12, 17, 19, 26, 12, 26, 16.5, 17, 23.5, 8, 16.5], BRASS)
	_line(9, 13, 17, 20, BRASS_LIT)
	_line(6, 4, 28, 4, IRON_LIT)


func _stat_warmth() -> void:   # a thermometer, warm, the heat coming off it
	_cap(11, 5, 11, 21, 3.4, Color("9a9080"))
	_cap(11, 5, 11, 21, 2.3, Color("f4f0e6"))
	_cap(11, 11, 11, 22, 1.3, RED)
	_ell(11, 25, 5.8, 5.8, Color("9a9080"))
	_ell(11, 25, 4.6, 4.6, RED)
	_ell(9.8, 23.6, 1.5, 1.5, RED_LIT)
	for y in [7, 10, 13, 16]:
		_px(12, y, Color("9a9080"))
	for x0: int in [21, 28]:
		for y in range(4, 30):
			var x: int = x0 + int(round(sin(y * 0.5) * 1.8))
			_px(x, y, Color("c85a14"))
			_px(x + 1, y, ORANGE)


func _stat_time() -> void:   # an hourglass
	_box(5, 2, 24, 4, WOOD_DARK)
	_box(5, 2, 24, 2, WOOD_LIT)
	_box(5, 28, 24, 4, WOOD_DARK)
	_box(5, 28, 24, 1, WOOD_LIT)
	_box(6, 6, 2, 22, WOOD)
	_box(26, 6, 2, 22, WOOD)
	var glass := Color("cfe6ee")
	_pp([9, 6, 25, 6, 18.2, 16.5, 15.8, 16.5], glass)
	_pp([15.8, 17.5, 18.2, 17.5, 25, 28, 9, 28], glass)
	_box(16, 16, 2, 2, glass)
	var sand := Color("e0a840")
	_pp([12.5, 10, 21.5, 10, 18, 15, 16, 15], sand)
	_pp([10, 28, 13.5, 24, 17, 22, 20.5, 24, 24, 28], sand)
	_box(16, 15, 2, 8, sand)
	_line(10, 7, 14, 12, Color("ffffff"))


func _stat_range() -> void:   # a target, an arrow in it
	_ell(21, 13, 12, 12, RED_DARK)
	_ell(21, 13, 11, 11, RED)
	_ell(21, 13, 8, 8, Color("f4ecd8"))
	_ell(21, 13, 5, 5, RED)
	_ell(21, 13, 2.2, 2.2, YELLOW)
	_cap(5, 29, 20, 14, 1.0, WOOD_LIT)
	_pp([1, 27, 5, 25, 7, 27, 9, 29, 7, 33, 5, 30], Color("4c8ad0"))
	_line(2, 28, 5, 26, Color("9cc8f4"))


func _stat_block() -> void:   # a round buckler, its boss
	_ell(17, 17, 15, 15, IRON_DARK)
	_ell(17, 17, 13.5, 13.5, WOOD)
	_pattern(WOOD, WOOD_DARK, func(x, y): return x == 10 or x == 17 or x == 24)
	_pattern(WOOD, WOOD_LIT, func(x, y): return x == 7 or x == 13 or x == 20)
	_arc(17, 17, 15, 1.3, 180, 270, IRON_LIT)
	_ell(17, 17, 5.5, 5.5, IRON_DARK)
	_ell(17, 17, 4.5, 4.5, IRON)
	_ell(15.8, 15.8, 1.8, 1.8, IRON_LIT)
	for p in [[17, 4], [17, 29], [4, 17], [29, 17]]:
		_px(p[0], p[1], IRON_LIT)


func _stat_tool() -> void:   # a hammer
	_cap(5, 30, 21, 13, 1.8, WOOD_DARK)
	_cap(5, 30, 21, 13, 1.0, WOOD)
	_line(5, 29, 19, 14, WOOD_LIT)
	_pp([18.8, 2.9, 31.1, 15.2, 25.2, 21.1, 12.9, 8.8], IRON_DARK)
	_pp([19, 4.6, 29.4, 15, 25.2, 19.3, 14.7, 8.9], IRON)
	_line(19, 4, 30, 15, IRON_LIT)


func _stat_light() -> void:   # a candle in its dish
	_ell(17, 29, 12, 3.5, BRASS_DARK)
	_ell(17, 28.4, 11, 2.6, BRASS)
	_box(13, 14, 8, 14, WAX)
	_box(19, 14, 2, 14, WAX_DARK)
	_box(14, 14, 1, 14, Color("ffffff"))
	_ell(14.5, 15.5, 1.3, 2.5, WAX)
	_box(17, 11, 1, 3, LINE)
	_flame(17.5, 12, 8, 12)


func _stat_reach() -> void:   # a spear's head, and how far it goes
	_cap(1, 11, 20, 11, 1.4, WOOD)
	_line(1, 10, 19, 10, WOOD_LIT)
	_box(18, 8, 3, 7, LASHING)
	_pp([19.5, 11, 23.5, 6.5, 33, 11, 23.5, 15.5], IRON_DARK)
	_pp([21.5, 11, 24, 8, 31, 11, 24, 14], IRON)
	_line(22, 11, 31, 11, IRON_LIT)
	_cap(7, 25, 27, 25, 1.3, YELLOW)
	_pp([1, 25, 8.5, 19.5, 8.5, 30.5], YELLOW)
	_pp([33, 25, 25.5, 19.5, 25.5, 30.5], YELLOW)
	_pattern(YELLOW, Color("c8981c"), func(x, y): return y >= 26)


# --- the needs, mood and hp ---

func _stat_food() -> void:   # a loaf
	_ell(17, 20, 15, 10, Color("7a4416"))
	_ell(17, 19, 14, 9, Color("b8742e"))
	_ell(14.5, 15.5, 9, 4.5, Color("dca052"))
	for s in [[9, 14, 12, 22], [15, 12, 18, 21], [21, 12, 24, 21]]:
		_line(s[0], s[1], s[2], s[3], Color("7a4416"), 2)
		_line(s[0] + 2, s[1], s[2] + 2, s[3], Color("f0c878"))


func _stat_water() -> void:   # a drop
	var dark := Color("2a5a9a")
	var c := Color("4a8ad0")
	_ell(17, 21, 10, 10, dark)
	_pp([17, 1, 26.6, 18, 7.4, 18], dark)
	_ell(17, 21, 8.6, 8.6, c)
	_pp([17, 4, 25.2, 18, 8.8, 18], c)
	_ell(13, 21, 1.8, 3.4, Color("a8d4fa"))
	_px(15, 13, Color("a8d4fa"))
	_px(15, 14, Color("a8d4fa"))


func _stat_rest() -> void:   # a crescent moon, and sleep
	for y in S:
		for x in S:
			var p := Vector2(x + 0.5, y + 0.5)
			if p.distance_to(Vector2(14, 19)) <= 12.5 and p.distance_to(Vector2(20, 14)) > 10.5:
				_px(x, y, Color("f0dc8a") if p.distance_to(Vector2(14, 19)) < 11.2 else Color("b89a40"))
	_px(5, 20, Color("fff4c0"))
	_px(6, 24, Color("fff4c0"))
	var z := Color("9cc0ff")
	_line(20, 2, 28, 2, z, 2)
	_line(28, 2, 20, 9, z, 2)
	_line(20, 9, 28, 9, z, 2)
	_line(26, 14, 32, 14, z, 2)
	_line(32, 14, 26, 19, z, 2)
	_line(26, 19, 32, 19, z, 2)


func _stat_need_warmth() -> void:   # a campfire
	_cap(4, 30, 29, 24, 2.2, WOOD_DARK)
	_cap(5, 24, 30, 30, 2.2, WOOD)
	_line(6, 23, 29, 29, WOOD_LIT)
	_ell(30, 30, 2, 2, Color("e0c088"))
	_ell(4, 30, 2, 2, Color("e0c088"))
	_flame(17, 26, 20, 25)


func _stat_belonging() -> void:   # two people, hand in hand
	_ell(9, 25, 6.5, 9, Color("3f6fb5"))
	_ell(25, 25, 6.5, 9, Color("4c9a3a"))
	_box(0, 32, 34, 2, Color(0, 0, 0, 0))
	_ell(9, 9, 4.6, 4.6, SKIN)
	_ell(25, 9, 4.6, 4.6, SKIN_DARK)
	_ell(8, 8, 1.4, 1.4, SKIN_LIT)
	_cap(13, 21, 21, 21, 1.6, SKIN)
	_ell(17, 21, 2.4, 2.4, SKIN_LIT)


func _stat_comfort() -> void:   # a plump cushion, tasselled
	var c := Color("b8486a")
	_pp([3, 5, 17, 8, 31, 5, 28, 18, 31, 31, 17, 28, 3, 31, 6, 18], Color("7a2a46"))
	_pp([5, 7, 17, 10, 29, 7, 26.5, 18, 29, 29, 17, 26.5, 5, 29, 7.5, 18], c)
	_ell(13, 14, 6, 4, Color("e07a9a"))
	for d in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
		_line(17, 18, 17 + d[0] * 6, 18 + d[1] * 5, Color("7a2a46"))
	_ell(17, 18, 2, 2, BRASS)
	for p in [[3, 5], [31, 5], [3, 31], [31, 31]]:
		_ell(p[0], p[1], 2.2, 2.2, BRASS)


func _stat_safety() -> void:   # a house behind its wall
	_box(9, 11, 16, 12, Color("e0d0a8"))
	_pp([5, 13, 17, 2, 29, 13], Color("a0442a"))
	_pp([8, 12, 17, 4, 17, 6, 9.5, 12.5], Color("d06a48"))
	_box(15, 15, 4, 8, WOOD_DARK)
	_box(3, 22, 28, 10, STONE)
	for x in [3, 11, 19, 27]:
		_box(x, 18, 4, 4, STONE)
	_pattern(STONE, STONE_DARK, func(x, y): return (y - 22) % 4 == 3 or (y >= 22 and (x + (((y - 22) / 4) % 2) * 3) % 6 == 0))
	_pattern(STONE, STONE_LIT, func(x, y): return y == 18 or y == 22)


func _stat_esteem() -> void:   # a laurel round a star
	for side in [-1, 1]:
		for k in 6:
			var a := deg_to_rad(90 + side * (35 + k * 24))
			var p := Vector2(17, 16) + Vector2(cos(a), sin(a)) * 12.5
			_ell(p.x, p.y, 2.6, 2.6, Color("2e6a2a"))
			_ell(p.x - 0.4, p.y - 0.4, 1.8, 1.8, Color("5aa83e"))
	_star(17, 16, 5, 9.5, 4.2, -90, BRASS_DARK)
	_star(17, 16.4, 5, 7.8, 3.4, -90, YELLOW)
	_px(15, 14, Color("fff6c0"))


func _stat_purpose() -> void:   # a compass
	_ell(17, 17, 15, 15, BRASS_DARK)
	_ell(17, 17, 13.5, 13.5, BRASS)
	_ell(17, 17, 11, 11, Color("f4ead0"))
	for p in [[17, 7], [17, 26], [7, 17], [26, 17]]:
		_box(p[0], p[1], 1, 1, Color("8a7a5a"))
	_pp([22, 9, 19, 18.5, 15.5, 15.5], RED)
	_pp([12, 25, 15.5, 15.5, 19, 18.5], Color("3a4250"))
	_ell(17.2, 17, 1.6, 1.6, BRASS_DARK)
	_arc(17, 17, 15, 1.2, 190, 260, BRASS_LIT)


func _stat_settings() -> void:   # 0.91: a cog, iron, eight teeth round a hub with a hole through it
	for k in 8:
		var a := deg_to_rad(22.5 + k * 45.0)
		var c := Vector2(17, 17) + Vector2(cos(a), sin(a)) * 12.5
		_ell(c.x, c.y, 3.4, 3.4, IRON)
	_ell(17, 17, 11.5, 11.5, IRON)
	_arc(17, 17, 11.5, 2.0, 190, 300, IRON_LIT)
	_arc(17, 17, 11.5, 2.0, 10, 120, IRON_DARK)
	_ell(17, 17, 5.2, 5.2, IRON_DARK)
	for y in S:
		for x in S:
			if Vector2(x + 0.5 - 17, y + 0.5 - 17).length() <= 3.4:
				img.set_pixel(x, y, Color(0, 0, 0, 0))


func _stat_store() -> void:   # 1.3: a barrel stood upright, its staves and two iron hoops (a store)
	_ell(17, 17, 12, 18, WOOD_DARK)
	_ell(17, 17, 10.6, 16.8, WOOD)
	img.fill_rect(Rect2i(0, 0, S, 3), Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, 31, S, 3), Color(0, 0, 0, 0))
	_pattern(WOOD, WOOD_DARK, func(x, y): return x == 11 or x == 17 or x == 23)
	_pattern(WOOD, WOOD_LIT, func(x, y): return x == 9 or x == 14 or x == 20)
	for y0 in [8, 24]:
		_pattern(WOOD, IRON, func(x, y): return y == y0 or y == y0 + 1)
		_pattern(WOOD_LIT, IRON_LIT, func(x, y): return y == y0 or y == y0 + 1)
		_pattern(WOOD_DARK, IRON_DARK, func(x, y): return y == y0 or y == y0 + 1)
	_ell(17, 3.8, 9.5, 2.2, WOOD_LIT)
	_ell(17, 3.8, 7.5, 1.3, WOOD)


func _stat_formation() -> void:   # 1.3: three round shields in a wedge, its point ahead (a formation)
	for p in [[17, 8.5], [7.5, 25], [26.5, 25]]:
		var cx: float = p[0]
		var cy: float = p[1]
		_ell(cx, cy, 7, 7, RED_DARK)
		_ell(cx, cy, 5.8, 5.8, RED)
		_arc(cx, cy, 5.8, 1.2, 180, 270, RED_LIT)
		_ell(cx, cy, 2.4, 2.4, BRASS_DARK)
		_ell(cx, cy, 1.6, 1.6, BRASS)
		_px(int(cx) - 1, int(cy) - 1, BRASS_LIT)


func _stat_mood() -> void:   # a smiling face
	_ell(17, 17, 15, 15, Color("c08a18"))
	_ell(17, 17, 13.6, 13.6, Color("f2c83a"))
	_ell(12.5, 11.5, 4.5, 3, Color("fae38a"))
	_ell(12, 14, 1.8, 2.6, LINE)
	_ell(22, 14, 1.8, 2.6, LINE)
	_arc(17, 17, 9, 2.2, 25, 155, LINE)


func _stat_hp() -> void:   # a heart
	_heart(17, 16, 15.5, RED_DARK)
	_heart(17, 16, 13.5, RED)
	_ell(10.5, 10, 2.6, 2, RED_LIT)


func _stat_people() -> void:   # 0.66.1: one person, head and shoulders (how many live here)
	_ell(17, 31, 13, 11, Color("8a6a3a"))
	_ell(17, 31, 11.4, 9.6, Color("b5894a"))
	_box(0, 33, 34, 1, Color(0, 0, 0, 0))
	_ell(17, 11, 7.6, 7.6, SKIN_DARK)
	_ell(17, 11, 6.4, 6.4, SKIN)
	_ell(14.5, 8.5, 2, 1.6, SKIN_LIT)


func _stat_mice() -> void:   # 0.66.1: a mouse, side on, its tail curled (what the mice take)
	_arc(7, 22, 5.5, 1.6, 90, 300, Color("6e5a4a"))
	_ell(17, 21, 10, 7, Color("5a4a3e"))
	_ell(17, 21, 8.6, 5.8, Color("8c7a6a"))
	_ell(26, 18, 5.2, 4.4, Color("8c7a6a"))
	_ell(24, 12.5, 3.4, 3.4, Color("5a4a3e"))
	_ell(24, 12.5, 2.2, 2.2, Color("e8a8a0"))
	_ell(28, 17, 1.1, 1.1, LINE)
	_ell(31, 19.5, 1.2, 1, Color("e8a8a0"))
	_box(12, 27, 2, 3, Color("5a4a3e"))
	_box(21, 27, 2, 3, Color("5a4a3e"))


func _stat_hurt() -> void:   # 0.67.1: a heart cracked through (damage taken)
	_heart(17, 16, 15.5, RED_DARK)
	_heart(17, 16, 13.5, RED)
	_ell(10.5, 10, 2.6, 2, RED_LIT)
	for k in [[17, 6, 14, 12], [14, 12, 19, 17], [19, 17, 15, 23], [15, 23, 17, 28]]:
		_line(k[0], k[1], k[2], k[3], LINE, 2)


func _stat_heal() -> void:   # 0.67.1: a green heart with a pale cross (healing given)
	_heart(17, 16, 15.5, Color("2e5a22"))
	_heart(17, 16, 13.5, Color("5fa83e"))
	_ell(10.5, 10, 2.6, 2, Color("a4ec6e"))
	_box(15, 9, 4, 14, Color("f4f8e8"))
	_box(10, 14, 14, 4, Color("f4f8e8"))


func _stat_load() -> void:   # 0.69.1: a full sack tied at the neck (what is carried)
	_ell(17, 22, 12, 10.5, Color("8a6a3a"))
	_ell(17, 22, 10.4, 9, Color("c9a86a"))
	_ell(13, 18, 4, 3, Color("e2c890"))
	_pp([12, 12, 22, 12, 20, 7, 14, 7], Color("8a6a3a"))
	_pp([13, 11, 21, 11, 19, 8, 15, 8], Color("c9a86a"))
	_box(12, 11, 10, 2, Color("6e4a22"))
	_ell(11, 6, 2.6, 2, Color("c9a86a"))
	_ell(23, 6, 2.6, 2, Color("c9a86a"))
	_box(14, 27, 6, 1, Color("8a6a3a"))


func _stat_pace() -> void:   # 0.87: a boot in mid-stride, toe to the right, the lines of its going behind it
	for k in 3:   # the lines of speed, longest in the middle
		var y := 12 + k * 6
		var l: float = [7.0, 10.0, 6.0][k]
		_cap(10 - l, y, 9, y, 1.0, Color("8a6a3a"))
	_pp([13, 4, 22, 4, 22, 17, 30, 19, 31, 23, 31, 26, 12, 26, 12, 17], LEATHER_DARK)   # the boot
	_pp([14.5, 5.5, 20.5, 5.5, 20.5, 18.5, 28.5, 20.5, 29.5, 24.5, 13.5, 24.5, 13.5, 17], LEATHER)
	_box(15, 6, 2, 12, LEATHER_LIT)   # lit down the leg
	_ell(24, 20.5, 3, 1.2, LEATHER_LIT)   # and along the instep
	_box(12, 3, 11, 3, Color("6e4a22"))   # the top, turned down
	_box(13, 3, 9, 1, Color("c9a86a"))
	_box(11, 26, 21, 3, Color("4e321c"))   # the sole and its heel
	_box(12, 26, 19, 1, Color("6e4a22"))


## 0.87: the Stance button's picture, the designer's pick of four mock-ups ("A: Knight in the hawk"): a
## knight in steel plate and a red tabard with a brass belt, a great helm with its visor slit, in the
## high guard: feet wide, the leading knee bent, both hands together over the helm and the greatsword's
## point angled forward and down. Drawn in a 34-unit space (`_kp`: scaled by KNIGHT_S, moved by
## KNIGHT_AT). The back arm, the helm, the front arm and the sword are each laid as a part of its own
## (`_klayer`), with a dark line a pixel wide where it lies over what is drawn already.
const KNIGHT_S := 0.94
const KNIGHT_AT := Vector2(1.2, 1.0)
const VISOR := Color("26222a")

func _stat_stance() -> void:
	# the legs: the back one in shade, the front one bent at the knee; sabatons flat on the ground
	_kcap(14, 23, 10.5, 27.5, 1.8, IRON)
	_kcap(10.5, 27.5, 8, 30.8, 1.7, IRON)
	_kpoly([5.4, 30.2, 10, 30.2, 10, 32.4, 5.4, 32.4], IRON)
	_kcap(18, 23, 22, 26.4, 1.9, STEEL)
	_kcap(22, 26.4, 23.2, 30.6, 1.7, STEEL)
	_kpoly([21.6, 30.2, 27, 30.2, 27, 32.4, 21.6, 32.4], STEEL)
	_kell(22, 26.4, 1.2, 1.2, STEEL_LIT)   # the knee's cop
	_klayer(func():   # the back arm, up behind the helm
		_kcap(12.6, 16, 9.2, 10.8, 1.4, IRON)
		_kcap(9.2, 10.8, 14.4, 4.2, 1.3, IRON))
	# the body: the tabard, lit on the left, shaded on the right, belted (its hem a hair above 25, whose
	# row's pixel centres it would pass through exactly: the legs show under it, as drawn)
	_kpoly([12, 15.6, 20.2, 15.6, 20.6, 21.6, 21.8, 24.98, 10.4, 24.98, 11.6, 21.6], RED)
	_kpoly([12, 15.6, 14, 15.6, 13.4, 21.6, 12.6, 24.98, 10.4, 24.98, 11.6, 21.6], RED_LIT)
	_kpoly([18.8, 15.6, 20.2, 15.6, 20.6, 21.6, 21.8, 24.98, 19.8, 24.98], RED_DARK)
	_kpoly([11.4, 21, 20.8, 21, 20.8, 22.5, 11.4, 22.5], BRASS)
	_kell(12.4, 16.2, 1.9, 1.5, IRON)   # the pauldrons
	_kell(19.8, 16.2, 1.9, 1.5, STEEL)
	_klayer(func():   # the great helm, its visor slit and breaths
		_kpoly([13.4, 10.4, 14.4, 9.2, 18, 9.2, 19, 10.4, 19, 15.4, 13.4, 15.4], STEEL)
		_kpoly([13.4, 10.4, 14.4, 9.2, 15.2, 9.2, 14.6, 15.4, 13.4, 15.4], STEEL_LIT)
		_kpoly([18, 9.2, 19, 10.4, 19, 15.4, 18, 15.4], STEEL_DARK)
		_kpoly([13.8, 11.6, 18.8, 11.6, 18.8, 12.8, 13.8, 12.8], VISOR)
		_kpoly([16, 12.8, 16.8, 12.8, 16.8, 15.2, 16, 15.2], STEEL_DARK))
	_klayer(func():   # the front arm, up over the helm
		_kcap(19.6, 16.2, 22.6, 11.4, 1.4, STEEL)
		_kcap(22.6, 11.4, 16.8, 4.4, 1.3, STEEL))
	_klayer(_knight_sword)


func _knight_sword() -> void:   # the greatsword over the head, point forward and down
	var d := Vector2(0.84, 0.54)
	var hand := Vector2(15.6, 3.8)
	var guard := hand + d * 2.4
	var tip := guard + d * 17.4
	var grip_end := hand - d * 3.4
	_kcap(grip_end.x, grip_end.y, guard.x, guard.y, 0.8, WOOD)
	var pommel := hand - d * 4.2
	_kell(pommel.x, pommel.y, 1.3, 1.3, BRASS)
	var blade_end := tip - d * 1.6
	_kcap(guard.x, guard.y, blade_end.x, blade_end.y, 1.2, STEEL)
	var point := tip - d * 1.8
	_kcap(point.x, point.y, tip.x, tip.y, 0.55, STEEL)
	_kcap(guard.x + 0.5, guard.y - 0.6, tip.x - 1.6, tip.y - 1.5, 0.42, STEEL_LIT)   # the light along the blade
	var q := Vector2(-d.y, d.x)
	var g0 := guard - q * 2.8
	var g1 := guard + q * 2.8
	_kcap(g0.x, g0.y, g1.x, g1.y, 0.85, BRASS)   # the cross
	var gl := guard - q * 2.2
	_kdot(gl.x, gl.y, BRASS_LIT)
	_kell(hand.x, hand.y, 1.8, 1.5, STEEL_DARK)   # the gauntlets round the grip
	_kdot(hand.x - 0.7, hand.y - 0.6, STEEL_LIT)


func _kp(x: float, y: float) -> Vector2:
	return KNIGHT_AT + Vector2(x, y) * KNIGHT_S


func _kcap(ax: float, ay: float, bx: float, by: float, r: float, c: Color) -> void:
	var a := _kp(ax, ay)
	var b := _kp(bx, by)
	_cap(a.x, a.y, b.x, b.y, r * KNIGHT_S, c)


func _kell(x: float, y: float, rx: float, ry: float, c: Color) -> void:
	var a := _kp(x, y)
	_ell(a.x, a.y, rx * KNIGHT_S, ry * KNIGHT_S, c)


func _kpoly(xy: Array, c: Color) -> void:
	var pts := []
	for k in range(0, xy.size(), 2):
		pts.append(_kp(xy[k], xy[k + 1]))
	_poly(pts, c)


func _kdot(x: float, y: float, c: Color) -> void:
	var a := _kp(x, y)
	_px(int(a.x), int(a.y), c)


## A part drawn on a sheet of its own, then laid over what is drawn: where its 1 px ring falls on
## something drawn, a dark line parts the two.
func _klayer(draw: Callable) -> void:
	var under := img
	img = Image.create(S, S, false, Image.FORMAT_RGBA8)
	draw.call()
	var part := img
	img = under
	for y in S:
		for x in S:
			var pc := part.get_pixel(x, y)
			if pc.a > 0.0:
				img.set_pixel(x, y, pc)
				continue
			var ring := false
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p: Vector2i = Vector2i(x, y) + o
				if p.x >= 0 and p.y >= 0 and p.x < S and p.y < S and part.get_pixel(p.x, p.y).a > 0.0:
					ring = true
					break
			if ring and img.get_pixel(x, y).a > 0.0:
				img.set_pixel(x, y, LINE)


# 0.82: the main screen's buttons and the menu's -------------------------------------------------

const INK := Color("3a2718")
const PARCH := Color("f2e8cc")
const PARCH_DARK := Color("c9b183")
const LEAF := Color("4f8a3a")
const LEAF_DARK := Color("2e5a22")
const LEAF_LIT := Color("a4ec6e")
const BLUE := Color("3574b8")
const BLUE_LIT := Color("7ab4ee")
const BLUE_DARK := Color("1f4a80")
const LEATHER := Color("a8743c")
const LEATHER_DARK := Color("6e4a22")
const LEATHER_LIT := Color("d09a5a")


func _stat_do() -> void:   # a spade stood in a mound of earth: work where you stand
	_ell(17, 29, 14, 5, EARTH_DARK)
	_ell(17, 28.5, 12.5, 4, EARTH)
	_cap(17, 6, 17, 19, 1.8, WOOD_DARK)
	_cap(17, 6, 17, 19, 1.0, WOOD_LIT)
	_box(12, 3, 11, 3, WOOD_DARK)
	_box(13, 3, 9, 2, WOOD_LIT)
	_pp([10, 18, 24, 18, 23, 26, 17, 30, 11, 26], IRON_DARK)
	_pp([11.5, 19, 22.5, 19, 21.5, 25.5, 17, 28.5, 12.5, 25.5], IRON)
	_box(13, 20, 2, 5, IRON_LIT)


func _stat_talk() -> void:   # a speech bubble, three dots in it
	_ell(17, 14, 15.5, 11, PARCH_DARK)
	_pp([8, 20, 16, 22, 5, 31], PARCH_DARK)
	_ell(17, 14, 14, 9.6, PARCH)
	_pp([9.5, 20, 14.5, 21, 7.5, 28], PARCH)
	for x in [10.5, 17, 23.5]:
		_ell(x, 14, 2.3, 2.3, INK)


func _stat_realm() -> void:   # a pennant on its pole, a gold star on it
	_cap(7, 5, 7, 31, 1.6, WOOD_DARK)
	_cap(7, 5, 7, 31, 0.8, WOOD_LIT)
	_ell(7, 4, 2.4, 2.4, BRASS)
	_pp([8, 6, 31, 8, 25, 13.5, 31, 19, 8, 19], RED_DARK)
	_pp([9, 7.5, 27.5, 9, 22.5, 13.5, 27.5, 17.5, 9, 17.5], RED)
	_box(9, 8, 14, 1, RED_LIT)
	_star(15.5, 12.8, 5, 3.8, 1.6, -90, BRASS_LIT)


func _stat_pack() -> void:   # a pack, its flap buckled, a pocket on its front
	_arc(17, 9, 4.5, 1.8, 180, 0, LEATHER_DARK)
	_pp([6, 11, 28, 11, 29, 32, 5, 32], LEATHER_DARK)
	_pp([7.5, 12, 26.5, 12, 27.5, 30.5, 6.5, 30.5], LEATHER)
	_ell(17, 12.5, 11.5, 5, LEATHER_DARK)
	_ell(17, 12, 10.2, 4, LEATHER_LIT)
	_box(7, 12, 20, 4, LEATHER_LIT)
	_box(7, 16, 20, 1, LEATHER_DARK)
	_box(10, 20, 14, 8, LEATHER_DARK)
	_box(11, 21, 12, 6, LEATHER)
	_box(15, 14, 4, 5, BRASS_DARK)
	_box(16, 15, 2, 3, BRASS_LIT)


func _stat_skills() -> void:   # three bars climbing, the blue of a bar filling
	for k in 3:
		var x: int = 4 + k * 9
		var top: int = 21 - k * 8
		_box(x, top, 8, 31 - top, BLUE_DARK)
		_box(x + 1, top + 1, 6, 29 - top, BLUE)
		_box(x + 1, top + 1, 2, 29 - top, BLUE_LIT)
	_box(2, 31, 30, 2, WOOD_DARK)


func _stat_story() -> void:   # a scroll, rolled at both ends, lines of writing on it
	_box(8, 7, 18, 21, PARCH_DARK)
	_box(9, 7, 16, 21, PARCH)
	for k in 4:
		_box(11, 11 + k * 4, 12 - (k % 2) * 4, 1, WOOD)
	for y in [6.5, 27.5]:
		_cap(5, y, 29, y, 3.2, BONE_DARK)
		_cap(5, y, 29, y, 2.2, BONE)
		_box(6, int(y) - 1, 22, 1, Color("fffaf0"))


func _stat_news() -> void:   # a letter sealed in red
	_box(3, 8, 28, 19, PARCH_DARK)
	_box(4, 9, 26, 17, PARCH)
	_line(4, 9, 17, 19, PARCH_DARK, 2)
	_line(29, 9, 17, 19, PARCH_DARK, 2)
	_ell(17, 19, 4, 4, RED_DARK)
	_ell(17, 19, 2.8, 2.8, RED)
	_px(16, 18, RED_LIT)


func _stat_history() -> void:   # an open book, its lines written
	_pp([1, 26, 17, 30, 33, 26, 33, 29, 17, 33, 1, 29], Color("7a3a1a"))
	_pp([2, 7, 17, 10, 17, 30, 2, 26], BONE_DARK)
	_pp([3, 8, 16, 11, 16, 28, 3, 25], BONE)
	_pp([32, 7, 17, 10, 17, 30, 32, 26], BONE_DARK)
	_pp([31, 8, 18, 11, 18, 28, 31, 25], Color("fffaf0"))
	_line(17, 10, 17, 30, WOOD_DARK, 1)
	for k in 4:
		_line(5, 13 + k * 3.5, 14, 15 + k * 3.5, WOOD)
		_line(20, 15 + k * 3.5, 29, 13 + k * 3.5, WOOD)


func _stat_almanac() -> void:   # a green-bound book, a leaf on its cover
	_box(6, 3, 22, 28, LEAF_DARK)
	_box(25, 5, 2, 24, BONE)
	_box(8, 4, 16, 26, LEAF)
	_box(6, 3, 3, 28, LEAF_DARK)
	_leaf(11, 25, 21, 8, 4.5, LEAF_LIT, LEAF_DARK)


func _stat_grave() -> void:   # a headstone, a cross cut in it, grass at its foot
	_ell(17, 12, 9.5, 8.5, STONE_DARK)
	_box(7, 12, 21, 18, STONE_DARK)
	_ell(17, 12, 8, 7, STONE)
	_box(9, 12, 17, 17, STONE)
	_box(9, 12, 3, 17, STONE_LIT)
	_box(16, 9, 3, 12, STONE_DARK)
	_box(13, 12, 9, 3, STONE_DARK)
	_ell(17, 30.5, 16, 3.5, LEAF_DARK)
	_ell(17, 30, 14.5, 2.5, LEAF)


func _stat_band() -> void:   # three of a band, shoulder to shoulder
	for p in [[8, Color("6e5a8a"), Color("9a86b8")], [26, Color("5a7a4a"), Color("86aa72")]]:
		_ell(p[0], 29, 7.5, 7, p[1])
		_ell(p[0], 29, 6, 5.6, p[2])
		_ell(p[0], 15, 4.8, 4.8, SKIN_DARK)
		_ell(p[0], 15, 3.8, 3.8, SKIN)
	_ell(17, 30, 9, 8, RED_DARK)
	_ell(17, 30, 7.5, 6.6, RED)
	_ell(17, 13, 6, 6, SKIN_DARK)
	_ell(17, 13, 4.9, 4.9, SKIN)
	_ell(15.5, 11.5, 1.5, 1.2, SKIN_LIT)
	_box(0, 33, 34, 1, Color(0, 0, 0, 0))


func _stat_leave_home() -> void:   # the many, small and behind; one, bright and large, walking away from them
	for p in [[1, Color("5a7a4a"), Color("86aa72")], [7, Color("6e5a8a"), Color("9a86b8")], [13, Color("4a6a8a"), Color("7aa0c4")]]:   # (a dark line between each)
		_box(p[0] + 1, 15, 3, 5, SKIN)
		_box(p[0], 16, 5, 3, SKIN)
		_box(p[0], 18, 1, 1, SKIN_DARK)
		_box(p[0] + 1, 19, 3, 1, SKIN_DARK)
		_box(p[0], 21, 5, 11, p[1])
		_box(p[0] + 1, 22, 3, 9, p[2])
	_line(26, 24, 23, 32, EARTH_DARK, 3)   # mid-stride
	_line(27, 24, 31, 32, EARTH_DARK, 3)
	_ell(27, 18, 4.6, 7, RED_DARK)
	_ell(27, 18, 3.5, 5.8, RED)
	_box(20, 13, 4, 8, WOOD_DARK)   # the pack on their back
	_box(21, 14, 2, 6, WOOD_LIT)
	_ell(28, 6.5, 4.5, 4.5, SKIN_DARK)
	_ell(28, 6.5, 3.5, 3.5, SKIN)
	_ell(29, 5.5, 1.3, 1.1, SKIN_LIT)


func _tray() -> void:
	_pp([3, 22, 31, 22, 29, 32, 5, 32], WOOD_DARK)
	_pp([5, 23, 29, 23, 27.5, 30.5, 6.5, 30.5], WOOD)
	_box(6, 23, 22, 1, WOOD_LIT)


func _stat_export() -> void:   # a tray, an arrow rising out of it
	_tray()
	_pp([17, 1, 27, 11, 21.5, 11, 21.5, 20, 12.5, 20, 12.5, 11, 7, 11], LEAF_DARK)
	_pp([17, 3, 24.5, 10, 20.5, 10, 20.5, 19, 13.5, 19, 13.5, 10, 9.5, 10], LEAF)
	_box(14, 10, 2, 9, LEAF_LIT)


func _stat_import() -> void:   # a tray, an arrow going down into it
	_tray()
	_pp([12.5, 1, 21.5, 1, 21.5, 10, 27, 10, 17, 20, 7, 10, 12.5, 10], BLUE_DARK)
	_pp([13.5, 2, 20.5, 2, 20.5, 11, 24.5, 11, 17, 18.5, 9.5, 11, 13.5, 11], BLUE)
	_box(14, 2, 2, 9, BLUE_LIT)


func _stat_newcomer() -> void:   # someone new: head and shoulders, a green plus by them
	_ell(14, 31, 12, 10, Color("8a6a3a"))
	_ell(14, 31, 10.4, 8.6, Color("b5894a"))
	_box(0, 33, 34, 1, Color(0, 0, 0, 0))
	_ell(14, 12, 7, 7, SKIN_DARK)
	_ell(14, 12, 5.8, 5.8, SKIN)
	_box(25, 3, 4, 13, LEAF_DARK)
	_box(20.5, 7.5, 13, 4, LEAF_DARK)
	_box(26, 4, 2, 11, LEAF_LIT)
	_box(21.5, 8.5, 11, 2, LEAF_LIT)


func _stat_help() -> void:   # a question mark on a blue disc
	_ell(17, 17, 15.5, 15.5, BLUE_DARK)
	_ell(17, 17, 14, 14, BLUE)
	_ell(13, 11, 4, 3, BLUE_LIT)
	_arc(17, 12.5, 6.5, 3, 180, 60, Color("fffaf0"))
	_box(15.5, 17, 3, 5, Color("fffaf0"))
	_ell(17, 26, 2.2, 2.2, Color("fffaf0"))


func _stat_changelog() -> void:   # a notice nailed up, its lines ticked
	_box(5, 4, 24, 28, PARCH_DARK)
	_box(6, 5, 22, 26, PARCH)
	_ell(17, 5, 2, 2, IRON_DARK)
	for k in 4:
		var y: int = 10 + k * 5
		_line(8, y + 1, 9.5, y + 2.5, LEAF_DARK, 2)
		_line(9.5, y + 2.5, 12.5, y - 0.5, LEAF_DARK, 2)
		_box(15, y + 1, 10 - (k % 2) * 3, 2, WOOD)


func _stat_music() -> void:   # two notes on a beam, in gold
	_pp([12, 9, 29, 4, 29, 9, 12, 14], BRASS_DARK)
	_box(12, 9, 3, 17, BRASS_DARK)
	_box(26, 4, 3, 19, BRASS_DARK)
	_ell(9.5, 26, 5, 4, BRASS_DARK)
	_ell(23.5, 23, 5, 4, BRASS_DARK)
	_ell(9.5, 25.6, 3.8, 2.8, BRASS)
	_ell(23.5, 22.6, 3.8, 2.8, BRASS)
	_ell(8.5, 24.8, 1.4, 1, BRASS_LIT)
	_ell(22.5, 21.8, 1.4, 1, BRASS_LIT)


func _stat_effects() -> void:   # a horn sounding, its waves going out
	_box(3, 13, 7, 9, IRON_DARK)
	_box(4, 14, 5, 7, IRON)
	_pp([9, 13, 19, 4, 19, 31, 9, 22], BRASS_DARK)
	_pp([10, 14, 18, 6.5, 18, 28.5, 10, 21], BRASS)
	_box(11, 13, 2, 9, BRASS_LIT)
	_arc(19, 17.5, 7, 2, 300, 60, INK)
	_arc(19, 17.5, 12, 2, 305, 55, INK)


# 0.68: the intents (the Arena's setup shows each person's stance as an intent and a method)

func _stat_intent_aggressive() -> void:   # two swords crossed over a red burst: go in hard
	_star(17, 17, 8, 14, 6.5, 22.5, RED_DARK)
	_star(17, 17, 8, 11, 5, 22.5, RED)
	for side in [-1, 1]:
		var x0: float = 17.0 - side * 12.0
		var x1: float = 17.0 + side * 11.0
		_cap(x0, 27, x1, 5, 2.2, STEEL_DARK)
		_cap(x0, 27, x1, 5, 1.3, STEEL)
		_cap(x0 - side * 1.5, 30, x0 + side * 1.5, 25, 1.6, WOOD)
		_cap(x0 - side * 4.0, 25, x0 + side * 4.0, 29, 1.3, BRASS)


func _stat_intent_defensive() -> void:   # a wooden tower shield planted, a spear upright behind it: hold your ground
	_cap(27, 8, 27, 31, 1.3, WOOD_DARK)
	_pp([24, 9, 27, 0.5, 30, 9], STEEL_DARK)
	_pp([25.3, 8, 27, 3, 28.7, 8], STEEL)
	_box(6, 6, 18, 25, WOOD_DARK)
	_box(7, 7, 16, 23, WOOD)
	_pattern(WOOD, WOOD_LIT, func(x, y): return x < 12)
	for k in 3:
		_box(7, 11 + k * 7, 16, 1, WOOD_DARK)
	_ell(15, 18, 3, 3, IRON_DARK)
	_ell(15, 18, 2, 2, IRON_LIT)
	_box(4, 31, 22, 2, EARTH)


func _stat_intent_protect() -> void:   # a blue shield held before someone smaller: watch over another
	_ell(25, 31, 8, 8, Color("8a6a3a"))
	_ell(25, 31, 6.6, 6.6, Color("b5894a"))
	_ell(25, 17, 4.8, 4.8, SKIN_DARK)
	_ell(25, 17, 3.8, 3.8, SKIN)
	_box(0, 33, 34, 1, Color(0, 0, 0, 0))
	_pp([2, 4, 18, 4, 18, 14, 16.5, 20, 13.5, 24, 10, 28, 6.5, 24, 3.5, 20, 2, 14], IRON_DARK)
	_pp([4, 6, 16, 6, 16, 14, 14.6, 19, 12.2, 22.4, 10, 25.4, 7.8, 22.4, 5.4, 19, 4, 14], Color("3f6fb5"))
	_pattern(Color("3f6fb5"), Color("6a96d8"), func(x, y): return x < 10)
	_box(9, 8, 2, 14, BRASS)
	_box(5, 12, 10, 2, BRASS)


func _stat_intent_subdue() -> void:   # a club and the stars it knocks loose: beat them, don't kill
	_cap(6, 29, 21, 12, 2.0, WOOD_DARK)
	_cap(18, 15, 25, 7, 4.6, WOOD_DARK)
	_cap(6, 29, 21, 12, 1.2, WOOD)
	_cap(18, 15, 25, 7, 3.6, WOOD)
	_line(18, 12, 23, 6, WOOD_LIT)
	for at in [[29, 20, 4.5], [24, 28, 3.6], [12, 6, 3.6]]:
		_star(float(at[0]), float(at[1]), 5, float(at[2]), float(at[2]) * 0.45, -90, BRASS_DARK)
		_star(float(at[0]), float(at[1]), 5, float(at[2]) - 1.0, (float(at[2]) - 1.0) * 0.45, -90, YELLOW)


func _stat_intent_flee() -> void:   # an arrow turning back, quick lines behind it: run
	_arc(17, 19, 10, 4.2, 200, 360, Color("2e6a2a"))
	_arc(17, 19, 10, 2.4, 200, 360, Color("6ac04a"))
	_pp([1, 17, 13, 9, 13, 25], Color("2e6a2a"))
	_pp([3.5, 17, 11.5, 11.5, 11.5, 22.5], Color("6ac04a"))
	for k in 3:
		_cap(21, 26 + k * 3, 31 - k * 2, 26 + k * 3, 0.7, Color("9a9080"))


# --- the spells --------------------------------------------------------------------------------

## An aura's ring, round a smaller sign within 11 of the middle.
func _aura(c: Color, lit: Color, dark: Color) -> void:
	_ring(17, 17, 16.4, 3.6, dark)
	_ring(17, 17, 15.6, 2.0, c)
	_arc(17, 17, 15.6, 1.0, 195, 255, lit)
	for k in 4:
		var a := deg_to_rad(45 + k * 90)
		_ell(17 + cos(a) * 14.6, 17 + sin(a) * 14.6, 1.6, 1.6, lit)


## An enchantment's rune stone in the bottom right corner.
func _rune() -> void:
	_pp([27, 19.5, 34, 26.5, 27, 33.5, 20, 26.5], LINE)
	_pp([27, 21, 32.5, 26.5, 27, 32, 21.5, 26.5], RUNE_STONE)
	_box(27, 23, 1, 7, RUNE_GLOW)
	_px(26, 24, RUNE_GLOW)
	_px(25, 23, RUNE_GLOW)
	_px(28, 24, RUNE_GLOW)
	_px(29, 23, RUNE_GLOW)


func _spell_firebolt() -> void:   # a fireball, flying
	_ell(21, 13, 10, 10, Color("9a2a10"))
	_pp([1, 33, 14, 6, 28, 20], Color("9a2a10"))
	_ell(21.5, 12.5, 8, 8, Color("e8501c"))
	_pp([5, 29, 16, 7, 27, 18], Color("e8501c"))
	_ell(22, 12, 5, 5, Color("ffc840"))
	_pp([10, 24, 18.5, 8.5, 25.5, 15.5], Color("ffc840"))
	_ell(23, 11, 2.2, 2.2, Color("fff4d0"))


func _spell_frost_shard() -> void:   # an ice crystal
	var dark := Color("3a7aaa")
	var c := Color("8ccaf0")
	var lit := Color("eefaff")
	_pp([17, 1, 22.5, 9, 22.5, 25, 17, 33, 11.5, 25, 11.5, 9], dark)
	_pp([17, 3.5, 21, 9.5, 21, 24.5, 17, 30.5, 13, 24.5, 13, 9.5], c)
	_pp([17, 3.5, 17, 30.5, 13, 24.5, 13, 9.5], lit)
	_pp([2, 12, 10, 17, 11, 25, 5, 21], dark)
	_pp([3.5, 13.5, 9.5, 17.5, 10, 23, 5.5, 20], c)
	_pp([32, 10, 24, 16, 23, 24, 29, 19], dark)
	_pp([30.5, 11.5, 24.5, 16.5, 24, 22, 28.5, 18.5], c)


func _spell_stone_fist() -> void:   # a fist of rock
	var dark := Color("5e4428")
	var c := Color("b08a5a")
	var lit := Color("dcc09a")
	_box(11, 25, 12, 8, dark)
	_box(12, 25, 10, 7, c)
	_ell(17, 17, 14, 11, dark)
	_ell(17, 16.5, 12.8, 9.8, c)
	for k in 4:
		_ell(7.5 + k * 6.3, 10, 3.4, 3.8, dark)
		_ell(7.3 + k * 6.3, 9.7, 2.6, 3.0, c)
		_px(int(6.5 + k * 6.3), 8, lit)
	_cap(8, 20, 21, 20, 2.8, dark)
	_cap(8, 19.5, 20.5, 19.5, 2.0, lit)
	for p in [[25, 18], [12, 14], [20, 13], [15, 26], [26, 14]]:
		_px(p[0], p[1], dark)
		_px(p[0] + 1, p[1], dark)


func _spell_thunderbolt() -> void:   # a bolt of lightning
	_pp([21, 0, 6, 19, 15, 19, 9, 34, 29, 13, 19, 13, 27, 0], Color("a08410"))
	_pp([21.8, 1.5, 9, 17.5, 17.5, 17.5, 12.5, 30, 26, 14.5, 16, 14.5, 25, 1.5], Color("f2e35c"))
	_line(21, 3, 13, 15, Color("fffbd0"))


func _spell_hearthglow() -> void:   # the hearth's glow, a sun
	_star(17, 17, 12, 16.5, 10, 0, Color("a8620e"))
	_star(17, 17, 12, 15, 10, 0, Color("f0a030"))
	_ell(17, 17, 9.5, 9.5, Color("a8620e"))
	_ell(17, 17, 8.4, 8.4, Color("f6c04a"))
	_ell(15.5, 15.5, 4.5, 4.5, Color("ffe08a"))


func _spell_mend() -> void:   # a green heart, a plus on it
	_heart(17, 16, 15.5, Color("2a7a2e"))
	_heart(17, 16, 13.5, Color("4cb84a"))
	_ell(10.5, 10, 2.6, 2, Color("b0ee8e"))
	_box(14, 9, 6, 16, Color("2a7a2e"))
	_box(9, 14, 16, 6, Color("2a7a2e"))
	_box(15, 10, 4, 14, Color("ffffff"))
	_box(10, 15, 14, 4, Color("ffffff"))


func _spell_knit() -> void:   # a bone, stitched where it broke
	var n := Vector2(0.707, 0.707)
	for e in [Vector2(7, 27), Vector2(27, 7)]:
		for s in [-1, 1]:
			var p: Vector2 = e + n * 2.9 * s
			_ell(p.x, p.y, 3.8, 3.8, BONE_DARK)
	_cap(7, 27, 27, 7, 3.4, BONE_DARK)
	for e in [Vector2(7, 27), Vector2(27, 7)]:
		for s in [-1, 1]:
			var p: Vector2 = e + n * 2.9 * s
			_ell(p.x - 0.4, p.y - 0.4, 2.8, 2.8, BONE)
	_cap(7, 27, 27, 7, 2.4, BONE)
	_line(11.5, 13.5, 20.5, 22.5, Color("6a5a3a"))
	for t in [-2.6, 0.0, 2.6]:
		var c: Vector2 = Vector2(17, 17) + n * t * 1.4
		_line(c.x - 2.8, c.y + 2.8, c.x + 2.8, c.y - 2.8, Color("3a9a3a"), 2)


func _spell_keep() -> void:   # a jar, its cover tied and sealed
	var dark := Color("2f5a7a")
	var c := Color("5a9ac4")
	_ell(17, 21, 12, 11, dark)
	_ell(16.5, 20.5, 10.8, 9.8, c)
	_ell(12.5, 17.5, 3, 5, Color("aedcf6"))
	_box(10, 6, 14, 6, dark)
	_box(11, 7, 12, 5, c)
	_ell(17, 6, 9.5, 3.6, Color("a08a5a"))
	_ell(17, 5.4, 8.5, 2.8, Color("e8dcb4"))
	_box(8, 9, 18, 2, LASHING)
	_ell(17, 5.5, 2.6, 2.2, RED)
	_px(16, 5, RED_LIT)


func _spell_glimmer() -> void:   # a sparkle
	var dark := Color("b0901a")
	_pp([17, 0, 20.5, 13.5, 34, 17, 20.5, 20.5, 17, 34, 13.5, 20.5, 0, 17, 13.5, 13.5], dark)
	_pp([17, 3, 19.5, 14.5, 31, 17, 19.5, 19.5, 17, 31, 14.5, 19.5, 3, 17, 14.5, 14.5], Color("fff0a0"))
	_ell(17, 17, 3.2, 3.2, Color("ffffff"))
	for p in [[6, 6], [28, 28]]:
		_box(p[0] - 1, p[1] - 3, 3, 7, dark)
		_box(p[0] - 3, p[1] - 1, 7, 3, dark)
		_box(p[0], p[1] - 2, 1, 5, Color("ffffff"))
		_box(p[0] - 2, p[1], 5, 1, Color("ffffff"))


func _spell_ward() -> void:   # a shield, a rune glowing on it
	_ell(17, 9, 13, 7, Color("6a7486"))
	_pp([4, 9, 30, 9, 28, 20, 17, 33, 6, 20], Color("6a7486"))
	_ell(17, 9.5, 11.5, 5.8, Color("e4e8f0"))
	_pp([5.5, 9.5, 28.5, 9.5, 26.6, 19.4, 17, 30.6, 7.4, 19.4], Color("e4e8f0"))
	_pattern(Color("e4e8f0"), Color("b8c0ce"), func(x, y): return x > 17)
	var g := Color("3a7aff")
	_line(17, 8, 17, 25, g, 2)
	_line(17, 14, 11, 7, g, 2)
	_line(17, 14, 23, 7, g, 2)
	_line(16, 9, 16, 24, Color("bcd4ff"))


func _spell_quicken() -> void:   # a sprout shooting up
	_ell(17, 30.5, 12, 3.8, EARTH_DARK)
	_ell(17, 30, 11, 3, EARTH)
	_cap(17, 29, 17, 17, 1.4, Color("3a8a26"))
	_leaf(17, 25, 5, 18, 3.6, Color("7ccf4a"), Color("3a8a26"))
	_leaf(17, 21, 29, 14, 3.6, Color("7ccf4a"), Color("3a8a26"))
	_ell(17, 16.5, 2.2, 2.6, Color("b0f070"))
	_line(11, 8, 17, 2, Color("3a8a26"), 2)
	_line(17, 2, 23, 8, Color("3a8a26"), 2)
	_line(12, 13, 17, 8, Color("7ccf4a"), 2)
	_line(17, 8, 22, 13, Color("7ccf4a"), 2)


func _spell_calm() -> void:   # still water
	for y0: int in [8, 17, 26]:
		for x in range(2, 33):
			var y: int = y0 + int(round(sin(x * 0.42 + y0) * 2.4))
			_box(x, y - 2, 1, 5, Color("6e50ac"))
			_box(x, y - 1, 1, 3, Color("d6a8e8"))
			_px(x, y - 1, Color("f4e8ff"))


func _spell_far_sight() -> void:   # an eye
	var dark := Color("34508a")
	for x in range(1, 34):
		var h := sin(PI * (x - 1) / 32.0) * 11.0
		_box(x, int(17 - h), 1, int(h * 2) + 1, dark)
		var hi := maxf(0.0, h - 1.6)
		_box(x, int(17 - hi), 1, int(hi * 2) + 1, Color("f6f2e8"))
	_ell(17, 17, 7, 7, dark)
	_ell(17, 17, 6, 6, Color("5a8ae0"))
	_ell(17, 17, 2.8, 2.8, LINE)
	_ell(14.6, 14.6, 1.4, 1.4, Color("ffffff"))


func _spell_tend_land() -> void:   # a leaf over the earth
	_ell(17, 33, 17, 11, EARTH_DARK)
	_ell(17, 33, 15.8, 9.8, EARTH)
	_pattern(EARTH, EARTH_DARK, func(x, y): return (y - 22) % 4 == 2)
	_pattern(EARTH, Color("a07040"), func(x, y): return (y - 22) % 4 == 0)
	_cap(17, 24, 17, 18, 1.2, Color("5a7a2a"))
	_leaf(17, 19, 26, 2, 6.5, Color("5a7a2a"), Color("5a7a2a"))
	_leaf(17, 19, 26, 2, 5.0, Color("b8c84a"), Color("6a8a2a"))
	_pattern(Color("b8c84a"), Color("e8e08a"), func(x, y): return x < 19)


func _spell_dark_art() -> void:   # a dark sigil
	_ell(17, 17, 16, 16, Color("1e0e24"))
	_ell(17, 17, 14.6, 14.6, Color("3a1a40"))
	_ring(17, 17, 13.5, 1.5, Color("b04ad8"))
	var pts := []
	for k in 5:
		var a := deg_to_rad(90 + k * 72)
		pts.append(Vector2(17 + cos(a) * 11, 17 + sin(a) * 11))
	for k in 5:
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[(k + 2) % 5]
		_line(a.x, a.y, b.x, b.y, Color("e080ff"), 2)
	_ell(17, 17, 2, 2, Color("ffd0ff"))


func _spell_raise_thrall() -> void:   # a skull, its eyes lit
	_ell(17, 14, 13, 12, BONE_DARK)
	_box(10, 20, 14, 11, BONE_DARK)
	_ell(17, 13.5, 11.8, 10.8, BONE)
	_box(11, 20, 12, 10, BONE)
	_ell(12, 15.5, 3.4, 3.6, LINE)
	_ell(22, 15.5, 3.4, 3.6, LINE)
	_ell(12, 15.5, 1.3, 1.3, Color("7ef07a"))
	_ell(22, 15.5, 1.3, 1.3, Color("7ef07a"))
	_pp([17, 18.5, 19, 22.5, 15, 22.5], LINE)
	for x in [13, 16, 19]:
		_box(x, 25, 1, 5, BONE_DARK)
	_box(11, 25, 12, 1, BONE_DARK)
	_ell(11, 7, 3, 2, Color("fffaf0"))


func _spell_unweave() -> void:   # a thread, cut
	var dark := Color("5a3a9a")
	var c := Color("b48ae8")
	var lit := Color("eadcff")
	for half in [[2, 30, 13, 17], [21, 17, 32, 4]]:
		for k in 12:
			var t := k / 11.0
			var x := lerpf(half[0], half[2], t)
			var y := lerpf(half[1], half[3], t) + sin(t * TAU + half[0]) * 2.0
			_ell(x, y, 2.6, 2.6, dark)
	for half in [[2, 30, 13, 17], [21, 17, 32, 4]]:
		for k in 12:
			var t := k / 11.0
			var x := lerpf(half[0], half[2], t)
			var y := lerpf(half[1], half[3], t) + sin(t * TAU + half[0]) * 2.0
			_ell(x, y, 1.6, 1.6, c)
			_px(int(x - 0.6), int(y - 0.6), lit)
	for f in [[14, 16, 16, 12], [14, 16, 17, 15], [14, 16, 15, 19], [20, 18, 18, 22], [20, 18, 17, 19], [20, 18, 19, 15]]:
		_line(f[0], f[1], f[2], f[3], lit)
	_star(17, 25, 4, 5, 1.6, 0, Color("ffe070"))


func _spell_dispel() -> void:   # a ring, broken
	var dark := Color("2a7a8a")
	var c := Color("8fe0e8")
	var lit := Color("eaffff")
	_arc(17, 17, 15, 7, -10, 280, dark)
	_arc(17, 17, 13.8, 4.6, -4, 274, c)
	_arc(17, 17, 13.8, 1.2, 150, 250, lit)
	_pp([23, 2, 28, 0, 29, 5, 25, 6], dark)
	_pp([24, 2.8, 27.4, 1.5, 28, 4.5, 25.4, 5], c)
	_pp([30, 8, 34, 9, 32, 13], dark)
	_line(4, 24, 8, 21, dark)
	_line(5, 26, 9, 22, dark)


func _spell_lay_to_rest() -> void:   # a grave, a candle by it
	_ell(14, 30, 13, 4, EARTH_DARK)
	_ell(14, 29.5, 12, 3, Color("6a8a3a"))
	_box(5, 11, 17, 18, STONE_DARK)
	_ell(13.5, 11, 8.5, 8, STONE_DARK)
	_box(6, 11, 15, 17, STONE)
	_ell(13.5, 11, 7.5, 7, STONE)
	_pattern(STONE, STONE_LIT, func(x, y): return x < 10)
	_box(12, 8, 3, 14, STONE_DARK)
	_box(9, 11, 9, 3, STONE_DARK)
	_box(25, 21, 6, 9, WAX_DARK)
	_box(25, 21, 5, 9, WAX)
	_box(27, 18, 1, 3, LINE)
	_flame(27.5, 19, 7, 11)


func _spell_bulwark() -> void:   # a tower shield, in a ring: an aura
	_aura(Color("6a8ac0"), Color("c8dcff"), Color("2e4a7a"))
	_box(10, 7, 14, 20, Color("2e4a7a"))
	_ell(17, 7.5, 7, 2.5, Color("2e4a7a"))
	_box(11, 8, 12, 18, Color("6a8ac0"))
	_ell(17, 8, 6, 1.8, Color("6a8ac0"))
	_box(11, 8, 4, 18, Color("9ab8e8"))
	_box(16, 8, 2, 18, IRON_LIT)
	_ell(17, 17, 2.2, 2.2, IRON_DARK)


func _spell_steadfast() -> void:   # a banner, in a ring: an aura
	_aura(Color("d8b040"), Color("fff0a0"), Color("8a661c"))
	_box(10, 7, 2, 20, WOOD_DARK)
	_box(10, 7, 1, 20, WOOD_LIT)
	_ell(11, 6.5, 1.8, 1.8, BRASS)
	_pp([12, 8, 25, 8, 25, 22, 18.5, 18.5, 12, 22], RED_DARK)
	_pp([12, 9, 24, 9, 24, 20.5, 18.5, 17, 12, 20.5], RED)
	_star(18, 13.5, 5, 3.6, 1.6, -90, YELLOW)


func _spell_dread() -> void:   # a horned mask, in a ring: an aura
	_aura(Color("7a3a8a"), Color("c880e0"), Color("3a1a40"))
	_pp([11, 15, 6.5, 6.5, 8.5, 6, 13.5, 13], Color("3a2a1a"))
	_pp([23, 15, 27.5, 6.5, 25.5, 6, 20.5, 13], Color("3a2a1a"))
	_ell(17, 18, 7, 8, Color("8a7a5a"))
	_ell(17, 17.5, 6, 7, Color("d8ccb0"))
	_pp([11.5, 15, 16, 17, 14, 18.5], LINE)
	_pp([22.5, 15, 18, 17, 20, 18.5], LINE)
	_px(14, 17, RED_LIT)
	_px(20, 17, RED_LIT)
	_box(14, 22, 6, 1, Color("5a4a3a"))


func _spell_flame_edge() -> void:   # a burning blade: an enchantment
	_flame(16, 14, 8, 11)
	_flame(22, 9, 7, 9)
	_cap(10, 24, 25, 9, 2.4, STEEL_DARK)
	_pp([23.3, 7.3, 31.5, 2.5, 26.7, 10.7], STEEL_DARK)
	_cap(10, 24, 25, 9, 1.5, STEEL)
	_line(11, 22, 26, 7, STEEL_LIT)
	_cap(9, 25, 4, 30, 1.5, WOOD)
	_cap(5.5, 19.5, 14.5, 28.5, 1.7, BRASS)
	_ell(3, 31, 2.4, 2.4, BRASS)
	_rune()


func _spell_warding() -> void:   # a breastplate: an enchantment
	_pp([7, 4, 13, 7, 21, 7, 27, 4, 31, 11, 26, 16, 26, 29, 8, 29, 8, 16, 3, 11], IRON_DARK)
	_pp([8, 6, 13.5, 9, 20.5, 9, 26, 6, 29, 11, 24.5, 15, 24.5, 27.5, 9.5, 27.5, 9.5, 15, 5, 11], STEEL)
	_pattern(STEEL, STEEL_LIT, func(x, y): return x < 13)
	_line(17, 10, 17, 27, STEEL_DARK)
	_line(10, 20, 24, 20, STEEL_DARK)
	_rune()


func _spell_warmth_weave() -> void:   # a hooded cloak, a flame woven on it: an enchantment
	var dark := Color("6a2a14")
	var c := Color("b8562a")
	_ell(17, 8, 8, 7, dark)
	_pp([10, 9, 24, 9, 31, 32, 3, 32], dark)
	_ell(17, 8.5, 6.8, 5.8, c)
	_pp([11, 10, 23, 10, 29.4, 30.6, 4.6, 30.6], c)
	_ell(17, 9.5, 3.8, 3.4, LINE)
	_pattern(c, Color("d8804a"), func(x, y): return x == 9 or x == 12)
	_line(17, 13, 17, 30, dark)
	_ell(17, 14, 1.6, 1.6, BRASS)
	_flame(11, 29, 8, 12)
	_rune()


func _spell_tireless() -> void:   # an axe, a spark at it: an enchantment
	_cap(6, 31, 21, 6, 1.9, WOOD_DARK)
	_cap(6, 31, 21, 6, 1.1, WOOD)
	_line(5, 30, 20, 5, WOOD_LIT)
	_pp([16, 5, 26, 1, 31, 9, 27, 15, 19, 11], IRON_DARK)
	_pp([18, 5.5, 25.5, 2.6, 29.4, 9, 26.5, 13.2, 19.5, 10], IRON)
	_line(26, 3, 29, 9, IRON_LIT)
	_star(8, 9, 4, 7, 2.2, 0, Color("b08a10"))
	_star(8, 9, 4, 5.4, 1.6, 0, YELLOW)
	_px(8, 9, Color("ffffff"))
	_rune()


func _spell_witchfyre() -> void:   # 0.90: an open hand, a flame rising off its palm
	_flame(17, 21, 16, 21)
	_ell(17, 27, 11, 5.5, SKIN_DARK)
	_ell(17, 26.5, 9.8, 4.6, SKIN)
	for k in 4:
		var x := 9.5 + k * 5.0
		_cap(x, 25, x - 1.0 + k * 0.6, 20.5, 1.9, SKIN_DARK)
		_cap(x, 25, x - 1.0 + k * 0.6, 20.5, 1.2, SKIN)
	_cap(27.5, 28, 31, 24, 2.0, SKIN_DARK)
	_cap(27.5, 28, 31, 24, 1.3, SKIN)
	_line(10, 28, 24, 28, SKIN_LIT)
	_ell(17, 14, 2.2, 3.0, Color("fff4d0"))
