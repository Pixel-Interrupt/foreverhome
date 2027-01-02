## 1.0 (perf_final: at Hearthfold the paths layer was ~450 of the frame's ~670 draw calls, a texture
## a tile) on the real screen: the paths near the player are drawn from one atlas texture, every tile
## copied into it exactly (the same pixels as the tile's own picture), with a pixel of its own edge
## round it; a new season begins the atlas again.
extends SceneTree

const TileArt := preload("res://view/tile_art.gd")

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


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(30)
	var w = m.world
	var mv = m.map_view
	var pc = w.pc_entity()
	var kinds := ["earth_path", "stone_path", "worn_path"]
	var laid := 0
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var p: Vector2i = pc.pos + Vector2i(dx, dy)
			if (dx == 0 or dy == 0 or absi(dx) == absi(dy)) and w.map.in_bounds(p) and w.map.walkable(p):
				w.paths[p.y * w.map.width + p.x] = kinds[(absi(dx) + absi(dy)) % 3]
				laid += 1
	w.paths_rev += 1
	mv._refresh_paths()
	mv._paths.queue_redraw()
	await _frames(6)
	check("paths laid round the player (%d)" % laid, laid >= 20, "")
	check("the layer's tiles are in the atlas", mv._atlas_n >= 3 and mv._atlas_tex != null, str(mv._atlas_n))
	var bad := 0
	var pads := 0
	var T: int = mv.T
	for tex in mv._atlas_at:
		var o: Vector2i = mv._atlas_at[tex]
		var img: Image = TileArt.source_image(tex)
		for y in T:
			for x in T:
				if mv._atlas_img.get_pixel(o.x + x, o.y + y) != img.get_pixel(x, y):
					bad += 1
		for i in T:
			if mv._atlas_img.get_pixel(o.x + i, o.y - 1) != img.get_pixel(i, 0) or mv._atlas_img.get_pixel(o.x - 1, o.y + i) != img.get_pixel(0, i) \
					or mv._atlas_img.get_pixel(o.x + i, o.y + T) != img.get_pixel(i, T - 1) or mv._atlas_img.get_pixel(o.x + T, o.y + i) != img.get_pixel(T - 1, i):
				pads += 1
	check("every tile in the atlas is its own picture, pixel for pixel", bad == 0, "%d pixels differ" % bad)
	check("...with a pixel of its own edge round it", pads == 0, "%d edge pixels differ" % pads)
	var on_gpu: Image = mv._atlas_tex.get_image()
	var o0: Vector2i = mv._atlas_at.values()[0]
	check("the atlas on the screen is the one drawn into", on_gpu.get_pixel(o0.x + 3, o0.y + 3) == mv._atlas_img.get_pixel(o0.x + 3, o0.y + 3), "")
	check("plain tiles not made for the atlas are drawn as before", TileArt.source_image(ImageTexture.new()) == null, "")
	# 1.7.2 (paths_in_patches): one tile changed, or a walk of eight tiles, draws a few patches again and not the
	# whole layer, and ends with every patch in reach as it would be drawn afresh
	await _frames(200)   # (the round begun above, a patch a frame)
	var drawn := []
	for k in mv._patches:
		mv._patches[k][0].draw.connect(func(): drawn.append(k))
	var one: Vector2i = pc.pos + Vector2i(2, 0)
	w.paths[one.y * w.map.width + one.x] = "worn_path" if w.paths.get(one.y * w.map.width + one.x) != "worn_path" else "stone_path"
	w.paths_rev += 1
	await _frames(200)
	check("a path laid draws again only the patches it shows in", drawn.size() >= 1 and drawn.size() <= 4 and one / mv.PATCH in drawn, str(drawn))
	drawn.clear()
	pc.pos += Vector2i(8, 0)
	await _frames(300)
	check("eight tiles on, none of those already drawn is drawn again", drawn.is_empty(), "%d of %d" % [drawn.size(), mv._patches.size()])
	var stale := []
	for k in mv._patches:
		if mv._patches[k][1] != mv._patch_key(Rect2i(k * mv.PATCH, Vector2i(mv.PATCH, mv.PATCH)).intersection(Rect2i(0, 0, w.map.width, w.map.height))):
			stale.append(k)
	check("every patch shows the land as it is", stale.is_empty() and mv._patches.size() >= 60, "%s of %d" % [stale, mv._patches.size()])
	pc.pos -= Vector2i(8, 0)
	await _frames(20)
	var season_was: String = mv._atlas_season
	mv._atlas_season = "not a season"
	mv._paths.queue_redraw()
	await _frames(4)
	check("a new season begins the atlas again", mv._atlas_season == season_was and mv._atlas_n >= 3, "%s %d" % [mv._atlas_season, mv._atlas_n])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
