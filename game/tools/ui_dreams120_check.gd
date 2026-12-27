extends SceneTree
## 1.2 help dreams on the real screen: after a night's sleep with something just met, one full-screen page
## like the in-between pages (its dream scene drawing and moving, its words whole at the phone's width,
## Wake to close it, time still under it), marked shown as it opens; none the night after; none with the
## setting off (Menu → Settings, Help dreams, kept in the settings file), and one again with it on.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_dreams120_check.gd -- --world-dir /abs/dir --no-new-world --help-dreams [--shots DIR]

const Clock := preload("res://sim/core/clock.gd")
const Almanac := preload("res://sim/systems/almanac.gd")
const HelpDreams := preload("res://sim/systems/help_dreams.gd")
const ScreenSettings := preload("res://view/screen_settings.gd")
const Between := preload("res://view/between_screens.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var dir := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--world-dir")
	if i >= 0 and i + 1 < args.size():
		dir = String(args[i + 1])
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 60000:
		print("FAIL timed out")
		quit(1)
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(2)
	root.get_viewport().get_texture().get_image().save_png(shots.path_join(name + ".png"))


## A night's sleep from 22:00 the next day (or, `tonight`, this evening), until its picture is gone (or
## a page is up).
func _sleep_night(tonight := false) -> void:
	var w = m.world
	var pc = w.pc_entity()
	pc.action = null
	for id in m.defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.needs["rest"] = 20.0
	w.time = (Clock.day(w.time) + (0 if tonight else 1)) * Clock.DAY + 22 * Clock.HOUR
	m._on_sleep()
	var waited := 0
	while (m._sleeping or not m._night.is_empty()) and waited < 6000:
		await process_frame
		waited += 1
	await _frames(20)


func _meet(key: String, tonight := false) -> void:
	var home = m.world.entities.get(m.world.homestead)
	var book: Dictionary = home.ai.get("almanac", {})
	book[key] = Clock.day(m.world.time) + (0 if tonight else 1)   # (met the day the night begins on)
	home.ai["almanac"] = book


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	# the checks' own settings file, so nothing here touches the real one
	ScreenSettings.settings_path = (dir if dir != "" else OS.get_user_data_dir()).path_join("dreams120_settings.cfg")
	DirAccess.remove_absolute(ScreenSettings.settings_path)
	ScreenSettings.load_setting()
	check("help dreams are on by default", ScreenSettings.is_help_dreams_on(), "")
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	w.entities.get(w.homestead).ai.erase(HelpDreams.KEY)
	_meet("disease:chill")
	# --- 1. a night, and the page after it ---
	var t_wake: int
	await _sleep_night()
	var b = m.between_ui
	var up: bool = b != null and b.visible
	check("1: after the night, a help dream's page", up and b.topic() != "", "")
	if not up:
		print("FAILED %d" % (failed + 1))
		quit(1)
		return
	var topic: String = b.topic()
	check("1: its topic is one HelpDreams met, marked shown", HelpDreams.shown(w).has(topic) and Between.HELP.has(topic), "%s %s" % [topic, HelpDreams.shown(w)])
	check("1: its heading and words", String(b._title.text) == String(Between.HELP[topic].title) and String(b._body.text) == String(Between.HELP[topic].body), b._title.text)
	check("1: one page, its button Wake, no Back", String(b._next.text) == Between.WAKE_WORDS and not b._back.visible, b._next.text)
	await _frames(20)
	var d0: int = b.drawn
	var s0: int = b.sig
	await _frames(30)
	check("1: its dream scene draws", d0 >= 12 and b.drawn >= 12, "%d %d" % [d0, b.drawn])
	check("1: and moves", b.sig != s0, "")
	var vw: float = root.get_visible_rect().size.x
	var vh: float = root.get_visible_rect().size.y
	var fits := true
	var why := ""
	for c in [b._title, b._scene, b._body, b._next, b._scroll]:
		var r: Rect2 = c.get_global_rect()
		if r.position.x < -0.5 or r.end.x > vw + 0.5 or r.end.y > vh + 0.5 or r.size.x <= 0.0:
			fits = false
			why += "%s %s; " % [c.get_class(), r]
	check("1: nothing clipped at the phone's width", fits, why)
	check("1: the words show whole, with no scrolling", b._scroll.get_v_scroll_bar().max_value <= b._scroll.size.y + 1.0, "")
	check("1: it covers the screen", b.get_global_rect().size.x >= vw - 1.0 and b.get_global_rect().size.y >= vh - 1.0, "")
	t_wake = w.time
	await _frames(30)
	check("1: time stands still under it", w.time == t_wake and not m._world_may_change(), "%d -> %d" % [t_wake, w.time])
	await _shot("dreams120_page")
	b._next.pressed.emit()
	await _frames(6)
	check("1: Wake closes it, back to the map", not b.visible and m._night.is_empty() and not m._sleeping, "")
	# every topic's page fits too
	var all_fit := true
	var bad := ""
	for th in Between.HELP:
		b.open_help(defs, null, th, Callable())
		await _frames(3)
		if b._scroll.get_v_scroll_bar().max_value > b._scroll.size.y + 1.0 or b._title.get_line_count() > 2:
			all_fit = false
			bad += th + " "
		await _shot("dreams120_" + th)
		b.finish()
	check("1: every topic's page shows whole", all_fit, bad)
	# --- 2. the night after: none ---
	_meet("animal:wolf", true)
	await _sleep_night(true)
	check("2: none the night after", m.between_ui == null or not m.between_ui.visible, "")
	# --- 3. the setting off: none ---
	var db: Button = m.menu.help_dreams_button
	check("3: Settings has Help dreams", db != null, "")
	if db != null:
		db.pressed.emit()
		await _frames(2)
		check("3: turned off, and kept in the settings file", not ScreenSettings.is_help_dreams_on() and String(db.text).ends_with("off") \
				and ConfigFile.new().load(ScreenSettings.settings_path) == OK, String(db.text))
		var cf := ConfigFile.new()
		cf.load(ScreenSettings.settings_path)
		check("3: the file says off", cf.get_value("view", "help_dreams", true) == false, "")
	w.time += Clock.DAY
	_meet("animal:wolf")
	await _sleep_night()
	check("3: with it off, no page", m.between_ui == null or not m.between_ui.visible, "")
	# --- 4. on again: a page ---
	if db != null:
		db.pressed.emit()
		await _frames(2)
	w.time += Clock.DAY
	_meet("animal:wolf")
	await _sleep_night()
	check("4: on again, a page", m.between_ui != null and m.between_ui.visible and m.between_ui.topic() != "", "")
	if m.between_ui != null and m.between_ui.visible:
		m.between_ui._next.pressed.emit()
	DirAccess.remove_absolute(ScreenSettings.settings_path)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
