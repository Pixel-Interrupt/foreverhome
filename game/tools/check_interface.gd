extends SceneTree
## 0.40 piece U, the interface, headless through the real start-up and screen:
##   - the loading picture (view/hearth.gd) is the icon at t = 0, moves after, and the boot
##     splash (icons/splash.png, project settings) is that same picture; 0.85: centred, as the
##     phone's own splash puts the launcher icon, with no stars in the first frame;
##   - the game starts through view/boot.tscn: the picture is drawn on its first frame and
##     keeps being drawn while the scripts, the world and the screen load, then goes;
##   - Do opens on Here the first time (0.65: no Now tab), then on the tab last used; Here has
##     no Pack row, and Craft keeps its folds;
##   - every AI goal has floating words, starting anything new floats (from idling too), and
##     a person gets at most one such floater every MapView.INTENT_GAP_MS.
##   godot --headless --path game --fixed-fps 60 --script res://tools/check_interface.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n".

const Hearth := preload("res://view/hearth.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const MapView := preload("res://view/map_view.gd")

const WALL_LIMIT_MS := 240000   # the scripts compile on a thread: minutes on a loaded dev PC

var boot
var m
var n := 0
var failed := 0
var phase := "boot"
var first_drawn := -1
var loading_frames := 0
var t_start := 0
var hold_until := 0
var floated := {}     # id -> [ms, ...] of intent floaters during the live run


func _initialize() -> void:
	_static_checks()
	t_start = Time.get_ticks_msec()
	boot = load("res://view/boot.tscn").instantiate()
	root.add_child(boot)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func finish() -> bool:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
	return true


# --- the picture and the splash ----------------------------------------------------------

func _static_checks() -> void:
	var still := {}
	for c in Hearth.cells(0.0):
		if c[0] >= 0 and c[0] < Hearth.SIZE and c[1] >= 0 and c[1] < Hearth.SIZE:
			still[Vector2i(c[0], c[1])] = c[2]
	var art_ok := true
	for y in Hearth.SIZE:
		for x in Hearth.SIZE:
			var ch: String = Hearth.ART[y][x]
			if ch != "." and (not still.has(Vector2i(x, y)) or not Color(still[Vector2i(x, y)]).is_equal_approx(Color(Hearth.COLOURS[ch]))):
				art_ok = false
	check("the loading picture at its first frame is the icon's art, smoke and all", art_ok)
	# 0.85: the phone's own splash first shows the launcher icon's foreground (the art in the middle
	# of the screen, no stars), so the first frame is that: the art centred, the stars not yet out
	var o: Vector2 = Hearth.origin(Hearth.VIEW, Hearth.CELL)
	var mid: Vector2 = o + Vector2(Hearth.SIZE, Hearth.SIZE) * Hearth.CELL * 0.5
	check("the art sits in the middle of the screen, as Android's splash puts the icon", mid.is_equal_approx(Hearth.VIEW * 0.5), str(mid))
	var fg := Image.load_from_file(ProjectSettings.globalize_path("res://icons/adaptive_fg_432.png"))
	var fg_ok := fg != null
	if fg_ok:
		fg.convert(Image.FORMAT_RGBA8)
		var used := fg.get_used_rect()
		fg_ok = absf(used.get_center().x - 216.0) <= 12.0   # the art is centred across the foreground
		for y in Hearth.SIZE:
			for x in Hearth.SIZE:
				if Hearth.ART[y][x] != ".":
					var at := Vector2i((8 + x) * 12 + 6, (8 + y) * 12 + 6)   # make_icons: OFF 8 cells of 12 px
					if not fg.get_pixel(at.x, at.y).is_equal_approx(Color(Hearth.COLOURS[Hearth.ART[y][x]])):
						fg_ok = false
	check("the launcher icon's foreground is the same art, centred (make_icons.gd)", fg_ok)
	check("no stars in the first frame (they come out with the smoke)", Hearth.cells(0.0).slice(0, Hearth.STARS.size()).all(func(c): return Color(c[2]).a == 0.0) and Hearth.cells(1.7).slice(0, Hearth.STARS.size()).any(func(c): return Color(c[2]).a > 0.0))
	var later := JSON.stringify(Hearth.cells(1.7))
	check("and it moves (smoke, the fire in the window, stars)", later != JSON.stringify(Hearth.cells(0.0)) and later != JSON.stringify(Hearth.cells(0.9)))
	var on_disk := Image.load_from_file(ProjectSettings.globalize_path("res://icons/splash.png"))
	var made := Hearth.splash_image()
	if on_disk != null:
		on_disk.convert(Image.FORMAT_RGBA8)
	check("icons/splash.png is the loading picture's first frame (make_icons.gd --splash)", on_disk != null and on_disk.get_size() == made.get_size() and on_disk.get_data() == made.get_data())
	check("the game starts on the loading scene", String(ProjectSettings.get_setting("application/run/main_scene")) == "res://view/boot.tscn")
	check("the boot splash shows it", bool(ProjectSettings.get_setting("application/boot_splash/show_image", true)) and String(ProjectSettings.get_setting("application/boot_splash/image")) == "res://icons/splash.png")
	var bg: Color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	check("on the picture's own background", bg.is_equal_approx(Hearth.BG), str(bg))
	check("fitted to the screen as the game is (Keep), pixel art unfiltered", int(ProjectSettings.get_setting("application/boot_splash/stretch_mode", 1)) == 1 and not bool(ProjectSettings.get_setting("application/boot_splash/use_filter", true)))
	var vw := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height"))
	check("the splash covers the viewport the game draws in", vw == Hearth.VIEW, str(vw))
	# Every AI goal has words (sim/systems/ai.gd: its _act arms and the options it chooses).
	var src := FileAccess.get_file_as_string("res://sim/systems/ai.gd")
	var goals := {}
	var re := RegEx.new()
	re.compile("\"name\": \"([a-z_]+)\"")
	for r in re.search_all(src):
		goals[r.get_string(1)] = true
	var act := src.substr(src.find("static func _act("))
	act = act.substr(0, act.find("\nstatic func ", 10))
	re.compile("\n\t\t\"([a-z_]+)\":")
	for r in re.search_all(act):
		goals[r.get_string(1)] = true
	var missing := []
	for g in goals:
		if String(MapView.GOAL_WORDS.get(g, "")) == "":
			missing.append(g)
	check("every AI goal has floating words (%d goals)" % goals.size(), missing.is_empty() and goals.size() > 30, "no words for %s" % str(missing))
	var bad := []
	for label in ["Dig roots", "Forage berries", "Cut poles", "Tend the field", "Tame a goat"]:
		if not MapView._ing(label).contains("ing "):
			bad.append(label)
	check("work floats its own label as doing", bad.is_empty(), str(bad))


# --- the frames --------------------------------------------------------------------------

func _process(_d: float) -> bool:
	n += 1
	match phase:
		"boot":
			return _boot_frame()
		"now":
			_now_checks()
			phase = "float"
		"float":
			_float_checks()
			phase = "live"
			hold_until = m.world.time + 3 * 3600
			_prev_at = m.map_view._intent_at.duplicate()
		"live":
			return _live_frame()
	return false


func _boot_frame() -> bool:
	if not is_instance_valid(boot):
		check("the loading scene goes once the title is up", m != null and m.world != null)
		phase = "now"
		return false
	if first_drawn < 0:
		first_drawn = boot.picture.drawn
		check("the loading picture is up from the first frame", boot.picture.is_inside_tree() and boot.picture.visible and boot.picture.size.x > 0.0, "size %s" % str(boot.picture.size))
		check("over everything (its own canvas layer on top)", boot._layer.layer >= 100)
	if not boot.done:
		loading_frames += 1
	if boot.done and m == null:
		m = boot.main
		check("the game came up behind it", m != null and m.world != null and m.hud != null and m.sheet != null and not m._booting)
		check("and the picture was drawn all the while (%d frames)" % loading_frames, boot.frames >= 10 and boot.picture.drawn >= 10 and boot.picture.t > 0.0, "%d frames, drawn %d" % [boot.frames, boot.picture.drawn])
		check("the smoke kept moving: the picture's clock ran", boot.picture.t > 0.1, "t %.2f" % boot.picture.t)
	if Time.get_ticks_msec() - t_start > WALL_LIMIT_MS:
		check("the game started within %d s" % (WALL_LIMIT_MS / 1000), false, "still loading")
		return finish()
	return false


# --- Do's tabs -------------------------------------------------------------------------

func _buttons() -> Array:   # (a sheet opened again this frame still holds the old rows, freed at its end)
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b))


func _going(c: Node) -> bool:
	while c != null and c != m.sheet._rows:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _tab_texts() -> Array:   # 1.3 (do_tab_icons): the bar at the sheet's foot, greyed tabs left out
	return m.sheet.tab_buttons().filter(func(b): return not b.has_meta("tab_greyed")).map(func(b): return [b.text, b.button_pressed])


func _rows_of() -> Array:   # [text, enabled] of each action row (not the tabs, not fold buttons)
	var out := []
	for b in _buttons():
		if b.toggle_mode or b.has_meta("fold"):
			continue
		out.append([b.text, not b.disabled])
	return out


func _folds() -> Array:
	return _buttons().filter(func(b): return b.has_meta("fold")).map(func(b): return b.text.strip_edges())


func _press_tab(text: String) -> void:
	for b in m.sheet.tab_buttons():
		if b.text == text:
			b.pressed.emit()
			return


func _now_checks() -> void:
	var w = m.world
	var pc = w.pc_entity()
	# A spot with things to do and things not: beside the campfire with firewood and berries,
	# some thatch (a torch needs a pole too: Craft has can't-yet rows).
	var fire: Dictionary = w.structures.filter(func(s): return s.type == "campfire")[0]
	pc.pos = Vector2i(int(fire.pos[0]) + 1, int(fire.pos[1]))
	Inventory.add(pc.inventory, "firewood", 2)
	Inventory.add(pc.inventory, "berries", 4)
	Inventory.add(pc.inventory, "thatch", 2)
	m._do_last = ""   # (a fresh session)
	m.hud.do_pressed.emit()
	var tabs := _tab_texts()
	# 0.65 (playtest): no Now tab; Do opens on Here the first time, then on the tab last used.
	check("Do opens on Here the first time", m.sheet.visible and m.sheet._title.text == "What to do here" and not tabs.is_empty() and tabs[0][0] == "Here" and bool(tabs[0][1]), str(tabs))
	check("and there is no Now tab", not tabs.any(func(t): return t[0] == "Now"), str(tabs))
	check("the fire is there (firewood carried)", _rows_of().any(func(r): return r[0].begins_with("Add firewood")))
	check("Here has no Pack row", not _rows_of().any(func(r): return r[0].begins_with("Pack")), str(_rows_of()))
	_press_tab("Craft")
	check("Craft keeps its can't-make-yet folds", _folds().any(func(f): return f.contains("Can't make yet")), str(_folds()))
	m.sheet.close()
	m.hud.do_pressed.emit()
	check("Do reopens on the tab last used (Craft)", m.sheet._title.text == "What to make", m.sheet._title.text)
	_press_tab("Build")
	check("Build keeps its tab", m.sheet._title.text == "Plan a building")
	m.sheet.close()
	m.hud.do_pressed.emit()
	check("and then on Build", m.sheet._title.text == "Plan a building", m.sheet._title.text)
	_press_tab("Here")
	m.sheet.close()
	m._do_last = ""
	m.sheet.close()


# --- the floating words ------------------------------------------------------------------

func _float_checks() -> void:
	var w = m.world
	var mv = m.map_view
	var hale = null
	for id in mv._people:
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.tier == 1:
			hale = e
			break
	check("someone is about to float words over", hale != null)
	if hale == null:
		return
	var id: int = hale.id
	# words for every goal, through the screen's own wording
	var empty := []
	for g in MapView.GOAL_WORDS:
		hale.action = null
		hale.ai["goal"] = g
		if mv._doing_words(hale) == "":
			empty.append(g)
	check("every goal reads as words over a head", empty.is_empty(), str(empty))
	hale.ai["goal"] = "satisfy"
	hale.needs["water"] = 20.0
	check("eating or drinking says which", mv._doing_words(hale).begins_with("Thirsty"), mv._doing_words(hale))
	hale.needs["water"] = 100.0
	# setting off for another place says where
	var bf: Dictionary = {}
	for pl in w.map.places:
		if String(pl.get("id", "")) == "brackenford":
			bf = pl
	if not bf.is_empty():
		var was: Vector2i = hale.pos
		for pl in w.map.places:   # (from elsewhere: by now they may have walked there of themselves)
			if String(pl.get("id", "")) == "homestead":
				hale.pos = (pl.area as Rect2i).get_center()
		hale.ai["goal"] = "job"
		hale.action = {"type": "walk", "path": [[bf.area.position.x + 1, bf.area.position.y + 1]]}
		check("setting off for another place says where", mv._doing_words(hale) == "Off to Brackenford", mv._doing_words(hale))
		hale.pos = was
		hale.action = null
	# first sight is quiet; anything new floats, from idling too; one a gap each
	mv._last_doing.erase(id)
	mv._intent_shown.erase(id)
	mv._intent_at.erase(id)
	hale.ai["goal"] = "idle"
	var c0: int = mv.intents_floated
	mv._intent_floaters()
	check("the first sight of someone floats nothing", mv.intents_floated == c0)
	hale.ai["goal"] = "gather_food"
	mv._intent_floaters()
	check("starting something from idling floats (it used to be silent)", mv.intents_floated == c0 + 1)
	hale.ai["goal"] = "stock_water"
	mv._intent_floaters()
	check("another change at once waits its turn", mv.intents_floated == c0 + 1)
	mv._intent_at[id] = int(mv._intent_at[id]) - MapView.INTENT_GAP_MS
	mv._intent_floaters()
	check("and floats when the gap is up, if still so", mv.intents_floated == c0 + 2 and mv._intent_shown[id] == "Fetching water")
	mv._intent_at[id] = int(mv._intent_at[id]) - MapView.INTENT_GAP_MS
	mv._intent_floaters()
	check("the same thing again floats nothing", mv.intents_floated == c0 + 2)
	# 0.86 (playtest: "Tired: off to bed" popped as villagers woke): asleep, then awake with the goal
	# still "sleep" until they think again: nothing floats
	hale.ai["goal"] = "sleep"
	hale.action = {"type": "sleep", "since": w.time, "until": w.time + 3600}
	mv._intent_at[id] = int(mv._intent_at[id]) - MapView.INTENT_GAP_MS
	mv._intent_floaters()
	hale.action = null
	mv._intent_at[id] = int(mv._intent_at.get(id, 0)) - MapView.INTENT_GAP_MS
	var c1: int = mv.intents_floated
	mv._intent_floaters()
	check("waking floats no \"Tired: off to bed\"", mv.intents_floated == c1, String(mv._intent_shown.get(id, "")))
	hale.ai["goal"] = "idle"
	hale.ai["next_think"] = 0


func _live_frame() -> bool:
	var w = m.world
	var mv = m.map_view
	if m.sheet.visible:
		m.sheet.close()
	if m.season_card.visible:
		m.season_card.hide()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time
	var pc = w.pc_entity()
	pc.needs["rest"] = 100.0
	m.holding = true
	_track()
	if w.time >= hold_until:
		m.holding = false
		var total := 0
		var too_close := 0
		for id in floated:
			var times: Array = floated[id]
			total += times.size()
			for i in range(1, times.size()):
				if int(times[i]) - int(times[i - 1]) < MapView.INTENT_GAP_MS:
					too_close += 1
		check("over three game hours people say what they're about (%d floated)" % mv.intents_floated, mv.intents_floated > 0)
		check("never two from one person inside the gap", too_close == 0, "%d too close" % too_close)
		return finish()
	return false


## Who floated since the last frame: their _intent_at moved.
var _prev_at := {}

func _track() -> void:
	var mv = m.map_view
	for id in mv._intent_at:
		var at := int(mv._intent_at[id])
		if at != int(_prev_at.get(id, -1)):
			_prev_at[id] = at
			floated[id] = floated.get(id, []) + [at]
