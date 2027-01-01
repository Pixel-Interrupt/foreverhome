extends SceneTree
## 0.97 on the real screen, from the designer's notes of 2026-12-21:
##  1. Drill at the yard and Shoot at the butts wear their skill's picture, not the spade;
##  2. a plan's Do row says whether its green is on the plan already (a tick on the chip; "Everything
##     is on it") or in your pack ("working on it puts that on");
##  3. a stray dog's sheet opens up to the top bar, as a person's ("very very short and scrolls a lot");
##  4. (0.98) food tossed to your dog with a real tap, every row's words stay inside their button (the
##     designer's screenshot: "Give Poppy a name" halfway down the sheet, its button empty);
##  5. (0.98) your companion is "them", not "it" (the designer: "once a dog or cat is a companion they
##     are a 'them' not an 'it'").
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_bits097_check.gd -- --world-dir /abs/dir --no-new-world

const Pictures := preload("res://view/pictures.gd")
const Building := preload("res://sim/systems/building.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Social := preload("res://sim/systems/social.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 60000:
		print("FAIL timed out")
		quit(1)
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _toasts() -> String:
	return " | ".join(m.hud.history.map(func(h): return String(h.text)))


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			bits.append("[%s]" % b.text)
	return " | ".join(bits)


func _button(words: String) -> Button:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if not nd.is_queued_for_deletion() and nd.is_visible_in_tree() and String(nd.text).begins_with(words):
			return nd
	return null


func _texts(node: Node) -> String:
	var bits := PackedStringArray()
	for c in node.find_children("*", "Label", true, false):
		bits.append(c.text)
	return " | ".join(bits)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	m._announce_events()
	# 1. the drills' pictures
	var spade = Pictures.stat("do")
	for pair in [["drill_melee", "melee"], ["shoot_at_butts", "ranged"]]:
		var t = m._process_icon(String(pair[0]))
		check("1: %s wears the %s picture" % pair, t != null and t == Pictures.stat(String(pair[1])) and t != spade, str(t))
	# 2. a plan beside the player
	var area: Rect2i = Places.area(w, Places.home_id(w, pc))
	var type := "drying_rack"
	var site := Vector2i(-1, -1)
	for y in range(area.position.y + 1, area.end.y - 2):
		for x in range(area.position.x + 1, area.end.x - 2):
			var p := Vector2i(x, y)
			if site.x < 0 and Building.placement_problem(w, defs, type, p) == "" and w.map.walkable(p + Vector2i(0, -1)) and w.structure_at(p + Vector2i(0, -1)) == null and Building.plan_at(w, defs, p + Vector2i(0, -1)) == null:
				site = p
	check("2: a site for a plan", site.x >= 0, "")
	if site.x >= 0:
		var why: String = m._apply({"type": "place_plan", "structure": type, "x": site.x, "y": site.y})
		pc.pos = site + Vector2i(0, -1)
		var pl = Building.plan_at(w, defs, site)
		check("2: the plan is laid", why == "" and pl != null, why)
		if pl != null:
			var need: Dictionary = Building.missing(defs, pl)
			for it in need:
				Inventory.add(pc.inventory, String(it), int(need[it]))
				w.ledger_change(String(it), int(need[it]))
			m._open_do()
			await _frames(6)
			var t := _sheet_text()
			check("2: in your pack: working on it puts it on", t.contains("In your pack · working puts it on"), t.left(500))
			var chips: Array = m._plan_chips(pc, pl)
			check("2: in the pack, no ticks", chips.all(func(c): return not String(c.text).begins_with("✓")), str(chips))
			m.sheet.close()
			pl["delivered"] = need.duplicate()
			for it in need:
				Inventory.take(pc.inventory, String(it), int(need[it]))
				w.ledger_change(String(it), -int(need[it]))
			m._open_do()
			await _frames(6)
			t = _sheet_text()
			check("2: on the plan: everything is on it", t.contains("All on it · just work"), t.left(500))
			chips = m._plan_chips(pc, pl)
			check("2: on the plan, each chip ticked", not chips.is_empty() and chips.all(func(c): return String(c.text).begins_with("✓")), str(chips))
			m.sheet.close()
	# 3. a stray's sheet, full height
	var spot: Vector2i = pc.pos + Vector2i(2, 0)
	while not w.map.walkable(spot) or w.structure_at(spot) != null:
		spot += Vector2i(0, 1)
	var dog = Animals.spawn_at(w, defs, "dog", spot)
	m._open_animal(dog)
	await _frames(8)
	var panel: Rect2 = m.sheet._panel.get_global_rect()
	var bar_end: float = m.sheet.top_bar.get_global_rect().end.y if m.sheet.top_bar != null else 0.0
	var vh: float = m.get_viewport().get_visible_rect().size.y
	check("3: a stray dog's sheet opens up to the top bar", m.sheet.visible and panel.position.y - bar_end < 60.0 and panel.size.y > vh * 0.6, "panel top %.0f, bar end %.0f, height %.0f of %.0f" % [panel.position.y, bar_end, panel.size.y, vh])
	m.sheet.close()
	await _frames(4)
	# 4. your dog fed with a real tap: the rows' words stay in their buttons
	Social.form(w, "companion", dog.id, pc.id)
	dog.persistent = true
	dog.ai["fed_at"] = w.time - 3 * 3600
	dog.ai["fed_day"] = -9
	Inventory.add(pc.inventory, "dried_meat", 3)
	w.ledger_change("dried_meat", 3)
	m._open_animal(dog)
	await _frames(10)
	var tossed := false
	for b in m.sheet.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and String(b.text).begins_with("Toss"):
			m.sheet._note_press(b)   # (as a finger's tap does: the redraw is anchored to it)
			b.pressed.emit()
			tossed = true
			break
	check("4: there is food to toss your dog", tossed, "")
	await _frames(30)
	var astray := PackedStringArray()
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_queued_for_deletion() or not b.is_visible_in_tree():
			continue
		for c in b.get_children():
			if c is VBoxContainer and c.get_global_rect().size.y > b.get_global_rect().size.y + 1.0:
				astray.append("%s: button %.0f tall, its words' box %.0f" % [b.text, b.get_global_rect().size.y, c.get_global_rect().size.y])
	check("4: fed with a tap, every row's words stay inside their button", astray.is_empty(), ", ".join(astray))
	# 5. (0.98) your companion is "them": the sheet's words and rows
	var said := PackedStringArray()
	for nd in m.sheet.find_children("*", "Label", true, false):
		if not nd.is_queued_for_deletion() and nd.is_visible_in_tree():
			said.append(String(nd.text))
	for nd in m.sheet.find_children("*", "Button", true, false):
		if not nd.is_queued_for_deletion() and nd.is_visible_in_tree():
			said.append(String(nd.text))
	var all_said := "\n".join(said)
	check("5: your companion is them, not it", all_said.contains("They keep at your heel") and all_said.contains("Give them a name") and all_said.contains("call them that")
			and not all_said.contains("It keeps at your heel") and not all_said.contains("Give it a name"), _sheet_text().substr(0, 700))
	m.sheet.close()
	# 6. (0.99, playtest: "my sung glow lantern is shining but doesn't appear to be giving off any
	# light"): a sung glow-lantern by night throws as much light as a standing torch beside it, not
	# a lantern's softened glow shared out to a third of one
	var free := []
	for r in range(2, 12):
		for dy in [-r, r]:   # (north first; south of them too, in a world with water or trees all along the north)
			for dx in range(-r, r + 1):
				var q: Vector2i = pc.pos + Vector2i(dx, dy)
				if free.size() < 2 and w.map.in_bounds(q) and w.map.walkable(q) and w.structure_at(q) == null and (free.is_empty() or absi(q.x - free[0].x) >= 4):
					free.append(q)
	var lp: Vector2i = free[0]
	var tp: Vector2i = free[1]
	var glow: Dictionary = w.add_structure(m.defs, "sung_lantern", lp, 10.0)
	var torch: Dictionary = w.add_structure(m.defs, "standing_torch", tp, 3.0)
	w.time = w.time - w.time % 86400 + 86400 + 3600   # (the small hours of tomorrow)
	m.map_view.draw_built()
	await _frames(20)
	var energy := {}
	for pair in m.map_view._lights:
		if pair[0] == glow or pair[0] == torch:
			energy[int(pair[0].id)] = snappedf(float(pair[1].energy), 0.001)
	check("6: a sung glow-lantern lights the night as a torch does (%s)" % [energy],
			energy.has(int(glow.id)) and energy.has(int(torch.id)) and float(energy[int(glow.id)]) >= 0.75 * float(energy[int(torch.id)]), str(energy))
	# 7. (0.99.1, the perf test on the designer's world: "Back in Broadwold" after 347 days of births,
	# a village founded, and people moving said "All is as you left it"): on a land that isn't home,
	# the coming-back card tells what that land's history kept
	var since: int = w.time
	var pair := []
	for o in w.living_people():
		if o.kind == "person" and o.id != pc.id and pair.size() < 2:
			pair.append(o)
	for b in Social.bonds_of(w, pc.id):   # (homeless here: no bond to any place of this land)
		var o = w.entities.get(Social.other(b, pc.id))
		if o != null and o.kind == "place":
			w.bonds.erase(b)
	w.touch_bonds()
	w._home_cache.clear()
	w.time += 3600
	w.homestead_history.append({"t": w.time, "kind": "born", "who": [pair[0].id, pair[1].id], "data": {"name": "Wrenna", "place": "x", "child": 1}})
	m._show_away_card(since, "Back in Somewhere")
	await _frames(6)
	var card := []
	for nd in m.season_card._lines.get_children():
		if nd is Label and not nd.is_queued_for_deletion():
			card.append(String(nd.text))
	var card_said := "\n".join(card)
	check("7: back on a land not your home, the card tells its history", card_said.contains("Wrenna was born to") and not card_said.contains("All is as you left it"), card_said.left(600))
	m.season_card.hide()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
