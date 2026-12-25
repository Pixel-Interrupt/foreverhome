extends SceneTree
## 0.96 on the real screen, headless: a burial ground's reserved block is drawn on the map; its
## marker stands on the block's middle; tapping the marker opens its sheet (whose ground, graves
## laid and free) with "Move the burial ground" for the village's head; pressed, a tap shows the
## whole block's ghost (red, and why, on bad ground), a tap elsewhere moves the ghost, and a tap on
## the shown ground plans the move (0.97: pegged out on the map, Call off the move on the marker's sheet,
## Move the burial ground in Do beside it), worked to its end it moves the ground (the graves with it, and the
## drawn stone with no reload); 0.97: the reserved block is drawn only while the marker's sheet is open or a
## move is placed; anyone else finds the button in the red
## fold saying only the head can. And Oaksingers' forest paths: for an oaksinger on wooded ground
## the Build → Paths "Forest path here" row is enabled, marked "sung", and its words say no wood
## comes of it; for anyone else it says to fell the trees first.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_burial096_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const R := preload("res://tools/ui_rows065.gd")
const Graves := preload("res://sim/systems/graves.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Clock := preload("res://sim/core/clock.gd")
const Building := preload("res://sim/systems/building.gd")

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
	if m.world == null or n != 5:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	var home: String = Places.home_id(w, pc)
	var other = null
	for mm in Places.members(w, home):
		if mm.id != pc.id and mm.alive and mm.kind == "person":
			if other == null:
				other = mm
			else:
				Needs.die(w, defs, mm, "food")   # one buried by the other
				break
	w.time += Graves.BURY_AFTER_DAYS * Clock.DAY
	w.skipping = true
	Graves.day(w, defs)
	w.skipping = false
	var pe = w.entities[int(w.place_ids[home])]
	var mk = Graves.marker_of(w, home)
	check("the ground has its marker on its middle", mk != null and Vector2i(int(mk.pos[0]), int(mk.pos[1])) == Graves.marker_tile(pe), "%s, ground %s" % [mk, pe.ai.get("graves_at")])
	if mk == null:
		return _finish()
	var t := Vector2i(int(mk.pos[0]), int(mk.pos[1]))
	pc.pos = t + Vector2i(0, 5)
	m.map_view.refresh()
	m.map_view._refresh_grounds()
	check("the reserved block isn't drawn until its marker is tapped", m.map_view.grounds_drawn.is_empty(), "%s" % [m.map_view.grounds_drawn])
	# the head
	pe.ai["head"] = pc.id
	m._on_map_tapped(t)
	var txt := _sheet_text()
	check("tapping the marker opens its sheet", txt.contains("Burial ground") and txt.contains("free"), txt.substr(0, 300))
	m.map_view._refresh_grounds()
	check("with its sheet open, the reserved block is drawn", Graves.ground_rect(pe).grow(1) in m.map_view.grounds_drawn and m.map_view.grounds_drawn.size() == 1, "%s" % [m.map_view.grounds_drawn])
	m.sheet.close()
	m.map_view._refresh_grounds()
	check("the sheet closed, the block is hidden again", m.map_view.grounds_drawn.is_empty(), "%s" % [m.map_view.grounds_drawn])
	m._on_map_tapped(t)
	var mv = _button("Move the burial ground")
	check("the head can move it", mv != null and not mv.disabled and _has_icon(mv), "%s" % [mv])
	if mv == null:
		return _finish()
	mv.pressed.emit()
	check("pressed, the ground is being moved", m._moving_ground == home, m._moving_ground)
	m.map_view._refresh_grounds()
	check("while the move is placed, the block is drawn", Graves.ground_rect(pe).grow(1) in m.map_view.grounds_drawn, "%s" % [m.map_view.grounds_drawn])
	var c: Vector2i = Places.area(w, home).get_center()
	m._on_map_tapped(c)
	check("a tap in the village shows the ghost red, the whole block", m.map_view._ghost.visible and m.map_view._ghost.modulate.g < 0.6 and m._place_at == c, "%s %s" % [m.map_view._ghost.modulate, m._place_at])
	var spot := _good_spot(w, defs, home)
	check("there is somewhere it can go", spot.x >= 0)
	if spot.x < 0:
		return _finish()
	m._on_map_tapped(spot)
	var frame: PackedVector2Array = m.map_view._ghost_frame.points
	var want: Rect2i = Graves.block_at(pe, spot).grow(1)
	check("a tap elsewhere moves the ghost there, green, framing the block", m.map_view._ghost.modulate.g > 0.9 and frame.size() == 4 and Vector2i(frame[0] / 16.0) == want.position and Vector2i(frame[2] / 16.0) == want.end, "%s vs %s" % [frame, want])
	var graves_before: int = w.structures.filter(func(s): return Graves.is_grave(defs, s) and Graves.ground_rect(pe).has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))).size()
	m._on_map_tapped(spot)
	var mvp = Graves.move_plan_of(w, home)   # 0.97: the move is planned, then worked like building
	check("a tap on the shown ground plans the move there", mvp != null and Vector2i(int(mvp.pos[0]), int(mvp.pos[1])) == spot and Graves.marker_tile(pe) != spot and m._moving_ground == "", "%s %s %s" % [mvp, Graves.marker_tile(pe), m._moving_ground])
	if mvp == null:
		return _finish()
	m.map_view._refresh_grounds()
	check("planned, the ground is hidden again", m.map_view.grounds_drawn.is_empty() and m.map_view.grounds_planned.is_empty(), "%s %s" % [m.map_view.grounds_drawn, m.map_view.grounds_planned])
	m._open_ground_marker(Graves.marker_of(w, home))
	m.map_view._refresh_grounds()
	check("with the marker's sheet open, the new ground is pegged out", Graves.plan_block(mvp).grow(1) in m.map_view.grounds_planned, "%s" % [m.map_view.grounds_planned])
	var co = _button("Call off the move")
	var mv2 = _button("Move the burial ground")
	check("the marker's sheet has the work left and Call off the move", co != null and not co.disabled and _sheet_text().contains("work left") and (mv2 == null or mv2.disabled), _sheet_text().substr(0, 400))
	m.sheet.close()
	var pc_was = pc.pos
	pc.pos = spot + Vector2i(0, 1)
	m._open_do()
	check("Do beside it offers Move the burial ground", _button("Move the burial ground") != null, _sheet_text().substr(0, 400))
	m.sheet.close()
	# 0.97 (the designer: "the grey highlight indicator moved but the main headstone didn't"): worked
	# to its last hour; then, as 0.96's instant move did, the ground moves with nothing else in the
	# signature changing (the plan already out of the list, the view drawn with both spots in it):
	# the drawn stone must go with the ground (it stayed: the map's signature didn't say where things stand)
	for k in 200:
		if Building.hours_left(defs, mvp) <= 1.5:
			break
		Building.add_labour(w, defs, pc, mvp, Clock.HOUR)
	var mk_id := int(Graves.marker_of(w, home).id)
	w.plans.erase(mvp)
	pc.pos = (t + spot) / 2
	m.map_view.refresh()
	m.map_view.draw_built()
	Graves.finish_move(w, defs, mvp, pc)
	check("worked to its end, the ground moves there", Graves.move_plan_of(w, home) == null and Graves.marker_tile(pe) == spot, "%s" % [Graves.marker_tile(pe)])
	var mk2 = Graves.marker_of(w, home)
	check("the marker stands on the new ground's middle, the old spot clear", mk2 != null and int(mk2.id) == mk_id and Vector2i(int(mk2.pos[0]), int(mk2.pos[1])) == spot and (w.structure_at(t) == null or not Graves.is_marker(defs, w.structure_at(t))), "%s, at the old spot %s" % [mk2, w.structure_at(t)])
	for k in 11:
		m.map_view.refresh()
	var spr = m.map_view._built_drawn.sprite_of.get(mk_id) if m.map_view._built_drawn != null else null
	check("the drawn stone moved with it, without a reload", spr != null and is_instance_valid(spr) and int(round(spr.position.x / 16.0)) == spot.x and absi(int(round(spr.position.y / 16.0)) - spot.y) <= 3, "%s vs %s" % [spr.position if spr != null and is_instance_valid(spr) else null, spot])
	var r2 = load("res://sim/save/codec.gd").from_dict(JSON.parse_string(JSON.stringify(load("res://sim/save/codec.gd").to_dict(w, defs, "t"), "", true, true)), defs)
	var mk3 = Graves.marker_of(r2.world, home)
	check("a reload agrees", mk3 != null and Vector2i(int(mk3.pos[0]), int(mk3.pos[1])) == spot and Graves.marker_tile(r2.world.entities[int(r2.world.place_ids[home])]) == spot, "%s" % [mk3])
	pc.pos = pc_was
	var graves_after: int = w.structures.filter(func(s): return Graves.is_grave(defs, s) and Graves.ground_rect(pe).has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))).size()
	check("the graves went with it", graves_after == graves_before and graves_after >= 1, "%d -> %d" % [graves_before, graves_after])
	check("no ghost left", not m.map_view._ghost.visible)
	# someone else heads it
	if other != null:
		pe.ai["head"] = other.id
		m._open_ground_marker(Graves.marker_of(w, home))
		R.open_fold(m.sheet, "Can't")
		mv = _button("Move the burial ground")
		check("anyone else can't, and is told why", mv != null and mv.disabled and _sheet_text().contains("Only the head of"), _sheet_text().substr(0, 400))
		m.sheet.close()
	# Oaksingers' forest paths
	var tree := _tree(w, defs, pc.pos)
	check("a living tree to stand on", tree.x >= 0)
	if tree.x >= 0:
		pc.pos = tree
		pc.skills.erase(Oaksong.SKILL)
		m._open_build_list()
		R.open_fold(m.sheet, "Paths")
		var row = _button("Forest path here")
		check("without Oaksinging the forest path wants the trees felled", row != null and (row.disabled or not R.has_chip(row, "", "sung", "good")), "%s" % [R.chips(row) if row != null else _sheet_text().substr(0, 300)])
		m.sheet.close()
		pc.skills[Oaksong.SKILL] = 1.0
		m._open_build_list()
		R.open_fold(m.sheet, "Paths")
		row = _button("Forest path here")
		check("an oaksinger's forest path row is open, marked sung", row != null and not row.disabled and R.has_chip(row, "", "sung", "good"), "%s" % [R.chips(row) if row != null else _sheet_text().substr(0, 300)])
		var walk = _button("Lay a forest path as I walk")
		check("as you walk, the same mark", walk != null and R.chips(walk).any(func(cc): return cc[1] == "sung"), "%s" % [R.chips(walk) if walk != null else null])
		var words: String = m._path_words("forest_path")
		check("its words say no wood comes of it", words.contains("no wood comes of it"), words.right(200))
		m.sheet.close()
	return _finish()


func _finish() -> bool:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
	return true


func _good_spot(w, defs, home: String) -> Vector2i:
	var c: Vector2i = Places.area(w, home).get_center()
	var pe = w.entities[int(w.place_ids[home])]
	var cur := Graves.marker_tile(pe)
	for r in range(4, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t := c + Vector2i(dx, dy)
				if (t - cur).length() >= 3.0 and Graves.site_refusal(w, defs, home, t) == "":
					return t
	return Vector2i(-1, -1)


func _tree(w, defs, from: Vector2i) -> Vector2i:
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t := from + Vector2i(dx, dy)
				if Oaksong.tree_ok(w, defs, t) and w.map.walkable(t) and Paths.at(w, t) == "":
					return t
	return Vector2i(-1, -1)


func _has_icon(b) -> bool:
	if b is Button and b.icon != null:
		return true
	var stack: Array = [b]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is TextureRect and nd.texture != null:
			return true
		for c in nd.get_children():
			stack.append(c)
	return false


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
	return "\n".join(out)


func _button(prefix: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and String(nd.text).begins_with(prefix) and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null
