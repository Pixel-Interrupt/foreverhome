extends Control
## A sheet over the bottom of the screen: a title, then headings, notes and action
## buttons (each with an optional line of explanation under it). The controller fills it
## (the Do list, the pack and storage, the build list); tapping outside closes it.

signal closed

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const FoldStyle := preload("res://view/fold_style.gd")   # 0.82: every fold and heading in the game
const Sound := preload("res://view/sound.gd")
const Keyboard := preload("res://view/keyboard.gd")   # 0.64: a line typed in sits above the phone's keyboard
const Pictures := preload("res://view/pictures.gd")   # 0.91: a picture for a row given none (verb_icon)

var _title: Label
var _rows: VBoxContainer
var _detail: PanelContainer
var _detail_title: Label
var _detail_icon: TextureRect   # 0.43
var _detail_body: Label
var _detail_lines: VBoxContainer   # 1.5: the card's words a line at a time, when they have values (value_line)
var _detail_scroll: ScrollContainer   # 0.84: the card's words, scrolled inside it when taller than the room
var _detail_dragged := false          # (a drag that scrolled the card is not a tap to put it away)
var _panel: PanelContainer
var _pinned: VBoxContainer   # 0.62: above the list, not scrolled with it
var _pinning := false
const FOOT_LINE := 3.0
var _foot_line: ColorRect    # 1.3.2 (talk_pinned_line): over the pinned rows
var _foot: VBoxContainer     # 1.3 (talk_sheet_redo): under the list, over the tab bar, not scrolled with it
var _footing := false
var buttons_low := false   # 1.5 (pasture_marker; STYLE "Sheets"): what is read stays in the list and every button that can be pressed goes to the foot, whoever draws them (open() clears it)


var _insets := Vector2.ZERO
var _kb_lift := 0.0     # 0.64: how far the panel stands lifted over the keyboard now
var _kb_cut := 0.0      # ...and how much the list was cut to keep its top on the screen


func build(insets: Vector2) -> void:
	_insets = insets
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			_dim_tapped())
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.offset_left = 8
	_panel.offset_right = -8
	_panel.offset_bottom = -(8 + insets.y)
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_panel)
	_panel.resized.connect(_place_centred)   # 0.93: a centred card stays centred as it is laid out
	load("res://view/season_frame.gd").dress(_panel)  # 0.29: the border follows the season
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_title = UI.label("", 18, Palette.HEARTH)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_box = box
	# The card a long press shows (describe()): above the list, tapped away.
	_detail = PanelContainer.new()
	var dsb := UI.frame(Palette.PANEL_HI)
	dsb.set_content_margin_all(8)
	dsb.shadow_size = 0
	_detail.add_theme_stylebox_override("panel", dsb)
	var dbox := VBoxContainer.new()
	dbox.add_theme_constant_override("separation", 4)
	dbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.add_child(dbox)
	var dhead := HBoxContainer.new()   # 0.43: the thing's picture beside its name
	dhead.add_theme_constant_override("separation", 8)
	dhead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dbox.add_child(dhead)
	_detail_icon = TextureRect.new()
	_detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_detail_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_detail_icon.visible = false
	dhead.add_child(_detail_icon)
	_detail_title = UI.label("", 15, Palette.HEARTH)
	_detail_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dhead.add_child(_detail_title)
	_detail_body = UI.label("", 13, Palette.TEXT)
	_detail_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 0.84 (words; the designer: the Character sheet's "Where your nature comes from" card was taller
	# than the screen, its top out of reach): the words sit in a scroller of their own, as tall as
	# they need up to the room left on the screen (describe), and scroll inside the card past that
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.steady_scroll(_detail_scroll)
	_detail_scroll.scroll_deadzone = 12
	_detail_scroll.mouse_filter = Control.MOUSE_FILTER_PASS   # (a tap still reaches the card: put away)
	_detail_scroll.scroll_started.connect(func(): _detail_dragged = true)
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL   # 0.87: the words take the card's room (the card is the sheet)
	var dwords := VBoxContainer.new()   # 1.5 (need_card_lines): the words, or their lines with a value at the left
	dwords.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dwords.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dwords.add_child(_detail_body)
	_detail_lines = VBoxContainer.new()
	_detail_lines.add_theme_constant_override("separation", 8)
	_detail_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dwords.add_child(_detail_lines)
	_detail_scroll.add_child(dwords)
	dbox.add_child(_detail_scroll)
	# 0.87 (playtest: "Make Tap to close bigger or a different colour or both"): the way out is an
	# ember bar at the card's foot, button-sized, its words big and in the parchment's colour (the
	# whole card still puts it away: the bar is where the thumb looks)
	_detail_close = PanelContainer.new()
	var csb := UI.frame(Palette.HEARTH)
	csb.shadow_size = 0
	csb.set_content_margin_all(6)
	_detail_close.add_theme_stylebox_override("panel", csb)
	_detail_close.custom_minimum_size = Vector2(0, CARD_CLOSE_H)
	_detail_close.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cwords := UI.label("Tap to close", 18, Palette.PANEL)
	cwords.add_theme_font_override("font", UI.font(700))
	cwords.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cwords.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cwords.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_close.add_child(cwords)
	dbox.add_child(_detail_close)
	_page = VBoxContainer.new()   # 1.5 (item_screen): or a thing's page, in place of all of that (`page`)
	_page.add_theme_constant_override("separation", 10)
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.visible = false
	dbox.add_child(_page)
	_detail.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				_detail_dragged = false
			elif _detail_dragged:   # (0.84: the end of a scroll through its words)
				_detail_dragged = false
			else:
				put_away())
	_detail.visible = false
	_detail.visibility_changed.connect(_card_shown)
	box.add_child(_detail)
	_pinned = VBoxContainer.new()   # 0.62: rows that stay put above the list (pin())
	_pinned.add_theme_constant_override("separation", 6)
	_pinned.visible = false
	box.add_child(_pinned)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.steady_scroll(scroll)
	scroll.scroll_deadzone = 12  # a drag anywhere on the list scrolls it, even starting on a button
	scroll.custom_minimum_size = Vector2(0, 120)
	box.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)
	_scroll = scroll
	# 1.3 (talk_sheet_redo): rows that stay put under the list, over the tabs (foot())
	# 1.3.2 (talk_pinned_line; the designer: "We need a small section break at the top of the pinned section...
	# to make it obvious that's pinned and the rest scrolls"): a line over them, on every sheet that has any
	_foot_line = ColorRect.new()
	_foot_line.color = Palette.BUTTON_BORDER
	_foot_line.custom_minimum_size = Vector2(0, FOOT_LINE)
	_foot_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foot_line.visible = false
	box.add_child(_foot_line)
	_foot = VBoxContainer.new()
	_foot.add_theme_constant_override("separation", 6)
	_foot.visible = false
	box.add_child(_foot)
	# 1.3 (do_tab_icons): a tabbed sheet's tabs, at its foot over Close (tab_bar())
	_tabbar = PanelContainer.new()
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Palette.PANEL.darkened(TAB_BAND_DARKEN)   # a slightly darker band...
	tsb.border_color = Palette.BUTTON_BORDER.lerp(Palette.PANEL, 0.45)   # ...under a divider
	tsb.border_width_top = 2
	tsb.content_margin_top = 6
	tsb.content_margin_bottom = 4
	tsb.expand_margin_left = 6
	tsb.expand_margin_right = 6
	tsb.anti_aliasing = false
	_tabbar.add_theme_stylebox_override("panel", tsb)
	_tabbar.set_meta("tab_bar", true)
	_tabbar.visible = false
	box.add_child(_tabbar)
	_tabs_box = HBoxContainer.new()
	_tabs_box.add_theme_constant_override("separation", 6)
	_tabbar.add_child(_tabs_box)
	# 0.28 (playtest: "make popup sheets taller, but shift buttons to the bottom of the sheet"):
	# Close is under the list, the width of the sheet, where the thumb is.
	close_button = UI.button("Close", dismiss)
	close_button.custom_minimum_size = Vector2(0, 48)
	box.add_child(close_button)
	# A list of buttons must scroll under the thumb wherever it lands (0.16, playtest: it only
	# scrolled when the drag began on words). A Button swallows the touch by default, so the
	# drag never reached the scroller: every button in the list passes the touch on, and
	# while the list is being dragged their presses are ignored.
	_rows.child_entered_tree.connect(func(_c): _touchable.call_deferred())
	scroll.scroll_started.connect(func(): _block_presses(true))
	scroll.scroll_ended.connect(func(): _block_presses.call_deferred(false))
	# 0.64 (playtest: "Keyboard obscures name when typing cat name"): a line in the sheet taking the
	# focus starts the watch on the keyboard (_process, _keyboard_step).
	if is_inside_tree():
		_watch_focus()
	else:
		tree_entered.connect(_watch_focus, CONNECT_ONE_SHOT)
	hide()


func _watch_focus() -> void:
	get_viewport().gui_focus_changed.connect(func(c: Control):
		if c != null and (c is LineEdit or c is TextEdit) and _panel.is_ancestor_of(c):
			set_process(true))


func _touchable() -> void:
	for b in _rows.find_children("*", "BaseButton", true, false):
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		if not b.has_meta("anchors"):   # 0.53: where a press was, so a redraw keeps it there
			b.set_meta("anchors", true)
			b.button_down.connect(_note_press.bind(b))
		if (_settling and not _guard_off) or _tap_guarded():
			b.set_block_signals(true)


## 0.53 (playtest: "when I'm doing repetitive taps like 'add firewood' the menu moves under my
## finger and I end up doing something else"): a sheet redrawn by a tap on it (the same sheet,
## within ANCHOR_MS) keeps its height, and is scrolled so the row tapped is where it was on the
## screen; presses wait the frame it takes to settle. A different sheet, or one opened afresh,
## is laid out as ever.
const ANCHOR_MS := 1500
const PAD_MOST := 72.0     # 0.55: more padding than this to hold a row in place, and the sheet is laid out afresh
var _anchor := {}          # {key, y, i, at}: the last press on a row
var _settling := false
var _held_h := -1.0        # the list's height to keep on a redraw, or -1

## 0.62.1 (playtest: "Taps on a sheet in its first ~0.5-1 s after opening are ignored (Search the
## ruin needed a second tap)"): the presses that wait for a redraw to settle waited for the whole
## of it, fit()'s three to seven frames, and on the phone a redrawn sheet's frames are slow: half
## a second and more of taps that did nothing. They wait SETTLE_MS at most, by the clock.
const SETTLE_MS := 200
var _settle_until := 0
var _guard_off := false    # the wait is over: presses go through, though the sheet may still be settling
var _guard_hold := false   # 0.65: the rows will move before the anchor puts them back: presses wait for it, not the clock


func _process(_delta: float) -> void:
	var typing := _keyboard_step()
	if _settling:
		if not _guard_off and not _guard_hold and Time.get_ticks_msec() >= _settle_until:
			_guard_off = true
			_block_presses(false)
	elif not typing and _kb_lift == 0.0:
		set_process(false)


## 0.64: while a line in the sheet has the focus, the panel's foot stands on the keyboard's top
## (`Keyboard.height`, from the phone), its top kept under the top bar by cutting the list, and
## the line scrolled into view; the keyboard put away, it goes back. True while typing.
func _keyboard_step() -> bool:
	var f := Keyboard.typing_in(_panel)
	var lift := Keyboard.height(get_viewport()) if f != null else 0.0
	if absf(lift - _kb_lift) < 0.5:
		return f != null
	_kb_lift = lift
	_panel.offset_bottom = -(8.0 + maxf(_insets.y, lift))
	if lift > 0.0:
		_over_keyboard.call_deferred(f)
	elif _kb_cut > 0.0:
		_scroll.custom_minimum_size.y += _kb_cut
		_kb_cut = 0.0
	return f != null


func _over_keyboard(f: Control) -> void:
	await get_tree().process_frame
	_kb_cut += _on_screen()
	if is_instance_valid(f) and _scroll.is_ancestor_of(f):
		_scroll.ensure_control_visible(f)


## 1.3 (unequip_gap; the designer: "I unequipped an axe and it generated a bunch of whitespace where the
## equipped group used to be"): an x is a count's only beside a digit ("x3"). Every x went before, so
## "Fine iron axe · in hand" keyed as the tool row's "Fine iron ae", and Unequip in hand anchored on the
## tool's Unequip rows below: the list jumped by the gap and was padded to do it.
static func _anchor_key(text: String) -> String:
	var t := text.get_slice(" · ", 0).get_slice("\n", 0)
	var out := ""
	for i in t.length():
		var ch := t[i]
		if ch in "0123456789()/%+-×":
			continue
		if ch == "x" and ((i + 1 < t.length() and t[i + 1].is_valid_int()) or (i > 0 and t[i - 1].is_valid_int())):
			continue
		out += ch
	return out.strip_edges()


## 1.3.2 (first_tap_counts; the designer: "First tap of 'post my map' did nothing", "maybe a silent error?"):
## a short, still press on a row that can be pressed, and nothing came of it, says so in the log with what
## the sheet was doing, so the cause is read off the phone rather than guessed.
const LOST_STILL := 24.0
var lost_taps := 0
var _down := {}   # {row, at, pos, blocked, done, scroll}

func _input(ev: InputEvent) -> void:
	if not visible or not (ev is InputEventMouseButton) or ev.button_index != MOUSE_BUTTON_LEFT or _scroll == null:
		return
	if ev.pressed:
		_down = {}
		if not _scroll.get_global_rect().has_point(ev.position) or _detail.visible:
			return
		for b in _rows.find_children("*", "BaseButton", true, false):
			if b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion() and b.get_global_rect().has_point(ev.position):
				_down = {"row": weakref(b), "words": _row_key(b) + "|" + String(b.get("text") if b.get("text") != null else ""), "at": Time.get_ticks_msec(), "pos": ev.position, "blocked": b.is_blocking_signals(),
						"settling": _settling, "scroll": _scroll.scroll_vertical, "y": b.get_global_rect().position.y}
				b.pressed.connect(func(): _down = {}, CONNECT_ONE_SHOT)
		return
	if not _down.is_empty() and is_inside_tree():
		_lost_tap.call_deferred(_down, ev.position)


func _lost_tap(d: Dictionary, up: Vector2) -> void:
	if _down.is_empty() or _down.at != d.at:
		return   # (it was pressed: its row cleared `_down`)
	_down = {}
	var b = d.row.get_ref()
	var held: int = Time.get_ticks_msec() - int(d.at)
	if held >= UI.LONG_MS or up.distance_to(d.pos) > LOST_STILL:
		return   # (a hold, or a drag of the list)
	lost_taps += 1
	print("TAP lost on \"%s\": held %d ms, moved %.0f px, blocked %s, settling %s, list moved %d, row moved %.0f" % [d.words, held, up.distance_to(d.pos), d.blocked,
			d.settling, _scroll.scroll_vertical - int(d.scroll), (b.get_global_rect().position.y - float(d.y)) if b != null and is_instance_valid(b) and b.is_inside_tree() else -1.0])


func _note_press(b: BaseButton) -> void:
	var all := _rows.find_children("*", "BaseButton", true, false)
	var rows := {}   # 1.3 (unequip_gap): every row there was, so another one is never taken for this one
	for o in all:
		var k := _row_key(o)
		if k != "":
			rows[k] = true
	_anchor = {"key": _anchor_key(String(b.get("text") if b.get("text") != null else "")), "row": _row_key(b), "y": b.get_global_rect().position.y,
			"i": all.find(b), "at": Time.get_ticks_msec(), "rows": rows}


## 0.60 (playtest: two quick + taps on the Trade sheet's turnips gave a turnip and a thatch): a
## counter's − and + have no words of their own ("+" keys to nothing), so the redraw anchored the
## nearest "+" by its place in the list, and the table's pictures appearing above put the row
## before it there. A button on a row with words is keyed by the row's words too ("Turnip|+").
static func _row_key(b: BaseButton) -> String:
	var row = b.get_parent()
	if row is HBoxContainer:
		for c in row.get_children():
			if c is Label:
				# 1.3 (unequip_gap): and the words after its first " · " ("Fine iron axe · in hand" is not
				# "Fine iron axe · tool": an Unequip on one anchored on the other)
				var t := String(c.text).get_slice("\n", 0)
				var k := _anchor_key(t)
				if t.get_slice_count(" · ") > 1:
					k += " · " + _anchor_key(t.get_slice(" · ", 1))
				return k + "|" + String(b.get("text") if b.get("text") != null else "")
	return ""


## The row a redraw puts in the tapped one's place: the same row's button (a row with words); a button on
## no such row, the same words nearest the same place in the list; else nothing.
func _anchored_button():
	var all := _rows.find_children("*", "BaseButton", true, false)
	# 1.3 (unequip_gap): a row with words is held only by that same row: its words as they were, else
	# its first words ("Stone" for "Stone · none left") on a row that wasn't there as a row of its own
	# when it was tapped (so "Fine iron axe · in hand" is never held by "Fine iron axe · tool"); gone (an
	# Unequip empties its place), the list stays where it is. Another row's same button held in its
	# place invited a second tap there, and jumped the list to put it under the thumb.
	var had: Dictionary = _anchor.get("rows", {})
	var first := String(_anchor.get("row", "")).get_slice(" · ", 0).get_slice("|", 0)
	for by_row in (["row", "first"] if String(_anchor.get("row", "")) != "" else ["words"]):
		var best = null
		var best_d := 1 << 30
		for i in all.size():
			var b = all[i]
			if b.is_queued_for_deletion() or not b.is_visible_in_tree():
				continue
			if by_row == "row":
				if _row_key(b) != String(_anchor.row):
					continue
			elif by_row == "first":
				var k := _row_key(b)
				if k == "" or had.has(k) or k.get_slice(" · ", 0).get_slice("|", 0) != first or k.get_slice("|", 1) != String(_anchor.row).get_slice("|", 1):
					continue
			elif _anchor_key(String(b.get("text") if b.get("text") != null else "")) != String(_anchor.key):
				continue
			var d: int = absi(i - int(_anchor.i))
			if d < best_d:
				best = b
				best_d = d
		if best != null:
			return best
	return null


func _block_presses(on: bool) -> void:
	if not on and _tap_guarded():
		return   # 0.93: a card just come up: its buttons wait out the guard (`_guard_done`)
	for b in _rows.find_children("*", "BaseButton", true, false):
		b.set_block_signals(on)
		if on and b is BaseButton and b.toggle_mode == false:
			b.release_focus()
		elif not on:
			_refit_children(b)


## 1.3 (talk_chevrons_scroll; a newcomer's playtest, and the designer on their phone: tapping the About
## tab again, or giving a gift, left the rows' › arrows far down the page): a button's own drawn parts
## (a nav row's ›, a fold's arrow) follow its size through its `item_rect_changed`, which a blocked
## button doesn't send. A redraw blocks the new rows' presses while it settles, and the rows are laid
## out meanwhile, so their arrows kept the first, unsettled size (769 px tall on the About tab). Sent
## again once the presses are let through, they fit their button.
static func _refit_children(b: Node) -> void:
	if b is Control and b.get_child_count() > 0:
		b.item_rect_changed.emit()


var _scroll: ScrollContainer


## 0.69.1 (playtest, of the Arena: "Close on a sub-sheet goes to the main map instead of back to
## Arena Setup. Insanity"): the button under the list, and what it does. "Close" closes, as ever;
## a sheet that is a page of another sets `back_to` after open(): the button reads "Back" and
## returns there, and a tap outside the sheet does the same. A sheet that is the root of a place
## of its own (the Arena) names its way out the same way ("Leave arena"); a tap outside it does
## nothing then, so only the button leaves. open() puts it back to Close.
var close_button: Button
var _back := Callable()
var _back_on_dim := true


func back_to(words: String, act: Callable, on_dim := true) -> void:
	_back = act
	_back_on_dim = on_dim
	close_button.text = words


## The button under the list: back where `back_to` says, else Close.
func dismiss() -> void:
	if _back.is_valid():
		Sound.sfx("sheet_close", 0.0, 0.04)
		_back.call()
	else:
		close()


func _dim_tapped() -> void:
	if _detail.visible:   # 0.87: a card up: a tap outside puts the card away, as a tap on it does
		put_away()
		return
	if centred:
		return   # 0.93: a card that came up by itself is answered on it (or Close): the walking thumb beside it doesn't put it away
	if not _back.is_valid():
		close()
	elif _back_on_dim:
		dismiss()


signal opened   # (0.24: a building being placed is dropped when any sheet opens)

## 0.93 (the designer: "Faewen offers to teach you hunting" put Accept and Decline over the d-pad, and
## he hit them turning while walking): a card that comes up by itself (an offer, a petition) is
## centred on the screen with its foot above the pad (`pad_top`, set by main; never over it), its
## buttons ignore taps for `guard_ms` after it appears, and a tap beside it does nothing (still modal:
## answered on it, or Close). Set after open(); open() puts the sheet back at the foot. The same card
## redrawn (its title's name unchanged, while centred) keeps the guard it had: it isn't new to the thumb.
## `guard_ms` is a static so the older screen checks, which tap a card the frame it opens, can turn it
## off (ui_ui093_check holds the guard itself).
static var guard_ms := 400
var _card_redraw := false
const PAD_GAP := 8.0
var centred := false
var pad_top: Control = null
## 1.5 (toast_stays; the designer: "If I get a toast notification and then an ask like a lesson offer, the
## toast notification jumps up to the centre of the screen. Just leave it in its original position"):
## where the top of a toast already up is (INF: none; set by main): the card sits over it, and keeps
## to that when the toast goes, so nothing moves under the thumb.
var toast_top := Callable()
var _card_low := INF
var _guard_until := 0
var _guard_gen := 0


func centre_card() -> void:
	centred = true
	if not _card_redraw:
		_card_low = INF
	_mind_toast()
	min_frac = 0.0   # 0.98: a card is as tall as its words
	_panel.offset_bottom = _centred_foot(INF) - get_viewport_rect().size.y   # (laid out with all the room above the pad, then centred: `_centre_later`)
	if is_inside_tree():
		_centre_later()
	if _card_redraw or guard_ms <= 0:
		if _tap_guarded():   # (a redraw inside the guard: its new rows wait out the rest of it)
			for b in _rows.find_children("*", "BaseButton", true, false) + _pinned.find_children("*", "BaseButton", true, false):
				b.set_block_signals(true)
		return
	_guard_taps()


## 1.7 (trip_end_sheet_low): a question that comes up by itself and stands at the foot like any other sheet, as tall as it
## needs: its buttons wait out the same moment as a card's.
func asked_low() -> void:
	half()
	if guard_ms > 0:
		_guard_taps()


func _guard_taps() -> void:
	_guard_until = Time.get_ticks_msec() + guard_ms
	_guard_gen += 1
	var gen := _guard_gen
	close_button.set_block_signals(true)
	for b in _rows.find_children("*", "BaseButton", true, false) + _pinned.find_children("*", "BaseButton", true, false):
		b.set_block_signals(true)
	if is_inside_tree():
		get_tree().create_timer(guard_ms / 1000.0).timeout.connect(func(): _guard_done(gen))


func _mind_toast() -> void:
	if toast_top.is_valid():
		_card_low = minf(_card_low, float(toast_top.call()) - PAD_GAP)


func _tap_guarded() -> bool:
	return _guard_until > 0 and Time.get_ticks_msec() < _guard_until


func _guard_done(gen: int) -> void:
	if gen != _guard_gen:
		return   # (a later card's guard runs on)
	_guard_until = 0
	close_button.set_block_signals(false)
	if not (_settling and not _guard_off) and not _guard_hold:
		_block_presses(false)
	for b in _pinned.find_children("*", "BaseButton", true, false):
		b.set_block_signals(false)
		_refit_children(b)


## Where a centred card's foot goes: the middle of the screen, or higher if that would reach the pad or
## a toast that is up (1.5).
func _centred_foot(h: float) -> float:
	var vh: float = get_viewport_rect().size.y
	var lowest: float = vh - (8.0 + _insets.y)
	if pad_top != null and is_instance_valid(pad_top) and pad_top.is_visible_in_tree():
		lowest = minf(lowest, pad_top.get_global_rect().position.y - PAD_GAP)
	return minf(minf(lowest, _card_low), (vh + h) * 0.5)


func _centre_later() -> void:
	for k in 4:   # (fit's frames: the panel's height settles, then its foot goes to the middle)
		await get_tree().process_frame
		if centred:
			_mind_toast()   # (one said as the card opened is laid out by now)
		_place_centred()


func _place_centred() -> void:
	if not centred or _panel == null:
		return
	var vh: float = get_viewport_rect().size.y
	var want: float = _centred_foot(_panel.size.y) - vh
	if absf(_panel.offset_bottom - want) > 0.5:
		_panel.offset_bottom = want


func open(title: String) -> void:
	if not _filtered:
		_filter_text = ""   # (kept only from one filtered sheet to the next, while it stays up)
	_filtered = false
	_filter = null
	_sift_due = true
	# 0.98 (the designer, after the dog's and the Faith sheet came up short: "All full height"): every
	# sheet opens up to the top bar; a centred card (centre_card) and the quantity picker are sized to
	# what they say
	min_frac = 1.0
	_full_by_default = true
	fixed_frac = 0.0
	_half = NOT_HALF   # 1.5 (sheet_two_sizes)
	_spring = null
	_as_list = false
	var was_card := centred and visible and title.get_slice(" · ", 0) == _name
	_card_redraw = was_card
	if centred:
		centred = false
		_panel.offset_bottom = -(8.0 + maxf(_insets.y, _kb_lift))
	if not was_card:
		_guard_until = 0
		close_button.set_block_signals(false)
	_back = Callable()
	_back_on_dim = true
	close_button.text = "Close"
	opened.emit()
	if not visible:
		Sound.sfx("sheet_open", 0.0, 0.04)
	# 0.23 (playtest: "make sure it's auto-up-the-top"): a sheet opened afresh, or a different
	# sheet, starts at its top; the same one redrawn after a tap (taking things one by one
	# down the pack) stays where the thumb is. The title up to its " · " names the sheet.
	var name := title.get_slice(" · ", 0)
	_fresh = not visible or name != _name or _tab_tapped   # 1.3.1: another tab starts at its top, not where the last was scrolled to
	_tab_tapped = false
	_name = name
	_fold = null
	_pairs = null
	_detail.visible = false
	next_info = Callable()
	next_balance = []
	next_thumb = {}
	next_extra = {}
	next_chips = []
	terse = false
	next_icon = null
	next_gist = ""
	for p in _held_back:   # (rows a sheet left unflushed: never shown)
		if is_instance_valid(p[0]) and p[0].get_parent() == null:
			p[0].free()
	_held_back.clear()
	for r in _cant_rows:
		if is_instance_valid(r) and r.get_parent() == null:
			r.free()
	_cant_rows.clear()
	keep_greyed = false
	_title.text = title
	_kb_cut = 0.0   # (0.64: a new sheet's list is its own height)
	var anchored := not _fresh and not _anchor.is_empty() and Time.get_ticks_msec() - int(_anchor.at) < ANCHOR_MS
	_held_h = _scroll.custom_minimum_size.y if anchored else -1.0
	if not anchored:
		_anchor = {}
	_settling = anchored
	_guard_off = false
	_guard_hold = false
	if anchored:   # (a sheet redrawn without fit() mustn't be left unpressable)
		_settle_until = Time.get_ticks_msec() + SETTLE_MS
		set_process(true)
		get_tree().create_timer(0.3).timeout.connect(func():
			if not _guard_hold:
				_settle_done())
	_pad_keep = 0.0
	for c in _rows.get_children():
		if anchored and c.has_meta("pad_bottom"):
			_pad_keep += float(c.custom_minimum_size.y)
		c.queue_free()
	for c in _pinned.get_children():   # (hidden at once: a pinned Offer may be what was pressed)
		c.visible = false
		c.queue_free()
	_pinned.visible = false
	for c in _foot.get_children():   # 1.3 (talk_sheet_redo): hidden at once, as the pinned rows are
		c.visible = false
		c.queue_free()
	_foot.visible = false
	_foot_line.visible = false
	_footing = false
	buttons_low = false
	_grid_from = -1
	_rows.alignment = BoxContainer.ALIGNMENT_BEGIN
	_rows.size_flags_vertical = Control.SIZE_FILL
	cant_words = "Can't do now"
	for c in _tabs_box.get_children():   # 1.3: a sheet's tabs are its own (the tapped tab may be what was pressed)
		_tabs_box.remove_child(c)
		c.queue_free()
	_tabbar.visible = false
	_pinning = false
	show()
	if _fresh:
		_scroll.scroll_vertical = 0
		UI.loosen_scroll(_scroll)


var _fresh := true
var _tab_tapped := false   # 1.3.1: a tab other than the one showing was just tapped (tab_bar); open() reads it
var _name := ""
var _fold: VBoxContainer = null          # the fold rows are going into, or null
static var _open_folds := {}             # "sheet|fold" -> true: folds the player has opened stay open


## 0.66.1 (playtest: "if there isn't anything, don't show the Here menu at all"): how many rows
## `draw` would put on the sheet, drawn into a list of its own and thrown away: the sheet as it
## stands (its rows, a fold being filled, rows held back, what the next row is to carry) is
## left exactly as it was.
func probe(draw: Callable) -> int:
	var keep := [_rows, _pinned, _fold, _pinning, _held_back, terse, next_icon, next_gist, next_gist_colour,
			next_info, next_thumb, next_extra, next_balance, next_nav, _pairs, _cant_rows]
	var list := VBoxContainer.new()
	var pins := VBoxContainer.new()
	_rows = list
	_pinned = pins
	_fold = null
	_pairs = null
	_pinning = false
	_held_back = []
	_cant_rows = []
	terse = true
	draw.call()
	_flush_held()
	var n := list.get_child_count() + pins.get_child_count() + _cant_rows.size()   # (0.91: greyed rows wait for the foot's fold: they count)
	for r in _cant_rows:
		if is_instance_valid(r) and r.get_parent() == null:
			r.free()
	_rows = keep[0]
	_pinned = keep[1]
	_fold = keep[2]
	_pinning = keep[3]
	_held_back = keep[4]
	terse = keep[5]
	next_icon = keep[6]
	next_gist = keep[7]
	next_gist_colour = keep[8]
	next_info = keep[9]
	next_thumb = keep[10]
	next_extra = keep[11]
	next_balance = keep[12]
	next_nav = keep[13]
	_pairs = keep[14]
	_cant_rows = keep[15]
	list.free()
	pins.free()
	return n


## 1.3 (talk_nothing_needed): how many rows (a fold counts its own) are in the container the next row
## goes into: called before and after a group of rows, whether any were made.
func rows_made() -> int:
	return _into().get_child_count()


## Where the next row goes: the fold being filled, else the pinned rows while pinning, else the sheet.
func _into() -> Container:
	if _pairs != null:
		return _pairs
	if _fold != null:
		return _fold
	if _footing:
		return _foot
	return _pinned if _pinning else _rows


## 1.3 (talk_sheet_redo; the designer's layout A: Chat "right above the tabs on every tab, in the same
## place"): between foot(true) and foot(false) rows go under the list, over the tab bar, and stay there
## while the list scrolls and while switching tabs. open() empties it.
func foot(on: bool) -> void:
	_flush_held()
	_footing = on
	if on:
		_foot.visible = true
		_foot_line.visible = true


## 1.5: the rows under the list drawn again by `draw`, the list left as it is (repin's way).
func refoot(draw: Callable) -> void:
	_flush_held()
	for c in _foot.get_children():
		c.visible = false
		_foot.remove_child(c)
		c.queue_free()
	foot(true)
	draw.call()
	foot(false)


## The rows under the list (for the checks).
func foot_rect() -> Rect2:
	return _foot.get_global_rect() if _foot.visible else Rect2()


## 1.3 (talk_sheet_redo; the designer: "the bottom of the screen (where the hand is) is always full"): the
## list's rows sit at its foot, against what is under it; a list shorter than its held height leaves its
## spare room at the top, under the pinned rows. Call after open(); open() puts the rows back at the top.
func pack_down() -> void:
	_rows.alignment = BoxContainer.ALIGNMENT_END
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL   # (as tall as the list's room: the rows packed at its foot)


## 1.3 (talk_sheet_redo): the words of the sheet's own red fold of greyed rows ("Can't ask now"), always the
## last thing in the list (1.3.1; the designer: "should be the last thing on every sheet, not the first").
## open() puts them back.
var cant_words := "Can't do now"


## 1.3 (talk_sheet_redo; the designer: the asks "as a two-column grid of half-width buttons, info inside
## each button"): rows drawn between begin_grid() and end_grid(), by any helper, are sorted when it ends.
## Every button that can be tapped goes into a two-column grid of half-width buttons, in the order drawn;
## everything else (notes, headings, folds, a control of the caller's own) stays above the grid in the
## order drawn. A row that can't be done waits for the red fold, as everywhere. Inside the grid a row's
## words are one short line in the button (the whole in the card a hold shows).
var _grid_from := -1

func begin_grid() -> void:
	_flush_held()
	_fold = null
	_pairs = null
	_grid_from = _rows.get_child_count()


func end_grid() -> void:
	_flush_held()
	_fold = null
	_pairs = null
	if _grid_from < 0:
		return
	var drawn: Array = _rows.get_children().slice(_grid_from).filter(func(c): return not c.is_queued_for_deletion())
	_grid_from = -1
	var cells := []
	for c in drawn:
		if c is Button and not c.has_meta("fold"):
			cells.append(c)
	if cells.is_empty():
		return
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.set_meta("pairs", true)
	g.set_meta("grid", true)
	for c in cells:
		_rows.remove_child(c)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(c)
	_rows.add_child(g)


func _in_grid() -> bool:
	return _grid_from >= 0 and _fold == null and not _footing and not _pinning


## 0.62 (playtest: "When trading, pin the 'offer X, ask Y, Z would be pleased/wants more' to the
## top of the sheet so when I scroll down I can still see it"): between pin(true) and pin(false)
## rows go above the list, under the title, and stay there while the list scrolls. The panel
## grows upward from its foot, so a pinned row changing height moves nothing in the list.
func pin(on: bool) -> void:
	_flush_held()
	_pinning = on
	if on:
		_pinned.visible = true


# --- the filter (1.5) --------------------------------------------------------------------------------

## 1.5 (sheet_filter; the designer: "pin a filter to the top of the craft and build sheets (may as well do cast
## and here as well just to be consistent)... filter the sheets down to matching words"): a line to type in,
## pinned over the list. What is typed hides every row that doesn't say it, opens the folds that hold a row
## that does, and hides headings with nothing under them; cleared, the list is as it was. The word stays
## from tab to tab and goes when the sheet closes. Works on whatever the sheet has drawn (`_sift`), so no
## sheet lists its rows twice; a row may add words to be found by (compact's `find`).
## Call after open(). Rows match on all the words typed, any part of a word.
var _filter: LineEdit = null
var _filter_text := ""
var _filtered := false
var _sift_due := false

func filter_box() -> void:
	_filtered = true
	_filter = LineEdit.new()
	_filter.placeholder_text = "Filter"
	_filter.clear_button_enabled = true
	_filter.max_length = 40
	_filter.custom_minimum_size = Vector2(0, 44)
	_filter.add_theme_font_size_override("font_size", UI.px(15))
	var field := UI.frame(Palette.PANEL)
	field.set_content_margin_all(8)
	field.shadow_size = 0
	for state in ["normal", "focus", "read_only"]:
		_filter.add_theme_stylebox_override(state, field)
	_filter.add_theme_color_override("font_color", Palette.TEXT)
	_filter.add_theme_color_override("font_placeholder_color", Palette.MUTED)
	_filter.add_theme_color_override("caret_color", Palette.HEARTH)
	_filter.add_theme_color_override("clear_button_color", Palette.MUTED)
	_filter.set_meta("filter", true)
	_filter.text = _filter_text
	var f := _filter
	f.focus_entered.connect(func(): _focus_fill.call_deferred())   # (drawn while the keyboard rises, not at the first letter)
	f.text_changed.connect(func(t):
		_filter_text = String(t)
		_sift())
	f.text_submitted.connect(func(_t):
		f.release_focus()
		DisplayServer.virtual_keyboard_hide())
	pin(true)
	_pinned.add_child(_filter)
	pin(false)


## Every closed fold's rows, drawn.
## 1.5 (filter_tabs_quick; the designer: "Swapping between here/craft/cast/build with a filter on takes longer
## than usual"): with `words`, the folds draw only the rows that say them (`sifts_out`): opening a tab with a
## word in the filter drew hundreds of rows to hide all but a few. Such a fold is marked `part` and is emptied
## (`_unpart`) for the next word; while the filter is being typed in, every row is drawn once and sifted.
var _skipping := PackedStringArray()

func _fill_closed(words := PackedStringArray()) -> void:
	for c in _rows.get_children():
		if c.has_meta("fill") and not c.is_queued_for_deletion():
			var fill: Callable = c.get_meta("fill")
			_skipping = words
			_fill_fold(c)
			_skipping = PackedStringArray()
			if not words.is_empty():
				c.set_meta("part", fill)


## Whether a row saying `said` needn't be drawn: a fold is being drawn for a filter it doesn't match.
func sifts_out(said: String) -> bool:
	if _skipping.is_empty():
		return false
	var low := said.to_lower()
	for w in _skipping:
		if not low.contains(w):
			return true
	return false


## The folds drawn in part, as they were before they were drawn at all; how many.
func _unpart() -> int:
	var n := 0
	for c in _rows.get_children():
		if c.has_meta("part") and not c.is_queued_for_deletion():
			for r in c.get_children():
				c.remove_child(r)
				r.queue_free()
			c.set_meta("fill", c.get_meta("part"))
			c.remove_meta("part")
			n += 1
	return n


func _focus_fill() -> void:
	if _rows.get_children().any(func(c): return c.has_meta("part")):
		_sift()
	else:
		_fill_closed()


func _sift() -> void:
	var words := _filter_text.to_lower().split(" ", false)
	for c in _rows.find_children("*", "Control", true, false):   # as it was
		if c.has_meta("sifted"):
			c.visible = c.get_meta("sifted")
			c.remove_meta("sifted")
		if c.has_meta("sift_text"):
			c.text = c.get_meta("sift_text")
			c.remove_meta("sift_text")
			FoldStyle.show_open(c, bool(c.get_meta("sift_open")))
		if c.has_meta("sift_note"):
			_rows.remove_child(c)
			c.queue_free()
	_unpart()
	if words.is_empty():
		return
	_fill_closed(PackedStringArray() if _filter != null and _filter.has_focus() else words)
	if _sift_list(_rows, words) == 0:
		var l := UI.label("Nothing here matches. Try another tab.", 14, Palette.MUTED)
		l.set_meta("sift_note", true)
		_rows.add_child(l)
	_scroll.scroll_vertical = 0


## Hides what doesn't match among `parent`'s rows; how many do.
func _sift_list(parent: Node, words: PackedStringArray) -> int:
	var found := 0
	var head: Control = null
	var under := 0
	for c in parent.get_children():
		if not c is Control or c.is_queued_for_deletion() or (c.has_meta("fold") and not c.has_meta("body")):
			continue
		if c.has_meta("heading"):
			if head != null:
				_show_if(head, under > 0)
			head = c
			under = 0
			continue
		var n := 0
		if c.has_meta("fold_box") or c.has_meta("body"):   # a fold of the sheet's own, or one of FoldStyle's
			var h: Button = c.get_meta("header")
			var body: Node = c.get_meta("body") if c.has_meta("body") else c
			n = _sift_list(body, words)
			_show_if(h, n > 0)
			_show_if(c, n > 0)
			if n > 0:
				if body != c:
					_show_if(body, true)
					_show_if(body.get_parent(), true)
				h.set_meta("sift_text", h.text)
				h.set_meta("sift_open", bool(h.get_meta("fold_open", false)))
				if h.text.contains(" ("):
					h.text = "%s (%d)" % [h.text.left(h.text.rfind(" (")), n]
				FoldStyle.show_open(h, true)
			if not c.has_meta("cant"):
				under += n
		elif c is GridContainer or c.has_meta("sift_chips"):   # (1.6: a line of chips, each found by its own words)
			n = _sift_list(c, words)
			_show_if(c, n > 0)
			under += n
		else:
			var said := _said(c).to_lower()
			n = 1 if Array(words).all(func(w): return said.contains(String(w))) else 0
			_show_if(c, n > 0)
			under += n
		found += n
	if head != null:
		_show_if(head, under > 0)
	return found


func _show_if(c: Control, on: bool) -> void:
	if not c.has_meta("sifted"):
		c.set_meta("sifted", c.visible)
	c.visible = on and (bool(c.get_meta("sifted")) or c.has_meta("fold_box") or c is MarginContainer or c is VBoxContainer)


## What a row says: a button its words (not how long it takes), anything else all in it.
func _said(c: Node) -> String:
	if c is Button:
		return (c.text.get_slice(" · ", 0) if c.has_meta("compact") else c.text) + " " + String(c.get_meta("find", ""))
	var out := PackedStringArray([c.text]) if c is Label else PackedStringArray()
	for k in c.get_children():
		out.append(_said(k))
	return " ".join(out)


## 1.5: the greyed rows waiting for the sheet's own red fold so far, and those since `from` put in one of
## their own (Craft's "Plans: Can't make yet").
func cant_waiting() -> int:
	_flush_held()
	return _cant_rows.size()


func cant_group(from: int, words: String, key: String) -> void:
	_flush_held()
	var rows := _cant_rows.slice(from)
	if rows.is_empty():
		return
	_cant_rows.resize(from)
	begin_fold("%s (%d)" % [words, rows.size()], key, false, true)
	for r in rows:
		_fold.add_child(r)
	end_fold()


## A heading with no row under it yet, taken away again (never the rows of a fold).
func drop_bare_heading() -> void:
	_flush_held()
	for i in range(_rows.get_child_count() - 1, -1, -1):
		var c := _rows.get_child(i)
		if c.is_queued_for_deletion() or c.has_meta("cant_part"):
			continue
		if c.has_meta("heading"):
			_rows.remove_child(c)
			c.queue_free()
		return


## A fold (0.23, playtest: "collapse them into a thing I can touch to expand"): the rows added
## until end_fold() sit under one button and are hidden until it's tapped. `text` should say
## what and how many ("Can't do yet (7)").
## 0.82 (the designer: "Collapsible groups must look different from ordinary buttons (a different
## colour and a sideways › arrow). Never grey text"): the header is FoldStyle's, as every fold in
## the game is: ember-edged peach, ink words, › closed and ⌄ open at its left (meta "fold", and
## "fold_open"). Its words are `text` alone (the "+" / "−" it once wore are the arrow now).
## 0.91 (the designer: "Collapsible groups coloured by type: red = things I can't do; blue = an
## ordinary group... what I can do on top, can't-do groups at the bottom"): `cant` true makes it a
## red fold of what can't be done, moved to the foot of the list when the sheet is fitted
## (`_cant_to_foot`), in the order such folds were begun.
func begin_fold(text: String, key: String, open_at_first := false, cant := false) -> void:
	_flush_held()
	_fold = null
	_pairs = null
	var id := "%s|%s" % [_name, key]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.visible = bool(_open_folds.get(id, open_at_first))   # 0.65: a fold may start open (the Pack's Carried)
	var b := FoldStyle.header_button(text, box.visible, cant)
	box.set_meta("fold_box", true)
	box.set_meta("header", b)
	if cant:
		box.set_meta("cant", true)
		box.set_meta("cant_part", true)
		b.set_meta("cant_part", true)
	b.pressed.connect(func():
		if box.has_meta("fill"):
			_fill_fold(box)
		box.visible = not box.visible
		_open_folds[id] = box.visible
		FoldStyle.show_open(b, box.visible)
		fit(_last_frac))
	_rows.add_child(b)
	_rows.add_child(box)
	_fold = box


## Whether this sheet's fold `key` stands open (1.7: the tutorial dream waits for the pack's Equipped).
func fold_open(key: String) -> bool:
	return visible and bool(_open_folds.get("%s|%s" % [_name, key], false))


## 1.3.2 (do_tabs_quick; the designer: "Swapping between Here, Craft, Cast and Build is slow"): a fold
## whose rows `fill` draws. Closed, they are drawn the first time it is opened: most of Craft's and Build's
## rows sit in closed folds nobody opens. The words on it (and the count in them) are the caller's, so they
## are the same either way, and so is `cant`: true for a red fold, one where nothing can be done.
## `fill` must only draw rows, from what was worked out when the sheet was.
## The checks read rows inside closed folds: run by a script of their own (`--script`), every fold is
## filled as it is made, unless a check sets `fill_closed` false to look at the game's own way.
## (Asked when first wanted, not as this script loads: a check's own script may load it before there is a tree.)
static var fill_closed = null

static func fills_closed() -> bool:
	if fill_closed == null:
		var loop := Engine.get_main_loop()
		fill_closed = loop != null and loop.get_script() != null
	return fill_closed


func later_fold(text: String, key: String, cant: bool, fill: Callable) -> void:
	begin_fold(text, key, false, cant)
	if _fold.visible or fills_closed():
		fill.call()
	else:
		_fold.set_meta("fill", fill)
	end_fold()


func _fill_fold(box: VBoxContainer) -> void:
	var fill: Callable = box.get_meta("fill")
	box.remove_meta("fill")
	_flush_held()
	var pinning := _pinning
	var footing := _footing
	_pinning = false
	_footing = false
	_pairs = null
	_fold = box
	fill.call()
	end_fold()
	_pinning = pinning
	_footing = footing
	_touchable()   # 1.5 (build_scroll): these rows join the fold, not the list, so a drag begun on one never scrolled


func end_fold() -> void:
	_flush_held()
	_fold = null
	_pairs = null


## 0.82 (the designer: "Halve the width of sheet and menu buttons that don't need to be full screen
## width (two to a row where it fits)"): between begin_pairs() and end_pairs() rows go two to a
## line, each half the sheet's width (a compact row's room is halved to match).
var _pairs: GridContainer = null

func begin_pairs() -> void:
	_flush_held()
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.set_meta("pairs", true)
	_into().add_child(g)
	_pairs = g


func end_pairs() -> void:
	_flush_held()
	_pairs = null


var _last_frac := 0.68


## Fits the list to its content, up to `max_frac` of the screen (reading screens such as
## the history ask for more than the Do list does).
var min_frac := 0.0:   # set by a tabbed sheet after open(); open() clears it
	set(v):
		min_frac = v
		_full_by_default = false
## 0.98: open() makes every sheet full height; one only so by that default isn't "held tall" (0.92.1's
## padding at the top on a redraw is for the sheets that ask for their height: tabs, the dog's, a
## person's): a big change above the tapped row lays it out afresh, no gap at the top (0.55)
var _full_by_default := false
var fixed_frac := 0.0   # 0.59: set by hold_height(): the list is this share of the screen, whatever it holds


## 0.59 (playtest: "opening Do sometimes lands... a tap meant for a tab hit a row", "Sew a hide
## cloak" started by accident): the Do sheet's height followed what each tab held (at least half
## the screen, growing to the top bar), and was set a frame after the sheet showed, at the height
## of whatever sheet was open last. A tabbed sheet calls this after open(): one height for every
## tab and every opening, set at once, so its tabs are always where the thumb expects them.
func hold_height(frac: float) -> void:
	min_frac = frac
	fixed_frac = frac
	if _held_h <= 0.0:
		_scroll.custom_minimum_size.y = _fixed_px()


## 1.5 (sheet_two_sizes; the designer: "Constantly resizing sheets puts things in different places all the
## time... Lots of whitespace looks silly"; docs/STYLE.md "Sheets"): a sheet has one of two sizes, and stands
## on the bottom of the screen in both, so its buttons and Close are always where the hand is. Full, up
## to the top bar, is every sheet's unless it says otherwise. Half the screen is for a quick choice (are
## you sure, how many, a name): call half() after open(). If what it says doesn't all fit when it opens it
## is a full one instead (`always`: it stays half, and what it says scrolls); either way the size it opened
## at is its size until it closes, however often it is drawn again.
const HALF := 0.5
enum {NOT_HALF, IF_IT_FITS, ALWAYS}
var _half := NOT_HALF
var _half_on := false

func half(always := false) -> void:
	_half = ALWAYS if always else IF_IT_FITS
	if _fresh:
		_half_on = true
	if _half_on and _held_h <= 0.0:
		_scroll.custom_minimum_size.y = _half_px()   # (from its first frame, not the last sheet's height)


func _half_px() -> float:
	return maxf(60.0, get_viewport_rect().size.y * HALF - maxf(0.0, _panel.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y))


## 1.5 (sheet_layout; the designer: "My hand is at the bottom of the screen, if the sheet only has a couple of
## buttons put them at the bottom"; "content for reading should start at the top, and if there's whitespace
## put it between"): a sheet with no more than FEW things to press has them at its foot, over Close, and
## what is read at its top, any spare room between the two. A longer list of rows, one in sections, one
## with folds to open, or one with a filter over it runs from the top as it did, and so does a sheet with
## more to say than fits. Done as the sheet is fitted, so no sheet has to ask.
const FEW := 6
const READ_UNDER := 2   # (more words than this under the buttons: it is they that are being read)
var _spring: Control = null
var _as_list := false

## Its rows are a list to read through, however few there are today (who lives here, the news): from the top.
## Set after open(). A sheet with any row() on it (a line of words with a small button at its end) is one.
func as_list() -> void:
	_as_list = true


func _buttons_low() -> void:
	if _spring != null and is_instance_valid(_spring):
		_rows.remove_child(_spring)
		_spring.queue_free()
		_rows.size_flags_vertical = Control.SIZE_FILL
	_spring = null
	if centred or _as_list or packed_down() or (_filter != null and is_instance_valid(_filter)):
		return
	var kids := _rows.get_children().filter(func(c): return c is Control and c.visible and not c.is_queued_for_deletion())
	var first := -1
	var many := 0
	var parts := 0
	var under := 0
	for i in kids.size():
		var c: Control = kids[i]
		if c.has_meta("cant_part"):
			continue
		if c.has_meta("fold") or c.has_meta("listed"):
			return
		if acts(c):
			if first < 0:
				first = i
			many += _presses(c)
		elif first >= 0:
			under += 1
			parts += 1 if c.has_meta("heading") else 0
	if first < 0 or many > FEW or parts > 0 or under > READ_UNDER:
		return
	if first > 0 and kids[first - 1].has_meta("heading"):   # (their heading goes down with them)
		first -= 1
	_spring = Control.new()
	_spring.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_spring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spring.set_meta("spring", true)
	_rows.add_child(_spring)
	_rows.move_child(_spring, kids[first].get_index())
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL


## Whether a row of the list is there to be pressed or typed in (not a picture, a figure, or words that
## open a card).
func acts(c: Node) -> bool:
	return _presses(c) > 0


func _presses(c: Node) -> int:
	if c.has_meta("stat") or c.has_meta("fold_box"):
		return 0
	if c is LineEdit:
		return 1
	if c is BaseButton:
		return 1 if c is Button and String(c.text) != "" or c.has_meta("inside") or c.get_child_count() > 0 else 0
	var k := 0
	for b in c.get_children():
		k += _presses(b)
	if c is GridContainer:
		return ceili(float(k) / c.columns)
	return mini(k, 1) if c is HBoxContainer else k   # (a line of them is one row)


## For the checks: whether this sheet's few buttons are held at its foot, and whether its rows all are.
func low_buttons() -> bool:
	return _spring != null and is_instance_valid(_spring)


func packed_down() -> bool:
	return _rows.alignment == BoxContainer.ALIGNMENT_END


## 1.3 (do_tab_icons; the designer: "Here/Craft/Cast/Build at the BOTTOM of the sheet... my hand is
## at the bottom of the screen", option A, "All tabbed sheets"): every tabbed sheet's tabs sit in one
## bar at the sheet's foot, directly over Close, on a slightly darker band under a divider. The bar is
## not part of the list: the panel grows up from its foot, so the bar has the same place on every tab
## of a sheet. Each tab is a picture beside its word, the one showing lit. Tabs keep fixed slots: one
## with nothing to show is greyed (`why` says why), and a tap on it says why (`said`, a toast) and
## changes nothing. Call after open(), once per drawing:
##   tab_bar([{id, word, icon (Texture2D), act (Callable), why ("" = usable)}, ...], current_id)
## Buttons: toggle, text = the word, meta "tab" (id), "tab_greyed" (the why, on a greyed one),
## "icon_of" (the picture).
signal said(text: String)
const TAB_ICON := 32   # (1.6: 30 before: a 16 px picture doubled by whole pixels)
const TAB_SIDE := 4.0
const TAB_BAND_DARKEN := 0.06
var _tabbar: PanelContainer
var _tabs_box: HBoxContainer

func tab_bar(tabs: Array, current: String) -> void:
	for c in _tabs_box.get_children():
		_tabs_box.remove_child(c)
		c.queue_free()
	for t in tabs:
		var id := String(t.get("id", ""))
		var why := String(t.get("why", ""))
		var act: Callable = t.get("act", Callable())
		var b := Button.new()
		b.text = String(t.get("word", id))
		b.custom_minimum_size = Vector2(0, 48)
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.clip_text = true   # 1.2.2 (pack_tabs_fit): a tab's words never widen the sheet
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("tab", id)
		_tabs_box.add_child(b)
		var tex = t.get("icon", null)
		if tex is Texture2D:
			b.set_meta("icon_of", tex)
			b.icon = _snug(tex)
			b.expand_icon = false
			b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			b.add_theme_constant_override("icon_max_width", TAB_ICON)
			b.add_theme_constant_override("h_separation", 3)
		b.set_pressed_no_signal(id == current and why == "")
		var states := ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]
		var looks := {}
		for st in states:   # (narrow side margins: a picture and a word in a quarter of the sheet)
			var sb: StyleBox = b.get_theme_stylebox("disabled" if why != "" else ("pressed" if st == "hover_pressed" else st)).duplicate()
			sb.content_margin_left = UI.ICON_IN if tex is Texture2D else TAB_SIDE   # (_fit_tab_words brings it in where the words want the room)
			sb.content_margin_right = TAB_SIDE
			looks[st] = sb
		for st in states:
			b.add_theme_stylebox_override(st, looks[st])
		if why != "":
			b.set_meta("tab_greyed", why)
			for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(st, b.get_theme_color("font_disabled_color"))
			for st in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
				b.add_theme_color_override(st, Color(1, 1, 1, 0.4))
			b.pressed.connect(func():
				b.set_pressed_no_signal(false)
				said.emit(why))
		else:
			b.pressed.connect(func():
				_anchor = {}   # (a tab is no row of the list: the sheet it opens is laid out as a sheet)
				_tab_tapped = id != current
				if act.is_valid():
					act.call()
				_tab_tapped = false)
	_tabbar.visible = not tabs.is_empty()
	if fixed_frac > 0.0 and _held_h <= 0.0:
		_scroll.custom_minimum_size.y = _fixed_px()   # (the held height with the bar in)
	if not _tabs_box.resized.is_connected(_fit_tab_words):
		_tabs_box.resized.connect(_fit_tab_words)
	_fit_tab_words.call_deferred()


## 1.3 (talk_sheet_redo: "Kindness" and "Family" were cut to "Kindn" and "Famil" four to a bar): every tab's
## word whole, the bar's words one size. 1.6 (icons_in): the pictures stand as far in as the main menu's
## (UI.ICON_IN), and to make room for the longest word they are first the menu's size (TAB_ICON_SMALL), then
## the words a point smaller at a time to TAB_FONT_FIRST, then the pictures less far in (TAB_INS), and last of
## all the words TAB_FONT_LEAST.
const TAB_FONT_FIRST := 14   # (pixels, of the 20 a button's words have)
const TAB_FONT_LEAST := 12
const TAB_ICON_SMALL := 22
const TAB_INS := [UI.ICON_IN, 12.0, 8.0, TAB_SIDE]

func _fit_tab_words() -> void:
	var tabs := tab_buttons()
	if tabs.is_empty():
		return
	var w: float = _tabs_box.size.x if _tabs_box.size.x > 40.0 else get_viewport_rect().size.x - 40.0
	var sep: float = float(_tabs_box.get_theme_constant("separation"))
	var each: float = (w - sep * (tabs.size() - 1)) / tabs.size()
	var b0: Button = tabs[0]
	var font: Font = b0.get_theme_font("font")
	for b in tabs:
		b.remove_theme_font_size_override("font_size")
	var base: int = b0.get_theme_font_size("font_size")
	var tries := []   # [words' size, picture's, how far in]
	for left in TAB_INS:
		tries.append([base, TAB_ICON, left])
		for fs in range(base, mini(base, TAB_FONT_FIRST) - 1, -1):
			tries.append([fs, TAB_ICON_SMALL, left])
	for fs in range(TAB_FONT_FIRST - 1, TAB_FONT_LEAST - 1, -1):
		tries.append([fs, TAB_ICON_SMALL, TAB_SIDE])
	var pick: Array = tries[-1]
	for t in tries:
		if tabs.all(func(b): return font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(t[0])).x <= each - TAB_SIDE - 2.0 - ((float(t[2]) + float(t[1]) + 3.0) if b.icon != null else TAB_SIDE)):
			pick = t
			break
	for b in tabs:
		if int(pick[0]) < base:
			b.add_theme_font_size_override("font_size", int(pick[0]))
		if b.icon != null:
			b.add_theme_constant_override("icon_max_width", int(pick[1]))
			b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if int(pick[1]) == TAB_ICON_SMALL else CanvasItem.TEXTURE_FILTER_NEAREST   # (as the menu draws its own at that size)
			for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
				b.get_theme_stylebox(st).content_margin_left = float(pick[2])


## The tab bar's buttons, in order (for the checks).
func tab_buttons() -> Array:
	return _tabs_box.get_children().filter(func(c): return not c.is_queued_for_deletion())


func tab_bar_rect() -> Rect2:
	return _tabbar.get_global_rect() if _tabbar.visible else Rect2()


func _fixed_px() -> float:
	var vh: float = get_viewport_rect().size.y
	var ceiling: float = vh * 0.68
	if top_bar != null and is_instance_valid(top_bar) and top_bar.is_visible_in_tree():
		# 0.92.1: what isn't the list, from what this sheet's own parts need now (title, tabs, pinned rows,
		# margins: the minimum sizes are worked out on asking), not the laid-out sizes, which are the last
		# sheet's until the next frame (a full-height Do opened after the Pack came up 56 px short)
		var chrome: float = maxf(0.0, _panel.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y)
		ceiling = maxf(ceiling, vh + _panel.offset_bottom - top_bar.get_global_rect().end.y - TOP_GAP - chrome)
	return clampf(vh * fixed_frac, 60.0, ceiling)

## 0.42.1 (playtest: "I'd rather them take up more real estate than scroll, but I want to be
## able to see the top menu"): every sheet may grow until its top meets the bottom of the
## HUD's top bar (`top_bar`, set by main); `max_frac` only matters with no top bar known.
var top_bar: Control = null
const TOP_GAP := 6.0

## 0.65 (phase 2): the padding a short list was given below its rows to keep a tapped row in place
## (fit's anchor), carried to the redraw that follows a tap there: without it the new rows can't be
## scrolled as far as the old, the list jumps back to its top for the two frames the anchor takes to
## put it back, and a second tap there in those frames lands on the row above (the Pack, once a pile
## underfoot brings its tabs and the list is too short to scroll on by their height).
var _pad_keep := 0.0

func fit(max_frac := 0.68) -> void:
	_flush_held()
	_cant_to_foot()
	if _sift_due:
		_sift_due = false
		if _filter != null and _filter_text != "":
			_sift()
	_last_frac = max_frac
	_buttons_low()
	if _pad_keep > 0.0 and _settling and _spring == null:
		var keep_pad := Control.new()
		keep_pad.custom_minimum_size = Vector2(0, _pad_keep)
		keep_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		keep_pad.set_meta("pad_bottom", true)
		_rows.add_child(keep_pad)
	_pad_keep = 0.0
	var top := _fresh
	_fresh = false   # 0.61: the opening's first fit puts it at the top; a later one (a card tapped away) keeps its place
	if fixed_frac > 0.0 and _held_h <= 0.0:
		_scroll.custom_minimum_size.y = _fixed_px()   # 0.92.1: the held height with this sheet's tabs and pinned rows in, from its first frame
	await get_tree().process_frame
	Rows.widen(_rows)
	var want := _rows.get_combined_minimum_size().y
	var vh: float = get_viewport_rect().size.y
	var floor_px: float = vh * min_frac   # 0.31+: tabs of one sheet keep one height
	var ceiling: float = vh * max_frac
	if top_bar != null and is_instance_valid(top_bar) and top_bar.is_visible_in_tree():
		var chrome: float = maxf(0.0, maxf(_panel.size.y - _scroll.size.y, _panel.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y))   # title, tabs, margins: what isn't the list (0.62: and the pinned rows, by what they need if not yet laid out)
		var room: float = vh + _panel.offset_bottom - top_bar.get_global_rect().end.y - TOP_GAP - chrome
		ceiling = maxf(ceiling, room)   # (0.62.1 tried "up to the top bar and no further": before layout the chrome is guessed from minimum sizes, over 2000 px for Trade, and the list fell to 60 px; _on_screen cuts what is over, and a settling redraw waits for that cut)
	var natural: float = clampf(maxf(want, floor_px), 60.0, ceiling) if fixed_frac <= 0.0 else _fixed_px()
	if _half != NOT_HALF and _half_on:   # 1.5 (sheet_two_sizes)
		if top and _half == IF_IT_FITS and want > _half_px() + 0.5:
			_half_on = false
		else:
			natural = minf(_half_px(), ceiling)
	if _held_h > 0.0:
		# 0.53: a tap's redraw keeps the sheet's height. 0.62: within the room the pinned rows leave; a
		# list made shorter from its top is scrolled on by as much in the same frame, so the rows
		# stay where they were on the screen
		var keep: float = minf(_held_h, ceiling)
		if keep < _scroll.size.y - 0.5:
			var want_s := _scroll.scroll_vertical + int(roundf(_scroll.size.y - keep))
			_scroll.scroll_vertical = want_s
			if _scroll.scroll_vertical < want_s:   # 0.65: a short list can't be scrolled on yet: the rows will move for a frame or two, so presses wait for the anchor, however long that takes
				_guard_hold = true
				_block_presses(true)
		_scroll.custom_minimum_size.y = keep
	else:
		# 0.99 (fights_fold_scroll; the designer: "When I expand a Fight group in the Fights sheet, it
		# scrolls down a bit so I have to scroll up to read the fight"): a sheet already up to the top
		# bar grows no further. It used to grow past the bar for a frame (the rows rising with it),
		# then `_on_screen` cut it back and scrolled on by as much, as if the rows had stayed: the
		# header tapped ended 77 px higher on the phone.
		var grow_to := natural
		if not top and fixed_frac <= 0.0 and _scroll.size.y > 0.0 and top_bar != null and is_instance_valid(top_bar) and top_bar.is_visible_in_tree():
			var room_above: float = _panel.get_global_rect().position.y - (top_bar.get_global_rect().end.y + TOP_GAP)
			grow_to = minf(natural, _scroll.size.y + maxf(0.0, room_above))
		_scroll.custom_minimum_size.y = grow_to
	if top:
		_scroll.scroll_vertical = 0
	if not _settling:
		await get_tree().process_frame
		_on_screen(top)
	if _settling:
		await get_tree().process_frame   # (laid out at the kept height)
		if _on_screen() > 0.0:
			await get_tree().process_frame   # 0.62.1: laid out again at the cut height (a short list can't be scrolled on by the cut: the rows moved down)
		var b = _anchored_button() if not _anchor.is_empty() else null
		if _spring != null and _rows.get_combined_minimum_size().y <= _scroll.size.y + 0.5:   # 1.5 (sheet_layout): held at the foot, its buttons are where they were with no scrolling or padding
			b = null
		if b != null:
			var moved: float = b.get_global_rect().position.y - float(_anchor.y)
			var to: float = _scroll.scroll_vertical + moved
			# 0.55 (playtest: "the menu sheet shunts down and I get a bunch of whitespace at the top"): a
			# redraw that changed the sheet more than a row's worth isn't a repeated tap: it is laid out
			# afresh, no padding, its own height.
			# 0.92.1: not a sheet held at its height (full-height tabs, a fixed share): laid out afresh it
			# is as tall as before, so the rows would only jump; it is padded at the top instead, as a
			# short sheet shrinking from its top keeps them (the pile's store, the Take row under the thumb)
			var held_tall: bool = fixed_frac > 0.0 or (floor_px >= want and not _full_by_default)
			if to < -PAD_MOST and not held_tall:   # (padding below is out of the way; above, it is a gap at the top)
				_scroll.custom_minimum_size.y = natural
				_settle_done()
				return
			if to < 0.0:   # rows above it went: the list can't scroll above its top, so it is padded there
				var pad := Control.new()
				pad.custom_minimum_size = Vector2(0, maxf(0.0, -to - float(_rows.get_theme_constant("separation"))))
				pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_rows.add_child(pad)
				_rows.move_child(pad, 0)
				to = 0.0
				await get_tree().process_frame
			elif to > 0.0:   # rows above it came: scroll them out of sight, padding below if the list is short
				var short: float = _scroll.size.y + to - _rows.get_combined_minimum_size().y
				if short > 0.0:
					var pad := Control.new()
					pad.custom_minimum_size = Vector2(0, short)
					pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
					pad.set_meta("pad_bottom", true)   # (0.65: carried to the next redraw, `_pad_keep`)
					_rows.add_child(pad)
					await get_tree().process_frame
			for k in 4:   # (the scroll's range catches up with the new rows a frame or so late)
				_scroll.scroll_vertical = int(roundf(to))
				await get_tree().process_frame
				if not is_instance_valid(b) or absf(b.get_global_rect().position.y - float(_anchor.y)) <= 1.0:
					break
				to = _scroll.scroll_vertical + (b.get_global_rect().position.y - float(_anchor.y))
			_anchor["y"] = b.get_global_rect().position.y if is_instance_valid(b) else _anchor.y
		_settle_done()


## 0.62: the panel's top kept on the screen and under the top bar: a list whose height was worked
## out before the rows over it were laid out (the Trade sheet's pinned rows) is made shorter by as
## much as the panel is over, scrolled on by as much so the rows stay where they are.
func _on_screen(at_top := false) -> float:
	var limit := 0.0
	if top_bar != null and is_instance_valid(top_bar) and top_bar.is_visible_in_tree():
		limit = top_bar.get_global_rect().end.y + TOP_GAP
	var over: float = limit - _panel.get_global_rect().position.y
	if over > 0.5 and _scroll.custom_minimum_size.y > 60.0:
		var cut: float = minf(over, _scroll.custom_minimum_size.y - 60.0)
		_scroll.custom_minimum_size.y -= cut
		# (0.66.1: a sheet just opened stays at its top: the rows only need keeping in place on a redraw;
		# the Storage tab, taller than the screen, opened scrolled 30 px down)
		var want_s := _scroll.scroll_vertical + (0 if at_top and not _settling else int(roundf(cut)))
		_scroll.scroll_vertical = want_s
		if _settling and _scroll.scroll_vertical < want_s:   # 0.65: as in fit: the rows will move until the anchor puts them back
			_guard_hold = true
			_block_presses(true)
		return cut
	return 0.0


func _settle_done() -> void:
	if not _settling and _held_h < 0.0:
		return
	_settling = false
	_held_h = -1.0
	_guard_hold = false
	_block_presses(false)


## 0.50.3: where the sheet's panel begins, from the top of the screen (the HUD keeps its toast above it).
func top_edge() -> float:
	return _panel.get_global_rect().position.y


func close() -> void:
	if visible:
		Sound.sfx("sheet_close", 0.0, 0.04)
		if _filter != null and is_instance_valid(_filter) and _filter.has_focus():
			_filter.release_focus()
			DisplayServer.virtual_keyboard_hide()
		_filter_text = ""
		hide()
		closed.emit()


## 0.82 (the designer: "Section headings... are normal text size with a thin line under them...
## Today they're tiny"): FoldStyle's heading, ink at the body's size, a hairline under it.
## (1.3.2: returns its label, for a count known only once the rows under it are drawn.)
func heading(text: String) -> Label:
	_flush_held()
	_pairs = null
	var h := FoldStyle.heading(text)
	h.custom_minimum_size.y = 26
	_into().add_child(h)
	return h.get_child(0)


## 1.3.2 (equip_buttons_low): a thing to read about: its picture, large, and the words beside it.
const READ_PICTURE := 56.0
func picture_words(icon: Texture2D, text: String) -> void:
	_flush_held()
	_pairs = null
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	if icon != null:
		var p := Rows.picture(icon, READ_PICTURE)
		p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		h.add_child(p)
	var l := UI.label(text, 14, Palette.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(l)
	_into().add_child(h)


## 1.3.2 (realm_home_tidy; the designer: "Food and Defences look like buttons but aren't... Just make them
## sections of text"): something only to be read: its picture, its name in bold with its figures beside it
## (chips), and its words under them. No button: nothing to press, and never folded away as "can't".
func reading(icon: Texture2D, title: String, figures: Array, words := "", colour := Palette.TEXT) -> Control:
	_flush_held()
	_pairs = null
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.set_meta("reading", title)
	if icon != null:
		var p := Rows.picture(icon, READING_PICTURE)
		p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		h.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(v)
	var top := _flow(10)
	v.add_child(top)
	var name_l := UI.label(title, 14, Palette.TEXT)
	name_l.add_theme_font_override("font", UI.font(700))
	name_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(name_l)
	for c in figures:
		top.add_child(Rows.chip(c))
	if words != "":
		v.add_child(UI.label(words, 13, colour))
	_into().add_child(h)
	return h

const READING_PICTURE := 32.0


## 1.3.2 (smelter_sheet): the name of a part of a section, under its heading: a picture and a word in bold.
## 1.5 (smelter_parts): `apart`, a space and a line over it, so it isn't read with the button above.
func part(text: String, icon: Texture2D, apart := false) -> void:
	_flush_held()
	_pairs = null
	if apart:
		var gap := MarginContainer.new()
		gap.add_theme_constant_override("margin_top", 12)
		gap.add_theme_constant_override("margin_bottom", 6)
		gap.mouse_filter = Control.MOUSE_FILTER_PASS
		var line := ColorRect.new()
		line.color = Color(Palette.HEARTH, 0.45)
		line.custom_minimum_size.y = 2
		line.mouse_filter = Control.MOUSE_FILTER_PASS
		gap.add_child(line)
		gap.set_meta("part_line", text)
		_into().add_child(gap)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	if icon != null:
		h.add_child(Rows.picture(icon, Rows.CHIP_ICON))
	var l := UI.label(text, 14, Palette.HEARTH)
	l.add_theme_font_override("font", UI.font(700))
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	h.set_meta("part", text)
	_into().add_child(h)


## 1.3.2 (smelter_sheet; the designer: "should be a toggle that slides"): a line with an on/off switch at its
## end: its name, and under it `state` in words. Returns the switch; a tap flips it and calls `act`.
func switch_row(title: String, state: String, on: bool, enabled: bool, act: Callable) -> Button:
	_flush_held()
	_pairs = null
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	var t := UI.label(title, 15, Palette.TEXT)
	t.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(t)
	var w := UI.label(state, 13, Palette.NOTE if enabled else Palette.WHY)
	w.mouse_filter = Control.MOUSE_FILTER_PASS
	w.set_meta("switch_words", true)
	v.add_child(w)
	h.add_child(v)
	var sw: Button = Switch.new()
	sw.text = title
	sw.set_pressed_no_signal(on)
	sw.disabled = not enabled
	sw.pressed.connect(func():
		if act.is_valid():
			act.call())
	h.add_child(sw)
	_into().add_child(h)
	return sw


## 1.7 (npe_fades_portrait): as `add`, and `c` takes the sheet's spare room (a sheet with nothing else to press).
func add_filling(c: Control) -> void:
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_into().add_child(c)
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL


## Any control of the caller's own (a row of counters).
func add(c: Control) -> void:
	_flush_held()
	_into().add_child(c)


func note(text: String, colour := Palette.MUTED, icon: Texture2D = null, min_lines := 0) -> void:
	if icon == null:
		var l := UI.label(text, 13, colour)
		if min_lines > 0:   # 0.62: a line kept this many rows tall whatever it says (the Trade sheet's verdict)
			l.custom_minimum_size.y = ceilf(l.get_line_height() * min_lines)
		_into().add_child(l)
		return
	# 0.39: a picture at the start of the line (the chore board's animals and crops, who's there)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(_icon(icon))
	var l := UI.label(text, 13, colour)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	_into().add_child(h)


## 1.6: a note that heads the rows after it: the filter hides it when it hides them all.
func note_head(text: String, colour := Palette.MUTED, icon: Texture2D = null) -> void:
	note(text, colour, icon)
	_into().get_child(-1).set_meta("heading", true)


# --- compact rows (0.39, playtest: "a bit more visual and a bit less wordy") -------------------

## A stat on one line: its name, its number, a small bar (`frac` 0..1; below 0, no bar) and a
## few muted words after; a tap (or a hold) shows `body` in the card at the top. A "›" at the
## end says there is more. For an attribute, a need, regard, HP, the load carried.
## 0.78: `trend` 1 / 0 / -1 draws a small arrow after the number (rising, steady, falling; the
## fonts have no arrows); anything else, none.
func stat(title: String, value: String, frac: float, sub: String, body: String, bar := Palette.GOOD, colour := Palette.TEXT, trend := NO_TREND) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.custom_minimum_size.y = 44
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var name_l := UI.label(title, 15, colour)
	name_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_l.custom_minimum_size.x = 96
	h.add_child(name_l)
	var v := UI.label(value, 15, colour)
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_theme_font_override("font", UI.font(700))
	v.custom_minimum_size.x = 40
	h.add_child(v)
	if trend != NO_TREND:
		var tr := Trend.new()
		tr.way = trend
		h.add_child(tr)
	var b := Bar.new()
	b.frac = frac
	b.colour = bar
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	h.add_child(Chevron.new())
	var gap := Control.new()   # clear of the scroll bar
	gap.custom_minimum_size.x = 8
	h.add_child(gap)
	box.add_child(h)
	if not next_chips.is_empty():   # 0.82 (the designer: "use more icons"): chips in place of the words under it
		var f := _flow(10)
		for c in next_chips:
			f.add_child(Rows.chip(c))
		f.set_meta("stat_chips", true)
		box.add_child(f)
		next_chips = []
	elif sub != "":
		box.add_child(UI.label(sub, 12, Palette.MUTED))
	box.set_meta("stat", title)
	_tap_to(box, func(): describe(title + (" · " + value if value != "" else ""), body))
	_into().add_child(box)


## 0.46 (playtest: "add a visual regard bar so I can see how well liked I am by that person"):
## a row whose bar runs from -1 (left) through nothing (the middle) to 1 (right), filled from
## the middle toward `v` in `bar`, with marks at the thresholds in `marks` (fractions, either
## side). No number on the row: a tap or a hold shows `value` with the words in the card.
## 0.62 (playtest: "put the number next to the bar somewhere (make it obvious it's not their
## age)"): `shown`, when given, is what the row says before its bar ("Thinks of you: 25") in
## place of the bare title; the card's title is still `title · value`.
func balance(title: String, value: String, v: float, sub: String, body: String, bar: Color, marks := [], shown := "") -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.custom_minimum_size.y = 44
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var name_l := UI.label(shown if shown != "" else title, 15, Palette.TEXT)
	name_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_l.custom_minimum_size.x = 72
	h.add_child(name_l)
	var b := Balance.new()
	b.v = v
	b.colour = bar
	b.marks = marks
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	h.add_child(Chevron.new())
	var gap := Control.new()   # clear of the scroll bar
	gap.custom_minimum_size.x = 8
	h.add_child(gap)
	box.add_child(h)
	if sub != "":
		box.add_child(UI.label(sub, 12, Palette.MUTED))
	box.set_meta("stat", title)
	_tap_to(box, func(): describe(title + (" · " + value if value != "" else ""), body))
	_into().add_child(box)


## Short words in rounded chips, side by side and wrapping (what someone is doing, feeling,
## would be glad of; what weighs on a mood). Each {text, colour, title, body}: a tap shows
## title and body; a chip with no body is only words.
func chips(items: Array) -> void:
	if items.is_empty():
		return
	var flow := _flow(6)
	for it in items:
		var c := PanelContainer.new()
		var colour: Color = it.get("colour", Palette.TEXT)
		var sb := UI.frame(Palette.PANEL_HI)
		sb.shadow_size = 0
		sb.border_color = Palette.BORDER if colour == Palette.TEXT or colour == Palette.MUTED else colour.lightened(0.3)
		sb.set_content_margin_all(6)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.set_corner_radius_all(12)
		c.add_theme_stylebox_override("panel", sb)
		c.custom_minimum_size.y = 36
		var l := UI.label(String(it.get("text", "")), 13, colour)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if it.get("icon", null) != null:   # 1.7 (ties_on_about): a picture before the word
			var with := HBoxContainer.new()
			with.add_theme_constant_override("separation", 6)
			with.mouse_filter = Control.MOUSE_FILTER_IGNORE
			with.add_child(Rows.picture(it.icon, 20))
			with.add_child(l)
			c.add_child(with)
		else:
			c.add_child(l)
		c.set_meta("chip", l.text)
		var body := String(it.get("body", ""))
		if body != "":
			var title := String(it.get("title", it.get("text", "")))
			_tap_to(c, func(): describe(title, body))
		else:
			c.mouse_filter = Control.MOUSE_FILTER_PASS
		flow.add_child(c)
	_into().add_child(flow)


## A muted line ending "›" that opens `body` when tapped: the rules behind a section, kept
## off the sheet until asked for.
func more(text: String, title: String, body: String) -> void:
	var l := UI.label(text.trim_suffix("›").strip_edges() + "  ›", 13, Palette.TEXT)   # (one chevron, whatever the words end with; 0.82: ink, as anything tapped is)
	l.custom_minimum_size.y = 32
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tap_to(l, func(): describe(title, body))
	_into().add_child(l)


## A tap on any control (not a button): it lets a drag through to scroll the sheet, and a
## finger that moves is scrolling, not tapping. A hold is the same as a tap.
func _tap_to(c: Control, act: Callable) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	for k in c.find_children("*", "Control", true, false):
		k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var state := {"down": false, "at": Vector2.ZERO}
	c.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				state.down = true
				state.at = ev.global_position
			elif state.down:
				state.down = false
				act.call()
		elif ev is InputEventMouseMotion and state.down and ev.global_position.distance_to(state.at) > 12.0:
			state.down = false)


const NO_TREND := 99

## 0.78: a trend arrow (`way` 1 up, -1 down, 0 level), drawn: green up, red down, muted level.
class Trend extends Control:
	const Palette := preload("res://view/palette.gd")
	var way := 0

	func _init() -> void:
		custom_minimum_size = Vector2(14, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var c := Palette.GOOD if way > 0 else (Palette.DANGER if way < 0 else Palette.MUTED)
		if way == 0:
			draw_colored_polygon(PackedVector2Array([Vector2(3, 3), Vector2(12, 7), Vector2(3, 11)]), c)
		elif way > 0:
			draw_colored_polygon(PackedVector2Array([Vector2(2, 12), Vector2(7, 2), Vector2(12, 12)]), c)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(2, 2), Vector2(12, 2), Vector2(7, 12)]), c)


## The "›" at the end of a row that opens: drawn, so it sits on the row's middle.
class Chevron extends Control:
	const Palette := preload("res://view/palette.gd")

	func _init() -> void:
		custom_minimum_size = Vector2(10, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		draw_polyline(PackedVector2Array([Vector2(3, 2), Vector2(8, 7), Vector2(3, 12)]), Palette.MUTED, 2.0)


## 0.46: a bar from -1 to 1, filled from its middle toward `v`; ticks at `marks` and the middle.
class Balance extends Control:
	const Palette := preload("res://view/palette.gd")
	var v := 0.0
	var colour := Color.WHITE
	var marks := []

	func _init() -> void:
		custom_minimum_size = Vector2(80, 20)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2(0, 3), Vector2(size.x, size.y - 6))
		draw_rect(r, Palette.BORDER)
		var inner := r.grow(-2.0)
		draw_rect(inner, Palette.BG.lerp(Palette.BORDER, 0.25))
		var mid := inner.position.x + inner.size.x * 0.5
		var to := mid + inner.size.x * 0.5 * clampf(v, -1.0, 1.0)
		var from := minf(mid, to)
		var w := absf(to - mid)
		if w < 2.0 and v != 0.0:   # a sliver still shows which way
			w = 2.0
			from = mid if v > 0.0 else mid - 2.0
		draw_rect(Rect2(from, inner.position.y, w, inner.size.y), colour)
		for m in marks:
			for sgn in [-1.0, 1.0]:
				var x: float = mid + inner.size.x * 0.5 * float(m) * float(sgn)
				draw_rect(Rect2(x - 1.0, inner.position.y, 2.0, inner.size.y), Color(Palette.BORDER, 0.9))
		draw_rect(Rect2(mid - 1.0, r.position.y - 3.0, 2.0, r.size.y + 6.0), Palette.TEXT)


## A thin bar on parchment: `frac` of it filled (nothing drawn below 0).
class Bar extends Control:
	const Palette := preload("res://view/palette.gd")
	var frac := 0.0
	var colour := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(40, 10)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if frac < 0.0:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Palette.BORDER)
		draw_rect(Rect2(Vector2.ONE, Vector2((size.x - 2.0) * clampf(frac, 0.0, 1.0), size.y - 2.0)), colour)


# --- icon rows (0.39, playtest: "icons that I can tap for more info rather than a line of text
# that says 'wearing a reed cloak'") ---------------------------------------------------------

## One thing in an icon row, a Dictionary:
##   tex: Texture2D (an item icon, a figure; null draws `abbr`), title, body: what a tap shows,
##   count: int (×n in the corner when more than one), badge: String (the corner instead:
##   "d8", "60%"), q: int (its grade: a glow round the frame, green good, blue-violet fine),
##   armour: int (a shield along the bottom a point), warmth: int (a flame a FLAME_WARMTH),
##   dim: bool (not to be had now),
##   tone: Color (the frame; Palette.DANGER for a threat), bg: Color (the well: dark ink
##   under a spell's pale sigil), abbr: String.
## A tap (or a hold) shows title and body in the card at the top of the sheet (describe()).
const THUMB := 50
const GROUP_INLINE := 4   # a group of more things than this gets a line of its own

func icons(things: Array, word := "", colour := Palette.MUTED) -> void:
	icon_groups([{"word": word, "things": things, "colour": colour}])


## Groups of things, each under a small word ("WEARS · WARMTH +10", "IN HAND"), side by side
## and wrapping: a group of a few sits beside the next; a long one has a line of its own.
## A group with no things is left out.
func icon_groups(groups: Array) -> void:
	var flow: HFlowContainer = null
	for g in groups:
		var things: Array = g.get("things", [])
		if things.is_empty():
			continue
		var word := String(g.get("word", "")).to_upper()
		var colour: Color = g.get("colour", Palette.MUTED)
		if things.size() > GROUP_INLINE:
			flow = null
			if word != "":
				_into().add_child(UI.label(word, 11, colour))
			var wide := _flow(6)
			for t in things:
				wide.add_child(_thumb(t))
			_into().add_child(wide)
			continue
		if flow == null:
			flow = _flow(16)
			_into().add_child(flow)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		box.mouse_filter = Control.MOUSE_FILTER_PASS
		if word != "":
			var l := UI.label(word, 11, colour)
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			box.add_child(l)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		line.mouse_filter = Control.MOUSE_FILTER_PASS
		for t in things:
			line.add_child(_thumb(t))
		box.add_child(line)
		flow.add_child(box)


## 0.62: groups of things in one line that never wraps, a thumb high whatever it holds (a group
## with no things shows `empty` in its place), scrolled sideways by a drag when it is wider than
## the sheet: the Trade sheet's table, pinned over the list, where a second line would push the
## list down under the thumb.
func icon_strip(groups: Array, empty := "nothing yet") -> void:
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.scroll_deadzone = 12
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	for g in groups:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		box.mouse_filter = Control.MOUSE_FILTER_PASS
		var word := UI.label(String(g.get("word", "")).to_upper(), 11, g.get("colour", Palette.MUTED))
		word.autowrap_mode = TextServer.AUTOWRAP_OFF
		box.add_child(word)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.custom_minimum_size.y = THUMB
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		var things: Array = g.get("things", [])
		for t in things:
			row.add_child(_thumb(t))
		if things.is_empty():
			var none := UI.label(empty, 12, Palette.MUTED)
			none.autowrap_mode = TextServer.AUTOWRAP_OFF
			none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			none.size_flags_vertical = Control.SIZE_FILL
			row.add_child(none)
		box.add_child(row)
		line.add_child(box)
	sc.add_child(line)
	sc.set_meta("strip", true)
	_into().add_child(sc)


func _flow(gap: int) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", gap)
	f.add_theme_constant_override("v_separation", 6)
	f.mouse_filter = Control.MOUSE_FILTER_PASS
	return f


func _thumb(t: Dictionary) -> Button:
	var b := Thumb.new(t)
	b.set_meta("thing", String(t.get("title", "")))
	var title := String(t.get("title", ""))
	var body := String(t.get("body", ""))
	var tex: Texture2D = t.get("tex", null)
	var page: Callable = t.get("page", Callable())
	b.pressed.connect(func():
		if page.is_valid():   # 1.5 (item_screen): a thing's own page
			page.call()
		else:
			describe(title, body, tex))
	return b


## A thumb-sized well with the thing's picture at a whole-number scale, its count or badge
## in the corner, a glow round the frame for its grade, shields and flames along the bottom for
## armour and warmth (0.60, view/gear_marks.gd: they replace the grade's two diamonds and the
## "a1" / "+10" corners). Drawn once (and again only when pressed): the pictures are the cached
## textures UI.icon and TileArt keep, the marks two tiny textures made once.
class Thumb extends Button:
	const Palette := preload("res://view/palette.gd")
	const UI := preload("res://view/ui_theme.gd")
	const Marks := preload("res://view/gear_marks.gd")
	var thing: Dictionary

	func _init(t: Dictionary) -> void:
		thing = t
		custom_minimum_size = Vector2(THUMB, THUMB)
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_PASS
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var empty := StyleBoxEmpty.new()
		for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(s, empty)
		tooltip_text = ""

	## What this tile draws (Marks.of at its size).
	func marks() -> Dictionary:
		return Marks.of(thing, maxf(size.x, THUMB))

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var down := get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
		var tone: Color = thing.get("tone", Palette.BORDER)
		var mk := marks()
		var glow: Array = Marks.GLOW.get(int(mk.glow), [])
		if not glow.is_empty():   # the halo outside the frame, inside the gap to the next (6)
			var halo: Color = glow[1]
			for i in 3:
				draw_rect(r.grow(3.0 - i), Color(halo, [0.16, 0.32, 0.55][i] + (0.1 if int(mk.glow) == 2 else 0.0)), false, 1.0)
		draw_rect(r, Palette.BUTTON if down else thing.get("bg", Palette.PANEL_HI))
		if not glow.is_empty():   # and inside it, soft toward the picture
			for i in 3:
				draw_rect(r.grow(-3.5 - i), Color(glow[1], [0.5, 0.28, 0.12][i] + (0.08 if int(mk.glow) == 2 else 0.0)), false, 1.0)
		draw_rect(r.grow(-1), Palette.HEARTH if down else (glow[0] if not glow.is_empty() else tone), false, 2.0)
		var fade := Color(1, 1, 1, 0.35) if bool(thing.get("dim", false)) else Color.WHITE
		var tex: Texture2D = thing.get("tex", null)
		var font := UI.font(600)
		if tex != null:
			var ts := tex.get_size()
			var k := maxf(1.0, floorf((size.x - 8.0) / maxf(ts.x, ts.y)))
			if maxf(ts.x, ts.y) * k > size.x - 4.0:   # a big building: shrunk to fit
				k = (size.x - 4.0) / maxf(ts.x, ts.y)
			var at := ((size - ts * k) / 2.0).floor()
			draw_texture_rect(tex, Rect2(at, ts * k), false, fade)
		else:
			var a := String(thing.get("abbr", "?"))
			var fs := UI.px(11)
			draw_string(font, Vector2(0, size.y / 2.0 + fs * 0.3), a, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(Palette.MUTED, fade.a))
		var corner := String(thing.get("badge", ""))
		if corner == "" and int(thing.get("count", 0)) > 1:
			corner = "×%d" % int(thing.count)
		if corner != "":
			var fs := UI.px(11)
			var pos := Vector2(2, fs * 0.8 + 3.0) if bool(mk.corner_top) else Vector2(2, size.y - 3)
			draw_string_outline(font, pos, corner, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 5, fs, 4, Palette.PANEL)
			draw_string(font, pos, corner, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 5, fs, Palette.TEXT)
		for d in mk.marks:   # shields and flames along the bottom (Marks.of lays them out)
			draw_texture_rect(Marks.tex(String(d[0])), d[1], false, fade)
		for pl in mk.plus:
			var fs := UI.px(9)
			draw_string_outline(font, pl[1], String(pl[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Palette.PANEL)
			draw_string(font, pl[1], String(pl[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Palette.TEXT)


## An action: a button, and under it why it can't be done (or a detail) if `sub` is set.
## A disabled action still shows, so the player learns what's missing.
## 0.27 (playtest: "spell descriptions go off the edge of the screen, maybe touch and hold to
## show description"): the button's words are cut to the sheet's width, a long detail is
## cut to SUB_SHORT letters, and holding the button shows all of both in a card at the
## top of the sheet (tap it away). `more` adds to that card only.
const SUB_SHORT := 110

func action(text: String, sub: String, enabled: bool, act: Callable, more := "", icon: Texture2D = null) -> Button:
	var b := UI.button(text, Callable())
	b.disabled = not enabled
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if icon == null and next_icon != null:   # 0.43: set before action() too
		icon = next_icon
	next_icon = null
	if icon == null:   # 0.91 (the designer: "every action button has an icon")
		icon = verb_icon(text)
	if icon != null:
		button_icon(b, icon)
	var full := (sub + ("\n\n" + more if more != "" else "")).strip_edges()
	var gist := next_gist   # 0.61: a line under the title (a craft's gear: what it is, against what's worn)
	var gist_colour := next_gist_colour
	next_gist = ""
	if terse:
		return _terse_action(b, text, full, enabled, act, gist, gist_colour, sub)
	var cut := sub.length() > SUB_SHORT
	var one_line := enabled and _in_grid() and sub != ""   # 1.3 (talk_sheet_redo): a grid's cell says it in one short line
	if one_line and short_why(sub) != sub:
		cut = true
	# 0.31+ (playtest: "long press does nothing; maybe an indicator if buttons can be long
	# pressed"): only a button with more to say than it shows can be held, and it wears a
	# folded corner to say so.
	if more != "" or cut:
		var wb: WeakRef = weakref(b)   # (the card keeps the held row in sight; a redraw may free it first)
		UI.long_press(b, func(): describe(text, full, null, wb.get_ref()), true)   # (0.64: a greyed one too)
		b.add_child(DogEar.new())
	b.pressed.connect(func():
		if not UI.was_long(b) and act.is_valid():
			act.call())
	if enabled and buttons_low and _fold == null and _pairs == null and not _pinning:   # 1.5 (pasture_marker)
		_foot.visible = true
		_foot_line.visible = true
		_foot.add_child(b)
	elif enabled:
		_into().add_child(b)
	else:   # 0.91: never a button that can't be tapped in the open: it waits for a red fold (_flush_held)
		_held_back.append([b, _into()])
	# 0.82 (the designer: "Text and info go INSIDE the button, not under it"): the gist and the words
	# under the title are the button's own lines now (cut short, the rest in the card a hold shows)
	var lines := []
	if gist != "":
		lines.append([gist, Palette.WHY if gist_colour == Palette.DANGER else gist_colour])
	if one_line:
		lines.append([short_why(sub), Palette.NOTE, true])
	elif sub != "":
		lines.append([(sub.left(SUB_SHORT).rstrip(" ,;:") + "…") if cut else sub, Palette.NOTE if enabled else Palette.WHY])
	if not lines.is_empty() or (enabled and _in_grid()):   # (a cell with nothing under its name too: the name whole)
		inside(b, lines, enabled and _in_grid())
	return b


## 0.83.2 (the designer: "Flee/Flee, Defensive/defensive" drawn over one another on the Stance sheet): a
## row's title in colour `c`. A button with lines inside (`inside`) keeps its own text unseen under
## the title's label, so its font colour is never the one to set: that drew the text a second time.
static func tint(b: Button, c: Color) -> void:
	if b == null:
		return
	if b.has_meta("inside"):
		for face in b.get_children():
			for l in face.get_children():
				if l is Label and l.has_meta("inside_title"):
					l.add_theme_color_override("font_color", c)
					return
		return
	b.add_theme_color_override("font_color", c)


## 0.83.3 (the designer: "some of the buttons that are text-heavy have text that runs off the bottom
## edge"): how tall a label in a button's face draws at width `w`, from the font: one line, or the
## wrapped lines with the label's own spacing between them (the 0.82 measure left that out, so a
## sub that wrapped to three lines ran ~6 px past the button's foot: the Stance sheet's Aggressive).
const INSIDE_SLACK := 2.0

static func label_height(l: Label, w: float) -> float:
	var f: Font = l.get_theme_font("font")
	var fs: int = l.get_theme_font_size("font_size")
	var one: float = f.get_height(fs)
	if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
		return one
	var tall: float = f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y
	var lines := maxi(1, roundi(tall / maxf(1.0, one)))
	return tall + float(lines - 1) * float(l.get_theme_constant("line_spacing"))


## 0.82: lines inside a button, under its title: the title drawn by a label of its own (the button's
## text stays, unseen, for the checks and the card), each line in its colour, wrapping; the button as
## tall as they need. Meta "inside" on the button: the lines' words.
## 1.3 (talk_sheet_redo): `whole`, a title too long for the button goes on to a second line, never cut
## short ("Ask to be friends (72% chance)" in a half-width cell).
static func inside(b: Button, lines: Array, whole := false) -> void:
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(c, Color(0, 0, 0, 0))
	var face := VBoxContainer.new()
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.offset_left = (UI.ICON_IN + BUTTON_ICON + 8.0) if b.icon != null else 10.0
	face.offset_right = -(14 + (NavArrow.W if b.has_meta("nav") else 0))
	face.offset_top = 5
	face.offset_bottom = -5
	face.add_theme_constant_override("separation", 0)
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := UI.label(b.text, 16, Palette.TEXT)
	title.add_theme_font_override("font", UI.font(600))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if whole else TextServer.AUTOWRAP_OFF
	title.clip_text = not whole
	if not whole:
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size.x = 1.0
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.set_meta("inside_title", true)
	face.add_child(title)
	var said := PackedStringArray()
	for ln in lines:
		var l := UI.label(String(ln[0]), 12, ln[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if ln.size() > 2 and bool(ln[2]):   # why it can't be done: one line, cut short (0.62.1)
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.set_meta("why", true)
		l.custom_minimum_size.x = 1.0
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.set_meta("inside", true)
		face.add_child(l)
		said.append(String(ln[0]))
	b.set_meta("inside", "\n".join(said))
	b.add_child(face)
	# as tall as the lines need at the button's width (worked out from the font, not the labels'
	# own minimum, which a wrapping label reports for the width it had last: a column of letters
	# before the first layout)
	var bw: WeakRef = weakref(b)   # (0.97: held weakly: a sheet redrawn before the deferred call freed them, and a lambda's freed capture logged an error with a backtrace each time on the phone)
	var fw: WeakRef = weakref(face)
	var fit := func():   # (0.99: weakly too: a freed row's face resizing as it goes called this with both gone, two errors a row, 860 in a day's play)
		var bb: Control = bw.get_ref()
		var ff: Control = fw.get_ref()
		if bb == null or ff == null:
			return
		var w := ff.size.x
		if w < 40.0:
			return
		var h := 10.0 + INSIDE_SLACK
		for c in ff.get_children():
			if c is Label and c.visible:
				h += label_height(c, w)
		h = maxf(h, Rows.TWO_LINE_H)
		if absf(bb.custom_minimum_size.y - h) > 1.0:
			bb.custom_minimum_size.y = h
	face.resized.connect(fit)
	# 0.94 (playtest screenshot: "Asking for help" over Talk, its answers a column of letters: "A b A b
	# S"): rows built while a sheet is redrawn are laid out at a sliver of their width first, and on the
	# phone the face stayed that sliver. The face is put to the button's own rect whenever the button
	# changes size, and once more the frame after, rather than trusting the anchors to follow.
	var left := face.offset_left
	var right := face.offset_right
	var span := func():
		var bb: Control = bw.get_ref()
		var ff: Control = fw.get_ref()
		if bb == null or ff == null:
			return
		var want := Vector2(maxf(1.0, bb.size.x - left + right), maxf(1.0, bb.size.y - 10.0))
		if ff.size.distance_to(want) > 0.5 or ff.position.distance_to(Vector2(left, 5.0)) > 0.5:
			if ff.anchor_right != 0.0 or ff.anchor_bottom != 0.0:   # (0.97: sized by hand from here on, so anchored at its corner: a stretched one logged "non-equal opposite anchors" each time)
				ff.set_anchors_preset(Control.PRESET_TOP_LEFT, true)
			ff.position = Vector2(left, 5.0)
			ff.size = want
	b.resized.connect(span)
	# 0.98 (the designer's screenshot: tossing Poppy food put "Give Poppy a name" halfway down the sheet,
	# its button empty): laid out at a sliver while the sheet was redrawn, a wrapping line wanted 800 px,
	# the face could be set no shorter, and nothing put it back once the lines had their width (the
	# button never changed size). Its wants shrinking, it is put to the button again.
	face.minimum_size_changed.connect(func(): span.call_deferred())
	span.call_deferred()
	b.custom_minimum_size.y = Rows.TWO_LINE_H


## 0.43 (playtest: "If there's ANY descriptive text, put it in long-press and remove it from
## the do menu... Make sure anything I can't do is at the bottom"): the Do tabs set `terse`
## after open(). An action is then its button alone: what it says (and why it can't be done)
## is in the card a hold shows (a tap too, on one that can't be done: the tap has nothing
## else to do), marked by the folded corner. One that can't be done waits (`_held_back`)
## and goes in at the end of its group: before the next heading, fold or control of the
## caller's own, or the fit. Notes don't end a group. open() clears both.
var terse := false
var _held_back: Array = []   # [button, the container it belongs in]


## 0.61: set before action(): a short line shown under the row's title even on a terse sheet
## (cleared once used, and by open()), in `next_gist_colour`.
var next_gist := ""
var next_gist_colour := Color(0.66, 0.66, 0.56)


func _gist_label(text: String, colour: Color, enabled: bool) -> Label:
	var l := UI.label(text, 12, colour if enabled else Color(colour, 0.7))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # (two lines on a narrow phone rather than clipped)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## 0.62.1 (playtest: a greyed "Cut poles" in the compact Do list "give no reason on the row (pack
## too full) - only on long press"): a row that can't be done says why under its title, briefly:
## the reason's first sentence, one line, cut short with an ellipsis (the whole is the card).
const WHY_MAX := 64

static func short_why(sub: String) -> String:
	var t := sub.strip_edges().get_slice("\n", 0)
	var end := t.find(". ")
	if end > 0:
		t = t.left(end)
	t = t.trim_suffix(".")
	return (t.left(WHY_MAX - 1).rstrip(" ,;:") + "…") if t.length() > WHY_MAX else t


func _why_label(text: String) -> Label:
	var l := UI.label(text, 12, Palette.WHY)   # (0.82: "Red means bad": a reason is umber)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 1.0   # (never wider than the sheet: a long reason is cut, not the sheet widened)
	l.set_meta("why", true)
	return l


func _terse_action(b: Button, text: String, full: String, enabled: bool, act: Callable, gist := "", gist_colour := Color.WHITE, sub := "") -> Button:
	var why := short_why(sub) if not enabled and sub != "" else ""
	if full != "":
		var wb: WeakRef = weakref(b)   # (the card keeps the held row in sight; a redraw may free it first)
		if enabled:
			UI.long_press(b, func(): describe(text, full, null, wb.get_ref()))
		else:
			_tap_to(b, func(): describe(text, full, null, wb.get_ref()))
		b.add_child(DogEar.new())
	b.pressed.connect(func():
		if not UI.was_long(b) and act.is_valid():
			act.call())
	var row: Control = b
	if gist != "" or why != "":   # 0.82: the gist and why it can't be done are the button's own lines
		var lines := []
		if gist != "":
			lines.append([gist, Palette.WHY if gist_colour == Palette.DANGER else gist_colour])
		if why != "":
			lines.append([why, Palette.WHY, true])
		inside(b, lines)
	if enabled:
		_into().add_child(row)
	else:
		_held_back.append([row, _into()])
	return b


## 0.91 (the designer: "Never show a button that can't be tapped: anything I can't do lives in a
## collapsed group"): the rows held back (greyed: they can't be done) go where they belong only when
## that is a red fold already (`begin_fold(..., true)`) or the sheet keeps them (`keep_greyed`). Held
## back in an ordinary fold, they go in a red fold of their own at its foot, unless nothing else is in
## it, when the fold itself turns red and goes to the foot of the list. Anywhere else (the list, a
## pinned row, two to a line) they wait in `_cant_rows` for the sheet's own red fold, "Can't do now",
## at the foot of the list (`_cant_to_foot`, from fit()).
var _cant_rows: Array = []
var keep_greyed := false   # set after open(): this sheet's greyed rows stay where they were put
## 1.3 (talk_nothing_needed; the designer: a greyed "doesn't need anything right now" button "so the player
## knows they're looking in the right place"): one row stays where it was put, greyed, when the button has
## the meta "keep_greyed" (set on what action() returns, before the next row): a row that says something by
## being greyed, not one that can't be done yet.

func _flush_held() -> void:
	var nested := {}
	var order := []
	for p in _held_back:
		if not is_instance_valid(p[0]) or not is_instance_valid(p[1]):
			continue
		var into: Node = p[1]
		if keep_greyed or into.has_meta("cant") or p[0].has_meta("keep_greyed"):   # 1.3: a row that is greyed to be seen (talk_nothing_needed)
			into.add_child(p[0])
		elif into.has_meta("fold_box"):
			if not nested.has(into):
				nested[into] = []
				order.append(into)
			nested[into].append(p[0])
		else:
			_cant_rows.append(p[0])
			var over: Node = into.get_child(-1) if into.get_child_count() > 0 else null
			if over != null and over.has_meta("heading"):   # 1.5 (no_bare_headings): its rows went to the foot
				over.set_meta("emptied", true)
	_held_back.clear()
	for into in order:
		var rows: Array = nested[into]
		if into.get_child_count() == 0 and into.has_meta("header") and _skipping.is_empty():   # nothing in it can be done: the fold is red
			var h: Button = into.get_meta("header")
			h.set_meta("fold_cant", true)
			h.set_meta("cant_part", true)
			into.set_meta("cant", true)
			into.set_meta("cant_part", true)
			FoldStyle.show_open(h, into.visible)
			for r in rows:
				into.add_child(r)
			continue
		var f := FoldStyle.make("Can't do now (%d)" % rows.size(), "", false, Callable(), func(_f): fit(_last_frac), true)
		FoldStyle.body(f).set_meta("cant", true)
		for r in rows:
			FoldStyle.body(f).add_child(r)
		into.add_child(f)


## The red folds to the foot of the list (in the order they were begun), then the sheet's own red
## fold of the greyed rows from anywhere else, last.
## 1.5 (no_bare_headings): a heading whose every row went to that fold goes too ("Writing", over nothing).
func _cant_to_foot() -> void:
	for c in _rows.get_children():
		if c.has_meta("emptied") and not c.is_queued_for_deletion():
			var under: Node = _rows.get_child(c.get_index() + 1) if c.get_index() + 1 < _rows.get_child_count() else null
			if under == null or under.has_meta("heading") or under.has_meta("cant_part") or under.has_meta("pad_bottom"):
				_rows.remove_child(c)
				c.queue_free()
	var moving := []
	for c in _rows.get_children():
		if c.has_meta("cant_part") and not c.is_queued_for_deletion():
			moving.append(c)
	for c in moving:
		_rows.move_child(c, -1)
	for c in _rows.get_children():   # (a kept height's padding stays last)
		if c.has_meta("pad_bottom"):
			_rows.move_child(c, -1)
	if _cant_rows.is_empty():
		return
	var rows := _cant_rows.duplicate()
	_cant_rows.clear()
	begin_fold("%s (%d)" % [cant_words, rows.size()], "cant_here", false, true)
	for r in rows:
		if is_instance_valid(r):
			_fold.add_child(r)
	end_fold()


## 0.91 (the designer: "every action button has an icon"; "if an action needs an icon that doesn't exist,
## reuse a fitting existing one"): the picture for a row given none, by its first word: the map's and
## the menu's own pictures (art/stats), the hand at work (`do`) when nothing fits better.
const VERB_ICONS := {
	"eat": "food", "feed": "food", "cook": "food", "share": "food",
	"drink": "water", "fill": "water",
	"rest": "rest", "sleep": "rest", "nap": "rest", "camp": "rest", "pitch": "rest", "stay": "rest",
	"talk": "talk", "chat": "talk", "ask": "talk", "call": "talk", "tell": "talk", "say": "talk", "answer": "talk",
	"accept": "talk", "decline": "talk", "refuse": "talk", "agree": "talk", "invite": "talk", "propose": "talk",
	"petition": "talk", "challenge": "talk", "apologise": "talk", "calm": "talk", "comfort": "talk", "court": "talk",
	"teach": "skills", "learn": "skills", "study": "skills", "practise": "skills", "practice": "skills", "train": "skills",
	"fight": "melee", "attack": "melee", "hunt": "melee", "strike": "melee", "duel": "melee", "raid": "melee", "spar": "melee",
	"defend": "intent_defensive", "guard": "intent_defensive", "protect": "intent_protect", "ward": "intent_protect",
	"flee": "intent_flee", "leave": "intent_flee", "go": "intent_flee", "run": "intent_flee", "walk": "intent_flee",
	"head": "intent_flee", "turn": "intent_flee", "set": "intent_flee", "sail": "intent_flee", "board": "intent_flee",
	"build": "tool", "raise": "tool", "dig": "tool", "lay": "tool", "pave": "tool", "repair": "tool", "make": "tool",
	"craft": "tool", "work": "tool", "dismantle": "tool", "unmake": "tool", "help": "tool", "finish": "tool",
	"heal": "heal", "treat": "heal", "mend": "heal", "tend": "heal", "nurse": "heal", "care": "heal",
	"light": "light", "douse": "light", "stoke": "light",
	"follow": "band", "lead": "band", "send": "band", "order": "band", "join": "band", "found": "band", "gather": "band",
	"stop": "time", "wait": "time", "skip": "time", "cancel": "time",
	"pack": "pack", "store": "pack", "take": "pack", "drop": "pack", "give": "pack", "gift": "pack", "trade": "pack",
	"offer": "pack", "sell": "pack", "buy": "pack", "put": "pack", "equip": "pack", "unequip": "pack", "carry": "pack",
	"pay": "pack", "barter": "pack", "swap": "pack",
	"pray": "purpose", "worship": "purpose", "follow_god": "purpose", "dream": "purpose",
	"read": "story", "write": "story", "remember": "story", "name": "story",
	"see": "people", "meet": "people", "visit": "people", "welcome": "people", "take_in": "people",
	# 0.99 (spade_icon: "the spade is overused"): rows whose first word fell to the spade where it
	# meant nothing, given the existing picture that fits
	"back": "intent_flee", "their": "story", "rename": "story", "family": "people", "arrive": "newcomer",
	"wake": "rest", "rouse": "effects", "bury": "grave", "fights": "stance", "mood": "mood", "injuries": "hurt",
	"map": "realm", "place": "realm", "steal": "pack", "pick": "pack", "hand": "pack", "toss": "food", "slaughter": "food",
	"confront": "talk", "chores": "tool", "clear": "tool", "settle": "safety", "burn": "need_warmth", "raze": "need_warmth",
	"coat": "hurt", "poison": "hurt", "not": "time", "never": "time", "apprentice": "skills",
}

static func verb_icon(text: String) -> Texture2D:
	var w := text.strip_edges().get_slice(" ", 0).to_lower().trim_suffix(":").trim_suffix(",")
	return Pictures.stat(String(VERB_ICONS.get(w, "do")))


## The card at the top of the sheet: a thing's whole description. A tap puts it away.
## 0.43: with `icon`, the thing's picture beside its name (as a row draws it).
## 0.61 (playtest: holding a row far down the Build tab threw the list back to its top): the
## card is above the list, so the list keeps its place; `from`, the row held, is kept in sight
## as the list shortens to make room for the card.
## 0.69.1: a consequential choice, done only on a second tap (Rows.sure_press: the first shows
## "<words>? Tap again", in red). As action() and compact(), but `act` waits for the second tap.
func sure_action(text: String, sub: String, enabled: bool, act: Callable, more := "", icon: Texture2D = null) -> Button:
	var hold := {}
	var b := action(text, sub, enabled, func(): Rows.sure_press(hold.get("b"), act), more, icon)
	hold["b"] = b
	b.set_meta("sure", true)
	return b


func sure_compact(spec: Dictionary) -> Button:
	var hold := {}
	var act: Callable = spec.get("act", Callable())
	var s2 := spec.duplicate()
	s2["act"] = func(): Rows.sure_press(hold.get("b"), act)
	var b := compact(s2)
	hold["b"] = b
	b.set_meta("sure", true)
	return b


## 0.87 (playtest: "If I tap and hold a button for help text, it shunts the sheet down a bit and still
## presents the craft cast build buttons which is weird. And it still displays close which is confusing
## because it closes the sheet, not the help text... don't resize the sheet. Make the help text page the
## size of the entire sheet even if the text isn't that big, hide the here/craft/cast/build buttons, and
## hide the close button"): the card a long press shows is the whole sheet while it is up. The sheet keeps
## its height and place; its title, tabs and pinned rows, the list and Close are hidden (`_card_shown`) and
## the card fills what they took, its words scrolling inside it when they are taller. Put away (a tap on
## it, its "Tap to close" bar, a tap outside, or the sheet redrawn), everything comes back as it was,
## the list scrolled where it was. `from` (the row held) is kept for the callers; the list doesn't move.
const CARD_CLOSE_H := 48.0
var _box: VBoxContainer
var _detail_close: PanelContainer
var _card_hid: Array = []      # what the card hid: put back when it goes
var _card_scroll := 0          # where the list was scrolled

func describe(title: String, body: String, icon: Texture2D = null, from: Control = null) -> void:
	_show_page_box(false)
	_detail_title.text = title
	_detail_icon.visible = icon != null
	if icon != null:
		var shown := _icon(icon)
		_detail_icon.texture = shown.texture
		_detail_icon.expand_mode = shown.expand_mode
		_detail_icon.stretch_mode = shown.stretch_mode
		_detail_icon.custom_minimum_size = shown.custom_minimum_size
		shown.free()
	_detail_body.text = body
	for c in _detail_lines.get_children():
		_detail_lines.remove_child(c)
		c.queue_free()
	_detail_body.visible = not has_values(body)
	_detail_lines.visible = not _detail_body.visible
	if _detail_lines.visible:
		_draw_lines(_detail_lines, body)
	_detail_dragged = false
	_detail_scroll.scroll_vertical = 0
	UI.loosen_scroll(_detail_scroll)
	if _detail.visible:
		_card_fill()   # (a card over a card: the same room)
	else:
		_detail.visible = true   # (_card_shown lays the sheet out round it)
	Sound.sfx("sheet_open", 0.0, 0.04)


## 1.5 (item_screen): a thing's page, as view/item_page.gd puts it together: a card over the sheet, as
## tall as a full sheet. The picture at the side at one size with the facts beside it; under them what
## it does and "This one" in its box, scrolling when there is a lot of it; the spare room; then how
## another is made; and a button at the foot, as the sheet's Close is. `words` are the page's, plain
## (what a card's body was). `back`: where the button goes when it isn't back to the sheet (a page
## opened from another page).
var _page: VBoxContainer
var _page_back := Callable()
var page_words := ""            # (for the checks: what the page says)
const PAGE_WELL := Vector2(148, 156)
const PAGE_PICTURE := 128.0

func page(p: Dictionary, words: String, back := Callable()) -> void:
	_detail_title.text = String(p.get("title", ""))
	_detail_body.text = words
	_page_back = back
	_detail_dragged = false
	_show_page_box(true)
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(head)
	head.add_child(_page_well(p.get("tex", null)))
	var facts := VBoxContainer.new()
	facts.add_theme_constant_override("separation", 4)
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(facts)
	facts.add_child(_page_label(String(p.get("title", "")), 21, Palette.HEARTH, true))
	facts.add_child(_page_label(String(p.get("type", "")), 14, Palette.MUTED))
	for f in p.get("figures", []):
		facts.add_child(_page_figure(f, 16))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.steady_scroll(sc)
	sc.scroll_deadzone = 12
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.scroll_started.connect(func(): _detail_dragged = true)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL   # (the spare room is under the words, over the foot)
	_page.add_child(sc)
	var read := VBoxContainer.new()
	read.add_theme_constant_override("separation", 6)
	read.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	read.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc.add_child(read)
	if String(p.get("lead", "")) != "":
		read.add_child(_page_label(String(p.lead), 15, Palette.TEXT))
	if not p.get("does", []).is_empty():
		read.add_child(_page_label("What it does", 16, Palette.HEARTH, true))
	for l in p.get("does", []):
		read.add_child(_page_label(String(l[0]), 15, l[1]))
	if not p.get("mine", []).is_empty():
		read.add_child(_page_mine(String(p.get("mine_title", "This one")), p.mine))
	for l in p.get("besides", []):
		read.add_child(_page_label(String(l[0]), 15, l[1]))
	if not p.get("make", {}).is_empty():
		_page.add_child(_page_make(p.make))
	var b := UI.button("Back" if back.is_valid() else "Close", put_away)
	b.set_meta("page_close", true)
	_page.add_child(b)
	if _detail.visible:
		_card_tall()
	else:
		_detail.visible = true   # (_card_shown lays the sheet out round it)
	Sound.sfx("sheet_open", 0.0, 0.04)


## A card or a page put away: back to the sheet, or to the page this one was opened from.
func put_away() -> void:
	if _page.visible and _page_back.is_valid():
		_page_back.call()
	else:
		_detail.visible = false


func _show_page_box(on: bool) -> void:
	_page.visible = on
	_detail_title.get_parent().visible = not on
	_detail_scroll.visible = not on
	_detail_close.visible = not on


static func _page_label(text: String, px: int, colour: Color, heavy := false) -> Label:
	var l := UI.label(text, px, colour)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if heavy:
		l.add_theme_font_override("font", UI.font(700))
	return l


## The picture in its well, always the one size: whole pixels when it is small enough for that.
static func _page_well(tex: Texture2D) -> PanelContainer:
	var well := PanelContainer.new()
	var sb := UI.frame(Palette.PANEL)
	sb.shadow_size = 0
	sb.set_content_margin_all(4)
	well.add_theme_stylebox_override("panel", sb)
	well.custom_minimum_size = PAGE_WELL
	well.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.set_meta("page_picture", true)
	if tex != null:
		var big := float(maxi(tex.get_width(), tex.get_height()))
		var pic := Rows.picture(tex, big * maxf(1.0, floorf(PAGE_PICTURE / big)) if big <= PAGE_PICTURE else PAGE_PICTURE)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		well.add_child(pic)
	return well


static func _page_figure(f: Dictionary, px: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if f.get("tex", null) != null:
		h.add_child(Rows.picture(f.tex, 24.0))
	var l := _page_label(String(f.text), px, Palette.TEXT)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


## What is particular to this very one, in a box of its own: what it is, what that means, and a bar for
## what runs down (its wear, its freshness, a spell on it).
static func _page_mine(title: String, lines: Array) -> PanelContainer:
	var box := PanelContainer.new()
	var sb := UI.frame(Palette.PANEL)
	sb.border_color = Palette.HEARTH
	sb.shadow_size = 0
	sb.set_content_margin_all(10)
	box.add_theme_stylebox_override("panel", sb)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_meta("this_one", title)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(v)
	v.add_child(_page_label(title, 16, Palette.HEARTH, true))
	for m in lines:
		v.add_child(_page_label((("%s: " % m.head) if String(m.get("head", "")) != "" else "") + String(m.text), 15, Palette.TEXT))
		if m.has("share"):
			var bar := Control.new()
			bar.custom_minimum_size = Vector2(0, 8)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var share := float(m.share)
			bar.set_meta("share", share)
			bar.draw.connect(func():
				bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Palette.BORDER)
				bar.draw_rect(Rect2(Vector2.ZERO, Vector2(bar.size.x * share, bar.size.y)), Palette.GOOD if share > 0.33 else Palette.HEARTH))
			v.add_child(bar)
	return box


## How another is made: what goes into it, two across (a tap opens that thing's own page), greyed when
## there isn't enough at hand, then how long, where, and with which skill.
static func _page_make(mk: Dictionary) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_meta("page_make", String(mk.get("title", "")))
	v.add_child(_page_label(String(mk.get("title", "")), 16, Palette.HEARTH, true))
	if String(mk.get("note", "")) != "":
		v.add_child(_page_label(String(mk.note), 14, Palette.WHY))
	if not mk.get("inputs", []).is_empty():
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(grid)
		for i in mk.inputs:
			grid.add_child(_page_tile(i))
	if String(mk.get("line", "")) != "":
		v.add_child(_page_figure({"tex": null if bool(mk.get("untimed", false)) else Pictures.stat("time"), "text": String(mk.line)}, 14))
	if String(mk.get("or", "")) != "":
		v.add_child(_page_label(String(mk.or), 14, Palette.MUTED))
	return v


static func _page_tile(i: Dictionary) -> Button:
	var b := UI.button("", i.get("act", Callable()))
	b.custom_minimum_size = Vector2(0, 54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("tile", String(i.item))
	b.set_meta("enough", bool(i.enough))
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -8
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	if i.get("tex", null) != null:
		h.add_child(Rows.picture(i.tex, 32.0))
	var w := VBoxContainer.new()
	w.add_theme_constant_override("separation", 0)
	w.alignment = BoxContainer.ALIGNMENT_CENTER
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(w)
	for part in [[String(i.text), 15, Palette.TEXT], ["you have %d" % int(i.have), 13, Palette.GOOD if bool(i.enough) else Palette.WHY]]:
		var l := _page_label(part[0], part[1], part[2])
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		w.add_child(l)
	if not bool(i.enough):   # (short of it: in shade)
		for st in ["normal", "hover"]:
			var sb: StyleBoxFlat = UI.frame(Palette.PANEL_HI)
			sb.border_color = Palette.BORDER
			sb.shadow_size = 0
			b.add_theme_stylebox_override(st, sb)
	return b


## A page is as tall as a full sheet, however short the sheet it came up over.
func _card_tall() -> void:
	if not _page.visible:
		return
	var up := 8.0
	if top_bar != null and is_instance_valid(top_bar) and top_bar.is_visible_in_tree():
		up = top_bar.get_global_rect().end.y + TOP_GAP
	var sb: StyleBox = _panel.get_theme_stylebox("panel")
	var frame := sb.get_minimum_size().y if sb != null else 0.0
	_detail.custom_minimum_size.y = maxf(_detail.custom_minimum_size.y, get_viewport_rect().size.y + _panel.offset_bottom - up - frame)


## 1.5 (need_card_lines; the designer: "split it into lines with the values on the left in red or green"):
## words with lines like "+12 : what people think of you" are drawn a line each, the value at the left,
## green or red, and the rest as they are; the card (describe) and a sheet (lines) alike.
static var _value_re: RegEx = null

static func value_of(line: String) -> PackedStringArray:
	if _value_re == null:
		_value_re = RegEx.create_from_string("^([+-]\\d+) : (.+)$")
	var m := _value_re.search(line)
	return PackedStringArray() if m == null else PackedStringArray([m.get_string(1), m.get_string(2)])


static func has_values(text: String) -> bool:
	return Array(text.split("\n")).any(func(l): return not value_of(l).is_empty())


const VALUE_W := 48.0
static func _draw_lines(into: Container, text: String) -> void:
	for line in text.split("\n"):
		var v := value_of(line)
		if line == "":
			var gap := Control.new()
			gap.custom_minimum_size.y = 4
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			into.add_child(gap)
			continue
		if v.is_empty():
			var l := UI.label(line, 15, Palette.TEXT)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			into.add_child(l)
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.set_meta("value_line", v[0])
		var n := UI.label(v[0].replace("-", "−"), 17, Palette.GOOD if v[0].begins_with("+") else Palette.DANGER)
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		n.add_theme_font_override("font", UI.font(700))
		n.custom_minimum_size.x = VALUE_W
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(n)
		var w := UI.label(v[1], 15, Palette.TEXT)
		w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		w.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(w)
		into.add_child(h)


## The same lines on the sheet itself.
func lines(text: String) -> void:
	_flush_held()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	_draw_lines(box, text)
	_into().add_child(box)


## The sheet's parts the card hides while it is up (in the panel's order).
func _card_parts() -> Array:
	return [_title.get_parent(), _pinned, _scroll, _foot_line, _foot, _tabbar, close_button]


func _card_shown() -> void:
	if _detail.visible:
		if not _card_hid.is_empty():
			return
		# the sheet as it stands on the screen, before anything is hidden (its laid-out height: the
		# box's minimum now counts the card itself and the list's held height on top of each other)
		var h := _box.size.y
		if h <= 0.0:   # (never laid out yet: what it asks for, less the card)
			h = _box.get_combined_minimum_size().y - _detail.get_combined_minimum_size().y
		_card_scroll = _scroll.scroll_vertical
		for c in _card_parts():
			if c.visible:
				_card_hid.append(c)
				c.visible = false
		_detail.custom_minimum_size.y = h
		_card_fill()
		_card_tall()
	else:
		_detail.custom_minimum_size.y = 0.0
		_detail_scroll.custom_minimum_size.y = 0.0
		for c in _card_hid:
			if is_instance_valid(c):
				c.visible = true
		var had := not _card_hid.is_empty()
		_card_hid.clear()
		if had:
			_scroll.scroll_vertical = _card_scroll
			_put_scroll_back.call_deferred(_card_scroll)   # (the list's range comes back a frame late)


func _put_scroll_back(v: int) -> void:
	if not _detail.visible and is_instance_valid(_scroll):
		_scroll.scroll_vertical = v


## The words' scroller takes what the card's height leaves after its head and its bar.
func _card_fill() -> void:
	var dbox: VBoxContainer = _detail_scroll.get_parent()
	var gap := float(dbox.get_theme_constant("separation"))
	var dsb: StyleBox = _detail.get_theme_stylebox("panel")
	var frame: float = dsb.get_margin(SIDE_TOP) + dsb.get_margin(SIDE_BOTTOM) if dsb != null else 16.0
	var w: float = maxf(120.0, (_box.size.x if _box.size.x > 0.0 else get_viewport_rect().size.x - 40.0) - 16.0)
	var head: float = label_height(_detail_title, w - (_detail_icon.custom_minimum_size.x + 8.0 if _detail_icon.visible else 0.0))
	if _detail_icon.visible:
		head = maxf(head, _detail_icon.custom_minimum_size.y)
	# (a little under: the words' scroller fills the rest, and a head measured short never makes the sheet taller)
	_detail_scroll.custom_minimum_size.y = maxf(24.0, _detail.custom_minimum_size.y - frame - head - CARD_CLOSE_H - 2.0 * gap - 8.0)


## A line with a "−" and a "+" at its end (the Trade sheet: how many of an item are on the
## table). Either button can be disabled when there's nothing more to add or take back.
var next_icon: Texture2D = null   # set before counter() or action(): the row's picture (cleared once used, and by open())


## 0.62 (playtest: "When I'm adding items to trade, the sheet sometimes still bounces around a bit
## making it difficult to tap things. Holding down the button next to items in trade should
## offer/ask all of them"): with `count` (0 or more), how many are on the table is a number of its
## own between − and +, a fixed width, so a tap changes no words on the row and the row never
## changes its height (the label had " · offering 3" added, and wrapped to a second or third line
## on a long name: every row under it moved). `minus_all` and `plus_all`, held: all of it.
## A counter's row is at least COUNTER_H tall whatever its words, the buttons centred on it.
const COUNTER_H := 48.0

func counter(text: String, minus_on: bool, plus_on: bool, minus: Callable, plus: Callable, colour := Palette.TEXT, count := -1, minus_all := Callable(), plus_all := Callable()) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.custom_minimum_size.y = COUNTER_H
	if next_icon != null:
		h.add_child(_icon(next_icon))
		next_icon = null
	var l := UI.label(text, 14, colour)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	var specs := [["−", minus, minus_on, minus_all], ["+", plus, plus_on, plus_all]]
	for i in specs.size():
		var spec: Array = specs[i]
		var b := UI.button(spec[0], Callable(), 52)
		b.custom_minimum_size.y = 44
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.disabled = not spec[2]
		var act: Callable = spec[1]
		var all: Callable = spec[3]
		if all.is_valid():
			UI.long_press(b, all)
			b.pressed.connect(func():
				if not UI.was_long(b):
					act.call())
		else:
			b.pressed.connect(act)
		h.add_child(b)
		if i == 0 and count >= 0:
			var n := UI.label(str(count) if count > 0 else "", 15, Palette.GOOD)
			n.add_theme_font_override("font", UI.font(700))
			n.autowrap_mode = TextServer.AUTOWRAP_OFF
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			n.custom_minimum_size.x = 30
			n.set_meta("count", count)
			h.add_child(n)
	_into().add_child(h)
	return h


## 0.87 (playtest: "Trade screen with Bree in hearthfold is super laggy"): a counter row put right
## where it stands (its words, colour, count and which of − and + may be pressed), so one tap
## needn't build every row of a long list again.
func set_counter(h: HBoxContainer, text: String, minus_on: bool, plus_on: bool, colour := Palette.TEXT, count := -1) -> void:
	if h == null or not is_instance_valid(h) or h.is_queued_for_deletion():
		return
	var words_done := false
	for c in h.get_children():
		if c is Label and c.has_meta("count"):
			c.text = str(count) if count > 0 else ""
			c.set_meta("count", count)
		elif c is Label and not words_done:
			c.text = text
			c.add_theme_color_override("font_color", colour)
			words_done = true
		elif c is Button and c.text == "−":
			c.disabled = not minus_on
		elif c is Button and c.text == "+":
			c.disabled = not plus_on


## 0.87: the pinned rows drawn again by `draw` (what pin(true) .. pin(false) put there), the list
## below left as it is.
func repin(draw: Callable) -> void:
	_flush_held()
	for c in _pinned.get_children():
		c.visible = false
		_pinned.remove_child(c)
		c.queue_free()
	pin(true)
	draw.call()
	pin(false)
	_flush_held()


## A line with a button at its end (pack rows: "Berries x6 · fresh  [Store]").
func row(text: String, button_text: String, act: Callable, colour := Palette.TEXT, long_act := Callable(), icon: Texture2D = null) -> Button:
	var b: Button = null   # (0.62.1: returned, so a caller can grey it)
	var h := HBoxContainer.new()
	h.set_meta("listed", true)   # 1.5 (sheet_layout)
	var thumb := next_thumb
	next_thumb = {}
	if not thumb.is_empty():   # 0.65: a piece of gear as the gear strip draws it (its grade's glow, armour and warmth marks)
		if thumb.has("page") and next_info.is_valid():   # 1.5 (item_screen): the picture opens the same page as the words
			thumb["page"] = next_info
		var t: Button = _thumb(thumb)   # (its card, as the strip's: the exact numbers first, then what it is)
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var tt := String(thumb.get("title", ""))
		var tb := String(thumb.get("body", ""))
		var tx: Texture2D = thumb.get("tex", null)
		_tap_to(t, thumb.page if thumb.has("page") else func(): describe(tt, tb, tx))   # (a touch that isn't a click reaches it as an icon's does)
		h.add_child(t)
	elif icon != null:
		h.add_child(_icon(icon))
	var l := UI.label(text, 14, colour)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if next_balance.is_empty():
		h.add_child(l)
	else:   # 0.62: a tiny bar under the words (Talk's people: how well each thinks of you)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 2)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		words.mouse_filter = Control.MOUSE_FILTER_PASS
		words.add_child(l)
		var tiny := Balance.new()
		tiny.v = float(next_balance[0])
		tiny.colour = next_balance[1]
		tiny.marks = next_balance[2] if next_balance.size() > 2 else []
		tiny.custom_minimum_size = Vector2(TINY_BAR_W, 14)
		tiny.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		tiny.set_meta("regard_bar", tiny.v)
		var ties: Array = next_balance[3] if next_balance.size() > 3 else []
		if ties.is_empty():
			words.add_child(tiny)
		else:   # 1.7 (ties_on_about): what they are to you, a picture and a word each, after the bar
			var line := _flow(10)
			line.mouse_filter = Control.MOUSE_FILTER_PASS
			tiny.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(tiny)
			for c in ties:
				line.add_child(Rows.chip(c))
			words.add_child(line)
		h.add_child(words)
		next_balance = []
	var row_chips := next_chips   # 0.68: chips after the words (the pouch's [coin] 43/60)
	next_chips = []
	if not row_chips.is_empty():
		var cl := HBoxContainer.new()
		cl.add_theme_constant_override("separation", 8)
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for c in row_chips:
			cl.add_child(Rows.chip(c))
		cl.set_meta("row_chips", true)
		h.add_child(cl)
	if next_info.is_valid():  # 0.27: hold the words (not the button) to read about the thing
		# 0.43 (playtest: "need to be able to tap items in my inventory and get a popup with a
		# description"): a tap on the words or the picture opens the card (a hold still does);
		# the button at the end keeps its own tap (store, take, drop) and its hold (how many).
		var info := next_info
		next_info = Callable()
		_tap_to(l, info)
		if icon != null and thumb.is_empty():
			_tap_to(h.get_child(0), info)
	var extra := next_extra
	next_extra = {}
	if not extra.is_empty():   # 0.65: a second button before the row's own (the Pack's Equip / Unequip)
		var eb := UI.button(String(extra.text), Callable(), 76)
		eb.custom_minimum_size.y = 44
		eb.disabled = not bool(extra.get("enabled", true))
		var eact: Callable = extra.get("act", Callable())
		eb.pressed.connect(func():
			if eact.is_valid():
				eact.call())
		eb.set_meta("extra", String(extra.text))
		h.add_child(eb)
	if button_text != "":
		b = UI.button(button_text, Callable(), 76)
		b.custom_minimum_size.y = 44
		if long_act.is_valid():
			UI.long_press(b, long_act)
			b.pressed.connect(func():
				if not UI.was_long(b):
					act.call())
		else:
			b.pressed.connect(act)
		if next_nav:
			style_nav(b)
		h.add_child(b)
	next_nav = false
	_into().add_child(h)
	return b


var next_info := Callable()   # set before row(): what a tap on the row's words or picture shows (cleared once used)
var next_thumb: Dictionary = {}   # 0.65: set before row(): a thing (as icon rows take one) drawn as its thumb in place of the icon (cleared once used)
var next_extra: Dictionary = {}   # 0.65: set before row(): {text, act, enabled}: a button before the row's own (cleared once used)
var next_chips: Array = []   # 0.68: set before row(): chips (view/rows.gd) after its words (cleared once used, and by open())
var next_balance: Array = []   # 0.62: set before row(): [v -1..1, colour, marks]: a tiny balance bar under its words, and chips after it (cleared once used, and by open())
const TINY_BAR_W := 96.0
var next_nav := false         # 0.51.1: set before row(): its button opens a page ("Talk", "Story"), drawn as nav() draws one


## 0.51.1 (playtest: "Sometimes when I'm in the Do menu I'm not sure if I'm doing something or
## navigating somewhere"): a button that opens another page rather than doing a thing. The
## ones that do are honeyed wood, standing proud; one that goes somewhere is parchment, flat,
## with a › at its right end.
func nav(text: String, sub: String, enabled: bool, act: Callable, more := "", icon: Texture2D = null) -> Button:
	var b := action(text, sub, enabled, act, more, icon)
	style_nav(b)
	return b


static func style_nav(b: Button) -> void:
	b.set_meta("nav", true)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Palette.HEARTH if state == "pressed" else (Palette.PANEL_HI if state == "disabled" else Palette.PANEL)
		sb.border_color = Palette.BUTTON_BORDER if state != "disabled" else Palette.BORDER
		sb.set_border_width_all(2)   # flat: no proud bottom edge
		sb.set_corner_radius_all(4)
		sb.set_content_margin_all(8)
		sb.content_margin_right = 8 + NavArrow.W
		sb.anti_aliasing = false
		b.add_theme_stylebox_override(state, sb)
	b.add_child(NavArrow.new())
	if b.has_meta("compact"):   # 1.6: and a compact row's chips
		for c in b.get_children():
			if c is HBoxContainer:
				c.offset_right = -(14 + NavArrow.W)
	if b.has_meta("inside"):   # 0.82: lines inside it stop short of the arrow
		for c in b.get_children():
			if c is VBoxContainer:
				c.offset_right = -(14 + NavArrow.W)


## The › at the right end of a button that goes somewhere (0.51.1).
class NavArrow extends Control:
	const Palette := preload("res://view/palette.gd")
	const W := 22.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)   # the button's whole height, however it's sized
		offset_left = -W
		offset_right = 0
		resized.connect(queue_redraw)
		var b := get_parent() as Button
		if b != null:
			b.button_down.connect(queue_redraw)
			b.button_up.connect(queue_redraw)

	func _draw() -> void:
		var b := get_parent() as Button
		var c: Color = Palette.MUTED if b != null and b.disabled else (Palette.PANEL if b != null and b.button_pressed else Palette.TEXT)
		var mid := size.y * 0.5
		var x := W * 0.5 - 2.0
		draw_polyline(PackedVector2Array([Vector2(x - 3, mid - 7), Vector2(x + 4, mid), Vector2(x - 3, mid + 7)]), c, 3.0)


## 0.43 (playtest: "add small icons inside the existing buttons to the left of the text so
## it's easier to find things"): a picture inside a button, left of its words, at most
## BUTTON_ICON px (a 16 px glyph or figure doubled, an item icon or a building shrunk to
## it), drawn without smoothing and faded with the button when it's greyed. The texture
## given is kept as the button's meta "icon_of" (what the checks look at).
const BUTTON_ICON := 32

static func button_icon(b: Button, tex: Texture2D) -> void:
	b.set_meta("icon_of", tex)
	b.theme_type_variation = UI.ICON_LEFT
	var ts := tex.get_size()
	var m := maxf(ts.x, ts.y)
	if m * 2.0 <= BUTTON_ICON:   # small: doubled by whole pixels, once
		var key := "%d:x2" % tex.get_instance_id()
		if not _scaled.has(key):
			var img := tex.get_image()
			img.resize(int(ts.x) * 2, int(ts.y) * 2, Image.INTERPOLATE_NEAREST)
			_scaled[key] = ImageTexture.create_from_image(img)
		tex = _scaled[key]
	b.icon = tex
	b.expand_icon = false
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# 1.3.2 (tall_icons; the designer: "The "Study the watchtower" button is taller than usual because of the
	# watchtower icon's height"): a button only limits a picture's width, so a tall one is given less of it
	var full := tex.get_size()
	b.add_theme_constant_override("icon_max_width", maxi(1, mini(BUTTON_ICON, int(full.x * minf(1.0, BUTTON_ICON / full.y)))))
	b.add_theme_constant_override("h_separation", 8)
	b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.4))


## 1.6 (icons_in): a tab's picture without the clear ground round it (the oxcart, drawn three tiles long on a square,
## was a speck beside the others).
static func _snug(tex: Texture2D) -> Texture2D:
	var key := "%d:snug" % tex.get_instance_id()
	if not _scaled.has(key):
		var img := tex.get_image()
		var used := img.get_used_rect() if img != null and not img.is_compressed() else Rect2i()
		if used.size.x > 0 and (used.size.x * 4 <= img.get_width() * 3 or used.size.x * 2 <= BUTTON_ICON):
			img = img.get_region(used)
			if maxi(used.size.x, used.size.y) * 2 <= BUTTON_ICON:   # small: doubled by whole pixels, once (as button_icon)
				img.resize(used.size.x * 2, used.size.y * 2, Image.INTERPOLATE_NEAREST)
			tex = ImageTexture.create_from_image(img)
		_scaled[key] = tex
	return _scaled[key]


## A row's picture: an item icon (34 px) as it is, a 16 px figure at twice its size (0.39:
## it was drawn at 16, a speck beside the words), anything bigger than 48 shrunk to fit.
static var _scaled := {}

static func _icon(tex: Texture2D) -> TextureRect:
	var t := TextureRect.new()
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ts := tex.get_size()
	var m := maxf(ts.x, ts.y)
	if m > 48.0:
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.custom_minimum_size = Vector2(48, 48)
		return t
	var k := maxi(1, floori(34.0 / m))
	if k > 1:   # scaled once, by whole pixels, and kept
		var key := "%d:%d" % [tex.get_instance_id(), k]
		if not _scaled.has(key):
			var img := tex.get_image()
			img.resize(int(ts.x) * k, int(ts.y) * k, Image.INTERPOLATE_NEAREST)
			_scaled[key] = ImageTexture.create_from_image(img)
		tex = _scaled[key]
	t.texture = tex
	t.custom_minimum_size = Vector2(maxf(34.0, ts.x * k), maxf(34.0, ts.y * k))
	t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	return t



## A folded corner on a button that can be held for more (0.31+).
class DogEar extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 0.43: pinned by anchors to the top-right corner, so it follows the button however
		# it is sized (a position set once could miss a resize that came first).
		set_anchors_preset(Control.PRESET_TOP_RIGHT)
		offset_left = -12
		offset_right = 0
		offset_top = 0
		offset_bottom = 12

	func _draw() -> void:
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(12, 0), Vector2(12, 12)]), Color(0.23, 0.15, 0.09, 0.55))
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(0, 0.5), Vector2(11.5, 12), Vector2(12, 12)]), Color(1, 1, 1, 0.35))


# --- compact rows (0.65, playtest: "Our UI is A) very verbose. Wordy. B) lots of screen-wide
# buttons... I'm keen to use more visual indicators"): view/rows.gd builds the parts ----------

const Rows := preload("res://view/rows.gd")
const Switch := preload("res://view/switch.gd")   # 0.67.1


## A compact row: one button that says it all, [picture] "Craft club" "1hr" [chip][chip], with
## an optional small button at its right end. `spec`:
##   icon: Texture2D, words: "Craft club", time: "1hr", chips: [chip, ...] (view/rows.gd),
##   enabled: bool (default true), act: Callable, sub: why it can't be done, or what it does
##   (the held card; on a terse sheet a row that can't be done says why under it, briefly),
##   more: more for the card, title: the card's title (default words · time),
##   gist: a short line under the row (what's still needed), gist_colour,
##   side: {icon, text, act, enabled, body}: the small button (a hold shows `body`); with `switch`
##   true it is an on/off switch (view/switch.gd) standing at `on`, and `act` follows its press.
##   nav: true when a press opens a page and does nothing else: drawn as `nav` draws one (1.7).
## Holding the row shows its card, as `action` does; a row that can't be done waits for the end
## of its group on a terse sheet (`_held_back`) and a tap shows why. Returns the row's button.
func compact(spec: Dictionary) -> Button:
	if sifts_out("%s %s %s %s" % [spec.get("text", ""), spec.get("words", ""), spec.get("find", ""), spec.get("side", {}).get("text", "")]):
		var none := Button.new()   # (for the caller's own use of what it drew: never shown)
		none.queue_free()
		return none
	var enabled := bool(spec.get("enabled", true))
	var act: Callable = spec.get("act", Callable())
	var sub := String(spec.get("sub", ""))
	var more_words := String(spec.get("more", ""))
	var full := (sub + ("\n\n" + more_words if more_words != "" else "")).strip_edges()
	var gist := String(spec.get("gist", ""))
	var gist_colour: Color = spec.get("gist_colour", next_gist_colour)
	# 0.82 (the designer: "Text and info go INSIDE the button, not under it"): what used to be a line
	# under the row (a gist, why it can't be done, a short word on what it is) is the button's second
	# line (`note`); the whole of it is still the held card.
	var face := spec
	if spec.get("icon", null) == null:   # 0.91 (the designer: "every action button has an icon")
		face = spec.duplicate()
		face["icon"] = next_icon if next_icon != null else verb_icon(String(spec.get("words", spec.get("text", ""))))
	if not face.has("note"):
		face = face.duplicate()
		if gist != "":
			face["note"] = gist
			face["note_colour"] = Palette.WHY if gist_colour == Palette.DANGER else gist_colour
		elif not enabled and sub != "" and String(spec.get("why", "-")) != "":
			face["note"] = String(spec.get("why", short_why(sub)))
			face["note_colour"] = Palette.WHY
			face["note_why"] = true
		elif enabled and not terse and sub != "":
			face["note"] = short_why(sub)
			face["note_colour"] = Palette.NOTE
	var goes := bool(spec.get("nav", false))   # 1.7 (pages_look_like_pages)
	var b := Rows.compact_button(face, _row_room(not spec.get("side", {}).is_empty()) - (NavArrow.W if goes else 0))
	if goes:
		style_nav(b)
	if spec.has("find"):
		b.set_meta("find", String(spec.find))
	b.disabled = not enabled
	var title := String(spec.get("title", b.text))
	gist = ""
	sub = ""
	next_icon = null
	next_gist = ""
	var side: Dictionary = spec.get("side", {})
	if side.is_empty():
		var row := _terse_action(b, title, full, enabled, act, gist, gist_colour, sub) if terse else _plain_compact(b, title, full, enabled, act, gist, gist_colour, sub)
		return row
	# with a small button at its end: the two side by side, the lines under both
	# (0.66.1, playtest: "'Work on palisade' and the little [x] button aren't aligned, they should be
	# on the same row": the small button stands beside the row's button alone, not beside the
	# button and its lines, where it sat halfway down them)
	var holder := VBoxContainer.new()   # (what _terse_action fills: it adds b, or b and its lines, to _into())
	holder.add_theme_constant_override("separation", 1)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fold_stack.append([_fold, _pairs])
	_fold = holder
	_pairs = null
	var keep_terse := terse
	terse = true
	_terse_action(b, title, full, enabled, act, gist, gist_colour, sub)
	terse = keep_terse
	var was: Array = _fold_stack.pop_back()
	_fold = was[0]
	_pairs = was[1]
	var held := not enabled   # 0.91: on any sheet, not only a terse one
	if not enabled:   # _terse_action held the row back: take it into the holder instead
		var p: Array = _held_back.pop_back()
		holder.add_child(p[0])
	var line := HBoxContainer.new()   # the row's button and the small one
	line.add_theme_constant_override("separation", 6)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bp := b.get_parent()
	var at := b.get_index()
	bp.remove_child(b)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(b)
	var sb: Button
	if bool(side.get("switch", false)):   # 0.67.1: an on/off switch (view/switch.gd), not a button
		sb = Switch.new()
		sb.text = String(side.get("text", ""))
		sb.set_pressed_no_signal(bool(side.get("on", false)))
	else:
		sb = Rows.side_button(side.get("icon", null), String(side.get("text", "")))
	sb.disabled = not bool(side.get("enabled", true))
	sb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sact: Callable = side.get("act", Callable())
	var sbody := String(side.get("body", ""))
	if sbody != "":
		var wsb: WeakRef = weakref(sb)
		UI.long_press(sb, func(): describe(String(side.get("title", title)), sbody, null, wsb.get_ref()))
	sb.pressed.connect(func():
		if not UI.was_long(sb) and sact.is_valid():
			sact.call())
	line.add_child(sb)
	line.set_meta("compact_line", b.text)
	bp.add_child(line)
	bp.move_child(line, at)
	if held:
		_held_back.append([holder, _into()])
	else:
		_into().add_child(holder)
	return b

var _fold_stack: Array = []


## 0.65 (phase 2): the width a compact row has (the list's, else the screen's less the sheet's
## margins), less a side button's when it has one.
func _row_room(side: bool) -> float:
	var w := _rows.size.x if _rows != null and _rows.size.x > 120.0 else get_viewport_rect().size.x - 64.0
	if _pairs != null or _in_grid():   # 0.82: two to a line (1.3: and a grid's cells)
		w = (w - 6.0) / 2.0
	return w - (Rows.SIDE + 6.0 if side else 0.0)


## A compact row on a sheet that isn't terse: as `action` has it, its words under it (cut to
## SUB_SHORT, all of them in the card a hold shows), where it was put whether or not it can be done.
func _plain_compact(b: Button, title: String, full: String, enabled: bool, act: Callable, gist: String, gist_colour: Color, sub: String) -> Button:
	var cut := sub.length() > SUB_SHORT
	if full != "":
		var wb: WeakRef = weakref(b)
		if enabled:
			UI.long_press(b, func(): describe(title, full, null, wb.get_ref()))
		else:
			_tap_to(b, func(): describe(title, full, null, wb.get_ref()))
		b.add_child(DogEar.new())
	b.pressed.connect(func():
		if not UI.was_long(b) and act.is_valid():
			act.call())
	if enabled:
		_into().add_child(b)
	else:   # 0.91: a row that can't be done waits for a red fold (_flush_held)
		_held_back.append([b, _into()])
	# 0.91 (the designer: "no text under buttons"): compact() puts its words in the button (`note`);
	# a gist or sub still given here goes inside it too, never under it
	var lines := []
	if gist != "":
		lines.append([gist, Palette.WHY if gist_colour == Palette.DANGER else gist_colour])
	if sub != "":
		lines.append([(sub.left(SUB_SHORT).rstrip(" ,;:") + "…") if cut else sub, Palette.NOTE if enabled else Palette.WHY])
	if not lines.is_empty():
		inside(b, lines)
	return b


## A need's bar, as the top bar draws it, with its number at the end: [picture] Rest ▬▬▬ 90/100.
## A tap (or a hold) shows `body`.
## 1.3.2: `shown`, when given, is what it says after the bar in place of the number ("1 hr 20 left").
func bar_row(icon: Texture2D, title: String, value: float, most: float, colour: Color, body := "", shown := "") -> void:
	_flush_held()
	var h := Rows.bar_line(icon, title, value, most, colour, shown)
	if body != "":
		_tap_to(h, func(): describe("%s · %d/%d" % [title, roundi(value), roundi(most)], body))
	else:
		h.mouse_filter = Control.MOUSE_FILTER_PASS
	_into().add_child(h)


## 0.84: whether a line of chips fits on one line of the sheet (chip_line's gap of 10 between them).
func chips_fit(chips_list: Array) -> bool:
	var w := 0.0
	for c in chips_list:
		w += Rows.chip_width(c) + 10.0
	return w - 10.0 <= _row_room(false)


## Chips on a line of their own (a row's stats where there is no button): [icon]12 [icon]−3.
## 1.5 (kept_icons_open): a chip with an `act` is a small button, a thumb tall.
static func _chip_button(c: Dictionary) -> Button:
	var b := UI.button("", c.act)
	var face := Rows.chip(c)
	face.set_anchors_preset(Control.PRESET_FULL_RECT)
	face.offset_left = 6
	face.alignment = BoxContainer.ALIGNMENT_BEGIN
	b.add_child(face)
	b.custom_minimum_size = Vector2(maxf(CHIP_TAP, face.get_combined_minimum_size().x + 14.0), CHIP_TAP)
	b.set_meta("chip_button", String(c.get("key", "")))
	return b

const CHIP_TAP := 44.0

func chip_line(chips_list: Array) -> void:
	_flush_held()
	var f := _flow(10)
	for c in chips_list:
		var chip: Control = _chip_button(c) if c.has("act") else Rows.chip(c)
		if c.has("find"):   # 1.6 (kept_filter): what the filter finds it by
			chip.set_meta("find", String(c.find))
			f.set_meta("sift_chips", true)
		f.add_child(chip)
	f.custom_minimum_size.y = 28
	_into().add_child(f)
