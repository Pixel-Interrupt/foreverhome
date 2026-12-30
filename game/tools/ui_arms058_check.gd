extends SceneTree
## 0.58 on the real screen, headless: the Magic tab offers to imbue a staff carried for a spell
## known, at its price, and pressing it makes the staff that spell's; the Cast row's price is
## the price through the staff; the Pack's In hand row shows the staff under a Magic stance and
## the shield only carried (a staff takes both hands); an idol is held beside the shield; the
## item card says what a staff does; a caster's writing reads only with magic; Help has the
## two-hands and staves pages.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_arms058_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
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
			pc.skills["magic"] = maxf(1.0, float(pc.skills.get("magic", 0.0)))
			for sp in ["mend", "firebolt"]:
				if not Magic.knows(pc, sp):
					Magic.learn(w, m.defs, pc, sp)
			for nd in m.defs.ids("needs"):
				pc.needs[nd] = 100.0
			for it in ["staff", "shield"]:
				Inventory.add(pc.inventory, it, 1)
				w.ledger_change(it, 1)
			m._open_magic()
			var b = _button("Imbue staff: Mend")
			check("the Cast tab offers to imbue the staff for mend, at its price", b != null and R.has_chip(b, "rest", "−60", "bad") and not b.disabled, "%s / %s" % [R.chips(b), _sheet_text().substr(0, 600)])
			check("and for firebolt", _button("Imbue staff: Firebolt") != null, "")
			if b != null:
				b.pressed.emit()
			check("pressing it makes it a mend staff and takes 60 rest", Inventory.count(pc.inventory, "staff_mend") == 1 and Inventory.count(pc.inventory, "staff") == 0 and absf(float(pc.needs.rest) - 40.0) < 0.01,
					"%s rest %.1f" % [pc.inventory.map(func(s): return s.item), float(pc.needs.rest)])
			pc.needs["rest"] = 100.0
			m._open_magic()
			R.open_fold(m.sheet, "Can't cast right now")   # (unhurt: nothing to mend, so it is folded, greyed, its price still shown)
			var cast = _button("Mend")
			check("Cast Mend says the price through the staff (21, not 30)", cast != null and R.has_chip(cast, "rest", "−21", "bad"), "%s / %s" % [R.chips(cast), _sheet_text().substr(0, 600)])
			m.sheet.close()
		9:
			var pc = w.pc_entity()
			Inventory.take(pc.inventory, "staff_mend", 1)
			w.ledger_change("staff_mend", -1)
			Inventory.add(pc.inventory, "staff_firebolt", 1)
			w.ledger_change("staff_firebolt", 1)
			pc.stance = {"intent": "aggressive", "method": "magic"}
			var g: Array = m._gear_groups(pc, true, true)
			var in_hand := _titles(g, "In hand")
			check("Aggressive · Magic: the firebolt staff is In hand", in_hand.any(func(t): return "Firebolt staff" in t), "%s" % [in_hand])
			check("and the shield isn't (a staff takes both hands)", not in_hand.any(func(t): return "Shield" in t) and _titles(g, "Spare").is_empty(), "%s / %s" % [in_hand, _titles(g, "Spare")])   # 0.60.1: no Spare group
			pc.stance = {"intent": "protect", "method": "magic"}
			Inventory.add(pc.inventory, "idol_firebolt", 1)
			w.ledger_change("idol_firebolt", 1)
			g = m._gear_groups(pc, true, true)
			in_hand = _titles(g, "In hand")
			check("Protect · Magic: the idol and the shield together", in_hand.any(func(t): return "Firebolt idol" in t) and in_hand.any(func(t): return "Shield" in t), "%s" % [in_hand])
			var words: String = m._item_words("staff_firebolt", 0)
			check("the staff's card says what holding it does", "70% of its price" in words and "two-handed" in words, words.substr(0, 400))
		13:
			var pc = w.pc_entity()
			Inventory.add(pc.inventory, "idol_writing", 1)
			w.ledger_change("idol_writing", 1)
			m._open_do()
			var r = _button("Read an idol-carver's writing")
			check("Do offers to read the idol-carver's writing (magic known)", r != null, _sheet_text().substr(0, 500))
			if r != null:
				r.pressed.emit()
			check("reading it teaches the idol-carver's craft", "idolcraft" in pc.ai.get("lore", []), "%s" % [pc.ai.get("lore", [])])
			m.sheet.close()
			var all := _help_text()
			check("Help has the stance's lean and the staves", "The stance leans the choice" in all and "a staff at crafting 10" in all, "")
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _help_text() -> String:
	return Help.text("fighting", m.defs) + Help.text("magic", m.defs)


func _titles(groups: Array, word: String) -> Array:
	if word == "In hand":   # 0.59: what's in hand is a caption a weapon (Melee, Ranged), each marked `hand`
		var out := []
		for g in groups:
			if g.get("hand", false):
				out += g.things.map(func(t): return String(t.get("title", "")))
		return out
	for g in groups:
		if String(g.word).begins_with(word):
			return g.things.map(func(t): return String(t.get("title", "")))
	return []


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
