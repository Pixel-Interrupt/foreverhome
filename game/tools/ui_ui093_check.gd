extends SceneTree
## 0.93 (the designer's notes of 2026-12-17) on the real screen:
##  1. an offer card ("X offers to teach you hunting") opens centred, no button over the pad; its
##     buttons ignore taps for a moment after it appears, then answer; a tap beside it does nothing;
##  2. a petition card (the headship card: Take it / Let someone else) the same;
##  3. Build → Paths: "Plan an earth path as I walk" beside the laying toggle, with an icon, tapped on
##     and off; a planned tile underfoot can have its plan taken off;
##  4. "Take up the earth path here" wears the spade (stat "do"), not the pack;
##  5. beside reeds the Drink hint says so.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_ui093_check.gd -- --world-dir /abs/dir --no-new-world --made-map

const Offers := preload("res://sim/systems/offers.gd")
const Places := preload("res://sim/systems/places.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Pictures := preload("res://view/pictures.gd")
const Clock := preload("res://sim/core/clock.gd")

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


func _button(words: String) -> Button:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if not nd.is_queued_for_deletion() and nd.is_visible_in_tree() and String(nd.text).begins_with(words):
			return nd
	return null


## Opens a folded group (its rows hidden under one button) if it is shut.
func _unfold(words: String) -> void:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if nd.is_visible_in_tree() and String(nd.text).begins_with(words + " (") and _button("Plan ") == null and _button("Take ") == null:
			nd.pressed.emit()
			await _frames(4)
			return


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet._rows.find_children("*", "Label", true, false):
		bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		bits.append("[%s]%s" % [b.text, "" if b.is_visible_in_tree() else " (hidden)"])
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
	await _offer_card(w, defs, pc)
	await _petition_card(w, defs, pc)
	await _plan_rows(w, defs, pc)
	_reeds(w, defs, pc)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _a_neighbour(w, pc):
	var home: String = Places.home_id(w, pc)
	for o in Places.members(w, home):
		if o.id != pc.id and o.alive:
			return o
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.id != pc.id:
			return e
	return null


## The card's place: centred, its foot above the pad.
func _placed(tag: String) -> void:
	var vh: float = m.get_viewport().get_visible_rect().size.y
	var r: Rect2 = m.sheet._panel.get_global_rect()
	var pad_top: float = m.hud.pad.get_global_rect().position.y
	check(tag + ": centred (the sheet knows it)", m.sheet.centred, "")
	check(tag + ": no part of it over the pad (foot %.0f, pad top %.0f)" % [r.end.y, pad_top], r.end.y <= pad_top + 0.5, "")
	var mid := r.position.y + r.size.y * 0.5
	check(tag + ": in the middle, or as low as it can be above the pad (middle %.0f of %.0f)" % [mid, vh],
			absf(mid - vh * 0.5) <= 2.0 or absf(r.end.y - (pad_top - m.sheet.PAD_GAP)) <= 2.0, "")


func _offer_card(w, defs, pc) -> void:
	var from = _a_neighbour(w, pc)
	check("1: someone to offer", from != null, "")
	if from == null:
		return
	Offers.make(w, defs, from, {"what": "teach", "skill": "hunting"})
	m._open_offer()
	var b := _button("Accept")
	check("1: the offer card is up with Accept", m.sheet.visible and b != null, "")
	if b == null:
		return
	await process_frame   # (a tap lands a frame on at the soonest: the rows' guard is set as they enter)
	b.pressed.emit()   # a thumb still on the pad, the moment it appears
	await _frames(2)
	check("1: a tap in the first moment does nothing", pc.ai.has("offer") and m.sheet.visible, "")
	m.sheet._dim_tapped()
	check("1: a tap beside it doesn't put it away", m.sheet.visible, "")
	await _frames(10)
	_placed("1")
	await _frames(30)   # past the guard (0.4 s at 60 frames a second)
	b = _button("Decline")
	b.pressed.emit()
	await _frames(3)
	check("1: after the moment, Decline answers it", not pc.ai.has("offer") and not m.sheet.visible, "")


func _petition_card(w, defs, pc) -> void:
	var home: String = Places.home_id(w, pc)
	var head = _a_neighbour(w, pc)
	if head == null or Places.home_id(w, head) != home:
		check("2: a housemate to head home", false, "")
		return
	Trouble.place_entity(w, home).ai["head"] = head.id
	pc.ai["petition"] = {"kind": "headship", "place": home, "from": head.id, "nm": head.name, "far_name": Places.label(w, home),
			"why": "old", "t": w.time, "until": w.time + 36 * Clock.HOUR}
	m._open_petition()
	await _frames(10)
	var take := _button("Take it")
	var other := _button("Let someone else")
	check("2: the headship card's two answers", take != null and other != null, "")
	_placed("2")
	pc.ai.erase("petition")
	m.sheet.close()
	await _frames(3)


func _plan_rows(w, defs, pc) -> void:
	var home: String = Places.home_id(w, pc)
	pc.pos = Places.area(w, home).get_center()
	# a free tile near home that would take an earth path (not the village's worn ground: that is as quick already)
	var found := false
	for r in range(1, 40):
		for d in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r)]:
			var p: Vector2i = pc.pos + d
			if not found and w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null and Paths.at(w, p) == "" \
					and Paths.lay_refusal(w, defs, null, "earth_path", p, false) == "":
				pc.pos = p
				found = true
	check("3: a tile near home that would take a path", found, "")
	m._open_build_list()
	await _frames(6)
	await _unfold("Paths")
	var plan := _button("Plan an earth path as I walk")
	check("3: the plan toggle is on Build", plan != null, _sheet_text())
	if plan == null:
		return
	check("3: with an icon", plan.icon != null or plan.has_meta("icon_of"), "")
	plan.pressed.emit()
	await _frames(6)
	await _unfold("Paths")
	check("3: tapped, planning is on and the tile planned", String(pc.ai.get("plan_pave", "")) == "earth_path" and w.path_plans.has(Paths.index(w, pc.pos)),
			"%s, %d plans" % [pc.ai.get("plan_pave"), w.path_plans.size()])
	var off := _button("Planning an earth path as I walk: on")
	check("3: it reads as on", off != null, "")
	if off != null:
		off.pressed.emit()
		await _frames(6)
	check("3: tapped again, it stops", not pc.ai.has("plan_pave"), "")
	await _unfold("Paths")
	var unplan := _button("Take the plan off here")
	check("3: the plan underfoot can be taken off", unplan != null, "")
	if unplan != null:
		unplan.pressed.emit()
		await _frames(6)
		check("3: taken off", not w.path_plans.has(Paths.index(w, pc.pos)), "")
	# 4: the take-up row's picture
	Paths.set_kind(w, defs, pc.pos, "earth_path")
	m._open_build_list()
	await _frames(6)
	await _unfold("Paths")
	var up := _button("Take up the earth path here")
	check("4: Take up is on Build", up != null, "")
	if up != null:
		check("4: its picture is the spade, not the pack", up.get_meta("icon_of", null) == Pictures.stat("do"), "")
	Paths.set_kind(w, defs, pc.pos, "")
	m.sheet.close()
	await _frames(3)


func _reeds(w, defs, pc) -> void:
	var mp = w.map
	for y in range(2, mp.height - 2):
		for x in range(2, mp.width - 2):
			var r := Vector2i(x, y)
			if mp.terrain_at(r) != "reeds":
				continue
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var g: Vector2i = r + d
				var near_water := false
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var q := g + Vector2i(dx, dy)
						if mp.in_bounds(q) and mp.terrain_at(q) in ["stream", "ford"] or w.structure_at(q) != null:
							near_water = true
				if mp.walkable(g) and not mp.has_tag(g, "water") and not near_water:
					pc.pos = g
					pc.inventory.clear()
					var hint: String = m._drink_hint()
					check("5: beside reeds, Drink says so ('%s')" % hint, hint == "Tap Drink: the reeds are beside you.", "")
					return
	check("5: reeds on the map away from a stream", false, "")
