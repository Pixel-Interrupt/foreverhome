extends SceneTree
## 0.60.1 (playtest: "I want to wear a hide cloak for the armor and carry a stack of fine wool
## cloaks for trading, but it auto-equips the fine wool cloak and I lose the armor... we can
## remove the 'spare' indicator"): the Pack sheet offers Choose what to wear when more than one
## piece is carried for a place; Wear there puts the hide cloak on and it stays on; the gear
## icons have no Spare group. 0.65 (phase 2): the choosing is the Pack's own Equip.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_wear0601_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")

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
	if m.world == null or m._booting:
		return false
	if n == 5:
		_run()
		print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
		quit(0 if failed == 0 else 1)
	return false


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	for st in pc.inventory.duplicate():
		if "clothing" in defs.get_def("items", st.item).get("tags", []):
			var k := int(st.qty)
			Inventory.take(pc.inventory, String(st.item), k)
			w.ledger_change(String(st.item), -k)
	# 0.65 (phase 2): "Choose what to wear" is folded into the Pack: every piece carried has Equip
	# (Carried), what is worn has Unequip (Equipped). The rule it guards stands: choose the hide
	# cloak over the warmer fine wool ones and it stays on while you carry them.
	Inventory.add(pc.inventory, "hide_cloak", 1)
	w.ledger_change("hide_cloak", 1)
	Inventory.add(pc.inventory, "wool_cloak", 4, 0.0, 2)
	w.ledger_change("wool_cloak", 4)
	m._pack_tab = "pack"
	m._open_pack()
	check("no Spare group on the pack's gear", not _has_label("SPARE") and not _has_label("Spare"), "a SPARE caption is shown")
	check("no Choose what to wear any more: Equip on each piece instead", _button("Choose what to wear") == null, "")
	check("left alone, the warmest is worn (the fine wool cloak)", String(Needs.worn(defs, pc).get("cloak", "")) == "wool_cloak", "%s" % [Needs.worn(defs, pc)])
	var equip = _equip_of("Hide cloak")
	check("the hide cloak, carried, has Equip", equip != null, "")
	if equip == null:
		return
	equip.pressed.emit()
	check("the hide cloak is worn now", String(Needs.worn(defs, pc).get("cloak", "")) == "hide_cloak", "%s" % [Needs.worn(defs, pc)])
	check("its armour counts", Needs.carried_armour(defs, pc) == int(defs.get_def("items", "hide_cloak").get("armour", 0)), "armour %d" % Needs.carried_armour(defs, pc))
	check("the four fine wool cloaks are carried, each with Equip", _equip_of("Fine wool cloak ×4") != null, "")
	var back = _equip_of("Fine wool cloak")
	if back != null:
		back.pressed.emit()
		check("Equip on a wool cloak wears it instead", String(Needs.worn(defs, pc).get("cloak", "")) == "wool_cloak", "%s" % [Needs.worn(defs, pc)])


## The Equip button on the Carried row whose words begin so.
func _equip_of(words: String):
	for nd in _nodes():
		if nd is HBoxContainer and nd.is_visible_in_tree():
			var hit := false
			for c in nd.get_children():
				if c is Label and String(c.text).begins_with(words):
					hit = true
			if hit:
				for c in nd.get_children():
					if c is Button and String(c.text) == "Equip":
						return c
	return null


func _nodes() -> Array:
	var out := []
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if not nd.is_queued_for_deletion():
			out.append(nd)
		for c in nd.get_children():
			stack.append(c)
	return out


func _button(text: String):
	for nd in _nodes():
		if nd is Button and String(nd.text) == text:
			return nd
	return null


func _has_label(text: String) -> bool:
	for nd in _nodes():
		if nd is Label and String(nd.text) == text:
			return true
	return false
