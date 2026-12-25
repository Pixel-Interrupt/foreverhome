extends Button
## 0.67.1 (playtest: "The in/out toggle is really not obvious. Make it a toggle, not a button"): an
## on/off switch in the game's own look (docs/STYLE.md): a dark-wood track, leaf green with the knob
## to the right when on, parchment in shade with it to the left when off; the knob honeyed wood.
## A toggle-mode Button underneath (so a tap, focus and the sheet's touch rules work as for any
## button): `button_pressed` is the state; the words are for checks and anchors, never drawn.

const Palette := preload("res://view/palette.gd")

const W := 58.0
const H := 30.0


func _init() -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(W + 8.0, 44.0)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flat = true
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		add_theme_color_override(c, Color(0, 0, 0, 0))
	clip_text = true
	var none := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(st, none)
	toggled.connect(func(_on: bool): queue_redraw())
	set_meta("switch", true)


func _draw() -> void:
	var on := button_pressed
	var r := Rect2((size.x - W) * 0.5, (size.y - H) * 0.5, W, H)
	var track := StyleBoxFlat.new()
	track.bg_color = (Palette.GOOD if on else Palette.PANEL_HI)
	if disabled:
		track.bg_color = track.bg_color.lerp(Palette.PANEL, 0.5)
	track.border_color = Palette.BUTTON_BORDER
	track.set_border_width_all(2)
	track.set_corner_radius_all(int(H * 0.5))
	track.anti_aliasing = false
	draw_style_box(track, r)
	var k := H - 8.0
	var kx := r.position.x + (r.size.x - k - 4.0 if on else 4.0)
	var knob := StyleBoxFlat.new()
	knob.bg_color = Palette.BUTTON if not disabled else Palette.PANEL_HI
	knob.border_color = Palette.BUTTON_BORDER
	knob.set_border_width_all(2)
	knob.border_width_bottom = 3
	knob.set_corner_radius_all(int(k * 0.5))
	knob.anti_aliasing = false
	draw_style_box(knob, Rect2(kx, r.position.y + 4.0, k, k))
	# the side it is on, marked faintly in the track: a tick when in, a dash when out
	var mark := Palette.PANEL if on else Palette.MUTED
	if on:
		var x0 := r.position.x + 11.0
		var y0 := r.position.y + H * 0.5
		draw_line(Vector2(x0, y0), Vector2(x0 + 4, y0 + 4), mark, 2.0)
		draw_line(Vector2(x0 + 4, y0 + 4), Vector2(x0 + 11, y0 - 4), mark, 2.0)
	else:
		var x1 := r.end.x - 20.0
		draw_line(Vector2(x1, r.position.y + H * 0.5), Vector2(x1 + 9, r.position.y + H * 0.5), mark, 2.0)
