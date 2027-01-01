extends PanelContainer
## The map at a glance (0.15, playtest: "so I can see where the hell I am"): the whole region
## one pixel a tile in a parchment frame, the places named, the people in sight as dots,
## and you blinking. The middle of the d-pad opens and closes it.
##
## 0.40 (piece E): it shows only what the household has seen (sim/systems/explore.gd): a
## parchment fog over the rest, soft at its edge (`_fog`, a shader over the explored cells
## stretched with linear filtering). Places, dwellings and people show where seen. Ruins and
## sites once seen are marked (a stone square; faded once picked over), and a site heard of
## in the news but not yet seen is a "?" where it is said to be; a tap on it says what the rumour is (1.5).
## 1.6 (rumour_colours): each kind of rumour has a colour and a frame of its own (RUMOUR: a ruin's square,
## as a found one is marked, an ore's diamond likewise, a herd's round one), and a legend over the map
## names those there are now.
##
## 0.67 (sim/systems/flags.gd; the designer: "long-press the minimap to place a flag with a short
## note, like 'Left raft here'... tap to read or delete"): a hold on the map (LONG_MS, still within
## HOLD_SLOP) asks for a flag there (`flag_wanted`, the tile); a tap on a flag asks to read it
## (`flag_tapped`, its id). The screen (main.gd) opens the sheet for either. Flags are pennants
## (view/flag_marks.gd), seen or not (they are the player's own marks).

signal flag_wanted(tile: Vector2i)
signal flag_tapped(id: int)

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Ruins := preload("res://sim/systems/ruins.gd")
const Tales := preload("res://sim/systems/tales.gd")   # 0.96: tall tales on the map
const HerdTales := preload("res://sim/systems/herd_tales.gd")   # 1.6: word of feral herds
const Whereabouts := preload("res://sim/systems/whereabouts.gd")   # 1.6: where the villages are said to be
const NewsText := preload("res://view/news_text.gd")   # 1.5: a rumour told
const Flags := preload("res://sim/systems/flags.gd")   # 0.67
const FlagMarks := preload("res://view/flag_marks.gd")
const Trip093 := preload("res://sim/systems/trip.gd")
const Pacts := preload("res://sim/systems/pacts.gd")   # 0.69: pact lines, protected villages tinted
const Places := preload("res://sim/systems/places.gd")
const Borders := preload("res://view/borders.gd")   # 0.72: the villages' grounds, each in its own colour
const Atlas := preload("res://sim/systems/atlas.gd")   # 0.79: the world of maps
const WorldGrid := preload("res://view/world_grid.gd")   # 0.79: where this map lies in it
const Switch := preload("res://view/switch.gd")     # 0.74: the realm's overlay on or off
const OldMap := preload("res://view/old_map.gd")    # 0.92: an old pixel-art map
const PACT_MINE := Color("3e7d2e")    # Palette.GOOD: a pact of the player's village
const PACT_OTHER := Color("c2541a")   # Palette.HEARTH: anyone else's
const LONG_MS := 450        # 0.67: a hold this long places a flag (UI.LONG_MS, as a button's hold)
const HOLD_SLOP := 12.0     # ...without moving more than this (px)
const FLAG_H := 10.0        # a pennant's height on the minimap (px)
const SITE_NAMES_ZOOM := 2.0   # 0.72.1: zoomed in this far, the ruins found are named (where a name fits)
const RUMOUR_R := 7.0          # a question mark, from its middle to its edge: it keeps its size
const RUMOUR_HIT := 16.0       # ...and this near a question mark, what the rumour is
const SITE_HIT := 9.0          # ...and a tap this near a ruin's square says what it is (px)

## 1.6 (rumour_colours; the designer: "different coloured question marks for different types of rumour and a
## legend above the map?"): a kind of rumour: its colour, its frame, and its word.
const RUMOUR := {
	"site": [Color("2c4c8a"), "square", "Ruins"],
	"ore": [Color("9c3a12"), "diamond", "Ore"],
	"herd": [Color("7a2468"), "round", "Herds"],
	"way": [Color("107860"), "house", "Villages"],   # (village_whereabouts; a blue green, told from the rust by an eye without red)
}
const RUMOUR_FILL := Color("f7ecd0")   # the paper inside a frame, so the mark reads on any ground
const TOLD_ALPHA := 0.75
const LEGEND_H := 18.0                 # the legend's row, there or not, so the map never moves (px, at the usual type)

const FOG := Color("ead6a6")   # unknown land is blank parchment (0.92: OldMap.PAPER, the sheet's own)
const SITE := Color("8b8a84")
const SITE_NAME := Color("dcd8cc")   # 0.72.1: a ruin's name, paler than a place's
const ORE := Color("c0763e")       # 0.58: a deposit of ore, once seen (rust, like the outcrop's glint)
const ORE_HI := Color("f2c58c")
const CACHE := Color("e0a81c")     # 0.76: a hidden cache marked on a map you read (0.91, the red audit: gold, not the teeth's red)
const Maps := preload("res://sim/systems/maps.gd")
const Farming := preload("res://sim/systems/farming.gd")   # 0.91.1: a field, tilled, on the picture
const FOG_SHADER := """shader_type canvas_item;
uniform vec4 fog : source_color;
void fragment() {
	float seen = texture(TEXTURE, UV).r;
	COLOR = vec4(fog.rgb, fog.a * (1.0 - smoothstep(0.3, 0.7, seen)));
}
"""

## Colours by what the ground is (the first tag that matches), brighter than the
## definitions' own so the map reads like the tiles do.
const BY_TAG := OldMap.BY_TAG   # (0.92.1: kept in old_map.gd, which draws the lands' thumbs in them too)
const BY_ID := OldMap.BY_ID

var world
var defs
var _tex: ImageTexture
var _view: Control
var _t := 0.0
var _fog: TextureRect      # 0.40
var _marks: Control
var _asked: Array = []     # Flags.asked, looked at with the fog
var _bands: Array = []     # 0.93: Trip.flags, looked at with the fog

## 0.93: where the bands of theirs are headed (Trip.flags), as the map last looked.
func band_flags() -> Array:
	return _bands
var _title: Label
var world_grid: WorldGrid         # 0.79: the world, a cell a map, above the land (shown on a world of maps)
var _world_box: Control
var _world_words: Label
var world_title: Label             # 0.92: "World map", in a hand
var _explored_words: Label         # 0.92: how much of this region is explored (the title is the region's)
var _land := ""                   # 0.79: the title's name for this map ("": none, a world of one map)
var legend: HBoxContainer          # 1.6: the kinds of rumour marked now
var _legend_of := []               # ...as it was last made
var _explored := -1               # the explored share last worked out (percent)
var _tex_map := ""                # 0.79: the map the picture was made from
var _fog_s := ""           # the explored map the fog was made from
var _ore_key := ""         # 0.58: the map the ore deposits were found on
var _ore: Array = []       # [[centre Vector2i, sample tiles Array], ...]: each run of touching outcrops
var _fog_t := 0.0

# 0.59 (playtest: "add pinch zoom/zoom out for the minimap, now the map is bigger it's hard to see
# the detail"): the map shown at `zoom` (1: the whole map, to MAX_ZOOM), `centre` (in tiles) in the
# middle of the view; pinch (two fingers: Android sends two touch streams, not a magnify gesture),
# a drag to pan, a double tap to zoom in (out again at the most), the + and − buttons, or the mouse
# wheel. Opening centres on the player. The picture and the fog are drawn scaled and clipped; the
# marks are drawn at their size wherever their tile falls (`to_view`), so they stay crisp.
const MAX_ZOOM := 6.0
const STEP := 2.0                 # a button's or a double tap's zoom
var zoom := 1.0
var centre := Vector2.ZERO        # tiles
var _touches := {}                # index -> position (the view's own coordinates)
var _pinch := {}                  # {d: distance, z: zoom, at: the tile under the fingers' middle} while two are down
var _zoom_label: Label
var _hold := {}                   # 0.67: {at: view position, ms: when, moved} while one finger (or the mouse) is down
var _touched := false             # a real touch seen: the mouse's echo of it is not a second hold

# 0.74 (playtest: "Would be good to have a toggle on the minimap for the realm stuff (borders and
# pacts) as they can obscure map features"): the realm's overlay (every village's ground, shaded and
# lined; the pact lines; the flags of help you said yes to) shown or not by a switch under the map.
# Shown by default. The choice is the screen's, not the world's: kept in user://settings.cfg beside
# the sound's switches (section "map", key "realm"); `settings_path` is for the checks.
static var settings_path := "user://settings.cfg"
var realm_shown := true
var realm_switch: Button
var pacts_drawn := 0              # the pact lines the last drawing put down, for the checks


func build(p_world, p_defs) -> void:
	world = p_world
	defs = p_defs
	_ore_deposits()   # 0.58: found while the game is being built (~130 ms on the dev PC for the grown map), not on the first opening
	add_theme_stylebox_override("panel", OldMap.parchment())   # 0.92: old parchment, worn edges
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	# 0.79 Here Be Dragons: where this land lies in the world (sim/systems/atlas.gd); 0.92: "World map",
	# in a hand, over it (the world first, then this region and its map)
	var wb := VBoxContainer.new()
	wb.add_theme_constant_override("separation", 2)
	world_title = UI.label("World map", 22, OldMap.INK)
	world_title.add_theme_font_override("font", OldMap.script())   # 0.92.1: a real script (Jacquarda Bastarda, OFL)
	world_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wb.add_child(world_title)
	world_grid = WorldGrid.new()
	world_grid.defs = defs
	world_grid.custom_minimum_size = Vector2(UI.px(220), 0)
	world_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wb.add_child(world_grid)
	_world_words = UI.label("", 12, Palette.MUTED)
	_world_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_world_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wb.add_child(_world_words)
	_world_box = wb
	box.add_child(wb)
	var top := HBoxContainer.new()   # 0.59: the title, and the zoom's − and + beside it
	top.add_theme_constant_override("separation", 6)
	box.add_child(top)
	var tb := VBoxContainer.new()
	tb.add_theme_constant_override("separation", 0)
	tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tb)
	_title = UI.label("This region", 15, OldMap.INK)   # (0.92.1: the script runs wide: a smaller size keeps "<region> - this region" beside the zoom)
	_title.add_theme_font_override("font", OldMap.script())   # 0.92.1: the same script
	_title.clip_text = true   # (for the layout only: the beside-the-zoom room is what's left; the type is fitted to it, so nothing is ever cut: `_fit_title`)
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title.resized.connect(_fit_title)   # 1.0 (minimap_title): fitted, never cut
	tb.add_child(_title)
	_explored_words = UI.label("", 12, Palette.MUTED)
	_explored_words.autowrap_mode = TextServer.AUTOWRAP_OFF
	tb.add_child(_explored_words)
	_zoom_label = UI.label("", 12, Palette.MUTED)
	_zoom_label.autowrap_mode = TextServer.AUTOWRAP_OFF   # 0.60 (playtest: "×4" half behind the −): wrapping, the title squeezed it to a sliver
	_zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_zoom_label)
	for pair in [["−", func(): zoom_by(1.0 / STEP)], ["+", func(): zoom_by(STEP)]]:
		var zb := UI.button(pair[0], pair[1])
		zb.custom_minimum_size = Vector2(44, 0)
		top.add_child(zb)
	legend = HBoxContainer.new()   # 1.6 (rumour_colours)
	legend.add_theme_constant_override("separation", 5)
	legend.custom_minimum_size = Vector2(0, UI.px(LEGEND_H))
	box.add_child(legend)
	_view = Control.new()
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_view.clip_contents = true   # 0.59: zoomed in, the picture runs past the frame
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_view_input)
	_view.draw.connect(_draw_map)
	box.add_child(_view)
	var realm_row := HBoxContainer.new()   # 0.74: the realm's overlay, on or off
	realm_row.add_theme_constant_override("separation", 8)
	var realm_words := UI.label("Borders, pacts, and help flags", 13, Palette.TEXT)
	realm_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	realm_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	realm_row.add_child(realm_words)
	realm_switch = Switch.new()
	realm_switch.text = "Realm"
	load_realm()
	realm_switch.set_pressed_no_signal(realm_shown)
	realm_switch.toggled.connect(set_realm)
	realm_row.add_child(realm_switch)
	box.add_child(realm_row)
	_fog = TextureRect.new()   # 0.40: what hasn't been seen
	_fog.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fog.stretch_mode = TextureRect.STRETCH_SCALE
	_fog.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = FOG_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("fog", FOG)
	_fog.material = mat
	_view.add_child(_fog)
	_marks = Control.new()
	_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	_view.add_child(_marks)
	# 0.79.3 (designer: "remove the help text from the minimap and then center the remaining sheet...
	# it's all intuitive"): no how-to words under the map; Help keeps them (help.gd, Walking).
	_make_picture()
	_show_world()
	hide()


## The land's picture, a pixel a tile, from the map's cells (0.79: made again when the map changes).
func _make_picture() -> void:
	var map = world.map
	_tex_map = String(world.map_id)
	var colours := {}
	var ids: Array = map.terrain_ids  # the order map.cells indexes
	for id in ids:
		colours[id] = OldMap.muted(OldMap.ground_colour(defs, id))   # 0.92: the land drawn as on an old map, toward the parchment
	# Three bytes a tile straight from the map's cells: a set_pixel a tile was a third of a
	# second once the map grew (slice 7).
	var rgb: Array[PackedByteArray] = []
	for id in ids:
		var c8: Color = colours[id]
		rgb.append(PackedByteArray([c8.r8, c8.g8, c8.b8]))
	var cells: PackedByteArray = map.cells
	var data := PackedByteArray()
	data.resize(cells.size() * 3)
	for i in cells.size():
		var px: PackedByteArray = rgb[cells[i]]
		data[i * 3] = px[0]
		data[i * 3 + 1] = px[1]
		data[i * 3 + 2] = px[2]
	_base = data
	_terrain_rgb = rgb
	_built_key = []
	_tex = ImageTexture.create_from_image(Image.create_from_data(map.width, map.height, false, Image.FORMAT_RGB8, data))
	_refresh_built()


# --- 0.91.1 (playtest: "New villages paths don't show on the minimap, they should. New villages look
# like empty space"): the picture was the map's terrain alone, made once a map, so whatever the world
# built since (a founded village's huts and fields, a path laid or worn, a building raised later, the
# ground grubbed or quarried) never showed. Now the terrain picture is kept (`_base`) and what stands
# on it is painted over a copy whenever it changes (`_built_key`: the paths' and structures' marks, the
# ground worked): the paths in their earth or stone, what is built in timber brown, fields tilled.
# Read when the minimap is open (refresh_fog's quarter second) and on opening; one copy of the bytes
# and a pass over the paths and structures when anything changed, nothing otherwise.
const BUILT := Color("5e3d24")      # a building's footprint, darker than the village's earth (0.92.1: inked darker: on a village's old ground the 0.91.1 brown hardly showed)
const FIELD := Color("b39a5c")      # a field, tilled
const PEN := Color("8a6a44")        # 0.93: a pen's hurdles, round its edge only (lighter than a building)
const PATH_RGB := {"stone_path": Color("a8a296"), "worn_path": Color("c2a272")}
var _base := PackedByteArray()      # the terrain picture's bytes (RGB), as the map gave it
var _terrain_rgb: Array = []        # the terrain's colour by map.terrain_ids index
var _built_key := []                # what the picture last had painted on it
var built_drawn := {"paths": 0, "built": 0, "fields": 0, "pens": 0}   # what the last painting put down, for the checks
var painted := PackedByteArray()    # the picture's bytes as last painted (RGB; for the checks: a texture's image is empty headless)

func _refresh_built() -> void:
	if world == null or _tex == null or _base.is_empty():
		return
	var home = world.entities.get(world.homestead)
	var worked: Array = home.ai.get("worked", []) if home != null else []
	var key := [String(world.map_id), int(world.paths_rev), world.paths.size(), int(world.structures_gen), world.structures.size(), worked.size()]
	if key == _built_key:
		return
	_built_key = key
	var map = world.map
	var w: int = map.width
	var data := _base.duplicate()
	var put := func(i: int, c: Color):
		data[i * 3] = c.r8
		data[i * 3 + 1] = c.g8
		data[i * 3 + 2] = c.b8
	for entry in worked:   # the ground as the world has worked it (rubble, grubbed grass)
		var bits := String(entry).split(",")
		if bits.size() == 3:
			var q := Vector2i(int(bits[0]), int(bits[1]))
			if map.in_bounds(q):
				var px: PackedByteArray = _terrain_rgb[map.cells[q.y * w + q.x]]
				data[(q.y * w + q.x) * 3] = px[0]
				data[(q.y * w + q.x) * 3 + 1] = px[1]
				data[(q.y * w + q.x) * 3 + 2] = px[2]
	built_drawn = {"paths": 0, "built": 0, "fields": 0, "pens": 0}
	var road: Color = BY_ID["path"]
	for i in world.paths:
		if int(i) >= 0 and int(i) < map.cells.size():
			put.call(int(i), PATH_RGB.get(String(world.paths[i]), road))
			built_drawn.paths += 1
	for st in world.structures:
		var d: Dictionary = defs.get_def("structures", String(st.type))
		if not d.has("build") or d.has("loose") or d.has("raft") or d.has("grows") or d.has("finds") or st.get("pos") == null:
			continue
		var field: bool = Farming.is_field(defs, st)
		var c: Color = FIELD if field else (road if d.has("bridge") else BUILT)
		var fp: Array = d.get("footprint", [1, 1])
		var pen: bool = d.has("pen_room")   # 0.93 (playtest: "pens aren't solid blocks"): a pen is its hurdles, the ground inside left as it is
		for dy in int(fp[1]):
			for dx in int(fp[0]):
				if pen and dx > 0 and dy > 0 and dx < int(fp[0]) - 1 and dy < int(fp[1]) - 1:
					continue
				var q := Vector2i(int(st.pos[0]) + dx, int(st.pos[1]) + dy)
				if map.in_bounds(q):
					put.call(q.y * w + q.x, PEN if pen else c)
		if pen:
			built_drawn.pens += 1
		if field:
			built_drawn.fields += 1
		else:
			built_drawn.built += 1
	painted = data
	_tex.update(Image.create_from_data(w, map.height, false, Image.FORMAT_RGB8, data))


## The title: the land's name (0.79: this map's, on a world of maps) and how much of it is explored.
## 0.92 (designer): "<region> - this region"; the explored share on its own line under it.
func _name_title() -> void:
	_title.text = "This region" if _land == "" else "%s - this region" % _land
	_explored_words.text = "" if _explored < 0 else "%d%% explored" % _explored
	_fit_title()


## 1.0 (minimap_title; the designer: the minimap "still says 'Hazelmarch - this regio'"): the title
## was clipped to the room beside the zoom. Now its type steps down to fit the room it has (15 to
## TITLE_LEAST), and a name too long even then wraps onto a second line: never cut short.
const TITLE_MOST := 15
const TITLE_LEAST := 11
func _fit_title() -> void:
	if _title == null:
		return
	var room := _title.size.x - 2.0
	if room <= 1.0:
		return
	var f: Font = _title.get_theme_font("font")
	var px := UI.px(TITLE_MOST)
	while px > UI.px(TITLE_LEAST) and f.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
		px -= 1
	_title.add_theme_font_size_override("font_size", px)
	var wrap := f.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room
	var mode := TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	if _title.autowrap_mode != mode:
		_title.autowrap_mode = mode


## 0.79: the world strip, on a world of maps: this land's name, where it lies, home.
func _show_world() -> void:
	var on := Atlas.on(world)
	_world_box.visible = on
	if not on:
		_land = ""
		_name_title()
		return
	var a: Dictionary = world.atlas
	var here := Atlas.map_name(a, String(world.cell))
	_land = here
	_name_title()
	var home := Atlas.home_key(world)
	world_grid.show_atlas(a, String(world.cell), home)
	var at := Atlas.cell_of(String(world.cell))
	var rows := int(a.get("rows", 4))   # 1.0: any number of rows (a world made before 1.0 is four deep)
	var where := ("in the %s, %s" % [OldMap.row_words(at.y, rows), OldMap.CLIMATE_WORD.get(OldMap.Climate.band_of(at.y, rows), "")]) if at.y >= 0 else "somewhere in the world"
	var hw := ""
	if home == String(world.cell):
		hw = "Home is here."
	elif home != "":
		hw = "Home is in %s." % Atlas.map_name(a, home)
	else:
		hw = "You have no home."
	_world_words.text = "%s: %s. %s East and west go round; north and south end." % [_land if _land != "" else "This land", where, hw]


## 0.50.1 (playtest: the wipe "crashed"): a world swapped in (wipe, import) is the one drawn.
## The map's own picture is the map's (the same for every world on it); the rest is read live.
func set_world(p_world) -> void:
	world = p_world
	_built_key = []   # (0.91.1: another world's buildings painted afresh)
	if String(world.map_id) != _tex_map:
		_make_picture()   # 0.79: another map of the world: its own picture
	_show_world()
	_ore_deposits()   # 0.58: (a new map: found again now, not when the map is next opened)
	if visible:
		refresh_fog()
		_marks.queue_redraw()


func toggle() -> void:
	visible = not visible
	if visible:
		_show_world()
		_fit()
		refresh_fog()
		var pc = world.pc_entity()
		centre = Vector2(pc.pos) + Vector2(0.5, 0.5) if pc != null and pc.pos != null else Vector2(world.map.width, world.map.height) * 0.5
		_touches = {}
		_pinch = {}
		_hold = {}
		_settle()


## 0.74: the realm's overlay shown or hidden, and the choice kept.
func set_realm(on: bool) -> void:
	realm_shown = on
	if realm_switch != null and realm_switch.button_pressed != on:
		realm_switch.set_pressed_no_signal(on)
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("map", "realm", on)
	cfg.save(settings_path)
	if _marks != null:
		_marks.queue_redraw()


## 0.74: the kept choice (shown, with none kept).
func load_realm() -> void:
	var cfg := ConfigFile.new()
	realm_shown = bool(cfg.get_value("map", "realm", true)) if cfg.load(settings_path) == OK else true
	if realm_switch != null:
		realm_switch.set_pressed_no_signal(realm_shown)


## 0.67: shown again as it was left (after a flag's sheet: the same zoom, the same place).
func reopen() -> void:
	if visible:
		return
	visible = true
	refresh_fog()
	_touches = {}
	_pinch = {}
	_hold = {}
	_settle()


# --- 0.59: zoom and pan -------------------------------------------------------------------------

## View pixels a tile.
func scale_px() -> float:
	return _view_size().x / float(world.map.width) * zoom


func _view_size() -> Vector2:
	return _view.size if _view.size.x > 0.0 else _view.custom_minimum_size


## The tile at the view's top-left corner.
func origin() -> Vector2:
	var span := Vector2(world.map.width, world.map.height) / zoom
	return centre - span * 0.5


## Where a tile point falls in the view.
func to_view(p: Vector2) -> Vector2:
	return (p - origin()) * scale_px()


func to_tile(v: Vector2) -> Vector2:
	return v / scale_px() + origin()


## Zoom by `k`, keeping the tile under `at` (view coordinates; the middle when not given) where it is.
func zoom_by(k: float, at := Vector2(-1, -1)) -> void:
	set_zoom(zoom * k, at)


func set_zoom(z: float, at := Vector2(-1, -1)) -> void:
	if at.x < 0.0:   # (the buttons: about the player while they're in view, else the middle)
		at = _view_size() * 0.5
		var pc = world.pc_entity()
		if pc != null and pc.pos != null:
			var p := to_view(Vector2(pc.pos) + Vector2(0.5, 0.5))
			if Rect2(Vector2.ZERO, _view_size()).has_point(p):
				at = p
	var tile := to_tile(at)
	zoom = clampf(z, 1.0, MAX_ZOOM)
	centre += tile - to_tile(at)
	_settle()


func pan_px(d: Vector2) -> void:
	centre -= d / scale_px()
	_settle()


## The centre kept so the view stays on the map; the fog laid under the same transform.
func _settle() -> void:
	var span := Vector2(world.map.width, world.map.height) / zoom
	var full := Vector2(world.map.width, world.map.height)
	centre = Vector2(clampf(centre.x, span.x * 0.5, full.x - span.x * 0.5), clampf(centre.y, span.y * 0.5, full.y - span.y * 0.5))
	var k := scale_px()
	_fog.position = -origin() * k
	_fog.size = full * k
	if _zoom_label != null:
		_zoom_label.text = "" if zoom <= 1.001 else "×%s" % (str(snappedf(zoom, 0.1)).trim_suffix(".0"))
	_view.queue_redraw()
	_marks.queue_redraw()


func _view_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		_touched = true
		_hold_input(ev.pressed, ev.position, _touches.size() + (1 if ev.pressed and not _touches.has(ev.index) else 0))
		if ev.pressed:
			_touches[ev.index] = ev.position
			if ev.double_tap:
				if zoom >= MAX_ZOOM - 0.01:
					set_zoom(1.0)
				else:
					zoom_by(STEP, ev.position)
		else:
			_touches.erase(ev.index)
		_pinch = {}
		if _touches.size() == 2:
			var ps: Array = _touches.values()
			_pinch = {"d": maxf(1.0, (ps[0] - ps[1]).length()), "z": zoom, "at": to_tile((ps[0] + ps[1]) * 0.5)}
		_view.accept_event()
	elif ev is InputEventScreenDrag:
		_hold_moved(ev.position)
		_touches[ev.index] = ev.position
		if _touches.size() >= 2 and not _pinch.is_empty():
			var ps: Array = _touches.values()
			var mid: Vector2 = (ps[0] + ps[1]) * 0.5
			zoom = clampf(float(_pinch.z) * (ps[0] - ps[1]).length() / float(_pinch.d), 1.0, MAX_ZOOM)
			centre += Vector2(_pinch.at) - to_tile(mid)   # the tile under the fingers stays under them
			_settle()
		elif _touches.size() == 1:
			pan_px(ev.relative)
		_view.accept_event()
	elif ev is InputEventMagnifyGesture:
		zoom_by(ev.factor, ev.position)
		_view.accept_event()
	elif ev is InputEventPanGesture:
		pan_px(-ev.delta * 8.0)
		_view.accept_event()
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1.25, ev.position)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(0.8, ev.position)
		elif ev.button_index == MOUSE_BUTTON_LEFT and ev.double_click and _touches.is_empty():   # (a touch's own mouse echo is not a second double tap)
			zoom_by(STEP, ev.position)
		elif ev.button_index == MOUSE_BUTTON_LEFT and not _touched:
			_hold_input(true, ev.position, 1)   # 0.67: (the mouse, where there is no touch: a desk, the checks)
	elif ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and not _touched:
		_hold_input(false, ev.position, 0)
	elif ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and _touches.is_empty():
		if not _touched:
			_hold_moved(ev.position)
		pan_px(ev.relative)


# --- 0.67: flags ---------------------------------------------------------------------------------

## A finger (or the mouse) down or up at `at` (view coordinates); `fingers`: how many are down now.
## Down with one: a hold begins. Up before LONG_MS without moving: a tap (on a flag: read it).
func _hold_input(down: bool, at: Vector2, fingers: int) -> void:
	if down and _note != null:
		_note.hide()
	if down:
		_hold = {"at": at, "ms": Time.get_ticks_msec(), "moved": false} if fingers == 1 else {}
		return
	if not _hold.is_empty() and not bool(_hold.moved) and Time.get_ticks_msec() - int(_hold.ms) < LONG_MS:
		var id := flag_at(at)
		if id != -1:   # (an asked flag's id is below zero: Flags.ASKED_ID)
			_hold = {}
			flag_tapped.emit(id)
			return
		var site = site_at(at)   # 0.72.1: a ruin found: what it is
		if site != null:
			_hold = {}
			tell(site_words(defs, site, true), at)
			return
		var r := rumour_at(at)   # 1.5 (rumour_tapped): a question mark: what they say is there
		if not r.is_empty():
			_hold = {}
			tell(rumour_words(r), at)
			return
	_hold = {}


## 1.5: what a tap on the map is told, in a note on the map itself, at the end of it away from the tap; it goes
## at the next touch, or in time to have read it. (A toast sits behind the open map: 0.86.)
var _note: PanelContainer
var _note_label: Label
var _note_left := 0.0

func tell(words: String, at: Vector2) -> void:
	if _note == null:
		_note = PanelContainer.new()
		var look := StyleBoxFlat.new()
		look.bg_color = Palette.PANEL
		look.border_color = Palette.BUTTON_BORDER
		look.set_border_width_all(2)
		look.set_corner_radius_all(4)
		look.set_content_margin_all(8)
		_note.add_theme_stylebox_override("panel", look)
		_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_note_label = UI.label("", 14, Palette.TEXT)
		_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_note_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_note.add_child(_note_label)
		_view.add_child(_note)
	_view.move_child(_note, -1)
	_note_label.custom_minimum_size.x = _view.size.x - 12.0 - 16.0   # (as wide as it will be, or it wraps a letter a line the first time)
	_note_label.size.x = _note_label.custom_minimum_size.x
	_note_label.text = words
	_note_left = maxf(4.0, words.length() / 12.0)
	var high := at.y > _view.size.y * 0.5
	_note.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if high else Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 6)
	_note.grow_vertical = Control.GROW_DIRECTION_END if high else Control.GROW_DIRECTION_BEGIN
	_note.show()
	_note.reset_size()


## The note's words while it is up ("" for none).
func told() -> String:
	return _note_label.text if _note != null and _note.visible else ""


func _hold_moved(at: Vector2) -> void:
	if not _hold.is_empty() and (at - Vector2(_hold.at)).length() > HOLD_SLOP:
		_hold.moved = true


## Each frame while open: a hold kept LONG_MS without moving asks for a flag at its tile.
func _hold_step() -> void:
	if _hold.is_empty() or bool(_hold.moved) or Time.get_ticks_msec() - int(_hold.ms) < LONG_MS:
		return
	var at: Vector2 = _hold.at
	_hold = {}
	_touches = {}
	_pinch = {}
	var t := to_tile(at)
	var tile := Vector2i(clampi(int(floor(t.x)), 0, world.map.width - 1), clampi(int(floor(t.y)), 0, world.map.height - 1))
	flag_wanted.emit(tile)


## The pennant's foot on the view for a flag.
func flag_foot(f: Dictionary) -> Vector2:
	return to_view(Vector2(int(f.x) + 0.5, int(f.y) + 0.5))


## The flag under `at` (view coordinates), the nearest if several; -1 for none. An asked flag's id
## is Flags.ASKED_ID or below.
func flag_at(at: Vector2) -> int:
	var best := -1
	var bd := INF
	for list in [Flags.all(world), _asked if realm_shown else []]:   # (0.74: help's flags with the realm)
		for f in list:
			var foot := flag_foot(f)
			if FlagMarks.hit_rect(foot, FLAG_H).grow(6.0).has_point(at):
				var d := at.distance_to(foot - Vector2(0.0, FLAG_H * 0.5))
				if d < bd:
					bd = d
					best = int(f.id)
	return best


## 0.72.1 (playtest: "does zooming in on the minimap name the ruins?"): the ruins and sites found
## (seen), as they are drawn: [[site, centre Vector2i], ...].
func seen_sites() -> Array:
	var out := []
	var b: PackedByteArray = Explore.grid(world, defs)
	for site in Explore.sites(world, defs):
		var c := Explore.centre(defs, site)
		if Explore.seen_in(b, world.map, c):
			out.append([site, c])
	return out


## The ruin found under `at` (view coordinates), the nearest; null for none.
func site_at(at: Vector2):
	var best = null
	var bd := SITE_HIT
	for sc in seen_sites():
		var d := at.distance_to(to_view(Vector2(sc[1])))
		if d <= bd:
			bd = d
			best = sc[0]
	return best


## 1.5 (rumour_tapped; the designer: "Tapping a rumour question mark on the map should tell me what the rumour
## is"): the rumours drawn as question marks, each as its piece of news ({k, s, x, y}).
func rumours() -> Array:
	var out := []
	for site in Explore.heard_unseen(world, defs):
		var c := Explore.centre(defs, site)
		out.append({"k": "site", "s": String(site.type), "x": c.x, "y": c.y})
	for r in HerdTales.unseen(world):   # 1.6
		out.append({"k": "herd", "s": String(r[3]), "n": int(r[4]), "t": int(r[5]), "x": int(r[1]), "y": int(r[2])})
	for r in Whereabouts.unseen(world, defs):   # 1.6
		out.append({"k": "way", "p": String(r.p), "t": int(r.t), "x": int(r.x), "y": int(r.y)})
	for r in Tales.unseen(world):
		out.append({"k": String(r[2]), "s": String(r[4]) if r.size() > 4 else "", "x": int(r[0]), "y": int(r[1])})
	return out


## 1.6 (rumour_colours): the kinds of rumour marked now, in the legend's order.
func rumour_kinds() -> Array:
	var there := {}
	for r in rumours():
		there[r.k] = true
	return RUMOUR.keys().filter(func(k): return there.has(k))


## The legend made again when the kinds marked have changed (looked at as often as the fog).
func _refresh_legend() -> void:
	var now := rumour_kinds()
	if now == _legend_of:
		return
	_legend_of = now
	for c in legend.get_children():
		legend.remove_child(c)
		c.queue_free()
	if now.is_empty():
		return
	legend.add_child(_legend_word("Rumours:", Palette.MUTED))
	for k in now:
		var mark := Control.new()
		mark.custom_minimum_size = Vector2(UI.px(LEGEND_H), UI.px(LEGEND_H))
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.draw.connect(func(): rumour_mark(mark, mark.size * 0.5, 7.0, k))
		legend.add_child(mark)
		legend.add_child(_legend_word(String(RUMOUR[k][2]), OldMap.INK))


func _legend_word(words: String, colour: Color) -> Label:
	var l := UI.label(words, 12, colour)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_FILL
	return l


## A rumour's question mark on `ci`, in its kind's colour and frame, `r` from its middle to its edge.
static func rumour_mark(ci: CanvasItem, c: Vector2, r: float, kind: String) -> void:
	var how: Array = RUMOUR.get(kind, RUMOUR.site)
	var col: Color = how[0]
	if how[1] == "round":
		ci.draw_circle(c, r, RUMOUR_FILL)
		ci.draw_arc(c, r, 0.0, TAU, 24, col, 1.8, true)
	elif how[1] == "house":   # (a gable end)
		var h := PackedVector2Array([c + Vector2(-r, r), c + Vector2(-r, -r * 0.45), c + Vector2(0.0, -r * 1.35), c + Vector2(r, -r * 0.45), c + Vector2(r, r), c + Vector2(-r, r)])
		ci.draw_colored_polygon(h.slice(0, 5), RUMOUR_FILL)
		ci.draw_polyline(h, col, 1.8, true)
	else:
		var turn := PI * 0.25 if how[1] == "square" else 0.0
		var reach := r * 1.2
		var pts := PackedVector2Array()
		for i in 5:
			pts.append(c + Vector2.from_angle(turn + TAU * 0.25 * i) * reach)
		ci.draw_colored_polygon(pts.slice(0, 4), RUMOUR_FILL)
		ci.draw_polyline(pts, col, 1.8, true)
	var f := UI.font(600)
	var fs := UI.px(11)
	var qw := f.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(f, c + Vector2(-qw * 0.5, fs * 0.35), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## The question mark under `at` (view coordinates), the nearest; {} for none.
func rumour_at(at: Vector2) -> Dictionary:
	var best := {}
	var bd := RUMOUR_HIT
	for r in rumours():
		var d := at.distance_to(to_view(Vector2(int(r.x) + 0.5, int(r.y) + 0.5)))
		if d <= bd:
			bd = d
			best = r
	return best


## What was said of it, as it was told, with the way there from where you stand now. A false one reads as a
## true one does: only going there tells.
func rumour_words(r: Dictionary) -> String:
	return NewsText.words(world, defs, r, world.pc_entity())


## A ruin's name and how far it has been searched: "Mason's ruin (2 left)" on the map, "Mason's
## ruin: 2 searches left." in a toast (`whole`); "(searched out)" once it's picked over.
static func site_words(p_defs, site, whole := false) -> String:
	var d: Dictionary = p_defs.get_def("structures", site.type)
	var label := String(d.get("label", "Ruin"))
	if Ruins.picked_over(p_defs, site):
		return ("%s: searched out." if whole else "%s (searched out)") % label
	var left := maxi(0, int(d.get("searches", 1)) - int(site.get("searched", 0)))
	if whole:
		return "%s: %d search%s left." % [label, left, "" if left == 1 else "es"]
	return "%s (%d left)" % [label, left]


## 1.6 (village_whereabouts; the designer: "What you've suggested sounds good": "a faint name with a ? in about
## the right place until you've seen it"): the villages told of and not yet seen, each name above its mark; one that
## would run into another name is left out until zoomed in.
func told_names(taken: Array) -> Array:
	var items := []
	for r in Whereabouts.unseen(world, defs):
		items.append({"area": Rect2i(int(r.x), int(r.y) - ceili(9.0 / scale_px()), 1, 1), "label": Places.label(world, String(r.p))})
	return place_names(items, scale_px(), _view.size, UI.font(600), UI.px(10), origin(), taken, false)


## The ruins' names where each fits, after the places' (`taken`: the places' boxes), once zoomed
## in to SITE_NAMES_ZOOM; one that would run into another name is left unnamed. As place_names.
func site_names(taken: Array) -> Array:
	if zoom < SITE_NAMES_ZOOM - 0.001:
		return []
	var s := scale_px()
	var items := []
	for sc in seen_sites():
		var fp: Array = defs.get_def("structures", sc[0].type).footprint
		items.append({"area": Rect2i(int(sc[0].pos[0]), int(sc[0].pos[1]), int(fp[0]), int(fp[1])), "label": site_words(defs, sc[0])})
	return place_names(items, s, _view.size, UI.font(600), UI.px(10), origin(), taken, false)


## The flags of what the player said yes to, as the map last looked (Flags.asked).
func asked_flags() -> Array:
	return _asked


## 0.40: the fog made again from the household's explored map, if it has changed. And the flags of
## what the player said yes to (Flags.asked) looked at again, as often (opened, and four times a second).
func refresh_fog() -> void:
	_refresh_built()   # 0.91.1: what has been built since, painted on
	_refresh_legend()
	_asked = Flags.asked(world, defs)
	_bands = Trip093.flags(world)
	var b: PackedByteArray = Explore.grid(world, defs)
	var home = world.entities.get(world.homestead)
	var s: String = String(home.ai.get("seen", "")) if home != null else ""
	if s == _fog_s and _fog.texture != null:
		return
	_fog_s = s
	var img := Image.create_from_data(Explore.cells_w(world.map), Explore.cells_h(world.map), false, Image.FORMAT_L8, b)
	if _fog.texture is ImageTexture and Vector2i(_fog.texture.get_size()) == img.get_size():
		_fog.texture.update(img)
	else:
		_fog.texture = ImageTexture.create_from_image(img)
	_explored = roundi(Explore.share(world, defs) * 100.0)
	_name_title()


func _fit() -> void:
	var side := minf(get_viewport_rect().size.x - 56.0, 360.0)
	_view.custom_minimum_size = Vector2(side, side * world.map.height / float(world.map.width))


func _process(delta: float) -> void:
	if _note != null and _note.visible:
		_note_left -= delta
		if _note_left <= 0.0 or not visible:
			_note.hide()
	if visible:
		_t += delta
		_fog_t += delta
		if _fog_t >= 0.25:   # walking with the map open fills it in as you go
			_fog_t = 0.0
			refresh_fog()
		_hold_step()   # 0.67: a hold long enough places a flag
		if _view.size != _laid_size:   # 0.59: the fog follows the view's size and zoom
			_laid_size = _view.size
			_settle()
		_view.queue_redraw()
		_marks.queue_redraw()

var _laid_size := Vector2.ZERO


## 0.58: the map's ore deposits: runs of touching ore tiles (8 ways), found once a map (ore is
## mined, never used up, so the ground keeps them). Each is its middle tile (the run's tile
## nearest its centre) and a few of its tiles to test for having been seen.
func _ore_deposits() -> Array:
	var map = world.map
	var key := "%s:%d:%d" % [map.id, map.width, map.height]
	if key == _ore_key:
		return _ore
	_ore_key = key
	_ore = []
	var kinds := PackedByteArray()
	for i in map.terrain_ids.size():
		kinds.append(1 if "ore" in defs.get_def("terrain", String(map.terrain_ids[i])).get("tags", []) else 0)
	var cells: PackedByteArray = map.cells
	var taken := {}
	for i in cells.size():
		if kinds[cells[i]] == 0 or taken.has(i):
			continue
		var run := []
		var todo := [i]
		taken[i] = true
		while not todo.is_empty():
			var j: int = todo.pop_back()
			var p := Vector2i(j % map.width, j / map.width)
			run.append(p)
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var q := p + Vector2i(dx, dy)
					if (dx != 0 or dy != 0) and map.in_bounds(q):
						var k: int = q.y * map.width + q.x
						if not taken.has(k) and kinds[cells[k]] != 0:
							taken[k] = true
							todo.append(k)
		var mid := Vector2.ZERO
		for p in run:
			mid += Vector2(p)
		mid /= float(run.size())
		var best: Vector2i = run[0]
		for p in run:
			if Vector2(p).distance_squared_to(mid) < Vector2(best).distance_squared_to(mid):
				best = p
		var sample := []
		var step := maxi(1, run.size() / 8)
		for n in range(0, run.size(), step):
			sample.append(run[n])
		_ore.append([best, sample])
	return _ore


func _draw_map() -> void:
	var k := scale_px()
	_view.draw_texture_rect(_tex, Rect2(-origin() * k, Vector2(world.map.width, world.map.height) * k), false)   # (0.59: scaled, clipped by the view)


## Everything over the fog (0.40: only where seen).
## 0.59 (playtest: "BrackenforEastmere"): the places' names, each where it doesn't run into one
## already placed: over the place, else under it, else a line higher or lower, else smaller; the
## last resort is over the place as before. [[text, baseline position, font size]].
## (Static over plain values so a check can lay out any set of places.) 0.72.1: `p_taken`, the boxes
## of names already placed (added to as these are), and `crowded` false to leave out a name that
## fits nowhere rather than lay it over the others (the ruins' names); each entry then carries its box.
static func place_names(places: Array, s: float, size: Vector2, f: Font, fs: int, from := Vector2.ZERO, p_taken = null, crowded := true) -> Array:   # 0.59: `from`, the tile at the view's corner
	var out := []
	var taken: Array = [] if p_taken == null else p_taken
	for p in places:
		var r: Rect2i = p.area
		var label := String(p.label)
		var cx: float = (r.position.x + r.size.x * 0.5 - from.x) * s
		var top: float = (r.position.y - from.y) * s
		var bottom: float = (r.position.y + r.size.y - from.y) * s
		if cx < 0.0 or cx > size.x or bottom < 0.0 or top > size.y:
			continue   # (zoomed in: off the view)
		var chosen := []
		for size_try in [fs, maxi(8, roundi(fs * 0.8))]:
			var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_try).x
			var x := clampf(cx - w * 0.5, 2.0, size.x - w - 2.0)
			for base in [maxf(top - 4.0, size_try), bottom + size_try, top - 4.0 - size_try, bottom + 2.0 * size_try]:
				if base < size_try or base > size.y - 2.0:
					continue
				var box := Rect2(x - 2.0, base - size_try * 0.8, w + 4.0, size_try)
				if taken.all(func(t): return not t.intersects(box)):
					chosen = [label, Vector2(x, base), size_try, box]
					break
			if not chosen.is_empty():
				break
		if chosen.is_empty() and not crowded:
			continue
		if chosen.is_empty():
			var w0 := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var at := Vector2(clampf(cx - w0 * 0.5, 2.0, size.x - w0 - 2.0), maxf(top - 4.0, fs))
			chosen = [label, at, fs, Rect2(at.x - 2.0, at.y - fs * 0.8, w0 + 4.0, fs)]
		taken.append(chosen[3])
		out.append(chosen.slice(0, 3) if crowded else chosen)
	return out


## 0.69 (the Realm: "a map overlay with pact lines and protected villages tinted"): each pact a line
## between its villages' middles (both seen): a protection solid, an alliance dashed; a protected
## village's land tinted. The player's village's pacts in leaf green, the rest in ember.
func _draw_pacts(b: PackedByteArray, s: float, o: Vector2) -> void:
	var home := Places.home_id(world, world.pc_entity()) if world.pc_entity() != null else ""
	for p in Pacts.all(world):
		var a := String(p.a)
		var bb := String(p.b)
		var ra: Rect2i = Places.area(world, a)
		var rb: Rect2i = Places.area(world, bb)
		if ra.size == Vector2i.ZERO or rb.size == Vector2i.ZERO:
			continue
		var ca := Vector2(ra.position) + Vector2(ra.size) * 0.5
		var cb := Vector2(rb.position) + Vector2(rb.size) * 0.5
		if not Explore.seen_in(b, world.map, Vector2i(ca)) or not Explore.seen_in(b, world.map, Vector2i(cb)):
			continue
		var col := PACT_MINE if a == home or bb == home else PACT_OTHER
		pacts_drawn += 1
		var va := (ca - o) * s
		var vb := (cb - o) * s
		if String(p.kind) == "protection":
			var r := Rect2((Vector2(rb.position) - o) * s, Vector2(rb.size) * s)
			_marks.draw_rect(r.grow(2.0), Color(col, 0.35))
			_marks.draw_rect(r.grow(2.0), Palette.OUTLINE, false, 1.0)
			_marks.draw_line(va, vb, Palette.OUTLINE, 5.0)
			_marks.draw_line(va, vb, col, 3.0)
			_marks.draw_circle(vb, 5.5, Palette.OUTLINE)   # (the protected end: a shield's boss)
			_marks.draw_circle(vb, 4.5, col)
			_marks.draw_circle(vb, 1.8, Palette.ON_MAP)
		else:
			_marks.draw_dashed_line(va, vb, Palette.OUTLINE, 5.0, 7.0)
			_marks.draw_dashed_line(va, vb, col, 3.0, 7.0)
			for v in [va, vb]:
				_marks.draw_circle(v, 3.5, Palette.OUTLINE)
				_marks.draw_circle(v, 2.5, col)


## 0.72 (playtest: "'The homestead' as an area defined on the map"; then "Other villages areas
## outlined too... yes. Let's get some civ culture war type shit going on"): every village's ground
## the map shows (view/borders.gd: the names' own rule, a place seen), as the main map draws it: the
## player's home a pale parchment patch in a thin dark line, every other village a faint fill of its
## own colour in a line of it. Lines sit inside their own ground, so touching grounds show both.
## 0.72.1: the fill stays here; the main map draws the line alone (MapView._draw_area).
var ground_drawn := {"fill": 0, "line": 0}   # what the last drawing put down, for the checks

func _draw_home(b: PackedByteArray, s: float, o: Vector2) -> void:
	ground_drawn = {"fill": 0, "line": 0}
	var pc = world.pc_entity()
	var home := Places.home_id(world, pc) if pc != null else ""
	for p in Borders.bands_shown(world, defs, b):   # 0.85: a band's ground: the thin influence line in its colour, no land border, no fill
		var bg: Rect2i = p.border
		ground_drawn["band"] = int(ground_drawn.get("band", 0)) + 1
		_marks.draw_rect(Rect2((Vector2(bg.position) - o) * s, Vector2(bg.size) * s).grow(-0.5), Color(Palette.OUTLINE if p.id == home else Borders.colour_of(world, p.id, home), 0.5), false, 1.0)
	for p in Borders.shown(world, defs, home, b):
		var a: Rect2i = p.area
		var r := Rect2((Vector2(a.position) - o) * s, Vector2(a.size) * s)
		var e := r.grow(-0.75) if r.size.x > 3.0 and r.size.y > 3.0 else r
		ground_drawn.fill += 1
		ground_drawn.line += 1
		var bd: Rect2i = p.get("border", a)
		if bd != a:   # 0.78: the border, its reach past the ground (sim/systems/culture.gd): a thin line, no fill
			var br := Rect2((Vector2(bd.position) - o) * s, Vector2(bd.size) * s)
			_marks.draw_rect(br.grow(-0.5), Color(Palette.OUTLINE if p.id == home else Borders.colour_of(world, p.id, home), 0.5), false, 1.0)
		if p.id == home:
			_marks.draw_rect(r, Color(Palette.ON_MAP, 0.14))
			_marks.draw_rect(e, Color(Palette.OUTLINE, 0.55), false, 1.0)
		else:
			var col := Borders.colour_of(world, p.id, home)
			_marks.draw_rect(r, Color(col, 0.2))
			_marks.draw_rect(e, Color(col, 0.9), false, 1.5 if s >= 2.0 else 1.0)


func _draw_marks() -> void:
	var size := _view.size
	var s := scale_px()
	var o := origin()
	var f := UI.font(600)
	var fs := UI.px(11)
	var b: PackedByteArray = Explore.grid(world, defs)
	for site in Explore.sites(world, defs):   # 0.40: ruins and sites, once seen
		if Explore.seen_in(b, world.map, Explore.centre(defs, site)):
			var c := (Vector2(Explore.centre(defs, site)) - o) * s
			var done: bool = Ruins.picked_over(defs, site)
			_marks.draw_rect(Rect2(c - Vector2(3.5, 3.5), Vector2(7, 7)), Palette.OUTLINE)
			_marks.draw_rect(Rect2(c - Vector2(2.5, 2.5), Vector2(5, 5)), SITE.lightened(0.35) if done else SITE)
	for dep in _ore_deposits():   # 0.58 (playtest: "minimap icons for discovered ore deposits... small icons"): one a deposit, once any of it is seen
		var seen := false
		for t in dep[1]:
			if Explore.seen_in(b, world.map, t):
				seen = true
				break
		if not seen:
			continue
		var c := (Vector2(dep[0]) + Vector2(0.5, 0.5) - o) * s
		_marks.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -3.5), c + Vector2(3.5, 0), c + Vector2(0, 3.5), c + Vector2(-3.5, 0)]), Palette.OUTLINE)
		_marks.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -2.3), c + Vector2(2.3, 0), c + Vector2(0, 2.3), c + Vector2(-2.3, 0)]), ORE)
		_marks.draw_rect(Rect2(c + Vector2(-1.0, -1.5), Vector2(1, 1)), ORE_HI)
	for r in rumours():   # ...and heard of, not yet found (0.96: a tale's the same; 1.6: in its kind's colour)
		rumour_mark(_marks, (Vector2(int(r.x) + 0.5, int(r.y) + 0.5) - o) * s, RUMOUR_R, String(r.k))   # (1.6, rumours_keep_still: they no longer swell and shrink: there are too many)
	var pcx = world.pc_entity()
	if pcx != null:   # 0.76: a hidden cache you know of (from a map) that nobody has opened: a red cross
		var all: Array = Maps.caches(world, defs)
		for i in Maps.marked(world, defs, pcx):
			var c := (Vector2(int(all[int(i)][0]), int(all[int(i)][1])) + Vector2(0.5, 0.5) - o) * s
			_marks.draw_line(c + Vector2(-3.5, -3.5), c + Vector2(3.5, 3.5), Palette.OUTLINE, 3.5)
			_marks.draw_line(c + Vector2(3.5, -3.5), c + Vector2(-3.5, 3.5), Palette.OUTLINE, 3.5)
			_marks.draw_line(c + Vector2(-3, -3), c + Vector2(3, 3), CACHE, 2.0)
			_marks.draw_line(c + Vector2(3, -3), c + Vector2(-3, 3), CACHE, 2.0)
	for s_def in world.structures:  # dwellings: a dark-wood dot each
		if int(defs.get_def("structures", s_def.type).get("capacity", 0)) > 0 and Explore.seen_in(b, world.map, Vector2i(int(s_def.pos[0]), int(s_def.pos[1]))):
			_marks.draw_rect(Rect2((Vector2(s_def.pos[0], s_def.pos[1]) - o) * s - Vector2.ONE, Vector2(4, 4)), Palette.BUTTON_BORDER)
	pacts_drawn = 0
	ground_drawn = {"fill": 0, "line": 0}
	if realm_shown:   # 0.74: the realm's overlay, unless switched off
		_draw_pacts(b, s, o)
		_draw_home(b, s, o)   # 0.72: every village's ground the map shows
	var taken := []
	for nm in place_names(world.map.places.filter(func(p): return Explore.seen_in(b, world.map, p.area.position + p.area.size / 2)), s, size, f, fs, o, taken):   # 0.40: a place not yet seen isn't on the map
		_marks.draw_string_outline(f, nm[1], nm[0], HORIZONTAL_ALIGNMENT_LEFT, -1, nm[2], 4, Palette.OUTLINE)
		_marks.draw_string(f, nm[1], nm[0], HORIZONTAL_ALIGNMENT_LEFT, -1, nm[2], Palette.ON_MAP)
	for nm in told_names(taken):   # 1.6: a village told of, by its question mark: a faint name
		_marks.draw_string_outline(f, nm[1], nm[0], HORIZONTAL_ALIGNMENT_LEFT, -1, nm[2], 3, Color(Palette.OUTLINE, 0.5))
		_marks.draw_string(f, nm[1], nm[0], HORIZONTAL_ALIGNMENT_LEFT, -1, nm[2], Color(Palette.ON_MAP, TOLD_ALPHA))
	for nm in site_names(taken):   # 0.72.1: zoomed in, the ruins found, named where they fit
		_marks.draw_string_outline(f, nm[1], nm[0], HORIZONTAL_ALIGNMENT_LEFT, -1, nm[2], 3, Palette.OUTLINE)
		_marks.draw_string(f, nm[1], nm[0], HORIZONTAL_ALIGNMENT_LEFT, -1, nm[2], SITE_NAME)
	for id in world.entity_ids():
		var e = world.entities[id]
		if id == world.pc or not e.alive or e.pos == null or e.tier != 1 or not Explore.seen_in(b, world.map, e.pos):
			continue
		if e.kind == "person":
			_marks.draw_circle((Vector2(e.pos) - o) * s, 2.5, Palette.OUTLINE)
			_marks.draw_circle((Vector2(e.pos) - o) * s, 1.5, Palette.ON_MAP_DANGER if e.hostile else Palette.ON_MAP)
		elif e.kind == "animal" and e.hostile:
			_marks.draw_circle((Vector2(e.pos) - o) * s, 2.5, Palette.ON_MAP_DANGER)
	for list in [Flags.all(world), _asked if realm_shown else []]:   # 0.67: the player's flags (their own marks: shown seen or not), and what they said yes to (0.74: with the realm)
		for fl in list:
			FlagMarks.pennant(_marks, flag_foot(fl), FLAG_H)
	for bf in _bands:   # 0.93: where the bands of theirs are headed, in each errand's colour
		FlagMarks.band_pennant(_marks, flag_foot(bf), FLAG_H, String(bf.k))
	var pc = world.pc_entity()
	if pc.pos != null:
		var at := (Vector2(pc.pos) - o) * s
		var pulse := 4.0 + 2.0 * sin(_t * 5.0)
		_marks.draw_circle(at, pulse + 1.5, Palette.OUTLINE)
		_marks.draw_circle(at, pulse, Palette.HEARTH)
		_marks.draw_circle(at, 1.5, Palette.ON_MAP)
