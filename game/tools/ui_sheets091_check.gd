extends SceneTree
## 0.91 (the designer's UI notes) on the real screen, at the phone's portrait size:
##  - the Character sheet says "Worships: <god>" and has "Your family", which opens the player's family;
##  - an NPC's Talk sheet: unwell, what's wrong is said near the top ("Unwell: a cough ..."); "Worships";
##    an "About" heading; it fills the screen (1.3.1; 1.3.0 left a slice of map showing);
##  - "wanting" says what is wanted ("a bed of your own");
##  - leading a band out: the Band status button shows under the menu; its sheet lists the orders and
##    each of the band with what they're doing; the band's order lit in the orders row;
##  - a lesson the player gives turns the Wait toggle off when it ends.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_sheets091_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]
## tests/test_ui_sheets091.py runs it.

const Gods := preload("res://sim/systems/gods.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Tutor := preload("res://sim/systems/tutor.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Commands := preload("res://sim/core/commands.gd")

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
		DirAccess.make_dir_recursive_absolute(shots)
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
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _sheet_text() -> String:
	var out := PackedStringArray()
	for nd in m.sheet.find_children("*", "", true, false):
		if nd is CanvasItem and not nd.is_visible_in_tree():
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button:
			out.append(String(nd.text))
	return "\n".join(out)


func _press(words: String) -> bool:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if nd.is_visible_in_tree() and not nd.is_queued_for_deletion() and String(nd.text).contains(words):
			nd.pressed.emit()
			return true
	for nd in m.sheet.find_children("*", "Label", true, false):   # (a row whose words are a label in the button)
		if nd.is_visible_in_tree() and String(nd.text).contains(words):
			var p = nd.get_parent()
			while p != null and not p is BaseButton:
				p = p.get_parent()
			if p != null:
				p.pressed.emit()
				return true
	return false


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	var god: String = String(Gods.ids(defs)[0]) if Gods.ids(defs).size() > 0 else ""

	# --- the Character sheet: Worships, Your family ---
	if god != "":
		pc.ai[Gods.KEY] = {"g": god, "f": 0}
	m._open_character()
	await _frames(10)
	var t := _sheet_text()
	if god != "":
		check("worships_on_character", t.contains("Worships: %s" % Gods.label(defs, god)), t.left(600))
	check("your_family_row", t.contains("Your family"), t.left(600))
	await _shot("character")
	_press("Your family")
	await _frames(8)
	t = _sheet_text()
	check("your_family_opens", t.contains("%s's family" % pc.name), t.left(300))
	m.sheet.close()
	await _frames(4)

	# --- an NPC's Talk sheet: unwell said near the top, Worships, About, the whole screen ---
	var who = null
	for o in w.living_people():
		if o.id != pc.id and o.pos != null and o.tier == 1:
			who = o
			break
	check("someone_to_talk_to", who != null, "")
	if who != null:
		Disease.fall_ill(w, defs, who, "cough")
		if god != "":
			who.ai[Gods.KEY] = {"g": god, "f": 0}
		Social.shift(w, who.id, pc.id, 40.0 - Social.opinion(w, who.id, pc.id))
		m._open_talk(who, "about")   # (1.3, talk_sheet_redo: the unwell line in the header, over the About tab)
		await _frames(12)
		t = _sheet_text()
		var at_unwell := t.find("Unwell: a cough")
		check("unwell_said", at_unwell >= 0, t.left(500))
		check("unwell_near_the_top", at_unwell >= 0 and (t.find("About %s" % who.name) < 0 or at_unwell < t.find("About %s" % who.name)), t.left(500))
		check("about_heading", t.contains("About %s" % who.name), t.left(600))
		if god != "":
			check("worships_on_talk", t.contains("Worships: %s" % Gods.label(defs, god)), t.left(800))
		var top_bar: Control = m.sheet.top_bar
		var sheet_top: float = m.sheet._panel.get_global_rect().position.y
		var bar_end: float = top_bar.get_global_rect().end.y if top_bar != null else 0.0
		# 1.3.1 (talk_full; the designer: "very scrolly, make it full screen"): the whole screen again, up to
		# the top bar (1.3.0 left a slice of the map showing)
		check("talk_fills_the_screen", sheet_top >= bar_end - 0.5 and sheet_top <= bar_end + 40.0, "sheet top %.0f, top bar ends %.0f" % [sheet_top, bar_end])
		await _shot("talk_unwell")
		m.sheet.close()
		await _frames(4)

	# --- wanting says what ---
	pc.bed = null
	var wants: PackedStringArray = m._wanting_what(pc, true)
	check("wanting_says_what", wants.size() == 0 or String(wants[0]).length() > 3, "%s" % [wants])

	# --- leading a band out: the status button and sheet ---
	var mate = null
	for o in w.living_people():
		if o.id != pc.id and Places.home_id(w, o) == Places.home_id(w, pc) and o.pos != null:
			mate = o
			break
	if mate != null:
		Social.shift(w, mate.id, pc.id, 80.0 - Social.opinion(w, mate.id, pc.id))
		# (1.3: a made world may have no woods to forage within a band's reach: the first place it does offer)
		var trip := {"type": "trip_set", "k": "forage", "to": "woods"}
		for k in ["forage", "hunt", "trade", "raid"]:
			var to_go: Array = Trip.targets(w, defs, pc, k)
			if not to_go.is_empty():
				trip = {"type": "trip_set", "k": k, "to": String(to_go[0].to)}
				break
		var why := Commands.apply(w, defs, trip)
		check("a_foraging_band_set", why == "", "%s %s" % [trip, why])
		mate.pos = pc.pos + Vector2i(1, 0)
		Commands.apply(w, defs, {"type": "ask_join", "of": mate.id})
		mate.pos = pc.pos + Vector2i(1, 0)
		why = Commands.apply(w, defs, {"type": "set_out"})
		check("the_band_sets_out", why == "", why)
		await _frames(12)
		var bb = m.hud.band_button
		check("band_status_button", bb != null and is_instance_valid(bb) and bb.is_visible_in_tree(), "no button")
		if bb != null and is_instance_valid(bb):
			var menu_end: float = m.hud.top_panel.get_global_rect().end.y
			check("band_button_under_the_menu", bb.get_global_rect().position.y >= menu_end - 1.0, "button at %.0f, bar ends %.0f" % [bb.get_global_rect().position.y, menu_end])
		await _shot("band_out")
		m._open_band_status()
		await _frames(10)
		t = _sheet_text()
		check("band_status_sheet", t.contains("Band status") and t.contains("Orders") and t.contains(mate.name), t.left(800))
		await _shot("band_status")
		m.sheet.close()
		await _frames(4)
		Commands.apply(w, defs, {"type": "trip_cancel"})

	# --- a lesson given ends: the Wait toggle goes off ---
	var pupil = null
	for o in w.living_people():
		if o.id != pc.id and o.pos != null and o.tier == 1 and o.alive:
			pupil = o
			break
	if pupil != null:
		for id in defs.ids("needs"):
			pupil.needs[id] = 100.0
		pupil.combat = {}
		pc.combat = {}
		pupil.pos = pc.pos + Vector2i(1, 0)
		pc.skills["crafting"] = 25.0
		pupil.skills["crafting"] = 2.0
		Tutor._begin(w, defs, pc, pupil, Tutor.IMPROVE + "crafting")
		pc.action.c["left"] = 180   # (three game minutes: the end is what's checked)
		pc.action.c["until"] = w.time + 180
		m._begin()
		await _frames(2)
		check("wait_on_for_the_lesson", m.hud.hold_button.button_pressed, "")
		var ended := false
		for i in 3000:
			await process_frame
			for id in defs.ids("needs"):
				pupil.needs[id] = 100.0
				pc.needs[id] = 100.0
			if pc.action == null or String(pc.action.type) != "tutor":
				ended = true
				break
		check("the_lesson_ends", ended, "%s" % [pc.action])
		await _frames(20)
		check("wait_off_after_the_lesson", not m.hud.hold_button.button_pressed, "the toggle is still on")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
