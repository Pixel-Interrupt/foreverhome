extends SceneTree
## 0.62: tents and rafts on the screen (sim/systems/tents.gd, rafts.gd).
##  1. carrying a tent, Do → Here has "Pitch the tent"; pressed, the pitching begins and time runs,
##     and the tent stands where the player stood; then Do offers "Strike the tent".
##  2. beside a raft at the water's edge, Do has "Board the raft"; pressed, the player is aboard,
##     the map draws the raft under them, and the d-pad poles it out onto the water; Do then
##     offers "Step off the raft".
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_travel062_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Tents := preload("res://sim/systems/tents.gd")
const Rafts := preload("res://sim/systems/rafts.gd")

var m
var n := 0
var failed := 0
var stage := 0
var wait_until := 0
var cross := {}
var tent_at := Vector2i(-1, -1)


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null or m._booting:
		if n > 3000:
			check("the game starts", false, "still booting")
			_finish()
		return false
	if n > 6000:
		check("done in time", false, "stage %d" % stage)
		_finish()
		return false
	var pc = m.world.pc_entity()
	for id in m.defs.ids("needs"):
		pc.needs[id] = 100.0
	match stage:
		0:
			if n < 5:
				return false
			_pitch_row()
			stage = 1
			wait_until = n + 900
		1:   # time runs while the tent goes up (an offer sheet popping up stops time: set aside, as the player would)
			if pc.action != null and pc.action.type == "pitch" and not m.hud.hold_button.button_pressed and n % 30 == 0:
				print("(time stopped at %d: %s)" % [m.world.time, m.sheet._name if m.sheet.visible else "no sheet"])
				if m.sheet.visible:
					m.sheet.close()
				m.hud.hold_button.button_pressed = true
			if not Tents.beside(m.world, m.defs, pc).is_empty() or n > wait_until:
				var t: Array = Tents.beside(m.world, m.defs, pc)
				check("1: the tent stands where the player stood", not t.is_empty() and Vector2i(int(t[0].pos[0]), int(t[0].pos[1])) == tent_at and Inventory.count(pc.inventory, "tent") == 0,
						"after %d frames: %s, %d carried; time %d, %s, hold %s" % [n, t, Inventory.count(pc.inventory, "tent"), m.world.time, pc.action, m.hud.hold_button.button_pressed])
				m.hud.hold_button.button_pressed = false
				stage = 2
				wait_until = n + 5
		2:
			if n < wait_until:
				return false
			if m.sheet.visible:
				m.sheet.close()
			m._open_do()
			var strike = _button("Strike the tent")
			check("1: Do offers to strike it", strike != null and not strike.disabled, "%s" % [_buttons()])
			m.sheet.close()
			_raft_row()
			stage = 3
			wait_until = n + 5
		3:
			if n < wait_until:
				return false
			var under = m.map_view._pc.get_node_or_null("Raft")
			check("2: the map draws the raft under the player", under != null and under.visible and under.texture != null, "%s" % [under])
			m._on_pad(Vector2i(1, 0))
			stage = 4
			wait_until = n + 600
		4:   # the pad poles the raft out
			if cross.is_empty() or pc.pos == cross.water[0] or n > wait_until:
				m._on_pad_released()
				check("2: the d-pad poles the raft onto the water", not cross.is_empty() and pc.pos == cross.water[0] and Rafts.aboard(pc),
						"at %s, aboard %s, action %s" % [pc.pos, Rafts.aboard(pc), pc.action])
				stage = 5
				wait_until = n + 30
		5:
			if n < wait_until:
				return false
			if m.sheet.visible:
				m.sheet.close()
			m._open_do()
			var off = _button("Step off the raft")
			check("2: Do offers to step off", off != null and not off.disabled, "%s" % [_buttons()])
			if off != null:
				off.pressed.emit()
			check("2: stepped off onto the bank, the raft moored", not Rafts.aboard(pc) and m.world.map.walkable(pc.pos) and m.world.structure_at(cross.water[0]) != null, "at %s" % pc.pos)
			_finish()
	return false


func _pitch_row() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	pc.pos = _open_ground(w, defs, pc.pos)
	tent_at = pc.pos
	Inventory.add(pc.inventory, "tent", 1)
	w.ledger_change("tent", 1)
	if m.sheet.visible:
		m.sheet.close()
	m.hud.hold_button.button_pressed = false
	m._open_do()
	var b = _button("Pitch the tent")
	check("1: carrying a tent, Do offers to pitch it", b != null and not b.disabled, "%s" % [_buttons()])
	if b == null:
		return
	b.pressed.emit()
	check("1: pitching begins and time runs", pc.action != null and pc.action.type == "pitch" and m.hud.hold_button.button_pressed, "%s, hold %s" % [pc.action, m.hud.hold_button.button_pressed])


func _raft_row() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	cross = _crossing(w, pc.pos)
	if cross.is_empty():
		check("2: a river to cross", false, "none within reach")
		return
	w.add_structure(defs, "raft", cross.west)
	pc.pos = cross.west + Vector2i(-1, 0)
	m._open_do()
	var b = _button("Board the raft")
	check("2: beside a raft, Do offers to board it", b != null and not b.disabled, "%s" % [_buttons()])
	if b != null:
		b.pressed.emit()
	check("2: aboard, on the raft's tile", Rafts.aboard(pc) and pc.pos == cross.west, "at %s" % pc.pos)
	if m.sheet.visible:
		m.sheet.close()


func _buttons() -> Array:
	var out := []
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and not nd.is_queued_for_deletion() and String(nd.text) != "":
			out.append(String(nd.text))
		for c in nd.get_children():
			stack.append(c)
	return out


func _button(prefix: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and String(nd.text).begins_with(prefix) and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _dry(w, p: Vector2i) -> bool:
	return w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null and not w.bridge_at(p)


func _open_ground(w, defs, near: Vector2i) -> Vector2i:
	for r in range(0, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := near + Vector2i(dx, dy)
				var ok := true
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						ok = ok and _dry(w, p + Vector2i(ox, oy))
				if ok and Tents.ground_refusal(w, defs, p) == "":
					return p
	return near


## A river crossing (dry, water, water, dry, dry, east to west), nearest the player.
func _crossing(w, near: Vector2i) -> Dictionary:
	for reach in [40, 120, 400]:
		var best := {}
		var best_d := 1 << 30
		for y in range(maxi(0, near.y - reach), mini(w.map.height, near.y + reach)):
			for x in range(maxi(1, near.x - reach), mini(w.map.width - 5, near.x + reach)):
				var a := Vector2i(x, y)
				var e := Vector2i(1, 0)
				if not (_dry(w, a) and _dry(w, a - e) and Rafts.floatable(w, a + e) and Rafts.floatable(w, a + 2 * e) and _dry(w, a + 3 * e)):
					continue
				var d := (a - near).length_squared()
				if d < best_d:
					best = {"west": a, "water": [a + e, a + 2 * e], "east": a + 3 * e}
					best_d = d
		if not best.is_empty():
			return best
	return {}
