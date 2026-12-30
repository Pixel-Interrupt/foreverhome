extends Control
## The credits: ansimuz's "Forest" (CC0, see CREDITS.md), a wood at dusk, drifting behind
## a roll of everyone whose work or ideas are in the game. Hold to hurry; Back to leave.
## The title is the cosy; this is where the teeth live.

signal closed

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Assets := preload("res://view/assets.gd")
const Words := preload("res://sim/core/words.gd")

const SCENE_H := 160.0
const ROLL := 34.0
const FAST := 5.0
const LAYERS := [
	["res://art/credits/parallax-forest-back-trees.png", 2.0],
	["res://art/credits/parallax-forest-lights.png", 3.0],
	["res://art/credits/parallax-forest-middle-trees.png", 5.0],
	["res://art/credits/parallax-forest-front-trees.png", 9.0],
]

# [heading, [lines...]]; a line is "name" or "name|detail"
const CREDITS := [
	["", ["Foreverhome|The village will outlive you."]],
	["Design and playtesting", ["The designer"]],
	["Built with", ["Claude Code|Anthropic"]],
	["Inspired by", ["RimWorld|Ludeon Studios", "Dwarf Fortress|Bay 12 Games", "Stardew Valley|ConcernedApe", "Terraria|Re-Logic", "Pokémon Red and Blue|Game Freak", "Albion Online|Sandbox Interactive"]],
	["Combat rules adapted from", ["Cairn|Yochai Gal · CC-BY-SA 4.0"]],
	["Title screen", ["Luis Zuno (ansimuz)|“Country Side” · CC0"]],
	["This screen", ["Luis Zuno (ansimuz)|“Forest” · CC0"]],
	["Between the lands", ["Luis Zuno (ansimuz)|“Gothicvania Town”, “Mountain at Dusk” · CC0; “Magic Cliffs” · CC-BY 3.0"]],
	["The land and its buildings", ["Kenney Vleugels, with Lynn Evers|“Roguelike/RPG pack” · CC0 (the well and the buildings' fittings drawn for this game in its manner)"]],
	["People", ["Kenney (kenney.nl)|“Roguelike Characters” · CC0"]],
	["Item icons", ["Henrique Lazarini (7Soul1)|“496 pixel art icons for medieval/fantasy RPG” · CC0 (the rest drawn for this game)"]],
	["Music", ["Alexandr Zhelanov|“Peaceful Place”, “Path to Lake Land”, “Mystery Forest”, “Dark Forest” · CC-BY 3.0 and 4.0",
		"Matthew Pablo|“Woodland Fantasy”, “Enchanted Festival”, “Soliloquy” · CC-BY 3.0",
		"RandomMind|“The Bard's Tale”, “The Old Tower Inn”, “Harvest Season”, “Exploration”, “Minstrel Dance”, “Battle”, “Rising Moon”, “Lament for a Warrior's Soul” · CC0",
		"cynicmusic|“Town Theme RPG”, “Dark Forest Theme” · CC0", "Kistol|“Snowfall” · CC0",
		"Tsorthan Grove|“The Winged Forest” · CC0", "pauliuw|“The Field of Dreams” · CC0"]],
	["Sound", ["Alexandr Zhelanov|“FreeEasyRPGSTRATEGYSounds” · CC-BY 4.0",
		"TinyWorlds, Wolfgang_, PagDev|forest, crickets, and fire · CC0"]],
	["Typeface", ["Sarah Cadigan-Fried|Jersey, Jacquarda Bastarda · SIL Open Font License"]],
	["Engine", ["Godot Engine|the Godot contributors · MIT"]],
]

## The closing poem (the designer, 2026-12-13): Old Irish beside Kuno Meyer's English, read
## line by line in both columns at once, each line lit left to right as it passes the
## reading line; one attribution under both.
const POEM_GA := ["Ind ráth h-i comair in dairfheda", "ba Bruidgi, ba Cathail,", "ba Áeda, ba h-Ailella,",
	"ba Conaing, ba Cúilíne,", "ocus ba Máele Dúin.", "In ráth d'éis cach ríg ar h-uair", "is na sluaig foöit i nh-úir."]
const POEM_EN := ["The fort over against the oak-wood,", "Once it was Bruidge's, it was Cathal's,", "It was Aed's, it was Ailill's,",
	"It was Conaing's, it was Cuiline's,", "And it was Maeldúin's.", "The fort remains after each in his turn,", "And the armies asleep in the ground."]
const POEM_BY := "Irish poem, c. 8th–9th century, author unknown. Translation adapted from Kuno Meyer, 1913."
const READ_AT := 0.55  # the reading line, a share of the screen's height
const READ_SPAN := 46.0  # pixels of scroll over which one line lights

## [dim label, lit label] per line, Irish and English in turn: the lit one shows its
## letters up to how far the line is read.
var poem_lines := []
var poem_box: Control

var _layers := []
var _t := 0.0
var _roll: VBoxContainer
var _fast := false


## The roll, with the artists whose pictures stand in place of the game's own (1.4) after the item icons'.
static func blocks() -> Array:
	var out := CREDITS.duplicate()
	var by := {}
	for id: String in Assets.rows():
		var r: Dictionary = Assets.row(id)
		if String(r.get("by", "")) != "":
			by[r.by] = by.get(r.by, []) + [String(r.licence)]
	if by.is_empty():
		return out
	var makers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/makers.json"))
	var lines := []
	for m: String in by:
		var licences := []
		for l: String in by[m]:
			if not l in licences:
				licences.append(l)
		var n: int = by[m].size()
		var link := String(makers[m].get("link", "")).trim_prefix("https://").trim_suffix("/")
		lines.append("%s|%s%s · %s" % [makers[m].name, "" if link == "" else link + " · ", "1 picture" if n == 1 else "%d pictures" % n, Words.and_list(licences)])
	lines.sort()
	var at := 0
	while at < out.size() and out[at][0] != "Item icons":
		at += 1
	out.insert(at + 1, ["Pictures", lines])
	return out


func build(insets: Vector2) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	theme = UI.make()
	clip_contents = true
	for l in LAYERS:
		_layers.append([Assets.scene(l[0]), l[1]])
	_roll = VBoxContainer.new()
	_roll.add_theme_constant_override("separation", 6)
	_roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_roll)
	for block in blocks():
		if block[0] != "":
			_roll.add_child(_line(String(block[0]).to_upper(), 13, Palette.on_map(Palette.HEARTH), 600))
		for line in block[1]:
			var parts: PackedStringArray = String(line).split("|")
			_roll.add_child(_line(parts[0], 30 if block[0] == "" and parts.size() > 1 else 20, Palette.ON_MAP, 700))
			if parts.size() > 1:
				_roll.add_child(_line(parts[1], 13, Color(Palette.ON_MAP, 0.85), 400))
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 26)
		_roll.add_child(gap)
	_add_poem()
	var back := UI.button("Close", func(): closed.emit(), 88)
	back.anchor_left = 1.0
	back.anchor_right = 1.0
	back.offset_left = -100
	back.offset_right = -12
	back.offset_top = 12 + insets.x
	back.offset_bottom = 60 + insets.x
	add_child(back)
	hide()


func _add_poem() -> void:
	var cols := GridContainer.new()
	cols.columns = 2  # a row a line, so a line that wraps keeps its pair beside it
	cols.add_theme_constant_override("h_separation", 12)
	cols.add_theme_constant_override("v_separation", 6)
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	poem_box = cols
	for i in POEM_GA.size():
		poem_lines.append(_poem_line(cols, POEM_GA[i]))
		poem_lines.append(_poem_line(cols, POEM_EN[i]))
	_roll.add_child(cols)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	_roll.add_child(gap)
	_roll.add_child(_line(POEM_BY, 12, Color(Palette.ON_MAP, 0.85), 400))
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(0, 40)
	_roll.add_child(tail)


## A poem line: the words dim, and over them the same words lit as far as they are read.
func _poem_line(col: Control, text: String) -> Array:
	var holder := MarginContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.custom_minimum_size = Vector2(60, 0)
	var dim := _line(text, 15, Color(Palette.ON_MAP, 0.45), 400)
	var lit := _line(text, 15, Palette.on_map(Palette.HEARTH).lightened(0.35), 400)
	for l in [dim, lit]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	lit.visible_ratio = 0.0
	holder.add_child(dim)
	holder.add_child(lit)
	col.add_child(holder)
	return [dim, lit]


## How far each pair of lines is read: 0 below the reading line, 1 once a line's height past it.
func _read_poem() -> void:
	var at := size.y * READ_AT
	for i in range(0, poem_lines.size(), 2):
		var dim: Label = poem_lines[i][0]
		var y := dim.get_global_rect().position.y - get_global_rect().position.y
		var k := clampf((at - y) / READ_SPAN, 0.0, 1.0)
		poem_lines[i][1].visible_ratio = k
		poem_lines[i + 1][1].visible_ratio = k


func _line(text: String, size: int, colour: Color, weight: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", UI.font(weight))
	l.add_theme_font_size_override("font_size", UI.px(size))
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Palette.OUTLINE)
	l.add_theme_constant_override("outline_size", 5)
	return l


func open() -> void:
	_t = 0.0
	show()
	_place(size.y)


func _place(y: float) -> void:
	_roll.position = Vector2(24, y)
	_roll.size = Vector2(size.x - 48, 0)


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	var y := _roll.position.y - ROLL * (FAST if _fast else 1.0) * delta
	if y < -_roll.size.y:
		y = size.y  # round again
	_place(y)
	_read_poem()
	queue_redraw()


func _draw() -> void:
	var s := maxf(1.0, ceilf(size.y / SCENE_H))
	for l in _layers:
		var tex: Texture2D = l[0]
		var w := tex.get_width() * s
		var h := tex.get_height() * s
		var x := -fposmod(_t * l[1] * s, w)
		while x < size.x:
			draw_texture_rect(tex, Rect2(roundf(x), size.y - h, w, h), false)
			x += w
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.05, 0.08, 0.35))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_fast = event.pressed
		accept_event()
