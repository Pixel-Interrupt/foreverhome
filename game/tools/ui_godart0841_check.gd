extends SceneTree
## 0.84.1 on the real screen (the designer picked the 0.85 mockups: cards "definitely b", the
## constellations "lock that in"):
##  - every "Follow <god>" row on the Character sheet wears that god's card (view/god_art.gd), wider
##    than a row's usual icon;
##  - a shrine's sheet heads with the god's card;
##  - over a stick shrine, a shrine and a temple the god's constellation is drawn on the map, the
##    temple's bigger; stars 3 / 5 / all;
##  - the cards and stars differ god to god.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_godart0841_check.gd -- --world-dir DIR --no-new-world [--shots DIR]

const GodArt := preload("res://view/god_art.gd")
const Gods := preload("res://sim/systems/gods.gd")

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


func _run() -> void:
	await _frames(30)
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	_art(defs)
	# --- the Follow rows ---
	m._open_character()
	await _frames(8)
	var fold: Button = null
	for c in m.sheet._rows.find_children("*", "Button", true, false):
		if c.text.begins_with("Follow a god") or c.text.begins_with("Turn to another god"):
			fold = c
	check("the Character sheet has the gods' fold", fold != null)
	if fold != null:
		fold.pressed.emit()
		await _frames(8)
		var carded := {}
		for c in m.sheet._rows.find_children("*", "Button", true, false):
			if c.has_meta("god_card") and c.visible:
				carded[String(c.get_meta("god_card"))] = c
		var want := Gods.ids(defs).size() - (1 if Gods.of(pc) != "" else 0)
		check("every Follow row wears its god's card", carded.size() == want, "%d of %d" % [carded.size(), want])
		for g in carded:
			var b: Button = carded[g]
			check("...%s's row: the card, twice its pixels" % g, b.icon != null and int(b.icon.get_width()) == GodArt.CW * 2 and b.text.contains(String(Gods.god(defs, g).label)), "%s" % [b.icon.get_size() if b.icon != null else null])
		if not carded.is_empty():
			var first: Button = carded.values()[0]
			m.sheet._scroll.scroll_vertical = int(first.global_position.y - m.sheet._scroll.global_position.y) - 40
			await _frames(6)
	await _shot("godart0841_follow_rows")
	m.sheet.close()
	await _frames(6)
	# --- shrines on the map, and a shrine's sheet ---
	var made := []
	var kinds := [["god_sticks", "sower"], ["god_shrine", "quiet"], ["god_temple", "shield"]]
	var spots := [pc.pos + Vector2i(-3, 3), pc.pos + Vector2i(0, 4), pc.pos + Vector2i(3, 3)]
	for i in kinds.size():
		var at: Vector2i = spots[i]
		var placed = null
		for r in range(0, 6):
			for p in [at + Vector2i(r, 0), at + Vector2i(-r, 0), at + Vector2i(0, -r)]:
				var fp: Array = defs.get_def("structures", kinds[i][0]).footprint
				var ok := true
				for dy in int(fp[1]):
					for dx in int(fp[0]):
						var q: Vector2i = p + Vector2i(dx, dy)
						if not w.map.walkable(q) or w.structure_at(q) != null or q == pc.pos:
							ok = false
				if ok:
					placed = w.add_structure(defs, kinds[i][0], p)
					break
			if placed != null:
				break
		check("room for a %s" % kinds[i][0], placed != null)
		if placed != null:
			placed["god"] = kinds[i][1]
			made.append(placed)
	m.map_view.draw_built()
	await _frames(20)
	var fx = m.map_view._fx
	check("the stars are drawn over each shrine", int(fx.shrine_signs_drawn) >= made.size(), "%d of %d" % [int(fx.shrine_signs_drawn), made.size()])
	await _shot("godart0841_shrines_map")
	if not made.is_empty():
		m._open_building(made[1] if made.size() > 1 else made[0])
		await _frames(8)
		var pic: TextureRect = null
		for c in m.sheet._rows.find_children("*", "HBoxContainer", true, false):
			if c.has_meta("god_header"):
				for d in c.find_children("*", "TextureRect", true, false):
					pic = d
		check("the shrine's sheet heads with the god's card", pic != null and pic.texture != null and int(pic.texture.get_width()) == GodArt.CW * 2, "%s" % [pic.texture.get_size() if pic != null and pic.texture != null else null])
		await _shot("godart0841_shrine_sheet")
		m.sheet.close()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## The art itself: a card for every god in the data, each its own; stars 3 / 5 / all, the temple's
## larger.
func _art(defs) -> void:
	var seen := {}
	for g in Gods.ids(defs):
		var c := GodArt.card_image(g)
		check("%s has a card %dx%d" % [g, GodArt.CW, GodArt.CH], c.get_width() == GodArt.CW and c.get_height() == GodArt.CH)
		var key := Marshalls.raw_to_base64(c.get_data())
		check("...unlike any other god's", not seen.has(key))
		seen[key] = true
		var counts := []
		for lv in [1, 2, 3]:
			var img := GodArt.constellation_image(g, lv - 1)
			var stars := 0
			for y in img.get_height():
				for x in img.get_width():
					var p := img.get_pixel(x, y)
					if p.a > 0.99 and (_near(p, Color("fffbe8")) or _near(p, Color(String(GodArt.GLOW[g])).lightened(0.5))):
						stars += 1
			counts.append(stars)
		var all := (GodArt.STARS[g].at as Array).size()
		check("%s's stars: 3, 5, all (%d)" % [g, all], counts == [3, 5, all], "%s" % [counts])
		check("...the temple's drawn larger", GodArt.constellation(g, 3).get_width() > GodArt.constellation(g, 2).get_width())


## Within a step of 8 bits (the image keeps bytes).
func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01
