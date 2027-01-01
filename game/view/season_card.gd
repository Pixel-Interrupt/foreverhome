extends Control
## A card that stops the game for a moment (0.29): "Spring has arrived", and coming home.
## A small painted scene of the season on top (hills, trees, weather drifting across it;
## the hut with its smoke when it's a homecoming), a title, and a few lines of what it
## means. The controller (main.gd) writes the words; this only shows them.

signal closed

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const SeasonFrame := preload("res://view/season_frame.gd")

const SKY := {"spring": [Color("bfe3f2"), Color("e8f5e0")], "summer": [Color("8fd0f0"), Color("d9f0f7")],
		"autumn": [Color("f0c98a"), Color("f6e3c0")], "winter": [Color("c9d6e2"), Color("eef2f6")]}
const HILL := {"spring": [Color("9cc46a"), Color("7fb054")], "summer": [Color("78b84a"), Color("5d9e3e")],
		"autumn": [Color("c9a24a"), Color("b0803a")], "winter": [Color("f4f7fa"), Color("dfe6ee")]}
const CROWN := {"spring": [Color("a9d672"), Color("f4b6c8")], "summer": [Color("4c8a36"), Color("5d9e3e")],
		"autumn": [Color("d9822b"), Color("c4472d")], "winter": [Color("8a8072"), Color("8a8072")]}
const DRIFT := {"spring": Color("f7c6d6"), "summer": Color("fff6c0"), "autumn": Color("d9822b"), "winter": Color("ffffff")}

var _panel: PanelContainer
var _scene: Control
var _title: Label
var _sub: Label
var _lines: VBoxContainer
var _scroll: ScrollContainer
var _button: Button
var _season := "summer"
var _home := false
var _t := 0.0


func build(insets: Vector2) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make()
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.07, 0.04, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := MarginContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.add_theme_constant_override("margin_left", 18)
	centre.add_theme_constant_override("margin_right", 18)
	centre.add_theme_constant_override("margin_top", int(40 + insets.x))
	centre.add_theme_constant_override("margin_bottom", int(40 + insets.y))
	add_child(centre)
	_panel = PanelContainer.new()
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	centre.add_child(_panel)
	SeasonFrame.dress(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	_scene = Control.new()
	_scene.custom_minimum_size = Vector2(0, 118)
	_scene.clip_contents = true
	_scene.draw.connect(_draw_scene)
	box.add_child(_scene)
	_title = UI.label("", 26, Palette.HEARTH)
	_title.add_theme_font_override("font", UI.font(700))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_sub = UI.label("", 13, Palette.MUTED)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_sub)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.steady_scroll(_scroll)
	box.add_child(_scroll)
	_lines = VBoxContainer.new()
	_lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lines.add_theme_constant_override("separation", 6)
	_scroll.add_child(_lines)
	_button = UI.button("Carry on", func():
		hide()
		closed.emit())
	box.add_child(_button)
	hide()


## `lines` are [heading, text] pairs (heading "" for a plain line).
func open(season: String, title: String, sub: String, lines: Array, home := false, button := "Carry on") -> void:
	_season = season if SKY.has(season) else "summer"
	_home = home
	_title.text = title
	_sub.text = sub
	_sub.visible = sub != ""
	_button.text = button
	for c in _lines.get_children():
		c.queue_free()
	for l in lines:
		if String(l[0]) != "":
			var row := VBoxContainer.new()
			row.add_theme_constant_override("separation", 0)
			row.add_child(UI.label(String(l[0]), 13, Palette.GOOD))
			row.add_child(UI.label(String(l[1]), 14, Palette.TEXT))
			_lines.add_child(row)
		else:
			_lines.add_child(UI.label(String(l[1]), 14, Palette.TEXT))
	show()
	_fit.call_deferred()


## The lines scroll once they'd make the card taller than the screen allows.
func _fit() -> void:
	var room := size.y * 0.42
	for pass_no in 2:   # twice: the labels only know their wrapped height once they have a width
		_scroll.custom_minimum_size.y = minf(_lines.get_combined_minimum_size().y, room)
		_scroll.scroll_vertical = 0
		if pass_no == 0:
			await get_tree().process_frame


func _process(delta: float) -> void:
	if visible:
		_t += delta
		_scene.queue_redraw()


static func _h(i: int, salt: int) -> int:
	var h := ((i * 73856093) ^ (salt * 19349663)) & 0x7fffffff
	return (h ^ (h >> 13)) * 1274126177 & 0x7fffffff


func _draw_scene() -> void:
	var s := _scene.size
	var sky: Array = SKY[_season]
	var bands := 6
	for b in bands:
		_scene.draw_rect(Rect2(0, s.y * b / bands, s.x, s.y / bands + 1), sky[0].lerp(sky[1], float(b) / (bands - 1)))
	# The sun: high in summer, low and pale in winter.
	var sun_y: float = {"spring": 0.3, "summer": 0.2, "autumn": 0.34, "winter": 0.42}[_season] * s.y
	var sun := Color("fff3b0") if _season != "winter" else Color("fbfbf0")
	_scene.draw_rect(Rect2(s.x * 0.76 - 9, sun_y - 9, 18, 18), sun)
	_scene.draw_rect(Rect2(s.x * 0.76 - 12, sun_y - 5, 24, 10), Color(sun, 0.6))
	_scene.draw_rect(Rect2(s.x * 0.76 - 5, sun_y - 12, 10, 24), Color(sun, 0.6))
	# Two lines of hills in steps of four pixels.
	var hill: Array = HILL[_season]
	for layer in 2:
		var x := 0.0
		while x < s.x:
			var y := s.y * (0.62 + 0.1 * layer) + sin(x * (0.018 + 0.007 * layer) + layer * 2.0) * (11.0 - 3.0 * layer)
			y = floorf(y / 2.0) * 2.0
			_scene.draw_rect(Rect2(x, y, 4, s.y - y), hill[1 - layer] if layer == 0 else hill[0])
			x += 4.0
	# Trees along the nearer hill.
	var crown: Array = CROWN[_season]
	for i in 7:
		var tx := s.x * (0.06 + 0.135 * i) + float(_h(i, 5) % 9)
		if _home and absf(tx - s.x * 0.36) < 34.0:
			continue
		var ty := s.y * 0.72 + sin(tx * 0.025 + 2.0) * 8.0
		ty = floorf(ty / 2.0) * 2.0
		_scene.draw_rect(Rect2(tx - 2, ty - 12, 4, 14), Color("6b4a2e"))
		if _season == "winter":
			_scene.draw_rect(Rect2(tx - 8, ty - 14, 6, 2), crown[0])
			_scene.draw_rect(Rect2(tx + 2, ty - 18, 7, 2), crown[0])
			_scene.draw_rect(Rect2(tx - 2, ty - 22, 2, 10), crown[0])
			_scene.draw_rect(Rect2(tx - 8, ty - 16, 6, 2), Color.WHITE)
			_scene.draw_rect(Rect2(tx + 2, ty - 20, 7, 2), Color.WHITE)
		else:
			var c: Color = crown[_h(i, 9) % crown.size()] if _season != "spring" else crown[0]
			_scene.draw_rect(Rect2(tx - 10, ty - 26, 20, 14), c)
			_scene.draw_rect(Rect2(tx - 7, ty - 31, 14, 6), c.lightened(0.1))
			_scene.draw_rect(Rect2(tx - 12, ty - 21, 24, 6), c.darkened(0.08))
			if _season == "spring":
				for k in 4:
					_scene.draw_rect(Rect2(tx - 8 + float(_h(i * 7 + k, 3) % 16), ty - 29 + float(_h(i * 5 + k, 4) % 13), 2, 2), crown[1])
	if _home:  # the hut, its door, and the hearth's smoke
		var hx := s.x * 0.36
		var hy := floorf((s.y * 0.76) / 2.0) * 2.0
		_scene.draw_rect(Rect2(hx - 20, hy - 18, 40, 20), Color("b98a55"))
		_scene.draw_rect(Rect2(hx - 20, hy - 18, 40, 2), Color("8a6238"))
		for r in 6:
			_scene.draw_rect(Rect2(hx - 24 + r * 4, hy - 22 - r * 3, 48 - r * 8, 4), Color("c9a24a") if _season != "winter" else Color("f4f7fa"))
		_scene.draw_rect(Rect2(hx - 4, hy - 10, 8, 12), Color("5a3c22"))
		_scene.draw_rect(Rect2(hx + 9, hy - 12, 6, 6), Color("ffd27a"))
		for k in 4:
			var p := fmod(_t * 0.25 + k * 0.25, 1.0)
			var at := Vector2(hx + 10 + sin(p * 5.0 + k) * 3.0 + p * 6.0, hy - 40 - p * 30.0)
			var r := 3.0 + p * 4.0
			_scene.draw_rect(Rect2(at - Vector2(r, r), Vector2(r * 2, r * 2)), Color(0.95, 0.94, 0.9, 0.6 * (1.0 - p)))
	# What drifts across: petals, motes of light, leaves, snow.
	var drift: Color = DRIFT[_season]
	for i in 26:
		var h := _h(i, 17)
		var speed := 9.0 + float(h % 14)
		var sway := sin(_t * 1.3 + i) * (8.0 if _season != "summer" else 3.0)
		var px := fmod(float(h % 997) / 997.0 * s.x + sway + _t * (6.0 if _season == "autumn" else 2.0), s.x)
		var py := fmod(float((h >> 7) % 991) / 991.0 * s.y + _t * speed * (0.25 if _season == "summer" else 1.0), s.y)
		var sz := 2.0 + float(h % 2)
		var c: Color = drift if _season != "autumn" else [Color("d9822b"), Color("c4472d"), Color("e3b23c")][h % 3]
		_scene.draw_rect(Rect2(px, py, sz, sz if _season != "autumn" else 2.0), Color(c, 0.9 if _season != "summer" else 0.5 + 0.4 * sin(_t * 2.0 + i)))
	SeasonFrame.paint(_scene, s, false, _season)
