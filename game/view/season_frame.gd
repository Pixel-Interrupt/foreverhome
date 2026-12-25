extends RefCounted
## Borders that follow the year (0.29, playtest: "vine-wrapped borders... different borders
## for different seasons, and change the borders depending on what the season is").
##
## `dress(panel)` draws a vine over a panel's own border, on the panel's canvas (after its
## style box, so no extra nodes): fresh leaves and blossom in spring, full leaf and
## flowers in summer, turning leaves and berries in autumn, bare twigs under snow with
## icicles in winter. `set_season` redraws every dressed panel when the season turns.
## The big panels wear it (sheets, cards, full-screen pages), not every button and chip.

const GROUP := "season_frame"

const LOOKS := {
	"spring": {"stem": Color("6f9a4a"), "leaves": [Color("8fc45c"), Color("a9d672")], "bloom": [Color("f4b6c8"), Color("fff4f0")], "heart": Color("f2d24b"), "every": 5, "bloom_every": 4},
	"summer": {"stem": Color("4f7f3a"), "leaves": [Color("5d9e3e"), Color("78b84a"), Color("4c8a36")], "bloom": [Color("f2d24b"), Color("e8743b")], "heart": Color("fff4d8"), "every": 3, "bloom_every": 7},
	"autumn": {"stem": Color("7a5a36"), "leaves": [Color("d9822b"), Color("c4472d"), Color("e3b23c")], "berry": Color("9c2f2f"), "every": 4, "bloom_every": 5},
	"winter": {"stem": Color("8a8072"), "snow": Color("fbfdff"), "ice": Color("cfe6f5"), "every": 6, "bloom_every": 3},
}

static var season := "summer"


static func dress(panel: Control, sides := true) -> void:
	if panel.is_in_group(GROUP):
		return
	panel.add_to_group(GROUP)
	panel.draw.connect(func(): paint(panel, panel.size, sides))
	panel.queue_redraw()


static func set_season(tree: SceneTree, s: String) -> void:
	if s == season or not LOOKS.has(s):
		return
	season = s
	for n in tree.get_nodes_in_group(GROUP):
		n.queue_redraw()


static func _h(i: int, salt: int) -> int:
	var h := ((i * 73856093) ^ (salt * 19349663)) & 0x7fffffff
	return (h ^ (h >> 13)) * 1274126177 & 0x7fffffff


## The vine along the top edge, and down both sides (thinning out) when `sides`.
static func paint(ci: CanvasItem, size: Vector2, sides := true, which := "") -> void:
	var look: Dictionary = LOOKS[which if which != "" else season]
	var u := 2.0
	_run(ci, look, Vector2(0, 1), Vector2(1, 0), Vector2(0, 1), size.x, u, 11, 1.0)
	if sides:
		var down := minf(size.y, maxf(90.0, size.y * 0.55))
		_run(ci, look, Vector2(1, 4), Vector2(0, 1), Vector2(1, 0), down, u, 23, 0.0)
		_run(ci, look, Vector2(size.x - 3, 4), Vector2(0, 1), Vector2(-1, 0), down, u, 37, 0.0)


## One run of vine from `from` along `dir`; `inward` points into the panel. `hang` 1 for
## the top edge (snow sits on it, icicles hang from it).
static func _run(ci: CanvasItem, look: Dictionary, from: Vector2, dir: Vector2, inward: Vector2, length: float, u: float, salt: int, hang: float) -> void:
	var n := int(length / (u * 2.0))
	var winter: bool = look.has("snow")
	for i in n:
		var fade := 1.0 if hang > 0.0 else clampf(1.6 - 1.6 * float(i) / float(maxi(1, n)), 0.0, 1.0)
		if fade <= 0.05:
			break
		var wob := roundf(sin(float(i) * 0.42 + salt) * 1.5) * u
		var at := from + dir * (float(i) * u * 2.0) + inward * wob
		var seg := Vector2(u * 2.0, u) if dir.x != 0.0 else Vector2(u, u * 2.0)
		ci.draw_rect(Rect2(at, seg), Color(look.stem, fade))
		var h := _h(i, salt)
		if winter:
			if hang > 0.0 and h % 3 != 0:
				ci.draw_rect(Rect2(at - Vector2(0, u), Vector2(u * 2.0, u)), Color(look.snow, 0.95))   # snow lying on the twig
			if hang > 0.0 and i % int(look.every) == 2:
				var drop := u * float(2 + h % 4)                                                        # an icicle
				ci.draw_rect(Rect2(at + Vector2(0, u), Vector2(u, drop)), Color(look.ice, 0.9))
				ci.draw_rect(Rect2(at + Vector2(0, u + drop), Vector2(u, u)), Color(look.snow, 0.8))
			elif hang == 0.0 and h % 4 == 0:
				ci.draw_rect(Rect2(at + inward * u * 2.0, Vector2(u, u)), Color(look.snow, 0.9 * fade))  # frost on the sides
			if i % 9 == 4:  # a bare side twig
				ci.draw_rect(Rect2(at + inward * u, Vector2(u, u)), Color(look.stem, fade))
				ci.draw_rect(Rect2(at + inward * u * 2.0 + dir * u, Vector2(u, u)), Color(look.stem, fade))
			continue
		if i % int(look.every) == 1:
			var side := inward if (h >> 3) % 3 != 0 else -inward
			var c: Color = look.leaves[h % look.leaves.size()]
			var base := at + side * u
			ci.draw_rect(Rect2(base, Vector2(u * 2.0, u * 2.0)), Color(c, fade))
			ci.draw_rect(Rect2(base + side * u + dir * u, Vector2(u * 2.0, u)), Color(c.darkened(0.12), fade))
			ci.draw_rect(Rect2(base + dir * u * 2.0, Vector2(u, u)), Color(c.lightened(0.15), fade))
		if i % (int(look.every) * int(look.bloom_every)) == int(look.every) + 1:
			var p := at + inward * u * 2.0
			if look.has("berry"):
				ci.draw_rect(Rect2(p, Vector2(u * 1.5, u * 1.5)), Color(look.berry, fade))
				ci.draw_rect(Rect2(p + dir * u * 2.0 + inward * u, Vector2(u * 1.5, u * 1.5)), Color(look.berry.lightened(0.15), fade))
			else:
				var c: Color = look.bloom[h % look.bloom.size()]
				ci.draw_rect(Rect2(p - Vector2(u, 0), Vector2(u * 3.0, u)), Color(c, fade))
				ci.draw_rect(Rect2(p - Vector2(0, u), Vector2(u, u * 3.0)), Color(c, fade))
				ci.draw_rect(Rect2(p, Vector2(u, u)), Color(look.heart, fade))
