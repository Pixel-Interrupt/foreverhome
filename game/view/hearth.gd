extends RefCounted
## The hearth cottage (the app icon, chosen 2026-11-09) as the loading picture (0.40, piece U;
## playtest: "keep the home icon on the screen, maybe a little animation so I know it's not
## frozen"). One source for the art: tools/make_icons.gd draws the launcher icons from ART and
## COLOURS here, and the boot splash image (icons/splash.png) is `splash_image()`, the
## loading screen's first frame, so the engine's splash and the loading screen are the same
## picture and nothing flashes between them.
##
## The picture is a list of art-pixel cells (`cells(t)`): the cottage as drawn, with the
## chimney's smoke rising in puffs, the window's fire flickering and a few stars twinkling.
## At t = 0 it is exactly the still picture (0.85: without the stars, which come out with the smoke). Kept free of scene-tree code and of other
## scripts so the loading scene can show it before anything else has loaded.

const ART := [
	"...............ss...",
	"..............ssss..",
	"...............ss...",
	".............ss.....",
	".........rr.........",
	"........rrrr.cc.....",
	".......rrrrrrcc.....",
	"......rrrrrrrrc.....",
	".....rrrrrrrrrr.....",
	"....rrrrrrrrrrrr....",
	"...rrrrrrrrrrrrrr...",
	"..RRRRRRRRRRRRRRRR..",
	"....wwwwwwwwwwww....",
	"....wwgggwwwwwww....",
	"....wwgGgwwdddww....",
	"....wwgggwwdddww....",
	"....wwwwwwwdddww....",
	"....wwwwwwwdddww....",
	"....WWWWWWWdddWW....",
	".eeeeeeeeeeeeeeeeee.",
]
const COLOURS := {
	"s": "d9d2c5", "c": "6b5a4e", "r": "c98f3e", "R": "8a5a2b", "w": "e8d6b0",
	"W": "b89c74", "g": "ffb440", "G": "ffe08a", "d": "6b3f24", "e": "4a6b35",
}
const SIZE := 20                     # the art is SIZE x SIZE cells
const BG := Color("1d2f45")          # the icon's dusk; also application/boot_splash/bg_color
const STAR := Color("f1e4cf")
## Stars about the cottage, in cells from the art's top-left (the icon's own sky has a few).
const STARS := [[-7, -3], [-4, 4], [-9, 11], [24, -1], [27, 6], [23, 13], [3, -6], [12, -8]]
const CELL := 8.0                    # screen pixels a cell, in the 411 px wide viewport
const SPLASH_SCALE := 2              # icons/splash.png is the viewport at twice the size
const VIEW := Vector2(411, 888)      # display/window/size/viewport_*: what the splash image covers
const SMOKE_PERIOD := 2.4            # seconds for a puff to rise and fade
const PUFFS := 3
const FADE_IN := 0.6           # seconds over which the icon's still smoke gives way to the puffs


## The picture at `t` seconds: [[x, y, colour], ...] in cells from the art's top-left,
## stars first, then the cottage, then the smoke (drawn in that order).
static func cells(t: float) -> Array:
	var out := []
	# 0.85: the stars come out as the smoke starts (FADE_IN): the phone's own splash, shown before
	# anything of the game's, is the launcher icon's foreground alone (the cottage and its still
	# smoke, no stars), so the first frame is that and nothing pops in at the hand-over.
	var lit := clampf(t / FADE_IN, 0.0, 1.0)
	for i in STARS.size():
		var tw := 0.55 + 0.45 * cos(t * (1.3 + 0.37 * i))
		out.append([int(STARS[i][0]), int(STARS[i][1]), Color(STAR, 0.85 * tw * lit)])
	var flicker := 1.0 + 0.10 * sin(t * 7.3) + 0.06 * sin(t * 13.1) + 0.04 * sin(t * 29.0)
	for y in SIZE:
		var row: String = ART[y]
		for x in SIZE:
			var ch := row[x]
			if ch == "." or ch == "s":
				continue
			var col := Color(COLOURS[ch])
			if ch == "g" or ch == "G":   # the fire in the window
				col = Color(col.r * flicker, col.g * flicker, col.b * flicker, 1.0)
			out.append([x, y, col])
	# The icon's own smoke fades as the rising puffs fade in, so the first frames are the still
	# picture (the boot splash) and nothing jumps.
	var still := clampf(1.0 - t / FADE_IN, 0.0, 1.0)
	if still > 0.0:
		for y in 4:
			for x in SIZE:
				if ART[y][x] == "s":
					out.append([x, y, Color(Color(COLOURS.s), still)])
	for k in PUFFS:   # puffs leave the chimney top (13..14, 4) and drift up and to the right
		var life := fposmod(t / SMOKE_PERIOD + float(k) / PUFFS, 1.0)
		var px := 13 + int(floorf(life * 3.5))
		var py := 3 - int(floorf(life * 7.0))
		var a := (1.0 - life) * minf(1.0, life * 6.0) * (1.0 - still)
		if a <= 0.0:
			continue
		var c := Color(Color(COLOURS.s), a)
		out.append([px, py, c])
		if life > 0.25:
			out.append([px + 1, py, c])
		if life > 0.5:
			out.append([px, py - 1, c])
			out.append([px + 1, py - 1, c])
	return out


## Where the art's top-left sits in a view of `view` size: centred.
## 0.85 (the designer: "the static homestead icon shown first should be the first frame of the
## animated one that follows, so there's no visible jump"): the first thing on the phone is Android's
## own splash (Godot's export: the launcher icon's foreground, tools/make_icons.gd, as
## `windowSplashScreenAnimatedIcon`), which puts the icon in the middle of the screen: the art (20 of
## the foreground's 36 cells) is 160 dp of its 288 dp box, and a cell here is 8 px of the 411 px
## viewport, about a dp on the phone, so the same size. It sat a tenth of its height above the
## middle (16 px, about 42 phone pixels): the jump. Centred now, on the screen and in the splash.
static func origin(view: Vector2, cell: float) -> Vector2:
	return Vector2((view.x - SIZE * cell) * 0.5, (view.y - SIZE * cell) * 0.5)


## Draws the picture on a CanvasItem (the loading screen's `_draw`), the background first.
static func draw(ci: CanvasItem, view: Vector2, t: float, cell := CELL) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, view), BG)
	var o := origin(view, cell)
	for c in cells(t):
		ci.draw_rect(Rect2(o + Vector2(c[0], c[1]) * cell, Vector2(cell, cell)), c[2])


## The boot splash: the still picture on the background, the viewport at SPLASH_SCALE.
## Shown by the engine before the first frame (stretch mode Keep: scaled to fit the screen,
## exactly as the viewport is), then the loading screen draws the same thing over it.
static func splash_image() -> Image:
	var s := float(SPLASH_SCALE)
	var size := VIEW * s
	var img := Image.create(int(size.x), int(size.y), false, Image.FORMAT_RGBA8)
	img.fill(BG)
	var o := origin(size, CELL * s)
	var cell := int(CELL * s)
	for c in cells(0.0):
		var r := Rect2i(Vector2i(roundi(o.x + c[0] * CELL * s), roundi(o.y + c[1] * CELL * s)), Vector2i(cell, cell))
		var col: Color = c[2]
		if col.a >= 1.0:
			img.fill_rect(r, col)
		else:
			var under := Image.create(cell, cell, false, Image.FORMAT_RGBA8)
			under.fill(col)
			img.blend_rect(under, Rect2i(0, 0, cell, cell), r.position)
	return img
