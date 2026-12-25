extends SceneTree
## 0.92 (old maps): the minimap and the world map as an old pixel-art map, on the real screen.
## The minimap on parchment; "World map" in a hand over the world; "<region> - this region" over
## the land; the lands been to drawn as little pictures of their ground, lands never been to blank;
## the pictures seasonal by how far their row is from the player's (spring where they are, winter at
## the cold ends). Pictures go to build/logs/ (or --shots DIR): a screenshot when a renderer is
## there (xvfb), and always a composed picture of the world map and the parchment.
##   godot --headless --path game --script res://tools/ui_map092_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Atlas := preload("res://sim/systems/atlas.gd")
const OldMap := preload("res://view/old_map.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	shots = String(args[i + 1]) if i >= 0 and i + 1 < args.size() else ProjectSettings.globalize_path("res://").path_join("../build/logs/map092")
	DirAccess.make_dir_recursive_absolute(shots)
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
	await _frames(3)
	if DisplayServer.get_name() == "headless":
		return   # (no renderer: the composed pictures stand in)
	var img = root.get_texture().get_image()
	if img != null and not img.is_empty() and img.get_width() > 1:
		img.save_png(shots.path_join(name + ".png"))
		print("shot ", shots.path_join(name + ".png"))


## The world map composed from its own pieces (works headless): parchment, a picture a land been to.
func _compose(w, grid) -> Image:
	var cols := int(w.atlas.get("cols", Atlas.COLS))
	var rows := int(w.atlas.get("rows", Atlas.ROWS))
	var c := 32
	var img := Image.create(cols * c + 16, rows * c + 16, false, Image.FORMAT_RGBA8)
	var paper := OldMap.parchment_image()
	paper.resize(img.get_width(), img.get_height(), Image.INTERPOLATE_NEAREST)
	img.blit_rect(paper, Rect2i(Vector2i.ZERO, paper.get_size()), Vector2i.ZERO)
	var here := Atlas.cell_of(String(w.cell))
	for k in w.atlas.maps:
		var at := Atlas.cell_of(String(k))
		var col := posmod(at.x - here.x + cols / 2, cols)
		if String(w.atlas.maps[k].get("state", "")) == "built":
			var pic: Image = OldMap.land_image(m.defs, w.atlas, String(k), OldMap.season_at(at.y, here.y))
			img.blit_rect(pic, Rect2i(Vector2i.ZERO, pic.get_size()), Vector2i(8 + col * c, 8 + at.y * c))
	return img


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	check("on_a_world_of_maps", Atlas.on(w), "cell '%s'" % w.cell)
	if not Atlas.on(w):
		_end()
		return
	var live := String(w.cell)
	var here := Atlas.cell_of(live)
	# another land been to, and the rest not: in the next row's... the coldest row's same column, and east
	var rows := int(w.atlas.get("rows", Atlas.ROWS))
	var far_row := 0 if here.y >= rows / 2 else rows - 1
	var cold := Atlas.key(here.x, far_row)
	var east := Atlas.neighbour(w.atlas, live, Vector2i(1, 0))
	for k in [cold, east]:
		if w.atlas.maps.has(k):
			w.atlas.maps[k]["state"] = "built"
	m.minimap.toggle()
	await _frames(12)
	var mm = m.minimap
	var grid = mm.world_grid
	check("parchment_frame", mm.get_theme_stylebox("panel") is StyleBoxTexture, str(mm.get_theme_stylebox("panel")))
	check("world_map_title", mm.world_title.is_visible_in_tree() and mm.world_title.text == "World map", mm.world_title.text)
	var tf = mm.world_title.get_theme_font("font")
	check("world_map_title_in_a_hand", tf == OldMap.script(), str(tf))   # (0.92.1: a real script face, not the slanted Jersey)
	var region := Atlas.map_name(w.atlas, live)
	check("region_title", mm._title.text == "%s - this region" % region, "'%s' for '%s'" % [mm._title.text, region])
	# 1.0 (minimap_title; the designer: "minimap still says 'Hazelmarch - this regio'"): the title reads
	# in full: its type fitted to the room beside the zoom, or wrapped onto a second line, never cut
	for nm in [region, "Hazelmarch", "Hazelmarch Underwold"]:
		mm._land = nm
		mm._name_title()
		await _frames(3)
		var tfont: Font = mm._title.get_theme_font("font")
		var tpx: int = mm._title.get_theme_font_size("font_size")
		var tw: float = tfont.get_string_size(mm._title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tpx).x
		var whole: bool = tw <= mm._title.size.x or mm._title.autowrap_mode != TextServer.AUTOWRAP_OFF
		check("1.0: minimap title reads in full: %s" % nm, whole and mm._title.text.ends_with("this region"), "%.0f px of text in %.0f px, size %d, wrap %d" % [tw, mm._title.size.x, tpx, mm._title.autowrap_mode])
	mm._land = region
	mm._name_title()
	grid.queue_redraw()
	await _frames(3)
	var drawn: Array = grid.pictures_drawn
	var built := []
	for k in w.atlas.maps:
		if String(w.atlas.maps[k].get("state", "")) == "built":
			built.append(String(k))
	check("lands_been_to_drawn", built.size() >= 2 and built.all(func(k): return drawn.has(k)), "built %s drawn %s" % [built, drawn])
	check("lands_never_been_to_blank", drawn.size() == built.size(), "drawn %d, been to %d" % [drawn.size(), built.size()])
	# seasons by the rows' distance from the player's
	check("seasons_by_row", OldMap.season_at(here.y, here.y) == "summer" and OldMap.season_at(far_row, here.y) == OldMap.SEASONS_OUT[mini(absi(far_row - here.y), OldMap.SEASONS_OUT.size() - 1)], "")   # (0.92.1: summer at the player's row)
	var spring: Image = OldMap.land_image(m.defs, w.atlas, live, "summer")
	var winter: Image = OldMap.land_image(m.defs, w.atlas, live, "winter")
	check("a_land_has_a_picture", spring.get_width() == 32 and not spring.is_invisible(), str(spring.get_size()))
	check("winter_is_drawn_otherwise", spring.get_data() != winter.get_data(), "")
	check("grounds_from_its_villages", OldMap.grounds(m.defs, w.atlas.maps[live]).size() >= 2, str(OldMap.grounds(m.defs, w.atlas.maps[live])))
	await _shot("minimap_old")
	_compose(w, grid).save_png(shots.path_join("world_map_composed.png"))
	var paper := OldMap.parchment_image()
	paper.resize(256, 256, Image.INTERPOLATE_NEAREST)
	paper.save_png(shots.path_join("parchment.png"))
	print("composed ", shots.path_join("world_map_composed.png"))
	m.minimap.toggle()
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "%d FAILED" % failed)
	quit(0 if failed == 0 else 1)
