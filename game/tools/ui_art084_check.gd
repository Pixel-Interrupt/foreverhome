extends SceneTree
## 0.84 (art) on the real screen:
##  - the glow-lanterns by the player's home, one charged and one spent, beside a standing lantern:
##    drawn with the map's art for each state (lit and out differ), the charged one's light the
##    data's width; photographed by day and at night with --shots;
##  - the store sheet's animal feed line while they graze: the winter's want against the feed put
##    by ([hay] 20 of 45 for winter), the very figures the chore board's line says, and "grazing"
##    still there while it fits on the one line.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_art084_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]
## (headless too, without the pictures). Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".
## tests/test_art084.py runs it.

const Inventory := preload("res://sim/systems/inventory.gd")
const Building := preload("res://sim/systems/building.gd")
const Places := preload("res://sim/systems/places.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const TileArt := preload("res://view/tile_art.gd")
const FeedWords := preload("res://view/feed_words.gd")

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
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 40000:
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
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
	print("shot " + shots.path_join(name + ".png"))


## Open ground for `type` near `near` (and a tile clear round it), or (-1, -1).
func _site(w, type: String, near: Vector2i, within := 8) -> Vector2i:
	var fp: Array = m.defs.get_def("structures", type).footprint
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(near.y - within, near.y + within):
		for x in range(near.x - within, near.x + within):
			var at := Vector2i(x, y)
			if Building.placement_problem(w, m.defs, type, at) != "":
				continue
			var clear := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := at + Vector2i(dx, dy)
					if w.structure_at(p) != null or not w.map.walkable(p):
						clear = false
			var d: int = (at - near).length_squared()
			if clear and d < best_d:
				best = at
				best_d = d
	return best


func _put(w, type: String, near: Vector2i, fuel := 0.0) -> Dictionary:
	var at := _site(w, type, near)
	if at.x < 0:
		return {}
	return w.add_structure(m.defs, type, at, fuel)


## The map's sprite standing on a structure's footprint (its rise above it), else null.
func _sprite(s: Dictionary):
	var d: Dictionary = m.defs.get_def("structures", s.type)
	var at := Vector2(int(s.pos[0]), int(s.pos[1]) - TileArt.rise(d)) * 16.0
	for nd in m.map_view.find_children("*", "Sprite2D", true, false):
		if not nd.is_queued_for_deletion() and nd.visible and nd.position == at and nd.texture != null:
			return nd
	return null


func _chips() -> Array:
	return m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("chip") and not h.is_queued_for_deletion())


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var mv = m.map_view
	var pc = w.pc_entity()
	pc.action = null
	m._stop_time()
	# --- the glow-lanterns, charged and spent, beside a standing lantern
	var near: Vector2i = pc.pos
	var lit := _put(w, "glow_lantern", near + Vector2i(2, -1), 6.0)
	var spent := _put(w, "glow_lantern", near + Vector2i(4, -1), 0.0)
	var lantern := _put(w, "standing_lantern", near + Vector2i(-2, -1), 2.0)
	check("there_is_ground_for_the_lamps", not lit.is_empty() and not spent.is_empty() and not lantern.is_empty())
	if lit.is_empty() or spent.is_empty():
		_end()
		return
	w.index_structures(defs)
	m._refresh_hud()
	mv.refresh()
	await _frames(20)
	var gd: Dictionary = defs.get_def("structures", "glow_lantern")
	var on: Texture2D = TileArt.structure(gd, true)
	var off: Texture2D = TileArt.structure(gd, false)
	check("the_glow_lantern_art_loads", on != null and off != null and on.get_size() == Vector2(16, 16 * (1 + TileArt.rise(gd))) and off.get_size() == on.get_size(), "%s %s" % [on, off])
	check("lit_and_out_differ", on != null and off != null and on.get_image().get_data() != off.get_image().get_data())
	var s_on = _sprite(lit)
	var s_off = _sprite(spent)
	var hour_was: int = w.time
	w.time += 12 * Clock.HOUR - w.time % Clock.DAY
	mv.refresh()
	await _frames(6)
	check("by_day_a_charged_one_is_out", s_on != null and s_on.texture == off)   # 1.5 (lanterns_out_by_day)
	w.time = hour_was + 23 * Clock.HOUR - hour_was % Clock.DAY
	mv.refresh()
	await _frames(6)
	s_on = _sprite(lit)
	s_off = _sprite(spent)
	check("the_map_draws_each_as_it_is", s_on != null and s_off != null and s_on.texture == on and s_off.texture == off, "%s %s" % [s_on, s_off])
	w.time = hour_was
	await _shot("lamps_day")
	var day_start: int = w.time - w.time % Clock.DAY
	w.time = day_start + Clock.DAY + 1 * Clock.HOUR   # the small hours
	m._refresh_hud()
	mv.refresh()
	await _frames(30)
	var glow = null
	for pair in mv._lights:
		if int(pair[0].id) == int(lit.id):
			glow = pair[1]
	check("the_charged_one_still_throws_its_light", glow != null and is_equal_approx(glow.texture_scale, float(gd.light_scale)) and glow.energy > 0.0,
			str(glow) if glow == null else str([glow.texture_scale, glow.energy]))
	await _shot("lamps_night")
	# a closer look, at the map's near zoom
	await _shot_zoomed("lamps_night_near", Vector2(int(lit.pos[0]) + 1, int(lit.pos[1])) * 16.0)
	w.time = day_start + Clock.DAY + 11 * Clock.HOUR
	m._refresh_hud()
	mv.refresh()
	await _frames(10)
	await _fodder(w, defs, pc)
	_end()


## The camera on `at`, twice the normal zoom, for one picture, then back.
func _shot_zoomed(name: String, at: Vector2) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	var cam: Camera2D = m.map_view._camera
	var was_zoom := cam.zoom
	var was_pos := cam.position
	var was_proc := cam.process_mode
	cam.process_mode = Node.PROCESS_MODE_DISABLED
	cam.zoom = Vector2.ONE * 4.0
	cam.position = at
	await _frames(4)
	await _shot(name)
	cam.zoom = was_zoom
	cam.position = was_pos
	cam.process_mode = was_proc


func _fodder(w, defs, pc) -> void:
	var home := Places.home_id(w, pc)
	var sd := int(defs.config.calendar.season_days)
	w.time = (2 * sd + 1) * Clock.DAY + 10 * Clock.HOUR   # autumn day 2: grazing, winter ahead
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	m._season_seen = "autumn"
	m._season_due = ""
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	var area := Places.area(w, home)
	for a0 in Livestock.owned(w, home):   # (1.1: the start's home may keep hens and pigs of its own, and pigs share the goats' hay)
		w.entities.erase(a0.id)
	for k in [["goat", 3], ["hen", 4]]:
		for i in int(k[1]):
			Livestock.keep(w, defs, String(k[0]), home, Livestock.herd_spot(w, defs, home, area.get_center()), 1)
	for store in Places.stores(w, defs, area):
		for item in ["hay", "barley", "barley_seed", "oats"]:
			var have := Inventory.count(store.storage, item)
			if have > 0:
				Inventory.take(store.storage, item, have)
				w.ledger_change(item, -have)
	var store: Dictionary = Places.stores(w, defs, area)[0]
	Inventory.add(store.storage, "hay", 20)
	Inventory.add(store.storage, "barley", 40)
	w.ledger_change("hay", 20)
	w.ledger_change("barley", 40)
	var at := Vector2i(-1, -1)
	for dy in range(-3, 5):
		for dx in range(-3, 5):
			var p := Vector2i(int(store.pos[0]) + dx, int(store.pos[1]) + dy)
			if at.x < 0 and w.map.walkable(p) and Commands.store_near(w, defs, p) == store:
				at = p
	check("a_tile_beside_the_home_store", at.x >= 0)
	pc.pos = at
	m.map_view.refresh()
	m._pack_tab = "store"
	m._open_pack()
	await _frames(10)
	var pools: Array = Livestock.feed_pools(w, defs, home).pools
	var goats: Dictionary = {}
	for p in pools:
		if p.heads.has("goat"):
			goats = p
	check("the_goats_graze_with_winter_ahead", not goats.is_empty() and float(goats.now) == 0.0 and int(goats.want) > 0, str(goats))
	var board: String = FeedWords.winter(w, defs, home, true)[0]
	var want := "%d of %d" % [int(goats.get("have", -1)), int(goats.get("want", -1))]
	var chips := _chips()
	var words: Array = chips.map(func(h): return String(h.get_meta("chip")))
	check("the_feed_line_has_the_winter_want_against_what_is_in (%s)" % want, want == "20 of 45" and want in words and "for winter" in words, str(words))
	check("the_same_figures_as_the_chore_board", board.contains("about %d hay" % int(goats.want)) and board.contains("have %d" % int(goats.have)), board)
	var line = null
	for h in chips:
		if String(h.get_meta("chip")) == want:
			line = h.get_parent()
	var in_line: Array = [] if line == null else line.get_children().map(func(h): return String(h.get_meta("chip", "")))
	check("grazing_kept_as_context_on_that_line", "grazing" in in_line and "×3" in in_line, str(in_line))
	var one_line := line != null
	if line != null:
		var ys := {}
		for h in line.get_children():
			ys[int(h.position.y)] = true
		one_line = ys.size() == 1
	check("and_it_is_one_line", one_line)
	var hay = null
	for h in chips:
		if String(h.get_meta("chip")) == want:
			hay = h
	check("with_the_feed_s_picture", hay != null and hay.get_child_count() >= 2 and hay.get_child(0) is TextureRect, str(hay))
	await _shot("feed_line")
	# put by in full: the figure turns green
	Inventory.add(store.storage, "hay", 30)
	w.ledger_change("hay", 30)
	m._open_pack()
	await _frames(6)
	var full := "%d of %d" % [50, int(goats.want)]
	var green := false
	for h in _chips():
		if String(h.get_meta("chip")) == full and String(h.get_meta("tone")) == "good":
			green = true
	check("enough_in_reads_green (%s)" % full, green, str(_chips().map(func(h): return [h.get_meta("chip"), h.get_meta("tone")])))
	m.sheet.close()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
