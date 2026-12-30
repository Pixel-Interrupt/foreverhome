extends RefCounted
## 0.91 (the designer: "Add a toggle there to draw the PC's name in green (the PC is hard to find at
## night)"): settings of the screen that aren't sound or the performance log. The choice is the
## screen's, not the world's: kept in user://settings.cfg beside the sound's (section "view"), as
## view/sound.gd and view/perf_log.gd keep theirs. `settings_path` is for the checks.
## MapView.name_colour reads `pc_green` (a bool: no cost on a frame).

static var settings_path := "user://settings.cfg"
static var pc_green := true   # 0.99 (green_name_default; the designer: "on by default for new players"): on until turned off
## 0.99 (hide_helmets; the designer: "Give the option to hide helmets in settings so players can wear
## iron caps and get the benefits but still see their hair"): the player's own head gear not drawn
## (view/dress.gd leaves the head slot out of the player's dress; what it does in a fight is unchanged).
## The player's alone: everyone else is drawn in what they wear. Off unless turned on.
static var hide_helmet := false
## 1.2 (help_dreams; the designer: "a setting, on by default"): after a night's sleep, now and then, a
## page about something just met (sim/systems/help_dreams.gd; main's `_help_dream`). On until turned off.
static var help_dreams := true
## 1.5 (pen_numbers_setting; the designer: "either always show the pen number or only show when over-grazed
## (red)"): the pasture mark in a pen's middle, always (as it was), or only while the pen is over its pasture.
static var pen_numbers := true
static var _loaded := false


static func load_setting() -> void:
	var cfg := ConfigFile.new()
	var ok := cfg.load(settings_path) == OK
	pc_green = bool(cfg.get_value("view", "pc_name_green", true)) if ok else true
	hide_helmet = bool(cfg.get_value("view", "hide_helmet", false)) if ok else false
	help_dreams = bool(cfg.get_value("view", "help_dreams", true)) if ok else true
	pen_numbers = bool(cfg.get_value("view", "pen_numbers", true)) if ok else true
	_loaded = true


static func is_pc_green() -> bool:
	if not _loaded:
		load_setting()
	return pc_green


static func set_pc_green(v: bool) -> void:
	pc_green = v
	_loaded = true
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("view", "pc_name_green", v)
	cfg.save(settings_path)


static func is_helmet_hidden() -> bool:
	if not _loaded:
		load_setting()
	return hide_helmet


static func set_helmet_hidden(v: bool) -> void:
	if not _loaded:
		load_setting()
	hide_helmet = v
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("view", "hide_helmet", v)
	cfg.save(settings_path)


static func is_help_dreams_on() -> bool:
	if not _loaded:
		load_setting()
	return help_dreams


static func set_help_dreams(v: bool) -> void:
	if not _loaded:
		load_setting()
	help_dreams = v
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("view", "help_dreams", v)
	cfg.save(settings_path)


static func is_pen_numbers_on() -> bool:
	if not _loaded:
		load_setting()
	return pen_numbers


static func set_pen_numbers(v: bool) -> void:
	if not _loaded:
		load_setting()
	pen_numbers = v
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("view", "pen_numbers", v)
	cfg.save(settings_path)
