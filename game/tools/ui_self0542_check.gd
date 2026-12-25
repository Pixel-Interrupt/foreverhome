extends SceneTree
## 0.54.2 (playtest: "can I treat my own cough or does someone else need to do it?"): the Health
## sheet offers Treat yourself to a player who knows medicine, greyed with why to one who doesn't,
## and pressing it treats their own sickness.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_self0542_check.gd -- --world-dir /abs/dir

const Disease := preload("res://sim/systems/disease.gd")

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
			pc.skills.erase("medicine")
			Disease.fall_ill(w, m.defs, pc, "cough")
			check("the player is sick", not pc.conditions.is_empty(), "no condition")
			m._open_health()
			# 0.91: a row you can't do lives in the sheet's red fold ("Can't do now"): opened, as a player would
			for h in m.sheet._rows.get_children():
				if h is Button and h.has_meta("fold") and not bool(h.get_meta("fold_open", false)):
					h.pressed.emit()
			var b = _button("Treat yourself")   # 0.99 (health_sheet_redo): What helps says only what you can do
			check("without medicine there's no Treat yourself row", b == null, "%s" % [b])
			check("and it says to get treated", "Get treated" in _sheet_text(), _sheet_text().substr(0, 600))
			m.sheet.close()
		9:
			var pc = w.pc_entity()
			pc.skills["medicine"] = 2.0
			m._open_health()
		12:
			var pc = w.pc_entity()
			var b = _button("Treat yourself")
			check("with medicine it can be pressed", b != null and not b.disabled, _sheet_text().substr(0, 300))
			if b != null and not b.disabled:
				b.pressed.emit()
				var all_treated := true
				for c in pc.conditions:
					if not c.get("treated", false):
						all_treated = false
				check("pressing it treats your own sickness", all_treated, "%s" % [pc.conditions])
		16:
			m.sheet.close()
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _button(prefix: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd is Button and String(nd.text).begins_with(prefix) and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)
