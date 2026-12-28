extends SceneTree
## 0.58 on the real screen, headless: at a store at home the pack offers "Put away where it
## belongs" and it does (ore to the forge, a spear to the armoury); a store's tab says what it
## keeps and where everything else is; the chore board says where things are kept.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_store058_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Chest := preload("res://sim/systems/chest.gd")

var m
var n := 0
var failed := 0
var forge: Dictionary
var armoury: Dictionary


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _free_spot(w, defs, type: String) -> Vector2i:
	var home: Rect2i = Places.area(w, "homestead")
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(home.position.y, home.end.y - int(fp[1])):
		for x in range(home.position.x, home.end.x - int(fp[0])):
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
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			forge = w.add_structure(defs, "forge", _free_spot(w, defs, "forge"))
			armoury = w.add_structure(defs, "armoury", _free_spot(w, defs, "armoury"))
			var pc = w.pc_entity()
			var hut = Places.store(w, defs, pc, Places.area(w, "homestead"))
			pc.pos = Places.beside(w, defs, hut, pc.pos)
			for it in [["iron_ore", 4], ["spear", 2]]:
				Inventory.add(pc.inventory, it[0], it[1])
				w.ledger_change(it[0], it[1])
			m._pack_tab = "pack"
			m._open_pack()
			var b = _button("Put away")
			check("the pack at a store at home offers Put away", b != null, _sheet_text().substr(0, 300))
			# 0.61 (playtest: "Nearby stores only"): only into stores within reach; the rest stays,
			# and the row says where it belongs. Beside each store, its own go in.
			var far: bool = not Buildings.in_reach(defs, forge, pc.pos)
			if far:
				# (0.66.1: held for, not on the sheet: the row's card says where it belongs)
				check("the row says the ore stays, and where it belongs", "forge" in m._put_away_far(pc).to_lower() and "still in your pack" in m._put_away_far(pc).to_lower(), m._put_away_far(pc))
			if b != null:
				b.pressed.emit()
			if far:
				check("the ore stays in the pack, the forge out of reach", Inventory.count(pc.inventory, "iron_ore") == 4 and Inventory.count(forge.storage, "iron_ore") == 0, str(forge.storage))
			for s in [forge, armoury]:
				if not Buildings.in_reach(defs, s, pc.pos):
					pc.pos = Places.beside(w, defs, s, pc.pos)
					m._pack_tab = "pack"
					m._open_pack()
					var b2 = _button("Put away")
					if b2 != null:
						b2.pressed.emit()
			pc.pos = Places.beside(w, defs, hut, pc.pos)
			check("ore to the forge", Inventory.count(forge.storage, "iron_ore") == 4, str(forge.storage))
			check("a spear to the armoury", Inventory.count(armoury.storage, "spear") >= 1, str(armoury.storage))
		8:
			m._pack_tab = "store"
			m._open_pack()
			var t := _sheet_text()
			# 0.66.1 (playtest: "'Where things are kept here' - split that into its own sheet. [Pack] [Forge] [Storage]"):
			# a hut takes anything, so no Keeps line; where things are kept is the Storage tab, its things as pictures
			check("the hut's store has no Keeps line (it takes anything) and no words about it", not "takes anything" in t and not "Keeps" in t, t.substr(0, 400))
			check("its tabs are Pack, Storage, Village (1.3: the store beside you is Storage)", _button("Storage") != null and _button("Village") != null, t.substr(0, 300))
			m._pack_tab = "kept"
			m._open_pack()
			t = _sheet_text()
			check("and Village says where things are kept", m.sheet._title.text == "Where things are kept" and "Forge" in t and "Armoury" in t, t.substr(0, 600))
			m.sheet.close()
		11:
			m._open_chores("homestead")
			var t := _sheet_text()
			check("the chore board says where things are kept", "where things are kept" in t.to_lower() and "iron ore 4" in t, t.substr(0, 600))
			m.sheet.close()
			m._open_building(forge)
			t = _sheet_text()
			check("the forge's sheet lists what's in it", "in it" in t.to_lower() and "Iron ore" in t, t.substr(0, 300))
			m.sheet.close()
		12:
			# 1.2.2 (pack_tabs_fit; the designer, a phone screenshot at a stone house: "the sheet is running
			# off the side of the screen, buttons are obscured"): beside a stone house's store and a chest
			# of your own, the Pack sheet has four tabs (Pack, Stone house, Chest, and Storage); their words
			# must not widen the sheet past the screen
			var pc = w.pc_entity()
			var sh = w.add_structure(defs, "stone_house", _free_spot(w, defs, "stone_house"))
			pc.pos = Places.beside(w, defs, sh, pc.pos)
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var at: Vector2i = pc.pos + d
				if w.map.walkable(at) and w.structure_at(at) == null:
					var c = w.add_structure(defs, Chest.kind(defs), at)
					c["owner"] = int(pc.id)
					break
			Inventory.add(sh.storage, "firewood", 3)
			w.ledger_change("firewood", 3)
			m._pack_tab = "store"
			m._open_pack()
		13:
			var t := _sheet_text()
			var wide: float = m.get_viewport().get_visible_rect().size.x
			var tabs_ok: bool = _button("Pack") != null and _button("Storage") != null and _button("Chest") != null and _button("Village") != null
			check("beside a stone house and a chest the tabs are Pack, Storage, Chest, and Village", tabs_ok, t.substr(0, 300))
			var sheet_end: float = m.sheet.get_global_rect().end.x
			var take = _button("Take")
			if OS.get_environment("FH_SHOTS") != "":   # (a picture of it, for a look)
				m.get_viewport().get_texture().get_image().save_png(OS.get_environment("FH_SHOTS").path_join("pack_tabs_fit.png"))
			print("   the screen %d wide, the sheet ends at %d, the tabs want %d" % [wide, sheet_end, _tabs_min()])
			check("...and the sheet stays on the screen", sheet_end <= wide + 1.0, "the sheet ends at %d of %d" % [sheet_end, wide])
			check("...with its Take buttons in full on it", take != null and take.get_global_rect().end.x <= wide + 1.0,
					("Take ends at %d of %d" % [take.get_global_rect().end.x, wide]) if take != null else t.substr(0, 300))
			m.sheet.close()
		14:
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


## How wide the Pack sheet's tab row would have it (the row's least width).
func _tabs_min() -> float:
	var b = _button("Pack")
	return b.get_parent().get_combined_minimum_size().x if b != null else -1.0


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
