extends Control
## 0.79 Here Be Dragons: the world at a glance (sim/systems/atlas.gd's cylinder): a cell a map, its
## columns wrapping east-west (the strip is drawn with where you are in the middle column, so east
## and west of you are always both in sight), the top and bottom rows the world's ends. Maps never
## seen are faint, maps been to are parchment, home is ringed in leaf green, the live map in ember
## with a blinking dot for the player. With `pickable` a tap chooses a map (`picked`): the new-world
## flow's first question. Used by the minimap (the world, above the land map), the crossing screen
## and the new world.

signal picked(key: String)

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const OldMap := preload("res://view/old_map.gd")   # 0.92: an old pixel-art map

var atlas := {}
var live := ""
var home := ""
var to := ""              # the crossing screen: the map being gone to (an arrow from live)
var chosen := ""          # the new world: the map picked so far
var pickable := false
var centred := true       # the live (or chosen) map's column in the middle; false: column 0 at the left
var cell_px := 0.0
var defs = null           # 0.92: with the definitions, the lands been to are drawn as little pictures
var show_all := false     # 0.99 (npe_where_tiles): every land drawn as its picture (the new world alone: in the game a land shows once been to)
var pictures_drawn: Array = []   # the keys the last drawing drew a picture for (for the checks)
var seasons_drawn := {}   # 0.99.1: key -> the season its picture was drawn in (for the checks)
var mark_start := false   # 1.0 (climate_rows): the new world alone: the temperate rows, the recommended start, each land marked with a leaf
var marks_drawn: Array = []   # ...the keys the last drawing marked (for the checks)
var mark_made := false    # 1.2.1 (new_land_world_grid): a new character's picker: lands not yet made washed pale, the made ones in full colour
var washed: Array = []    # ...the keys the last drawing washed (for the checks)
var _blink := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if pickable else Control.MOUSE_FILTER_IGNORE


func show_atlas(p_atlas: Dictionary, p_live: String, p_home := "", p_to := "") -> void:
	atlas = p_atlas
	live = p_live
	home = p_home
	to = p_to
	mouse_filter = Control.MOUSE_FILTER_STOP if pickable else Control.MOUSE_FILTER_IGNORE
	_fit()
	queue_redraw()


func _cols() -> int:
	return int(atlas.get("cols", Atlas.COLS))


func _rows() -> int:
	return int(atlas.get("rows", Atlas.ROWS))


func _fit() -> void:
	var c := float(_cols())
	var r := float(_rows())
	var w := size.x if size.x > 0.0 else custom_minimum_size.x
	cell_px = floorf(w / c) if w > 0.0 else UI.px(22)
	custom_minimum_size = Vector2(custom_minimum_size.x, cell_px * r + 2.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_fit()
		queue_redraw()


func _process(delta: float) -> void:
	if not visible or atlas.is_empty():
		return
	_blink += delta
	if fmod(_blink, 0.5) < delta:
		queue_redraw()


## The screen column a map's column is drawn in.
func _col_at(c: int) -> int:
	var cols := _cols()
	if not centred:
		return c
	var mid := Atlas.cell_of(chosen if chosen != "" else live).x
	return posmod(c - mid + cols / 2, cols)


## 0.92 (designer: "an old pixel-art map"): on parchment with worn edges; a land never been to is
## blank parchment, a land been to a little picture of its ground from the tileset, in the season of
## its row's climate (0.99.1: winter at the world's cold ends, summer between, whichever land is picked;
## 1.0: the equator of a world of five in a parched summer, OldMap.season_of_row).
func _draw() -> void:
	if atlas.is_empty() or cell_px <= 0.0:
		return
	var cols := _cols()
	var rows := _rows()
	var maps: Dictionary = atlas.get("maps", {})
	var ox := (size.x - cell_px * cols) / 2.0
	draw_style_box(OldMap.parchment(), Rect2(ox - 8.0, -6.0, cell_px * cols + 16.0, rows * cell_px + 14.0))
	pictures_drawn = []
	seasons_drawn = {}
	marks_drawn = []
	washed = []
	var faint := Color(OldMap.INK, 0.18)
	for k in maps:
		var at := Atlas.cell_of(String(k))
		var r := Rect2(ox + _col_at(at.x) * cell_px + 1, at.y * cell_px + 1, cell_px - 2, cell_px - 2)
		var m: Dictionary = maps[k]
		var line = atlas.get("line", {})
		var sc = line.get("scouted", {}) if line is Dictionary else {}
		var scouted: bool = sc is Dictionary and sc.has(String(k))
		if (String(m.get("state", "")) == "built" or show_all) and defs != null:
			draw_texture_rect(OldMap.land_picture(defs, atlas, String(k), OldMap.season_of_row(at.y, rows)), r, false)
			draw_rect(r, Color(OldMap.INK, 0.7), false, 1.0)
			pictures_drawn.append(String(k))
			seasons_drawn[String(k)] = OldMap.season_of_row(at.y, rows)
			if mark_made and String(m.get("state", "")) != "built":
				draw_rect(r, Color(Palette.PANEL, 0.55))
				washed.append(String(k))
		else:
			draw_rect(r, faint, false, 1.0)
			if scouted:   # 0.92: scouted by a band (sim/systems/explore_trip.gd): an inked dot, no picture yet
				draw_circle(r.get_center(), maxf(1.5, cell_px * 0.1), Color(OldMap.INK, 0.6))
		if mark_start and OldMap.recommended_row(at.y, rows):
			_leaf(r)
			marks_drawn.append(String(k))
		if String(k) == chosen:
			draw_rect(r, Color(Palette.HEARTH, 0.35))
		if String(k) == home and home != "":
			draw_rect(r.grow(-1), Palette.GOOD, false, 2.0)
		if String(k) == to and to != "":
			draw_rect(r.grow(-1), Palette.HEARTH, false, 2.0)
		if String(k) == live:
			draw_rect(r.grow(1), Palette.HEARTH, false, 2.0)
			if fmod(_blink, 1.0) < 0.6:
				draw_circle(r.get_center(), maxf(2.0, cell_px * 0.16) + 1.0, OldMap.INK)
				draw_circle(r.get_center(), maxf(2.0, cell_px * 0.16), Palette.PANEL)
	# the world's ends: an inked line above and below
	draw_line(Vector2(ox, 0), Vector2(ox + cell_px * cols, 0), OldMap.INK, 2.0)
	draw_line(Vector2(ox, rows * cell_px + 1), Vector2(ox + cell_px * cols, rows * cell_px + 1), OldMap.INK, 2.0)


## 1.0 (climate_rows): a small leaf on a parchment roundel in a land's top-left corner, leaf green with
## an inked edge and midrib: a temperate land, the recommended start.
func _leaf(r: Rect2) -> void:
	var s := leaf_size()
	var c := leaf_centre(r)
	draw_circle(c, s * 1.25, OldMap.PAPER)
	draw_arc(c, s * 1.25, 0.0, TAU, 16, OldMap.INK, 1.0)
	var a := c + Vector2(-s, s)
	var b := c + Vector2(s, -s)
	var n := Vector2(1, 1).normalized() * s * 0.5
	var pts := PackedVector2Array([a, c - n, b, c + n])
	draw_colored_polygon(pts, Palette.GOOD)
	pts.append(a)
	draw_polyline(pts, OldMap.INK, 1.0)
	draw_line(a, b, Color(OldMap.INK, 0.7), 1.0)


func leaf_size() -> float:
	return maxf(3.0, cell_px * 0.2)


## (public for the checks: where the leaf of the land drawn in `r` sits)
func leaf_centre(r: Rect2) -> Vector2:
	var s := leaf_size()
	return r.position + Vector2(s * 1.25 + 1.0, s * 1.25 + 1.0)


func _gui_input(event: InputEvent) -> void:
	if not pickable or atlas.is_empty():
		return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		var cols := _cols()
		var ox := (size.x - cell_px * cols) / 2.0
		var sc := int(floor((event.position.x - ox) / cell_px))
		var r := int(floor(event.position.y / cell_px))
		if sc < 0 or sc >= cols or r < 0 or r >= _rows():
			return
		# back from the screen column to the map's column
		var c := sc
		if centred:
			var mid := Atlas.cell_of(chosen if chosen != "" else live).x
			c = posmod(sc + mid - cols / 2, cols)
		accept_event()
		picked.emit(Atlas.key(c, r))
