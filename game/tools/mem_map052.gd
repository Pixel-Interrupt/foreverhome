extends SceneTree
## 0.52 investigation (branch mapsize052): what the map's two whole-map engine structures cost
## as the map grows, alone: the route grid (AStarGrid2D, one a map, more while ground is
## worked: Pathing.MAX_GRIDS) and the terrain layer (a TileMapLayer cell a tile), built at
## W x H, timed, with the process's resident memory before and after. Tools only.
##   godot --headless --path game --script res://tools/mem_map052.gd -- [--sizes 384x320,768x640,1536x640]
## One size a run gives clean memory figures (freed memory is not always given back). Under
## xvfb-run with --rendering-driver opengl3 (not --headless) the layer is drawn for 30 frames
## first, so its render quadrants count too.

const Args := preload("res://tools/args.gd")


var _frames := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var args := Args.parse()
	for sz in String(args.get("sizes", "384x320,768x320,768x640,1536x640,1536x1280")).split(","):
		var wh := sz.split("x")
		var w := int(wh[0])
		var h := int(wh[1])
		var r0 := _rss()
		var t := Time.get_ticks_usec()
		var g := AStarGrid2D.new()
		g.region = Rect2i(0, 0, w, h)
		g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.update()
		for y in h:   # a row in runs, as Pathing does: here a solid run every 7 tiles
			for x0 in range(0, w, 7):
				g.fill_solid_region(Rect2i(x0, y, 1, 1), true)
		var t_grid := (Time.get_ticks_usec() - t) / 1000.0
		var r1 := _rss()
		t = Time.get_ticks_usec()
		var path := g.get_id_path(Vector2i(1, 1), Vector2i(w - 2, h - 2))
		var t_path := (Time.get_ticks_usec() - t) / 1000.0
		g.fill_solid_region(Rect2i(w - 3, h - 3, 3, 3), true)   # the goal walled in: a failed search sees all it can reach
		t = Time.get_ticks_usec()
		var none := g.get_id_path(Vector2i(1, 1), Vector2i(w - 2, h - 2))
		var t_fail := (Time.get_ticks_usec() - t) / 1000.0
		var layer := TileMapLayer.new()
		var ts := TileSet.new()
		ts.tile_size = Vector2i(16, 16)
		var src := TileSetAtlasSource.new()
		var img := Image.create(16 * 8, 16, false, Image.FORMAT_RGBA8)
		src.texture = ImageTexture.create_from_image(img)
		src.texture_region_size = Vector2i(16, 16)
		for i in 8:
			src.create_tile(Vector2i(i, 0))
		ts.add_source(src, 0)
		layer.tile_set = ts
		get_root().add_child(layer)
		t = Time.get_ticks_usec()
		for y in h:
			for x in w:
				layer.set_cell(Vector2i(x, y), 0, Vector2i((x * 7 + y) % 8, 0))
		var t_paint := (Time.get_ticks_usec() - t) / 1000.0
		_frames = 0
		while _frames < 30 and DisplayServer.get_name() != "headless":
			await process_frame
			_frames += 1
		var r2 := _rss()
		print("SIZE %dx%d (%d tiles): grid %.0f ms, +%.1f MB; a path corner to corner %.0f ms (%d steps), a failed one %.0f ms (%d); layer painted %.0f ms, +%.1f MB" % [
				w, h, w * h, t_grid, (r1 - r0) / 1024.0, t_path, path.size(), t_fail, none.size(), t_paint, (r2 - r1) / 1024.0])
		layer.queue_free()
		g = null
		await process_frame
	quit(0)


func _rss() -> int:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	while f != null and not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("VmRSS:"):
			return int(line.split(":")[1].strip_edges().split(" ")[0])
	return 0
