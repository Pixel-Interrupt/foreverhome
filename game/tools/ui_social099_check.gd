extends SceneTree
## 0.99 social, on the real screen:
##  1. (chat_wears) the Talk sheet's chat row says how much a further chat counts today ("(counts
##     half)", "(counts a quarter)"); the third chat toasts "X is getting a bit tired of talking to
##     you."; after it Chat is greyed in its place over the tabs, with those words (1.3, talk_sheet_redo);
##  2. (befriend_odds) "Ask to be friends" shows the chance the ask rolls, once they think 30 of you;
##  3. (chores_regard) at another household's store the pack sheet says what you store is kept for
##     you, a tap on Theirs turns it, and water stored then is a hand lent (its toast);
##  4. (asked_to_teach) a friend's ask to be taught is a card: the words, why, and what yes does.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_social099_check.gd -- --world-dir /abs/dir --no-new-world

const Fellowship := preload("res://sim/systems/fellowship.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Clock := preload("res://sim/core/clock.gd")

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


## Every word on the sheet, folded rows too.
func _sheet_all() -> String:
	var bits := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		if not c.is_queued_for_deletion():
			bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion():
			bits.append("[%s]" % b.text)
	return " | ".join(bits)


func _button(words: String) -> Button:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if not nd.is_queued_for_deletion() and String(nd.text).begins_with(words):
			return nd
	return null


func _who(w, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].alive:
			return w.entities[id]
	return null


func _fed(defs, e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0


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
	_fed(defs, pc)
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	m._announce_events()
	# 1. chats wear
	# (a fresh world's folk have drawn names: the first other person anywhere, and one of another
	# village with a store there)
	var home_pc: String = Places.home_id(w, pc)
	var hale = null
	var orrin = null
	var their_home := ""
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or not e.alive or e.id == pc.id:
			continue
		if hale == null:
			hale = e
		var h: String = Places.home_id(w, e)
		if orrin == null and h != "" and h != home_pc and Places.area(w, h).has_area() and Places.store(w, defs, e, Places.area(w, h)) != null:
			orrin = e
			their_home = h
	check("1: someone to talk to", hale != null, "")
	if hale != null:
		hale.action = null
		_fed(defs, hale)
		pc.pos = hale.pos + Vector2i(1, 0)
		m._open_talk(hale)
		await _frames(6)
		var t := _sheet_all()
		check("1: the day's first chat counts full", t.contains("[Chat for a while]"), t.left(600))
		m.sheet.close()
		Social.chatted(w, defs, pc.id, hale.id)
		m._open_talk(hale)
		await _frames(6)
		t = _sheet_all()
		check("1: a second chat counts half", t.contains("Chat for a while (counts half)"), t.left(600))
		m.sheet.close()
		Social.chatted(w, defs, pc.id, hale.id)
		m._open_talk(hale)
		await _frames(6)
		t = _sheet_all()
		check("1: a third counts a quarter", t.contains("Chat for a while (counts a quarter)"), t.left(600))
		m.sheet.close()
		Social.chatted(w, defs, pc.id, hale.id)
		m._announce_events()
		await _frames(4)
		check("1: the third chat toasts that they're tired of talking", _toasts().contains("%s is getting a bit tired of talking to you." % hale.name), _toasts().right(400))
		m._open_talk(hale)
		await _frames(6)
		t = _sheet_all()
		# 1.3 (talk_sheet_redo): Chat stays over the tabs, greyed in its place with why (never folded away)
		var chat_b: Button = null
		for b in m.sheet._foot.find_children("*", "Button", true, false):
			if b.has_meta("talk_chat") and not b.is_queued_for_deletion():
				chat_b = b
		check("1: then Chat is greyed over the tabs, with why", chat_b != null and chat_b.disabled and t.contains("%s is getting a bit tired of talking to you" % hale.name), t.left(1500))
		m.sheet.close()
	# 2. the befriend chance
	check("2: someone of another village", orrin != null, "")
	if orrin != null:
		orrin.action = null
		_fed(defs, orrin)
		pc.pos = orrin.pos + Vector2i(1, 0)
		for b in Social.bonds_between(w, pc.id, orrin.id, "friend"):
			w.bonds.erase(b)
		w.touch_bonds()
		orrin.ai.erase("asked_friend")
		w.opinions[Vector2i(orrin.id, pc.id)] = 40.0
		m._open_talk(orrin)
		await _frames(6)
		var t := _sheet_all()
		var shown := "Ask to be friends (%d%% chance)" % Requests.befriend_chance(w, pc, orrin)
		check("2: befriending shows the ask's own chance", t.contains(shown) and shown.contains("70%"), shown + " / " + t.left(900))
		m.sheet.close()
	# 3. their store: water stored there is theirs (designer 2026-12-22: always)
	if orrin != null:
		var store = Places.store(w, defs, orrin, Places.area(w, their_home))
		check("3: their village has a store", store != null, "")
		if store != null:
			var fp: Array = defs.get_def("structures", store.type).footprint
			pc.pos = Places.free_beside(w, Rect2i(int(store.pos[0]), int(store.pos[1]), int(fp[0]), int(fp[1])), pc.pos)
			Inventory.add(pc.inventory, "water", Kindness.CHORE_LOAD)
			w.ledger_change("water", Kindness.CHORE_LOAD)
			m._pack_tab = "pack"
			m._open_pack()
			await _frames(6)
			var t := _sheet_all()
			check("3: at their store, the sheet says water, firewood, food, or feed stored here is theirs", t.contains("Water, firewood, food, or feed you store here is ") and t.contains("Anything else is kept for you.") and not t.contains("[Theirs]"), t.left(900))
			m.sheet.close()
			var before: float = Social.opinion(w, orrin.id, pc.id)
			m._command({"type": "store", "item": "water", "qty": Kindness.CHORE_LOAD})
			m._announce_events()
			await _frames(4)
			check("3: water stored as theirs is a hand lent", Social.opinion(w, orrin.id, pc.id) > before and _toasts().contains("They'll think the better of you for it."), "%s -> %s; %s" % [before, Social.opinion(w, orrin.id, pc.id), _toasts().right(300)])
	# 4. a friend asks to be taught
	if orrin != null:
		var folk: Array = Places.members(w, their_home).filter(func(o): return o.alive and o.kind == "person")
		for o in folk:
			o.skills.erase("medicine")
			o.learning.erase("medicine")
		var inj: String = defs.ids("injuries")[0]
		folk[-1].injuries.append({"id": inj, "since": w.time - Clock.HOUR, "treated": false})
		pc.skills["medicine"] = 25.0
		pc.pos = orrin.pos + Vector2i(1, 0)
		orrin.ai.erase("commit")
		orrin.ai.erase("offered_at")
		w.opinions[Vector2i(orrin.id, pc.id)] = 40.0
		if Social.bonds_between(w, pc.id, orrin.id, "friend").is_empty():
			Social.form(w, "friend", orrin.id, pc.id)
		Fellowship._need_day = -1   # (what a village needs is read once a day, and today's may have been read before the hurt)
		var learn: Dictionary = {}
		for o in Offers.candidates(w, defs, orrin):
			if String(o.get("what", "")) == "learn":
				learn = o
		check("4: a friend, their village sick with no healer, would ask", not learn.is_empty(), "%s; their village needs %s" % [Offers.candidates(w, defs, orrin), Fellowship.village_needs(w, defs, their_home)])
		if not learn.is_empty():
			Offers.make(w, defs, orrin, learn)
			m.sheet.close()
			m._open_offer()
			await _frames(8)
			var t := _sheet_all()
			check("4: the card says what they ask and why", t.contains("%s asks you to teach them" % orrin.name) and t.to_lower().contains("medicine") and t.contains("has sick and no healer"), t.left(900))
			check("4: and what yes does", t.contains("Accept, and you teach them now") and t.contains("[Accept]"), t.left(900))
			m.sheet.close()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
