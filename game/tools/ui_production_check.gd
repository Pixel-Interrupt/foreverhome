extends SceneTree
## Production through the real screen, headless: the Do sheet, feeding the fire, working
## while holding, placing a plan by tapping, the pack and the hut's store.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_production_check.gd -- --world-dir /abs/dir

const Inventory := preload("res://sim/systems/inventory.gd")

var m
var n := 0
var failed := 0
var t0 := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _structure(type: String) -> Dictionary:
	return m.world.structures.filter(func(s): return s.type == type)[0]


func _sheet_buttons() -> Array:   # (1.3: the tab bar at the sheet's foot, first as the tabs were, then the rows)
	return m.sheet.tab_buttons() + m.sheet._rows.find_children("*", "Button", true, false)


func _sheet_has(text: String) -> bool:
	for c in m.sheet._rows.find_children("*", "Label", true, false):
		if text in c.text:
			return true
	return false


func _press_exact(text: String) -> bool:
	for b in _sheet_buttons():
		if b.text == text and not b.disabled:
			b.pressed.emit()
			return true
	return false


func _press(text_start: String) -> bool:
	for b in _sheet_buttons():
		if b.text.begins_with(text_start) and not b.disabled:
			b.pressed.emit()
			return true
	return false


func _process(_delta: float) -> bool:
	n += 1
	var w = m.world
	var pc = w.pc_entity()
	match n:
		3:
			var fire := _structure("campfire")
			pc.pos = Vector2i(fire.pos[0] + 1, fire.pos[1])
			Inventory.add(pc.inventory, "firewood", 2)
			m.hud.do_pressed.emit()
			check("Do opens the sheet", m.sheet.visible)
			var before: float = fire.fuel
			check("feeding the fire from the sheet", _press("Add firewood") and fire.fuel > before, "fuel %s" % fire.fuel)
			m.sheet.close()
		5:
			# Beside a berry thicket: forage, and hold until a round is done.
			for y in range(w.map.spawn.y - 60, w.map.spawn.y + 60):
				for x in range(w.map.spawn.x - 60, w.map.spawn.x + 60):
					var p := Vector2i(x, y)
					if w.map.walkable(p) and w.map.has_tag(p + Vector2i(1, 0), "berries") and w.structure_at(p) == null:
						pc.pos = p
						break
				if w.map.has_tag(pc.pos + Vector2i(1, 0), "berries"):
					break
			m.hud.do_pressed.emit()
			check("foraging is offered beside berries", _press("Forage berries"), "no enabled Forage berries button")
			check("starting work closes the sheet", not m.sheet.visible)
			t0 = Inventory.count(pc.inventory, "berries")
			m.hud.hold_button.button_pressed = true  # the toggle: time runs
		400:
			check("the status says what's being done", m.hud._status.text.begins_with("Forage berries") and m.hud.hold_button.text == "Tap to pause", "%s / %s" % [m.hud._status.text, m.hud.hold_button.text])
		800:  # 795 frames = 13.25 real s = 66 game minutes: one round
			m.hud.hold_button.button_pressed = false
			check("holding works the process", Inventory.count(pc.inventory, "berries") > t0, "berries %d -> %d" % [t0, Inventory.count(pc.inventory, "berries")])
			m.hud.do_pressed.emit()
			_press("Stop")
			check("Stop ends the work", pc.action == null)
			m.hud.do_pressed.emit()
			check("the Build tab opens the list", _press("Build") and m.sheet._title.text == "Plan a building")   # 0.31+: Do's tabs
			check("choosing a structure starts placing", _press("Drying rack") and m._placing == "drying_rack")
			t0 = w.plans.size()   # (0.85: a housemate may have a plan of their own laid by now)
			m._on_map_tapped(w.map.spawn + Vector2i(0, 4))
			check("the first tap only shows it there", w.plans.size() == t0 and m._placing == "drying_rack" and m._place_at == w.map.spawn + Vector2i(0, 4))
			m._on_map_tapped(w.map.spawn + Vector2i(2, 6))
			check("a tap elsewhere moves it", w.plans.size() == t0 and m._place_at == w.map.spawn + Vector2i(2, 6))
			m._on_map_tapped(w.map.spawn + Vector2i(0, 4))
			m._on_map_tapped(w.map.spawn + Vector2i(0, 4))
			check("a second tap on it places the plan", w.plans.size() == t0 + 1 and m._placing == "", "plans %d (were %d)" % [w.plans.size(), t0])
		802:
			var hut := _structure("hut")
			pc.pos = Vector2i(hut.pos[0] + 3, hut.pos[1])
			m._open_pack()
			var before := Inventory.count(pc.inventory, "berries")
			for c in m.sheet._rows.get_children():
				if c is HBoxContainer and c.find_children("*", "Label", false, false).any(func(l): return l.text.begins_with("Berries")):  # an icon may come first
					c.find_children("*", "Button", false, false)[0].pressed.emit()
					break
			check("a tap on Store puts one berry in the hut (0.11)", Inventory.count(hut.storage, "berries") == 1 and Inventory.count(pc.inventory, "berries") == before - 1)
			# A long press opens the picker; "All" then the deed stores the rest.
			m._open_quantity("berries", before - 1, "Store")
			check("the picker opens with the whole stack", _press("All") and _press("Store %d" % (before - 1)))
			check("the picker's deed stores the rest", Inventory.count(hut.storage, "berries") == before and Inventory.count(pc.inventory, "berries") == 0)
		804:
			m._pack_tab = "store"  # 0.24: what's in the hut is on its own tab
			m._open_pack()
			check("the store tab says how long the food will last: [food] n days for [people]×n (0.66.1)", m.sheet._rows.find_children("*", "HBoxContainer", true, false).any(func(h): return String(h.get_meta("stat", "")) == "food" and String(h.get_meta("chip", "")).ends_with("days"))
					and m.sheet._rows.find_children("*", "HBoxContainer", true, false).any(func(h): return String(h.get_meta("stat", "")) == "people"))
		805:
			var hut := _structure("hut")
			var stored := Inventory.count(hut.storage, "berries")
			for c in m.sheet._rows.get_children():
				if c is HBoxContainer and c.find_children("*", "Label", false, false).any(func(l): return l.text.begins_with("Berries")):  # an icon may come first
					c.find_children("*", "Button", false, false)[0].pressed.emit()
					break
			check("a tap on Take brings one back", Inventory.count(hut.storage, "berries") == stored - 1 and Inventory.count(pc.inventory, "berries") == 1)
			m._open_quantity("berries", stored - 1, "Take")
			check("the picker counts down", _press_exact("-1") and m.sheet._rows.get_child(m.sheet._rows.get_child_count() - 1).text == "Take %d" % (stored - 2))
			check("and takes that many", _press("Take %d" % (stored - 2)) and Inventory.count(hut.storage, "berries") == 1 and Inventory.count(pc.inventory, "berries") == stored - 1)
			# 0.28: a lesson on (the Practise button showing) must not push the HUD off the screen's
			# right edge (it did: its words were wider than the phone).
			m.sheet.close()
			var hale = null
			for id in w.entity_ids():
				if w.entities[id].name == "Hale":
					hale = w.entities[id]
			pc.action = null
			hale.pos = pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos + Vector2i(0, 1)
			hale.action = {"type": "teach", "student": pc.id, "skill": "smithing"}
			hale.ai["commit"] = {"kind": "teach", "for": pc.id, "skill": "smithing", "since": w.time, "until": w.time + 4 * 3600}
			# And the worst of days: every need in a named bad state at once (this is what did it).
			pc.needs["food"] = 20.0
			pc.needs["water"] = 8.0
			pc.needs["rest"] = 30.0
			pc.needs["warmth"] = 20.0
			pc.needs["belonging"] = 5.0
		812:
			check("the Practise button shows during a lesson", m.hud.practise_button.visible, m.hud._status.text)
			check("the needs are in a bad way", m.hud._chips["food"].state.text.length() > 8, m.hud._chips["food"].state.text)
			var width: float = root.get_visible_rect().size.x
			var over := ""
			for c in m.hud.find_children("*", "Control", true, false):
				if c.is_visible_in_tree() and c.get_global_rect().end.x > width + 1.0:
					over = "%s '%s' ends at %.0f of %.0f" % [c.get_class(), c.get("text") if c.get("text") != null else "", c.get_global_rect().end.x, width]
					break
			check("nothing in the HUD runs past the right edge", over == "", over)
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false
