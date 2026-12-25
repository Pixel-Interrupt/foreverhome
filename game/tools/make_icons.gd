extends SceneTree
## Draws the pixel-art app icon: Android adaptive layers (foreground, background,
## monochrome for themed icons), the legacy 192 px icon and the project icon.
##   godot --headless --path game --script res://tools/make_icons.gd -- --concept hearth
##   godot --headless --path game --script res://tools/make_icons.gd -- --preview /abs/dir
##   godot --headless --path game --script res://tools/make_icons.gd -- --splash
## --splash writes only icons/splash.png, the boot splash (view/hearth.gd's still picture);
## --concept hearth writes it too.
## --concept writes icons/ and icon.png; --preview writes every concept's layers plus
## mock-ups (full colour, and themed in two system colours) for choosing between them.
##
## Adaptive icons are 108 dp (432 px here); launchers mask them to shapes no smaller than
## the central 66 dp circle, so the art (20 x 20 pixels at 12 px each = 240 px) sits well
## inside it. The monochrome layer is the art's silhouette, with the lit window and door
## cut out so it still reads as a home at small sizes.

const Args := preload("res://tools/args.gd")
const Hearth := preload("res://view/hearth.gd")

const CELL := 12          # screen pixels per art pixel on the 432 px canvas
const GRID := 36          # 432 / 12
const ART := 20           # art is 20 x 20, centred
const OFF := (GRID - ART) / 2

const CONCEPTS := {
	"hearth": {
		"title": "Hearth cottage",
		"art": Hearth.ART,       # 0.40: one source with the loading screen (view/hearth.gd)
		"colours": Hearth.COLOURS,
		"holes": "gGd",      # cut out of the monochrome silhouette
		"mono_skip": "e",    # left out of the monochrome layer
		"bg": ["1d2f45", "2b3d4f"],
		"stars": [[8, 7], [11, 9], [26, 8], [6, 14], [29, 13], [23, 6]],
	},
	"flame": {
		"title": "Flame in the house",
		"art": [
			"....................",
			".........oo.........",
			"........oooo........",
			".......oo..oo.......",
			"......oo....oo......",
			".....oo......oo.....",
			"....oo........oo....",
			"...oo..........oo...",
			"..oo............oo..",
			".oooo..........oooo.",
			"...oo.....F....oo...",
			"...oo....FF....oo...",
			"...oo...FFfF...oo...",
			"...oo..FFffF...oo...",
			"...oo..FfyfFF..oo...",
			"...oo..FfyyfF..oo...",
			"...oo..FfyyfF..oo...",
			"...oo...FffF...oo...",
			"...oo.LLLLLLL..oo...",
			"..oooooooooooooooo..",
		],
		"colours": {"o": "f1e4cf", "F": "e2572b", "f": "f59a2f", "y": "ffe08a", "L": "7a4a2a"},
		"holes": "y",
		"mono_skip": "",
		"bg": ["2a1d17", "3a2a20"],
		"stars": [],
	},
	"winter": {
		"title": "Snowbound cottage",
		"art": [
			"....................",
			"..mmm...............",
			".mmm................",
			".mm.................",
			".mmm................",
			"..mmm............n..",
			"...........c....ppp.",
			"...........c...ppppp",
			"........nnnc....ppp.",
			"......nnnnnnn..ppppp",
			".pp..nnnnnnnnn..ppp.",
			"pppp.RRRRRRRRR.ppppp",
			".pp..wwwwwwwww..ppp.",
			"pppp.wwggwwwww.ppppp",
			"pppp.wwggwwwww.ppppp",
			".tt..wwwwwddww...t..",
			".tt..wwwwwddww...t..",
			".tt..wwwwwddww...t..",
			".tt..WWWWWddWW...t..",
			"nnnnnnnnnnnnnnnnnnnn",
		],
		"colours": {
			"m": "f1e4cf", "n": "eef3f7", "c": "6b5a4e", "R": "5a3a22", "w": "b98a5e",
			"W": "8a6240", "g": "ffb440", "d": "5a3420", "p": "2f5e44", "t": "5a3a22",
		},
		"holes": "gd",
		"mono_skip": "",
		"bg": ["16243a", "22334d"],
		"stars": [[12, 6], [20, 9], [24, 7], [8, 15], [28, 12]],
	},
}


func _initialize() -> void:
	var args := Args.parse()
	if args.has("splash"):
		_splash()
	elif args.has("preview"):
		_preview(args.preview)
	elif args.has("concept") and CONCEPTS.has(args.concept):
		_install(args.concept)
	else:
		print("use --concept <%s> or --preview /abs/dir" % "|".join(CONCEPTS.keys()))
		quit(2)
		return
	quit(0)


func _install(name: String) -> void:
	var c: Dictionary = CONCEPTS[name]
	var dir := ProjectSettings.globalize_path("res://icons")
	DirAccess.make_dir_recursive_absolute(dir)
	foreground(c).save_png(dir.path_join("adaptive_fg_432.png"))
	background(c).save_png(dir.path_join("adaptive_bg_432.png"))
	monochrome(c).save_png(dir.path_join("adaptive_mono_432.png"))
	legacy(c, 192).save_png(dir.path_join("icon_192.png"))
	legacy(c, 256).save_png(ProjectSettings.globalize_path("res://icon.png"))
	if name == "hearth":
		_splash()
	print("installed concept %s" % name)


## The boot splash: the loading screen's first frame (application/boot_splash/image).
func _splash() -> void:
	var path := ProjectSettings.globalize_path("res://icons/splash.png")
	Hearth.splash_image().save_png(path)
	print("wrote %s" % path)


func _preview(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for name in CONCEPTS:
		var c: Dictionary = CONCEPTS[name]
		var fg := foreground(c)
		var bg := background(c)
		var mono := monochrome(c)
		fg.save_png(dir.path_join(name + "_fg.png"))
		bg.save_png(dir.path_join(name + "_bg.png"))
		mono.save_png(dir.path_join(name + "_mono.png"))
		var full := bg.duplicate()
		full.blend_rect(fg, Rect2i(0, 0, 432, 432), Vector2i.ZERO)
		full.save_png(dir.path_join(name + "_full.png"))
		# Themed icons: the launcher paints the monochrome layer in one system colour on another.
		for t in [["themed_light", "dfe6d2", "36452c"], ["themed_dark", "2c3327", "c9d8b5"]]:
			full = _flat(Color(t[1]))
			var tinted := mono.duplicate()
			_tint(tinted, Color(t[2]))
			full.blend_rect(tinted, Rect2i(0, 0, 432, 432), Vector2i.ZERO)
			full.save_png(dir.path_join("%s_%s.png" % [name, t[0]]))
	print("previews in %s" % dir)


static func foreground(c: Dictionary) -> Image:
	var img := Image.create(432, 432, false, Image.FORMAT_RGBA8)
	_draw_art(img, c, OFF, CELL, false)
	return img


static func monochrome(c: Dictionary) -> Image:
	var img := Image.create(432, 432, false, Image.FORMAT_RGBA8)
	_draw_art(img, c, OFF, CELL, true)
	return img


static func background(c: Dictionary) -> Image:
	var img := _flat(Color(c.bg[0]))
	# A pixel-art dusk: two bands, the lower one lighter, then a few stars.
	img.fill_rect(Rect2i(0, 432 / 2, 432, 432 / 2), Color(c.bg[1]))
	for s in c.stars:
		img.fill_rect(Rect2i(s[0] * CELL + CELL / 3, s[1] * CELL + CELL / 3, CELL / 3, CELL / 3), Color("f1e4cf"))
	return img


## The pre-adaptive square icon: background with the art scaled to fill most of it.
static func legacy(c: Dictionary, px: int) -> Image:
	var cell := int(px * 0.85) / ART
	var off := (px - cell * ART) / 2
	var img := _flat(Color(c.bg[0]), px)
	img.fill_rect(Rect2i(0, px / 2, px, px - px / 2), Color(c.bg[1]))
	var art := Image.create(px, px, false, Image.FORMAT_RGBA8)
	for y in ART:
		for x in ART:
			var ch: String = c.art[y][x]
			if c.colours.has(ch):
				art.fill_rect(Rect2i(off + x * cell, off + y * cell, cell, cell), Color(c.colours[ch]))
	img.blend_rect(art, Rect2i(0, 0, px, px), Vector2i.ZERO)
	return img


static func _draw_art(img: Image, c: Dictionary, off: int, cell: int, mono: bool) -> void:
	for y in ART:
		var row: String = c.art[y]
		for x in ART:
			var ch := row[x]
			if not c.colours.has(ch):
				continue
			if mono and (ch in c.holes or ch in c.mono_skip):
				continue
			var col := Color.WHITE if mono else Color(c.colours[ch])
			img.fill_rect(Rect2i((off + x) * cell, (off + y) * cell, cell, cell), col)


static func _flat(col: Color, px := 432) -> Image:
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	img.fill(col)
	return img


static func _tint(img: Image, col: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var a := img.get_pixel(x, y).a
			if a > 0.0:
				img.set_pixel(x, y, Color(col, a))
