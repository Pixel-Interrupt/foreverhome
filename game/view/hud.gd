extends Control
## Over the map: the date, time and needs at the top; at the bottom, the hold button that
## runs time (design 4.1: the world only moves while you hold), and Do, Craft, Eat, Drink, Sleep;
## Menu sits in the top bar. A fight has its own screen (0.80: `set_fight_mode`).

signal hold_started
signal hold_ended
signal pad_direction(dir: Vector2i)
signal pad_released
signal map_toggled
signal do_pressed
signal craft_pressed
signal people_pressed   # 0.32+: who's about (in place of Craft, which is a tab of Do now)
signal date_tapped   # 0.28: the year at a glance
signal statuses_tapped   # 0.99.1: the status row (opens Health)
signal practise_pressed   # 0.25: a round of the lesson's minigame
signal order_pressed(o: String)   # 0.79: a band order from the quick row (sim/systems/orders.gd)
signal order_held(o: String)      # ...held: what it does
signal band_pressed               # 0.91: the band status button under Menu (main._open_band_status)
signal eat_pressed
signal drink_pressed
signal sleep_pressed
signal zoom_pressed
signal realm_pressed     # 0.72: the Realm, over Pack (Zoom went up to the top bar)
signal history_pressed   # 0.72: the notifications seen lately
signal pack_pressed
signal stance_pressed
signal formation_pressed   # 0.80: the fight's top row: the formation you lead in (main._open_formation)
signal menu_pressed
signal need_tapped(id: String)
signal succeed_pressed(heir_id: int)
signal new_character_pressed

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Words := preload("res://sim/core/words.gd")   # 1.3: a fold's count in words
const DPad := preload("res://view/dpad.gd")
const Pictures := preload("res://view/pictures.gd")   # 0.65: the need chips' pictures
const Sound := preload("res://view/sound.gd")   # 0.98: the song playing (its credit, top left)

## Colours for a need's state: met, then each deprivation stage by severity.
const SEVERITY := [Palette.GOOD, Color("d9941e"), Color("d2601f"), Palette.DANGER]

var hold_button: Button
var practise_button: Button
var orders_row: HBoxContainer = null   # 0.79: the band's orders, one tap each, while you lead a band out
var _order_buttons := {}               # order word -> its Button
var _orders_on := false
var sleep_button: Button
var talk_button: Button   # 0.72.1: in the hearth's colour while a petition waits (mark_talk)
var tutor := {}           # 0.84 (dream): the controls the tutorial dream outlines, by name (view/dream_view.gd)
var pad: DPad
var _needs_grid: GridContainer
var _statuses: HBoxContainer   # 0.99.1: how you are (Drenched, a fever, warded); 1.1: on the weather line, after the weather
var _weather: HFlowContainer   # 1.1 (hud_whitespace): the weather line, `_place` then `_statuses` when they fit
var _status_row: HBoxContainer   # 1.1: the statuses' own row under it, the bar's full width, when they don't
var _statuses_key := ""
var _chips := {}          # id -> {name: Label, state: Label, bar: ProgressBar, fills: [StyleBoxFlat]}
var _death: PanelContainer
var _death_text: Label
var _death_box: VBoxContainer
var _heir_buttons: Array = []
var _date: Label
var _time: Label
var _place: Label
var _status: Label
var _warn: Label          # 0.50.3: a need or warning, on its own line over the status (never instead of it)
var _progress: ProgressBar
var _toast: Label
var _toast_panel: PanelContainer
var _toast_until := 0


var _bottom: VBoxContainer = null   # 0.60: the block of buttons and the status along the bottom (map_band)
var top_panel: PanelContainer = null   # the bar along the top (rest, time and the like)
## 0.57 (playtest: "Change the UI during fights. Hide the top bar except the menu button, hide the
## d-pad and most of the buttons, and leave just the stance picker and Flee"): what a fight hides
## (`set_fight_mode`), and the stance and side columns (hidden with the pad, so the Fight toggle,
## which lets the fight's time run, has the row to itself).
var _fight_hides: Array = []
var _fight_mode := false
var _stance_button: Button
var _pad_side: Control
var zoom_button: Button   # 0.72: a small icon in the top bar, beside Menu (0.80: the fight's row has its own)
var menu_button: Button   # 0.91: the three bars, Zoom's size, no word shown
var realm_button: Button   # 0.72: where Zoom was, over Pack
var history_button: Button   # 0.72: a bell beside the status line: the notifications seen lately
var _pack_button: Button
## 0.80 (the designer, 2026-12-06): the fight's screen. Along the top one row of icons: Menu, Zoom,
## Formation, Stance (the intents, methods, cards and Flee are on the Stance sheet; no bar of them).
## Along the bottom, stacked: the fight log with the bell beside it (the log's history), the map's
## own needs bar moved down (its last chip HP and STR), full width, two rows; and Fight/Pause.
var fight_row: HBoxContainer = null   # the fight's top row (hidden off a fight; the map's row hidden in one)
var fight_menu_button: Button
var fight_zoom_button: Button
var formation_button: Button   # the formation's picture; greyed while you lead nobody
var fight_stance_button: Button
var _form_pic = null
var _map_row: HBoxContainer        # the map's top row (date, place, time, Zoom, Menu)
var _top_box: VBoxContainer        # the top bar's rows: the needs bar lives here off a fight
var stats_panel: PanelContainer    # in a fight the needs bar lives here, over Fight/Pause
var _status_stack: Control         # the status line (and its sizing twin)
var _log_box: VBoxContainer        # in a fight, in the status line's place: the log's last two lines
var _fight_warn: Label             # 0.80: in a fight, over the log: what casting is costing (show_fight_warn)
var _log_old: Label
var _log_new: Label

func build(insets: Vector2) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.make()

	var top := PanelContainer.new()
	top_panel = top   # 0.42.1: sheets grow up to its bottom edge (Sheet.top_bar)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 10
	top.offset_right = -10
	top.offset_top = 8 + insets.x
	add_child(top)
	var row := HBoxContainer.new()
	top.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	row.add_child(left)
	_date = UI.label("", 14, Palette.TEXT)
	_place = UI.label("", 12, Palette.MUTED)
	left.add_child(_date)
	# 1.1 (hud_whitespace; the designer chose mockup B, "a great use of space"): the statuses sit on the
	# weather line after the weather ("12°C · Storm · Grass · Drenched"), the zoom and menu buttons at
	# about three-quarters (SMALL) with the clock beside them, and the needs rows straight under: the
	# map gains the status row and the slack the tall buttons left. When the weather and the statuses
	# can't share a line, the statuses flow onto the next (the old row, as a fallback), and any that
	# won't fit even there are left off the end (`_fit_weather`).
	# Ties and cost: the same labels and status chips, re-parented; `_fit_weather` measures a few
	# strings when the line's words or its width change, never a frame.
	_weather = HFlowContainer.new()
	_weather.add_theme_constant_override("h_separation", 0)
	_weather.add_theme_constant_override("v_separation", 0)
	_weather.mouse_filter = Control.MOUSE_FILTER_PASS
	left.add_child(_weather)
	_weather.add_child(_place)
	_weather.resized.connect(_fit_weather)
	# 0.28: a tap on the date opens the year (how long the seasons are, their weather, what's sown when).
	left.mouse_filter = Control.MOUSE_FILTER_STOP
	left.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
			date_tapped.emit())
	# 0.34 (playtest: the temperature dropped to a second row depending on the time's digits):
	# the date and place lines never wrap (they clip with an ellipsis), and the clock is a
	# box as wide as its widest time, right-aligned, so its digits never move the text.
	for l in [_date, _place]:
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
	_place.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN   # (1.1: as wide as its words, `_fit_weather`, up to the line)
	_time = UI.label("", 26, Palette.HEARTH)
	_time.autowrap_mode = TextServer.AUTOWRAP_OFF
	_time.add_theme_font_size_override("font_size", UI.px(26))
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var font: Font = _time.get_theme_font("font")
	var widest := 0.0
	for c in "0123456789":
		widest = maxf(widest, font.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(26)).x)
	_time.custom_minimum_size = Vector2(ceilf(widest * 4.0 + font.get_string_size(":", HORIZONTAL_ALIGNMENT_LEFT, -1, UI.px(26)).x) + 2.0, 0)
	row.add_child(_time)
	# 0.91 (the designer: "The top-right Menu button has no 'Menu' text and is the same size as Zoom"):
	# the three bars alone, a square as Zoom is. Its word stays the button's text, unseen (as a compact
	# row's: the checks and the dream find it by it), and its tooltip.
	menu_button = IconButton.new("menu", func(): menu_pressed.emit())
	menu_button.text = "Menu"
	menu_button.tooltip_text = "Menu"
	menu_button.clip_text = true
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		menu_button.add_theme_color_override(c, Color(0, 0, 0, 0))
	menu_button.set_meta("map_icon", "menu")
	menu_button.add_theme_font_size_override("font_size", 1)   # (1.1: its unseen word sets no height on the smaller button)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(6, 0)   # (1.1: the clock beside the buttons)
	gap.size_flags_horizontal = Control.SIZE_FILL
	row.add_child(gap)
	# 0.72 (playtest: "Let's move 'Zoom' to the top menu somewhere (make it a small icon like the
	# minimap is)"): a magnifier beside Menu
	zoom_button = IconButton.new("zoom", func(): zoom_pressed.emit())
	zoom_button.tooltip_text = "Zoom"
	zoom_button.scaled(SMALL)   # 1.1: mockup B, about three-quarters
	menu_button.scaled(SMALL)
	row.add_child(zoom_button)
	row.add_child(menu_button)
	row.add_theme_constant_override("separation", 4)
	var top_box := VBoxContainer.new()
	row.reparent(top_box)
	top.add_child(top_box)
	_top_box = top_box
	_map_row = row
	_fight_hides.append(row)   # 0.80: in a fight the top bar is the fight's row of icons
	_build_fight_row(top_box)
	# 0.99.1 (the designer, NPE notes: "Consider moving statuses like 'drenched' to the row between
	# the weather and food, and showing it in a different colour to indicate good, bad, really bad,
	# neutral (green, orange, red, blue?)"): a row of words, hidden while there's nothing to say
	_statuses = HBoxContainer.new()
	_statuses.add_theme_constant_override("separation", 0)
	_statuses.visible = false
	_statuses.mouse_filter = Control.MOUSE_FILTER_STOP
	_statuses.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
			statuses_tapped.emit())
	_weather.add_child(_statuses)   # (1.1: on the weather line; the map's row hides it in a fight)
	_status_row = HBoxContainer.new()
	_status_row.visible = false
	_status_row.mouse_filter = Control.MOUSE_FILTER_PASS
	top_box.add_child(_status_row)
	_status_row.resized.connect(_fit_weather)
	_needs_grid = GridContainer.new()
	_needs_grid.columns = 3
	_needs_grid.add_theme_constant_override("h_separation", 10)
	_needs_grid.add_theme_constant_override("v_separation", 4)
	top_box.add_child(_needs_grid)   # (0.80: moved down to `stats_panel` in a fight: set_fight_mode)


	_build_song()

	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 10
	bottom.offset_right = -10
	bottom.offset_bottom = -(8 + insets.y)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("separation", 8)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	_bottom = bottom
	_toast = UI.label("", 14, Palette.TEXT)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 0.18: on its own parchment, so it reads over grass, water and night alike (red on green
	# didn't). The panel keeps its place when empty (unseen), so nothing below it jumps.
	_toast_panel = PanelContainer.new()
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var toast_bg := UI.frame(Palette.PANEL, 0.94)
	toast_bg.set_content_margin_all(6)
	_toast_panel.add_theme_stylebox_override("panel", toast_bg)
	# 0.68 (playtest: a level-up covered "learned a new spell"): the toasts still up stack, the
	# newest at the bottom (`_toast`), the older over it (`_older`), each going at its own time
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 4)
	_older = VBoxContainer.new()
	_older.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_older.add_theme_constant_override("separation", 4)
	stack.add_child(_older)
	stack.add_child(_toast)
	_toast_panel.add_child(stack)
	_toast_panel.modulate.a = 0.0
	# 0.50.3 (playtest: "error messages like 'the hut is full' need to sit above the top of the
	# sheet"): the panel floats (drawn over the sheet, z_index), and a slot of its height keeps
	# its place in the block, so nothing below it jumps; with no sheet open it sits in the slot,
	# with one open just above the sheet's top edge (`_place_toast`).
	_toast_slot = Control.new()
	_toast_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_toast_slot)
	_toast_panel.z_index = TOAST_Z
	add_child(_toast_panel)
	# 0.25: shown only while someone is teaching you something that has a game to practise with.
	practise_button = UI.button("Practise", func(): practise_pressed.emit())
	practise_button.add_theme_color_override("font_color", Palette.HEARTH)
	# 0.28 (playtest: "all the buttons on the rightmost side are cut off like the whole UI is
	# off-center"): this button's words were longer than the screen is wide and it wasn't
	# clipped, so it widened the whole bottom block past the right edge while a lesson was
	# on. Nothing in the HUD may set its own width from its text.
	practise_button.clip_text = true
	practise_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	practise_button.visible = false
	bottom.add_child(practise_button)
	# 0.79 (the designer: "a 'stop for the night' button so everyone pitches tents"): leading a band
	# out, its orders in one row over the status line, one tap each (Camp is the night's stop); the
	# order in force lit. Held: what it does. Gone in a fight (0.80: its screen is the fight's).
	orders_row = HBoxContainer.new()
	orders_row.name = "OrdersRow"
	orders_row.add_theme_constant_override("separation", 4)
	for o in ORDER_WORDS:
		var word: String = o
		var b := UI.button(String(ORDER_WORDS[o]), func(): order_pressed.emit(word))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 48)
		b.clip_text = true
		icon_word(b, Pictures.stat(String(ORDER_ICONS.get(o, ""))), "", 20)   # 0.82: a picture each, its word under it
		UI.long_press(b, func(): order_held.emit(word))
		_order_buttons[o] = b
		orders_row.add_child(b)
	orders_row.visible = false
	bottom.add_child(orders_row)
	_status = UI.label("", 14, Palette.TEXT)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var status_box := VBoxContainer.new()
	status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_box.add_theme_constant_override("separation", 6)
	_warn = UI.label("", 14, SEVERITY[2])
	_warn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warn.visible = false
	status_box.add_child(_warn)
	# 0.62 (playtest: "'Building the stone storehouse' flickers between one and two rows depending on
	# which digits of time remaining display. Pick either one or two rows and stick to it for the
	# whole task"): the line lies over an unseen twin holding the widest the line has been in this
	# task, its digits made the widest digit; the pair is as tall as the taller, so the rows a task
	# takes are fixed by its longest form and never change as the time counts down.
	var status_stack := MarginContainer.new()
	status_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		status_stack.add_theme_constant_override("margin_" + side, 0)
	_status_sizer = UI.label("", 14, Palette.TEXT)
	_status_sizer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_sizer.modulate = Color(1, 1, 1, 0)
	status_stack.add_child(_status_sizer)
	status_stack.add_child(_status)
	status_box.add_child(status_stack)
	_status_stack = status_stack
	# 0.80: in a fight the line is the fight log: its last two lines, each one line high (cut with an
	# ellipsis, never wrapped), so the row is the same height whatever is said; the bell beside it
	# opens the whole of it
	# 0.80 (the designer's day-409 fight: casting took rest to a collapse with nothing said): over the
	# log, a line of its own when casting costs too much: about to, already, or collapsed (main's words,
	# FightLog.warning_words); hidden when there's nothing to say and off a fight
	_fight_warn = UI.label("", 14, SEVERITY[2])
	_fight_warn.name = "FightWarn"
	_fight_warn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fight_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fight_warn.visible = false
	status_box.add_child(_fight_warn)
	_log_box = VBoxContainer.new()
	_log_box.name = "FightLog"
	_log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_box.add_theme_constant_override("separation", 2)
	_log_old = _log_label(Palette.MUTED)
	_log_new = _log_label(Palette.TEXT)
	_log_box.add_child(_log_old)
	_log_box.add_child(_log_new)
	_log_box.visible = false
	status_box.add_child(_log_box)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(0, 5)
	_progress.max_value = 1.0
	_progress.step = 0.0   # 0.57: continuous, so it can glide (Range snaps to its step)
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := StyleBoxFlat.new()
	track.bg_color = Palette.BORDER
	_progress.add_theme_stylebox_override("background", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Palette.PROGRESS   # 0.82 (the designer: "Progress bars are blue, not red")
	_progress.add_theme_stylebox_override("fill", fill)
	_progress.visible = false
	status_box.add_child(_progress)
	var status_panel := UI.panel("", status_box)
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 0.72 (playtest: "Maybe just show the most recent 2 and do a notification history button
	# somewhere"): a bell at the status line's right end, just under where the toasts show: the
	# notifications seen lately, newest first. It stays in a fight, as the status line does.
	var status_row := HBoxContainer.new()
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_theme_constant_override("separation", 8)
	status_row.add_child(status_panel)
	history_button = IconButton.new("bell", func():
		mark_read()   # 0.91: opening it marks all read
		history_pressed.emit())
	history_button.tooltip_text = "Notifications"
	history_button.size_flags_vertical = Control.SIZE_FILL
	status_row.add_child(history_button)
	bottom.add_child(status_row)
	# 0.80: the stats bar: in a fight the map's needs bar (its last chip HP and STR) comes down here,
	# the width of the screen, between the log and Fight/Pause
	stats_panel = PanelContainer.new()
	stats_panel.name = "StatsBar"
	stats_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_panel.visible = false
	bottom.add_child(stats_panel)

	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 8)
	bottom.add_child(tools)
	_fight_hides.append(tools)
	sleep_button = UI.button("Rest", func(): sleep_pressed.emit())   # 0.32+: relax, nap or sleep
	# 0.16 (playtest): Do is the place, Craft is the pack; Menu went up to the top bar to make room.
	talk_button = UI.button("Talk", func(): people_pressed.emit())
	# 0.82 (the designer: "Do, Talk, Eat, Drink, Rest, Wait, Realm, Stance, Pack and the rest all become
	# an icon with small text under it... consistent with those already used elsewhere (e.g. the
	# existing Rest icon)"): the needs' own pictures for Eat, Drink and Rest (the top bar's), the
	# hourglass for Wait, the fight row's crossed swords for Stance
	var do_button := UI.button("Do", func(): do_pressed.emit())
	var eat_button := UI.button("Eat", func(): eat_pressed.emit())
	var drink_button := UI.button("Drink", func(): drink_pressed.emit())
	tutor = {"do": do_button, "talk": talk_button, "eat": eat_button, "drink": drink_button, "rest": sleep_button, "needs": _needs_grid, "menu": menu_button}   # 0.84 (dream; 0.99: the need chips)
	for p in [[do_button, "do"], [talk_button, "talk"], [eat_button, "food"], [drink_button, "water"], [sleep_button, "rest"]]:
		var b: Button = p[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true  # the text doesn't set the width: five equal buttons (0.11, playtest)
		icon_word(b, Pictures.stat(String(p[1])))
		tools.add_child(b)

	# The bottom row: a column each side of the d-pad (0.9.1, playtest: room for Pack and
	# Stance): Wait over Stance on the left, Zoom over Pack on the right.
	var pad_row := HBoxContainer.new()
	pad_row.add_theme_constant_override("separation", 8)
	bottom.add_child(pad_row)
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 8)
	pad_row.add_child(left_col)
	# A toggle: tap to let time run (waiting, working, building), tap again to stop. The
	# middle of the d-pad opens the map (0.15; it used to be a hold-to-wait).
	hold_button = UI.button("Wait", Callable())
	hold_button.toggle_mode = true
	hold_button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# The text must never set the button's width: the pad in the middle stays centred
	# whatever the label says ("Learning (tap to stop)" wraps instead).
	hold_button.clip_text = true
	hold_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hold_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_word(hold_button, Pictures.stat("time"), "", PAD_ICON)
	centre_icon_word(hold_button)
	hold_button.toggled.connect(func(on: bool):
		if on:
			hold_started.emit()
		else:
			hold_ended.emit())
	left_col.add_child(hold_button)
	var stance_button := UI.button("Stance", func(): stance_pressed.emit())
	stance_button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	icon_word(stance_button, Pictures.stat("stance"), "", PAD_ICON)   # 0.87: the knight in the hawk (make_ui_icons.gd)
	centre_icon_word(stance_button)
	left_col.add_child(stance_button)
	_stance_button = stance_button
	pad = DPad.new()
	tutor["pad"] = pad
	tutor["wait"] = hold_button
	pad.direction.connect(func(d): pad_direction.emit(d))
	pad.released.connect(func(): pad_released.emit())
	pad.centre_tapped.connect(func(): map_toggled.emit())
	pad_row.add_child(pad)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	pad_row.add_child(side)
	# 0.72 (playtest: "where the zoom button is now, put Realm"): Realm over Pack; Zoom is an icon
	# in the top bar now
	realm_button = UI.button("Realm", func(): realm_pressed.emit())
	# 0.91 (the designer: "'Pack' is renamed 'Pack & Storage' everywhere the player sees it")
	_pack_button = UI.button("Pack & Storage", func(): pack_pressed.emit())
	tutor["pack"] = _pack_button   # 1.7 (npe_hood_worn)
	for p in [[realm_button, "realm"], [_pack_button, "pack"]]:
		var b: Button = p[0]
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		icon_word(b, Pictures.stat(String(p[1])), "", PAD_ICON)
		centre_icon_word(b)
		side.add_child(b)
	_pad_side = side
	# 0.59 (playtest: "for the fight UI on the map, re-add the Zoom button. a lot of the time I'm
	# shooting at something off-screen"): Zoom stays in a fight (0.72: up in the top bar beside
	# Menu); the column of Realm and Pack goes with the pad, so the Fight toggle has the row.
	_fight_hides.append_array([_stance_button, pad, _pack_button, side])

	_death = PanelContainer.new()
	_death.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_death.custom_minimum_size = Vector2(340, 0)
	_death.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_death.grow_vertical = Control.GROW_DIRECTION_BOTH
	_death_box = VBoxContainer.new()
	_death_box.add_theme_constant_override("separation", 10)
	_death.add_child(_death_box)
	_death_text = UI.label("", 15, Palette.TEXT)
	_death_box.add_child(_death_text)
	var newcomer := UI.button("Begin again", func(): new_character_pressed.emit())   # 0.94: an heir, or a newcomer here or on a new land
	_death_box.add_child(newcomer)
	_death_box.add_child(UI.button("Menu", func(): menu_pressed.emit()))
	_death.hide()
	add_child(_death)


## 0.82 (the designer: "Main map buttons... all become an icon with small text under it"): `b`
## with its picture over its word, the word small. `tex` a picture (a stat's, the needs' own), or
## with `glyph` one of IconButton's drawn signs ("menu", as the fight's row draws it).
## The button's own `text` is still its word (what checks and the toggles' words set), drawn under
## the picture; the button keeps its height (48 at least): the picture is sized to fit, never the
## button to the picture. Meta "map_icon": what it shows (the checks).
const ICON_PX := 22      # a picture on the row of five
const PAD_ICON := 28     # a picture on the pad's taller side buttons
const ORDER_ICONS := {"follow": "band", "feed": "food", "camp": "rest", "break": "intent_flee", "wait": "time", "free": "people"}

static var _look: Theme = null   # (the game's theme: a button not yet in the tree has none)

static func icon_word(b: Button, tex: Texture2D, glyph := "", px := ICON_PX) -> void:
	b.add_theme_font_size_override("font_size", UI.px(11))
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", px)
	b.add_theme_constant_override("h_separation", 0)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:   # (tighter, so picture and word fit 48 px)
		if _look == null:
			_look = UI.make()
		var base: StyleBox = b.get_theme_stylebox(state) if b.has_theme_stylebox_override(state) else _look.get_stylebox(state, "Button")
		if base is StyleBoxFlat:
			var sb: StyleBoxFlat = base.duplicate()
			sb.content_margin_top = 4
			sb.content_margin_bottom = 3
			sb.content_margin_left = 2
			sb.content_margin_right = 2
			b.add_theme_stylebox_override(state, sb)
	if tex == null:   # a drawn sign over an empty picture of the same size
		var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
		tex = ImageTexture.create_from_image(img)
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		holder.offset_top = 4
		holder.offset_bottom = 4 + px
		var g := IconButton.Glyph.new()
		g.kind = glyph
		g.scale_to = px / 30.0
		holder.add_child(g)
		b.add_child(holder)
	b.icon = tex
	b.set_meta("map_icon", glyph if glyph != "" else tex.resource_path.get_file())


## 0.91 (the designer: "every map button centres its icon with its word under it. The top row already
## does; Realm, Wait etc. don't"): a button stretched taller than its picture and word (the pad's side
## buttons) drew the picture at its top and the word in its middle. Its own picture and word are now
## drawn unseen (kept for the checks and the toggles' words, as a compact row keeps its text) and a face
## over it draws them together in its middle; nothing of it counts toward the button's size. The face's
## word follows the button's (`_centre_now`, when Wait's words change), never a frame.
static func centre_icon_word(b: Button) -> void:
	b.set_meta("centred", true)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(c, Color(0, 0, 0, 0))
	for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color", "icon_disabled_color"]:
		b.add_theme_color_override(c, Color(1, 1, 1, 0))
	var face := VBoxContainer.new()
	face.name = "CentreFace"
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.offset_left = 2
	face.offset_right = -2
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.add_theme_constant_override("separation", 1)
	var px := float(b.get_theme_constant("icon_max_width"))
	var pic := TextureRect.new()
	pic.texture = b.icon
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(px, px)
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(pic)
	var word := Label.new()
	word.text = b.text
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 1.2 (wait_button_next; the phone showed Wait as a bare hourglass): one line, never wrapped. It
	# took the button's wrapping (Wait's, from 0.9: "the text never moves the d-pad"), and a wrapping,
	# clipped label in the face's box is given no height: the word was laid out one pixel tall. The
	# words are short now (Wait, Tap to pause, the work's verb); one too long ends in an ellipsis, and the
	# face is over the button, so nothing of it moves the pad.
	word.autowrap_mode = TextServer.AUTOWRAP_OFF
	word.clip_text = true
	word.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	word.add_theme_font_size_override("font_size", UI.px(11))
	word.add_theme_color_override("font_color", Palette.TEXT)
	word.custom_minimum_size.x = 1.0
	face.add_child(word)
	b.add_child(face)
	b.set_meta("centre_word", word)
	b.draw.connect(func(): _centre_now(b))   # (redrawn: its words, size or state changed)


## 1.2 (wait_button_next): the big left button's picture to match its word: `key` "stat:<id>",
## "item:<id>", "skill:<id>" (Pictures.skill), or "pause" (two bars, drawn once). Set only when it changes.
var _hold_icon_key := "stat:time"
static var _pause_tex: Texture2D = null

func show_hold_icon(key: String, defs = null) -> void:
	if key == _hold_icon_key or hold_button == null:
		return
	var tex: Texture2D = null
	if key == "pause":
		tex = _pause_icon()
	elif key.begins_with("skill:") and defs != null:
		tex = Pictures.skill(defs, key.trim_prefix("skill:"))
	elif key.begins_with("item:") and defs != null:
		tex = Pictures.of(defs, key)
	elif key.begins_with("stat:"):
		tex = Pictures.stat(key.trim_prefix("stat:"))
	if tex == null:
		return
	_hold_icon_key = key
	hold_button.icon = tex
	hold_button.set_meta("hold_icon", key)
	if hold_button.has_meta("centre_word"):
		var pic = (hold_button.get_meta("centre_word") as Label).get_parent().get_child(0)
		if pic is TextureRect:
			pic.texture = tex


## Two upright bars, parchment-light with a dark rim: seen on the pressed (dark) button, which is the
## only time it shows.
static func _pause_icon() -> Texture2D:
	if _pause_tex == null:
		var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for bx in [7, 19]:
			img.fill_rect(Rect2i(bx, 5, 7, 22), Color("3a2a1a"))
			img.fill_rect(Rect2i(bx + 1, 6, 5, 20), Palette.PANEL)
		_pause_tex = ImageTexture.create_from_image(img)
	return _pause_tex


## The face follows the button: its words, their size (a fight's 18 px), pressed or greyed.
static func _centre_now(b: Button) -> void:
	if not b.has_meta("centre_word"):
		return
	var l: Label = b.get_meta("centre_word")
	if l.text != b.text:
		l.text = b.text
	var fs: int = b.get_theme_font_size("font_size")
	if l.get_theme_font_size("font_size") != fs:
		l.add_theme_font_size_override("font_size", fs)
	var c: Color = Palette.PANEL if b.button_pressed else Palette.TEXT
	if b.disabled:
		c = Color(Palette.TEXT, 0.5)
	if l.get_theme_color("font_color") != c:
		l.add_theme_color_override("font_color", c)
	var dim := 0.4 if b.disabled else 1.0
	var pic: Control = l.get_parent().get_child(0)
	if pic.modulate.a != dim:
		pic.modulate.a = dim


## 0.91 (the designer: "Zoom shows '-' when a tap would zoom out and '+' when it would zoom in"): the
## lens's sign, on the map's Zoom and the fight's; main says which after every zoom.
func show_zoom(zoom_in: bool) -> void:
	for b in [zoom_button, fight_zoom_button]:
		if b != null and b.zoom_in != zoom_in:
			b.zoom_in = zoom_in
			for g in b.get_children():
				if g is IconButton.Glyph:
					g.zoom_in = zoom_in
					g.queue_redraw()


## 0.79: the band orders' words on the quick row (sim/systems/orders.gd ORDERS, in its order).
const ORDER_WORDS := {"follow": "Follow", "feed": "Feed", "camp": "Camp", "break": "Break", "wait": "Wait", "free": "Free"}


## 0.79: the quick row of band orders, shown (`on`) with the order in force (`current`) lit; `able`:
## the orders that can be given now (the rest greyed).
func show_orders(on: bool, current: String, able: Dictionary = {}) -> void:
	_orders_on = on
	orders_row.visible = on and not _fight_mode
	if not on:
		return
	for o in _order_buttons:
		var b: Button = _order_buttons[o]
		var lit: bool = o == current
		b.add_theme_color_override("font_color", Palette.HEARTH if lit else Palette.TEXT)
		b.add_theme_color_override("font_disabled_color", Palette.HEARTH if lit else Palette.MUTED)
		b.disabled = not lit and not bool(able.get(o, true))
		# 0.91 (the designer: "the active order's button should be highlighted"): the order in force
		# has a hearth-coloured frame, not only its word in hearth colour
		for k in ["normal", "disabled", "hover", "pressed"]:
			b.remove_theme_stylebox_override(k)
		if lit:
			var sb: StyleBox = b.get_theme_stylebox("normal").duplicate()
			if sb is StyleBoxFlat:
				sb.border_color = Palette.HEARTH
				sb.set_border_width_all(3)
			for k in ["normal", "disabled", "hover", "pressed"]:
				b.add_theme_stylebox_override(k, sb)
	b_lit_meta(current)


## (the checks read which order button is lit from its meta)
func b_lit_meta(current: String) -> void:
	orders_row.set_meta("lit", current)


## 0.91 (the designer: "a Band Status icon button top right, under the menu"): shown while the
## player leads a band out; it opens the band's status sheet (main._open_band_status). Made the first
## time it's wanted, and set under the top bar's right end each time it's shown (the bar's height
## changes with the need chips).
var band_button: Button = null

func show_band_status(on: bool) -> void:
	if band_button == null:
		if not on:
			return
		band_button = IconButton.new("band", func(): band_pressed.emit(), Pictures.stat("band"))
		band_button.name = "BandStatus"
		band_button.tooltip_text = "Band status"
		add_child(band_button)
	band_button.visible = on and not _fight_mode
	if band_button.visible and top_panel != null:
		var r := top_panel.get_global_rect()
		band_button.position = Vector2(r.end.x - IconButton.SIDE, r.end.y + 6.0)


## One chip per need (in the data's order), plus a last chip for mood, or health once hurt.
func setup_needs(rows: Array) -> void:
	for c in _needs_grid.get_children():
		c.queue_free()
	_chips = {}
	for r in rows:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 1)
		box.mouse_filter = Control.MOUSE_FILTER_STOP
		var need_id: String = r[0]
		box.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
				need_tapped.emit(need_id))
		var line := HBoxContainer.new()
		var name := UI.label(r[1], 12, Palette.MUTED)
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		var state := UI.label("", 12, SEVERITY[0])
		state.autowrap_mode = TextServer.AUTOWRAP_OFF
		state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		# 0.28 (playtest: "the buttons on the rightmost side are cut off like the whole UI is
		# off-center"): with several needs in a bad way ("Weak from hunger", "Weak from
		# thirst", "Hypothermic") the words set the chips' width, the three columns outgrew the
		# screen and the whole top bar, Menu and all, ran off the right edge. The word takes
		# the room there is and is cut with an ellipsis; it never sets a width.
		state.clip_text = true
		state.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		state.resized.connect(_refit_word.bind(state))   # 0.80: fitted again when its room changes (the bar moves down in a fight; "STR 10" was cut to "STR 1")
		state.set_meta("name_label", name)   # 0.99: the name gives way to a word that won't fit beside it
		name.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		# 0.65 (playtest: "put a need icon beside each need label ([icon] Food, bar under it). Tiny is fine")
		var pic := TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(NEED_ICON, NEED_ICON)
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.texture = Pictures.stat(need_icon(need_id, String(r[1])))
		line.add_child(pic)
		line.add_theme_constant_override("separation", 3)
		line.add_child(name)
		var trend := Trend.new()   # 0.31+: an arrow for which way it's going
		line.add_child(trend)
		line.add_child(state)
		box.add_child(line)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 4)
		bar.max_value = 100
		var bg := StyleBoxFlat.new()
		bg.bg_color = Palette.BORDER
		bar.add_theme_stylebox_override("background", bg)
		var fills := []
		for col in SEVERITY:
			var f := StyleBoxFlat.new()
			f.bg_color = col
			fills.append(f)
		bar.add_theme_stylebox_override("fill", fills[0])
		box.add_child(bar)
		_needs_grid.add_child(box)
		_chips[r[0]] = {"name": name, "state": state, "bar": bar, "fills": fills, "trend": trend, "pic": pic}


## 0.65: the picture for a need chip (Pictures.stat): the need's own; the last chip's by what it
## shows (HP or Health: a heart; else Mood).
const NEED_ICON := 14.0
const SMALL := 0.72   # 1.1 (hud_whitespace): the top bar's zoom and menu buttons, a share of IconButton.SIDE
const NEED_PICTURES := {"warmth": "need_warmth"}

static func need_icon(id: String, label: String) -> String:
	if id == "_body":   # (0.80: at HP 0 in a fight it is Strength's: "STR 7/10", the same heart)
		return "hp" if label.begins_with("HP") or label.begins_with("Health") or label.begins_with("STR") else "mood"
	return String(NEED_PICTURES.get(id, id))


## Shows a need: its level (0..100), a word for its state, and how bad it is (0..3).
func show_need(id: String, label: String, level: float, state: String, severity: int, trend := 0) -> void:
	var c: Dictionary = _chips[id]
	c.trend.set_trend(trend, SEVERITY[severity])
	if c.name.text != label and id == "_body":   # (HP, Health or Mood: its picture follows)
		c.pic.texture = Pictures.stat(need_icon(id, label))
	c.name.text = label
	if c.state.text != state:
		c.state.text = state
		_fit_word(c.state)
	# 0.79 (perf079: the phone's HUD 6-9 ms a refresh): an override set again, even to what it was,
	# is a theme change (the word shaped afresh, the bar's box and size worked out again, its
	# container told), twenty times a second for every chip. Set only when the severity moves.
	if int(c.get("sev", -1)) != severity:
		c["sev"] = severity
		c.state.add_theme_color_override("font_color", SEVERITY[severity])
		c.bar.add_theme_stylebox_override("fill", c.fills[severity])
	c.bar.value = level


## 0.46 (playtest: Belonging "isolat" cut off): a need's word steps down a size or two to fit
## the room its column has before it's cut with an ellipsis (0.28: it never sets a width).
const WORD_SIZES := [12, 11, 10, 9, 8]   # 0.80: 8 last ("Coughing" beside HP)

func _fit_word(l: Label) -> void:
	if not is_instance_valid(l):
		return
	var room: float = l.size.x
	if room <= 1.0:
		# Not laid out yet: once it is. 0.58: on its own `resized` (it was call_deferred every frame,
		# for good while the label was hidden, the fight screen's; a label freed with a call still
		# pending crashed the game, signal 11 in _fit_word, found replaying the player's raid of day 159).
		if not l.resized.is_connected(_fit_word.bind(l)):
			l.resized.connect(_fit_word.bind(l), CONNECT_ONE_SHOT)
		return
	var font: Font = l.get_theme_font("font")
	# 0.99 (belonging_isolated; the designer: belonging "isolat" should be isolated): a word that
	# won't fit beside the need's name even at the smallest size takes the name's room (the need's
	# picture stays and says which it is): "Isolated", "Weak from hunger", "Hypothermic" whole.
	var nm = l.get_meta("name_label", null)
	if nm is Label and is_instance_valid(nm):
		var sep: float = float(l.get_parent().get_theme_constant("separation")) if l.get_parent() is BoxContainer else 3.0
		var name_w: float = (nm as Label).get_combined_minimum_size().x + sep
		var with_name: float = room - (0.0 if nm.visible else name_w)
		var smallest: int = UI.px(WORD_SIZES[-1])
		var fits_named: bool = font == null or font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, smallest).x <= with_name
		if fits_named != nm.visible:
			nm.visible = fits_named
		room = with_name if fits_named else with_name + name_w
	for px in WORD_SIZES:
		var size: int = UI.px(px)
		l.add_theme_font_size_override("font_size", size)
		if font == null or font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= room:
			return


## 0.80: a need's word fitted again when its width changes (only its width: a new font size changes
## its height, and that resize must not fit it again, or it never ends).
func _refit_word(l: Label) -> void:
	if not is_instance_valid(l) or absf(l.size.x - float(l.get_meta("w", -1.0))) <= 0.5:
		return
	l.set_meta("w", l.size.x)
	_fit_word(l)


## The death screen: the words, and a button for each heir who could take over.
func show_death(text: String, heirs: Array = []) -> void:
	_death_text.text = text
	for b in _heir_buttons:
		b.queue_free()
	_heir_buttons = []
	for h in heirs:  # [id, label]
		var id: int = h[0]
		var b := UI.button("Continue as %s" % h[1], func(): succeed_pressed.emit(id))
		b.add_theme_color_override("font_color", Palette.HEARTH)
		_death_box.add_child(b)
		_death_box.move_child(b, _death_box.get_child_count() - 3)  # above the new-character and Menu buttons (0.80: the skip's is gone)
		_heir_buttons.append(b)
	_death.show()
	hold_button.disabled = true


func show_clock(date: String, time: String, place: String) -> void:
	_date.text = date
	_time.text = time
	if _place.text != place:
		_place.text = place
		_fit_weather()


## 0.99.1: the status row: [[words, how]], how is "good" (green), "bad" (orange), "grave" (red)
## or "neutral" (blue). Rebuilt only when it changes; hidden when empty or in a fight.
const STATUS_COLOURS := {"good": Palette.GOOD, "bad": Palette.HEARTH, "grave": Palette.DANGER, "neutral": Palette.COLD}

func show_statuses(list: Array) -> void:
	var key := JSON.stringify(list)
	if key == _statuses_key:
		return
	_statuses_key = key
	for c in _statuses.get_children():
		c.queue_free()
	for st in list:   # 1.1: each a chip, " · " and its word, so they read on from the weather
		var chip := HBoxContainer.new()
		chip.add_theme_constant_override("separation", 0)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dot := UI.label(" · ", 12, Palette.MUTED)
		dot.autowrap_mode = TextServer.AUTOWRAP_OFF
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(dot)
		var l := UI.label(String(st[0]), 12, STATUS_COLOURS.get(String(st[1]), Palette.TEXT))
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.set_meta("status", true)
		chip.add_child(l)
		chip.set_meta("dot", dot)
		chip.set_meta("word", l)
		_statuses.add_child(chip)
	_statuses.visible = not list.is_empty()
	_fit_weather()


## The statuses shown: [[words, colour]] (those `_fit_weather` had room for).
func statuses_shown() -> Array:
	return _status_chips().filter(func(c): return c.visible).map(func(c): return [c.get_meta("word").text, c.get_meta("word").get_theme_color("font_color")])


func _status_chips() -> Array:
	return _statuses.get_children().filter(func(c): return not c.is_queued_for_deletion() and c.has_meta("word"))


## 1.1: the weather line fitted to its width. The statuses go on it after the weather when they fit
## beside at least WEATHER_LEAST of it (the weather's words cut short with an ellipsis, the temperature
## first, as 0.34 has it); else they take a row of their own under it, the bar's full width (the
## row they had before 1.1), and any that fit on neither are left off the end. The weather's words
## are as wide as they are, up to the line.
const WEATHER_LEAST := 0.45   # of the line: the least of the weather kept beside the statuses

func _fit_weather() -> void:
	if _weather == null or _statuses == null or _status_row == null:
		return
	var room: float = _weather.size.x
	if room < 1.0:
		return
	var f: Font = _place.get_theme_font("font")
	var px: int = _place.get_theme_font_size("font_size")
	var pw: float = minf(ceilf(f.get_string_size(_place.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 1.0, room)
	var chips := _status_chips()
	var total := 0.0
	var widths := []
	for c in chips:
		var cw: float = c.get_meta("dot").get_combined_minimum_size().x + c.get_meta("word").get_combined_minimum_size().x
		widths.append(cw)
		total += cw
	var inline := chips.is_empty() or total <= room - minf(pw, room * WEATHER_LEAST)
	var line_room := room
	if inline:
		pw = minf(pw, room - total)
		if _statuses.get_parent() != _weather:
			_statuses.reparent(_weather, false)
	else:
		line_room = _status_row.size.x if _status_row.size.x > 1.0 else room
		if _statuses.get_parent() != _status_row:
			_statuses.reparent(_status_row, false)
	_status_row.visible = not inline and _statuses.visible and not _fight_mode
	if absf(_place.custom_minimum_size.x - pw) > 0.5:
		_place.custom_minimum_size.x = pw
	var used := 0.0
	for i in chips.size():
		var cw: float = widths[i]
		var dot: Control = chips[i].get_meta("dot")
		dot.visible = inline or i > 0   # (a row of its own starts with the word)
		if not dot.visible:
			cw -= dot.get_combined_minimum_size().x
		chips[i].visible = used + cw <= line_room
		if chips[i].visible:
			used += cw


## The status line, the hold button's words, and how far along what's being done is
## (0..1; below 0 hides the bar).
func show_status(text: String, hold_text: String, progress := -1.0, warn := "", warn_severity := 2, task := "") -> void:
	if _status.text != text:
		_status.text = text
		_size_status(text, task)
	# 0.50.3 (playtest: "'Wren is exhausted' overlays the foraging I'm doing so I can't see what
	# I'm doing"): a need that bites has its own line above the work's, which stays with its bar.
	if _warn.text != warn:
		_warn.text = warn
	if _warn.visible != (warn != "" and not _fight_mode):
		_warn.visible = warn != "" and not _fight_mode   # (0.80: in a fight the needs bar is under the log)
	if warn != "":
		var wc: Color = SEVERITY[clampi(warn_severity, 1, SEVERITY.size() - 1)]
		if not _warn.has_theme_color_override("font_color") or _warn.get_theme_color("font_color") != wc:   # 0.79: only when it changes (a theme change each time)
			_warn.add_theme_color_override("font_color", wc)
	if hold_button.text != hold_text:
		hold_button.text = hold_text
		_centre_now(hold_button)   # (0.91: its words may take another line)
	if _fight_mode and _log_hint != text:   # 0.80: the log's words until something is said in the fight
		_log_hint = text
		_show_log()
	var was_shown: bool = _progress.visible
	_progress.visible = progress >= 0.0 and not _fight_mode
	if progress >= 0.0:
		# 0.57 (perf057; playtest: "progress bars... are a bit choppy"): the words are set 20 times a
		# second, and a game minute's step taken over a few frames holds the clock still and then
		# lets it catch up, so the bar went in stairs. It glides to where the work is now
		# (`_process`); a new round, or the bar just shown, starts where it is.
		_progress_goal = clampf(progress, 0.0, 1.0)
		if not was_shown or _progress_goal < _progress.value:
			_progress.value = _progress_goal


var _status_sizer: Label
var _status_task := ""


## 0.62: the twin under the status line. `task` names what the line is about (the screen's: an
## action and its process or plan); with none, the line's words without their numbers do. A new
## task takes its own widest form; the same task keeps the widest it has had.
func _size_status(text: String, task: String) -> void:
	var key := task if task != "" else _numberless(text)
	var wide := _widest_form(text)
	if key != _status_task or _width_of(wide) > _width_of(_status_sizer.text):
		_status_sizer.text = wide
	_status_task = key


static func _numberless(text: String) -> String:
	var out := ""
	for ch in text:
		if not ch in "0123456789":
			out += ch
	return out


## Every run of digits as the widest digit, and at least two of them ("9 min" may become "10 min").
func _widest_form(text: String) -> String:
	var wd := _wide_digit()
	var out := ""
	var run := 0
	for i in text.length() + 1:
		var ch := text[i] if i < text.length() else ""
		if ch != "" and ch in "0123456789":
			run += 1
			continue
		if run > 0:
			out += wd.repeat(maxi(run, 2))
			run = 0
		out += ch
	return out


var _wide := ""

func _wide_digit() -> String:
	if _wide == "":
		var best := -1.0
		for d in "0123456789":
			var w := _width_of(d)
			if w > best:
				best = w
				_wide = d
	return _wide


func _width_of(t: String) -> float:
	var f: Font = _status.get_theme_font("font")
	return f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, _status.get_theme_font_size("font_size")).x


## 0.68 (playtest: "a level-up toast covered 'learned a new spell'", and level-ups for many skills
## covered other toasts): a toast no longer replaces the one before it. Every toast still up is
## shown, each for its own time, the newest at the bottom (`_toast`: what the checks read) and the
## older over it (`_older`), up to STACK_MOST at once (past that the oldest goes first).
## 0.72 (playtest: "Notifications stacking is better than not seeing the ones that get overlaid but
## it now takes up a lot of real estate. Maybe just show the most recent 2 and do a notification
## history button somewhere"): two at most; every toast is also kept in `history` (the bell). The same
## words again only refresh their own line. A toast with a `key` ("level") is added to the line of
## that key still up instead of a line of its own: several skills' level-ups are one line.
## `toast("")` clears them all.
const STACK_MOST := 2
## 0.86 (designer: "when the minimap is open, toasts and notifications sit behind it"): the toasts
## float over the sheet (TOAST_Z) except while the land map is open, when they drop back into the
## HUD's own order, under the map (main.gd calls this as it shows and hides).
const TOAST_Z := 2

func toasts_under_map(under: bool) -> void:
	if _toast_panel != null:
		_toast_panel.z_index = 0 if under else TOAST_Z


const HISTORY_MOST := 100   # 0.72: the notifications kept for the bell (in memory only, not saved)
const HISTORY_SAME_MS := 2000   # the same words again this soon are one entry (a refreshed toast)

## 0.72: every toast shown, oldest first: {text, colour, t (game seconds), n (times said in a row), ms}.
var history := []
## The game's clock for the history (main sets it; game seconds).
var game_time: Callable = Callable()


## 1.3 (personal_news_first): set by main while it says what the player did or had happen to them
## (their aims, body, magic, and household): such toasts are kept over the world's news in the stack
## and listed first in Notifications ("About you").
var about_me := false

func _remember(msg: String, colour: Color, me := false) -> void:
	var now := Time.get_ticks_msec()
	if not history.is_empty():
		var last: Dictionary = history[history.size() - 1]
		if String(last.text) == msg and now - int(last.ms) <= HISTORY_SAME_MS:
			last.ms = now
			return
		if String(last.text) == msg:
			last.n = int(last.n) + 1
			last.ms = now
			last.t = int(game_time.call()) if game_time.is_valid() else 0
			_set_unread(unread + 1)
			return
	history.append({"text": msg, "colour": colour, "t": int(game_time.call()) if game_time.is_valid() else 0, "n": 1, "ms": now, "me": me})
	while history.size() > HISTORY_MOST:
		history.remove_at(0)
	_set_unread(unread + 1)


## 0.91 (the designer: "Notification bell: empty when nothing is unread, orange when something is;
## opening it marks all read, so it goes back to empty"): what has come to the bell since it was last
## opened (in memory, as the history is). The bell is drawn filled while it is above nought.
var unread := 0

func _set_unread(n: int) -> void:
	var was := unread > 0
	unread = mini(n, HISTORY_MOST)
	if (unread > 0) != was and history_button != null:
		for g in history_button.get_children():
			if g is IconButton.Glyph:
				g.lit = unread > 0
				g.queue_redraw()


func mark_read() -> void:
	_set_unread(0)


## 0.73 (playtest: "bell only for the share notifications"): kept under the bell without a toast.
func to_bell(msg: String, colour := Palette.MUTED) -> void:
	if msg != "":
		_remember(msg, colour)


## 1.3 (personal_news_first; a newcomer's playtest: "a dozen covenant notices from villages I've never
## met, at 1 am", burying "You've done it"): other villages' doings of one kind on one game day are one
## line under the bell. The first is its own words; from the second, `many` with the count in words
## ("Ten villages chose their covenants"), its lines kept under it (`lines`), listed by a tap on it in
## Notifications. No toast: the caller toasts what is about the player, home, or a neighbour.
## Ties and cost: the bell's own history (memory only, not saved); one scan of the history a fold.
func fold_to_bell(key: String, line: String, many: String, day: int, colour := Palette.MUTED) -> void:
	if line == "":
		return
	for i in range(history.size() - 1, -1, -1):
		var h: Dictionary = history[i]
		if String(h.get("fold", "")) == key and int(h.get("day", -1)) == day:
			(h.lines as Array).append(line)
			h.text = many % Words.count_word((h.lines as Array).size())
			h.t = int(game_time.call()) if game_time.is_valid() else 0
			h.ms = Time.get_ticks_msec()
			history.remove_at(i)   # (to the newest end: it has just grown)
			history.append(h)
			_set_unread(unread + 1)
			return
	history.append({"text": line, "colour": colour, "t": int(game_time.call()) if game_time.is_valid() else 0, "n": 1,
			"ms": Time.get_ticks_msec(), "fold": key, "day": day, "lines": [line]})
	while history.size() > HISTORY_MOST:
		history.remove_at(0)
	_set_unread(unread + 1)


func clear_history() -> void:
	history.clear()
	# 1.3 (vision_fight_cleared; a newcomer's playtest: after waking, Notifications still offered "The last
	# fight" from the dream's vision): the fight log is the other world's too
	fight_lines.clear()
	_set_unread(0)

var _older: VBoxContainer
var _stack := []   # [{text, colour, until, at, key}], oldest first: the toasts still up


## 0.72.1: a petition waits (answered from Talk, at the top: main's `_petition_row`): Talk's words in
## the hearth's colour while it does, as the menu's button for it was.
func mark_talk(on: bool) -> void:
	if talk_button == null or talk_button.has_theme_color_override("font_color") == on:
		return
	if on:
		talk_button.add_theme_color_override("font_color", Palette.HEARTH)
	else:
		talk_button.remove_theme_color_override("font_color")


## A line over the map. 0.74 (playtest: "Notifications in red should be significant or bad, not just
## 'you turned on path building as you walk'"): the colour says what kind of news it is, and both
## DANGER and HEARTH read as red on the phone, so each is kept for its own:
##  - Palette.DANGER: bad things only: harm, death, danger, loss, a refusal that costs something,
##    a broken word;
##  - Palette.HEARTH: the genuinely significant, sparingly: a new level, an arrival (a partner, a
##    newcomer taken in, the next of the line), a petition waiting at Talk;
##  - Palette.GOOD: a good outcome;
##  - Palette.TEXT (the default) or MUTED: everything routine: toggles, "you start…", "stopped…",
##    a plain refusal ("Needs 2 stone."), instructions, news.
## tests/test_toast_colours074.py holds the literal ones to it.
## 1.3.2 (toasts_wait_sheets; the designer: "as a general rule - hide toast notifications behind sheets unless
## they're urgent", and "keep the answers to taps"): `news` is set by main while the frame speaks (not a
## tap's own handler, nor an event a tap's command made), `urgent` while it says what can't wait. With a
## sheet open, news that isn't urgent goes to `_behind`, and shows when the sheet closes, its time whole.
var news := false
var urgent := false
var _behind: Array = []        # as `_stack`'s, + secs: said while a sheet was open, oldest first
var _sheet_was_up := false

func _sheet_up() -> bool:
	return sheet != null and is_instance_valid(sheet) and sheet.visible


## A sheet opened: what was up goes behind it, but for the urgent and what the same tap said. The sheet
## closed: what waited comes up (the newest STACK_MOST; the bell has them all). 1.5 (toast_stays): a card that
## came up by itself hides nothing.
func _mind_sheet() -> void:
	var up := _sheet_up()
	if up == _sheet_was_up:
		return
	_sheet_was_up = up
	var now := Time.get_ticks_msec()
	_held_foot = 0.0
	if up and sheet.centred and not _stack.is_empty():   # (said as the card opened: its slot)
		_held_foot = _toast_foot if _toast_foot > 0.0 else _toast_slot.get_global_rect().end.y
	if up and sheet.centred:
		return   # 1.5 (toast_stays): a card leaves what was up where it was (what is said while it is up still waits)
	if up:
		var stay := []
		for t in _stack:
			if bool(t.over) or Engine.get_process_frames() - int(t.frame) <= 2:
				stay.append(t)
			else:
				t["secs"] = maxf(1.0, float(int(t.until) - now) / 1000.0)
				_behind.append(t)
		_stack = stay
	else:
		for t in _behind:
			t.at = now
			t.until = now + int(float(t.secs) * 1000)
		_stack = _behind + _stack   # (older than what the closing tap said: its answer is the newest, and stays)
		_behind = []
		_trim_stack()
	_show_stack()


func toast(msg: String, colour := Palette.TEXT, seconds := 3.0, key := "") -> void:
	var now := Time.get_ticks_msec()
	if msg == "":
		_stack.clear()
		_behind.clear()
		_show_stack()
		return
	var me := about_me or key == "level"   # 1.3 (personal_news_first): a level is the player's own too
	_remember(msg, colour, me)
	if news and not urgent and _sheet_up():
		for i in range(_behind.size() - 1, -1, -1):
			var w: Dictionary = _behind[i]
			if String(w.text) == msg or (key != "" and String(w.key) == key):
				if String(w.text) != msg:
					msg = String(w.text) + "\n" + msg
				_behind.remove_at(i)
		_behind.append({"text": msg, "colour": colour, "until": 0, "at": now, "key": key, "me": me, "secs": seconds, "over": false, "frame": 0})
		return
	for i in range(_stack.size() - 1, -1, -1):
		var t: Dictionary = _stack[i]
		if String(t.text) == msg or (key != "" and String(t.key) == key and now <= int(t.until)):
			if String(t.text) != msg:   # (a line of the same key: this one joins it)
				msg = String(t.text) + "\n" + msg
			seconds = maxf(seconds, float(int(t.until) - now) / 1000.0)
			_stack.remove_at(i)
	_stack.append({"text": msg, "colour": colour, "until": now + int(seconds * 1000), "at": now, "key": key, "me": me, "over": urgent, "frame": Engine.get_process_frames()})
	_trim_stack()
	_show_stack()


## Takes down what was said under `key`, up or waiting (a petition's notice, once it is answered). The
## bell keeps it.
func forget(key: String) -> void:
	var others := func(t): return String(t.get("key", "")) != key
	_stack = _stack.filter(others)
	_behind = _behind.filter(others)
	_show_stack()


func _trim_stack() -> void:
	while _stack.size() > STACK_MOST:
		# 1.3 (personal_news_first): the world's news makes way before the player's own
		var drop := 0
		if bool(_stack[0].get("me", false)):
			for j in _stack.size() - 1:
				if not bool(_stack[j].get("me", false)):
					drop = j
					break
		_stack.remove_at(drop)


## What the panel shows: `_stack`'s newest in `_toast`, the rest over it.
func _show_stack() -> void:
	if _stack.is_empty():
		_toast.text = ""
		_toast_until = 0
		_toast_panel.modulate.a = 0.0
	else:
		var last: Dictionary = _stack[_stack.size() - 1]
		_toast.text = String(last.text)
		_toast.add_theme_color_override("font_color", last.colour)
		_toast_until = int(last.until)
		_toast_at = int(last.at)
		_toast_panel.modulate.a = 1.0
	var older := _stack.slice(0, maxi(0, _stack.size() - 1))
	while _older.get_child_count() > older.size():
		var c := _older.get_child(_older.get_child_count() - 1)
		_older.remove_child(c)
		c.queue_free()
	while _older.get_child_count() < older.size():
		var l := UI.label("", 13, Palette.TEXT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_older.add_child(l)
	for i in older.size():
		var l: Label = _older.get_child(i)
		l.text = String(older[i].text)
		l.add_theme_color_override("font_color", older[i].colour)
	_older.visible = not older.is_empty()


## 0.87 (playtest: "'Tap again to plan the X here' appears after I've tapped to plan the building
## there"): takes down every toast up that was shown with `key` (a prompt whose moment has passed:
## placing a building, the 30 s "tap it again" left over the "planned" that followed it).
func untoast(key: String) -> void:
	_behind = _behind.filter(func(t): return String(t.get("key", "")) != key)
	var n := _stack.size()
	_stack = _stack.filter(func(t): return String(t.get("key", "")) != key)
	if _stack.size() != n:
		_show_stack()


## The words of every toast up, oldest first (for the checks).
func toasts_up() -> Array:
	return _stack.map(func(t): return String(t.text))


## 0.43 (playtest: "the 'stopped, picked over' notification from ruins obscures the last
## notification of what was actually found"): a toast that follows close on another (the
## work stopping right after its last round's find) is added under it as a second line,
## and the pair stays up as long as the longer of the two would have, from now. Otherwise
## it is an ordinary toast.
const FOLD_MS := 2000

func toast_after(msg: String, colour := Palette.TEXT, seconds := 3.0) -> void:
	var now := Time.get_ticks_msec()
	if news and not urgent and _sheet_up():   # 1.3.2: behind the sheet, on the line it follows
		if _behind.is_empty() or now - int(_behind[-1].at) > FOLD_MS or msg in String(_behind[-1].text):
			toast(msg, colour, seconds)
			return
		_remember(msg, colour)
		_behind[-1].text = String(_behind[-1].text) + "\n" + msg
		_behind[-1].secs = maxf(float(_behind[-1].secs), seconds)
		return
	if _stack.is_empty() or now > _toast_until or now - _toast_at > FOLD_MS or msg in _toast.text:
		toast(msg, colour, seconds)
		return
	_remember(msg, colour)
	var last: Dictionary = _stack[_stack.size() - 1]   # (0.68: into the newest of the stack)
	last.text = String(last.text) + "\n" + msg
	last.until = maxi(int(last.until), now + int(seconds * 1000))
	_show_stack()


var _toast_at := 0


var _progress_goal := 0.0
const PROGRESS_GLIDE := 0.12   # seconds: how quickly the bar catches up with the work

## 0.69.1 (playtest: "the magic minigame's start notification covers the game for a few
## seconds"): screens that fill the phone and are played (the lesson minigames, set by main). While
## one is up no toast is drawn over it: the toasts wait, their time held, and show when it closes.
var covers: Array = []
## 1.3.2 (toasts_wait_dream): set by main from a night's end to the opening of the help dream that is due:
## what is toasted then waits with the rest, and shows when the dream is closed.
var waiting := false
var _held_at := -1   # ticks when the toasts were last held (-1: not held)


func covered() -> bool:
	if waiting:
		return true
	for c in covers:
		if is_instance_valid(c) and c.visible:
			return true
	return false


## 0.98 (song_credit; the designer: "song title, artist, and licence shown top-left while a song
## plays"): as a track starts, small words under the top bar's left end say what it is
## ("“Peaceful Place”" / "Alexandr Zhelanov · CC-BY 3.0", from Sound.TRACKS), for SONG_SHOW_S,
## then fade over SONG_FADE_S. Not over a sheet. Ties and cost: Sound's own track (a string
## compared once a frame); one label, never redrawn but when a track starts.
const SONG_SHOW_S := 8.0
const SONG_FADE_S := 2.0
var song: Label            # (the checks read it)
var _song_track := ""
var _song_at := -1000.0    # seconds (ticks) when the shown track started

func _build_song() -> void:
	song = UI.label("", 11, Palette.ON_MAP)   # (words over the map: light, outlined, as names are)
	song.add_theme_color_override("font_outline_color", Palette.OUTLINE)
	song.add_theme_constant_override("outline_size", 4)
	song.autowrap_mode = TextServer.AUTOWRAP_OFF
	song.mouse_filter = Control.MOUSE_FILTER_IGNORE
	song.visible = false
	song.set_meta("song_credit", true)
	add_child(song)


func _song_step() -> void:
	var tr := Sound.now_playing()
	var now := Time.get_ticks_msec() / 1000.0
	if tr != _song_track:
		_song_track = tr
		song.text = Sound.credit_words(tr)
		_song_at = now if song.text != "" else -1000.0
	var age := now - _song_at
	var on: bool = song.text != "" and age < SONG_SHOW_S + SONG_FADE_S and not covered()
	song.visible = on
	if on:
		song.modulate.a = 1.0 if age < SONG_SHOW_S else clampf(1.0 - (age - SONG_SHOW_S) / SONG_FADE_S, 0.0, 1.0)
		if top_panel != null:
			song.position = Vector2(top_panel.position.x + 6.0, top_panel.position.y + top_panel.size.y + 4.0)


func _process(_delta: float) -> void:
	_song_step()
	if _progress.visible and _progress.value < _progress_goal:
		_progress.value = minf(_progress_goal, _progress.value + maxf(0.002, (_progress_goal - _progress.value) * minf(1.0, _delta / PROGRESS_GLIDE)))
	_mind_sheet()
	var hold := covered()
	_toast_panel.visible = not hold
	if hold:
		var now_h := Time.get_ticks_msec()
		if _held_at >= 0:
			for t in _stack:   # (their time doesn't run under the game)
				t.until = int(t.until) + (now_h - _held_at)
		_held_at = now_h
		return
	_held_at = -1
	if not _stack.is_empty():   # 0.68: each toast of the stack goes at its own time
		var now := Time.get_ticks_msec()
		var gone := false
		for i in range(_stack.size() - 1, -1, -1):
			if now > int(_stack[i].until):
				_stack.remove_at(i)
				gone = true
		if gone:
			_show_stack()
	elif _toast.text != "":
		_toast.text = ""
		_toast_panel.modulate.a = 0.0
	_place_toast()


## 0.50.3: the sheet the toast keeps clear of (set by main), and its slot in the bottom block.
var sheet: Control = null
var _toast_slot: Control
const TOAST_GAP := 6.0

## Where the toast goes this frame: in its slot, sheet or no sheet. 0.94 (the designer: "If I get a
## notification and then open a sheet, the notification gets pushed to the top of the sheet and
## usually obscures Here, Craft, Build, Cast which is annoying. Just leave the notification where it
## is"): with a sheet open it stays in its slot, drawn over the sheet (TOAST_Z); it was lifted to
## just above the sheet's top edge (0.50.3), over the sheet's tabs on a tall one. `sheet` is kept
## for main's wiring.
## 0.98 (the designer: "if a toast notification is showing and I open a sheet, move it right to the
## bottom of the screen... Not RIGHT to the bottom of the screen, don't obscure where we put the close
## button for sheets"): with a sheet open, the toast sits just above the sheet's Close bar, never over it.
## 1.5 (toast_stays): under a card that came up by itself (Sheet.centre_card: a lesson offer, a request)
## it stays where it was (the card's Close is up the screen, and the toast went up with it), even as the
## status line beneath it grows a line for the same offer (`_held_foot`: where its foot was).
var _held_foot := 0.0
var _toast_foot := 0.0   # its foot as last placed with no sheet up

func toast_rect() -> Rect2:
	var r: Rect2 = _toast_slot.get_global_rect()
	var h: float = _toast_panel.get_combined_minimum_size().y
	if _held_foot > 0.0 and _sheet_up() and sheet.centred:
		return Rect2(Vector2(r.position.x, _held_foot - h), Vector2(r.size.x, h))
	if _sheet_up() and (not sheet.centred or sheet._panel.get_global_rect().end.y > r.end.y - h):   # (the answer to a tap on a card down to its slot: over Close, as on any sheet)
		var cb = sheet.get("close_button")
		if cb is Control and cb.is_visible_in_tree():
			var bottom: float = (cb as Control).get_global_rect().position.y - TOAST_GAP
			return Rect2(Vector2(r.position.x, bottom - h), Vector2(r.size.x, h))
	return Rect2(Vector2(r.position.x, r.end.y - h), Vector2(r.size.x, h))


## 0.94 (the designer: "if I tap the notification make it disappear immediately"): a press on the
## toasts puts them all away at once (the newest and the one stacked over it: one panel, one tap),
## and the tap is the toasts' own: it never reaches the sheet, the map or the pad beneath. Read in
## `_input`, ahead of every control (the sheet is a later child than the HUD, and a control's
## z_index doesn't decide who is tapped, only who is drawn over). The touch's own mouse press and
## the releases that follow it, on the same spot within EAT_MS, are eaten too; a finger's lift
## (InputEventScreenTouch) is let through, for main's count of fingers down. Not while the toasts
## are hidden (a lesson's game) or under the open land map (the map's taps are its own).
const EAT_MS := 400
var _eat_until := -1
var _eat_rect := Rect2()

func _input(ev: InputEvent) -> void:
	if _toast_panel == null or not (ev is InputEventMouseButton or ev is InputEventScreenTouch):
		return
	var at: Vector2 = ev.position
	if Time.get_ticks_msec() < _eat_until and _eat_rect.has_point(at):
		if not (ev is InputEventScreenTouch and not ev.pressed):
			get_viewport().set_input_as_handled()
		return
	if not ev.pressed or _stack.is_empty() or not _toast_panel.visible or _toast_panel.modulate.a <= 0.0 or _toast_panel.z_index <= 0:
		return
	var r := toast_screen_rect()
	if not r.has_point(at):
		return
	_eat_rect = r
	_eat_until = Time.get_ticks_msec() + EAT_MS
	if _sheet_up():   # 1.3.2 (first_tap_counts): a tap meant for the row under it is lost to it
		print("TAP put a notification away over a sheet: \"%s\"" % String(_toast.text))
	var waits := _behind   # (what waits behind the sheet hasn't been read yet)
	_behind = []
	toast("")
	_behind = waits
	get_viewport().set_input_as_handled()


## 1.5 (toast_stays): the top of the toasts up in their slot, for a card to sit over; INF with none up.
func toast_top() -> float:
	if _stack.is_empty() or _toast_slot == null or not _toast_panel.is_visible_in_tree():
		return INF
	var foot: float = _toast_foot if _toast_foot > 0.0 else _toast_slot.get_global_rect().end.y
	return minf(foot, _toast_slot.get_global_rect().end.y) - _toast_panel.get_combined_minimum_size().y


## Where the toasts are on the screen, in the input's own coordinates (the viewport's).
func toast_screen_rect() -> Rect2:
	var xf: Transform2D = _toast_panel.get_global_transform_with_canvas()
	return Rect2(xf.origin, _toast_panel.size * xf.get_scale())


func _place_toast() -> void:
	if _toast_slot == null:
		return
	var h: float = _toast_panel.get_combined_minimum_size().y
	if absf(_toast_slot.custom_minimum_size.y - h) > 0.5:
		_toast_slot.custom_minimum_size.y = h   # (a two-line toast grows the block upward, as it did)
	var t := toast_rect()
	if _toast_panel.global_position != t.position:
		_toast_panel.global_position = t.position
	if _toast_panel.size != t.size:
		_toast_panel.size = t.size
	if not _sheet_up():
		_toast_foot = t.end.y if not _stack.is_empty() else 0.0   # 1.5 (toast_stays)


## 0.57: a fight's screen. 0.80 (the designer, 2026-12-06: no teammate panel, no target panel, no
## spell bar): the top bar is one row of icons, Menu, Zoom, Formation and Stance (`fight_row`); the
## d-pad, the Do row, Stance, Realm and Pack go; the status line is the fight log, the bell beside it;
## the map's own needs bar comes down under it (`stats_panel`), the screen's width, its last chip HP
## and STR; and the toggle under that, alone in its row, is Fight/Pause. A thumb on the pad as it goes
## is let go (its release would never come). True when the mode changed.
const FIGHT_BUTTON_H := 56.0   # Fight/Pause: the one big button of the fight's screen
const FIGHT_APART := 600       # game seconds since the log's last line after which a fight is a new one

func set_fight_mode(on: bool) -> bool:
	if on == _fight_mode:
		return false
	_fight_mode = on
	if on and pad.held:
		pad.release()   # (0.79: the pad's own letting go; hiding it below would also)
	for c in _fight_hides:
		c.visible = not on
	_fit_weather()   # (1.1: the statuses' own row, if they're on it, hides in a fight)
	if orders_row != null:
		orders_row.visible = _orders_on and not on   # 0.79
	fight_row.visible = on
	_needs_grid.reparent(stats_panel if on else _top_box, false)   # (one needs bar: the map's own)
	stats_panel.visible = on
	_status_stack.visible = not on
	_log_box.visible = on
	_fight_warn.visible = on and _fight_warn.text != ""
	if on:
		_warn.visible = false   # (the needs are in the stats bar under it)
		_progress.visible = false
		var now := int(game_time.call()) if game_time.is_valid() else 0
		if fight_lines.is_empty() or now - int(fight_lines[fight_lines.size() - 1].t) > FIGHT_APART or now < int(fight_lines[fight_lines.size() - 1].t):
			fight_no += 1   # a new fight: the log starts empty (its history keeps the last)
		_show_log()
	hold_button.custom_minimum_size.y = FIGHT_BUTTON_H if on else 0.0
	if on:
		hold_button.add_theme_font_size_override("font_size", UI.px(18))
	else:
		hold_button.remove_theme_font_size_override("font_size")
	return true


## 0.80: the fight's top row: Menu, Zoom, Formation and Stance, as icons, each a quarter of the row.
func _build_fight_row(top_box: VBoxContainer) -> void:
	fight_row = HBoxContainer.new()
	fight_row.name = "FightRow"
	fight_row.add_theme_constant_override("separation", 8)
	fight_row.visible = false
	top_box.add_child(fight_row)
	fight_menu_button = IconButton.new("menu", func(): menu_pressed.emit())
	fight_menu_button.tooltip_text = "Menu"
	fight_zoom_button = IconButton.new("zoom", func(): zoom_pressed.emit())
	fight_zoom_button.tooltip_text = "Zoom"
	formation_button = Button.new()
	formation_button.name = "FormationButton"
	formation_button.focus_mode = Control.FOCUS_NONE
	formation_button.custom_minimum_size = Vector2(IconButton.SIDE, IconButton.SIDE)
	formation_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	formation_button.tooltip_text = "Formation"
	formation_button.pressed.connect(func(): formation_pressed.emit())
	_form_pic = load("res://view/formation_pic.gd").new()
	_form_pic.custom_minimum_size = Vector2.ZERO
	_form_pic.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_form_pic.offset_left = -FORM_PIC * 0.5
	_form_pic.offset_right = FORM_PIC * 0.5
	_form_pic.offset_top = -FORM_PIC * 0.5
	_form_pic.offset_bottom = FORM_PIC * 0.5
	formation_button.add_child(_form_pic)
	fight_stance_button = IconButton.new("stance", func(): stance_pressed.emit(), Pictures.stat("stance"))   # 0.87: the pad's picture
	fight_stance_button.tooltip_text = "Stance"
	for b in [fight_menu_button, fight_zoom_button, formation_button, fight_stance_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fight_row.add_child(b)
	show_formation(null, "")

const FORM_PIC := 38.0


## 0.67: the formation you lead in, its picture on the fight row's button (`key` its id); 0.80: leading
## nobody ("") the button stays where it is, greyed, so the row's icons never move.
func show_formation(defs, key: String) -> void:
	if formation_button == null:
		return
	var on := key != "" and defs != null
	if formation_button.disabled == on:
		formation_button.disabled = not on
		_form_pic.modulate.a = 1.0 if on else 0.35
	if on:
		_form_pic.defs = defs
		_form_pic.set_key(key)
		formation_button.tooltip_text = String(defs.get_def("formations", key).get("label", key)) if defs.has("formations", key) else key


## 0.80 (the designer: "the fight log shows only what I do, what is done directly to me, allies slain
## (and by whom), enemies slain (and by whom)"): main sorts the lines (view/fight_log.gd); here they
## are shown, the newest two in the status line's place, and kept, as the bell's notifications are
## (in memory, not saved), for the log's history: {text, colour, t (game s), fight}.
const LOG_MOST := 200
var fight_lines := []
var fight_no := 0      # the fight the newest lines are of (a new one: set_fight_mode)
var _log_hint := ""    # before anything is said in a fight: the status line's words, faded


func log_fight(text: String, colour := Palette.TEXT) -> void:
	if text == "":
		return
	fight_lines.append({"text": text, "colour": colour, "t": int(game_time.call()) if game_time.is_valid() else 0, "fight": fight_no})
	while fight_lines.size() > LOG_MOST:
		fight_lines.remove_at(0)
	_show_log()


## 0.80: the fight's warning line (casting about to take you, or having taken you, to a dangerous stage;
## collapsed): "" hides it. Shown only on the fight's screen. `severity` indexes SEVERITY.
func show_fight_warn(text: String, severity := 2) -> void:
	if _fight_warn.text != text:
		_fight_warn.text = text
	var c: Color = SEVERITY[clampi(severity, 1, SEVERITY.size() - 1)]
	if not _fight_warn.has_theme_color_override("font_color") or _fight_warn.get_theme_color("font_color") != c:
		_fight_warn.add_theme_color_override("font_color", c)
	var shown := _fight_mode and text != ""
	if _fight_warn.visible != shown:
		_fight_warn.visible = shown


## The fight's warning line as shown ("" when hidden), for the checks.
func fight_warn_shown() -> String:
	return _fight_warn.text if _fight_warn.visible else ""


## This fight's lines, oldest first.
func this_fight() -> Array:
	return fight_lines.filter(func(l): return int(l.fight) == fight_no)


## The words of the log as shown (for the checks): [older, newest].
func log_shown() -> Array:
	return [_log_old.text, _log_new.text]


func _show_log() -> void:
	if _log_new == null:
		return
	var n := fight_lines.size()
	var last = fight_lines[n - 1] if n > 0 and int(fight_lines[n - 1].fight) == fight_no else null
	var before = fight_lines[n - 2] if last != null and n > 1 and int(fight_lines[n - 2].fight) == fight_no else null
	_set_log(_log_new, String(last.text) if last != null else _log_hint, last.colour if last != null else Palette.MUTED)
	_set_log(_log_old, String(before.text) if before != null else "", Palette.MUTED)


func _set_log(l: Label, text: String, colour: Color) -> void:
	if l.text != text:
		l.text = text
	if not l.has_meta("c") or Color(l.get_meta("c")) != colour:   # (a theme change only when it changes)
		l.set_meta("c", colour)
		l.add_theme_color_override("font_color", colour)


func _log_label(colour: Color) -> Label:
	var l := UI.label("", 13, colour)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(1, 0)   # (its words never set the row's width)
	l.set_meta("c", colour)
	return l


func in_fight_mode() -> bool:
	return _fight_mode


## Shows the toggle's state without emitting (the controller stops time itself).
func set_running(on: bool) -> void:
	if hold_button.button_pressed != on:
		hold_button.set_pressed_no_signal(on)



## 0.31+ (playtest: "little arrows to show if needs are getting better or worse... same colour
## as the bar, double arrow if quickly"): -2..2, drawn as one or two small triangles.
class Trend extends Control:
	var dir := 0
	var col := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(14, 10)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_trend(d: int, c: Color) -> void:
		if d != dir or c != col:
			dir = d
			col = c
			queue_redraw()

	func _draw() -> void:
		if dir == 0:
			return
		var up := dir > 0
		var n := absi(dir)
		var mid := size.y * 0.5
		for k in n:
			var x := 2.0 + 6.0 * k
			var pts := PackedVector2Array([Vector2(x, mid + 3), Vector2(x + 5, mid + 3), Vector2(x + 2.5, mid - 2)]) if up \
					else PackedVector2Array([Vector2(x, mid - 2), Vector2(x + 5, mid - 2), Vector2(x + 2.5, mid + 3)])
			draw_colored_polygon(pts, col)


## 0.60 (playtest: a name on the map showed in the gap over the Do button): the screen's rows
## where the map is the map, [top, bottom] in px: under the top bar, over the first thing shown
## in the bottom block (the empty toast slot isn't one). The map shows through the gaps between
## the HUD's boxes; names stop at their edge (MapView.name_band).
func map_band() -> Vector2:
	var vh: float = get_viewport_rect().size.y
	var top: float = top_panel.get_global_rect().end.y if top_panel != null and top_panel.is_visible_in_tree() else 0.0
	var bottom: float = vh
	if _bottom != null and _bottom.is_visible_in_tree():
		for c in _bottom.get_children():
			if c != _toast_slot and c is Control and c.visible and c.size.y > 0.0:
				bottom = minf(bottom, c.get_global_rect().position.y)
	return Vector2(top, bottom)


## 0.72: a small square button with a picture drawn in code, as the d-pad's middle draws its map
## (playtest: "make it a small icon like the minimap is"): "zoom" a magnifier, "bell" a bell.
class IconButton extends Button:
	const Palette := preload("res://view/palette.gd")
	const SIDE := 44.0   # a touch target (design 3: 44 dp at least; 1.1: the top bar's two at SMALL, the designer's mockup B)
	var kind := ""
	var zoom_in := false   # 0.91: Zoom's sign: + when a tap would zoom in, - when it would zoom out

	const PICTURE := 30.0   # 0.87: a pixel picture in place of a drawn sign (the Stance knight)

	func _init(k: String, act: Callable, tex: Texture2D = null) -> void:
		kind = k
		custom_minimum_size = Vector2(SIDE, SIDE)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		focus_mode = Control.FOCUS_NONE
		if act.is_valid():
			pressed.connect(act)
		if tex != null:   # (centred, as the sign would be; meta "picture" its file, for the checks)
			var pic := TextureRect.new()
			pic.texture = tex
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pic.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
			pic.offset_left = -PICTURE * 0.5
			pic.offset_right = PICTURE * 0.5
			pic.offset_top = -PICTURE * 0.5
			pic.offset_bottom = PICTURE * 0.5
			add_child(pic)
			set_meta("picture", tex.resource_path.get_file())
			return
		var glyph := Glyph.new()
		glyph.kind = k
		add_child(glyph)

	## 1.1: drawn at `k` of its size, its sign with it (the top bar's zoom and menu: HUD.SMALL).
	func scaled(k: float) -> void:
		custom_minimum_size = Vector2(roundf(SIDE * k), roundf(SIDE * k))
		for c in get_children():
			if c is Glyph:
				c.scale_to = k

	class Glyph extends Control:
		const Palette := preload("res://view/palette.gd")
		var kind := ""
		var scale_to := 1.0   # 0.82: drawn smaller over a word (HUD.icon_word)
		var zoom_in := false   # 0.91: "zoom": a + in the lens, else a -
		var lit := false       # 0.91: "bell": something unread (filled orange), else an empty outline

		func _ready() -> void:
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			resized.connect(queue_redraw)

		func _draw() -> void:
			var c := size / 2.0
			var ink := Palette.TEXT
			if scale_to != 1.0:
				draw_set_transform(c * (1.0 - scale_to), 0.0, Vector2(scale_to, scale_to))
			match kind:
				"menu":   # 0.80: three bars (the fight's row of icons)
					for k in 3:
						draw_line(c + Vector2(-11, -8 + 8 * k), c + Vector2(11, -8 + 8 * k), ink, 3.0, true)
				"zoom":   # a magnifying glass, a + in its lens
					var lens := c + Vector2(-3, -3)
					draw_circle(lens, 9.0, Palette.PANEL)
					draw_arc(lens, 9.0, 0.0, TAU, 32, ink, 2.5, true)
					draw_line(lens + Vector2(6.5, 6.5), lens + Vector2(14, 14), ink, 4.0, true)
					draw_line(lens + Vector2(-4.5, 0), lens + Vector2(4.5, 0), ink, 2.0)
					if zoom_in:
						draw_line(lens + Vector2(0, -4.5), lens + Vector2(0, 4.5), ink, 2.0)
				"bell":   # a bell with its clapper
					var top := c + Vector2(0, -10)
					var pts := PackedVector2Array([top + Vector2(-3, 2), top + Vector2(3, 2), top + Vector2(7, 6), top + Vector2(8, 15),
							top + Vector2(11, 18), top + Vector2(-11, 18), top + Vector2(-8, 15), top + Vector2(-7, 6)])
					if lit:   # 0.91: orange while something is unread; empty once read
						draw_colored_polygon(pts, Palette.BELL)
					pts.append(pts[0])
					draw_polyline(pts, ink, 2.0, true)
					draw_circle(top + Vector2(0, 1), 2.2, ink)
					draw_circle(top + Vector2(0, 20.5), 2.6, ink)
