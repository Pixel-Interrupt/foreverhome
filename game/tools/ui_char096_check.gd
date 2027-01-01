extends SceneTree
## 0.96 on the real screen:
##  1. creation: the god's page between what you live for and Ready: No god and the six gods, each
##     with its tarot card and its pros and cons; a tap chooses; Ready says it;
##  2. the head's card: a villager breaks the covenant of the village the player heads three times:
##     a modal card "<village>'s covenant" with Tell them to leave and Let it go; told, the toast is
##     "You told <them> to leave ..."; the old toast no longer reads the player as the breaker;
##  3. Talk: the head sees "Tell <them> to leave" (with an icon) on one of their village; a confirm
##     card; not shown to one who doesn't head it;
##  4. the Almanac's sickness page says how to treat it;
##  5. the Character sheet's large picture, in what they have on.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_char096_check.gd -- --world-dir /abs/dir --no-new-world --made-map

const Places := preload("res://sim/systems/places.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Moving := preload("res://sim/systems/moving.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Palette := preload("res://view/palette.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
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


func _toasts() -> String:
	return " | ".join(m.hud.history.map(func(h): return String(h.text)))


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			bits.append("[%s]" % b.text)
	return " | ".join(bits)


func _button(words: String) -> Button:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if not nd.is_queued_for_deletion() and nd.is_visible_in_tree() and String(nd.text).begins_with(words):
			return nd
	return null


func _texts(node: Node) -> String:
	var bits := PackedStringArray()
	for c in node.find_children("*", "Label", true, false):
		bits.append(c.text)
	return " | ".join(bits)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	m._announce_events()
	await _creation(w, defs)
	await _card(w, defs, pc)
	await _talk(w, defs, pc)
	await _almanac(w, defs)
	await _portrait(w, defs, pc)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _creation(w, defs) -> void:
	m._open_creation()
	await _frames(12)
	var c = m._creating
	check("1: the creation pages are up", is_instance_valid(c) and c.pages.has("god") and c.pages.find("god") == c.pages.find("aim") + 1 and c.pages.find("ready") == c.pages.find("god") + 1, "%s" % [c.pages if is_instance_valid(c) else []])
	if not is_instance_valid(c):
		return
	c.show_page(c.pages.find("god"))
	await _frames(4)
	var cards := 0
	for tr in c.find_children("*", "TextureRect", true, false):
		if tr.has_meta("god_card") and tr.texture != null and tr.custom_minimum_size.y >= 64:
			cards += 1
	check("1: six gods, each its card, a decent size", cards == 6, "%d" % cards)
	check("1: No god is offered", c._choices.has("god:") and c._choices.has("god:sower"), str(c._choices.keys()))
	var t := _texts(c)
	check("1: each says what it gives and asks", t.contains("Answered prayers") and t.contains("Taboo: letting food rot") and t.contains("No taboo to keep") and t.contains("No prayers answered"), t.left(600))
	c.tap("god:sower")
	await _frames(2)
	check("1: a tap chooses", String(c.choice.get("god", "")) == "sower" and String(c.opts().pc.get("god", "x")) == "sower", str(c.choice.get("god")))
	c.next()
	await _frames(4)
	check("1: Ready says the god", c.pages[c.page] == "ready" and _texts(c).contains("The Sower"), _texts(c).left(300))
	m._close_creation()
	await _frames(20)


func _home(w, pc) -> String:
	var h := Places.home_id(w, pc)
	if h != "" and w.place_ids.has(h):
		return h
	return String(w.map.places[0].id)


func _card(w, defs, pc) -> void:
	var P := _home(w, pc)
	pc.born = w.time - 25 * Clock.year_seconds(defs.config.calendar)
	if Places.home_id(w, pc) != P:
		Moving.move(w, defs, pc, P, "check")
	w.entities[int(w.place_ids[P])].ai["head"] = pc.id
	w.entities[int(w.place_ids[P])].ai[Covenant.KEY] = {"id": "no_felling", "by": pc.id}
	var b = Chronicle._new_adult(w, defs, "Mabel", w.time - 30 * Clock.year_seconds(defs.config.calendar), P)
	b.tier = 1
	b.pos = pc.pos + Vector2i(1, 0)
	m._announce_events()
	m.sheet.close()
	await _frames(2)
	for k in Covenant.TOLD_AT:
		Covenant.act(w, defs, b, "fell", pc.pos)
	m._announce_events()
	await _frames(6)
	var t := _sheet_text()
	check("2: a card for the head", m.sheet.visible and m.sheet._name.ends_with("covenant") and t.contains("Mabel has broken") and t.contains("three times"), "%s / %s" % [m.sheet._name, t.left(400)])
	check("2: Tell them to leave, and Let it go", _button("Tell them to leave") != null and _button("Let it go") != null, t.left(400))
	check("2: nobody told her for the player", w.events.filter(func(ev): return ev.kind == "told_to_leave").is_empty(), "")
	if m._command({"type": "petition", "choice": "tell"}):
		m.sheet.close()
	m._announce_events()
	await _frames(2)
	var ts := _toasts()
	check("2: the toast says you told her", ts.contains("You told Mabel to leave") and not ts.contains("You've broken its covenant"), ts.right(300))
	# the old toast's fault: a villager told by someone, the player only watching
	var o = Chronicle._new_adult(w, defs, "Olwen", w.time - 30 * Clock.year_seconds(defs.config.calendar), P)
	w.record("told_to_leave", [b.id, o.id], {"place": P, "cov": "no_felling", "lives": true}, true)
	m._announce_events()
	await _frames(2)
	ts = _toasts()
	check("2: someone else told is not you breaking it", not ts.contains("You've broken its covenant"), ts.right(300))
	w.record("told_to_leave", [b.id, pc.id], {"place": P, "cov": "no_felling", "lives": true}, true)
	m._announce_events()
	await _frames(2)
	var last: Dictionary = m.hud._stack[m.hud._stack.size() - 1] if not m.hud._stack.is_empty() else {}
	check("2: told yourself, it is your breaking (red)", String(last.get("text", "")).begins_with("You've broken its covenant") and last.get("colour") == Palette.DANGER, str(last))
	pc.ai.erase(load("res://sim/systems/bent.gd").UNWELCOME)


func _talk(w, defs, pc) -> void:
	var P := _home(w, pc)
	var y = Chronicle._new_adult(w, defs, "Ysolt", w.time - 30 * Clock.year_seconds(defs.config.calendar), P)
	y.tier = 1
	y.pos = pc.pos + Vector2i(0, 1)
	m.sheet.close()
	m._open_talk(y)
	await _frames(4)
	var b := _button("Tell Ysolt to leave")
	check("3: the head sees Tell them to leave, with an icon", b != null and b.icon != null and not b.disabled, _sheet_text().left(500))
	if b != null:
		b.pressed.emit()
		await _frames(4)
		check("3: a confirm card", m.sheet._name == "Tell Ysolt to leave?" and _button("Tell them to leave") != null and _button("Not now") != null, _sheet_text().left(300))
		_button("Tell them to leave").pressed.emit()
		await _frames(4)
		check("3: told", y.ai.has(load("res://sim/systems/bent.gd").UNWELCOME), "")
	w.entities[int(w.place_ids[P])].ai["head"] = y.id
	var z = Chronicle._new_adult(w, defs, "Zenna", w.time - 30 * Clock.year_seconds(defs.config.calendar), P)
	z.tier = 1
	z.pos = pc.pos + Vector2i(-1, 0)
	m.sheet.close()
	m._open_talk(z)
	await _frames(4)
	check("3: not for one who doesn't head it", _button("Tell Zenna to leave") == null, _sheet_text().left(300))
	m.sheet.close()


func _almanac(w, defs) -> void:
	var t: String = m._almanac_words("disease:fever")
	check("4: the sickness page says how to treat it", t.contains("How to treat it") and t.contains("Medicine") and t.contains("abed") and t.contains("fever draught"), t)
	check("4: its stages in order", t.contains("flushed, burning, then sinking"), t.left(300))


func _portrait(w, defs, pc) -> void:
	w.ledger_change("spear", 1)
	Inventory.add(pc.inventory, "spear", 1)
	pc.action = null
	m.sheet.close()
	m._open_character()
	await _frames(4)
	var big = null
	for tr in m.sheet.find_children("*", "TextureRect", true, false):
		if tr.has_meta("portrait"):
			big = tr
	check("5: a large picture on the sheet", big != null and big.texture != null and big.custom_minimum_size.y >= 120 and big.is_visible_in_tree(), str(big.custom_minimum_size if big != null else null))
	var t := _sheet_text()
	check("5: in what they have on", t.contains("As you look now:") and t.contains("spear"), t.left(500))
	m.sheet.close()
	# 0.97 (the designer): a villager's Talk sheet shows their large picture too
	var other = null
	for o in w.living_people():
		if o.id != pc.id and o.kind == "person":
			other = o
			break
	if other != null:
		m._open_talk(other, "about")   # (1.3, talk_sheet_redo: how they look is the About tab's first line)
		await _frames(4)
		var theirs = null
		var header = null
		for tr in m.sheet.find_children("*", "TextureRect", true, false):
			if tr.has_meta("portrait"):
				if m.sheet._pinned.is_ancestor_of(tr):
					header = tr
				else:
					theirs = tr
		check("5: About has no large picture (1.6, one_portrait: a tap on the small one opens it)", theirs == null, "")
		# 1.3 (talk_sheet_redo): and a small one heads the sheet on every tab, beside who they are, scaled
		# a whole number of times (at least twice its pixels) to near the header's size (TALK_PORTRAIT_PX)
		check("5: and a small one in the header", header != null and header.texture != null and header.custom_minimum_size.y >= 2 * header.texture.get_height(), str(header.custom_minimum_size if header != null else null))
		header.get_parent().pressed.emit()
		await _frames(4)
		theirs = null
		for tr in m.sheet.find_children("*", "TextureRect", true, false):
			if tr.has_meta("portrait") and tr.is_visible_in_tree() and not tr.is_queued_for_deletion():
				theirs = tr
		check("5: a villager's Talk sheet has their large picture", theirs != null and theirs.texture != null and theirs.custom_minimum_size.y >= 120, str(theirs.custom_minimum_size if theirs != null else null))
		check("5: said as theirs", _sheet_text().contains("As %s looks now:" % other.name), _sheet_text().left(400))
		m.sheet.close()
