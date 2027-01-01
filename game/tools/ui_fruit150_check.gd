extends "res://tools/ui_mercantile130_check.gd"
## 1.5 on the real screen (411 x 888): an orchard through the year on the map, what Do offers beside it, and
## what a tapped tree says; a wild tree in blossom among the woods.
##   xvfb-run -a godot-4.8 --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_fruit150_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Orchard := preload("res://sim/systems/orchard.gd")
const Work := preload("res://sim/systems/work.gd")


func _at_season(w, index: int) -> void:
	var days := int(m.defs.config.calendar.season_days)
	var year := 4 * days * Clock.DAY
	w.time = (int(w.time) / year + (1 if index == 0 else 0)) * year + (index * days + 9) * Clock.DAY + 10 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 4.0}
	w.depleted.clear()


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(60)
	m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var pc = w.pc_entity()
	var home: Rect2i = Places.home_area(w, pc)
	var at := Vector2i(-1, -1)
	for r in range(2, 40):
		for y in range(home.position.y - r, home.end.y + r):
			for x in range(home.position.x - r, home.end.x + r):
				if at.x < 0 and _open(w, Vector2i(x, y)):
					at = Vector2i(x, y)
		if at.x >= 0:
			break
	pc.action = null
	pc.pos = at + Vector2i(1, 0)
	for k in 6:
		Work.work_out(w, m.defs, at + Vector2i((k % 3) * 2, 1 + (k / 3) * 2), "apple_tree" if k % 3 < 2 else "plum_tree")
	w.add_structure(m.defs, "young_apple_tree", at + Vector2i(1, 2), 0.0)
	var tree := at + Vector2i(0, 1)
	pc.pos = at
	for s in [["spring", 0], ["summer", 1], ["autumn", 2], ["winter", 3]]:
		_at_season(w, int(s[1]))
		m.season_card.hide()
		await _frames(20)
		m.season_card.hide()
		await _shot("%s" % s[0])
		if s[0] == "autumn":
			m._open_do()
			await _frames(5)
			check("beside an apple tree in autumn, Do offers its apples", _button("Pick apples") != null, _texts(m.sheet).left(400))
			await _shot("do_autumn")
			m.sheet.close()
		elif s[0] == "spring":
			m._open_do()
			await _frames(5)
			check("in spring, a graft of it", _button("Cut apple grafts") != null, _texts(m.sheet).left(600))
			await _shot("do_spring")
			m.sheet.close()
			m._open_inspect(tree)
			await _frames(5)
			var said := _texts(m.sheet)
			check("a tapped tree says it is in blossom", "in blossom" in said and "Apple tree" in said, said.left(400))
			await _shot("inspect")
			m.sheet.close()
	# a wild one: the player beside it, in spring
	_at_season(w, 0)
	var wild := Vector2i(-1, -1)
	for y in range(4, w.map.height - 4):
		for x in range(4, w.map.width - 4):
			var p := Vector2i(x, y)
			if wild.x < 0 and w.map.has_tag(p, "forest") and Orchard.wild_at(m.defs, "take_wild_apple_graft", p) and w.map.ground_walkable(p + Vector2i(0, 1)):
				wild = p
	pc.pos = wild + Vector2i(0, 1)
	await _frames(30)
	m.season_card.hide()
	check("a wild tree in blossom is drawn where it stands", m.map_view.wild_trees().any(func(t): return t[0] == wild), str(m.map_view.wild_trees()))
	await _shot("wild")
	m._open_do()
	await _frames(5)
	check("and Do offers its graft", "graft" in _texts(m.sheet), _texts(m.sheet).left(400))
	await _shot("do_wild")
	m.sheet.close()
	# 1.6 (wild_fruit_bears): and in autumn its apples, on the map till they are picked, and in Do
	_at_season(w, 2)
	await _frames(30)
	m.season_card.hide()
	check("in autumn its apples show on the map", m.map_view.wild_trees().any(func(t): return t[0] == wild and t[1] == "pick_wild_apples"), str(m.map_view.wild_trees()))
	await _shot("wild_autumn")
	m._open_do()
	await _frames(5)
	check("and Do offers them", "Pick wild apples" in _texts(m.sheet), _texts(m.sheet).left(400))
	await _shot("do_wild_autumn")
	m.sheet.close()
	m._open_inspect(wild)
	await _frames(5)
	await _shot("inspect_wild_autumn")
	m.sheet.close()
	w.depleted["pick_wild_apples"] = {wild: w.time + 86400 * 30}
	check("once picked it is a tree among the rest", not m.map_view.wild_trees().any(func(t): return t[0] == wild), "")
	w.depleted.erase("pick_wild_apples")
	for look in ["apple_blossom", "plum_blossom"]:   # (blossom_green: green crowns with flowers among the leaves)
		var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		load("res://view/tile_art.gd")._fruit_tree(img, 0, load("res://view/tile_art.gd").FRUIT_LOOKS[look])
		var green := 0
		var flower := 0
		for y in 13:
			for x in 16:
				var c := img.get_pixel(x, y)
				if c.a > 0.0 and c.g > c.r + 0.1 and c.g > c.b + 0.1:
					green += 1
				elif c.a > 0.0 and c.r > 0.75:
					flower += 1
		check("a_tree_in_blossom_has_green_leaves", green > flower * 2 and flower >= 20, "%s: %d green, %d flowers" % [look, green, flower])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _open(w, at: Vector2i) -> bool:
	for dx in range(-1, 7):
		for dy in range(-1, 6):
			var p := at + Vector2i(dx, dy)
			if not w.map.in_bounds(p) or not String(w.map.terrain_at(p)) in ["grass", "meadow"] or w.structure_at(p) != null:
				return false
	return true
