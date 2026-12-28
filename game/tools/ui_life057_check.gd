extends SceneTree
## 0.57 on the real screen, headless (the player's notes on 0.56.0): a fight's screen is the fight
## (Menu, the stance bar and Flee, the status line and the Fight toggle; the top bar's words, the
## needs, the d-pad, Do/Talk/Eat/Drink/Rest, Stance and Pack hidden (0.59: Zoom stays), and back after); the
## shield is In hand only beside a one-handed weapon (with the axe it's only carried, and says so);
## the need arrows turn with the need within minutes; someone out of sight isn't drawn where they
## were last seen; beside a lit fire, writing carried can be burned from Do.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_life057_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Combat := preload("res://sim/systems/combat.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Main := preload("res://view/main.gd")

var m
var n := 0
var failed := 0
var wolf = null
var hale = null


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _who(w, name: String):
	for id in w.entity_ids():
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	var hud = m.hud
	match n:
		5:
			var pc = w.pc_entity()
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time
			check("before a fight the pad and the Do row show", hud.pad.visible and hud._needs_grid.visible and not hud.in_fight_mode(), "pad %s" % hud.pad.visible)
			wolf = Animals.spawn_at(w, m.defs, "wolf", pc.pos + Vector2i(3, 0))
			Combat.engage(w, m.defs, wolf, pc)
		9:
			var pc = w.pc_entity()
			check("a fight puts the screen in its fight mode", hud.in_fight_mode(), "combat %s" % [pc.combat])
			check("the d-pad, Stance and Pack are hidden", not hud.pad.visible and not hud._stance_button.visible and not hud._pack_button.visible, "pad %s" % hud.pad.visible)
			check("Zoom stays (0.59: shooting at something off-screen; 0.80: on the fight's row)", hud.fight_zoom_button.is_visible_in_tree(), "")
			check("the top bar's words are hidden, the needs moved down over Fight (0.80)", hud._needs_grid.get_parent() == hud.stats_panel and not hud._date.is_visible_in_tree() and not hud._time.is_visible_in_tree(), "")
			var tools_shown := false
			for c in hud._fight_hides:
				if c is HBoxContainer and c.visible:
					tools_shown = true
			check("Do, Talk, Eat, Drink and Rest are hidden", not tools_shown, "")
			check("Menu stays (0.80: an icon on the fight's row)", hud.fight_menu_button.is_visible_in_tree(), "no Menu shown")
			check("Stance stays, on the fight's row (0.80: its sheet has Flee; no fight bar)", hud.fight_stance_button.is_visible_in_tree(), "")
			check("the Fight toggle stays (it runs the fight's time: Fight/Pause)", hud.hold_button.is_visible_in_tree() and hud.hold_button.text in ["Fight", "Tap to pause"], hud.hold_button.text)
			Combat.leave_combat(w, pc)
			Combat.leave_combat(w, wolf)
			w.entities.erase(wolf.id)
			m._stop_time()   # (0.70: the fight ran the clock by itself, and the lull would keep it going)
		13:
			check("after the fight everything is back", not hud.in_fight_mode() and hud.pad.visible and hud._needs_grid.is_visible_in_tree() and hud._stance_button.visible and hud._time.is_visible_in_tree() and _menu_visible(hud), "")
			# The shield: with the axe only carried, beside a spear in hand.
			var pc = w.pc_entity()
			pc.inventory = []
			Inventory.add(pc.inventory, "axe", 1)
			Inventory.add(pc.inventory, "shield", 1)
			pc.stance = {"intent": "aggressive", "method": "melee"}
			var g: Array = m._gear_groups(pc, true, true)
			var in_hand := _titles(g, "In hand")
			var spare := _titles(g, "Spare")
			check("with a two-handed axe the shield isn't In hand", not in_hand.any(func(t): return "Shield" in t), "%s" % [in_hand])
			check("it is only carried: no Spare tile for it (0.60.1)", spare.is_empty(), "%s" % [spare])
			pc.inventory = []
			Inventory.add(pc.inventory, "spear", 1)
			Inventory.add(pc.inventory, "shield", 1)
			pc.stance = {"intent": "defensive", "method": "melee"}
			g = m._gear_groups(pc, true, true)
			check("beside a spear it is In hand", _titles(g, "In hand").any(func(t): return "Shield" in t), "%s" % [_titles(g, "In hand")])
			# The arrows: an hour's fall, then ten minutes of warming.
			var hist := []
			for i in 26:
				hist.append([i * 120, 60.0 - i * 1.2])
			for i in 5:
				hist.append([3120 + i * 120, 30.0 + i * 2.0])
			check("warming for ten minutes after an hour's chill points up", Main._trend_of(hist, 3720, 40.0) > 0, "%d" % Main._trend_of(hist, 3720, 40.0))
			check("an hour's chill points down", Main._trend_of(hist.slice(0, 26), 3000, 30.0) < 0, "")
			# Someone drawn: then out of sight, not where they were.
			hale = _who(w, "Hale")
			hale.pos = pc.pos + Vector2i(2, 0)
			hale.tier = 1
			hale.action = null
		17:
			var spr = m.map_view._people.get(hale.id)
			check("someone beside you is drawn", spr != null and spr.visible, "%s" % [spr])
			hale.pos = w.pc_entity().pos + Vector2i(70, 0)
		21:
			var spr = m.map_view._people.get(hale.id)
			check("out of sight, they aren't drawn where they were", spr != null and not spr.visible, "visible at %s" % [spr.position if spr != null else null])
			hale.pos = w.pc_entity().pos + Vector2i(0, 3)
		25:
			var spr = m.map_view._people.get(hale.id)
			var at: Vector2 = (Vector2(hale.pos) + Vector2(0.5, 0.5)) * 16.0
			check("back in sight they are drawn where they are", spr != null and spr.visible and spr.position.distance_to(at) < 1.0, "%s at %s, want %s" % [spr.visible if spr != null else null, spr.position if spr != null else null, at])
			# Writing into a lit fire, from Do.
			var pc = w.pc_entity()
			var fire = w.add_structure(m.defs, "campfire", pc.pos + Vector2i(1, 0), 6.0)
			Inventory.add(pc.inventory, "written_plan_well", 1)
			w.ledger_change("written_plan_well", 1)
			m._open_do()
			var b = _button("Burn written plan")
			check("beside a lit fire, Do offers to burn the plan", b != null, _sheet_text().substr(0, 500))
			if b != null:
				b.pressed.emit()
				check("and burning it takes it from the pack", Inventory.count(pc.inventory, "written_plan_well") == 0, "")
			m.sheet.close()
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _menu_visible(hud) -> bool:
	var stack: Array = [hud.top_panel]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and nd.text == "Menu":
			return nd.is_visible_in_tree()
		for c in nd.get_children():
			stack.append(c)
	return false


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


func _bodies(groups: Array, word: String) -> Array:
	if word == "In hand":   # 0.59 (see _titles)
		var out := []
		for g in groups:
			if g.get("hand", false):
				out += g.things.map(func(t): return String(t.get("body", "")))
		return out
	for g in groups:
		if String(g.word).begins_with(word):
			return g.things.map(func(t): return String(t.get("body", "")))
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
