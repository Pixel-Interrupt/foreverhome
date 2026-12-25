extends SceneTree
## 0.85 (the designer, on the gods' buttons: "not pixel art enough, doesn't match vibe. make our own on
## that theme - empress etc. use glowing constellations for icons above shrines"): MOCKUPS only, nothing
## wired in. Each god's own card in the map's pixel art (tarot themes: the Sower the Empress, the Green
## the Star, the Shield Strength, the Quiet Death, the Anvil Justice, the Mender Temperance), in two
## styles, and each god's constellation over its shrine at the three levels.
##   godot --headless --path game --script res://tools/mock_godart085.gd -- --out /abs/build/logs/godart085
## Writes cards_A.png (scenes), cards_B.png (emblems), constellations.png. A look, not a check.

const TileArt := preload("res://view/tile_art.gd")
const Defs := preload("res://sim/defs/defs.gd")
const Args := preload("res://tools/args.gd")

const T := 16
const BG := Color("272822")
const CW := 28   # a card, in art pixels (the map's: drawn at 2x on the phone)
const CH := 40
const GODS := ["sower", "green", "shield", "quiet", "anvil", "mender"]
const LABEL := {"sower": "THE SOWER", "green": "THE GREEN", "shield": "THE SHIELD", "quiet": "THE QUIET", "anvil": "THE ANVIL", "mender": "THE MENDER"}
const OF := {"sower": "HEARTH AND HARVEST", "green": "THE WILD", "shield": "WAR", "quiet": "THE DEAD AND THE LAND", "anvil": "THE FORGE AND OATHS", "mender": "HEALING"}
const NUMERAL := {"sower": "III", "green": "XVII", "shield": "VIII", "quiet": "XIII", "anvil": "XI", "mender": "XIV"}
## The god's colour (its disc in make_ui_icons.gd) and its glow (map_fx.gd GOD_GLOW).
const DISC := {"sower": "6e8a2c", "green": "2e6a3a", "shield": "8a2a24", "quiet": "3a3a6e", "anvil": "5a5a62", "mender": "4a8a8a"}
const GLOW := {"sower": "ffd860", "green": "8ee05a", "shield": "ff7a5c", "quiet": "b8c4ff", "anvil": "ffb040", "mender": "8ff0e0"}

const PAL := {"K": "2b1d14", "S": "e8b888", "s": "b07a50", "H": "6b3e1f", "h": "3a2414", "W": "f4f0e0", "w": "c8c2ac",
		"Y": "ffd84a", "y": "b08a2a", "Z": "fff6c0", "R": "d0342a", "r": "801812", "O": "f08a24", "o": "a8501a",
		"N": "8a5a2e", "n": "5e3b1f", "G": "6ac84a", "g": "2e6a2a", "B": "4a7ad0", "b": "24386a", "L": "9fd0f4",
		"T": "9a968a", "t": "5a564e", "P": "7a4a9a", "p": "4a2a6a", "X": "26222a", "x": "3e3a46", "E": "dfe3ea", "e": "7f8a96"}

# --- sprites: a letter a pixel ('.' clear), PAL's colours unless the card swaps them ------------------

const FIGURE := [   # a robed figure, front on: C/c the robe, H the hair, S/s skin, K the eyes
	"..HHHHH..",
	".HSSSSSH.",
	".HSKSKSH.",
	".HSSSSSH.",
	".HHSsSHH.",
	"..CCSCC..",
	"CCCCCCCCC",
	"CCCCcCCCC",
	"CCCCcCCCC",
	".CCCcCCC.",
	".CCCcCCC.",
	".CCcCcCC.",
	"CCCcCcCCC",
	"CCcCCCcCC",
	"CccCCCccC",
	"ccccccccc"]
const CROWN := ["Y.Y.Y", "YYYYY"]
const LEMNISCATE := [".YY.YY.", "Y..Y..Y", ".YY.YY."]
const SCEPTRE := [".Z.", "ZYZ", ".Z.", ".y.", ".y.", ".y.", ".y.", ".y.", ".y.", ".y.", ".y."]
const STALK := [".Y.", "YyY", ".Y.", "YyY", ".Y.", ".g.", ".g.", ".g."]
const STAR := ["....Y....", ".Y..Y..Y.", "..Y.Y.Y..", "...ZYZ...", "YYYYWYYYY", "...ZYZ...", "..Y.Y.Y..", ".Y..Y..Y.", "....Y...."]
const TREE := ["..gGGg...", ".gGGGGGg.", "gGGgGGGGg", "gGGGGgGGg", "gGgGGGGGg", ".gGGGgGg.", "..ggNgg..", "....N....", "....N....", "....N....", "...nNn..."]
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
const POOL := [".bbbbbbbbbb.", "bBBLBBBBLBBb", "bBBBBLLBBBBb", "bBLLBBZBBLBb", ".bBBBBBBBBb.", "..bbbbbbbb.."]
const REEDS := ["G.G", "g.G", "gGg", ".g.", ".g."]
const LION := [
	".ooooooo.....",
	"ooOOOOOoo....",
	"oOKOOOKOo....",
	"oOOOOOOOo...o",
	"oOOOrOOOo...o",
	"ooOrrrOoo..o.",
	".oooOooOOOOo.",
	"...OOOOOOOOO.",
	"...OOOOOOOOO.",
	"...OoOOOOoOO.",
	"...O.O..O.O.."]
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
const BANNER := ["Y......", "NXXXXXX", "NXXWWXX", "NXWYYWX", "NXXWWXX", "NXXXXXX", "NX.X.X.", "N......", "N......", "N......", "N......", "N......", "N......", "N......"]
const TOWER := ["T.T.T", "TTTTT", "TtTTT", "TTTtT", "TtTTT", "TTTTT", "TTtTT", "TTTTT"]
const ANVIL := ["EEEEEEEEEEE", "..eeeeeeeee", "......eee..", ".....eeee..", "....eeeeee.", "...eeeeeeee"]
const HAMMER := ["eEe....", "eEeNNNN", "eEe...."]
const SCALES := [".....Z.....", "YYYYYYYYYYY", "Y....Y....Y", "Y....Y....Y", "YYY..Y..YYY", ".y...Y...y.", ".....Y.....", "....yYy...."]
const SWORD := [".E.", ".E.", ".E.", ".E.", ".E.", ".E.", "YYY", ".n.", ".Y."]
const PILLAR := ["TTT", ".T.", ".T.", ".t.", ".T.", ".T.", ".t.", ".T.", ".T.", ".t.", ".T.", ".T.", ".T.", ".T.", "TTT"]
const CUPS := [
	"YYYY........",
	"yYYyL.......",
	".yy..L......",
	".y....L.....",
	"YYY....L....",
	"........L...",
	".........L..",
	"........YYYY",
	"........yYYy",
	".........yy.",
	"........yyyy"]
const WINGS := ["WW...........WW", "WWW.........WWW", "wWWW.......WWWw", "wwWWW.....WWWww", ".wwWW.....WWww.", "..wwW.....Www..", "...ww.....ww..."]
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
const HAND := ["S"]

# --- the 3x5 letters for the mock button and the numerals ---------------------------------------------

const GLYPH := {
	"A": [".#.", "#.#", "###", "#.#", "#.#"], "B": ["##.", "#.#", "##.", "#.#", "##."], "C": [".##", "#..", "#..", "#..", ".##"],
	"D": ["##.", "#.#", "#.#", "#.#", "##."], "E": ["###", "#..", "##.", "#..", "###"], "F": ["###", "#..", "##.", "#..", "#.."],
	"G": [".##", "#..", "#.#", "#.#", ".##"], "H": ["#.#", "#.#", "###", "#.#", "#.#"], "I": ["#", "#", "#", "#", "#"],
	"K": ["#.#", "#.#", "##.", "#.#", "#.#"], "L": ["#..", "#..", "#..", "#..", "###"], "M": ["#...#", "##.##", "#.#.#", "#...#", "#...#"],
	"N": ["#..#", "##.#", "#.##", "#..#", "#..#"], "O": [".#.", "#.#", "#.#", "#.#", ".#."], "P": ["##.", "#.#", "##.", "#..", "#.."],
	"R": ["##.", "#.#", "##.", "#.#", "#.#"], "S": [".##", "#..", ".#.", "..#", "##."], "T": ["###", ".#.", ".#.", ".#.", ".#."],
	"U": ["#.#", "#.#", "#.#", "#.#", "###"], "V": ["#.#", "#.#", "#.#", ".#.", ".#."], "W": ["#...#", "#...#", "#.#.#", "##.##", "#...#"],
	"X": ["#.#", "#.#", ".#.", "#.#", "#.#"], "Q": [".#.", "#.#", "#.#", "#.#", ".##"], "Y": ["#.#", "#.#", ".#.", ".#.", ".#."], " ": ["..", "..", "..", "..", ".."]}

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
	for style in ["A", "B"]:
		var cards := []
		for g in GODS:
			cards.append(card(g, style))
		_save(_sheet(cards, style), out.path_join("cards_%s.png" % style))
	_save(_constellations(), out.path_join("constellations.png"))
	quit(0)


func _save(img: Image, path: String) -> void:
	img.save_png(path)
	print("wrote " + path)


# --- drawing -----------------------------------------------------------------------------------------

func _c(hex: String) -> Color:
	return Color(hex)


## `rows` onto `img` at (x, y), letters through PAL and `swap` (a letter -> another letter or a hex).
func _sprite(img: Image, rows: Array, x: int, y: int, swap := {}) -> void:
	for j in rows.size():
		var row: String = rows[j]
		for i in row.length():
			var ch := row[i]
			if ch == ".":
				continue
			var key: String = String(swap.get(ch, ch))
			var hex: String = PAL.get(key, key)
			var px := x + i
			var py := y + j
			if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
				img.set_pixel(px, py, Color(hex))


## A dark line round everything drawn on `layer` (the item icons' look), then `layer` over `img`.
func _outlined_onto(img: Image, layer: Image, line := Color("2b1d14")) -> void:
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
					o.set_pixel(x, y, line)
					break
	img.blend_rect(o, Rect2i(0, 0, w, h), Vector2i.ZERO)


func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), c)


## A vertical blend from `top` to `bottom` over rows y0..y1, in bands of two rows (pixel art: no smooth ramp).
func _sky(img: Image, x0: int, x1: int, y0: int, y1: int, top: Color, bottom: Color) -> void:
	var n := maxi(1, (y1 - y0) / 2)
	for y in range(y0, y1 + 1):
		var k := float(mini((y - y0) / 2, n)) / float(n)
		var c := top.lerp(bottom, k)
		for x in range(x0, x1 + 1):
			img.set_pixel(x, y, c)


## A half-disc sun on the horizon at (cx, hy), radius r, with a ring of rays.
func _sun(img: Image, cx: int, hy: int, r: int, c: Color, rim: Color) -> void:
	for y in range(hy - r - 2, hy + 1):
		for x in range(cx - r - 2, cx + r + 3):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var d := Vector2(x - cx, y - hy).length()
			if d <= r:
				img.set_pixel(x, y, c)
			elif d <= r + 1.5 and (x + y) % 2 == 0:
				img.set_pixel(x, y, rim)


func _text(img: Image, s: String, x: int, y: int, c: Color, k := 1) -> int:
	var at := x
	for ch in s:
		var g: Array = GLYPH.get(ch, GLYPH[" "])
		for j in g.size():
			var row: String = g[j]
			for i in row.length():
				if row[i] == "#":
					img.fill_rect(Rect2i(at + i * k, y + j * k, k, k), c)
		at += (String(g[0]).length() + 1) * k
	return at


func _text_w(s: String, k := 1) -> int:
	var w := 0
	for ch in s:
		w += (String((GLYPH.get(ch, GLYPH[" "]) as Array)[0]).length() + 1) * k
	return w - k


# --- the cards ------------------------------------------------------------------------------------

## A god's card, CW x CH: frame in the god's colour, a gilt trim, the numeral on parchment at the
## top, and the scene (A) or the emblem in an arched night window (B) inside.
func card(g: String, style: String) -> Image:
	var img := Image.create(CW, CH, false, Image.FORMAT_RGBA8)
	var col := _c(DISC[g])
	_rect(img, 0, 0, CW, CH, Color("2b1d14"))
	_rect(img, 1, 1, CW - 2, CH - 2, col.darkened(0.35))
	_rect(img, 2, 2, CW - 4, CH - 4, col)
	_rect(img, 3, 3, CW - 6, CH - 6, Color("d9b64e"))
	# the interior: x 4..23, y 4..35; the numeral's parchment rows 4..10, the picture 12..35
	_rect(img, 4, 4, 20, 7, Color("f0e2b8"))
	var nw := _text_w(NUMERAL[g])
	_text(img, NUMERAL[g], 4 + (20 - nw) / 2, 5, Color("5a3a1c"))
	_rect(img, 4, 11, 20, 1, Color("a8862e"))
	var pic := Image.create(20, 24, false, Image.FORMAT_RGBA8)
	if style == "A":
		_scene(pic, g)
	else:
		_emblem(pic, g)
	img.blit_rect(pic, Rect2i(0, 0, 20, 24), Vector2i(4, 12))
	# corner studs on the frame
	for p in [Vector2i(2, 2), Vector2i(CW - 3, 2), Vector2i(2, CH - 3), Vector2i(CW - 3, CH - 3)]:
		img.set_pixel(p.x, p.y, Color("ffd84a"))
	return img


## Style A: the tarot scene, 20 x 24.
func _scene(pic: Image, g: String) -> void:
	var fg := Image.create(20, 24, false, Image.FORMAT_RGBA8)
	match g:
		"sower":   # the Empress: crowned, a sceptre, wheat at her feet, a gold sky over the fields
			_sky(pic, 0, 19, 0, 15, _c("e8a83a"), _c("fbe39a"))
			_sky(pic, 0, 19, 16, 23, _c("7a9a34"), _c("5a7424"))
			for y in [17, 19, 21, 23]:
				for x in 20:
					if (x + y) % 3 == 0:
						pic.set_pixel(x, y, _c("6e8a2c"))
			_sprite(fg, FIGURE, 6, 3, {"C": "W", "c": "R"})
			_sprite(fg, CROWN, 8, 1)
			_sprite(fg, SCEPTRE, 2, 4)
			_sprite(fg, HAND, 4, 10)
			for x in [0, 3, 14, 17]:
				_sprite(fg, STALK, x, 16)
		"green":   # the Star: the great star over a pool, a tree and reeds, the night sky
			_sky(pic, 0, 19, 0, 15, _c("141a3c"), _c("2c4470"))
			_sky(pic, 0, 19, 16, 23, _c("2e5a2a"), _c("234a22"))
			for p in [Vector2i(1, 1), Vector2i(17, 2), Vector2i(3, 6), Vector2i(15, 8), Vector2i(18, 11), Vector2i(7, 10), Vector2i(12, 12)]:
				pic.set_pixel(p.x, p.y, _c("f4f0e0"))
			_sprite(fg, STAR, 6, 1)
			_sprite(fg, TREE, -1, 5)
			_sprite(fg, POOL, 5, 16)
			_sprite(fg, REEDS, 17, 14)
		"shield":   # Strength: a woman in white closes the lion's jaws gently, the sign of always over her
			_sky(pic, 0, 19, 0, 15, _c("8cc4ec"), _c("d8f0ff"))
			_sky(pic, 0, 19, 16, 23, _c("6ab04a"), _c("4a8a34"))
			_sprite(pic, ["...gg......gg.......", "..gGGg....gGGGg..gg.", ".gGGGGg..gGGGGGggGGg"], 0, 13)
			_sprite(fg, LEMNISCATE, 0, 1)
			_sprite(fg, FIGURE, -1, 5, {"C": "W", "c": "w"})
			_sprite(fg, ["R.G.R"], 1, 12)
			_sprite(fg, LION, 7, 10)
			_sprite(fg, HAND, 8, 11)
		"quiet":   # Death: the hooded rider's banner, the white rose, the sun rising between two towers
			_sky(pic, 0, 19, 0, 15, _c("2a2a50"), _c("8a6a8a"))
			_sun(pic, 14, 15, 3, _c("ffd890"), _c("f0a070"))
			_sprite(pic, TOWER, 9, 8)
			_sprite(pic, TOWER, 17, 9)
			_sky(pic, 0, 19, 16, 23, _c("3e5a34"), _c("2a4024"))
			_sprite(pic, ["..gGGGGg............", ".gGGGGGGGg..........", "gGGGGGGGGGGg........"], 0, 15)
			_sprite(fg, FIGURE, 1, 6, {"H": "X", "S": "W", "s": "w", "K": "X", "C": "X", "c": "x"})
			_sprite(fg, BANNER, 10, 2)
			_sprite(fg, ["W", "Y"], 10, 13)
		"anvil":   # Justice: between two pillars, a sword raised and the scales, an anvil at her feet
			_sky(pic, 0, 19, 0, 23, _c("4a3a5a"), _c("2e2a36"))
			_sprite(pic, ["PPPPPPPPPPPPPPPPPPPP", "pPpPpPpPpPpPpPpPpPpP"], 0, 0)
			_sprite(pic, PILLAR, 0, 2)
			_sprite(pic, PILLAR, 17, 2)
			_sky(pic, 0, 19, 17, 23, _c("6a6458"), _c("4a463e"))
			_sprite(fg, FIGURE, 6, 4, {"C": "R", "c": "r"})
			_sprite(fg, CROWN, 8, 2)
			_sprite(fg, SWORD, 3, 1)
			_sprite(fg, HAND, 5, 10)
			_sprite(fg, SCALES, 11, 7)
			_sprite(fg, ["O.O", ".Y."], 4, 19)
			_sprite(fg, ANVIL, 4, 18)
		"mender":   # Temperance: the winged one pours water cup to cup, one foot in the pool
			_sky(pic, 0, 19, 0, 15, _c("7ad8d0"), _c("e0fff8"))
			_sun(pic, 16, 15, 2, _c("fff0a0"), _c("ffd860"))
			_sky(pic, 0, 19, 16, 23, _c("5aa060"), _c("3e7a44"))
			_sprite(pic, ["..............YY....", "...........YYY......", "........YYY........."], 0, 16)
			_sprite(fg, WINGS, 2, 2)
			_sprite(fg, FIGURE, 5, 3, {"C": "W", "c": "w", "H": "Y"})
			_sprite(fg, ["O", "OO", "O"], 9, 9)
			_sprite(fg, CUPS, 4, 9)
			_sprite(fg, POOL.slice(0, 4), 0, 20)
	_outlined_onto(pic, fg)


## Style B: the god's emblem in an arched night window, glowing in its colour, 20 x 24.
func _emblem(pic: Image, g: String) -> void:
	var glow := _c(GLOW[g])
	var night := _c("16182c")
	_rect(pic, 0, 0, 20, 24, _c(DISC[g]).darkened(0.55))
	# the arch: a window x 2..17, round-topped from y 1, square below
	for y in range(1, 23):
		for x in range(2, 18):
			var inside := true
			if y < 9:
				inside = Vector2(x - 9.5, y - 9).length() <= 8.2
			if inside:
				var c := night.lerp(_c("2a2e50"), float(y) / 23.0)
				var d := Vector2(x - 9.5, y - 12).length()
				if d < 7.5:   # the glow, dithered: solid near the middle, a chequer further out
					if d < 4.5 or (x + y) % 2 == 0:
						c = c.lerp(glow, 0.35 if d < 4.5 else 0.2)
				pic.set_pixel(x, y, c)
	for p in [Vector2i(4, 5), Vector2i(15, 4), Vector2i(3, 18), Vector2i(16, 20), Vector2i(14, 2)]:
		pic.set_pixel(p.x, p.y, _c("f4f0e0"))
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
	# the arch's gilt edge
	for y in range(0, 24):
		for x in range(0, 20):
			if pic.get_pixel(x, y).is_equal_approx(_c(DISC[g]).darkened(0.55)):
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q: Vector2i = Vector2i(x, y) + d
					if q.x >= 0 and q.y >= 0 and q.x < 20 and q.y < 24 and not pic.get_pixel(q.x, q.y).is_equal_approx(_c(DISC[g]).darkened(0.55)) and q.y < 23:
						pic.set_pixel(x, y, _c("a8862e"))
						break


# --- the sheets -------------------------------------------------------------------------------------

func _scaled(img: Image, k: int) -> Image:
	var c := img.duplicate() as Image
	c.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
	return c


func _canvas(w: int, h: int, col := BG) -> Image:
	var c := Image.create(w, h, false, Image.FORMAT_RGBA8)
	c.fill(col)
	return c


## Six cards: a row at 2x (the phone's size), a row at 6x, and the "Follow a god" rows as the sheet
## would show them (parchment, honeyed buttons, the card at the left of each).
func _sheet(cards: Array, style: String) -> Image:
	var gap := 16
	var w2 := cards.size() * (CW * 2 + gap) + gap
	var w6 := cards.size() * (CW * 6 + gap) + gap
	var btn_h := CH * 2 + 12
	var page_w := 560
	var page_h := cards.size() * (btn_h + 8) + 16
	var W := maxi(w6, w2 + page_w + gap * 2)
	var H := 30 + CH * 6 + gap * 3 + page_h + 30
	var img := _canvas(W, H)
	_text(img, "STYLE %s  %s" % [style, "SCENES" if style == "A" else "EMBLEMS"], gap, 8, Color("f8f8f2"), 2)
	var y := 30
	var x := gap
	for c in cards:
		var big := _scaled(c, 6)
		img.blit_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), Vector2i(x, y))
		x += CW * 6 + gap
	y += CH * 6 + gap
	_text(img, "AS ON THE PHONE", gap, y, Color("a6a68a"), 2)
	y += 16
	x = gap
	for c in cards:
		var two := _scaled(c, 2)
		img.blit_rect(two, Rect2i(Vector2i.ZERO, two.get_size()), Vector2i(x, y))
		x += CW * 2 + gap
	# the Follow a god rows
	var px := w2 + gap
	var page := _canvas(page_w, page_h, Color("f7ecd0"))
	var by := 8
	for i in cards.size():
		var g: String = GODS[i]
		_rect(page, 8, by, page_w - 16, btn_h, Color("8a5a2e"))
		_rect(page, 10, by + 2, page_w - 20, btn_h - 4, Color("e2a95c"))
		var two := _scaled(cards[i], 2)
		page.blit_rect(two, Rect2i(Vector2i.ZERO, two.get_size()), Vector2i(16, by + 6))
		_text(page, "FOLLOW " + LABEL[g], 16 + CW * 2 + 14, by + 22, Color("3a2718"), 3)
		_text(page, "GOD OF " + OF[g], 16 + CW * 2 + 14, by + 52, Color("6a4a2a"), 2)
		by += btn_h + 8
	img.blit_rect(page, Rect2i(Vector2i.ZERO, page.get_size()), Vector2i(px, y))
	return img


# --- the constellations -----------------------------------------------------------------------------

## Each god's figure as stars (in a 13 x 13 field), brightest first: a sticks shrine shows the first
## three, a shrine the first five, a temple all of them; and which stars are joined.
const STARS := {
	"sower": {"at": [[6, 1], [6, 6], [6, 11], [4, 3], [8, 3], [4, 7], [8, 7], [6, 9]], "join": [[0, 3], [0, 4], [3, 1], [4, 1], [1, 5], [1, 6], [1, 7], [7, 2]]},
	"green": {"at": [[6, 0], [6, 12], [0, 6], [12, 6], [6, 6], [2, 2], [10, 10], [10, 2], [2, 10]], "join": [[0, 4], [1, 4], [2, 4], [3, 4], [5, 4], [6, 4], [7, 4], [8, 4]]},
	"shield": {"at": [[3, 3], [9, 2], [11, 6], [5, 9], [1, 6], [7, 11], [12, 10]], "join": [[0, 1], [1, 2], [0, 4], [4, 3], [3, 2], [3, 5], [2, 6]]},
	"quiet": {"at": [[6, 2], [3, 5], [9, 5], [6, 8], [6, 12], [3, 10], [9, 10]], "join": [[0, 1], [0, 2], [1, 3], [2, 3], [3, 4], [4, 5], [4, 6]]},
	"anvil": {"at": [[1, 4], [11, 4], [7, 7], [4, 11], [10, 11], [5, 7], [6, 1]], "join": [[0, 1], [1, 2], [0, 5], [5, 3], [2, 4], [3, 4], [6, 0], [6, 1]]},
	"mender": {"at": [[2, 3], [10, 9], [5, 4], [8, 6], [0, 1], [4, 1], [8, 12], [12, 12]], "join": [[4, 0], [5, 0], [0, 2], [2, 3], [3, 1], [6, 1], [7, 1]]}}
const SHOWN := [3, 5, 99]


## The constellation of `g` at shrine level `lv` (0 sticks, 1 shrine, 2 temple) on a clear image,
## `k` art pixels a step of the field: faint lines first, then the stars, each a white core in a
## cross of the god's glow.
func constellation(g: String, lv: int) -> Image:
	var k := 1.0 if lv < 2 else 1.35
	var s: Dictionary = STARS[g]
	var n := mini(int(SHOWN[lv]), (s.at as Array).size())
	var size := int(ceil(13 * k)) + 4
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var glow := _c(GLOW[g])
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
	# a faint dark halo round each star (the map's outlined look): it reads on bright grass by day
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


## A tile of grass `cols` x `rows`, its map variants.
func _land(cols: int, rows: int, season := "summer") -> Image:
	var grass: Dictionary = TileArt._look(defs.get_def("terrain", "grass"))
	var img := Image.create(cols * T, rows * T, false, Image.FORMAT_RGBA8)
	for y in rows:
		for x in cols:
			var tile: Image = TileArt._terrain_image(grass, TileArt.variant(x + 40, y + 17), 0)
			img.blit_rect(tile, Rect2i(0, 0, T, T), Vector2i(x, y) * T)
	return TileArt.seasonal(img, season)


func _shade(img: Image, c: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(p.r * c.r, p.g * c.g, p.b * c.b, p.a))


## The god's shrine at `lv` on a patch of grass by day or night, its sign above it: the constellation,
## or (lv -1 = "today") the 0.83.3 sign (its disc picture at 17 px in a glow) over the shrine.
func _shrine_scene(g: String, lv: int, night: bool, today := false) -> Image:
	var ids := ["god_sticks", "god_shrine", "god_temple"]
	var sid: String = ids[clampi(lv, 0, 2)]
	var def: Dictionary = defs.get_def("structures", sid)
	var fp: Array = def.footprint
	var cols := 4
	var rows := 5
	var img := _land(cols, rows)
	var tex: Texture2D = TileArt.structure(def, true)
	var st := tex.get_image()
	st.convert(Image.FORMAT_RGBA8)
	var sx := (cols * T - st.get_width()) / 2
	var sy := rows * T - st.get_height() - 4
	img.blend_rect(st, Rect2i(Vector2i.ZERO, st.get_size()), Vector2i(sx, sy))
	if night:
		_shade(img, Color(0.30, 0.34, 0.55))
	var cx := sx + int(fp[0]) * T / 2
	if today:
		var pic: Image = load("res://art/stats/FH_stat_god_%s.png" % g).get_image()
		pic.convert(Image.FORMAT_RGBA8)
		pic.resize(17, 17, Image.INTERPOLATE_BILINEAR)
		var at := Vector2i(cx - 8, sy - 7 - 8)
		var glow := _c(GLOW[g])
		for y in range(-14, 15):
			for x in range(-14, 15):
				var d := Vector2(x, y).length()
				if d <= 13.0:
					var q := Vector2i(cx + x, sy - 7 + y)
					if q.x >= 0 and q.y >= 0 and q.x < img.get_width() and q.y < img.get_height():
						var a := 0.55 * (1.0 - d / 13.0)
						img.set_pixel(q.x, q.y, img.get_pixel(q.x, q.y).lerp(glow, a))
		img.blend_rect(pic, Rect2i(0, 0, 17, 17), at)
	else:
		var c := constellation(g, lv)
		var at := Vector2i(cx - c.get_width() / 2, sy - c.get_height() - 3)
		img.blend_rect(c, Rect2i(Vector2i.ZERO, c.get_size()), at)
	return img


func _constellations() -> Image:
	var gap := 12
	var k := 3
	var cell := 4 * T * k
	var cell_h := 5 * T * k
	var W := gap + (cell + gap) * 7
	var H := 40 + (cell_h + gap + 14) * GODS.size() + 20
	var img := _canvas(W, H)
	_text(img, "TODAY      STICKS DAY   SHRINE DAY   TEMPLE DAY   STICKS NIGHT  SHRINE NIGHT  TEMPLE NIGHT", gap, 10, Color("f8f8f2"), 2)
	var y := 36
	for g in GODS:
		_text(img, LABEL[g], gap, y, Color("a6a68a"), 2)
		y += 14
		var x := gap
		var parts := [_shrine_scene(g, 1, false, true)]
		for lv in 3:
			parts.append(_shrine_scene(g, lv, false))
		for lv in 3:
			parts.append(_shrine_scene(g, lv, true))
		for p in parts:
			var big := _scaled(p, k)
			img.blit_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), Vector2i(x, y))
			x += cell + gap
		y += cell_h + gap
	return img
