extends SceneTree
## 0.61 on the real screen, headless (playtest: "Nearby stores only"): at the hut, with a forge
## further off, the Pack's "Put away where it belongs" says what goes in here and what stays in
## the pack and where it belongs; a tap puts away only what belongs within reach and the toast
## says only what went in (0.85; it said what stayed until then); beside the forge the rest goes in.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_life061_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Buildings := preload("res://sim/systems/buildings.gd")

var m
var n := 0
var failed := 0
var forge: Dictionary
var hut


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


## A free spot at home for `type` at least `apart` tiles from `from`.
func _spot(w, defs, type: String, from: Vector2i, apart: int) -> Vector2i:
	var home: Rect2i = Places.area(w, "homestead")
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(home.position.y, home.end.y - int(fp[1])):
		for x in range(home.position.x, home.end.x - int(fp[0])):
			if maxi(absi(x - from.x), absi(y - from.y)) < apart:
				continue
			var ok := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity() if w != null else null
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			hut = Places.store(w, defs, pc, Places.area(w, "homestead"))
			var at := _spot(w, defs, "forge", Vector2i(int(hut.pos[0]), int(hut.pos[1])), 10)
			check("room for a forge away from the hut", at.x >= 0)
			forge = w.add_structure(defs, "forge", at)
			pc.pos = Places.beside(w, defs, hut, pc.pos)
			check("the forge is out of reach from the hut", not Buildings.in_reach(defs, forge, pc.pos))
			for it in [["iron_ore", 4], ["water", 2]]:
				Inventory.add(pc.inventory, it[0], it[1])
				w.ledger_change(it[0], it[1])
			m._pack_tab = "pack"
			m._open_pack()
			var t := _sheet_text()
			check("the row offers Put away", _button("Put away") != null, t.substr(0, 300))
			# (0.66.1: no words on the sheet; the row's card, held, says how near and what stays)
			check("no words about it on the sheet", not "within %d tiles" % Buildings.PUT_AWAY_REACH in t and not "Still in your pack" in t, t.substr(0, 600))
			var far: String = m._put_away_far(pc)
			check("and its card says the ore stays, belonging in the forge, and how far", "Still in your pack" in far and "iron ore in " in far and "'s forge" in far and "tiles" in far, far)   # 0.83.3: whose forge, and which side
			var b = _button("Put away")
			if b != null:
				b.pressed.emit()
			var toast: String = m.hud._toast.text
			# 0.85 (playtest: "Remove what I haven't put away and just state what I have put away")
			check("the toast says only what went in", "Put away" in toast and "water" in toast and not "Still in your pack" in toast and not "forge" in toast, toast)
			check("the water in the hut, the ore still carried", Inventory.count(pc.inventory, "water") == 0 and Inventory.count(pc.inventory, "iron_ore") == 4 and Inventory.count(forge.storage, "iron_ore") == 0, str(pc.inventory))
		8:
			pc.pos = Places.beside(w, defs, forge, pc.pos)
			m._pack_tab = "pack"
			m._open_pack()
			var t := _sheet_text()
			check("beside the forge, nothing said to stay", not "Still in your pack" in t, t.substr(0, 600))
			var b = _button("Put away")
			if b != null:
				b.pressed.emit()
			check("beside the forge the ore goes in", Inventory.count(forge.storage, "iron_ore") == 4, str(forge.storage))
			m.sheet.close()
		11:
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
