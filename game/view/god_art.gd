extends RefCounted
## 0.84.1 (the designer, on the 0.85 mockups (tools/mock_godart085.gd): "definitely b" for the gods'
## cards; the constellations: "lock that in for deployment ASAP"). Each god's own card, drawn in the
## map's pixel art on a tarot theme (the Sower the Empress's wheat, the Green the Star over its pool,
## the Shield Strength's lion, the Quiet Death's white rose, the Anvil Justice's scales over an anvil,
## the Mender Temperance's two cups), its emblem in an arched night window glowing in the god's colour;
## and its constellation, the stars that glow over its shrines on the map: 3 over sticks, 5 over a
## shrine, all over a temple. Drawn once from code, cached; nothing third-party, nothing saved.
##   GodArt.card(id) 28 x 40 (`card2` the same at twice: the Follow rows, the shrine's sheet)
##   GodArt.constellation(id, level) level 1..3 (sticks, shrine, temple)

const Assets := preload("res://view/assets.gd")   # 1.4: an artist's picture in place of ours
const CW := 28
const CH := 40
const NUMERAL := {"sower": "III", "green": "XVII", "shield": "VIII", "quiet": "XIII", "anvil": "XI", "mender": "XIV"}
## The god's colour (its disc in tools/make_ui_icons.gd) and its glow (map_fx.gd GOD_GLOW).
const DISC := {"sower": "6e8a2c", "green": "2e6a3a", "shield": "8a2a24", "quiet": "3a3a6e", "anvil": "5a5a62", "mender": "4a8a8a"}
const GLOW := {"sower": "ffd860", "green": "8ee05a", "shield": "ff7a5c", "quiet": "b8c4ff", "anvil": "ffb040", "mender": "8ff0e0"}
const PAL := {"K": "2b1d14", "S": "e8b888", "s": "b07a50", "H": "6b3e1f", "h": "3a2414", "W": "f4f0e0", "w": "c8c2ac",
		"Y": "ffd84a", "y": "b08a2a", "Z": "fff6c0", "R": "d0342a", "r": "801812", "O": "f08a24", "o": "a8501a",
		"N": "8a5a2e", "n": "5e3b1f", "G": "6ac84a", "g": "2e6a2a", "B": "4a7ad0", "b": "24386a", "L": "9fd0f4",
		"T": "9a968a", "t": "5a564e", "P": "7a4a9a", "p": "4a2a6a", "X": "26222a", "x": "3e3a46", "E": "dfe3ea", "e": "7f8a96"}
const STAR := ["....Y....", ".Y..Y..Y.", "..Y.Y.Y..", "...ZYZ...", "YYYYWYYYY", "...ZYZ...", "..Y.Y.Y..", ".Y..Y..Y.", "....Y...."]
const POOL := [".bbbbbbbbbb.", "bBBLBBBBLBBb", "bBBBBLLBBBBb", "bBLLBBZBBLBb", ".bBBBBBBBBb.", "..bbbbbbbb.."]
const ANVIL := ["EEEEEEEEEEE", "..eeeeeeeee", "......eee..", ".....eeee..", "....eeeeee.", "...eeeeeeee"]
const SCALES := [".....Z.....", "YYYYYYYYYYY", "Y....Y....Y", "Y....Y....Y", "YYY..Y..YYY", ".y...Y...y.", ".....Y.....", "....yYy...."]
const CUPS_BIG := [
	"YYYYY........",
	"yZYYyW.......",
	".yYy.LW......",
	"..y...LW.....",
	".yyy...LW....",
	"........LW...",
	".........LW..",
	"..........L..",
	"........YYYYY",
	"........yZYYy",
	".........yYy.",
	"..........y..",
	".........yyy."]
const LION_HEAD := [
	"..o.ooooo.o..",
	".ooooooooooo.",
	"oooOOOOOOOooo",
	"ooOOOOOOOOOoo",
	"ooOKKOOOKKOoo",
	"ooOOOOOOOOOoo",
	"oooOOZZZOOooo",
	"ooOOZZhZZOOoo",
	".ooOZZhZZOoo.",
	".oooOZZZOooo.",
	"..oooOOOooo..",
	"...o.ooo.o..."]
const ROSE := [
	"...WWWWW...",
	"..WWwWwWW..",
	".WWwWWWwWW.",
	".WwWYYYWwW.",
	".WWWYZYWWW.",
	".WwWYYYWwW.",
	"..WWwWwWW..",
	"...WWWWW...",
	".....g.....",
	"..GG.g.....",
	".GGGgg.GG..",
	"..G..gGGGG.",
	".....g..G.."]
const SHEAF := [
	".Y...Y...Y.",
	"YyY.YyY.YyY",
	".Y...Y...Y.",
	"YyY.YyY.YyY",
	".Y...Y...Y.",
	"..g..g..g..",
	"...g.g.g...",
	"....ggg....",
	"...NNNNN...",
	"....ggg....",
	"...g.g.g...",
	"..g..g..g..",
	".g...g...g.",
	"g....g....g"]
const STARS := {
	"sower": {"at": [[6, 1], [6, 6], [6, 11], [4, 3], [8, 3], [4, 7], [8, 7], [6, 9]], "join": [[0, 3], [0, 4], [3, 1], [4, 1], [1, 5], [1, 6], [1, 7], [7, 2]]},
	"green": {"at": [[6, 0], [6, 12], [0, 6], [12, 6], [6, 6], [2, 2], [10, 10], [10, 2], [2, 10]], "join": [[0, 4], [1, 4], [2, 4], [3, 4], [5, 4], [6, 4], [7, 4], [8, 4]]},
	"shield": {"at": [[3, 3], [9, 2], [11, 6], [5, 9], [1, 6], [7, 11], [12, 10]], "join": [[0, 1], [1, 2], [0, 4], [4, 3], [3, 2], [3, 5], [2, 6]]},
	"quiet": {"at": [[6, 2], [3, 5], [9, 5], [6, 8], [6, 12], [3, 10], [9, 10]], "join": [[0, 1], [0, 2], [1, 3], [2, 3], [3, 4], [4, 5], [4, 6]]},
	"anvil": {"at": [[1, 4], [11, 4], [7, 7], [4, 11], [10, 11], [5, 7], [6, 1]], "join": [[0, 1], [1, 2], [0, 5], [5, 3], [2, 4], [3, 4], [6, 0], [6, 1]]},
	"mender": {"at": [[2, 3], [10, 9], [5, 4], [8, 6], [0, 1], [4, 1], [8, 12], [12, 12]], "join": [[4, 0], [5, 0], [0, 2], [2, 3], [3, 1], [6, 1], [7, 1]]}}
const SHOWN := [3, 5, 99]
const DIGIT := {"I": ["#", "#", "#", "#", "#"], "V": ["#.#", "#.#", "#.#", ".#.", ".#."], "X": ["#.#", "#.#", ".#.", "#.#", "#.#"]}

static var _cards := {}
static var _stars := {}


static func card(g: String) -> Texture2D:
	if not _cards.has(g):
		var made := Assets.image("god:" + g)   # 1.4
		_cards[g] = ImageTexture.create_from_image(made if made != null else card_image(g)) if DISC.has(g) else null
	return _cards[g]


static func card2(g: String) -> Texture2D:
	var key := g + ":x2"
	if not _cards.has(key):
		var tex := card(g)
		if tex == null:
			_cards[key] = null
		else:
			var img := tex.get_image()
			img.resize(CW * 2, CH * 2, Image.INTERPOLATE_NEAREST)
			_cards[key] = ImageTexture.create_from_image(img)
	return _cards[key]


## `level` 1 sticks, 2 a shrine, 3 a temple.
static func constellation(g: String, level: int) -> Texture2D:
	var key := "%s:%d" % [g, level]
	if not _stars.has(key):
		_stars[key] = ImageTexture.create_from_image(constellation_image(g, clampi(level, 1, 3) - 1)) if STARS.has(g) else null
	return _stars[key]


static func _sprite(img: Image, rows: Array, x: int, y: int) -> void:
	for j in rows.size():
		var row: String = rows[j]
		for i in row.length():
			var ch := row[i]
			if ch == ".":
				continue
			var px := x + i
			var py := y + j
			if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
				img.set_pixel(px, py, Color(String(PAL.get(ch, "ff00ff"))))


## A dark line round everything drawn on `layer` (the item icons' look), then `layer` over `img`.
static func _outlined_onto(img: Image, layer: Image) -> void:
	var w := layer.get_width()
	var h := layer.get_height()
	var o := layer.duplicate() as Image
	for y in h:
		for x in w:
			if layer.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and layer.get_pixel(q.x, q.y).a > 0.0:
					o.set_pixel(x, y, Color("2b1d14"))
					break
	img.blend_rect(o, Rect2i(0, 0, w, h), Vector2i.ZERO)


static func _numeral(img: Image, s: String, y: int) -> void:
	var w := 0
	for ch in s:
		w += String((DIGIT[ch] as Array)[0]).length() + 1
	var at := 4 + (20 - (w - 1)) / 2
	for ch in s:
		var g: Array = DIGIT[ch]
		for j in g.size():
			var row: String = g[j]
			for i in row.length():
				if row[i] == "#":
					img.set_pixel(at + i, y + j, Color("5a3a1c"))
		at += String(g[0]).length() + 1


## The card: a frame in the god's colour, a gilt trim, the numeral on parchment, and the emblem in
## an arched night window, its glow dithered in the god's colour.
static func card_image(g: String) -> Image:
	var img := Image.create(CW, CH, false, Image.FORMAT_RGBA8)
	var col := Color(String(DISC[g]))
	img.fill_rect(Rect2i(0, 0, CW, CH), Color("2b1d14"))
	img.fill_rect(Rect2i(1, 1, CW - 2, CH - 2), col.darkened(0.35))
	img.fill_rect(Rect2i(2, 2, CW - 4, CH - 4), col)
	img.fill_rect(Rect2i(3, 3, CW - 6, CH - 6), Color("d9b64e"))
	img.fill_rect(Rect2i(4, 4, 20, 7), Color("f0e2b8"))
	_numeral(img, String(NUMERAL[g]), 5)
	img.fill_rect(Rect2i(4, 11, 20, 1), Color("a8862e"))
	var pic := Image.create(20, 24, false, Image.FORMAT_RGBA8)
	var glow := Color(String(GLOW[g]))
	var wall := col.darkened(0.55)
	var night := Color("16182c")
	pic.fill(wall)
	var inside := {}
	for y in range(1, 23):
		for x in range(2, 18):
			if y < 9 and Vector2(x - 9.5, y - 9).length() > 8.2:
				continue
			inside[Vector2i(x, y)] = true
			var c := night.lerp(Color("2a2e50"), float(y) / 23.0)
			var d := Vector2(x - 9.5, y - 12).length()
			if d < 7.5 and (d < 4.5 or (x + y) % 2 == 0):
				c = c.lerp(glow, 0.35 if d < 4.5 else 0.2)
			pic.set_pixel(x, y, c)
	for p in [Vector2i(4, 5), Vector2i(15, 4), Vector2i(3, 18), Vector2i(16, 20), Vector2i(14, 2)]:
		pic.set_pixel(p.x, p.y, Color("f4f0e0"))
	# the arch's gilt edge
	for y in 23:
		for x in 20:
			if inside.has(Vector2i(x, y)):
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if inside.has(Vector2i(x, y) + d):
					pic.set_pixel(x, y, Color("a8862e"))
					break
	var fg := Image.create(20, 24, false, Image.FORMAT_RGBA8)
	match g:
		"sower":
			_sprite(fg, SHEAF, 4, 5)
		"green":
			_sprite(fg, STAR, 5, 3)
			_sprite(fg, POOL.slice(0, 5), 4, 15)
		"shield":
			_sprite(fg, LION_HEAD, 3, 6)
		"quiet":
			_sprite(fg, ROSE, 4, 5)
		"anvil":
			_sprite(fg, SCALES, 4, 4)
			_sprite(fg, ANVIL, 4, 15)
		"mender":
			_sprite(fg, CUPS_BIG, 3, 6)
	_outlined_onto(pic, fg)
	img.blit_rect(pic, Rect2i(0, 0, 20, 24), Vector2i(4, 12))
	for p in [Vector2i(2, 2), Vector2i(CW - 3, 2), Vector2i(2, CH - 3), Vector2i(CW - 3, CH - 3)]:
		img.set_pixel(p.x, p.y, Color("ffd84a"))
	return img


## The constellation of `g` at `lv` (0 sticks, 1 shrine, 2 temple): faint lines in the god's glow,
## then the stars (a white core in a cross of the glow; the first three the brightest), and a faint
## dark halo round each so they read on bright grass by day. The temple's is a third larger.
static func constellation_image(g: String, lv: int) -> Image:
	var k := 1.0 if lv < 2 else 1.35
	var s: Dictionary = STARS[g]
	var n := mini(int(SHOWN[lv]), (s.at as Array).size())
	var size := int(ceil(13 * k)) + 4
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var glow := Color(String(GLOW[g]))
	var pts := []
	for i in n:
		var p: Array = s.at[i]
		pts.append(Vector2i(int(round(p[0] * k)) + 2, int(round(p[1] * k)) + 2))
	for j in s.join:
		if int(j[0]) >= n or int(j[1]) >= n:
			continue
		var a: Vector2i = pts[int(j[0])]
		var b: Vector2i = pts[int(j[1])]
		var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
		for t in range(1, steps):
			var q := Vector2(a).lerp(Vector2(b), float(t) / float(steps))
			var qi := Vector2i(int(round(q.x)), int(round(q.y)))
			if (qi - a).length() < 1.5 or (qi - b).length() < 1.5:
				continue
			img.set_pixel(qi.x, qi.y, Color(glow, 0.32 + 0.08 * lv))
	for i in pts.size():
		var p: Vector2i = pts[i]
		var bright := i < 3
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			img.set_pixel(q.x, q.y, Color(glow, 0.85 if bright else 0.5))
		if bright and lv == 2:
			for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
				var q: Vector2i = p + d
				if q.x >= 0 and q.y >= 0 and q.x < size and q.y < size:
					img.set_pixel(q.x, q.y, Color(glow, 0.3))
		img.set_pixel(p.x, p.y, Color("fffbe8") if bright else glow.lightened(0.5))
	var halo := img.duplicate() as Image
	for p in pts:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var q: Vector2i = p + Vector2i(dx, dy)
				if absi(dx) + absi(dy) > 2 or q.x < 0 or q.y < 0 or q.x >= size or q.y >= size:
					continue
				if img.get_pixel(q.x, q.y).a < 0.6:
					halo.set_pixel(q.x, q.y, Color(0.08, 0.06, 0.12, 0.26).blend(img.get_pixel(q.x, q.y)))
	return halo
