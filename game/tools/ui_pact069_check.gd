extends SceneTree
## Pacts and the Realm on the real screen (0.69, sim/systems/pacts.gd; view/main.gd `_pact_row`,
## `_open_pact_talk`, `_open_pact_ask`, `_open_realm`, `_open_pact`; view/minimap.gd `_draw_pacts`;
## view/hud.gd's Realm button, 0.72; it was the menu's). Talk with another village's head shows "Pacts with <village>"; its
## sheet offers protection, asks it, allies, demands; each is a second tap ("Not now" first) with the
## tithe picked 5-25, and the answer comes back with its reason. Realm (the menu still fits the
## screen) lists the village's pacts and others' with the tithe, the days to the next, the standing and
## the threats; a pact's card ends it behind a second tap. The map draws the pact lines. A head asking
## the player's village comes as a petition. Help has the page.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_pact069_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Pacts := preload("res://sim/systems/pacts.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Clock := preload("res://sim/core/clock.gd")
const Help := preload("res://view/help.gd")
const Rows := preload("res://tools/ui_rows065.gd")
const Sure := preload("res://view/rows.gd")   # (the second tap: Sure.armed)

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


func _labels() -> String:
	var out := PackedStringArray()
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			out.append(String(l.text))
	return " | ".join(out)


func _adult(w, defs, name: String, place: String, traits: Array):
	var e = Chronicle._new_adult(w, defs, name, w.time - 30 * Clock.year_seconds(defs.config.calendar), place)
	e.ai["traits"] = traits
	e.ai["offered_at"] = 1 << 40
	Inventory.add(e.inventory, "spear", 1)
	w.ledger_change("spear", 1)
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
	Trouble.place_entity(w, home).ai["head"] = pc.id
	# the villages by nearness to home (any world: a fresh one, or the player's under xvfb)
	var near := []
	for pl in w.map.places:
		var q := String(pl.id)
		if q != home and Pacts._lived(w, q):
			near.append([Pacts._dist(w, home, q), q])
	near.sort()
	var B: String = near[0][1]
	var C: String = near[1][1]
	var D: String = near[2][1]
	var BN := Places.label(w, B)
	var BM := ("the " + BN.substr(4)) if BN.begins_with("The ") else BN   # (mid-sentence)
	for i in 8:
		_adult(w, defs, "Guard %d" % i, home, ["bold"])
	var bh = _adult(w, defs, "Osric", B, ["timid", "caring"])
	Trouble.place_entity(w, B).ai["head"] = bh.id
	Trouble.place_entity(w, B).ai["trouble"] = {"k": "greedy", "until": w.time + 2 * Clock.DAY}
	bh.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	bh.tier = 1
	bh.action = null
	await _frames(4)

	# Talk: one row, Pacts with <B>
	m._open_talk(bh)
	await _frames(4)
	var row = _button("Pacts with " + BM)   # (mid-sentence: "Pacts with the hermitage")
	check("Talk with another village's head: Pacts with <village>", row != null and not row.disabled, _texts())
	await _shot("talk_pacts_row")
	row.pressed.emit()
	await _frames(4)
	check("its sheet", _title() == "Pacts · " + BN, _title())
	# 0.91: a row that can't be done now waits in the sheet's red fold ("Can't do now"): opened, as a player would
	for h in m.sheet._rows.get_children():
		if h is Button and h.has_meta("fold") and not bool(h.get_meta("fold_open", false)):
			h.pressed.emit()
	await _frames(2)
	for word in ["Offer protection", "Ask their protection", "Offer an alliance", "Demand a tithe"]:
		check("a row: %s" % word, _button(word) != null, _texts())
	await _shot("pacts_talk")

	# The second tap: Not now first, the tithe picked
	_button("Offer protection").pressed.emit()
	await _frames(4)
	check("a second tap: Offer protection?", _title() == "Offer protection?", _title())
	var texts := _texts()
	check("Not now comes first", texts.find("Not now") >= 0 and texts.find("Not now") < texts.find("Offer it"), texts)
	check("the tithe at 10%", _labels().contains("Tithe 10%"), _labels())
	var plus = null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text) == "+" or String(b.text) == "+1" or String(b.text).begins_with("+"):
			plus = b
			break
	if plus != null:
		plus.pressed.emit()
		await _frames(4)
	check("raised to 15%", _labels().contains("Tithe 15%"), _labels())
	await _shot("pact_confirm")
	_button("Not now").pressed.emit()
	await _frames(4)
	check("Not now: nothing made, back to the pacts", Pacts.all(w).is_empty() and _title() == "Pacts · " + BN, _title())
	_button("Offer protection").pressed.emit()
	await _frames(4)
	_button("Offer it").pressed.emit()
	await _frames(4)
	check("offered: the answer comes back with its reason", m.hud._toast.text.begins_with("Osric: yes ·"), m.hud._toast.text)
	check("the pact is made at 15%", Pacts.protector_of(w, B) == home and int(Pacts.all(w)[0].tithe) == 15, "%s" % [Pacts.all(w)])
	check("the sheet shows the pact", _button("Protects " + BM) != null, _texts())
	await _shot("pact_made")
	m.sheet.close()

	# Someone else's: C protects D
	var eh = _adult(w, defs, "Wulf", C, ["bold"])
	Trouble.place_entity(w, C).ai["head"] = eh.id
	Pacts.make(w, defs, "protection", C, D, 20, true, "demanded")

	# Realm (0.72: the button over Pack, where Zoom was; it was Menu → Realm), and the menu still fits
	m._open_menu()
	await _frames(6)
	var sc: ScrollContainer = m.menu._scroll
	check("menu: still fits the screen", sc.get_child(0).size.y <= sc.size.y + 0.5, "%s > %s" % [sc.get_child(0).size.y, sc.size.y])
	await _shot("menu")
	m.menu.hide()
	var realm_b = m.hud.realm_button
	check("a Realm button on the map's screen, over Pack", realm_b != null and realm_b.is_visible_in_tree() and String(realm_b.text) == "Realm")
	realm_b.pressed.emit()
	await _frames(6)
	check("Realm opens", _title() == "Realm", _title())
	var mine = _button("Protects " + BM)
	check("the village's pact: tithe, days to the next, standing, threats", mine != null and Rows.chips(mine).size() >= 4 and Rows.chips(mine)[0][1] == "15%" and String(Rows.chips(mine)[1][1]).ends_with("d"),
			"%s" % [Rows.chips(mine) if mine != null else _texts()])
	await _shot("realm")
	m._open_realm("elsewhere")   # 1.3 (realm_tabs): others' pacts are on the Elsewhere tab
	await _frames(4)
	check("others' pacts under Elsewhere", _button(Places.label(w, C)) != null and _button("Protects " + BM) == null, "%s / %s" % [_labels(), _texts()])
	m._open_realm("home")
	await _frames(4)
	mine = _button("Protects " + BM)
	mine.pressed.emit()
	await _frames(4)
	check("a pact's card: what it is, and End it", _title() == "Protects " + BM and _button("End it") != null and _labels().contains("15%"), "%s: %s" % [_title(), _texts()])
	await _shot("pact_card")
	_button("End it").pressed.emit()
	await _frames(4)
	check("End it is a second tap, Not now first", _title() == "End the pact?" and _texts().find("Not now") < _texts().find("End it"), "%s %s" % [_title(), _texts()])
	await _shot("pact_end_confirm")
	_button("End it").pressed.emit()
	await _frames(4)
	check("ended: gone from the Realm", Pacts.protector_of(w, B) == "" and _title() == "Realm" and _button("Protects " + BM) == null, "%s %s" % [_title(), _texts()])
	check("under threat: it was ended under threat", String(m._last_event("pact_ended").data.why) == "under_threat", "%s" % [m._last_event("pact_ended")])
	m.sheet.close()
	m.menu.hide()

	# The map: the lines, the protected tinted
	Pacts.make(w, defs, "protection", home, B, 10, false, "offered")
	Pacts.make(w, defs, "alliance", home, C, 0, false, "allied")
	for pl in [home, B, C, D]:
		Explore.reveal(w, defs, Places.area(w, pl).get_center(), 24)
	m._open_realm()
	await _frames(4)
	check("no Map on the Realm (1.3.2: it shut the sheet, with no way back)", _button("Map") == null, _texts())
	m.sheet.close()
	m.menu.hide()
	m.minimap.toggle()
	await _frames(8)
	check("the map opens with the pacts drawn", m.minimap.visible, "")
	await _shot("minimap_pacts")
	m.minimap.toggle()
	await _frames(2)

	# A head asking the player's village: a petition
	Pacts.end(w, defs, Pacts.between(w, home, B), "honest", home)
	Trouble.place_entity(w, B).ai.erase("pact_rest")
	Social.shift(w, bh.id, pc.id, 40.0 - Social.opinion(w, bh.id, pc.id))   # (left in danger, they thought less of you: made up since)
	Pacts.consider(w, defs, B, false)
	await _frames(6)
	var pet := Petitions.pending(w)
	check("their head asks: a petition", String(pet.get("kind", "")) == "pact", "%s" % [pet])
	if not m.sheet.visible:
		m._open_petition()
		await _frames(4)
	check("the petition's sheet: take them under your protection", _button("Take them under your protection") != null, "%s: %s" % [_title(), _texts()])
	await _shot("petition")
	var take = _button("Take them under your protection")
	take.pressed.emit()
	await _frames(2)
	check("a petition's answer asks again first (Tap again)", Pacts.protector_of(w, B) == "" and Sure.armed(take), take.text)
	take.pressed.emit()
	await _frames(4)
	check("accepted: a pact", Pacts.protector_of(w, B) == home, "%s" % [Pacts.all(w)])

	# Help
	var page: String = Help.text("pacts", defs)
	check("Help has the page, titled", Help.TITLES.get("pacts", "") == "Pacts and fealty" and page.contains("Realm") and page.contains("tithe"), page.substr(0, 80))
	if m.sheet.visible:
		m.sheet.close()
	_finish()
