extends SceneTree
## 0.50 on the real screen, headless: Talk → Need you lists who could use a hand (and Talk's
## About tab still lists who's about), a name on the map is marked for someone the player could
## help, waking says who needs you, and an ask opens as a petition with its answers.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_sight050_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Disease := preload("res://sim/systems/disease.gd")
const Asks := preload("res://sim/systems/asks.gd")
const Sight := preload("res://sim/systems/sight.gd")
const SightText := preload("res://view/sight_text.gd")

var m
var n := 0
var failed := 0


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _who(w, name: String):
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	match n:
		5:
			var pc = w.pc_entity()
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			var tamsin = _who(w, "Tamsin")
			Disease.fall_ill(w, m.defs, tamsin, "fever")
			pc.skills["medicine"] = 6.0   # (1.7: a fever wants a practised healer)
			m._open_need_you()
			var t := _sheet_text()
			check("Need you opens and names the sick housemate", m.sheet.visible and "Tamsin" in t and "fever" in t, t.substr(0, 300))
			check("it says what you could do", "you can treat them" in t, t.substr(0, 300))
			check("the tabs are there", "About" in t and "Need you" in t, t.substr(0, 200))
			m.sheet.close()
			m._open_people()
			t = _sheet_text()
			check("Talk still lists who's about", m.sheet.visible and "People about" in t and "Need you" in t, t.substr(0, 200))
			m.sheet.close()
			m._sight_marked_at = -1
			m._sight_marks()
			check("the map marks someone you could help", m.map_view.need_marks.has(tamsin.id), "%s" % [m.map_view.need_marks])
			var label = m.map_view._labels.get(tamsin.id)
			check("their name is drawn with a +", label != null and String(label.text).begins_with("+ "), str(label.text) if label != null else "no label")
			var line := SightText.morning(w, m.defs, pc, Sight.top(m._sight_reading(true)))
			check("the morning line names them", "Tamsin" in line, line)
		8:
			var pc = w.pc_entity()
			var bree = _who(w, "Bree")
			Disease.fall_ill(w, m.defs, bree, "fever")
			var c := {}
			for x in Sight.person_cases(w, m.defs, bree):
				if String(x.k) == "sick":
					c = x
			Asks._ask_player(w, m.defs, Asks.state(w), _who(w, "Orrin"), c)
			check("an ask comes as a petition", pc.ai.has("petition") and String(pc.ai.petition.kind) == "help", "%s" % [pc.ai.get("petition", {})])
			m._open_petition()
			var t := _sheet_text()
			check("the ask's sheet opens with its answers", m.sheet.visible and "Asking for help" in t and "I'll come" in t and "Not this time" in t, t.substr(0, 300))
			m.sheet.close()
			m._command({"type": "petition", "choice": "go"})
			check("saying yes is a pledge", pc.ai.has("pledge"), "no pledge")
			m._open_need_you()
			t = _sheet_text()
			check("Need you shows the pledge", "You said you'd see to Bree" in t, t.substr(0, 300))
			m.sheet.close()
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)
