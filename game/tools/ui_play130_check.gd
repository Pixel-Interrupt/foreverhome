extends SceneTree
## 1.3: the designer's playtest of 1.2.1 (2026-12-26), on the real screen, headless, on any world
## (an empty dir founds one):
##  1. name_centred: every name on the map is centred over its sprite, the player's too, and a name
##     made longer than its box stays centred (one sat off to the right).
##  2. first_day: a new character's page ("Your first day") opens once as they wake into the world, with
##     nothing to choose straight away; after the apprenticeship card ("Into the world") when there is
##     one; with the help dreams' setting off too, and without its "turn this off" note; never again
##     (nor in the help dreams' rotation), and never for a character from before it.
##  3. talk_nothing_needed: a villager's Talk sheet says what they need of the player under "What they
##     need", against Chat (1.3, talk_sheet_redo: the About tab's last section): what to hand over when they're hungry, their household's chores nobody is
##     on (to the chore board); someone who needs nothing has the greyed "Doesn't need anything right now".
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_play130_check.gd -- --world-dir /abs/dir --help-dreams
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Apprentice := preload("res://sim/systems/apprentice.gd")
const HelpDreams := preload("res://sim/systems/help_dreams.gd")
const ScreenSettings := preload("res://view/screen_settings.gd")
const BetweenScreens := preload("res://view/between_screens.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Duel := preload("res://tools/duel_lib.gd")

var m
var n := 0
var failed := 0
var was_dreams := true


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	var w = m.world
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
		10:
			_names()
		14:
			_first_day_a()
		18:
			_first_day_b()
		22:
			_first_day_c()
		24:
			_nothing_needed()
		26:
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


# --- 1 -------------------------------------------------------------------------------------------

## How far a name's box sits off its sprite's centre (its parent's origin), in world px.
static func _off(l: Label) -> float:
	return absf(l.position.x + l.size.x * 0.5)


func _names() -> void:
	var mv = m.map_view
	var pc_l: Label = mv._pc_label
	check("1: name_centred: the player's name is centred over them ('%s', %.1f px off)" % [pc_l.text, _off(pc_l)], _off(pc_l) <= 0.5,
			"box at %s, %s wide" % [pc_l.position, pc_l.size])
	var bad: Array = []
	for id in mv._labels:
		var l: Label = mv._labels[id]
		if _off(l) > 0.5:
			bad.append("%s %.1f px" % [l.text, _off(l)])
	check("1: every villager's name is centred over them (%d names)" % mv._labels.size(), bad.is_empty() and not mv._labels.is_empty(), ", ".join(bad))
	# a name longer than any box: a villager renamed, as a long name with "+ " and a count would be
	var id: int = -1
	for k in mv._labels:
		id = k
		break
	var e = m.world.entities[id]
	var was: String = e.name
	e.name = "Marigold Hearthmarrow"
	mv._set_label_text(id)
	var l2: Label = mv._labels[id]
	check("1: a long name stays centred (%.0f px wide, %.1f px off)" % [l2.size.x, _off(l2)], l2.size.x > 60.0 and _off(l2) <= 0.5, "box at %s, %s" % [l2.position, l2.size])
	e.name = was
	mv._set_label_text(id)
	check("1: and its box is the usual width again when the name is short", _off(mv._labels[id]) <= 0.5 and mv._labels[id].size.x >= 60.0, "%s" % [mv._labels[id].size])


# --- 2 -------------------------------------------------------------------------------------------

func _page_topic() -> String:
	return m.between_ui.topic() if m.between_ui != null and m.between_ui.visible else ""


func _first_day_a() -> void:
	var pc = m.world.pc_entity()
	check("2: a character from before first_day never sees it", not pc.ai.has(m.FIRST_DAY) and not m._first_day(), "%s" % [pc.ai.get(m.FIRST_DAY)])
	check("2: it is no help dream of the rotation", not "first_day" in HelpDreams.TOPICS and BetweenScreens.HELP.has("first_day"), "")
	was_dreams = ScreenSettings.is_help_dreams_on()
	ScreenSettings.set_help_dreams(false)
	pc.ai.erase(Apprentice.DUE)
	m._first_day_due()
	check("2: a new character's page is due from the start", int(pc.ai.get(m.FIRST_DAY, -1)) == 0, "%s" % [pc.ai.get(m.FIRST_DAY)])
	m.sheet.close()
	m._after_dream()
	check("2: waking with nothing to choose, 'Your first day' opens (help dreams off)", _page_topic() == "first_day" and m.between_ui._title.text == "Your first day",
			"page '%s', title '%s'" % [_page_topic(), m.between_ui._title.text if m.between_ui != null else ""])
	var body: String = m.between_ui._body.text if m.between_ui != null else ""
	check("2: it says what to do first: needs, then the villagers' needs, talking, and the chore board", "needs first" in body and "villagers" in body and "chore board" in body, body)
	check("2: and that the flag marks your hut, but you may sleep wherever there's space", "flag marks your hut" in body and "wherever there's space" in body, body)
	check("2: the tutorial's needs page says friends teach skills, recipes, and spells", String(BetweenScreens.PAGES[0].body).contains("skills, recipes, and spells"), String(BetweenScreens.PAGES[0].body))
	check("2: and doesn't say it can be turned off", m.between_ui.note_words() == "", m.between_ui.note_words())
	check("2: it is marked shown as it opens", int(pc.ai.get(m.FIRST_DAY, -1)) == 1, "%s" % [pc.ai.get(m.FIRST_DAY)])
	m.between_ui.finish()


func _first_day_b() -> void:
	var pc = m.world.pc_entity()
	m._after_dream()
	m._first_day_due()
	check("2: shown once: never again for that character", _page_topic() == "" and int(pc.ai.get(m.FIRST_DAY, -1)) == 1 and not m._first_day(), "page '%s'" % _page_topic())
	# a newcomer with an apprenticeship to choose: the card first, the page as they go into the world
	pc.ai.erase(m.FIRST_DAY)
	pc.ai.erase(Apprentice.KEY)
	Apprentice.mark_due(pc)
	m._first_day_due()
	m._after_dream()
	check("2: with an apprenticeship to choose, its card comes first, not the page", _page_topic() == "" and m.sheet.visible and int(pc.ai.get(m.FIRST_DAY, -1)) == 0,
			"page '%s', sheet %s" % [_page_topic(), m.sheet.visible])
	var opts: Array = Apprentice.choices(m.defs, pc)
	m.appr_ui._take(String(opts[0]))
	var into: Button = null
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and String(b.text).begins_with("Into the world"):
			into = b
	check("2: the apprenticeship told, 'Into the world'", into != null, "")
	if into != null:
		into.pressed.emit()


func _first_day_c() -> void:
	var pc = m.world.pc_entity()
	check("2: 'Into the world' opens 'Your first day'", _page_topic() == "first_day" and int(pc.ai.get(m.FIRST_DAY, -1)) == 1, "page '%s'" % _page_topic())
	if m.between_ui != null:
		m.between_ui.finish()
	ScreenSettings.set_help_dreams(was_dreams)


# --- 3 -------------------------------------------------------------------------------------------

func _buttons() -> Array:
	return m.sheet.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not _going(b))


## A row of a sheet closed this frame (freed at its end) is not on the sheet.
func _going(nd: Node) -> bool:
	while nd != null and nd != m.sheet:
		if nd.is_queued_for_deletion():
			return true
		nd = nd.get_parent()
	return false


func _texts(b: Button) -> String:
	var t := String(b.text)
	for l in b.find_children("*", "Label", true, false):
		t += " " + String(l.text)
	return t


func _find(words: String) -> Button:
	for b in _buttons():
		if _texts(b).contains(words):
			return b
	return null


func _sheet_text() -> String:
	var t := ""
	for l in m.sheet.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and not _going(l):
			t += String(l.text) + " | "
	return t


func _nothing_needed() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var chores_b: Button = null
	var none_who = null
	var with_chores = null
	for e in w.living_people():
		if e.id == w.pc or e.kind != "person" or e.hostile or e.pos == null:
			continue
		m.sheet.close()
		m._open_talk(e, "about")   # 1.3 (talk_sheet_redo): What they need is on the About tab
		var nb := _find("Doesn't need anything right now")
		var cb := _find("Their household's chores")
		if nb != null and none_who == null:
			none_who = e
			check("3: someone who needs nothing: the row is greyed (%s)" % e.name, nb.disabled and nb.has_meta("nothing_needed"), "")
			check("3: and nothing else under What they need", cb == null and _find("Treat ") == null, _sheet_text().substr(0, 400))
		if cb != null and with_chores == null:
			with_chores = e
			chores_b = cb
			check("3: a villager whose household has chores: the chore board, and no greyed row (%s)" % e.name, nb == null and not cb.disabled, _texts(cb))
		if none_who != null and with_chores != null:
			break
	check("3: found someone with chores at home", with_chores != null, "")
	if none_who == null:
		# (every household of a fresh world has some chore nobody is on): a stranger passing through,
		# fed and well, with no home and so no chores
		var at: Vector2i = pc.pos + Vector2i(0, 1) if w.map.walkable(pc.pos + Vector2i(0, 1)) else pc.pos
		var st = Duel.person(w, m.defs, "Stranger", at, [], "defensive", "melee")
		for k in st.needs:
			st.needs[k] = 100.0
		m.sheet.close()
		m._open_talk(st, "about")
		var nb := _find("Doesn't need anything right now")
		check("3: someone who needs nothing (a stranger, fed and well): the row is greyed", nb != null and nb.disabled and nb.has_meta("nothing_needed"), _sheet_text().substr(0, 400))
		check("3: and nothing else under What they need", _find("Their household's chores") == null and _find("Give Stranger something") == null, _sheet_text().substr(0, 400))
	if chores_b != null:
		chores_b.pressed.emit()
		check("3: it opens their chore board", m.sheet.visible and String(m.sheet._title.text).begins_with("Chores"), String(m.sheet._title.text))
	# someone hungry beside the player, who carries food: what to hand over, under What they need
	var who = none_who if none_who != null else with_chores
	if who == null:
		check("3: a villager to try", false, "")
		return
	who.pos = pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos
	who.needs["food"] = 35.0
	Inventory.add(pc.inventory, "berries", 6)
	w.ledger_change("berries", 6)
	m.sheet.close()
	m._open_talk(who, "about")
	var heading_at := _sheet_text().find("What they need")
	var about_at := _sheet_text().find("About %s" % who.name)
	# 1.3 (talk_sheet_redo): Chat is over the tabs at the foot now, so "up under Chat" is the About tab's last
	# section, against it
	check("3: 'What they need' comes after 'About', against Chat", heading_at >= 0 and (about_at < 0 or heading_at > about_at), "%d %d" % [heading_at, about_at])
	var fav: Button = null
	for b in _buttons():
		if not b.disabled and _texts(b).contains("Give %s something to eat" % who.name):
			fav = b
			break
	check("3: hungry, with berries in your pack: something to hand over, and no greyed row (%s)" % who.name, fav != null and _find("Doesn't need anything right now") == null, _sheet_text().substr(0, 500))
	m.sheet.close()
