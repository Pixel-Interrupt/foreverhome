extends RefCounted
## 0.60: what a gear tile shows besides its picture (view/sheet.gd Thumb draws it; the screen
## checks read Marks.of). Playtest: "quality should be a glow around the border (like an MMO
## rarity) rather than the two red diamonds. then small visual icon indicators for armour and
## warmth - one armour provided by an item indicated by one shield, two armour two shields".
## Good glows green, fine blue-violet, plain not at all; a shield a point of armour (a shield's
## block the same); a flame about FLAME_WARMTH warmth (at least one, at most MAX_MARKS: the
## lead's rule, to tune). The exact numbers are in the card a tap or a hold shows.

const GLOW := {1: [Color("2f8a1f"), Color("62c23c")], 2: [Color("5a3fd0"), Color("8f6cff")]}   # grade: [frame, halo]
const FLAME_WARMTH := 3.0
const MAX_MARKS := 5
const GAP := 1.0      # between marks of a kind
const BETWEEN := 2.0  # between the shields and the flames
const EDGE := 2.0     # from the tile's edge
const PLUS_W := 10.0  # a "+n"
## An art pixel is SCALE design pixels: 1.5 (about 4 on the phone) makes a shield 10.5 x 12, the
## height of the corner's numbers; three shields (armour's most) and five flames fit a tile's width.
const SCALE := 1.5
## The marks as pixel art: a dark outline
## like the item icons' (make_item_icons.gd LINE), iron for a shield, ember for a flame.
const SHIELD_ART := ["XXXXXXX", "XLLMMMX", "XLMMMMX", "XLMMMMX", ".XMMMX.", ".XMMMX.", "..XMX..", "...X..."]
const FLAME_ART := ["..X..", ".XOX.", ".XOX.", "XOYOX", "XOYYX", "XOYOX", ".XXX."]
const ART_INK := {"X": Color("2b1d14"), "L": Color("dfe6ee"), "M": Color("8494a4"), "O": Color("e0601c"), "Y": Color("ffd23f")}
static var _marks_tex := {}


static func tex(kind: String) -> ImageTexture:
	if not _marks_tex.has(kind):
		var rows: Array = SHIELD_ART if kind == "shield" else FLAME_ART
		var img := Image.create(String(rows[0]).length(), rows.size(), false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for y in rows.size():
			for x in String(rows[y]).length():
				var ch := String(rows[y])[x]
				if ART_INK.has(ch):
					img.set_pixel(x, y, ART_INK[ch])
		_marks_tex[kind] = ImageTexture.create_from_image(img)
	return _marks_tex[kind]


## Flames for a warmth: one per FLAME_WARMTH, rounded, at least one when there is any, at most
## MAX_MARKS.
static func flames_for(warmth: float) -> int:
	if warmth <= 0.0:
		return 0
	return clampi(roundi(warmth / FLAME_WARMTH), 1, MAX_MARKS)


## What a thing's tile shows, worked out from the thing alone (the tile draws from it, and the
## screen checks read it): {"glow": 0 plain / 1 good / 2 fine, "shields", "flames" (drawn),
## "more_shields", "more_flames" (a "+n" after them), "rows" (1 side by side, 2 stacked: shields
## over flames), "corner_top" (the count or badge moved up out of their way), "diamonds": 0,
## "marks": [[kind, Rect2]] where each is drawn, "plus": [[text, left-bottom Vector2]]}.
static func of(thing: Dictionary, width: float = 50.0) -> Dictionary:
	var room := width - 2.0 * EDGE
	var sz := {"shield": size_of("shield"), "flame": size_of("flame")}
	var out := {"glow": clampi(int(thing.get("q", 0)), 0, 2), "shields": 0, "flames": 0, "more_shields": 0, "more_flames": 0,
			"rows": 0, "corner_top": false, "diamonds": 0, "marks": [], "plus": []}
	var arm := maxi(0, int(thing.get("armour", 0)))
	var fl := flames_for(float(thing.get("warmth", 0)))
	for pair in [["shields", "more_shields", arm, sz.shield.x], ["flames", "more_flames", fl, sz.flame.x]]:
		var want: int = pair[2]
		var fit := int((room + GAP) / (float(pair[3]) + GAP))
		if want > fit:   # room for "+n" after them
			fit = int((room - PLUS_W + GAP) / (float(pair[3]) + GAP))
			out[pair[0]] = fit
			out[pair[1]] = want - fit
		else:
			out[pair[0]] = want
	var ns: int = out.shields
	var nf: int = out.flames
	if ns == 0 and nf == 0:
		return out
	out.corner_top = true
	var ws := _row_w(ns, sz.shield.x, out.more_shields)
	var wf := _row_w(nf, sz.flame.x, out.more_flames)
	out.rows = 1 if ws + (BETWEEN if ns > 0 and nf > 0 else 0.0) + wf <= room else 2
	var foot := width - EDGE - 1.0   # the marks' bottom line, inside the frame
	var x := EDGE
	if out.rows == 2:   # shields over flames, both from the left
		_lay(out, "shield", ns, out.more_shields, sz.shield, EDGE, foot - sz.flame.y - 1.0)
		_lay(out, "flame", nf, out.more_flames, sz.flame, EDGE, foot)
	else:
		x = _lay(out, "shield", ns, out.more_shields, sz.shield, x, foot)
		if ns > 0:
			x += BETWEEN
		_lay(out, "flame", nf, out.more_flames, sz.flame, x, foot)
	return out


## A mark's drawn size (its art at SCALE).
static func size_of(kind: String) -> Vector2:
	var rows: Array = SHIELD_ART if kind == "shield" else FLAME_ART
	return Vector2(String(rows[0]).length(), rows.size()) * SCALE


static func _lay(out: Dictionary, kind: String, k: int, more: int, size: Vector2, x: float, foot: float) -> float:
	if k <= 0:
		return x
	for i in k:
		out.marks.append([kind, Rect2(Vector2(x, foot - size.y).floor(), size)])
		x += size.x + GAP
	x -= GAP
	if more > 0:
		out.plus.append(["+%d" % more, Vector2(x + 1.0, foot)])
		x += PLUS_W
	return x


static func _row_w(k: int, w: float, more: int) -> float:
	if k <= 0:
		return 0.0
	return k * w + (k - 1) * GAP + (PLUS_W if more > 0 else 0.0)
