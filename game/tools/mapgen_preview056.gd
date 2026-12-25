extends SceneTree
## 0.56: a made map, to look at. Makes the map for a seed (systems/mapgen.gd), prints how long
## each part took, what the land is made of, the places and their kinds, and writes a picture a
## pixel a tile (structures and people marked).
##   godot --headless --path game --script res://tools/mapgen_preview056.gd -- --seed 5 --png /abs/out.png
##   ... -- --grown --png /abs/out.png     the hand-made map grown (data/maps/grown_region, 0.56)
## Tools only.

const Defs := preload("res://sim/defs/defs.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Args := preload("res://tools/args.gd")

const COLOURS := {".": Color("#8fb05a"), ",": Color("#b6c768"), "T": Color("#2f5a2a"), "b": Color("#7a3a5a"), "r": Color("#6f8f6a"),
		"~": Color("#3a6fb0"), "=": Color("#7fa6d0"), "#": Color("#c8a46a"), "^": Color("#6a6a6a"), "%": Color("#a0582a"),
		"_": Color("#d8c890"), "x": Color("#8a8070")}


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var src: Dictionary
	var t := Time.get_ticks_usec()
	if args.has("grown"):
		src = defs.maps["grown_region"]
	else:
		Mapgen._made = {}
		Mapgen.verbose = true
		src = Mapgen.make(defs, int(args.get("seed", "5")))
		print("MADE in %.0f ms: %s" % [(Time.get_ticks_usec() - t) / 1000.0, src.get("timing", {})])
	var meta: Dictionary = src.meta
	var rows: PackedStringArray = src.rows
	var counts := {}
	for row in rows:
		for ch in row:
			counts[ch] = int(counts.get(ch, 0)) + 1
	var n := float(rows.size() * rows[0].length())
	var words := PackedStringArray()
	var keys: Array = counts.keys()
	keys.sort()
	for k in keys:
		words.append("%s %.1f%%" % [k, counts[k] * 100.0 / n])
	print("LAND %d x %d: %s" % [rows[0].length(), rows.size(), ", ".join(words)])
	var homes := {}
	for b in meta.get("bonds", []):
		if String(b.type) == "home":
			homes[String(b.b)] = int(homes.get(String(b.b), 0)) + 1
	for p in meta.places:
		print("PLACE %s \"%s\" %s: %d people" % [p.id, p.label, p.area, int(homes.get(String(p.id), 0))])
	print("STRUCTURES %d, PEOPLE %d, GATES %s, SPAWN %s" % [meta.structures.size(), meta.get("people", []).size(), meta.get("gates", []), meta.spawn])
	if args.has("png"):
		var img := Image.create_empty(rows[0].length(), rows.size(), false, Image.FORMAT_RGB8)
		for y in rows.size():
			var row := rows[y]
			for x in row.length():
				img.set_pixel(x, y, COLOURS.get(row[x], Color.MAGENTA))
		for s in meta.structures:
			var fp: Array = defs.get_def("structures", String(s.type)).footprint
			var col := Color.BLACK if defs.get_def("structures", String(s.type)).has("finds") else Color("#5a3010")
			for dy in int(fp[1]):
				for dx in int(fp[0]):
					img.set_pixel(int(s.pos[0]) + dx, int(s.pos[1]) + dy, col)
		for p in meta.get("people", []):
			img.set_pixel(int(p.pos[0]), int(p.pos[1]), Color.RED)
		if args.has("crop"):   # x,y,w,h
			var c := String(args.crop).split(",")
			img = img.get_region(Rect2i(int(c[0]), int(c[1]), int(c[2]), int(c[3])))
		var scale := int(args.get("scale", "1"))
		if scale > 1:
			img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
		img.save_png(String(args.png))
		print("PNG %s" % args.png)
	quit(0)
