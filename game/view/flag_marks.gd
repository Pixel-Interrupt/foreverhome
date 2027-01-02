extends RefCounted
## 0.67 (sim/systems/flags.gd): a flag the player placed, drawn the same on the minimap and the big
## map: a dark pole with a pale pennant (no colours: every flag looks alike, its note says which),
## and on the big map its note beside it.

const Palette := preload("res://view/palette.gd")

const POLE := Palette.BUTTON_BORDER
const CLOTH := Palette.ON_MAP
const EDGE := Palette.OUTLINE


## 1.3 (banner_polygon; "Invalid polygon data, triangulation failed" from home_banner on a new world):
## a small shape far out on the map (the home banner's roof, under 3 px across, at x 8000) lost its
## winding to float rounding as the engine triangulated it, and wasn't drawn. Each shape is drawn about
## its first point (the canvas moved there and back), so its corners are small numbers. The callers
## draw these on a canvas with no transform of its own.
static func _poly(ci: CanvasItem, pts: PackedVector2Array, colour: Color) -> void:
	if pts.is_empty():
		return
	var o := pts[0]
	var local := PackedVector2Array()
	for p in pts:
		local.append(p - o)
	ci.draw_set_transform(o)
	ci.draw_colored_polygon(local, colour)
	ci.draw_set_transform(Vector2.ZERO)


## A pennant standing at `foot` (its pole's foot), `h` tall.
static func pennant(ci: CanvasItem, foot: Vector2, h: float) -> void:
	var top := foot - Vector2(0.0, h)
	var w := maxf(1.0, h * 0.12)
	ci.draw_line(foot + Vector2(0.0, 0.5), top - Vector2(0.0, 0.5), EDGE, w + 1.5)
	ci.draw_line(foot, top, POLE, w)
	var cloth := PackedVector2Array([top, top + Vector2(h * 0.72, h * 0.22), top + Vector2(0.0, h * 0.44)])
	_poly(ci, cloth, CLOTH)
	cloth.append(top)
	ci.draw_polyline(cloth, EDGE, maxf(1.0, h * 0.08))


## 0.73 (playtest: "indicate which house is mine... a little banner outside the door"): a
## swallowtail banner hung from a short bracket beside the door of the dwelling the player sleeps
## in, in the hearth's colour. `door` is the middle of the door's foot (world px), `h` its height.
const HOME_CLOTH := Palette.HEARTH

static func home_banner(ci: CanvasItem, door: Vector2, h: float) -> void:
	var post := door + Vector2(h * 0.55, 0.0)
	var top := post - Vector2(0.0, h)
	var w := maxf(1.0, h * 0.1)
	ci.draw_line(post + Vector2(0.0, 0.5), top - Vector2(0.0, 0.5), EDGE, w + 1.5)
	ci.draw_line(post, top, POLE, w)
	var arm := top + Vector2(h * 0.42, 0.0)
	ci.draw_line(top, arm, POLE, w)
	var cw := h * 0.36
	var cloth := PackedVector2Array([arm - Vector2(cw * 0.5, 0.0), arm + Vector2(cw * 0.5, 0.0),
			arm + Vector2(cw * 0.5, h * 0.55), arm + Vector2(0.0, h * 0.4), arm + Vector2(-cw * 0.5, h * 0.55)])
	_poly(ci, cloth, HOME_CLOTH)
	cloth.append(cloth[0])
	ci.draw_polyline(cloth, EDGE, maxf(1.0, h * 0.07))
	var c := arm + Vector2(0.0, h * 0.2)   # a little roof on it: home
	var r := cw * 0.22
	_poly(ci, PackedVector2Array([c + Vector2(-r * 1.3, 0.0), c + Vector2(0.0, -r), c + Vector2(r * 1.3, 0.0)]), CLOTH)
	ci.draw_rect(Rect2(c + Vector2(-r * 0.8, 0.0), Vector2(r * 1.6, r * 0.9)), CLOTH)


## Where a pennant's note starts (beside its cloth), for a pennant at `foot`, `h` tall.
static func note_at(foot: Vector2, h: float) -> Vector2:
	return foot + Vector2(h * 0.8, -h * 0.62)


## The note beside a pennant: ink-dark outline, pale letters (read over grass, water or snow).
static func note(ci: CanvasItem, f: Font, foot: Vector2, h: float, text: String, fs: int) -> void:
	var at := note_at(foot, h) + Vector2(0.0, fs * 0.35)
	ci.draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, fs / 3), EDGE)
	ci.draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, CLOTH)


## The pennant's box in its canvas (a tap within it, and a little round, picks it).
static func hit_rect(foot: Vector2, h: float) -> Rect2:
	return Rect2(foot - Vector2(h * 0.3, h * 1.05), Vector2(h * 1.1, h * 1.15))


## An arrow toward a flag off the screen (the flags of what the player said yes to: sim/systems/
## flags.gd's `asked`): its point at `tip`, `l` long, pointing along `dir`, a small pennant at its
## tail so it reads as "a flag that way". Pale with the ink-dark edge, as the pennants are.
static func arrow(ci: CanvasItem, tip: Vector2, dir: Vector2, l: float) -> void:
	var back := tip - dir * l
	var side := Vector2(-dir.y, dir.x) * l * 0.5
	var tri := PackedVector2Array([tip, back + side, back - side])
	_poly(ci, tri, CLOTH)
	tri.append(tip)
	ci.draw_polyline(tri, EDGE, maxf(1.0, l * 0.14))
	pennant(ci, back - dir * l * (0.35 + 0.45 * maxf(0.0, -dir.y)) + Vector2(0.0, l * 0.55), l * 1.2)   # (1.7: further back for one pointing up, whose pennant stood through it)


## 0.93: where a band is headed (Trip.flags), on the land map: a two-tailed pennant in its errand's
## colour, so it is never taken for one of the player's own flags (plain pennants) or a help flag.
const BAND_CLOTH := {"raid": Color("c0392b"), "patrol": Color("3f6fb5"), "trade": Color("d4a72c"), "hunt": Color("5a8f3a"),
		"forage": Color("8fb04a"), "fish": Color("3aa0a8"), "explore": Color("8e5fb8"), "tend": Color("e6e2d6"), "defend": Color("d0702a")}

static func band_colour(kind: String) -> Color:
	return BAND_CLOTH.get(kind, Color("b0a080"))


static func band_pennant(ci: CanvasItem, foot: Vector2, h: float, kind: String) -> void:
	var top := foot - Vector2(0.0, h)
	var w := maxf(1.0, h * 0.12)
	ci.draw_line(foot + Vector2(0.0, 0.5), top - Vector2(0.0, 0.5), EDGE, w + 1.5)
	ci.draw_line(foot, top, POLE, w)
	var cloth := PackedVector2Array([top, top + Vector2(h * 0.8, 0.0), top + Vector2(h * 0.5, h * 0.2), top + Vector2(h * 0.8, h * 0.4), top + Vector2(0.0, h * 0.4)])
	_poly(ci, cloth, band_colour(kind))
	cloth.append(top)
	ci.draw_polyline(cloth, EDGE, maxf(1.0, h * 0.08))
