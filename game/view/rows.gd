extends RefCounted
## 0.65 (playtest: "Our UI is A) very verbose. Wordy. B) lots of screen-wide buttons. I'm keen to
## use more visual indicators... so any indicators and text can be alongside the buttons rather
## than below it"): the parts of a compact sheet row. The sheet (view/sheet.gd `compact`,
## `bar_row`, `icon_button`) puts them in its list; this file only builds them.
##
## A compact row is one button that carries all it has to say: a picture, a verb and a name
## ("Craft club"), a time ("1hr"), and chips, each a small stat picture and a number ("d8"), red
## when it is a loss ("−20"), green when a gain ("+12"). Its words are also the button's own
## `text`, drawn in no colour, so a check, the redraw's anchor (`Sheet._anchor_key`) and the held
## card all read the row by its words as they read any button.
##
## A chip, a Dictionary: {"icon": Texture2D or null, "text": String, "tone": "good" | "bad" |
## "" (worked out from the text when absent: a leading minus is a loss, a "+" a gain), "id": a
## stat id (Pictures.stat) in place of `icon`, "mark": "up" | "down" (a small arrow after the
## number: better or worse than what you have)}.

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Pictures := preload("res://view/pictures.gd")

const ROW_H := 48.0      # every compact row: at least a thumb (44) high
const ICON := 32.0       # the row's picture
const CHIP_ICON := 20.0  # a chip's picture
const SIDE := 48.0       # the small button at a row's right end: square, a thumb wide
const MINUS := "−"       # U+2212: a minus that doesn't read as a dash


## A number with its sign, for a chip: "+12", "−20", "0".
static func signed(n: float) -> String:
	var s := str(roundi(absf(n))) if absf(n - roundf(n)) < 0.05 else "%.1f" % absf(n)
	if n > 0.0:
		return "+" + s
	if n < 0.0:
		return MINUS + s
	return s


## A chip's tone from its words, unless it names one: a loss is red, a gain green, else ink.
static func tone_of(chip: Dictionary) -> String:
	if chip.has("tone"):
		return String(chip.tone)
	var t := String(chip.get("text", "")).strip_edges()
	for i in t.length():   # (the first sign before a digit: "Warmth +12C", "−20")
		var ch := t[i]
		if ch == "-" or ch == MINUS:
			if i + 1 < t.length() and t[i + 1] in "0123456789":
				return "bad"
		elif ch == "+":
			if i + 1 < t.length() and t[i + 1] in "0123456789":
				return "good"
	return ""


static func tone_colour(tone: String) -> Color:
	return {"good": Palette.GOOD, "bad": Palette.DANGER}.get(tone, Palette.TEXT)


## Times as the rows say them (playtest): "30min", "1hr", "1hr 30min", "2 days", "1 day 6hr".
static func duration(minutes: int) -> String:
	var m := maxi(minutes, 1)
	if m < 60:
		return "%dmin" % m
	if m < 24 * 60:
		return "%dhr" % (m / 60) + ("" if m % 60 == 0 else " %dmin" % (m % 60))
	var days := m / (24 * 60)
	var hours := (m % (24 * 60)) / 60
	return "%d day%s" % [days, "" if days == 1 else "s"] + ("" if hours == 0 else " %dhr" % hours)


## One chip: its picture and its number, side by side.
static func chip(c: Dictionary) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 1)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = c.get("icon", null)
	if tex == null and c.has("id"):
		tex = Pictures.stat(String(c.id))
	if tex != null:
		h.add_child(picture(tex, CHIP_ICON))
	var words := String(c.get("text", ""))
	if words != "":
		var l := UI.label(words, 14, tone_colour(tone_of(c)))
		l.add_theme_font_override("font", UI.font(700))
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
	var mark := String(c.get("mark", ""))
	if mark in ["up", "down"]:
		var a := Arrow.new()
		a.up = mark == "up"
		h.add_child(a)
	h.set_meta("chip", words)
	h.set_meta("tone", tone_of(c))
	h.set_meta("mark", mark)
	if c.has("id"):
		h.set_meta("stat", String(c.id))
	if c.has("missing"):   # 0.82: an input not at hand (Craft, Build, a plan)
		h.set_meta("missing", String(c.missing))
	return h


## 0.69.1 (playtest: "'are you sure' on consequential prompts (pay/reject dues etc.) so a mis-tap
## can't decide them"): the one way the game asks. A consequential button's first tap only arms it:
## its words become "<words>? Tap again" in the teeth's red; a second tap within SURE_MS does it.
## Left alone, it goes back to what it was. `act` is the deed. Any button: a sheet's action (the
## button's own words), a compact row (its face's words), the menu's. Sheet.sure_action and
## sure_compact make one.
const SURE_MS := 3000

static func sure_press(b: Button, act: Callable, ask := "") -> void:
	if not is_instance_valid(b):
		return
	var now := Time.get_ticks_msec()
	if b.has_meta("sure_until") and now <= int(b.get_meta("sure_until")):
		_sure_off(b)
		if act.is_valid():
			act.call()
		return
	var words: Label = _face_words(b)
	if not b.has_meta("sure_was"):
		b.set_meta("sure_was", words.text if words != null else b.text)
		if words == null and b.has_theme_color_override("font_color"):
			b.set_meta("sure_colour", b.get_theme_color("font_color"))
		elif words != null and words.has_theme_color_override("font_color"):
			b.set_meta("sure_colour", words.get_theme_color("font_color"))   # 0.83.2: a title tinted (Sheet.tint) keeps its colour
	var was := String(b.get_meta("sure_was"))
	var said := ask if ask != "" else "%s? Tap again" % was.get_slice(" · ", 0)
	b.set_meta("sure_until", now + SURE_MS)
	if words != null:
		words.text = said
		words.add_theme_color_override("font_color", Palette.PROGRESS)   # 0.91 (the red audit): blue, as its glow is: a second tap wanted, nothing wrong
		if b.has_meta("inside"):   # 0.82: a button with lines inside keeps its text in step, unseen
			b.text = said
	else:
		b.text = said
		b.add_theme_color_override("font_color", Palette.PROGRESS)
	glow(b, true)   # 0.72: armed, it looks it
	_sure_wait(weakref(b), SURE_MS)


## Puts an armed button back once `SURE_MS` has passed on the wall clock (the one `armed` reads).
## The tree's timers run on the frames' clock, which can run ahead of the wall's (fixed-step frames
## drawn faster than real time): a timer that found the button still armed waits out the rest.
static func _sure_wait(wb: WeakRef, ms: int) -> void:
	var b = wb.get_ref()
	if b == null or not b.is_inside_tree():
		return
	b.get_tree().create_timer(maxf(ms, 20) / 1000.0 + 0.05).timeout.connect(func():
		var bb = wb.get_ref()
		if bb == null or not bb.has_meta("sure_until"):
			return
		var left := int(bb.get_meta("sure_until")) - Time.get_ticks_msec()
		if left < 0:
			_sure_off(bb)
		else:
			_sure_wait(wb, left))


## Whether `b` is armed: tapped once, waiting for the second.
static func armed(b: Button) -> bool:
	return is_instance_valid(b) and b.has_meta("sure_until") and Time.get_ticks_msec() <= int(b.get_meta("sure_until"))


static func _sure_off(b: Button) -> void:
	if not b.has_meta("sure_was"):
		return
	var was := String(b.get_meta("sure_was"))
	var words: Label = _face_words(b)
	if words != null:
		words.text = was
		words.add_theme_color_override("font_color", b.get_meta("sure_colour") if b.has_meta("sure_colour") else Palette.TEXT)
		if b.has_meta("inside"):
			b.text = was
	else:
		b.text = was
		if b.has_meta("sure_colour"):
			b.add_theme_color_override("font_color", b.get_meta("sure_colour"))
		else:
			b.remove_theme_color_override("font_color")
	b.remove_meta("sure_was")
	b.remove_meta("sure_until")
	glow(b, false)


## 0.72 (playtest: "When a button needs 'Tap again' the button should look different. Give it a
## light blue glow or something. Otherwise it feels kinda like the button broke."): an armed
## button wears a light-blue edge and a glow round it (and a touch of blue in its face) until it
## fires or goes back. Every "tap again" in the game uses it: `sure_press` (sheets, rows, the
## menu's Wipe) and the new world's Cancel. Whatever stylebox the button had (a theme's wood, a
## nav button's parchment) is kept and given back.
const GLOW := Color("8fd3ff")         # light blue: the edge and the glow
const GLOW_FACE := Color("d6efff")    # a little of it in the button's face
const GLOW_STATES := ["normal", "hover", "pressed", "focus"]

static func glow(b: Button, on: bool) -> void:
	if not is_instance_valid(b) or on == glowing(b):
		return
	if not on:
		var kept: Dictionary = b.get_meta("sure_glow")
		for state in GLOW_STATES:
			if kept.get(state) != null:
				b.add_theme_stylebox_override(state, kept[state])
			else:
				b.remove_theme_stylebox_override(state)
		b.remove_meta("sure_glow")
		return
	var kept := {}
	for state in GLOW_STATES:
		kept[state] = b.get_theme_stylebox(state) if b.has_theme_stylebox_override(state) else null
		var base: StyleBox = b.get_theme_stylebox(state)
		var sb: StyleBoxFlat = base.duplicate() if base is StyleBoxFlat else StyleBoxFlat.new()
		sb.border_color = GLOW
		sb.border_width_left = maxi(sb.border_width_left, 3)
		sb.border_width_right = maxi(sb.border_width_right, 3)
		sb.border_width_top = maxi(sb.border_width_top, 3)
		sb.border_width_bottom = maxi(sb.border_width_bottom, 3)
		sb.bg_color = sb.bg_color.lerp(GLOW_FACE, 0.75)
		sb.shadow_color = Color(GLOW, 0.9)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2.ZERO
		b.add_theme_stylebox_override(state, sb)
	b.set_meta("sure_glow", kept)


## Whether `b` wears the armed glow (for the checks).
static func glowing(b: Button) -> bool:
	return is_instance_valid(b) and b.has_meta("sure_glow")


## A compact row's words (its face's label), or null for a plain button.
static func _face_words(b: Button) -> Label:
	if not b.has_meta("compact") and not b.has_meta("inside"):
		return null
	for l in b.find_children("*", "Label", true, false):
		if l.has_meta("words") or l.has_meta("inside_title"):
			return l
	return null


## A picture at `px` square, kept whole (a small stat icon or an item's).
static func picture(tex: Texture2D, px: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if px < float(maxi(tex.get_width(), tex.get_height())) else CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## How wide a row's face would be on one line: its picture, words, time and chips (the fonts'
## own measure), so a row that wouldn't fit in `avail` puts its chips on a line under its words.
static func face_width(spec: Dictionary) -> float:
	var w := 8.0 + 14.0
	if spec.get("icon", null) != null:
		w += ICON + 6.0 + UI.ICON_IN - 8.0
	w += UI.font(600).get_string_size(String(spec.get("words", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(15)).x + 6.0
	var time := String(spec.get("time", ""))
	if time != "":
		w += UI.font().get_string_size(time, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(13)).x + 6.0
	for c in spec.get("chips", []):
		w += chip_width(c) + 6.0
	return w


static func chip_width(c: Dictionary) -> float:
	var w := 0.0
	if c.get("icon", null) != null or c.has("id"):
		w += CHIP_ICON + 1.0
	var t := String(c.get("text", ""))
	if t != "":
		w += UI.font(700).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(14)).x
	if String(c.get("mark", "")) in ["up", "down"]:
		w += 9.0
	return w


## The compact row's button (spec as Sheet.compact takes it: icon, words, time, chips). Its
## words and time are its `text` too, in no colour: what checks and anchors read.
## 0.65 (phase 2): `avail` (the room the row has, 0 unknown): a row whose words and chips wouldn't
## fit on one line has them on two, the chips under the words, a little taller (TWO_LINE_H), so
## neither its name nor its numbers are cut.
const TWO_LINE_H := 56.0
const WORDS_SLACK := 16.0   # 0.96: room kept beyond the reckoning before a row goes on one line
const WORDS_KEEP := 72.0    # 0.96: short words keep their own width (up to this)
const CHIP_GAP_Y := 2


## 0.83.3: how tall the chips in `flow` stand when wrapped at `w` (an HFlowContainer's lines, from
## each chip's own width: a chip never wraps inside itself).
static func chip_lines_height(flow: Container, w: float) -> float:
	if w < 40.0:
		return CHIP_ICON
	var lines := 0
	var line_h := 0.0
	var x := 0.0
	var total := 0.0
	for c in flow.get_children():
		if not (c is Control) or not c.visible:
			continue
		var ms: Vector2 = c.get_combined_minimum_size()
		if lines == 0 or (x > 0.0 and x + ms.x > w):
			if lines > 0:
				total += line_h + CHIP_GAP_Y
			lines += 1
			x = 0.0
			line_h = 0.0
		x += ms.x + 6.0
		line_h = maxf(line_h, ms.y)
	return total + line_h
const THREE_LINE_H := 72.0   # 0.82: words, chips, and the note

static func compact_button(spec: Dictionary, avail := 0.0) -> Button:
	var b := Button.new()
	var words := String(spec.get("words", ""))
	var time := String(spec.get("time", ""))
	# (`text`: what the button says to a check, a card or a search when the words shown are shorter,
	# e.g. which of two huts, said on the second line)
	b.text = String(spec.get("text", words)) + ((" · " + time) if time != "" else "")
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, ROW_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(c, Color(0, 0, 0, 0))
	b.set_meta("compact", true)
	var face := HBoxContainer.new()
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.offset_left = UI.ICON_IN if spec.get("icon", null) != null else 8.0
	face.offset_right = -14   # (clear of the folded corner)
	face.offset_top = 2
	face.offset_bottom = -2
	face.add_theme_constant_override("separation", 6)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = spec.get("icon", null)
	if tex != null:
		b.set_meta("icon_of", tex)
		face.add_child(picture(tex, ICON))
	# 0.96 (the designer: the Mend button read "Men"): a row that only just fits by the reckoning goes on
	# two lines too (WORDS_SLACK: the reckoning and the laid-out labels differ by a few pixels on the
	# phone), and short words are never squeezed under their own width (WORDS_KEEP at most)
	var two: bool = avail > 0.0 and not spec.get("chips", []).is_empty() and face_width(spec) + WORDS_SLACK > avail
	# 0.82 (the designer: "Text and info go INSIDE the button, not under it"): `note`, a short second
	# line in the button (why it can't be done, in `note_colour`; what it is), under the words
	var note := String(spec.get("note", ""))
	var top: HBoxContainer = face   # (what the words and time go in: the face, or its first line)
	var chips_at: Container = face
	var col: VBoxContainer = null
	if two or note != "":
		b.custom_minimum_size.y = TWO_LINE_H if not (two and note != "") else THREE_LINE_H
		if two:
			b.set_meta("two_lines", true)
		col = VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top = HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(top)
		if two:
			# 0.83.3 (the designer: "Some spell button text in the cast menu goes off the edge"): the
			# chips under the words wrap onto as many lines as they need, and the button grows to them
			var flow := HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 6)
			flow.add_theme_constant_override("v_separation", CHIP_GAP_Y)
			flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			chips_at = flow
			col.add_child(chips_at)
		else:
			chips_at = top
	var name_l := UI.label(words, 15, Palette.TEXT)
	name_l.add_theme_font_override("font", UI.font(600))
	name_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.custom_minimum_size.x = minf(WORDS_KEEP, UI.font(600).get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(15)).x + 2.0) if avail > 0.0 else 1.0
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_l.set_meta("words", true)
	top.add_child(name_l)
	if time != "":
		var t := UI.label(time, 13, Palette.NOTE)
		t.autowrap_mode = TextServer.AUTOWRAP_OFF
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.set_meta("time", time)
		top.add_child(t)
	for c in spec.get("chips", []):
		chips_at.add_child(chip(c))
	if note != "":
		var nl := UI.label(note, 12, spec.get("note_colour", Palette.NOTE))
		nl.autowrap_mode = TextServer.AUTOWRAP_OFF
		nl.clip_text = true
		nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nl.custom_minimum_size.x = 1.0
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nl.set_meta("note", note)
		if bool(spec.get("note_why", false)):
			nl.set_meta("why", true)
		col.add_child(nl)
		b.set_meta("note", note)
	if col != null:
		face.add_child(col)
	b.add_child(face)
	if two:   # 0.83.3: as tall as its lines of chips need at the width it has (worked out on each resize)
		var least: float = b.custom_minimum_size.y
		var fit := func():
			if not is_instance_valid(b) or not is_instance_valid(col):
				return
			var h: float = 4.0 + top.get_combined_minimum_size().y + chip_lines_height(chips_at, col.size.x)
			for c in col.get_children():
				if c is Label and c.visible:
					h += c.get_theme_font("font").get_height(c.get_theme_font_size("font_size"))
			h = maxf(least, h)
			if absf(b.custom_minimum_size.y - h) > 1.0:
				b.custom_minimum_size.y = h
		col.resized.connect(fit)
	# a row that can't be done: its picture fades and the button is parchment in shade, but its words
	# stay ink (0.82, the designer: "never grey text"; it still taps for its card), the why in umber
	var pic: Control = face.get_child(0) if tex != null else null
	var dim := func():
		if pic != null:
			pic.modulate = Color(1, 1, 1, 0.5 if b.disabled else 1.0)
	b.draw.connect(dim)
	return b


## 1.6: the rows' faces under `root` as wide as their buttons: the first sheet of a session laid them out before the
## buttons had their width, and their words were cut (a card waiting when the game is opened).
static func widen(root: Node) -> void:
	for b in root.find_children("*", "Button", true, false):
		if b.has_meta("compact") and b.get_child_count() > 0:
			var face = b.get_child(0)
			var left: float = UI.ICON_IN if b.has_meta("icon_of") else 8.0
			var full: float = b.size.x - 14.0 - left
			if face is HBoxContainer and face.size.x + 1.0 < full:
				face.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
				face.set_anchors_preset(Control.PRESET_FULL_RECT)
				face.offset_left = left
				face.offset_right = -14
				face.offset_top = 2
				face.offset_bottom = -2


## The small square button at a row's right end: a picture (or a word), a thumb wide.
static func side_button(tex: Texture2D, words := "") -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(SIDE, ROW_H)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.text = words
	if tex != null:
		b.set_meta("icon_of", tex)
		b.icon = tex
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", int(ICON) - 6)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.4))
		if words != "":   # (the words are for checks and anchors; the picture says it)
			for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
				b.add_theme_color_override(c, Color(0, 0, 0, 0))
			b.clip_text = true
	b.set_meta("side", true)
	return b


## A need's bar as the top bar draws it, the number at its end: [picture] Rest ▬▬▬▬▬ 90/100.
static func bar_line(tex: Texture2D, title: String, value: float, most: float, colour: Color, shown := "") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.custom_minimum_size.y = 44
	if tex != null:
		h.add_child(picture(tex, CHIP_ICON + 4.0))
	var name_l := UI.label(title, 15, Palette.TEXT)
	name_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(name_l)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = most
	bar.value = value
	bar.custom_minimum_size = Vector2(60, 8)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Palette.BORDER
	bar.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = colour
	bar.add_theme_stylebox_override("fill", fill)
	h.add_child(bar)
	var n := UI.label(shown if shown != "" else "%d/%d" % [roundi(value), roundi(most)], 15, Palette.TEXT)
	n.add_theme_font_override("font", UI.font(700))
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.set_meta("value", "%d/%d" % [roundi(value), roundi(most)])
	h.add_child(n)
	h.set_meta("bar_row", title)
	return h


## A small arrow after a chip's number: better (up, green) or worse (down, red) than what you have.
class Arrow extends Control:
	const Palette := preload("res://view/palette.gd")
	var up := true

	func _init() -> void:
		custom_minimum_size = Vector2(8, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c: Color = Palette.GOOD if up else Palette.DANGER
		var pts := PackedVector2Array([Vector2(0, 10), Vector2(4, 3), Vector2(8, 10)]) if up else PackedVector2Array([Vector2(0, 4), Vector2(4, 11), Vector2(8, 4)])
		draw_colored_polygon(pts, c)
