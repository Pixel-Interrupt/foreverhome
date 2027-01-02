extends RefCounted
## A tent under the stars (0.46; playtest: "Sleep took a good.. twelve seconds on the phone of
## just a black screen... add a tent under the stars placeholder animation similar to the hut
## loading animation"). Drawn as the loading picture is (view/hearth.gd): art-pixel cells on a
## sky. `t` is seconds since it came up (the campfire flickers, the stars twinkle); `p` is how
## far through the night the sleep has got, 0..1: the stars wheel about the pole star, the moon
## crosses from east to west, and the sky pales to dawn at the end. Free of scene-tree code.
## 0.63 (playtest: "the sleep screen shows a tent on green grass with a campfire, though Yara sleeps in
## her hut in deep winter"): `scene` says where the night is spent and when (main's `_night_scene`):
## {where: "tent" | "hut" | "stone" | "open", season, fire: a fire by you, falling: "snow" | "rain" | ""}.
## A hut or stone house has its window lit and no campfire; a tent or the open ground has one only
## when a fire burns by you. The ground follows the season (snow in winter, on the roof too). View only.

const GodArt := preload("res://view/god_art.gd")   # 0.88: the gods' stars and colours, for a prayer

const ART := [
	".........ll.........",
	"........lttl........",
	".......lttttl.......",
	"......lttttttl......",
	".....lttttDtttl.....",
	"....lttttDDDtttl....",
	"...lttttDDDDDtttl...",
	"..lttttDDDDDDDtttl..",
	".TTTTTTDDDDDDDTTTTT.",
	"eeeeeeeeeeeeeeeeeeee",
]
const FIRE_AT := Vector2i(21, 7)     # the campfire beside the tent, in cells from the art's top-left
const COLOURS := {
	"l": "8a5a2b", "t": "d9c49a", "T": "b89c74", "D": "3a2a20", "e": "34502a",
	"h": "b8954a", "H": "8f7038", "w": "7a5a3a", "Y": "ffc860", "s": "8f9196", "S": "5a6270",
	"b": "8a4f3a", "B": "6b3a2a", "k": "c99a72", "G": "fff2c0",
}
## 0.63: the other places a night is spent (the same 20 x 10 cells, the ground the last row).
const HUT := [
	"....................",
	"......hhhhhhhh......",
	".....hhhhhhhhhh.....",
	"....hhhhhhhhhhhh....",
	"...HHHHHHHHHHHHHH...",
	"....wwwwwwwwwwww....",
	"....wwYYwwwwDDww....",
	"....wwYYwwwwDDww....",
	"....wwwwwwwwDDww....",
	"eeeeeeeeeeeeeeeeeeee",
]
const STONE := [
	"....................",
	"......SSSSSSSS......",
	".....SSSSSSSSSS.....",
	"....SSSSSSSSSSSS....",
	"...SSSSSSSSSSSSSS...",
	"....ssssssssssss....",
	"....ssYYssssDDss....",
	"....ssYYssssDDss....",
	"....ssssssssDDss....",
	"eeeeeeeeeeeeeeeeeeee",
]
const OPEN := [
	"....................",
	"....................",
	"....................",
	"....................",
	"....................",
	"....................",
	"....................",
	".......bbbbbbbbb....",
	".....kkBbbbbbbbbb...",
	"eeeeeeeeeeeeeeeeeeee",
]
## 0.88 (playtest: "Praying should have a different skip scene to sleeping. Ideally one per god, maybe
## with their constellation in the sky"): someone kneeling before standing stones, a flame in the god's
## own colour on the lintel and between the stones ("G"), and the god's constellation (GodArt.STARS)
## large overhead, brightening as the prayer goes on. With no god, the flame is starlight and the
## sky plain. Drawn as the rest are (rects only), view only.
const PRAY := [
	"....................",
	"....................",
	"....................",
	"...........G........",
	"........SSSSSSS.....",
	".........S...S......",
	"...k.....S...S......",
	"..BBB....S.G.S......",
	"..BBBB..sSsssSs.....",
	"eeeeeeeeeeeeeeeeeeee",
]
const ARTS := {"tent": ART, "hut": HUT, "stone": STONE, "open": OPEN, "pray": PRAY}
const GROUND := {"spring": "4a7a34", "summer": "34502a", "autumn": "7a6228", "winter": "dfe6ee"}
const SNOW := Color("eef3f8")
const RAIN := Color("8fb0d0")
const FALLING := 70                  # flakes or drops in the air
const W := 20
const H := 10
const CELL := 11.0
const NIGHT := Color("0d1626")       # the sky at midnight
const DUSK := Color("1d2f45")        # the loading picture's sky (view/hearth.gd BG)
const DAWN := Color("6b5a80")        # the sky paling
const GLOW := Color("e89a5a")        # the band low in the east at dawn
const STAR := Color("f1e4cf")
const MOON := Color("f4ecd2")
const MOON_SHADOW := Color("c9bfa0")
const LOG := Color("6b3f24")
const FLAME := Color("ffb440")
const FLAME_TIP := Color("ffe08a")
const DAWN_FROM := 0.78              # the share of the night after which the sky pales
const STAR_COUNT := 60
const MOON_STEPS := 4.0              # steps the moon takes to a cell
const WHEEL := 1.1                   # radians the stars turn over the night


## The sky's colour at `p`.
static func sky(p: float) -> Color:
	if p < 0.15:
		return DUSK.lerp(NIGHT, p / 0.15)
	if p < DAWN_FROM:
		return NIGHT
	return NIGHT.lerp(DAWN, clampf((p - DAWN_FROM) / (1.0 - DAWN_FROM), 0.0, 1.0))


## Where the art's top-left sits: centred, a little below the middle (the sky above it).
static func origin(view: Vector2, cell: float) -> Vector2:
	return Vector2(floorf((view.x - (W + 4) * cell) * 0.5 / cell) * cell, floorf(view.y * 0.6 / cell) * cell)


## Draws the picture on a CanvasItem: sky, dawn's glow, stars, moon, ground, tent, campfire.
static func draw(ci, view: Vector2, t: float, p: float, cell := CELL, scene := {}) -> void:   # (a CanvasItem; the check passes a recorder)
	p = clampf(p, 0.0, 1.0)
	var where := String(scene.get("where", "tent"))
	var art: Array = ARTS.get(where, ART)
	var season := String(scene.get("season", "summer"))
	var fire: bool = bool(scene.get("fire", true)) and where in ["tent", "open"]   # (a roof's fire is its hearth: the lit window)
	var god := String(scene.get("god", "")) if where == "pray" else ""
	var god_glow := Color(String(GodArt.GLOW.get(god, "fff2c0")))
	var prog := p
	if where == "pray":
		p = 0.0   # (a prayer is no night: the sky doesn't pale to dawn; `prog` brightens the god's stars)
	var falling := String(scene.get("falling", ""))
	ci.draw_rect(Rect2(Vector2.ZERO, view), sky(p))
	var o := origin(view, cell)
	var horizon := o.y + float(H - 1) * cell
	var dawn := clampf((p - DAWN_FROM) / (1.0 - DAWN_FROM), 0.0, 1.0)
	if dawn > 0.0:   # a band of light low in the east, growing
		var bands := 6
		for i in bands:
			var a := dawn * (1.0 - float(i) / bands) * 0.55
			var hgt := cell * (2.0 + 3.0 * dawn)
			ci.draw_rect(Rect2(Vector2(0, horizon - hgt * (i + 1)), Vector2(view.x, hgt)), Color(GLOW, a * 0.5))
	# The stars wheel about a pole high in the north, fading as the sky pales.
	var pole := Vector2(view.x * 0.5, view.y * 0.12)
	var fade := (1.0 - dawn) * (0.25 if falling != "" else 1.0)   # (cloud over the stars when it snows or rains)
	for i in STAR_COUNT:
		var r := 30.0 + fposmod(float(i) * 97.31, 1.0) * view.x * 0.9 + float(i % 5) * 23.0
		var a0 := float(i) * 2.399   # golden-angle spread
		var a := a0 + p * WHEEL
		var at := pole + Vector2(cos(a), sin(a)) * r
		if at.y >= horizon - cell or at.x < 0.0 or at.x > view.x or at.y < 0.0:
			continue
		var tw := 0.6 + 0.4 * cos(t * (1.1 + 0.13 * (i % 7)) + float(i))
		var snapped := (at / cell).floor() * cell
		var big := i % 6 == 0
		ci.draw_rect(Rect2(snapped, Vector2(cell, cell) * (1.0 if big else 0.5)), Color(STAR, 0.9 * tw * fade))
	ci.draw_rect(Rect2((pole / cell).floor() * cell, Vector2(cell, cell)), Color(STAR, fade))   # the pole star stays put
	if god != "" and GodArt.STARS.has(god):
		_constellation(ci, view, t, prog, cell, god, god_glow)
	# The moon rises in the east (right), crosses high, and sets in the west (left).
	# 1.7 (moon_scene_hang): its whole way in the whole of the picture (it was down at ten elevenths of it, and
	# stood there to the end), a quarter of a cell at a time (a whole one was a step every third of a second).
	var m := p if where != "pray" else 0.08   # (a prayer: the moon low in the east, clear of the god's stars)
	var mx := lerpf(view.x * 0.92, view.x * 0.06, m)
	var my := horizon - sin(m * PI) * (horizon - view.y * 0.1) - cell * 2.0
	var mc := (Vector2(mx, my) / cell * MOON_STEPS).floor() * cell / MOON_STEPS
	var moon_a := (1.0 - dawn * 0.6) * (0.35 if falling != "" else 1.0)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if absi(dx) + absi(dy) > 3:
				continue
			var shade := MOON_SHADOW if dx - dy > 2 or (dx == 1 and dy == -1) else MOON
			ci.draw_rect(Rect2(mc + Vector2(dx, dy) * cell, Vector2(cell, cell)), Color(shade, moon_a))
	# The ground, out to the edges.
	var ground := Color(String(GROUND.get(season, COLOURS.e)))
	ci.draw_rect(Rect2(Vector2(0, horizon), Vector2(view.x, view.y - horizon)), ground.darkened(0.35 - 0.2 * dawn))
	var winter := season == "winter"
	for y in H:
		var row: String = art[y]
		for x in W:
			var ch := row[x]
			if ch == ".":
				continue
			var col := ground if ch == "e" else Color(COLOURS[ch])
			if ch == "Y":
				col = col.lerp(Color(COLOURS.w), 0.6 * dawn)   # the window's light, paling as the day comes
			elif ch == "G":   # the god's flame, flickering
				col = Color(god_glow, 0.75 + 0.25 * sin(t * 6.0 + float(x)))
				ci.draw_rect(Rect2(o + Vector2(x, y) * cell - Vector2(cell, cell) * 0.5, Vector2(cell, cell) * 2.0), Color(god_glow, 0.18))
			elif ch != "e":
				col = col.darkened(0.25 * (1.0 - dawn))   # night takes the colour out of the canvas
				if winter and (y == 0 or String(art[y - 1])[x] == ".") and ch in ["l", "t", "T", "h", "H", "S", "b"]:
					col = SNOW.darkened(0.3 * (1.0 - dawn))   # snow lying on the roof's top edge
			ci.draw_rect(Rect2(o + Vector2(x, y) * cell, Vector2(cell, cell)), col)
	if falling != "":   # snow drifting down, or rain slanting
		var snow := falling == "snow"
		for i in FALLING:
			var x0 := fposmod(float(i) * 137.508, view.x)
			var speed := (28.0 if snow else 260.0) * (0.7 + 0.3 * float(i % 5) / 4.0)
			var y0 := fposmod(float(i) * 61.7 + t * speed, horizon)
			var x1 := x0 + (sin(t * 0.8 + float(i)) * cell if snow else -y0 * 0.15)
			var at := (Vector2(fposmod(x1, view.x), y0) / cell).floor() * cell
			if snow:
				ci.draw_rect(Rect2(at, Vector2(cell, cell) * 0.5), Color(SNOW, 0.8))
			else:
				ci.draw_rect(Rect2(at, Vector2(cell * 0.25, cell * 1.5)), Color(RAIN, 0.55))
	if not fire:
		return
	# The campfire: two logs and a flame that flickers.
	var f := o + Vector2(FIRE_AT) * cell
	ci.draw_rect(Rect2(f + Vector2(-1, 1) * cell, Vector2(cell * 3, cell)), LOG)
	var flick := 0.5 + 0.5 * sin(t * 9.0) * sin(t * 5.3 + 1.0)
	ci.draw_rect(Rect2(f, Vector2(cell, cell)), FLAME)
	if flick > 0.3:
		ci.draw_rect(Rect2(f + Vector2(0, -1) * cell, Vector2(cell, cell)), FLAME_TIP)
	if flick > 0.7:
		ci.draw_rect(Rect2(f + Vector2(sign(sin(t * 3.0)), -2) * cell, Vector2(cell, cell) * 0.5), Color(FLAME_TIP, 0.7))


## 0.88: a god's constellation across the upper sky: its lines faint, its stars in the god's colour,
## all of it brighter as the prayer goes on (`p` 0..1) and gently breathing (`t`).
static func _constellation(ci, view: Vector2, t: float, p: float, cell: float, god: String, glow: Color) -> void:
	var st: Dictionary = GodArt.STARS[god]
	var gap := maxf(cell, floorf(view.x * 0.065 / cell) * cell)   # 13 points across ~ four-fifths of the width
	var mid := (Vector2(view.x * 0.5, view.y * 0.27) / cell).floor() * cell
	var lit := (0.45 + 0.55 * clampf(p, 0.0, 1.0)) * (0.88 + 0.12 * sin(t * 2.0))
	var pts := []
	for a in st.at:
		pts.append(mid + (Vector2(float(a[0]), float(a[1])) - Vector2(6, 6)) * gap)
	for j in st.join:
		var a: Vector2 = pts[int(j[0])]
		var b: Vector2 = pts[int(j[1])]
		var steps := int(maxf(absf(b.x - a.x), absf(b.y - a.y)) / (cell * 0.5))
		for k in range(2, steps - 1):
			var q := (a.lerp(b, float(k) / float(steps)) / (cell * 0.5)).floor() * (cell * 0.5)
			ci.draw_rect(Rect2(q, Vector2(cell, cell) * 0.5), Color(glow, 0.55 * lit))
	for i in pts.size():
		var c: Vector2 = pts[i]
		var h := cell * 0.5
		var big := i < 3
		var core := Color(glow.lightened(0.45), minf(1.0, lit * (1.4 if big else 1.15)))
		ci.draw_rect(Rect2(c - Vector2(h, h), Vector2(cell, cell)), core)   # the star
		var arm := Color(glow, minf(1.0, (1.0 if big else 0.7) * lit))
		var reach := 2 if big else 1
		for r in range(1, reach + 1):   # its rays, a pixel cross
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				ci.draw_rect(Rect2(c - Vector2(h, h) * 0.5 + d * h * (r + 0.5), Vector2(h, h)), Color(arm, arm.a / r))
