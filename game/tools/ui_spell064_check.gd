extends SceneTree
## 0.64 on the real screen, headless: the Magic tab raises an aura at its price and offers to drop
## it; the status line says it is held; Unweave shows as never cast at will; the Stance sheet turns
## unweaving off and on; Help has the deeper spells and spells against spells.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_spell064_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Magic := preload("res://sim/systems/magic.gd")
const Help := preload("res://view/help.gd")
const R := preload("res://tools/ui_rows065.gd")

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
					w.entities[id].ai["offered_at"] = w.time
			pc.skills["magic"] = 4.0
			for sp in ["ward", "bulwark", "unweave", "dispel"]:
				if not Magic.knows(pc, sp):
					Magic.learn(w, m.defs, pc, sp)
			for nd in m.defs.ids("needs"):
				pc.needs[nd] = 100.0
			m._open_magic()
			var b = _button("Bulwark")
			# 0.65 (phase 2): a compact row, its price a red chip and what it does green
			check("the Cast tab offers Bulwark at its price", b != null and R.has_chip(b, "rest", "−10", "bad"), "%s / %s" % [R.chips(b), _sheet_text().substr(0, 600)])
			check("with what it does and its price an hour", b != null and R.has_chip(b, "", "+1 armour 3 tiles", "good") and R.has_chip(b, "rest", "−10/hr", "bad"), "%s" % [R.chips(b)])
			R.open_fold(m.sheet, "Can't cast right now")
			var uw = _button("Unweave")
			check("Unweave is there, never cast at will (folded under Can't cast right now)", uw != null and uw.disabled and R.fold_of(m.sheet, uw).begins_with("Can't cast right now") and "isn't cast at will" in _sheet_text(), _sheet_text().substr(0, 600))
			if b != null:
				b.pressed.emit()
			check("pressing it holds Bulwark", Magic.aura_of(pc) == "bulwark", "%s" % [pc.ai.get("aura", {})])
			m.sheet.close()
		9:
			m._refresh_hud()
			check("the status line says it is held", "Holding Bulwark" in _text(m.hud), _text(m.hud).substr(0, 400))
			m._open_magic()
			var held = _button("Holding Bulwark")
			check("the Cast tab says what is held, and its price an hour", held != null and R.has_chip(held, "rest", "−10/hr", "bad"), "%s / %s" % [R.chips(held), _sheet_text().substr(0, 600)])
			var d = R.side_of(held)
			check("and offers to drop it (Drop, beside the row)", d != null and String(d.text) == "Drop", _sheet_text().substr(0, 600))
			if d != null:
				d.pressed.emit()
			check("dropping it lets it go", Magic.aura_of(w.pc_entity()) == "", "")
			m.sheet.close()
		13:
			var pc = w.pc_entity()
			pc.stance = {"intent": "protect", "method": "melee"}
			m._open_stance()
			var on = _button("● Unweave hostile spells: on")
			check("the Stance sheet has unweaving on", on != null, _sheet_text().substr(0, 800))
			if on != null:
				on.pressed.emit()
			check("tapping it turns it off", pc.ai.has("unweave_off") and _button("Unweave hostile spells: off") != null, _sheet_text().substr(0, 800))
			var off = _button("Unweave hostile spells: off")
			if off != null:
				off.pressed.emit()
			check("and on again", not pc.ai.has("unweave_off"), "")
			m.sheet.close()
			var all := Help.text("fighting", m.defs) + Help.text("magic", m.defs)
			check("Help has the deeper spells and spells against spells", "The deeper spells" in all and "Spells against spells" in all and "Lay to rest" in all and "Dread" in all, "")
			check("Help has no version numbers in it", not "0.64" in all, "")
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


func _text(root_node) -> String:
	var out := PackedStringArray()
	var stack: Array = [root_node]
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


func _sheet_text() -> String:
	return _text(m.sheet)
