extends Control
## Menu → Changes (0.61, playtest: "let's add a changelog. a few bullets for each release, and
## give each release a snappy name"): every release, newest first, from view/changelog.gd, on a
## parchment page that touch-scrolls like Help's, with Close at the top as the other screens.
## The release this game is gets "This version". The one place the game shows its history.
## 0.82 UI: called the Changelog (screen and button); each release a fold (view/fold_style.gd)
## with its number, name, date and "This version" inside the header, the bullets under it; the
## newest open, the older ones closed.

signal closed

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const SeasonFrame := preload("res://view/season_frame.gd")
const Changelog := preload("res://view/changelog.gd")
const FoldStyle := preload("res://view/fold_style.gd")   # 0.82

var _scroll: ScrollContainer
var _list: VBoxContainer
## The heading of each release, by its version ("0.61"), for the checks: 0.82, the fold's header
## button (its text is "0.61 · Name" and the date / "This version" line).
var headings := {}
## 0.82: each release's fold, by its version.
var folds := {}


func build(insets: Vector2) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make()
	var bg := ColorRect.new()
	bg.color = Palette.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)   # also stops taps reaching the map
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
	var title := UI.label("Changelog", 24, Palette.HEARTH)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UI.button("Close", func(): closed.emit(), 88))
	box.add_child(head)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.steady_scroll(_scroll)
	_scroll.scroll_deadzone = 12
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var inner := MarginContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("margin_left", 4)   # clear of the season's vine
	inner.add_theme_constant_override("margin_right", 6)
	_scroll.add_child(inner)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	inner.add_child(_list)
	var page := UI.panel("", _scroll, true)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(page)
	SeasonFrame.dress(page)
	_fill()
	# Everything on the page passes a drag on to the scroller (as the menu and the sheets do).
	for c in inner.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_PASS
	inner.mouse_filter = Control.MOUSE_FILTER_PASS
	hide()


func _fill() -> void:
	var running := String(ProjectSettings.get_setting("application/config/version", ""))
	var first := true
	for r in Changelog.RELEASES:
		var v := String(r.version)
		var when := Changelog.shown_date(String(r.get("date", "")))
		var current := running != "" and v == Changelog.entry_for(running)   # (0.79.1: a named patch has its own entry)
		var sub := PackedStringArray()
		if current:
			sub.append("This version")
		if when != "":
			sub.append(when)
		var bullets: Array = r.bullets
		var f := FoldStyle.make("%s · %s" % [v, r.name], " · ".join(sub), first, func(body: VBoxContainer): _bullets(body, bullets))
		_list.add_child(f)
		folds[v] = f
		headings[v] = FoldStyle.header(f)
		first = false


## A release's bullets, under its fold.
func _bullets(body: VBoxContainer, bullets: Array) -> void:
	for b in bullets:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		var dot := UI.label("•", 15, Palette.HEARTH)
		dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(dot)
		var words := UI.label(String(b), 15, Palette.TEXT)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		body.add_child(row)


func open() -> void:
	show()
	_scroll.scroll_vertical = 0
