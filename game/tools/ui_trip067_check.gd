extends SceneTree
## Bands for your own endeavours on the real screen (0.67, sim/systems/trip.gd; view/main.gd
## `_open_band`, `_open_trip_targets`, `_band_sheet`, `_open_stand_in`, `_join_rows`): Talk → Band
## shows the four trips (Raid, Caravan, Hunt, Patrol) with how many places each could go; Raid lists
## the villages with the walk and their people; one tapped, the band's sheet; a timid villager's
## Talk sheet asks "Join my band?" and the answer comes back no, with its reason, a bold one's yes;
## the band's sheet lists them, who minds home (the steadiest first, another chosen), Set out with
## how many and the odds; tapped, they follow and the stand-in minds home; out, Go home ends it.
## A volunteer's offer reads what they'd come on. Help has the page.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_trip067_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Trip := preload("res://sim/systems/trip.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Clock := preload("res://sim/core/clock.gd")
const Help := preload("res://view/help.gd")
const Rows := preload("res://tools/ui_rows065.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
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


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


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


## Someone of the player's household made for the check (grown, armed, beside the player).
func _villager(w, defs, name: String, traits: Array, regard: float):
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var e = Chronicle._new_adult(w, defs, name, w.time - 30 * Clock.year_seconds(defs.config.calendar), home)
	e.ai["traits"] = traits
	e.ai["offered_at"] = 1 << 40
	e.skills["melee"] = 5.0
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
	if hr < 8 or hr > 16:   # (by day: the pictures read)
		w.time += ((24 + 10 - hr) % 24) * Clock.HOUR - w.time % Clock.HOUR
	var home := Places.home_id(w, pc)
	var pe = Trouble.place_entity(w, home)
	pe.ai["head"] = pc.id
	if Trip.band_of(w, pc) != null:
		m._command({"type": "trip_cancel"})
	await _frames(4)

	# Talk → Band: the four trips
	m._open_band()
	await _frames(4)
	check("Talk → Band opens the trip setter", _title() == "Your band", _title())
	for word in ["Raid", "Caravan", "Hunt", "Patrol"]:
		check("a %s row" % word, _button(word) != null, _texts())
	var raid = _button("Raid")
	var n_raid := Trip.targets(w, defs, pc, "raid").size()
	# 0.82 (the designer: "Use icons + numbers, not sentences"): the count beside the Realm's pennant
	# ("realm"); still not the weapon-range picture (0.68). 0.84 (playtest: "Patrol is 1, something
	# else was 14"): the bare number wasn't read as places, so it says "3 places" / "1 place"
	check("the Raid row counts the villages it could go to, by the pennant (0.68: not the weapon-range picture)", raid != null and Rows.has_chip(raid, "realm", "%d %s" % [n_raid, "place" if n_raid == 1 else "places"], "")
			and not Rows.chips(raid).any(func(c): return String(c[0]) == "range"), "%s" % [Rows.chips(raid)])
	for word in ["Raid", "Caravan", "Hunt", "Patrol"]:   # 0.84: no trip row's count is a bare number
		var tb = _button(word)
		check("the %s row's count says places" % word, tb != null and Rows.chips(tb).all(func(c): return not String(c[1]).is_valid_int()) and Rows.chips(tb).any(func(c): return String(c[0]) == "realm" and (String(c[1]).ends_with(" places") or String(c[1]).ends_with(" place"))), "%s" % [Rows.chips(tb)])
	await _shot("band_setter")
	raid.pressed.emit()
	await _frames(4)
	check("Raid → where to", _title().begins_with("Raid"), _title())
	var tg: Array = Trip.targets(w, defs, pc, "raid")
	var first_name: String = m._cap(String(tg[0].nm)) if not tg.is_empty() else ""
	var row = _button(first_name)
	check("each village a row, with the walk and its people", row != null and Rows.chips(row).size() >= 2 and Rows.chips(row)[0][0] == "time", "%s %s" % [first_name, Rows.chips(row)])
	check("a village's people chip says people, not a bare number (0.84)", row != null and Rows.chips(row).any(func(c): return String(c[0]) == "people" and (String(c[1]).ends_with(" people") or String(c[1]).ends_with(" person"))), "%s" % [Rows.chips(row)])
	await _shot("raid_where")
	row.pressed.emit()
	await _frames(4)
	var g = Trip.band_of(w, pc)
	check("tapped: a raid is set, the band's sheet open", g != null and String(Trip.state(g).k) == "raid" and _title() == "Your band", "%s %s" % [g, _title()])
	check("the sheet's head names the trip", _button("Raid · ") != null, _texts())
	check("alone, Set out goes alone", _button("Set out") != null, _texts())
	await _shot("band_sheet_empty")
	m.sheet.close()

	# The join ask, and its answer: a timid one says no, a bold one yes
	var timid = _villager(w, defs, "Ivo", ["timid", "caring"], 60.0)
	var bold = _villager(w, defs, "Kell", ["bold", "ambitious"], 50.0)
	var minder = _villager(w, defs, "Mira", ["steady", "caring"], 40.0)
	minder.attributes["willpower"] = 16
	minder.pos = Places.free_beside(w, Rect2i(pc.pos + Vector2i(3, 0), Vector2i.ONE), pc.pos)
	await _frames(2)
	m._open_talk(timid)
	await _frames(4)
	var ask = _button("Join my band?")
	check("a Talk sheet asks Join my band? (regard chip)", ask != null and not ask.disabled and Rows.chips(ask).size() == 1 and Rows.chips(ask)[0][0] == "belonging", "%s %s" % [_texts(), Rows.chips(ask)])
	await _shot("join_ask")
	ask.pressed.emit()
	await _frames(4)
	check("the timid one says no, with the reason", m.hud._toast.text.begins_with("Ivo: no") and m.hud._toast.text.contains("timid"), m.hud._toast.text)
	# 0.91: a row that can't be done now waits in the sheet's red fold ("Can't do now"): opened, as a player would
	for h in m.sheet._rows.get_children():
		if h is Button and h.has_meta("fold") and not bool(h.get_meta("fold_open", false)):
			h.pressed.emit()
	await _frames(2)
	check("asked again today: the row says so", _button("Join my band?") != null and _button("Join my band?").disabled, _texts())
	await _shot("join_no")
	m._open_talk(bold)
	await _frames(4)
	_button("Join my band?").pressed.emit()
	await _frames(4)
	check("the bold one says yes", m.hud._toast.text.begins_with("Kell: yes"), m.hud._toast.text)
	check("their sheet says they're with you", m.sheet.visible and _texts().find("Join my band?") < 0, _texts())
	await _shot("join_yes")

	# The band's sheet: who's in it, who minds home, Set out with the odds
	m._open_band()
	await _frames(4)
	check("the band's sheet lists Kell", _button("Kell") != null, _texts())
	var minds = _button("In charge: ")
	var steadiest = Trip.stand_in_choices(w, defs, pc, [bold])[0]
	check("who minds home: the steadiest suggested", minds != null and String(minds.text).contains(steadiest.name), "%s (steadiest %s)" % [_texts(), steadiest.name])
	var out = _button("Set out")
	check("Set out shows how many and the odds", out != null and Rows.has_chip(out, "people", "1 with you", "") and Rows.chips(out).size() == 2 and Rows.chips(out)[1][1].ends_with("%"), "%s" % [Rows.chips(out)])
	await _shot("band_sheet")
	minds.pressed.emit()
	await _frames(4)
	check("Who minds home lists the household, steadiest first", _title() == "Who minds home" and _button("%s · steadiest" % steadiest.name) != null, "%s: %s" % [_title(), _texts()])
	await _shot("stand_in")
	var other = null
	for c in Trip.stand_in_choices(w, defs, pc, [bold]):
		if c != minder and other == null:
			other = c
	if other != null:
		_button(other.name).pressed.emit()
		await _frames(4)
		check("another chosen: the band's sheet says so", _button("In charge: %s" % other.name) != null, _texts())
		_button("In charge: ").pressed.emit()
		await _frames(4)
		_button("Mira").pressed.emit()
		await _frames(4)
	_button("Set out").pressed.emit()
	await _frames(4)
	check("set out: Kell follows", int(bold.ai.get("follow", {}).get("l", -1)) == pc.id and pc.ai.has("sally"), "%s" % bold.ai.get("follow", {}))
	check("Mira minds home and decides for it", Trouble.decider(w, defs, home) == minder, "%s" % Trouble.decider(w, defs, home))
	await _frames(30)
	await _shot("out_map")
	m._open_band()
	await _frames(4)
	check("out: the band's sheet has Go home and who minds home", _button("Go home") != null and _texts().find("Set out") < 0, _texts())
	await _shot("band_out")
	_button("Go home").pressed.emit()
	await _frames(6)
	check("Go home: the band is over, the head decides again", Trip.band_of(w, pc) == null and Trouble.decider(w, defs, home) == pc and not bold.ai.has("follow"), "%s" % Trip.band_of(w, pc))

	# A volunteer's offer
	m._command({"type": "trip_set", "k": "hunt", "to": "woods"})
	var g2 = Trip.band_of(w, pc)
	if g2 != null:
		var keen = _villager(w, defs, "Wynn", ["bold", "curious"], 70.0)
		keen.skills["hunting"] = 8.0
		Offers.make(w, defs, keen, {"what": "join", "g": int(g2.id), "why": "a hunter"})
		m._open_offer()
		await _frames(4)
		check("a volunteer's offer says what they'd come on", m.sheet.visible and m.sheet._rows.find_children("*", "Label", true, false).any(func(l): return String(l.text).contains("hunt")), _title())
		await _shot("volunteer")
		check("and that it's yours, and where it goes", m.sheet._rows.find_children("*", "Label", true, false).any(func(l): return String(l.text).contains("your hunt (%s)" % String(Trip.state(g2).nm))), _title())
		var acc = _button("Accept")
		if acc == null:
			acc = _button("Yes")
		if acc != null:
			acc.pressed.emit()
			await _frames(4)
			check("and what to do now is said", m.hud.history.any(func(h): return String(h.text).begins_with("Wynn is coming on your hunt") and String(h.text).contains("Set out")), m._join_words(keen))
			check("accepted: they're of the band", Trip.band_of(w, keen) == g2, "%s" % Trip.band_of(w, keen))
		m._command({"type": "trip_cancel"})
	else:
		check("a hunt can be set", false, "no woods")

	# Help
	var page: String = Help.text("bands", defs)
	check("Help has the page", page.contains("Join my band") and page.contains("minds home"), page.substr(0, 80))
	if m.sheet.visible:
		m.sheet.close()
	_finish()
