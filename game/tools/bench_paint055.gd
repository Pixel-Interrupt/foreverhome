extends SceneTree
## 0.55 (E): the terrain layer's parts, timed: the plan (every tile's look in the atlas, and the
## atlas), painting a chunk of CHUNK x CHUNK cells, and the whole map, with the process's memory.
##   godot --headless --path game --script res://tools/bench_paint055.gd [-- --chunk 32]

const Defs := preload("res://sim/defs/defs.gd")
const Map := preload("res://sim/state/map.gd")
const TileArt := preload("res://view/tile_art.gd")
const Args := preload("res://tools/args.gd")


func _initialize() -> void:
	var defs := Defs.new()
	defs.load_dir("res://data")
	var m := Map.new()
	m.setup(defs, "slice_region")
	var c := int(Args.parse().get("chunk", "32"))
	print("MAP %d x %d; %s" % [m.width, m.height, _mem()])
	var t := Time.get_ticks_usec()
	var pl := TileArt.plan(defs, m)
	print("PLAN %.0f ms (%d banked tiles); %s" % [_ms(t), pl.tile_set.get_meta("extra").size(), _mem()])
	t = Time.get_ticks_usec()
	TileArt._atlas(defs, pl.tile_set.get_meta("extra"))
	print("  of it the atlas %.0f ms" % _ms(t))
	var layer := TileMapLayer.new()
	layer.tile_set = pl.tile_set
	root.add_child(layer)
	t = Time.get_ticks_usec()
	var coords: PackedInt32Array = pl.coords
	var n := 0
	for cy in 4:
		for cx in 4:
			var lay := TileMapLayer.new()
			lay.tile_set = pl.tile_set
			for y in range(cy * c, cy * c + c):
				for x in range(cx * c, cx * c + c):
					var k: int = coords[y * m.width + x]
					lay.set_cell(Vector2i(x, y), 0, Vector2i(k & 0xffff, k >> 16))
			root.add_child(lay)
			n += 1
	print("CHUNKS %d of %dx%d painted: %.2f ms each; %s" % [n, c, c, _ms(t) / n, _mem()])
	t = Time.get_ticks_usec()
	TileArt.paint_rows(layer, pl, m, 0, m.height)
	print("WHOLE map painted %.0f ms; %s" % [_ms(t), _mem()])
	quit(0)


func _ms(t: int) -> float:
	return (Time.get_ticks_usec() - t) / 1000.0


func _mem() -> String:
	var st := FileAccess.open("/proc/self/status", FileAccess.READ)
	while st != null and not st.eof_reached():
		var line := st.get_line()
		if line.begins_with("VmRSS:"):
			return "rss " + line.substr(6).strip_edges()
	return ""
