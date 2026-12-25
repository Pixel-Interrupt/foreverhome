extends RefCounted
## 0.82 UI overhaul (the designer: "collapsible groups must look different from ordinary
## buttons"; "never grey text for something clickable"): a fold. Its header is a button that
## holds the words (title, and a short second line), drawn (0.91) blue-edged, or red-edged for what can't be done, with a disclosure
## arrow at its left: › closed, ⌄ open. An ordinary button is honeyed wood, a button that goes
## somewhere (Sheet.nav) flat parchment with › at its right, so the three never look alike.
## The body under it is hidden until the header is tapped, and may be built only then (`fill`),
## which is what keeps a long list of folds quick to open (the obituaries, the fights).
## Also: a section heading (normal size, a thin line under it).
## Used by the history-type screens (view/history_screens.gd, changes_screen.gd) and, since the
## main screens' part of the overhaul, by every sheet's own folds (Sheet.begin_fold: `header_button`) and
## section headings (Sheet.heading: `heading`), so every fold in the game looks the same.

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")

## 0.91 (the designer: "Collapsible groups coloured by type: red = things I can't do; blue = an
## ordinary group (e.g. Take apart)"): two looks. An ordinary group is parchment cooled with winter's
## blue, edged in it; a group of what can't be done (Sheet.begin_fold(..., true), and the fold the
## sheet makes of greyed rows: Sheet._flush_held) is parchment warmed toward the teeth, edged in
## them. Both keep ink words and the arrow at the left. Meta "fold_cant" on the header says which.
const BG := Color("d6e0e6")          # parchment cooled with winter's blue (an ordinary group)
const BG_OPEN := Color("c3d3de")     # the same, open
const EDGE := Palette.COLD
const CANT_BG := Color("efcfc6")     # parchment warmed toward the teeth (what can't be done)
const CANT_BG_OPEN := Color("e6b9ae")
const CANT_EDGE := Palette.DANGER
const ARROW_W := 26.0
const MIN_H := 48.0


## A fold: a VBoxContainer holding the header (meta "header") and the body (meta "body", a
## VBoxContainer). `fill`, if given, is called with the body the first time it opens (then never
## again). `toggled` is called with the fold after each tap (to re-fit a sheet).
static func make(title: String, sub := "", open := false, fill := Callable(), toggled := Callable(), cant := false) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	var b := header_button(title if sub == "" else "%s\n%s" % [title, sub], open, cant)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	body.visible = false
	var inner := MarginContainer.new()   # the body sits in from the header's arrow
	inner.add_theme_constant_override("margin_left", 10)
	inner.mouse_filter = Control.MOUSE_FILTER_PASS
	inner.add_child(body)
	inner.visible = false
	box.add_child(b)
	box.add_child(inner)
	box.set_meta("header", b)
	box.set_meta("body", body)
	box.set_meta("filled", false)
	var set_open := func(on: bool) -> void:
		if on and not bool(box.get_meta("filled")) and fill.is_valid():
			box.set_meta("filled", true)
			fill.call(body)
			for c in body.find_children("*", "Control", true, false):   # (everything in it passes a drag to the scroller)
				if c.mouse_filter == Control.MOUSE_FILTER_STOP and not c is BaseButton:
					c.mouse_filter = Control.MOUSE_FILTER_PASS
		body.visible = on
		inner.visible = on
		box.set_meta("open", on)
		show_open(b, on)
	set_open.call(open)
	box.set_meta("set_open", set_open)
	b.pressed.connect(func():
		set_open.call(not bool(box.get_meta("open")))
		if toggled.is_valid():
			toggled.call(box))
	return box


## Opens or closes a fold made by `make` (as a tap would, without `toggled`).
static func set_open(fold: Control, on: bool) -> void:
	(fold.get_meta("set_open") as Callable).call(on)


static func is_open(fold: Control) -> bool:
	return bool(fold.get_meta("open", false))


## A fold's header on its own (the sheet keeps its body itself): a Button in the fold look with
## its arrow, meta "fold" (and "fold_open", as `show_open` last left it). Checks find folds by it.
static func header_button(text: String, open := false, cant := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(0, MIN_H)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # a drag on it still scrolls the page
	b.set_meta("fold", true)
	b.set_meta("fold_cant", cant)
	b.add_child(Arrow.new())
	show_open(b, open)
	return b


## A header shown open or closed: its look and its arrow.
static func show_open(b: Button, open: bool) -> void:
	var cant := bool(b.get_meta("fold_cant", false))
	style(b, open, cant)
	b.set_meta("fold_open", open)
	for c in b.get_children():
		if c is Arrow:
			c.open = open
			c.colour = CANT_EDGE if cant else EDGE
			c.queue_redraw()


## The header of a fold made by `make`.
static func header(fold: Control) -> Button:
	return fold.get_meta("header") as Button


static func body(fold: Control) -> VBoxContainer:
	return fold.get_meta("body") as VBoxContainer


## The header's look: blue-edged (an ordinary group) or red-edged (what can't be done), ink words
## (never faded: it can be tapped).
static func style(b: Button, open: bool, cant := false) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		if cant:
			sb.bg_color = CANT_BG_OPEN if (open or state == "pressed") else CANT_BG
		else:
			sb.bg_color = BG_OPEN if (open or state == "pressed") else BG
		sb.border_color = CANT_EDGE if cant else EDGE
		sb.set_border_width_all(2)
		sb.border_width_left = 5
		sb.set_corner_radius_all(4)
		sb.set_content_margin_all(8)
		sb.content_margin_left = 8 + ARROW_W
		sb.anti_aliasing = false
		b.add_theme_stylebox_override(state, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Palette.TEXT)
	b.add_theme_font_size_override("font_size", UI.px(14))


## The disclosure arrow at the header's left: › closed, ⌄ open.
class Arrow extends Control:
	const Palette := preload("res://view/palette.gd")
	var open := false
	var colour := Palette.COLD

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		offset_left = 5
		offset_right = 5 + 26.0
		resized.connect(queue_redraw)

	func _draw() -> void:
		var mid := size.y * 0.5
		var x := size.x * 0.5
		var pts := PackedVector2Array([Vector2(x - 6, mid - 3), Vector2(x, mid + 4), Vector2(x + 6, mid - 3)]) if open \
				else PackedVector2Array([Vector2(x - 3, mid - 7), Vector2(x + 4, mid), Vector2(x - 3, mid + 7)])
		draw_polyline(pts, colour, 3.0)


## A section heading: normal-size ink words with a thin line under them.
static func heading(text: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	var l := UI.label(text, 15, Palette.TEXT)
	l.add_theme_font_override("font", UI.font(700))
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.set_meta("heading", true)
	box.add_child(l)
	var rule := ColorRect.new()
	rule.color = Palette.BORDER
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(rule)
	box.set_meta("heading", text)
	return box
