extends Control
## The menu over the map: the world and its save, export/import, the rest of the game's
## screens. 0.46 (playtest: "Remove 'lately' from the main menu and make sure the main menu
## fits on one screen"): no event log, the world in one line (a tap on it shows the save
## and the data), short messages; everything fits a phone's screen without scrolling.
## The game's controller (main.gd) does the work; this only shows and asks.

signal closed
signal export_pressed
signal import_pressed
signal obituaries_pressed
signal fights_pressed       # 0.43: every fight, who did what
signal faith_pressed        # 0.97: your god, favour, and every change to it
signal story_pressed        # the player character's story
signal history_pressed      # the history of the player's line and village
signal new_character_pressed
signal leave_home_pressed   # 0.79: on a world of maps (sim/systems/atlas.gd)
signal try_pressed          # 0.98 (npe_switch): "Try as a new player" (main.gd, sim/save/trial.gd)
signal back_pressed         # 0.98: "Back to my world", shown only while a trial is played
signal help_pressed          # how things work (0.12)
signal character_pressed     # your attributes, health and what you carry (0.29)
signal skills_pressed        # what you can do (0.12)
signal credits_pressed       # whose work this is (0.13)
signal changes_pressed       # 0.61: what changed, release by release (view/changes_screen.gd)
signal perf_log_toggled(on: bool)   # 0.79: the Performance log (view/perf_log.gd), off unless turned on
signal speed_test_toggled   # 0.79.2: a speed test switched (PerfLog.tests)
signal pc_green_toggled(on: bool)   # 0.91: the player's name drawn green (ScreenSettings)
signal almanac_pressed       # what has been come across (0.28)
signal news_pressed          # 0.38: what you've heard, and prices
var arena_button: Button   # 0.66 (0.99: no longer made: the menu has no Arena)
var news_button: Button
var faith_button: Button   # 0.97 (the designer: "a religion log in the main menu"); 0.99: the You card's fourth cell, where the Arena was
signal arena_pressed        # 0.66: practice fights (view/arena_view.gd)
signal lead_pressed         # groups (slice 6): the sheet of a group the player belongs to (not a trip's band)

const Palette := preload("res://view/palette.gd")
const UI := preload("res://view/ui_theme.gd")
const Sound := preload("res://view/sound.gd")
const PerfLog := preload("res://view/perf_log.gd")
const ScreenSettings := preload("res://view/screen_settings.gd")   # 0.91
const Pictures := preload("res://view/pictures.gd")   # 0.82: a picture on every button

var story_button: Button    # its text names the player character: see name_story()
var _home_card_head: Label  # 0.51: the village card's heading names the player's village: see name_home()
var lead_button: Button     # the group's name, shown only while the player is in one: see name_lead()
var close_button: Button    # 1.3.2 (menu_close_low): across the foot of the screen
var settings_back: Button   # 1.3.2: beside it, on the Settings page
var version_label: Label    # 1.3 (version_on_settings): the build's version and kind, at the foot of Settings

## 1.3 (version_on_settings; the designer: "put the APK version/release on the settings sheet "1.2.2
## Public Release" "1.3 Playtesting" etc"): the version is the export's own (project.godot's
## application/config/version, which test_config holds to export_presets.cfg's version/name), the
## kind is the project setting `foreverhome/build/kind`: "Playtesting" as committed (the phone's
## builds, the checks, the editor), "Public Release" where a public build is made
## (scripts/build_apk.sh --public sets it for the APK; scripts/public_export.py writes it into the
## exported project.godot, so a build from the public source says it too).
const BUILD_KIND_SETTING := "foreverhome/build/kind"

static func build_words() -> String:
	var v := String(ProjectSettings.get_setting("application/config/version", ""))
	var kind := String(ProjectSettings.get_setting(BUILD_KIND_SETTING, "Playtesting"))
	return ("%s %s" % [v, kind]).strip_edges()
var _world_info: Label
var _data_info: Label
var _status: Label


func build(insets: Vector2, debug: bool) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make()
	var dim := ColorRect.new()
	dim.color = Palette.BG
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)  # also stops taps reaching the map
	# 0.24 (playtest: "main menu needs a visual overhaul"): the title's country drifting in a
	# banner with the game's name and where you are; under it the menu as cards by what
	# they're about, the day-to-day ones first; everything scrolls.
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	_banner = Banner.new()
	_banner.custom_minimum_size = Vector2(0, 112 + insets.x)   # 0.46: lower (was 150), so the menu fits a screen
	column.add_child(_banner)
	var over := MarginContainer.new()
	over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	over.add_theme_constant_override("margin_left", 16)
	over.add_theme_constant_override("margin_right", 12)
	over.add_theme_constant_override("margin_top", int(10 + insets.x))
	over.add_theme_constant_override("margin_bottom", 8)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(over)
	var head := VBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(head)
	var top := HBoxContainer.new()
	head.add_child(top)
	var title := UI.label("Foreverhome", 30, Palette.ON_MAP)
	title.add_theme_font_override("font", UI.font(700))
	title.add_theme_color_override("font_outline_color", Palette.OUTLINE)
	title.add_theme_constant_override("outline_size", 8)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	_where = UI.label("", 15, Palette.ON_MAP)
	_where.add_theme_color_override("font_outline_color", Palette.OUTLINE)
	_where.add_theme_constant_override("outline_size", 5)
	head.add_child(_where)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)   # (1.3.2: 10 each before Close took a row at the foot: the menu fits a screen)
	margin.add_theme_constant_override("margin_bottom", 6)
	scroll.add_child(margin)
	# 1.3.2 (menu_close_low; the designer: "move the main menu Close button down to the bottom and make it
	# full length across the bottom of the screen so it's easy both left and right handed"): as a sheet's,
	# under the list and out of its scrolling, on the Settings page too (it was at the banner's right)
	var foot := MarginContainer.new()
	foot.add_theme_constant_override("margin_left", 12)
	foot.add_theme_constant_override("margin_right", 12)
	foot.add_theme_constant_override("margin_top", 6)
	foot.add_theme_constant_override("margin_bottom", int(8 + insets.y))
	column.add_child(foot)
	close_button = UI.button("Close", func(): closed.emit())   # 0.42.1: "Close" everywhere
	# (the designer: "move it down next to Close": Settings' way back, the left half of the same row)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	foot.add_child(row)
	settings_back = pic(UI.button("Back to the menu", func(): show_settings(false)), "intent_flee")
	settings_back.visible = false
	for b in [settings_back, close_button]:
		b.custom_minimum_size = Vector2(0, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = 1.0
		b.clip_text = true
		row.add_child(b)
	var pages := VBoxContainer.new()   # 0.91: the menu, and the Settings page in its place when opened
	margin.add_child(pages)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	pages.add_child(body)
	_main_page = body

	# 0.69.1 (playtest: "offers that arrive while asleep land in the main menu"): a waiting offer is
	# answered from Talk (main's `_people_tabs`), no longer from here; 0.72.1 (playtest: "Move
	# petitions to Talk, not the main menu") a waiting petition likewise.

	story_button = pic(UI.button("Their story", func(): story_pressed.emit()), "story")
	lead_button = pic(UI.button("Your band", func(): lead_pressed.emit()), "band")
	# Here only while there is a group of the player's to open (0.79: companies are gone).
	lead_button.visible = false
	# 0.99 (menu_no_arena; the designer: "Drop the Arena button from "You" in the main menu and move
	# "Faith" where it was"): Faith has the You card's fourth cell, beside the story; the Arena has no
	# button (its screen stays in the code, unreached).
	faith_button = pic(UI.button("Faith", func(): faith_pressed.emit()), "god_quiet")
	body.add_child(_card("You", [pic(UI.button("Character", func(): character_pressed.emit()), "people"), pic(UI.button("Skills", func(): skills_pressed.emit()), "skills"), story_button, faith_button, lead_button], 2))
	news_button = pic(UI.button("News", func(): news_pressed.emit()), "news")
	# 0.99 (menu_leave_home; the designer: "Move "Leave home" from "the world" to [the Home card], we
	# have a free spot now Faith is moving"): its sixth cell, shown only while there is a home to leave.
	leave_home_button = pic(UI.button("Leave home", func(): leave_home_pressed.emit()), "intent_flee")   # 0.79
	# 0.69: three to a row, so the card keeps its two rows (the menu fits a screen, 0.46). 0.72
	# (playtest: "Move the almanac back down to the main section of the world... put it in the
	# homestead section, where Realm is right now"): the Almanac has Realm's place, and Realm is a
	# button on the map's screen, over Pack (hud.gd)
	var home_card := _card("Home", [news_button, pic(UI.button("History", func(): history_pressed.emit()), "history"), pic(UI.button("Almanac", func(): almanac_pressed.emit()), "almanac"),
			pic(UI.button("Obituaries", func(): obituaries_pressed.emit()), "grave"), pic(UI.button("Fights", func(): fights_pressed.emit()), "intent_aggressive"), leave_home_button], 3)
	_home_card_head = home_card.get_child(0).get_child(0)
	body.add_child(home_card)
	# The world: what it is, its save, and the two ways out of this life.
	var world_box := VBoxContainer.new()
	world_box.add_theme_constant_override("separation", 8)
	_world_info = UI.label("", 14, Palette.TEXT)
	_world_info.mouse_filter = Control.MOUSE_FILTER_PASS
	_world_info.gui_input.connect(func(ev: InputEvent):   # 0.46: the save and the data on a tap (or a hold)
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
			_data_info.visible = not _data_info.visible)
	# 0.67 put the Almanac beside the world's line; 0.72 moved it back to the village's card, so
	# the line has the card's width again.
	_world_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_world_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	world_box.add_child(_world_info)
	var world_grid := GridContainer.new()
	world_grid.columns = 2
	world_grid.add_theme_constant_override("h_separation", 8)
	world_grid.add_theme_constant_override("v_separation", 8)
	var lives := [pic(UI.button("New character", func(): new_character_pressed.emit()), "newcomer")]   # (0.80: "Skip 100 years" is gone: a new map is the fresh start)
	var saves := [pic(UI.button("Export world", func(): export_pressed.emit()), "export"), pic(UI.button("Import world", func(): import_pressed.emit()), "import")]
	for b in saves + lives:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		world_grid.add_child(b)
	leave_home_button.visible = false   # (made with the Home card above: 0.99)
	# 0.98 (npe_switch): a fresh first start with this world kept aside, and the way back from one
	try_button = pic(UI.button("Try as a new player", func(): try_pressed.emit()), "purpose")
	back_button = pic(UI.button("Back to my world", func(): back_pressed.emit()), "realm")
	for b in [try_button, back_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		world_grid.add_child(b)
	back_button.visible = false
	# 0.98 (wipe_removed; the designer's sideloaded builds showed it): no "Wipe world (debug)" on the
	# menu any more. A world is begun afresh from the new-world screens and the lands beyond the edge;
	# the wipe itself (Store.wipe, main._wipe) stays for the checks.
	world_box.add_child(world_grid)
	_status = UI.label("", 13, Palette.MUTED)
	_status.visible = false
	world_box.add_child(_status)
	_data_info = UI.label("", 11, Palette.MUTED)
	_data_info.visible = false
	world_box.add_child(_data_info)
	body.add_child(UI.panel("The world", world_box))
	# 0.67 (playtest): the cards run You, the village, The world, Settings ("Help and sound" became
	# Settings). 0.72: the Almanac is the village card's. 0.91 (the designer: "sound settings etc. move
	# into a Settings menu"): the last card is "Game": Help, Changelog, Credits and Settings, a page of
	# its own (sound, the name drawn green, the performance log and its speed tests)
	var help := pic(UI.button("Help", func(): help_pressed.emit()), "help")  # 0.29 (playtest): only Wipe world was red (0.98: gone)
	settings_button = pic(UI.button("Settings", func(): show_settings(true)), "settings")
	var how := _card("Game", [help, pic(UI.button("Changelog", func(): changes_pressed.emit()), "changelog"), pic(UI.button("Credits", func(): credits_pressed.emit()), "esteem"), settings_button], 2)
	body.add_child(how)
	var set_box := VBoxContainer.new()
	set_box.add_theme_constant_override("separation", 8)
	_settings_page = VBoxContainer.new()
	_settings_page.add_theme_constant_override("separation", 10)
	_settings_page.visible = false
	_settings_page.add_child(UI.panel("Settings", set_box))
	pages.add_child(_settings_page)
	visibility_changed.connect(func():
		if visible:
			show_settings(false))

	var words := func(what: String, on: bool) -> String: return "%s: %s" % [what, "on" if on else "off"]
	# 0.82 (the designer: "Music and effects settings: smaller buttons, as icons"): a square each, its
	# picture lit when on and faded and struck through when off (its words are the tooltip and meta
	# "sound"), on one row with the Performance log's switch
	var mb := SoundToggle.new("music", words.call("Music", Sound.is_music_on()), Sound.is_music_on())
	mb.pressed.connect(func():
		Sound.set_music(not Sound.is_music_on())
		mb.show_on(words.call("Music", Sound.is_music_on()), Sound.is_music_on()))
	var eb := SoundToggle.new("effects", words.call("Effects", Sound.is_effects_on()), Sound.is_effects_on())
	eb.pressed.connect(func():
		Sound.set_effects(not Sound.is_effects_on())
		eb.show_on(words.call("Effects", Sound.is_effects_on()), Sound.is_effects_on()))
	var sound := HBoxContainer.new()
	sound.add_theme_constant_override("separation", 8)
	sound.add_child(mb)
	sound.add_child(eb)
	var how_box: VBoxContainer = set_box
	how_box.add_child(sound)
	# 0.91 (the designer: "a toggle to draw the PC's name in green (the PC is hard to find at night)")
	var gb := UI.button(words.call("Your name in green", ScreenSettings.is_pc_green()), Callable())
	gb.pressed.connect(func():
		ScreenSettings.set_pc_green(not ScreenSettings.is_pc_green())
		gb.text = words.call("Your name in green", ScreenSettings.is_pc_green())
		pc_green_toggled.emit(ScreenSettings.is_pc_green()))
	gb.clip_text = true
	gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pic(gb, "people")
	gb.set_meta("pc_green", true)
	pc_green_button = gb
	how_box.add_child(gb)
	# 0.99 (hide_helmets; the designer: "so players can wear iron caps and get the benefits but still see their hair")
	var hb := UI.button(words.call("Hide your helmet", ScreenSettings.is_helmet_hidden()), Callable())
	hb.pressed.connect(func():
		ScreenSettings.set_helmet_hidden(not ScreenSettings.is_helmet_hidden())
		hb.text = words.call("Hide your helmet", ScreenSettings.is_helmet_hidden()))
	hb.clip_text = true
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pic(hb, "armour")
	hb.set_meta("hide_helmet", true)
	helmet_button = hb
	how_box.add_child(hb)
	# 1.2 (help_dreams; the designer: "a setting, on by default")
	var db := UI.button(words.call("Help dreams", ScreenSettings.is_help_dreams_on()), Callable())
	db.pressed.connect(func():
		ScreenSettings.set_help_dreams(not ScreenSettings.is_help_dreams_on())
		db.text = words.call("Help dreams", ScreenSettings.is_help_dreams_on()))
	db.clip_text = true
	db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pic(db, "help")
	db.set_meta("help_dreams", true)
	help_dreams_button = db
	how_box.add_child(db)
	# 0.79 (designer: "turn off the profiler, add it as a toggle in the main menu")
	var pb := UI.button(words.call("Performance log", PerfLog.is_on()), Callable())
	pb.pressed.connect(func():
		PerfLog.set_on(not PerfLog.is_on())
		pb.text = words.call("Performance log", PerfLog.is_on())
		perf_log_toggled.emit(PerfLog.is_on()))
	pb.clip_text = true
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pic(pb, "time")
	sound.add_child(pb)
	# 0.79.2 (designer: "jerky as hell in the village"): the speed tests, two to a row.
	var tg := GridContainer.new()
	tg.columns = 2
	tg.add_theme_constant_override("h_separation", 8)
	tg.add_theme_constant_override("v_separation", 8)
	for t in [["low_res", "Low-res"], ["no_lights", "Firelight"], ["no_fx", "Map effects"], ["no_idle_sleep", "Idle sleep"], ["real_lights", "Real lights"]]:
		var key: String = t[0]
		var label: String = t[1]
		var shown := func() -> bool: return PerfLog.test_on(key) if key in ["low_res", "real_lights"] else not PerfLog.test_on(key)
		var tb := UI.button(words.call(label, shown.call()), Callable())
		tb.pressed.connect(func():
			PerfLog.set_test(key, not PerfLog.test_on(key))
			tb.text = words.call(label, shown.call())
			speed_test_toggled.emit())
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.clip_text = true
		tg.add_child(tb)
	tg.visible = PerfLog.is_on()   # (only with the log on: the menu fits the screen without them)
	pb.pressed.connect(func(): tg.visible = PerfLog.is_on())
	how_box.add_child(tg)
	version_label = UI.label(build_words(), 13, Palette.MUTED)   # 1.3 (version_on_settings)
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	version_label.set_meta("version", true)
	how_box.add_child(version_label)
	# 0.42.1 (playtest: "I can see a scroll bar on the right but scrolling doesn't work"): as in
	# the sheets (0.16), a button or a card swallowed the touch, so a drag never reached the
	# scroller. Everything in the list passes it on; presses are ignored while it's dragged.
	_scroll = scroll
	for c in margin.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.scroll_started.connect(func(): _block_presses(true))
	scroll.scroll_ended.connect(func(): _block_presses.call_deferred(false))


var _banner: Banner
var _where: Label
var _scroll: ScrollContainer
var _main_page: VBoxContainer
var _settings_page: VBoxContainer
var settings_button: Button   # 0.91
var pc_green_button: Button   # 0.91
var help_dreams_button: Button   # 1.2
var helmet_button: Button   # 0.99


## 0.91: the Settings page in the menu's place (true), or the menu again (false). The menu opens on itself.
func show_settings(on: bool) -> void:
	if _settings_page == null:
		return
	_settings_page.visible = on
	settings_back.visible = on
	_main_page.visible = not on
	if _scroll != null:
		_scroll.scroll_vertical = 0


func settings_shown() -> bool:
	return _settings_page != null and _settings_page.visible


func _block_presses(on: bool) -> void:
	for b in _scroll.find_children("*", "BaseButton", true, false):
		b.set_block_signals(on)
		if on and b.toggle_mode == false:
			b.release_focus()


## A card of buttons under a heading, in columns of equal width.
func _card(heading: String, buttons: Array, columns: int) -> PanelContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for b in buttons:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		grid.add_child(b)
	return UI.panel(heading, grid)


## 0.82 (the designer: "The main menu's buttons all get icons too"): a picture left of the words,
## the words a size smaller so three to a row still read whole. Meta "menu_icon": its id (the checks).
const ICON_PX := 22

## 0.99 (menu_help_centred; the designer: "In the Game section, "Help" text on the help button isn't
## centered... might need to apply that to other buttons as well"): Godot centres a button's words in
## what its icon leaves, so a short word sat right of the middle. The picture is now a child of the
## button, at its left, and the words are centred on the whole button, kept clear of the picture
## (`_lay_out`, on every resize and redraw); words too long for that move right, then a size smaller
## (to `SMALLEST_PX`), as "Leave home" in a three-wide card needs. Meta "menu_pic": the picture.
const SMALLEST_PX := 11
const PIC_GAP := 5
## 1.2 (menu_icons_right; the designer: "the main menu's icons sit slightly further right"): the picture
## this far in past the button's own left margin (the words keep clear of it as before). Mockups at 0,
## 4, 8, and 12 px; the middle one built. A var so the mockup check can draw the others.
static var icon_inset := 8

static func pic(b: Button, id: String) -> Button:
	var tex := Pictures.stat(id)
	if tex == null:
		return b
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.size = Vector2(ICON_PX, ICON_PX)
	b.add_child(tr)
	b.set_meta("menu_pic", tr)
	b.add_theme_font_size_override("font_size", UI.px(14))
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.set_meta("menu_icon", id)
	b.resized.connect(func(): _lay_out(b))
	b.draw.connect(func(): _lay_out(b))
	return b


## The picture's texture (the Faith button changes it with the player's god).
static func set_pic(b: Button, tex: Texture2D) -> void:
	var tr = b.get_meta("menu_pic", null)
	if tr != null and tex != null:
		(tr as TextureRect).texture = tex


static func _lay_out(b: Button) -> void:
	if not b.has_meta("menu_pic") or b.size.x <= 0.0:
		return
	var tr: TextureRect = b.get_meta("menu_pic")
	if not b.has_meta("menu_m0"):   # (the theme's own margins, read before they are overridden)
		var base: StyleBox = b.get_theme_stylebox("normal")
		b.set_meta("menu_m0", Vector2(base.get_margin(SIDE_LEFT), base.get_margin(SIDE_RIGHT)) if base != null else Vector2(6, 6))
	var m0: Vector2 = b.get_meta("menu_m0")
	var l0: float = m0.x
	var r0: float = m0.y
	tr.position = Vector2(l0 + icon_inset, roundf((b.size.y - ICON_PX) * 0.5))
	var clear: float = l0 + icon_inset + ICON_PX + PIC_GAP   # where words may begin
	var font: Font = b.get_theme_font("font")
	var px := UI.px(14)
	var tw: float = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	while tw > b.size.x - clear - r0 and px > UI.px(SMALLEST_PX):
		px -= 1
		tw = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	# centred on the button when that keeps clear of the picture; else just right of it
	var right: float = clampf(b.size.x - clear - tw, r0, clear)
	var key := "%d|%d|%d" % [px, int(clear), int(right)]
	if String(b.get_meta("menu_laid", "")) == key:
		return
	b.set_meta("menu_laid", key)
	b.add_theme_font_size_override("font_size", px)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var sb: StyleBox = b.get_theme_stylebox(st)
		if sb == null:
			continue
		if not b.has_meta("menu_style_" + st):
			sb = sb.duplicate()
			b.set_meta("menu_style_" + st, sb)
			b.add_theme_stylebox_override(st, sb)
		else:
			sb = b.get_meta("menu_style_" + st)
		sb.content_margin_left = clear
		sb.content_margin_right = right


## The words under the name in the banner: who, when and where.
func show_where(text: String) -> void:
	_where.text = text


## 0.82: a sound switch: a square button showing its picture, lit when on; off, faded with a line
## struck through it. `text` stays empty (the picture says it); the words are its tooltip.
class SoundToggle extends Button:
	const Pictures := preload("res://view/pictures.gd")
	const Palette := preload("res://view/palette.gd")
	var on := true
	var _strike: Control

	func _init(id: String, words: String, is_on: bool) -> void:
		custom_minimum_size = Vector2(48, 48)
		focus_mode = Control.FOCUS_NONE
		icon = Pictures.stat(id)
		expand_icon = true
		icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_theme_constant_override("icon_max_width", 30)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		set_meta("sound", id)
		_strike = Strike.new()
		add_child(_strike)
		show_on(words, is_on)

	func show_on(words: String, is_on: bool) -> void:
		on = is_on
		tooltip_text = words
		set_meta("words", words)
		add_theme_color_override("icon_normal_color", Color(1, 1, 1, 1.0 if on else 0.35))
		add_theme_color_override("icon_hover_color", Color(1, 1, 1, 1.0 if on else 0.35))
		add_theme_color_override("icon_pressed_color", Color(1, 1, 1, 1.0 if on else 0.35))
		add_theme_color_override("icon_focus_color", Color(1, 1, 1, 1.0 if on else 0.35))
		_strike.visible = not on

	class Strike extends Control:
		const Palette := preload("res://view/palette.gd")

		func _ready() -> void:
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		func _draw() -> void:
			draw_line(Vector2(10, size.y - 10), Vector2(size.x - 10, 10), Palette.TEXT, 3.0, true)


## The title's country (ansimuz's "Country Side", as on the title screen), drifting in a
## strip, darkening toward the foot so the words on it read.
class Banner extends Control:
	var _back: Texture2D
	var _forest: Texture2D
	var _t := 0.0

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true
		_back = load("res://art/title/country-platform-back.png")
		_forest = load("res://art/title/country-platform-forest.png")

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var s := 2.0
		for layer in [[_back, 2.0, 206.0], [_forest, 6.0, 150.0]]:
			var tex: Texture2D = layer[0]
			var w := tex.get_width() * s
			var h := tex.get_height() * s
			var x := -fposmod(_t * float(layer[1]) * s, w)
			while x < size.x:
				draw_texture_rect(tex, Rect2(roundf(x), size.y - h + float(layer[2]), w, h), false)
				x += w
		for i in 24:  # a shade rising from the foot
			var a := 0.5 * (1.0 - float(i) / 24.0)
			draw_rect(Rect2(0, size.y - (i + 1) * 3.0, size.x, 3.0), Color(0.12, 0.08, 0.06, a * 0.55))
		draw_rect(Rect2(0, size.y - 3.0, size.x, 3.0), Palette.BUTTON_BORDER)


func show_info(world_text: String, data_text: String) -> void:
	_world_info.text = world_text
	_data_info.text = data_text


## Names the story button after the player character ("Wren's story").
func name_story(pc_name: String) -> void:
	story_button.text = "%s's story" % pc_name


## 0.51: the village card is headed with the player's village's name ("Home" with none).
var leave_home_button: Button   # 0.79


## 0.79: Leave home, shown on a world of maps while the player has a home.
var try_button: Button    # 0.98
var back_button: Button   # 0.98


## 0.98 (npe_switch): a trial start is being played: "Back to my world" shows.
func show_trial(on: bool) -> void:
	if back_button != null:
		back_button.visible = on


func show_leave_home(on: bool) -> void:
	if leave_home_button != null:
		leave_home_button.visible = on


func name_home(village: String) -> void:
	_home_card_head.text = village if village != "" else "Home"


## 0.38: "News (3)" when there is word the player hasn't looked at.
func name_news(unread: int) -> void:
	news_button.text = "News" if unread <= 0 else "News (%d)" % unread
	news_button.add_theme_color_override("font_color", Palette.HEARTH if unread > 0 else Palette.TEXT)


## 0.97: the Faith button wears the player's god's picture (the Quiet's with none).
func name_faith(god: String) -> void:
	var tex := Pictures.stat("god_" + (god if god != "" else "quiet"))
	if tex != null and faith_button != null:
		set_pic(faith_button, tex)


## Names the lead button after the group the player belongs to; "" hides it.
func name_lead(group_name: String) -> void:
	lead_button.text = group_name
	lead_button.visible = group_name != ""


func say(msg: String, colour: Color) -> void:
	_status.text = msg
	_status.visible = msg != ""
	_status.add_theme_color_override("font_color", colour)
