extends SceneTree
## 0.97 on the real screen (the designer: "Sometimes I wake up in the morning and my favour is down from
## 100 to like 30. I can't tell why"):
##  1. Menu → Faith: the god, favour, and each change to it newest first (an offering's +, an
##     answered prayer's cost), and the night's fade said as a rule;
##  2. a night in which a prayer is answered: on waking, a line says how favour moved and why;
##  3. the answered-prayer toast says what it cost.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_faith097_check.gd -- --world-dir /abs/dir --no-new-world

const Palette := preload("res://view/palette.gd")
const Clock := preload("res://sim/core/clock.gd")
const Gods := preload("res://sim/systems/gods.gd")
const FaithLog := preload("res://view/faith_log.gd")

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
	var g: String = Gods.ids(defs)[0]
	m._command({"type": "set_god", "god": g})
	m.sheet.close()
	check("the player follows a god", Gods.of(pc) == g, Gods.of(pc))
	pc.ai[Gods.KEY]["f"] = 60
	w.record("offering", [pc.id], {"g": g, "item": "berries", "shrine": -1, "add": 7}, true)
	w.record("prayer_answered", [pc.id], {"g": g, "k": "nerve"}, true)
	m._announce_events()
	await _frames(3)
	var cost: int = int(Gods.cfg(defs).answer_cost)
	check("3: the answered-prayer toast says its cost", _toasts().contains("It cost %d favour" % cost), _toasts().right(300))
	# 1. Menu -> Faith
	m.menu.faith_button.pressed.emit()
	await _frames(4)
	var t := _sheet_text()
	check("1: Menu has Faith, and it opens the Faith sheet", m.sheet.visible and t.contains("Favour, lately"), t.left(300))
	var fp: Rect2 = m.sheet._panel.get_global_rect()   # 0.98 (the designer: "just make it full screen")
	var fbar: float = m.sheet.top_bar.get_global_rect().end.y if m.sheet.top_bar != null else 0.0
	check("1: the Faith sheet opens up to the top bar", fp.position.y - fbar < 60.0 and fp.size.y > m.get_viewport().get_visible_rect().size.y * 0.6, "panel top %.0f, bar end %.0f, height %.0f" % [fp.position.y, fbar, fp.size.y])
	check("1: an answered prayer and its cost", t.contains("answered your prayer") and t.contains("−%d" % cost), t.left(600))
	check("1: an offering's gain", t.contains("An offering of") and t.contains("+7"), t.left(600))
	check("1: the night's fade said", t.contains("fades a little each night"), t.left(600))
	# 0.99 (favour_bar_colour; the designer: "the bar is red, which implies bad, but 100 favour is
	# good"): the favour bar is green, as every bar where more is better
	var bars: Array = m.sheet._rows.find_children("*", "Control", true, false).filter(func(c): return c.get_script() != null and "frac" in c and "colour" in c and c.is_visible_in_tree())
	check("1: the favour bar is green, not red or orange", not bars.is_empty() and bars.all(func(b): return b.colour == Palette.GOOD), str(bars.map(func(b): return b.colour.to_html(false))))
	m.sheet.close()
	# 2. a night with a prayer answered in it
	pc.ai[Gods.KEY]["f"] = 100
	pc.ai[Gods.KEY].erase("o")
	var c: Dictionary = Gods.cfg(defs)
	var was_chance = c.answer_chance
	c.answer_chance = 1.0
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.needs["rest"] = 20.0
	w.time = (Clock.day(w.time) + 1) * Clock.DAY + 22 * Clock.HOUR
	m._on_sleep()
	var waited := 0
	while (m._sleeping or not m._night.is_empty()) and waited < 6000:
		await process_frame
		waited += 1
	await _frames(30)
	c.answer_chance = was_chance
	var answered: bool = w.events.any(func(ev): return String(ev.kind) == "prayer_answered" and (ev.who as Array).has(pc.id) and int(ev.t) > w.time - Clock.DAY)
	check("2: a prayer was answered in the night", answered, "favour %d" % Gods.favour(pc))
	check("2: waking says how favour moved, and why", _toasts().contains("in the night:") and _toasts().contains("answered your prayer"), _toasts().right(500))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
