extends Control
## The almanac (0.28): everything the homestead's people have come across, a picture and a
## name a tile, in the order of the data; what hasn't been met yet is a question mark. A tap
## on a tile reads about it at the top. The controller (main.gd) says what is known
## (`open(known, ...)`) and what there is to say about each (`words`: key -> text).
## 0.82 UI: a search box over the groups: what has been found whose name has the word (from three
## letters, what is said about it too), within the group chosen; the unfound stay out of it.

signal closed

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const TileArt := preload("res://view/tile_art.gd")
const Almanac := preload("res://sim/systems/almanac.gd")

const GROUPS := [["All", ""], ["Things", "item"], ["Creatures", "animal"], ["Buildings", "structure"], ["Land", "terrain"], ["Crops", "crop"],
		["Magic", "spell"], ["Peoples", "people"], ["Hurts", "injury"], ["Sickness", "disease"]]   # (0.31+)
const COLUMNS := 4

var defs
var words: Callable          # key -> what to say about it
var _known := {}
var _group := ""
var _count: Label
var _groups_row: HFlowContainer
var _group_buttons := []
var _grid: GridContainer
var _card: PanelContainer
var _card_pic: TextureRect
var _card_title: Label
var _card_when: Label
var _card_body: Label
var _scroll: ScrollContainer
var _search: LineEdit   # 0.82
var _query := ""
var _said := {}         # key -> what is said of it, lower case (a search's, made once an opening)
## The keys the grid shows now, in order (for the checks).
var shown: Array = []


func build(insets: Vector2, p_defs) -> void:
	defs = p_defs
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make()
	var bg := ColorRect.new()
	bg.color = Palette.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", int(12 + insets.x))
	margin.add_theme_constant_override("margin_bottom", int(12 + insets.y))
	add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)
	var head := HBoxContainer.new()
	var title := UI.label("Almanac", 24, Palette.HEARTH)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(title)
	_count = UI.label("", 14, Palette.MUTED)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(_count)
	head.add_child(UI.button("Close", func():
		_search.release_focus()   # (the keyboard goes with the screen, as Help's)
		DisplayServer.virtual_keyboard_hide()
		closed.emit(), 88))
	box.add_child(head)
	_search = LineEdit.new()
	_search.placeholder_text = "Search"
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(0, 44)
	_search.add_theme_font_size_override("font_size", UI.px(15))
	var field := UI.frame(Palette.PANEL)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	for state in ["normal", "focus", "read_only"]:
		_search.add_theme_stylebox_override(state, field)
	_search.add_theme_color_override("font_color", Palette.TEXT)
	_search.add_theme_color_override("font_placeholder_color", Palette.MUTED)
	_search.add_theme_color_override("caret_color", Palette.HEARTH)
	_search.add_theme_color_override("clear_button_color", Palette.MUTED)
	_search.text_changed.connect(search)
	_search.text_submitted.connect(func(_t): _search.release_focus())
	box.add_child(_search)
	_groups_row = HFlowContainer.new()
	_groups_row.add_theme_constant_override("h_separation", 6)
	_groups_row.add_theme_constant_override("v_separation", 6)
	box.add_child(_groups_row)
	for g in GROUPS:
		var kind: String = g[1]
		var b := UI.button(g[0], func(): _show_group(kind))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 38)
		b.add_theme_font_size_override("font_size", UI.px(13))
		_groups_row.add_child(b)
		_group_buttons.append(b)
	# The card: what the tapped thing is.
	_card = PanelContainer.new()
	var csb := UI.frame(Palette.PANEL)
	csb.set_content_margin_all(10)
	_card.add_theme_stylebox_override("panel", csb)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 10)
	_card.add_child(crow)
	_card_pic = TextureRect.new()
	_card_pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_card_pic.custom_minimum_size = Vector2(72, 72)
	_card_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card_pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	crow.add_child(_card_pic)
	var cbox := VBoxContainer.new()
	cbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cbox.add_theme_constant_override("separation", 3)
	crow.add_child(cbox)
	_card_title = UI.label("", 18, Palette.HEARTH)
	cbox.add_child(_card_title)
	_card_when = UI.label("", 11, Palette.MUTED)
	cbox.add_child(_card_when)
	_card_body = UI.label("", 13, Palette.TEXT)
	cbox.add_child(_card_body)
	box.add_child(_card)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.steady_scroll(_scroll)
	_scroll.scroll_deadzone = 12
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	_scroll.add_child(_grid)
	hide()


## Opens the book: `known` is key -> the day first met; `p_words` says what there is to say.
func open(known: Dictionary, p_words: Callable, show_key := "") -> void:
	_known = known
	words = p_words
	_said = {}
	_query = ""
	_search.text = ""
	show()
	_show_group(_group)
	if show_key != "" and _known.has(show_key):
		_show(show_key)


func _show_group(kind: String) -> void:
	_group = kind
	for i in GROUPS.size():
		_group_buttons[i].set_pressed_no_signal(String(GROUPS[i][1]) == kind)
	for c in _grid.get_children():
		c.queue_free()
	var total := 0
	var found := 0
	var first := ""
	shown = []
	for key in Almanac.all_keys(defs):
		var k := String(key)
		total += 1
		found += 1 if _known.has(k) else 0
		if kind != "" and not k.begins_with(kind + ":"):
			continue
		if _query != "" and not matches(k):
			continue
		if first == "" and _known.has(k):
			first = k
		_grid.add_child(_tile(k))
		shown.append(k)
	_count.text = ("%d found" % shown.size()) if _query != "" else "%d of %d found" % [found, total]
	_scroll.scroll_vertical = 0
	if first != "":
		_show(first)
	else:
		_card_pic.texture = null
		_card_title.text = "Nothing here yet"
		_card_when.text = ""
		_card_body.text = ""   # (0.82: how things go in the book is Help's, Stories and history)
		if _query != "":
			_card_title.text = "Nothing found"


## 0.82: the search: what is typed narrows the grid (cleared, it is the whole group again).
func search(text: String) -> void:
	_query = text.strip_edges().to_lower()
	_show_group(_group)


## Whether a found thing answers the search: its name, or (three letters and more) what is said of it.
func matches(key: String) -> bool:
	if not _known.has(key):
		return false
	if label(key).to_lower().contains(_query):
		return true
	if _query.length() < 3 or not words.is_valid():
		return false
	if not _said.has(key):
		_said[key] = String(words.call(key)).to_lower()
	return String(_said[key]).contains(_query)


## A tile of the grid: the picture and the name, or a question mark.
func _tile(key: String) -> Control:
	var known: bool = _known.has(key)
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 86)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.disabled = not known
	b.focus_mode = Control.FOCUS_NONE
	var sb := UI.frame(Palette.PANEL if known else Palette.PANEL_HI)
	sb.set_content_margin_all(4)
	sb.shadow_size = 0
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, sb)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 4
	box.offset_right = -4
	box.offset_top = 4
	box.offset_bottom = -4
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(box)
	if known:
		var pic := TextureRect.new()
		pic.texture = picture(key)
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.custom_minimum_size = Vector2(0, 44)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(pic)
	else:
		var q := UI.label("?", 26, Palette.BORDER)
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(q)
	var name := UI.label(label(key) if known else "", 11, Palette.TEXT)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.max_lines_visible = 2
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name)
	if known:
		b.pressed.connect(func(): _show(key))
	return b


func _show(key: String) -> void:
	_card_pic.texture = picture(key)
	_card_title.text = label(key)
	_card_when.text = "%s · first met on day %d" % [{"item": "Thing", "animal": "Creature", "structure": "Building", "terrain": "Land", "crop": "Crop"}.get(key.get_slice(":", 0), ""), int(_known.get(key, 0)) + 1]
	_card_body.text = String(words.call(key)) if words.is_valid() else ""


## What a key is called.
func label(key: String) -> String:
	var kind := key.get_slice(":", 0)
	var id := key.get_slice(":", 1)
	var table: String = {"item": "items", "animal": "animals", "structure": "structures", "terrain": "terrain", "crop": "crops",
			"spell": "spells", "people": "peoples", "injury": "injuries", "disease": "diseases"}.get(kind, "")
	return String(defs.get_def(table, id).get("label", id)) if table != "" else id


## Its picture: an item's icon, an animal's sprite, a building as built, a tile of the land,
## a crop's harvest.
func picture(key: String) -> Texture2D:
	var kind := key.get_slice(":", 0)
	var id := key.get_slice(":", 1)
	match kind:
		"item":
			return UI.icon(defs, id)
		"animal":
			var d: Dictionary = defs.get_def("animals", id)
			return TileArt.animal(d, Color(String(d.get("colour", "#888888"))))
		"structure":
			var d: Dictionary = defs.get_def("structures", id)
			return TileArt.field(d, "ripe") if "field" in d.get("station_tags", []) else TileArt.structure(d)
		"terrain":
			return TileArt.terrain_picture(defs, id)
		"crop":
			var c: Dictionary = defs.get_def("crops", id)
			if not c.get("yields", []).is_empty():
				return UI.icon(defs, String(c.yields[0].item))
		"spell", "injury", "disease":
			return _glyph(kind, id)
		"people":
			return TileArt.person(Color("#8a7a62"), "%s folk" % id)
	return null


## 0.31+: a little picture for what has no sprite (a spell's sigil, a hurt's mark, a
## sickness's drop): drawn by view/pictures.gd since 0.39, which the sheets' icon rows share.
func _glyph(kind: String, id: String) -> Texture2D:
	return load("res://view/pictures.gd").glyph(defs, kind, id)
