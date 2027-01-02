extends SceneTree
## 1.7 (assets_in_that_look; the designer, of the smelter's glow and the cobbled paths: "Feel free to continue
## that theme with other asset updates"): light that shows what a thing is doing, and ground that differs a
## little from tile to tile, on the real screen (411 x 888). Scenario names (`ui_look170::<name>`):
##  - a_forge_at_work_blazes, a_cooking_fire_in_use_stands_tall, a_hearth_in_use_lights_its_windows: each by day and
##    by night, kept in and worked at; out, or with somebody by it at some other work or shut out of the house, not;
##  - a_shrine_is_lit_while_somebody_prays: its god's light and a candle for each of them, called there or praying
##    alone at their own god's; none before they come, after, or at another god's;
##  - the_earth_differs_tile_to_tile, no_two_fields_side_by_side_alike, a_bridge_is_not_one_section_over_and_over:
##    neighbours differ on the screen, and the same tile made again is the same to the pixel;
##  - pictures: a yard laid out on grass, quiet and then busy, by day and by night, and the home village (--shots);
##  - what_it_costs: the effects' own time and the draw calls a frame in a full village laid out on grass, by day
##    and by night, near and far (printed, and kept as cost.txt with --shots; no bar to pass).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_look170_check.gd -- --world-dir /abs/dir --no-new-world [--only a,b] [--shots DIR]

const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Prof := preload("res://sim/core/prof.gd")
const Work := preload("res://sim/systems/work.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Gods := preload("res://sim/systems/gods.gd")
const TileArt := preload("res://view/tile_art.gd")

const SCENARIOS := ["a_forge_at_work_blazes", "a_cooking_fire_in_use_stands_tall", "a_hearth_in_use_lights_its_windows",
		"a_shrine_is_lit_while_somebody_prays", "the_earth_differs_tile_to_tile", "no_two_fields_side_by_side_alike",
		"a_bridge_is_not_one_section_over_and_over", "pictures", "what_it_costs"]
const W := 13
const H := 20
const T := 16

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var only: Array = []
var sc := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--only")
	if i >= 0 and i + 1 < args.size():
		only = Array(String(args[i + 1]).split(","))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + "%s: %s" % [sc, name] + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 90000:
		print("FAIL timed out")
		quit(1)
		return true
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(30)
	m.sheet.close()
	m._stop_time()
	var w = m.world
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	for k in pc.needs:
		pc.needs[k] = 90.0
	var cal: Dictionary = m.defs.config.calendar
	var day: int = (w.time / Clock.DAY) * Clock.DAY
	while Clock.season(day, cal) != "summer":
		day += Clock.DAY
	w.time = day + 12 * Clock.HOUR
	m._announce_events()
	for name in SCENARIOS:
		if not only.is_empty() and not name in only:
			continue
		sc = name
		await call(name)
		m.sheet.close()
		await _frames(4)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The screen as it is now, cards away, kept as `name` with --shots.
func _look(name := "") -> Image:
	m.map_view.refresh()
	await _frames(30)
	for b in m.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text in ["Carry on", "Close"]:
			b.pressed.emit()
	m.sheet.close()
	await _frames(12)
	var img: Image = root.get_texture().get_image()
	if shots != "" and name != "":
		img.save_png(shots.path_join(name + ".png"))
	return img


func _hour(h: int) -> void:
	m.world.time = m.world.time - m.world.time % Clock.DAY + h * Clock.HOUR


# --- a yard to look at -----------------------------------------------------------------------------

var _yard := {}   # what `_lay_yard` put down: its corner `o`, the structures by name, and the people `who`

## A stretch near the player laid to grass, with nothing standing in it: its corner.
func _clear_ground(size := Vector2i(W, H)) -> Vector2i:
	var w = m.world
	var pc = w.pc_entity()
	for r in range(0, 160, 2):
		for dy in range(-r, r + 1, 2):
			for dx in range(-r, r + 1, 2):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var o: Vector2i = pc.pos + Vector2i(dx, dy)
				var box := Rect2i(o - Vector2i(4, 4), size + Vector2i(8, 8))
				if not Rect2i(0, 0, w.map.width, w.map.height).encloses(box) or w.structures.any(func(s): return box.has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))):
					continue
				_ground(Rect2i(o, size), "grass")
				return o
	return pc.pos


func _ground(r: Rect2i, kind: String) -> void:
	var w = m.world
	var changes := []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			changes.append([Vector2i(x, y), kind])
			w.paths.erase(y * w.map.width + x)
	load("res://sim/systems/wilding.gd")._change(w, m.defs, changes)
	for c in changes:
		m.map_view.repaint_tile(c[0])


func _put(type: String, at: Vector2i, fuel := 0.0) -> Dictionary:
	return m.world.add_structure(m.defs, type, _yard.o + at, fuel)


func _lay_yard() -> void:
	if not _yard.is_empty():
		return
	var w = m.world
	var o := _clear_ground()
	_yard["o"] = o
	_ground(Rect2i(o + Vector2i(0, 17), Vector2i(W, 3)), "stream")
	_ground(Rect2i(o + Vector2i(7, 9), Vector2i(6, 3)), "village_ground")
	for x in W:
		Paths.set_kind(w, m.defs, o + Vector2i(x, 5), "earth_path")
		Paths.set_kind(w, m.defs, o + Vector2i(x, 6), "earth_path")
	for y in range(7, 17):
		Paths.set_kind(w, m.defs, o + Vector2i(6, y), "earth_path" if y < 12 else "worn_path")
	for y in range(17, 20):
		_put("timber_bridge", Vector2i(6, y))["axis"] = "y"
	for x in range(8, 13):
		_put("timber_bridge", Vector2i(x, 18))["axis"] = "x"
	_yard["hut"] = _put("hut", Vector2i(1, 1), 50.0)
	_yard["forge"] = _put("forge", Vector2i(5, 2), 50.0)
	_yard["fire"] = _put("campfire", Vector2i(8, 3), 50.0)
	_yard["shrine"] = _put("god_shrine", Vector2i(11, 3))
	_yard.shrine["god"] = "sower"
	var at := 0
	for crop in [{}, {"id": "barley", "progress": 1.0}, {"id": "barley", "progress": 12.0}, {"id": "barley", "progress": 20.0}]:
		var f := _put("field", Vector2i([0, 2, 0, 2][at], [8, 8, 10, 10][at]))
		if not crop.is_empty():
			f["crop"] = crop
		at += 1
	w.index_structures(m.defs)
	var who := []
	for e in w.living_people():
		if e.id != w.pc and e.pos != null and not e.ai.has("trader") and who.size() < 4:
			who.append(e)
	_yard["who"] = who
	w.pc_entity().pos = o + Vector2i(6, 7)
	w.pc_entity().action = null
	_quiet()


func _quiet() -> void:
	var k := 0
	for e in _yard.who:
		e.pos = _yard.o + Vector2i(9 + k % 4, 13)
		e.action = null
		e.ai["idle_until"] = m.world.time + 86400
		e.ai.erase("pray_call")
		e.ai.erase("let_in")
		k += 1


## The first process worked at a station called `tag` (and no other).
func _process_at(tag: String) -> String:
	for id in m.defs.ids("processes"):
		var r: Dictionary = m.defs.get_def("processes", id).get("requires", {})
		if String(r.get("station", "")) == tag and not r.has("also_station"):
			return id
	return ""


func _at_work(e, at: Vector2i, tag: String) -> void:
	_work_at(e, _yard.o + at, tag)


func _work_at(e, at: Vector2i, tag: String) -> void:
	e.pos = at
	for d: Vector2i in [Vector2i(0, -1), Vector2i(0, 1)]:   # (let in, if it is somebody else's hearth)
		var s = m.world.structure_at(at + d)
		if s != null and int(m.defs.get_def("structures", s.type).get("capacity", 0)) > 0:
			e.ai["let_in"] = {"place": Doors.household(m.world, m.defs, s), "until": m.world.time + 30 * Clock.DAY, "by": -1}
	e.action = {"type": "work", "process": _process_at(tag), "progress": 0, "repeat": false, "done": 0}


func _pray(e, at: Vector2i) -> void:
	_pray_at(e, _yard.o + at, _yard.shrine)


func _pray_at(e, at: Vector2i, s: Dictionary) -> void:
	e.pos = at
	e.action = null
	var until: int = m.world.time + Clock.DAY   # (the cost is measured at two hours of one day)
	e.ai["pray_call"] = {"p": Places.home_id(m.world, e), "x": int(s.pos[0]), "y": int(s.pos[1]), "w": 1, "h": 1, "until": until}


func _busy() -> void:
	_at_work(_yard.who[0], Vector2i(6, 4), "forge")
	_at_work(_yard.who[1], Vector2i(8, 4), "fire")
	_at_work(_yard.who[2], Vector2i(2, 4), "fire")
	_pray(_yard.who[3], Vector2i(11, 4))


# --- light that shows what a thing is doing ---------------------------------------------------------

## The mean light (r + g + b) of the screen round `at` (map pixels), `r` map pixels each way.
func _light(at: Vector2, r: float) -> float:
	var img := root.get_texture().get_image()
	var xf: Transform2D = m.map_view.get_global_transform_with_canvas()
	var c: Vector2 = xf * at
	var k: float = xf.get_scale().x
	var sum := 0.0
	var px := 0
	for y in range(int(c.y - r * k), int(c.y + r * k)):
		for x in range(int(c.x - r * k), int(c.x + r * k)):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				var p := img.get_pixel(x, y)
				sum += p.r + p.g + p.b
				px += 1
	return sum / maxf(1.0, px)


## A fire of the yard by day and by night: kept in, worked at by somebody at `at`, and out. `spot` is where on
## the yard (map pixels from its corner) the light is looked for.
func _fire_works(name: String, at: Vector2i, tag: String, spot: Vector2, by := 0.08) -> void:
	_lay_yard()
	var s: Dictionary = _yard[name]
	var id := int(s.id)
	var who = _yard.who[0]
	var fx = m.map_view._fx
	for hour in [12, 23]:
		var when := "by day" if hour == 12 else "by night"
		_hour(hour)
		_quiet()
		await _look()
		check("kept in %s, it isn't shown worked at" % when, fx.hearths_drawn.get(id, "") == "kept", str(fx.hearths_drawn))
		var kept := _light(Vector2(_yard.o) * T + spot, 4.0)
		_at_work(who, at, "field")
		await _look()
		check("nor with somebody by it at other work", fx.hearths_drawn.get(id, "") == "kept", str(fx.hearths_drawn))
		_at_work(who, at, tag)
		await _look()
		check("worked at %s, it is" % when, fx.hearths_drawn.get(id, "") == "worked", str(fx.hearths_drawn))
		check("and only that one", fx.hearths_drawn.values().count("worked") == 1, str(fx.hearths_drawn))
		var worked := _light(Vector2(_yard.o) * T + spot, 4.0)
		print("   %s %s: light %.2f kept in, %.2f worked at" % [name, when, kept, worked])
		check("and it is seen to be, %s" % when, worked > kept + by, "%.3f, kept in %.3f" % [worked, kept])
		s.fuel = 0.0
		await _look()
		check("out, it has no light", not fx.hearths_drawn.has(id), str(fx.hearths_drawn))
		s.fuel = 50.0
	_quiet()
	_hour(12)


func a_forge_at_work_blazes() -> void:
	await _fire_works("forge", Vector2i(6, 4), "forge", Vector2(5 * T + 11, 3 * T + 10))


func a_cooking_fire_in_use_stands_tall() -> void:
	await _fire_works("fire", Vector2i(8, 2), "fire", Vector2(8 * T + 8, 3 * T + 3))   # (from behind it, so they don't hide it)


func a_hearth_in_use_lights_its_windows() -> void:
	await _fire_works("hut", Vector2i(2, 4), "fire", Vector2(1 * T + 7, 3 * T + 8), 0.05)
	var who = _yard.who[0]
	_at_work(who, Vector2i(2, 4), "fire")
	who.ai.erase("let_in")
	var hut: Dictionary = _yard.hut
	if Doors.is_shut(m.world, m.defs, hut, who):   # (nobody works at a hearth behind a door shut to them: Work.check)
		await _look()
		check("shut out of the house, they don't light it", m.map_view._fx.hearths_drawn.get(int(hut.id), "") == "kept", str(m.map_view._fx.hearths_drawn))
	_quiet()


func a_shrine_is_lit_while_somebody_prays() -> void:
	_lay_yard()
	var w = m.world
	var fx = m.map_view._fx
	var id := int(_yard.shrine.id)
	var spot := Vector2(_yard.o) * T + Vector2(11 * T + 8, 3 * T + 8)
	for hour in [12, 23]:
		var when := "by day" if hour == 12 else "by night"
		_hour(hour)
		_quiet()
		await _look()
		check("nobody there %s, no light" % when, fx.prayers_drawn.is_empty(), str(fx.prayers_drawn))
		var dark := _light(spot, 8.0)
		_pray(_yard.who[0], Vector2i(0, 16))
		await _look()
		check("called, and not come yet: none", fx.prayers_drawn.is_empty(), str(fx.prayers_drawn))
		_pray(_yard.who[0], Vector2i(10, 4))
		await _look()
		check("one come to it %s: a candle" % when, fx.prayers_drawn == {id: 1}, str(fx.prayers_drawn))
		var lit := _light(spot, 8.0)
		print("   the shrine %s: light %.2f, %.2f prayed at" % [when, dark, lit])
		check("and it is seen to be lit", lit > dark + 0.08, "%.3f, %.3f" % [lit, dark])
		_pray(_yard.who[1], Vector2i(11, 4))
		_pray(_yard.who[2], Vector2i(12, 4))
		await _look("prayers_" + ("day" if hour == 12 else "night"))
		check("three at it: three", fx.prayers_drawn == {id: 3}, str(fx.prayers_drawn))
		_yard.who[1].action = {"type": "sleep", "since": w.time}
		await _look()
		check("one asleep there: two", fx.prayers_drawn == {id: 2}, str(fx.prayers_drawn))
	_quiet()
	_hour(12)
	# the player's own hour
	var pc = w.pc_entity()
	var was: Vector2i = pc.pos
	var god = pc.ai.get(Gods.KEY)
	pc.pos = _yard.o + Vector2i(11, 4)
	for g in ["anvil", "sower"]:
		pc.ai[Gods.KEY] = {"g": g, "f": 0}
		pc.action = {"type": "relax", "since": w.time, "until": w.time + 3600, "worship": 1}
		await _look()
		check("alone at a shrine of %s: %s" % ["another god" if g == "anvil" else "their own god", "no light" if g == "anvil" else "lit"],
				fx.prayers_drawn == ({} if g == "anvil" else {id: 1}), str(fx.prayers_drawn))
	pc.action = {"type": "relax", "since": w.time, "until": w.time + 3600}
	await _look()
	check("only resting there: no light", fx.prayers_drawn.is_empty(), str(fx.prayers_drawn))
	pc.action = null
	pc.pos = was
	if god == null:
		pc.ai.erase(Gods.KEY)
	else:
		pc.ai[Gods.KEY] = god


# --- ground that differs from tile to tile -----------------------------------------------------------

## A tile's pixels as the screen has them.
func _tile(img: Image, p: Vector2i) -> Array:
	var out := []
	for y in T:
		for x in T:
			var at: Vector2 = m.map_view.get_global_transform_with_canvas() * (Vector2(p * T) + Vector2(x + 0.5, y + 0.5))
			out.append(img.get_pixel(clampi(int(at.x), 0, img.get_width() - 1), clampi(int(at.y), 0, img.get_height() - 1)))
	return out


func _unlike(a: Array, b: Array) -> float:
	var sum := 0.0
	for i in a.size():
		sum += absf(a[i].r - b[i].r) + absf(a[i].g - b[i].g) + absf(a[i].b - b[i].b)
	return sum / a.size()


func the_earth_differs_tile_to_tile() -> void:
	_lay_yard()
	_quiet()
	for e in _yard.who:   # (off the ground looked at)
		e.pos = _yard.o + Vector2i(1, 14)
	var o: Vector2i = _yard.o
	var img := await _look("")
	var alike := 0
	var pairs := 0
	for y in [5, 10]:   # a laid path, and the village's ground (its open tiles)
		for x in range(8, 11):
			pairs += 1
			alike += int(_unlike(_tile(img, o + Vector2i(x, y)), _tile(img, o + Vector2i(x + 1, y))) < 0.004)
	check("a path and the village's ground differ from tile to tile", alike == 0, "%d of %d pairs alike" % [alike, pairs])
	var w = m.world
	var kinds := {}
	for y in FLAGS:
		for x in FLAGS:
			kinds[hash(_path_image("earth_path", o + Vector2i(x, y)).get_data())] = true
	check("open earth comes round only every %d tiles" % FLAGS, kinds.size() >= FLAGS * FLAGS - 2, str(kinds.size()))
	var first := []
	var spots := [["earth_path", o + Vector2i(3, 5), 0], ["earth_path", o + Vector2i(4, 5), 1], ["worn_path", o + Vector2i(6, 14), 10]]
	for q in spots:
		first.append(_path_image(q[0], q[1], q[2]).get_data())
	TileArt._cache.clear()
	TileArt._src.clear()
	m.map_view._atlas_at.clear()
	m.map_view._atlas_n = 0
	var same := true
	for i in spots.size():
		same = same and _path_image(spots[i][0], spots[i][1], spots[i][2]).get_data() == first[i]
	check("the same tile made again is the same to the pixel", same)
	m.map_view._paths.queue_redraw()
	var again := await _look("")
	var off := 0
	for x in range(0, 5):
		off += int(_unlike(_tile(img, o + Vector2i(x, 5)), _tile(again, o + Vector2i(x, 5))) > 0.01)
	check("...and on the screen", off == 0, "%d of 5 tiles changed" % off)
	# a road's open tile, drawn by the map's own tiles, and a laid path's are the same earth
	var plan: Dictionary = TileArt.plan_coords(m.defs, w.map)
	check("the village's ground takes its look from the same pattern",
			plan.extra.any(func(q): return int(q[1]) >= TileArt.VARIANTS and int(q[2]) == 0), "no pattern in the plan")


const FLAGS := TileArt.FLAGS

func _path_image(kind: String, p: Vector2i, mask := 0) -> Image:
	return TileArt.source_image(TileArt.path_tile(m.defs, kind, p, mask))


func no_two_fields_side_by_side_alike() -> void:
	var d: Dictionary = m.defs.get_def("structures", "field")
	for stage in ["", "sprouting", "growing", "ripe", "failed"]:
		var at := Vector2i(7, 11)
		var here := TileArt.field(d, stage, at).get_image().get_data()
		var ok := true
		for by: Vector2i in [Vector2i(2, 0), Vector2i(0, 2), Vector2i(2, 2), Vector2i(-2, 2)]:
			ok = ok and TileArt.field(d, stage, at + by).get_image().get_data() != here
		check("a field %s beside its like differs" % (stage if stage != "" else "bare"), ok)
		TileArt._cache.clear()
		check("...and is always itself", TileArt.field(d, stage, at).get_image().get_data() == here)


func a_bridge_is_not_one_section_over_and_over() -> void:
	for type in ["timber_bridge", "stone_bridge"]:
		var d: Dictionary = m.defs.get_def("structures", type)
		for axis in ["x", "y"]:
			var step := Vector2i(1, 0) if axis == "x" else Vector2i(0, 1)
			var last := TileArt.bridge(d, axis, false, false, Vector2i(5, 5)).get_image().get_data()
			var here := last
			var ok := true
			for i in range(1, 4):
				var next := TileArt.bridge(d, axis, false, false, Vector2i(5, 5) + step * i).get_image().get_data()
				ok = ok and next != last
				last = next
			check("%s running %s: each section differs from the last" % [type, axis], ok)
			TileArt._cache.clear()
			check("...and is always itself", TileArt.bridge(d, axis, false, false, Vector2i(5, 5)).get_image().get_data() == here)


# --- the pictures ------------------------------------------------------------------------------------

func pictures() -> void:
	var w = m.world
	var was: Vector2i = w.pc_entity().pos
	w.pc_entity().pos = Places.home_area(w, w.pc_entity()).get_center()
	for hour in [12, 23]:
		_hour(hour)
		await _look("village_" + ("day" if hour == 12 else "night"))
	w.pc_entity().pos = was
	for hour in [12, 23]:
		var tag := "day" if hour == 12 else "night"
		_hour(hour)
		_lay_yard()
		_quiet()
		await _look("yard_quiet_" + tag)
		_busy()
		await _look("yard_busy_" + tag)
		if hour == 23:
			w.pc_entity().pos = _yard.o + Vector2i(6, 12)
			await _look("yard_low_night")
		else:
			w.pc_entity().pos = _yard.o + Vector2i(6, 12)
			await _look("yard_low_day")
			w.time += 48 * Clock.DAY   # (the same in winter)
			while Clock.season(w.time, m.defs.config.calendar) != "winter":
				w.time += Clock.DAY
			await _look("yard_winter")
			while Clock.season(w.time, m.defs.config.calendar) != "summer":
				w.time += Clock.DAY
		w.pc_entity().pos = _yard.o + Vector2i(6, 7)
	_hour(12)
	w.pc_entity().pos = _yard.o + Vector2i(6, 7)


# --- the cost --------------------------------------------------------------------------------------

func what_it_costs() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var was: Vector2i = pc.pos
	_lay_village()
	var said := PackedStringArray()
	for z in 2:   # (the near zoom, then the far one, the whole village in sight)
		for hour in [12, 23]:
			_hour(hour)
			await _look("cost_%s_%d" % [["near", "far"][z], hour])
			await _frames(60)
			var calls := 0
			Prof.acc = {}
			Prof.calls = {}
			Prof.on = true
			var t0 := Time.get_ticks_usec()
			for i in 300:
				await process_frame
				calls += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			var wall := Time.get_ticks_usec() - t0
			Prof.on = false
			said.append("%s, %d:00: %.0f draw calls a frame, %.2f ms a frame whole; %s" % [["near", "far"][z], hour, calls / 300.0, wall / 300000.0,
					", ".join(["fx glow", "fx fires", "fx over", "fx draw"].map(func(part): return "%s %.0f us" % [part, float(Prof.acc.get(part, 0)) / 300.0]))])
		m.map_view.cycle_zoom()
		await _frames(30)
	# its buildings, and its ways, drawn afresh
	var took := 0
	for i in 20:
		var t0 := Time.get_ticks_usec()
		m.map_view.draw_built()
		took += Time.get_ticks_usec() - t0
		await process_frame
	said.append("its buildings drawn afresh: %.2f ms" % (took / 20000.0))
	Prof.acc = {}
	Prof.on = true
	for i in 20:
		m.map_view._paths.queue_redraw()
		await process_frame
	said.append("its ways drawn afresh: %.2f ms" % (float(Prof.acc.get("draw paths", 0)) / 20000.0))
	Prof.on = false
	# the same with nothing kept: the first sight of it
	TileArt._cache.clear()
	var t1 := Time.get_ticks_usec()
	m.map_view.draw_built()
	said.append("its buildings, every picture made anew: %.1f ms" % ((Time.get_ticks_usec() - t1) / 1000.0))
	TileArt._cache.clear()
	t1 = Time.get_ticks_usec()
	TileArt.plan(m.defs, w.map)
	said.append("the ground's own pictures, at the start: %.0f ms" % ((Time.get_ticks_usec() - t1) / 1000.0))
	for key in TileArt._cache.keys():
		if key is String and (key.begins_with("path ") or key.begins_with("flags ") or key.begins_with("joined ")):
			TileArt._cache.erase(key)
	m.map_view._atlas_at.clear()
	m.map_view._atlas_n = 0
	Prof.acc = {}
	Prof.on = true
	m.map_view._paths.queue_redraw()
	await _frames(2)
	said.append("its ways, every tile made anew: %.1f ms" % (float(Prof.acc.get("draw paths", 0)) / 1000.0))
	Prof.on = false
	print("   COST " + "\n   COST ".join(said))
	if shots != "":
		var f := FileAccess.open(shots.path_join("cost.txt"), FileAccess.WRITE)
		f.store_string("\n".join(said) + "\n")
	check("measured", said.size() == 9, str(said.size()))
	pc.pos = was
	_hour(12)


## A whole village on cleared ground, every fire lit, somebody at every forge and shrine and at every other hearth.
func _lay_village() -> void:
	var w = m.world
	const CELLS := [["hut", "hut", "forge", "stone_house", "field"], ["hut", "campfire", "hut", "god_shrine", "field"], ["stone_house", "hut", "hut", "forge", "hut"],
			["field", "hut", "god_shrine", "campfire", "hut"], ["field", "field", "hut", "hut", "stone_house"], ["hut", "campfire", "hut", "forge", "hut"]]
	var o := _clear_ground(Vector2i(26, 40))
	var at_it := []   # [tile, the station's tag, the shrine]
	for cy in CELLS.size():
		for x in 26:
			Paths.set_kind(w, m.defs, o + Vector2i(x, cy * 6 + 5), "earth_path" if cy % 2 == 0 else "stone_path")
		for cx in 5:
			var type: String = CELLS[cy][cx]
			var at := o + Vector2i(cx * 5 + 1, cy * 6 + 1)
			for y in 5:
				Paths.set_kind(w, m.defs, o + Vector2i(cx * 5, cy * 6 + y), "worn_path" if cx % 2 == 0 else "earth_path")
			var s: Dictionary = w.add_structure(m.defs, type, at, 50.0)
			if type == "field":
				s["crop"] = {"id": "barley", "progress": 20.0 if cx == 4 else 12.0}
				w.add_structure(m.defs, type, at + Vector2i(2, 0))
				w.add_structure(m.defs, type, at + Vector2i(0, 2))["crop"] = {"id": "barley", "progress": 1.0}
			elif type == "god_shrine":
				s["god"] = ["sower", "anvil"][cy % 2]
				at_it.append([at + Vector2i(0, 1), "", s])
			elif type == "forge" or type == "campfire" or (cx + cy) % 2 == 0:
				var fp: Array = m.defs.get_def("structures", type).footprint
				at_it.append([at + Vector2i(int(fp[0]) / 2, int(fp[1])), "forge" if type == "forge" else "fire", s])
	w.index_structures(m.defs)
	var i := 0
	for e in w.living_people():
		if e.id == w.pc or e.pos == null or e.ai.has("trader") or i >= at_it.size():
			continue
		e.ai["idle_until"] = w.time + 86400
		if String(at_it[i][1]) == "":
			_pray_at(e, at_it[i][0], at_it[i][2])
		else:
			_work_at(e, at_it[i][0], String(at_it[i][1]))
		i += 1
	print("   COST %d at their work or prayers, of %d places" % [i, at_it.size()])
	w.pc_entity().pos = o + Vector2i(12, 17)
