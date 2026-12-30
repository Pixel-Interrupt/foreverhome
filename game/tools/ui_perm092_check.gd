extends SceneTree
## The permanent band on the real screen (0.92, sim/systems/camp_band.gd; view/camp_rows.gd):
## the Band sheet of a band gathering has "Make it permanent" (a second tap); made, the Band sheet is
## the camp's: the band in a row (people, food days, renown), the trips from camp two to a row with
## Tend among them, the camp's actions with what can't be done in the red fold at the foot, the band a
## row each; a villager's Talk sheet asks "Join my band?" (a second tap) and the answer is toasted; the
## band status button shows at camp and Band status has the camp; Help's page has the band for good
## and Tend.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_perm092_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Trip := preload("res://sim/systems/trip.gd")
const CampBand := preload("res://sim/systems/camp_band.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Clock := preload("res://sim/core/clock.gd")
const Help := preload("res://view/help.gd")
const Rows := preload("res://tools/ui_rows065.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 30000:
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


func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text).begins_with(words) and b.is_visible_in_tree():
			return b
	return null


func _title() -> String:
	return m.sheet._title.text if m.sheet.visible else "(closed)"


func _texts() -> String:
	var out := PackedStringArray()
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			out.append(String(b.text))
	return ", ".join(out)


func _open_folds() -> void:
	for h in m.sheet._rows.get_children():
		if h is Button and h.has_meta("fold") and not bool(h.get_meta("fold_open", false)):
			h.pressed.emit()
	await _frames(2)


func _villager(w, defs, name: String, traits: Array, regard: float):
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	if Places.is_group_home(home):   # (the player has left home: one of the first village)
		home = String(w.map.places[0].id)
	var e = Chronicle._new_adult(w, defs, name, w.time - 30 * Clock.year_seconds(defs.config.calendar), home)
	e.ai["traits"] = traits
	e.ai["offered_at"] = 1 << 40
	Social.shift(w, e.id, pc.id, regard - Social.opinion(w, e.id, pc.id))
	e.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	e.tier = 1
	e.action = null
	return e


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.sheet.visible:
		m.sheet.close()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = 1 << 40
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	pc.action = null
	var hr: int = Clock.hour(w.time)
	if hr < 8 or hr > 16:
		w.time += ((24 + 10 - hr) % 24) * Clock.HOUR - w.time % Clock.HOUR
	if Trip.band_of(w, pc) != null:
		m._command({"type": "trip_cancel"})
	await _frames(4)

	# A band gathering: Make it permanent
	m._command({"type": "trip_set", "k": "patrol", "to": "home"})
	var kell = _villager(w, defs, "Kell", ["bold", "ambitious"], 70.0)
	m._command({"type": "ask_join", "of": kell.id})
	check("Kell joins the band", Trip.band_of(w, kell) != null, "%s" % [m._last_event("trip_asked")])
	m._open_band()
	await _frames(4)
	var perm = _button("Make it permanent")
	check("the band's sheet has Make it permanent, with an icon and how many", perm != null and not perm.disabled and Rows.chips(perm).any(func(c): return String(c[0]) == "people"), _texts())
	check("its picture is one person leaving many, not sleep", perm.get_meta("icon_of", null) == load("res://art/stats/FH_stat_leave_home.png"), str(perm.get_meta("icon_of", null)))   # 1.5
	perm.pressed.emit()
	await _frames(2)
	check("one tap asks again", Trip.band_of(w, pc) != null and CampBand.led_by(w, defs, pc) == null, "%s" % [CampBand.led_by(w, defs, pc)])
	perm.pressed.emit()
	await _frames(4)
	var g = CampBand.led_by(w, defs, pc)
	check("the second tap makes it permanent", g != null and Places.is_group_home(Places.home_id(w, pc)), "%s %s" % [g, Places.home_id(w, pc)])
	check("a toast says so", m.hud._toast.text.contains("camps in the wild"), m.hud._toast.text)

	# The camp's sheet
	m._open_band()
	await _frames(4)
	check("Talk → Band is the camp's sheet", _title() == "Your band" and g != null and _button(String(g.name)) != null, _texts())
	var head = _button(String(g.name)) if g != null else null
	check("the band's row: people, food days, renown", head != null and Rows.chips(head).any(func(c): return String(c[0]) == "people") and Rows.chips(head).any(func(c): return String(c[0]) == "food"), "%s" % [Rows.chips(head) if head != null else []])
	check("Kell's row", _button("Kell") != null, _texts())
	var folds: Array = m.sheet._rows.get_children().filter(func(h): return h is Button and h.has_meta("fold") and h.has_meta("cant_part"))
	await _open_folds()
	for word in ["Raid", "Caravan", "Hunt", "Patrol", "Tend"]:   # (one with nowhere to go waits in the red fold)
		check("a %s row from the camp" % word, _button(word) != null, _texts())
	for word in ["Move camp here", "Found a village here", "Join ", "Ask "]:
		check("the camp action %s, can or can't" % word, _button(word) != null, _texts())
	var off := ["Move camp here", "Found a village here", "Join ", "Ask "].filter(func(wd): return _button(wd) != null and _button(wd).disabled)
	check("what can't be done is in the red fold", not off.is_empty() and not folds.is_empty(), "%s %s" % [off, folds.size()])

	# Join my band? on a Talk sheet
	var ivo = _villager(w, defs, "Ivo", ["bold", "curious"], 80.0)
	ivo.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	m._open_talk(ivo)
	await _frames(4)
	var ask = _button("Join my band?")
	check("a Talk sheet asks Join my band? (regard chip)", ask != null and not ask.disabled and Rows.chips(ask).any(func(c): return String(c[0]) == "belonging"), _texts())
	if ask != null:
		ask.pressed.emit()
		await _frames(2)
		ask.pressed.emit()
		await _frames(4)
	check("the answer is toasted (a yes as their joining)", m.hud._toast.text.begins_with("Ivo"), m.hud._toast.text)
	check("a yes brings them into the band", m.hud._toast.text.begins_with("Ivo: no") or Groups.group_of(w, ivo) == g, m.hud._toast.text)

	# Band status at camp
	m.sheet.close()
	m._orders_watch(pc)
	await _frames(2)
	check("the band status button shows at camp", m.hud.band_button != null and m.hud.band_button.visible, "%s" % [m.hud.band_button])
	m._open_band_status()
	await _frames(4)
	check("Band status has the camp and the band", _title() == "Band status" and _button("Kell") != null, "%s / %s" % [_title(), _texts()])

	# Home-based screens with the player's home a camp: each opens with something in it
	for pair in [["Pack & Storage", func(): m._open_pack()], ["Realm", func(): m._open_realm()], ["Character", func(): m._open_character()],
			["Rest", func(): m._open_rest()], ["Do", func(): m._open_do()], ["History", func(): m._open_history()], ["Food", func(): m._open_need("food")],
			["Chores at camp", func(): m._open_chores(Places.home_id(w, pc))]]:
		m.sheet.close()
		await _frames(2)
		(pair[1] as Callable).call()
		await _frames(4)
		check("%s opens at camp" % pair[0], m.sheet.visible and m.sheet._rows.get_child_count() > 0, "%s / %s" % [_title(), _texts()])
	m.sheet.close()
	m.minimap.toggle()
	await _frames(4)
	check("the minimap opens at camp", m.minimap.visible)
	m.minimap.toggle()
	m._refresh_hud()
	check("the home reach is the camp", m._home_reach(pc).has_point(g.pos), "%s %s" % [m._home_reach(pc), g.pos])
	# A night at the camp: the player sleeps in the band's lean-to and the band goes on
	pc.pos = pc.bed if pc.bed != null else g.pos
	pc.needs["rest"] = 30.0
	var said: String = preload("res://sim/core/commands.gd").apply(w, defs, {"type": "sleep", "begin": true})
	check("the player sleeps at the camp", said == "" and pc.action != null and pc.action.type == "sleep", "%s %s at %s bed %s" % [said, pc.action, pc.pos, pc.bed])
	m.sheet.close()
	for i in 12:
		preload("res://sim/sim.gd").run(w, defs, Clock.HOUR)
	m._refresh_hud()
	await _frames(4)
	check("the band goes on through the night", g.alive and Groups.leader_id(g) == pc.id and Places.is_group_home(Places.home_id(w, pc)), "%s" % [Places.home_id(w, pc)])

	# Help
	var h: String = Help.text("bands", defs)
	check("Help's page has the band for good and Tend", h.contains("A band for good") and h.contains("[b]Tend[/b]") and not h.contains("%"), h.substr(0, 80))
	_finish()
