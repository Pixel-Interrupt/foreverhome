extends RefCounted
## The game's Theme and small builders, shared by the HUD and the menu.

const Palette := preload("res://view/palette.gd")
const Assets := preload("res://view/assets.gd")   # 1.4: an artist's picture in place of ours


## The typeface: Jersey (OFL, game/fonts; Sarah Cadigan-Fried), a pixel face that stays
## readable at body size. Jersey 15 for reading, the heavier Jersey 25 for buttons and
## titles (any weight of 600 or more). It runs small, so every size goes through px().
const BODY := preload("res://fonts/Jersey15-Regular.ttf")
const HEAVY := preload("res://fonts/Jersey25-Regular.ttf")
const SCALE := 1.3


static func font(weight := 400) -> Font:
	return HEAVY if weight >= 600 else BODY


## A design size (as if for an ordinary face) in this face's pixels.
static func px(n: float) -> int:
	return roundi(n * SCALE)


## An item's icon (its definition's `icon`, a file in art/icons), or null.
static var _icons := {}


static func icon(defs, item: String) -> Texture2D:
	var name: String = defs.get_def("items", item).get("icon", "")
	if name == "":
		return null
	if not _icons.has(name):
		var made: Texture2D = Assets.texture("item:" + item)   # 1.4: an artist's (every item has an icon of its own)
		var path := "res://art/icons/%s.png" % name
		_icons[name] = made if made != null else load(path) if ResourceLoader.exists(path) else null
	return _icons[name]


## A framed parchment box: the look of every panel, sheet and card.
static func frame(bg: Color, alpha := 1.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(bg, alpha)
	sb.border_color = Palette.BUTTON_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(12)
	sb.shadow_color = Color(0.16, 0.1, 0.06, 0.35)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 2)
	sb.anti_aliasing = false
	return sb


## 1.6 (icons_in; the designer: "icon positions on the main menu buttons are great, make that the standard for all
## buttons with icons on the left"): how far in from a button's left edge its picture stands, everywhere.
## A button with one says so by the theme's ICON_LEFT look (Sheet.button_icon), or lays its face out by it.
const ICON_IN := 16.0
const ICON_LEFT := "IconLeft"

static func make() -> Theme:
	var t := Theme.new()
	t.default_font = font(400)
	t.default_font_size = px(15)
	t.set_stylebox("panel", "PanelContainer", frame(Palette.PANEL, 0.96))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Palette.HEARTH if state == "pressed" else (Palette.PANEL_HI if state == "disabled" else Palette.BUTTON)
		sb.border_color = Palette.BUTTON_BORDER if state != "disabled" else Palette.BORDER
		sb.set_border_width_all(2)
		sb.border_width_bottom = 2 if state == "pressed" else 4  # a button stands proud until it's pressed
		sb.set_corner_radius_all(4)
		sb.set_content_margin_all(8)
		sb.anti_aliasing = false
		t.set_stylebox(state, "Button", sb)
		var left := sb.duplicate()
		left.content_margin_left = ICON_IN
		t.set_stylebox(state, ICON_LEFT, left)
	t.set_type_variation(ICON_LEFT, "Button")
	t.set_font("font", "Button", font(600))
	for c in ["font_color", "font_hover_color", "font_focus_color"]:
		t.set_color(c, "Button", Palette.TEXT)
	t.set_color("font_pressed_color", "Button", Palette.PANEL)
	t.set_color("font_hover_pressed_color", "Button", Palette.PANEL)
	t.set_color("font_disabled_color", "Button", Palette.MUTED)
	t.set_color("default_color", "RichTextLabel", Palette.TEXT)
	t.set_font("bold_font", "RichTextLabel", font(700))
	t.set_color("font_color", "Label", Palette.TEXT)
	return t


## 1.6.2 (steady_scroll; the designer: "freeze, crash to home screen"): a list whose bar comes and goes changes
## width with it. A line that just fitted without the bar wraps beside it, the list's height changes, the bar
## goes, the line fits, the bar comes: the engine went round that within one frame until its queue was full, and
## fell over. So a bar that shows BAR_TURNS times in one frame keeps its room, until `loosen_scroll` (a new list).
const BAR_TURNS := 4

static func steady_scroll(sc: ScrollContainer) -> void:
	sc.get_v_scroll_bar().visibility_changed.connect(_bar_seen.bind(weakref(sc)))


static func _bar_seen(held: WeakRef) -> void:
	var sc: ScrollContainer = held.get_ref()
	if sc == null or not sc.get_v_scroll_bar().visible or sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_AUTO:
		return
	var now := Engine.get_process_frames()
	var turns: int = int(sc.get_meta("bar_turns", 0)) + 1 if int(sc.get_meta("bar_frame", -1)) == now else 1
	sc.set_meta("bar_frame", now)
	sc.set_meta("bar_turns", turns)
	if turns >= BAR_TURNS:
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE


static func loosen_scroll(sc: ScrollContainer) -> void:
	if sc.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_RESERVE:
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO



static func label(text: String, font_size: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", px(font_size))
	l.add_theme_color_override("font_color", colour)
	if font_size >= 18:
		l.add_theme_font_override("font", font(700))
	return l


static func button(text: String, action: Callable, min_w := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 48)  # touch targets at least 44 dp (design 3)
	b.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		b.pressed.connect(action)
	return b


## Long press (0.11, playtest: "feel free to use long press for UI stuff"): `act` after LONG_MS
## held still; the ordinary `pressed` that follows the release is swallowed.
const LONG_MS := 450


static func long_press(b: Button, act: Callable, greyed_too := false) -> void:
	b.set_meta("long_fired", false)
	b.button_down.connect(func():
		b.set_meta("long_fired", false)
		# 0.88 (playtest: "The trade screen now interprets repeated taps as a hold and it keeps trying
		# to trade entire stacks"): each press is numbered and its timer fires only for its own press.
		# A row that stays put between taps (0.87: Trade puts the tapped row right, not every row)
		# was held "long" by the timer of an earlier tap, landing while a later tap was down.
		var press: int = int(b.get_meta("press_n", 0)) + 1
		b.set_meta("press_n", press)
		# 0.60 (the phone's log: "Lambda capture at index 0 was freed"): the timer holds the
		# button weakly. A tap that redraws the sheet frees it before the timer fires, and a
		# freed capture is an engine error before any check in the lambda can run.
		var wb: WeakRef = weakref(b)
		var t := b.get_tree().create_timer(LONG_MS / 1000.0)
		t.timeout.connect(func():
			# 0.48.1: the button may be gone by then (the sheet redrawn under a held thumb): the phone's log
			var bb = wb.get_ref()
			if bb != null and bb.is_inside_tree() and bb.button_pressed and int(bb.get_meta("press_n", 0)) == press:
				bb.set_meta("long_fired", true)
				act.call()))
	# 0.64 (playtest: "hold for more text doesn't work if the button is disabled, so there was a
	# button I couldn't figure out why it was disabled because i couldn't get into the hold text"):
	# a greyed button gets no press, so no button_down: its hold is read off the touch itself
	# (`gui_input` reaches a disabled button). A tap on it still does nothing; a drag (the list
	# scrolling) or a lift before LONG_MS lets it go. Only where the hold reads something
	# (`greyed_too`: a sheet's card), never a hold that does something (a counter's "all").
	if not greyed_too:
		return
	b.gui_input.connect(func(ev: InputEvent):
		if not b.disabled:
			return
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if not ev.pressed:
				b.set_meta("held_off", -1)
				return
			var stamp := Time.get_ticks_usec()
			b.set_meta("held_off", stamp)
			b.set_meta("held_at", ev.global_position)
			var wb: WeakRef = weakref(b)
			b.get_tree().create_timer(LONG_MS / 1000.0).timeout.connect(func():
				var bb = wb.get_ref()
				if bb != null and bb.is_inside_tree() and bb.disabled and int(bb.get_meta("held_off", -1)) == stamp:
					bb.set_meta("held_off", -1)
					act.call())
		elif ev is InputEventMouseMotion and int(b.get_meta("held_off", -1)) >= 0 and ev.global_position.distance_to(b.get_meta("held_at", ev.global_position)) > 12.0:
			b.set_meta("held_off", -1))


## True (once) when the press that just ended was a long one: the tap handler returns.
static func was_long(b: Button) -> bool:
	var fired: bool = b.get_meta("long_fired", false)
	if fired:
		b.set_meta("long_fired", false)
	return fired


## 0.82 (the designer: "Section headings... are normal text size with a thin line under them...
## Today they're tiny"): a card's heading, ink at the body's size, a hairline under it (the label's
## own stylebox, so the card's children stay heading, then content).
static func heading_label(text: String) -> Label:
	var l := label(text, 15, Palette.TEXT)
	l.add_theme_font_override("font", font(700))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Palette.BORDER
	sb.border_width_bottom = 1
	sb.content_margin_bottom = 3
	l.add_theme_stylebox_override("normal", sb)
	l.set_meta("heading", true)
	return l


static func panel(heading: String, content: Control, grow := false) -> PanelContainer:
	var p := PanelContainer.new()
	var box := VBoxContainer.new()
	if heading != "":
		box.add_child(heading_label(heading))
	box.add_child(content)
	p.add_child(box)
	if grow:
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return p
