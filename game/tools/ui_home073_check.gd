extends SceneTree
## 0.73, two playtest notes on the real screen:
##  - "indicate which house is mine... a little banner outside the door": the banner stands at the
##    door of the dwelling the player sleeps in (map_view `_home_door`), and moves with the bed;
##  - "Breaking up the ford doesn't change the icons to water, it should": a ford tile worked out
##    to the stream (Work.work_out, as breaking it does) is painted as open water at once, banks and
##    all, the same as a whole fresh paint of the map would draw it.
##   godot --path game --fixed-fps 60 --script res://tools/ui_home073_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Work := preload("res://sim/systems/work.gd")
const TileArt := preload("res://view/tile_art.gd")
const MapView := preload("res://view/map_view.gd")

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
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var mv = m.map_view
	var pc = w.pc_entity()
	# --- the banner (a new world's player has no bed yet: given the first free one under a roof)
	if pc.bed == null:
		for s in w.structures:
			var sd: Dictionary = m.defs.get_def("structures", s.type)
			if int(sd.get("capacity", 0)) > 0:
				pc.bed = Vector2i(s.pos[0], s.pos[1])
				pc.pos = Vector2i(s.pos[0], s.pos[1] + int(sd.footprint[1]) + 1)
				break
	await _frames(20)
	mv.refresh_flags()
	await _frames(3)
	var door = mv._home_door()
	check("a_bed_under_a_roof_has_a_banner", pc.bed != null and door != null, "bed %s door %s" % [pc.bed, door])
	if door != null:
		var s = w.dwelling_at(pc.bed)
		var d: Dictionary = m.defs.get_def("structures", s.type)
		var foot := Vector2((s.pos[0] + d.footprint[0] * 0.5) * MapView.T, (s.pos[1] + d.footprint[1]) * MapView.T)
		check("the_banner_is_at_its_door", (door as Vector2).distance_to(foot) < MapView.T, "%s vs %s" % [door, foot])
	await _shot("home_banner")
	var had = pc.bed
	pc.bed = null
	check("no_bed_no_banner", mv._home_door() == null)
	pc.bed = had
	# --- the ford
	var ford := Vector2i(-1, -1)
	var best := 1 << 30
	var at: Vector2i = pc.pos
	for y in w.map.height:
		for x in w.map.width:
			var p := Vector2i(x, y)
			if w.map.has_tag(p, "ford"):
				var dd: int = absi(x - at.x) + absi(y - at.y)
				if dd < best:
					best = dd
					ford = p
	check("there_is_a_ford", ford.x >= 0)
	if ford.x < 0:
		_end()
		return
	pc.pos = ford + Vector2i(0, 3) if w.map.walkable(ford + Vector2i(0, 3)) else ford
	m._refresh_hud()
	await _frames(20)
	mv.paint_more()
	await _frames(5)
	await _shot("ford_before")
	Work.work_out(w, m.defs, ford, "stream")
	mv.repaint_tile(ford)
	await _frames(5)
	await _shot("ford_after")
	var fresh := TileArt.plan_coords(m.defs, w.map)
	var n_ids: int = m.defs.ids("terrain").size()
	var lay = mv._chunks.get(Vector2i(ford.x / MapView.CHUNK, ford.y / MapView.CHUNK))
	check("the_fords_chunk_is_painted", lay != null)
	if lay != null:
		var extra: Array = mv._tile_set.get_meta("extra", [])
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var q: Vector2i = ford + Vector2i(dx, dy)
				# (each tile from its own chunk: a ford on a chunk's edge has neighbours in the next chunk's
				# layer, which this check read from the ford's and found empty: 0.93's starts found such a ford)
				var ql = mv._chunks.get(Vector2i(q.x / MapView.CHUNK, q.y / MapView.CHUNK))
				var ac: Vector2i = ql.get_cell_atlas_coords(q) if ql != null else Vector2i(-1, -1)
				var shown := _look(ac.x | (ac.y << 16), extra, n_ids)
				var want := _look(fresh.coords[q.y * w.map.width + q.x], fresh.extra, n_ids)
				check("tile_%d_%d_drawn_as_the_map_now_is" % [q.x, q.y], shown == want, "shown %s want %s" % [shown, want])
	_end()


func _look(c: int, extra: Array, n_ids: int) -> Array:
	var row := c >> 16
	if row < n_ids:
		return [row, c & 0xffff, 0]
	var e: Array = extra[(row - n_ids) * TileArt.VARIANTS + (c & 0xffff)]
	return [int(e[0]), int(e[1]), int(e[2])]


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
