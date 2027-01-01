extends SceneTree
## 0.54.2: the player's nature on the real screen, headless: the Character sheet's "Your nature"
## (nothing yet, then a held trait as a chip and the ones forming as bars with what earned them,
## the rules behind a tap), the Help topic, the history's line and the toast.
## tests/test_traits0542.py runs it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_traits0542_check.gd -- --world-dir /abs/dir

const Nature := preload("res://sim/systems/nature.gd")
const Help := preload("res://view/help.gd")

var m
var n := 0
var failed := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _text() -> String:
	var out := PackedStringArray()
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if not l.is_queued_for_deletion():
			out.append(l.text)
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion():
			out.append(b.text)
	return "\n".join(out)


func _metas(kind: String) -> Array:
	return m.sheet._rows.find_children("*", "Control", true, false).filter(func(c): return c.has_meta(kind) and not c.is_queued_for_deletion() and not c.get_parent().is_queued_for_deletion()).map(func(c): return String(c.get_meta(kind)))


func _press_on(c: Control) -> bool:
	m.sheet._detail.visible = false
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)
	return m.sheet._detail.visible


func _tap_more(start: String) -> bool:
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if l.text.begins_with(start) and not l.is_queued_for_deletion():
			return _press_on(l)
	return false


func _tap_meta(kind: String, title: String) -> bool:
	for c in m.sheet._rows.find_children("*", "Control", true, false):
		if c.has_meta(kind) and String(c.get_meta(kind)) == title and not c.is_queued_for_deletion():
			return _press_on(c)
	return false


func _process(_delta: float) -> bool:
	n += 1
	var w = m.world
	var pc = w.pc_entity()
	match n:
		3:
			for id in w.entity_ids():   # no offers over the sheets
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time
			check("a new player holds no traits", Nature.earned(pc) and pc.ai.get("traits", []).is_empty(), str(pc.ai.get("traits")))
			m._open_character()
		5:
			var text := _text()
			check("the Character sheet has Your nature", text.contains("Who I am"), text)   # (0.84: under Who I am; the "Where your nature comes from" row that also named it is gone)
			check("nothing marks you out yet", text.contains("Nothing marks you out yet"), text)
			# 0.84 (words): the rules' card was taller than the screen; Help's Nature topic says them, so the row is gone
			check("the rules are in Help, not a row", not text.contains("Where your nature comes from") and load("res://view/help.gd").nature_words(m.defs, false).contains("what you do fills any place left empty"), "")
			for i in 4:
				Nature.add(w, m.defs, pc, "fight_stood")
			for i in 3:
				Nature.add(w, m.defs, pc, "raid_foiled")
			for i in 2:
				Nature.add(w, m.defs, pc, "treated")
			Nature.add(w, m.defs, pc, "fled")
			Nature.update(w, m.defs, pc)
			check("bold is held", pc.ai.get("traits", []) == ["bold"], str(pc.ai.get("traits")) + " " + str(pc.ai.get(Nature.MARKS)))
			m._open_character()
		7:
			var text := _text()
			check("bold is a chip", _metas("chip").has("Bold"), str(_metas("chip")))
			check("caring is forming", _metas("stat").has("Leaning caring"), str(_metas("stat")))
			check("timid is a little", _metas("stat").has("A little timid"), str(_metas("stat")))
			check("what earned it is said", text.contains("2 hurts and sicknesses tended"), text)
			check("nothing to say of nothing", not text.contains("Nothing marks you out yet"), text)
			check("a tap on Bold says what earned it", _tap_meta("chip", "Bold") and m.sheet._detail_body.text.contains("4 fights stood"), m.sheet._detail_body.text)
			var ht := Help.text("nature", m.defs)
			var labels := ["Bold", "Timid", "Caring", "Curious", "Ambitious", "Lazy", "Steady"]
			check("the help topic names every trait and how it's earned", labels.all(func(l): return ht.contains("[b]%s[/b]" % l)) and ht.contains("fights stood"), ht)
			check("the help topic is listed", Help.TITLES.has("nature") and Help.GROUPS.any(func(g): return "nature" in g[1]))
			var evs: Array = w.events.filter(func(ev): return ev.kind == "nature")
			check("one event for becoming bold", evs.size() == 1, str(evs))
			if not evs.is_empty():
				var line: String = load("res://view/event_text.gd").sentence(evs[0], w, m.defs)
				check("the history says so", line.contains("became known as bold"), line)
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false
