extends SceneTree
## 0.79 Here Be Dragons on the real screen (411 x 888): the land map with the world above it (where
## you are, home), pushing off the map's edge (asked, then the loading screen with its progress, then
## the next map with you at its edge), the world's end said, Talk → Band's Leave band and its warning,
## coming back (the away card), and the new world's map pick and village pick.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_worlds079_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Atlas := preload("res://sim/systems/atlas.gd")
const Places := preload("res://sim/systems/places.gd")
const Help := preload("res://view/help.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	Atlas.build_days = 2   # (a new land's two seasons are a minute or more on the phone; the screen is the same with two days)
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


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _text(node) -> String:
	var out := PackedStringArray()
	var stack: Array = [node]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if (nd is Label or nd is Button or nd is RichTextLabel) and nd.is_visible_in_tree():
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


## Nothing of `node`'s ends past the screen's right edge.
func _fits(node) -> String:
	var wide: float = root.get_visible_rect().size.x
	var stack: Array = [node]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Control and nd.is_visible_in_tree() and (nd is Label or nd is Button):
			var r: Rect2 = nd.get_global_rect()
			if r.end.x > wide + 1.0:
				return "%s '%s' ends at %.0f" % [nd.name, String(nd.text).left(40), r.end.x]
		for c in nd.get_children():
			stack.append(c)
	return ""


func _to_edge(w, dir: Vector2i) -> void:
	var pc = w.pc_entity()
	var at := Vector2i(w.map.width - 1 if dir.x > 0 else (0 if dir.x < 0 else w.map.width / 2), w.map.height / 3)
	var along := Vector2i(0, 1)
	for i in 400:
		for s in [1, -1]:
			var p: Vector2i = at + along * i * s
			if p.y >= 0 and p.y < w.map.height and w.map.walkable(p) and w.structure_at(p) == null:
				pc.pos = p
				pc.action = null
				return


func _wait_cross(shot_name: String) -> void:
	var shot := false
	for i in 20000:
		await process_frame
		if not shot and m.crossing_screen.visible and m.crossing_screen.stage_words.begins_with("Its days"):
			shot = true
			await _shot(shot_name)
		if m._cross.is_empty():
			break


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(240)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	check("on_the_world", Atlas.on(w), "cell '%s'" % w.cell)
	if not Atlas.on(w):
		_end()
		return
	var start := String(w.cell)
	# the land map, with the world above it
	m.minimap.toggle()
	await _frames(10)
	var mt := _text(m.minimap)
	check("land_map_names_the_land", mt.contains(Atlas.map_name(w.atlas, start)), mt.left(200))
	check("land_map_shows_the_world", m.minimap.world_grid.is_visible_in_tree() and m.minimap.world_grid.size.y > 40, "grid %s" % m.minimap.world_grid.size)
	check("land_map_says_home", mt.contains("Home is here"), mt.left(300))
	check("land_map_fits", _fits(m.minimap) == "", _fits(m.minimap))
	await _shot("landmap_world")
	m.minimap.toggle()
	# someone of home walks with you
	var pc = w.pc_entity()
	_to_edge(w, Vector2i(1, 0))
	var mate = null
	for e in w.living_people():
		if e.id != pc.id and Places.home_id(w, e) != "" and e.tier == 1:
			mate = e
			break
	if mate == null:
		for e in w.living_people():
			if e.id != pc.id and Places.home_id(w, e) != "":
				mate = e
				break
	mate.pos = Atlas.open_near(w, pc.pos + Vector2i(-2, 1))
	mate.tier = 1
	mate.t2 = {}
	mate.action = null
	mate.ai["follow"] = {"l": pc.id, "t": w.time}
	m.map_view.centre()
	await _frames(5)
	# pushing off the edge: asked
	m._on_pad(Vector2i(1, 0))
	await _frames(10)
	var st := _text(m.sheet)
	check("asked_to_go_on", m.sheet.visible and st.contains("Go on east") and st.contains(mate.name), st.left(300))
	check("ask_fits", _fits(m.sheet) == "", _fits(m.sheet))
	await _shot("cross_ask")
	m._start_cross(Vector2i(1, 0))
	await _frames(2)
	check("loading_screen_up", m.crossing_screen.visible and m.crossing_screen.land != "", "visible %s" % m.crossing_screen.visible)
	check("loading_screen_fits", _fits(m.crossing_screen) == "", _fits(m.crossing_screen))
	await _shot("crossing_start")
	await _wait_cross("crossing_progress")
	await _frames(10)
	w = m.world
	var east := Atlas.neighbour(w.atlas, start, Vector2i(1, 0))
	check("arrived_on_the_next_map", w.cell == east and not m.crossing_screen.visible, "cell %s" % w.cell)
	check("at_the_matching_edge", w.pc_entity().pos.x <= 3, "%s" % w.pc_entity().pos)
	check("the_band_came", w.entities.has(mate.id) and w.entities[mate.id].alive, "")
	var said: Array = m.hud.history.filter(func(h): return String(h.text).contains("for the first time"))   # (the bell's list: a loaded machine's frames can outlast the toast)
	check("toast_says_new_land", not said.is_empty() and Color(said[-1].colour) == load("res://view/palette.gd").HEARTH, "%s" % [m.hud.history.slice(-3)])
	await _shot("arrived")
	m.minimap.toggle()
	await _frames(10)
	mt = _text(m.minimap)
	check("land_map_after_says_home_elsewhere", mt.contains("Home is in %s" % Atlas.map_name(w.atlas, start)), mt.left(300))
	await _shot("landmap_away")
	m.minimap.toggle()
	# Talk → Band: Leave band, with its warning
	m._open_band()
	await _frames(10)
	st = _text(m.sheet)
	check("band_has_leave_band", st.contains("Leave band") and st.contains("without you"), st.left(300))
	await _shot("band_leave_row")
	m._ask_leave_band()
	await _frames(10)
	st = _text(m.sheet)
	check("leave_band_warns", st.contains("will go back without you") and st.contains(mate.name), st.left(300))
	check("leave_band_fits", _fits(m.sheet) == "", _fits(m.sheet))
	await _shot("leave_band_card")
	m.sheet.close()
	# the world's end: said, not crossed
	var cell_was := String(w.cell)
	var at := Atlas.cell_of(cell_was)
	w.cell = Atlas.key(at.x, 0)
	w.atlas.maps[w.cell] = w.atlas.maps.get(w.cell, {})
	var why := Atlas.crossing_refusal(w, m.defs, Vector2i(0, -1))
	w.cell = cell_was
	check("worlds_end_said", why.contains("world's end"), why)
	# back west: the away card
	m.sheet.close()
	_to_edge(w, Vector2i(-1, 0))
	load("res://sim/sim.gd").run(w, m.defs, 26 * 3600)   # (a day and more on this land, so home has a day to catch up)
	m._start_cross(Vector2i(-1, 0))
	await _wait_cross("crossing_back")
	await _frames(20)
	check("home_again", m.world.cell == start, m.world.cell)
	check("away_card_shown", m.season_card.visible, "")
	await _shot("home_again")
	if m.season_card.visible:
		m.season_card.hide()
	# Help explains it
	var page := Help.text("world", m.defs)
	check("help_world", page.contains("world's end") and page.contains("Leave band"), page.left(100))
	# the new world: the map, then the village
	m._open_new_world(true)
	await _frames(20)
	var nw = m.new_world
	check("new_world_has_the_map_pick", nw.world_pick != null and nw.world_pick.is_visible_in_tree(), "")
	nw.pick_cell("3,2")
	nw.make_map_now()
	nw.make_cards_now()
	await _frames(10)
	var nt := _text(nw)
	check("picked_map_named", nt.contains(Atlas.map_name(nw.world_atlas(), "3,2")), nt.left(300))
	check("opts_carry_the_map", String(nw.opts().cell) == "3,2" and int(nw.opts().map_seed) == Atlas.cell_seed(int(nw.choice.seed), "3,2"), "%s" % nw.opts())
	check("villages_listed", not nw.starts().is_empty() and nw.cards_ready(), "")
	check("new_world_fits", _fits(nw) == "", _fits(nw))
	await _shot("new_world_map_pick")
	var sc = nw.find_children("*", "ScrollContainer", true, false)
	if not sc.is_empty():
		sc[0].scroll_vertical = 520
		await _frames(5)
		await _shot("new_world_village_pick")
	m._close_new_world()
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
