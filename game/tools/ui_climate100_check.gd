extends SceneTree
## 1.0 (ask climate_rows) on the new-world screen's "Where in the world" (no game under it: the screen
## alone, as main opens it):
##  - five_rows_shown: the world picked from is five rows deep and the note says so, and says what the
##    rows are and that the leaf marks the recommended start;
##  - rows_drawn_by_band: the cold rows drawn in winter, the temperate in summer, the middle row in a
##    parched summer of its own (a different picture from the summer one);
##  - temperate_rows_marked: every land of the two temperate rows carries the leaf, no other land does;
##    under a display, the leaf is there on the screen in leaf green;
##  - the_line_says_the_climate: the picked land's line ends "temperate, recommended for a first
##    world", "hot and dry, where droughts are common" on the middle row, "cold, a hard first land" at
##    the ends; the default land is a temperate one.
## Each scenario prints PASS or FAIL with its label, then "ALL PASS" or "FAILED n".
##   xvfb-run -a godot --path game --resolution 411x888 --fixed-fps 60 --script res://tools/ui_climate100_check.gd [-- --shots DIR]
##   (tests/test_ui_climate100.py: under xvfb-run where installed, else headless)

const Defs := preload("res://sim/defs/defs.gd")
const NewWorld := preload("res://view/new_world_screen.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Climate := preload("res://sim/systems/climate.gd")
const OldMap := preload("res://view/old_map.gd")
const WorldGrid := preload("res://view/world_grid.gd")
const Palette := preload("res://view/palette.gd")

var defs
var nw
var failed := 0
var n := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)


func _process(_delta: float) -> bool:
	n += 1
	if n > 400000:
		print("FAIL timed out")
		quit(1)
	if started or n < 3:
		return false
	started = true
	_run()
	return false


func check(name: String, why: String) -> void:
	print(("PASS " if why == "" else "FAIL ") + name + ("" if why == "" else ": " + why))
	if why != "":
		failed += 1


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run() -> void:
	nw = NewWorld.new()
	root.add_child(nw)
	nw.build(Vector2.ZERO, defs)
	await _frames(4)
	check("five_rows_shown", _five_rows())
	check("rows_drawn_by_band", await _rows_drawn())
	check("temperate_rows_marked", await _marked())
	check("the_line_says_the_climate", _line())
	await _shot("climate100_where")
	# (the land the screen began making for its seed is let finish before quitting: a worker thread)
	var t0 := Time.get_ticks_msec()
	while nw.busy() and Time.get_ticks_msec() - t0 < 600000:
		await process_frame
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _words() -> String:
	var out := []
	for c in nw.find_children("*", "Label", true, false):
		out.append(String(c.text))
	return "\n".join(out)


func _five_rows() -> String:
	var a: Dictionary = nw.world_atlas()
	if int(a.get("rows", 0)) != 5 or a.maps.size() != Atlas.COLS * 5:
		return "the world picked from: %s rows, %d lands" % [a.get("rows"), a.maps.size()]
	var w := _words()
	if not w.contains("%d deep" % 5) or not w.contains("marked with a leaf") or not w.contains("middle hot and dry"):
		return "the note: %s" % w.substr(0, 400)
	return ""


func _rows_drawn() -> String:
	var g: WorldGrid = nw.world_pick
	g.queue_redraw()
	await _frames(3)
	var by: Dictionary = g.seasons_drawn
	if by.size() != Atlas.COLS * 5:
		return "drew %d lands" % by.size()
	for k in by:
		var at := Atlas.cell_of(String(k))
		var want: String = ["winter", "summer", "dry", "summer", "winter"][at.y]
		if String(by[k]) != want:
			return "%s drawn in %s, not %s" % [k, by[k], want]
	# the parched summer is a picture of its own, not summer's
	var a: Dictionary = nw.world_atlas()
	var k := Atlas.key(5, 2)
	OldMap.land_picture(defs, a, k, "dry")
	OldMap.land_picture(defs, a, k, "summer")
	var dry: Image = OldMap._images.get(OldMap._key(a, k, "dry"))
	var summer: Image = OldMap._images.get(OldMap._key(a, k, "summer"))
	if dry == null or summer == null or dry.get_data() == summer.get_data():
		return "the middle row's picture is summer's"
	return ""


func _marked() -> String:
	var g: WorldGrid = nw.world_pick
	if not g.mark_start:
		return "the picker doesn't mark the recommended start"
	g.queue_redraw()
	await _frames(3)
	var want := []
	for k in nw.world_atlas().maps:
		var r := Atlas.cell_of(String(k)).y
		if r == 1 or r == 3:
			want.append(String(k))
	var got: Array = g.marks_drawn.duplicate()
	want.sort()
	got.sort()
	if got != want:
		return "marked %s" % [got]
	# in the game the grid marks nothing (the minimap's world)
	var plain := WorldGrid.new()
	plain.defs = defs
	plain.custom_minimum_size = Vector2(300, 0)
	root.add_child(plain)
	plain.show_atlas(nw.world_atlas(), String(nw.choice.cell))
	plain.queue_redraw()
	await _frames(3)
	var none: int = plain.marks_drawn.size()
	plain.queue_free()
	if none != 0:
		return "the game's world grid marked %d lands" % none
	# on the screen, where there is one: the leaf in a temperate land's corner, not in a cold one's
	if DisplayServer.get_name() == "headless":
		print("  (headless: the leaf's pixels not read)")
		return ""
	await _frames(2)
	var img: Image = root.get_texture().get_image()
	var chosen := Atlas.cell_of(String(nw.choice.cell))
	var col := (chosen.x + 3) % Atlas.COLS
	var leafy := _leaf_px(img, g, col, 1)
	var cold := _leaf_px(img, g, col, 0)
	if leafy.x < 0:
		return "the grid is off the screen"
	if leafy.x < 8 or leafy.y < 3 or cold.x >= 3:
		return "the leaf on screen: temperate %d parchment and %d leaf pixels, cold %d parchment" % [leafy.x, leafy.y, cold.x]
	return ""


## Where a land's leaf sits on the screen: [its roundel's parchment pixels, its leaf-green pixels]
## within the roundel; [-1, -1] off the screen.
func _leaf_px(img: Image, g: WorldGrid, c: int, row: int) -> Vector2i:
	var cols := Atlas.COLS
	var ox: float = (g.size.x - g.cell_px * cols) / 2.0
	var s := g.leaf_size()
	var r := Rect2(ox + c * g.cell_px + 1.0, row * g.cell_px + 1.0, g.cell_px - 2.0, g.cell_px - 2.0)
	var xf := g.get_global_transform_with_canvas()
	var centre := xf * g.leaf_centre(r)
	var rad := ceili(s * 1.2 * xf.get_scale().x)
	var at := Vector2i(roundi(centre.x), roundi(centre.y))
	if at.x - rad < 0 or at.y - rad < 0 or at.x + rad >= img.get_width() or at.y + rad >= img.get_height():
		return Vector2i(-1, -1)
	var paper := 0
	var leaf := 0
	for y in range(-rad, rad + 1):
		for x in range(-rad, rad + 1):
			if x * x + y * y > rad * rad:
				continue
			var px := img.get_pixel(at.x + x, at.y + y)
			if _far(px, OldMap.PAPER) < 0.07:
				paper += 1
			elif _far(px, Palette.GOOD) < 0.1:
				leaf += 1
	return Vector2i(paper, leaf)


func _far(a: Color, b: Color) -> float:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))


func _line() -> String:
	var at := Atlas.cell_of(String(nw.choice.cell))
	if Climate.band_of(at.y, 5) != Climate.TEMPERATE:
		return "the default land %s is %s" % [nw.choice.cell, Climate.band_of(at.y, 5)]
	var keep := String(nw.choice.cell)
	var lines := {}
	for r in 5:
		nw.choice.cell = Atlas.key(at.x, r)
		nw._show_world_pick()
		lines[r] = String(nw._land_words.text)
	nw.choice.cell = keep
	nw._show_world_pick()
	if not String(lines[1]).ends_with("in the north; temperate, recommended for a first world.") or not String(lines[3]).contains("in the south; temperate, recommended"):
		return "temperate: %s | %s" % [lines[1], lines[3]]
	if not String(lines[2]).ends_with("in the middle of the world; hot and dry, where droughts are common."):
		return "the middle: %s" % lines[2]
	if not String(lines[0]).contains("far north, at the world's end; cold, a hard first land") or not String(lines[4]).contains("far south, at the world's end; cold"):
		return "the ends: %s | %s" % [lines[0], lines[4]]
	for r in lines:
		if String(lines[r]).contains("1.0") or String(lines[r]).contains("climate_rows"):
			return "code words in the line: %s" % lines[r]
	return ""
