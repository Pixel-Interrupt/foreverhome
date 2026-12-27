extends SceneTree
## 0.99.1 (the designer's NPE notes, 2026-12-23), on the screen:
##  - the chest is under Craft, not Build ("even if technically the game treats it as a building")
##  - the pets' and villagers' blues swapped
##  - statuses (Drenched, a sickness, a ward) after the weather (1.1: on its line, mockup B), before the needs,
##    coloured good green, bad orange, really bad red, neutral blue; not on the weather line
##  - calligraphy's paper is parchment, not ruled like a schoolbook
##  - the world picker's rows drawn by their climate, the same whichever land is picked
##  - the dream's highlight bright blue with a glow; night's step says to go inside a hut first
##  - every minigame waits for "Tap to start"; the hollow art's apprenticeship named once, in red
##  - a spell cast from the Cast sheet closes it and winds up for a moment before it lands
##   xvfb-run -a godot --path game --fixed-fps 60 --script res://tools/ui_npe0991_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Palette := preload("res://view/palette.gd")
const Drench := preload("res://sim/systems/drench.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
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
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


## Every word the open sheet shows (buttons' text and labels').
func _sheet_words() -> String:
	var out := []
	for c in m.sheet.find_children("*", "Control", true, false):
		if c is Button or c is Label:
			out.append(String(c.text))
	return "\n".join(out)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var pc = m.world.pc_entity()
	pc.action = null
	for id in m.defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	m._announce_events()
	for c in m.find_children("*", "Control", true, false):   # (any card up at the start)
		if c != m.sheet and c.has_method("close") and c.visible and c.get_script() != null and String(c.get_script().resource_path).ends_with("_card.gd"):
			c.hide()

	# --- the chest under Craft ---------------------------------------------------------------------
	pc.inventory.append({"item": "poles", "qty": 6, "spoil": 0.0})
	m._open_build_list()
	await _frames(4)
	var build_words := _sheet_words()
	check("the chest isn't under Build", not build_words.contains("Chest"), build_words.substr(0, 300))
	m._open_craft()
	await _frames(4)
	var craft_words := _sheet_words()
	check("the chest is under Craft", craft_words.contains("Chest") and craft_words.contains("To set down"), craft_words.substr(0, 300))
	await _shot("npe0991_craft_chest")
	m.sheet.close()
	await _frames(2)

	# --- the blues swapped -------------------------------------------------------------------------
	check("a villager's name is the lighter blue, a pet's the deeper (1.1: swapped back)", Palette.ON_MAP_HOME == Color("8fd3ff") and Palette.ON_MAP_PET == Color("7a9cff"),
			"%s %s" % [Palette.ON_MAP_HOME.to_html(false), Palette.ON_MAP_PET.to_html(false)])

	# --- the status row ----------------------------------------------------------------------------
	m._refresh_hud()
	await _frames(2)
	check("no statuses: the row is hidden", not m.hud._statuses.visible, str(m.hud.statuses_shown()))
	pc.ai[Drench.KEY] = Drench.DRENCHED_AT + 10
	m._refresh_hud()
	await _frames(2)
	var shown: Array = m.hud.statuses_shown()
	check("Drenched on the status row, in red", m.hud._statuses.visible and shown.any(func(s): return String(s[0]) == "Drenched" and s[1] == Palette.DANGER), str(shown))
	check("...and not on the weather line", not String(m.hud._place.text).contains("Drenched") and not String(m.hud._place.text).contains("Damp"), m.hud._place.text)
	var y_status: float = m.hud._statuses.get_global_rect().position.y
	var y_needs: float = m.hud._needs_grid.get_global_rect().position.y
	var y_weather: float = m.hud._place.get_global_rect().position.y
	check("...on the weather line (1.1: mockup B; their own row under it when they don't fit), before the needs", y_status >= y_weather - 4.0 and y_status < y_needs, "%f %f %f" % [y_weather, y_status, y_needs])
	pc.ai[Drench.KEY] = Drench.DRENCHED_AT - 20
	pc.ai["ward"] = {"until": m.world.time + 3600}
	m._refresh_hud()
	await _frames(2)
	shown = m.hud.statuses_shown()
	check("Damp in orange, Warded in green", shown.any(func(s): return String(s[0]) == "Damp" and s[1] == Palette.HEARTH) \
			and shown.any(func(s): return String(s[0]) == "Warded" and s[1] == Palette.GOOD), str(shown))
	var dis: String = String(m.defs.ids("diseases")[0])
	pc.conditions.append({"id": dis, "stage": 0, "since": m.world.time, "stage_since": m.world.time, "treated": true})
	m._refresh_hud()
	await _frames(2)
	shown = m.hud.statuses_shown()
	check("a treated sickness in blue", shown.any(func(s): return String(s[0]).begins_with(String(m.defs.get_def("diseases", dis).label)) and s[1] == Palette.COLD), str(shown))
	await _shot("npe0991_statuses")
	pc.conditions.clear()
	pc.ai.erase(Drench.KEY)
	pc.ai.erase("ward")
	m._refresh_hud()
	await _frames(2)
	check("...and gone again when nothing's the matter", not m.hud._statuses.visible, str(m.hud.statuses_shown()))

	# --- the dream: a bright blue highlight, and night says go indoors first -----------------------
	var DV = load("res://view/dream_view.gd")
	var hl: Color = DV.Guide.HIGHLIGHT
	check("the dream's highlight is a bright blue", hl.b > 0.9 and hl.r < 0.3 and hl.get_luminance() > 0.45, hl.to_html(false))
	var night := ""
	for st in load("res://sim/systems/dreaming.gd").SHORE_STEPS:
		if String(st.get("id", "")) == "sleep":
			night = String(st.words)
	check("night's step says to go inside a hut first", night == "Night is coming. Move inside one of the huts, then tap Rest and sleep.", night)

	# --- the hollow art's apprenticeship: its name once, in red --------------------------------------
	var Ap = load("res://sim/systems/apprentice.gd")
	pc.ai[Ap.DUE] = 1
	pc.ai.erase(Ap.KEY)
	var card = load("res://view/apprentice_card.gd").new(m)
	card.open()
	await _frames(6)
	var art_b: Button = null
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.has_meta("appr") and Ap.is_art(String(b.get_meta("appr"))):
			art_b = b
	var titles: Array = []
	var own_seen := true
	if art_b != null:
		titles = art_b.find_children("*", "Label", true, false).filter(func(l): return l.has_meta("inside_title"))
		own_seen = art_b.get_theme_color("font_color").a > 0.0
	check("the hollow art's apprenticeship is named once, in red", art_b != null and not own_seen and titles.size() == 1 and titles[0].get_theme_color("font_color") == Palette.DANGER,
			"button %s, its own text seen %s, titles %s" % [art_b != null, own_seen, titles.map(func(l): return [l.text, l.get_theme_color("font_color").to_html(false)])])
	await _shot("npe0991_apprenticeship")
	m.sheet.close()
	pc.ai.erase(Ap.DUE)
	await _frames(2)

	# --- a spell from the Cast sheet: the sheet closes, a moment's wind-up, then the cast -----------------
	if not ("glimmer" in pc.spells):
		pc.spells.append("glimmer")
	pc.needs["rest"] = 100.0
	pc.skills["magic"] = maxf(float(pc.skills.get("magic", 0.0)), 1.0)
	m._open_magic()
	await _frames(3)
	var events0: int = m.world.events.size()
	m.cast_show_seconds = 1.0
	m._cast_shown({"type": "cast", "spell": "glimmer"})
	await _frames(3)
	check("casting closes the sheet, and the spell waits a moment", not m.sheet.visible and not m.casting.is_empty(), "sheet %s, casting %s" % [m.sheet.visible, m.casting])
	var landed := false
	for k in 240:
		await process_frame
		if m.casting.is_empty():
			break
	for i in range(events0, m.world.events.size()):
		var ev = m.world.events[i]
		if ev.kind == "cast" and String(ev.data.get("spell", "")) == "glimmer":
			landed = true
	check("...then the spell is cast, with the sheet still closed", m.casting.is_empty() and landed and not m.sheet.visible, "casting %s, landed %s" % [m.casting, landed])
	m.cast_show_seconds = -1.0

	# --- the dream's lesson reads as four games ------------------------------------------------------
	var Dr = load("res://sim/systems/dreaming.gd")
	var was_dream: Dictionary = m.world.dreaming
	m.world.dreaming = {"night": "hearth", "seen": {}, "lesson": {"min": 30, "rounds": 2}}
	var half: float = Dr.lesson_share(m.world)
	m.world.dreaming = {"night": "hearth", "seen": {}, "lesson": {"min": 70, "rounds": 1}}
	var by_time: float = Dr.lesson_share(m.world)
	m.world.dreaming = was_dream
	check("the dream's lesson bar is games played of four", is_equal_approx(half, 0.5) and is_equal_approx(by_time, 70.0 / 120.0), "%.3f %.3f" % [half, by_time])

	# --- the world's rows drawn by climate, whichever land is picked --------------------------------
	var Grid = load("res://view/world_grid.gd")
	var g = Grid.new()
	g.defs = m.defs
	g.show_all = true
	g.custom_minimum_size = Vector2(400, 200)
	g.size = Vector2(400, 200)
	m._ui.add_child(g)
	var atl: Dictionary = load("res://sim/systems/atlas.gd").new_atlas(m.defs, 7, "3,1")
	var keys: Array = atl.get("maps", {}).keys()
	var top := ""
	var mid := ""
	for k in keys:
		var at: Vector2i = load("res://sim/systems/atlas.gd").cell_of(String(k))
		if at.y == 0 and top == "":
			top = String(k)
		elif at.y == 1 and mid == "":
			mid = String(k)
	g.chosen = top
	g.show_atlas(atl, "", "")
	await _frames(3)
	var by_top: Dictionary = g.seasons_drawn.duplicate()
	g.chosen = mid
	g.show_atlas(atl, "", "")
	await _frames(3)
	var by_mid: Dictionary = g.seasons_drawn.duplicate()
	check("the world's rows look the same whichever land is picked", not by_top.is_empty() and by_top == by_mid, "%s | %s" % [by_top, by_mid])
	check("...cold at the world's ends, temperate between", String(by_top.get(top, "")) == "winter" and String(by_top.get(mid, "")) == "summer", "%s %s" % [by_top.get(top), by_top.get(mid)])
	g.queue_free()

	# --- calligraphy on parchment, not ruled -------------------------------------------------------
	m.minigames.open("calligraphy", "Someone")
	await _frames(6)
	var board = m.minigames._board
	var t0: float = board._t
	await _frames(20)
	check("a minigame waits for a tap to start", board.waiting and board._t == t0, "waiting %s, clock %.2f -> %.2f" % [board.waiting, t0, board._t])
	await _shot("npe0991_tap_to_start")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	tap.position = board.size * 0.5
	board._gui_input(tap)
	await _frames(20)
	check("...and the tap starts it", not board.waiting and board._t > t0 and board._reached == 0, "waiting %s, clock %.2f, reached %d" % [board.waiting, board._t, board._reached])
	# 1.0 (tap_start_first; the designer: "should only appear on the first minigame of the lesson"):
	# Again, and the lesson's later games, start at once
	m.minigames._start()
	await _frames(4)
	check("Again starts at once, no tap asked", not board.waiting, "waiting %s" % board.waiting)
	var who = null
	for e in m.world.living_people():
		if e.id != m.world.pc:
			who = e
			break
	who.ai["commit"] = {"since": 4242}
	var firsts := [m.first_game_of_lesson(who), m.first_game_of_lesson(who)]
	who.ai["commit"] = {"since": 4343}
	firsts.append(m.first_game_of_lesson(who))
	check("only a lesson's first game asks for the tap", firsts == [true, false, true], "%s" % [firsts])
	m.minigames.open("calligraphy", "Someone", 0.0, false)
	await _frames(4)
	check("...a later game of the lesson opens playing", not board.waiting, "waiting %s" % board.waiting)
	who.ai.erase("commit")
	if DisplayServer.get_name() == "headless":   # (no picture to read headless: the test runs it under xvfb)
		print("  (headless: the parchment's pixels not read)")
		m.minigames.close()
		print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
		quit(0 if failed == 0 else 1)
		return
	# 1.2: the page read without the letter to copy on it. The letter is drawn at random, and a level
	# stroke along the grid's top row lies on the third rule's row (it failed on rel120 at 0.17 and
	# 0.22 with no ruling drawn); the grid's pricked points are stepped over for the same reason.
	var sign_was: Array = board._sign
	board._sign = []
	board.queue_redraw()
	await _frames(3)
	var img: Image = board.get_viewport().get_texture().get_image()
	board._sign = sign_was
	board.queue_redraw()
	var r: Rect2 = board.get_global_rect()
	var cols := []
	for gi in board._grid:
		cols.append(r.position.x + board._point(gi).x)
	# where the ruling ran (every 34 px from 40 down the sheet): no line darker than the rows beside it
	var worst := 0.0
	for k in 4:
		var y := int(r.position.y + 10.0 + 40.0 + 34.0 * k)
		var on := 0.0
		var off := 0.0
		var count := 0
		for x in range(int(r.position.x + 60.0), int(r.position.x + r.size.x * 0.6), 3):
			if cols.any(func(cx): return absf(float(x) - cx) <= 14.0):
				continue
			on += img.get_pixel(x, y).get_luminance()
			off += (img.get_pixel(x, y - 3).get_luminance() + img.get_pixel(x, y + 3).get_luminance()) * 0.5
			count += 1
		worst = maxf(worst, (off - on) / maxf(1.0, count))
	check("the calligraphy sheet isn't ruled (darkest rule line %.3f)" % worst, worst < 0.02, "%.3f" % worst)
	var c: Color = img.get_pixelv(Vector2i(r.position + Vector2(60, 70)))
	check("...and is still parchment (%s)" % c.to_html(false), c.r > 0.75 and c.g > 0.65 and c.b > 0.5, c.to_html(false))
	await _shot("npe0991_parchment")
	m.minigames.close()
	await _frames(4)

	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
