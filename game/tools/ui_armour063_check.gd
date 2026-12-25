extends SceneTree
## 0.63 (playtest: "my char has armour 3 but there are four armor icons across my gear"): armour
## adds up to Arms.ARMOUR_MAX (5 since 0.63, on the lead's word; it was 3) at most, and the gear
## sheet says so where the sum shows. With the iron cap standing in for an armour-3 piece (none in
## the data reaches past 5 yet), a hide cloak and a leather jerkin on (6; 0.88: leather for quilted), the Wears line reads
## "armour 5 (6 on: 5 is the most)" and each armoured piece's card says armour counts to 5 at most;
## with only the jerkin on (2), neither says anything of a cap.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_armour063_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Combat := preload("res://sim/systems/combat.gd")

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


func _dress(items: Array) -> void:
	var w = m.world
	var pc = w.pc_entity()
	for s in pc.inventory.duplicate():
		w.ledger_change(String(s.item), -int(s.qty))
	pc.inventory.clear()
	for it in items:
		Inventory.add(pc.inventory, it, 1, 0.0, 0)
		w.ledger_change(it, 1)
	pc.stance = {"intent": "aggressive", "method": "melee"}


func _wears(groups: Array) -> Dictionary:
	for g in groups:
		if String(g.get("word", "")).begins_with("Wears"):
			return g
	return {}


func _cards(g: Dictionary) -> String:
	var out := ""
	for t in g.get("things", []):
		out += String(t.get("body", "")) + "\n"
	return out


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		return false
	if n < 5:
		return false
	var w = m.world
	var pc = w.pc_entity()
	m.defs.get_def("items", "iron_cap")["armour"] = 3   # (a stand-in: no piece past the cap in the data)
	_dress(["iron_cap", "hide_cloak", "leather_jerkin", "felt_boots", "wool_mittens"])   # 0.88 changed it: leather (2) for quilted (now 1), still six on
	var armour: int = Combat.armour_of(m.defs, pc, w)
	check("six points on are five counted", armour == Arms.ARMOUR_MAX, "armour %d" % armour)
	var g := _wears(m._gear_groups(pc, true, true))
	var word := String(g.get("word", ""))
	check("the Wears line says the cap", word.contains("armour 5 (6 on: 5 is the most)"), word)
	var cards := _cards(g)
	check("an armoured piece's card says the cap", cards.contains("Armour counts to 5 at most: you have 6 on."), cards)
	_dress(["leather_jerkin", "felt_boots"])   # 0.88: leather is the armour-2 jerkin now
	g = _wears(m._gear_groups(pc, true, true))
	word = String(g.get("word", ""))
	check("under the cap the line is plain", word.contains("armour 2") and not word.contains("most"), word)
	check("under the cap no card speaks of it", not _cards(g).contains("Armour counts to"), _cards(g))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
	return true
