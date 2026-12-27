extends SceneTree
## 0.54.2: tools on the real screen, headless: the Pack's tool slot (0.65: Equipped's "· tool" row
## with Unequip, Equip on another carried), its Hold button changing the slot; at an ore outcrop the Do sheet says a pickaxe
## is needed, and with a stone one says the pace; the item card says what a hoe speeds.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_tools0542_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_tools0542.py runs it.

const Inventory := preload("res://sim/systems/inventory.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Work := preload("res://sim/systems/work.gd")
const ToolWords := preload("res://view/tool_words.gd")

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
	if n > 4000:
		check("the check finished in time", false, "frame %d" % n)
		_finish()
		return false
	if m.get_script() == null or m.world == null or m.hud == null or m._booting:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	match n:
		8:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time + 30 * 86400   # (no offers over the sheets)
			for it in ["stone_hoe", "stone_pickaxe"]:
				Inventory.add(pc.inventory, it, 1)
				w.ledger_change(it, 1)
			Tools.equip(defs, pc, "stone_hoe")
			m._pack_tab = "pack"
			m._open_pack()
		14:
			# 0.65 (phase 2): the tool slot is the Pack's Equipped fold ("Stone hoe · tool", Unequip);
			# another tool carried has Equip in Carried
			var t := _sheet_text(true)
			check("the Pack has the tool slot (under Equipped)", t.contains("Stone hoe · tool") and t.contains("Equipped"), t.substr(0, 600))
			check("the one held can be put away, the other held", t.contains("Unequip") and _equip_of("Stone pickaxe") != null, t.substr(0, 600))
			var hold = _equip_of("Stone pickaxe")
			check("an Equip button", hold != null)
			if hold != null:
				hold.pressed.emit()
		20:
			check("Hold puts the stone pickaxe in the slot", Tools.held(defs, pc) == "stone_pickaxe", Tools.held(defs, pc))
			check("and the sheet says so", _sheet_text(true).contains("Stone pickaxe · tool"), _sheet_text(true).substr(0, 600))
			m.sheet.close()
			var ore := _ore(w, pc.pos)
			check("an outcrop to stand on", ore.x >= 0)
			pc.pos = ore
			Inventory.take(pc.inventory, "stone_pickaxe", 1)
			w.ledger_change("stone_pickaxe", -1)
			m._open_do()
		26:
			var t := _sheet_text(true)
			check("no pickaxe: Mine ore is on the Do sheet", t.contains("Mine ore"), t.substr(0, 800))
			var why: String = Work.check(w, defs, pc, "mine_ore").why
			check("its reason says which will do", why == "Needs a steel pickaxe, an iron pickaxe, or a stone pickaxe.", why)   # (1.2: steel, the best first)
			var sub: String = ToolWords.words(defs, pc, "mine_ore", why)
			check("and what a round would bring, and the stone one's pace", sub.contains("a round brings 2 iron ore") and sub.contains("A stone pickaxe at 50% of the pace"), sub)
			m.sheet.close()
			Inventory.add(pc.inventory, "stone_pickaxe", 1)
			w.ledger_change("stone_pickaxe", 1)
			m._open_do()
		32:
			var t := _sheet_text(true)
			check("with a stone one the row's time is twice an iron one's", t.contains("Mine ore · 4hr"), t.substr(0, 800))
			var sub: String = ToolWords.words(defs, pc, "mine_ore", "")
			check("and it says the pace, and that a steel one is quicker", sub.contains("50% of the pace") and sub.contains("a steel pickaxe is quicker"), sub)   # (1.2: the quickest is steel now)
			m.sheet.close()
			var card: String = m._item_words("stone_hoe", 0)
			check("the hoe's card says what it speeds", card.contains("quicker work of") and card.contains("tend the field"), card)
			_finish()
	return false


func _ore(w, from: Vector2i) -> Vector2i:
	for r in range(0, 220):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if w.map.walkable(p) and w.structure_at(p) == null and w.map.has_tag(p, "ore"):
					return p
	return Vector2i(-1, -1)


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The Equip button of the Pack's row whose words begin so.
func _equip_of(words: String):
	for h in m.sheet._rows.find_children("*", "HBoxContainer", true, false):
		if h.is_queued_for_deletion():
			continue
		var hit := false
		for c in h.get_children():
			if c is Label and String(c.text).begins_with(words):
				hit = true
		if hit:
			for c in h.get_children():
				if c is Button and String(c.text) == "Equip":
					return c
	return null


func _button(text: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd is Button and nd.text == text:
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _sheet_text(all := false) -> String:   # (`all`: folded rows too)
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible and not all:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)
