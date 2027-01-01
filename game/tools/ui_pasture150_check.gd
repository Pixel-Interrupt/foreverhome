extends SceneTree
## 1.5 on the real screen: the mark in the middle of a pen (pasture used and given, red when over), one
## for pens side by side, read again only when something it is read from has changed and drawn again only
## when it says something new; and the pen's sheet, its pasture at the top and its buttons at the foot.
## With --shots it saves the map and the sheet under, at, and over the pen's pasture.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_pasture150_check.gd -- --world-dir /abs/dir --no-new-world --no-title --shots /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_pasture150.py runs it.

const Livestock := preload("res://sim/systems/livestock.gd")
const Pens := preload("res://sim/systems/pens.gd")
const ScreenSettings := preload("res://view/screen_settings.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Clock := preload("res://sim/core/clock.gd")
const T := preload("res://view/tile_art.gd").TILE

const STEP := 14   # frames between one thing done and the look at it (the marks are asked every ten)

var m
var n := 0
var failed := 0
var pen := {}
var at := Vector2i.ZERO
var plate_near := 0
var reads := 0
var draws := 0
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


func _shot(name: String) -> void:
	if shots != "" and DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _keep(kind: String, count: int) -> void:
	for i in count:
		Livestock.keep(m.world, m.defs, kind, "homestead", Livestock.pen_tile(m.world, m.defs, pen, at + Vector2i.ONE), 1)
	Tiers.update(m.world, m.defs)


func _mark() -> Dictionary:
	for k in m.map_view.pasture_marks:
		if Rect2(Vector2(at), Vector2(6, 3)).has_point(k.at):
			return k
	return {}


func _process(_delta: float) -> bool:
	if m.get_script() == null or m.world == null or m.hud == null or m._booting:
		return false
	n += 1
	if m.season_card.visible:
		m.season_card.hide()
	if n % STEP != 0:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var mv = m.map_view
	match n / STEP:
		1:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time + 30 * Clock.DAY   # (no offers over the sheets)
			w.time = (w.time / Clock.DAY) * Clock.DAY + 11 * Clock.HOUR
			ScreenSettings.settings_path = m.store.dir.path_join("settings_pasture150.cfg")   # (a new player's: none yet)
			DirAccess.remove_absolute(ScreenSettings.settings_path)
			ScreenSettings.load_setting()
			at = Vector2i(pc.pos.x - 1, pc.pos.y - 5)
			while w.structures.any(func(s): return Rect2i(at - Vector2i.ONE, Vector2i(8, 5)).has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))) and at.y > 4:
				at.y -= 1
			for dy in 3:
				for dx in 6:
					w.map.set_terrain(at + Vector2i(dx, dy), "grass")
					mv.repaint_tile(at + Vector2i(dx, dy))
			pc.pos = at + Vector2i(1, 4)
			for a in Livestock.owned(w, "homestead"):   # (the home's own, which may take to the new pen)
				load("res://sim/systems/animals.gd").remove(w, a)
			pen = w.add_structure(defs, "pen", at)
			_keep("goat", 3)
			_keep("hen", 2)
		2:
			var k := _mark()
			check("a_pen_wears_its_pasture_in_its_middle", int(k.get("used", -1)) == 14 and int(k.get("given", -1)) == 16
					and (k.at as Vector2).is_equal_approx(Vector2(at) + Vector2(1.5, 1.5)), "%s" % [mv.pasture_marks])
			check("over the animals, so it can be read", mv._pasture.z_index > 0 and mv._pasture.visible)
			_shot("1_under")
			reads = mv.pasture_read
			draws = mv.pasture_drawn
		5:
			check("nothing_is_read_or_drawn_while_nothing_changes", mv.pasture_read == reads and mv.pasture_drawn == draws, "%d reads, %d draws" % [mv.pasture_read - reads, mv.pasture_drawn - draws])
			m._on_map_tapped(at + Vector2i(0, 2)) if mv.entity_at(at + Vector2i(0, 2)) == null else m._open_building(pen)
		6:
			var t := _text(m.sheet)
			check("the_sheet_reads_the_pasture_first", "14 of 16 pasture used." in t and "14/16" in t and t.find("14/16") < t.find("What each takes"), t.substr(0, 400))
			check("what each kind takes, and what being over means", "A hen takes 1" in t and "Over its pasture, animals share the grass, eat hay" in t and "no young" in t, t.substr(0, 700))
			var b = _button(m.sheet, "Chores here")
			check("the_buttons_are_at_the_foot", b != null and m.sheet._foot.is_ancestor_of(b) and b.get_global_rect().position.y > root.get_visible_rect().size.y * 0.6, "%s" % [b.get_global_rect() if b != null else null])
			_shot("1_under_sheet")
			m.sheet.close()
			_keep("hen", 2)
		8:
			check("at its pasture", int(_mark().get("used", -1)) == 16, "%s" % [_mark()])
			_shot("2_at")
			m._open_building(pen)
		9:
			check("full, the sheet says no young", "Full: no young" in _text(m.sheet), _text(m.sheet).substr(0, 400))
			_shot("2_at_sheet")
			m.sheet.close()
			_keep("cow", 1)
		11:
			check("over it", int(_mark().get("used", -1)) == 24 and int(_mark().get("given", -1)) == 16, "%s" % [_mark()])
			_shot("3_over")
			m._open_building(pen)
		12:
			var t := _text(m.sheet)
			check("over_it_the_sheet_says_what_that_means", "24 of 16 pasture used." in t and "Over its pasture: they share the grass, eat hay and grain for the rest, and have no young." in t, t.substr(0, 400))
			_shot("3_over_sheet")
			m.sheet.close()
			check("a pen's number always shows, to begin with", ScreenSettings.is_pen_numbers_on() and m.menu.pen_numbers_button.button_pressed)
			m.menu.pen_numbers_button.pressed.emit()   # 1.5 (pen_numbers_setting): only when overgrazed...
		13:
			plate_near = _plate()
			check("only_when_overgrazed_the_red_number_still_shows", not ScreenSettings.is_pen_numbers_on() and mv.pasture_shown().size() == 1 and (DisplayServer.get_name() == "headless" or plate_near > 200), "%s, %d px" % [mv.pasture_shown(), plate_near])
			mv.cycle_zoom()
		15:
			_shot("4_over_far")
			var far := _plate()
			check("the_mark_shrinks_with_the_map", DisplayServer.get_name() == "headless" or plate_near > 200 and far > 0 and far < plate_near * 0.45, "%d parchment pixels near, %d far" % [plate_near, far])
			mv.cycle_zoom()
			w.add_structure(defs, "pen", at + Vector2i(3, 0))
		17:
			var k := _mark()
			check("pens_side_by_side_wear_one_mark", int(k.get("given", -1)) == 32 and mv.pasture_marks.filter(func(x): return Rect2(Vector2(at), Vector2(6, 3)).has_point(x.at)).size() == 1
					and (k.at as Vector2).is_equal_approx(Vector2(at) + Vector2(3.0, 1.5)), "%s" % [mv.pasture_marks])
			check("only_when_overgrazed_a_pen_with_room_shows_none", mv.pasture_shown().is_empty() and (DisplayServer.get_name() == "headless" or _plate() < 60), "%s, %d px" % [mv.pasture_shown(), _plate()])
			_shot("5_joined_no_number")
			m.menu.pen_numbers_button.pressed.emit()   # ...and always again
		18:
			check("always again, it is back at once", ScreenSettings.is_pen_numbers_on() and mv.pasture_shown().size() == mv.pasture_marks.size() and not _mark().is_empty() and (DisplayServer.get_name() == "headless" or _plate() > 200), "%s, %d px" % [mv.pasture_shown(), _plate()])
			_shot("5_joined")
			for dy in 3:
				for dx in 3:
					w.map.set_terrain(at + Vector2i(dx, dy), "fescue")
					mv.repaint_tile(at + Vector2i(dx, dy))
		19:
			check("better_ground_shows_in_the_mark", int(_mark().get("given", -1)) == 40, "%s" % [_mark()])
			_shot("6_fescue")
			m._open_building(pen)
		20:
			check("and on the sheet", "The good grass here gives 8 more" in _text(m.sheet), _text(m.sheet).substr(0, 400))
			_shot("6_fescue_sheet")
			m.sheet.close()
			var page: String = m._almanac_words("structure:pen")
			check("the almanac's pen page says it in pasture, once", page.count("16 pasture on plain grass, more on meadow, and most on fescue meadow") == 1 and "a cow 8" in page and not "oom for" in page, page)
			check("the almanac's cow and meadow pages", "Takes 8 pasture" in m._almanac_words("animal:cow") and not "pasture" in m._almanac_words("animal:cat")
					and "Good pasture" in m._almanac_words("terrain:meadow") and not "Good pasture" in m._almanac_words("terrain:grass"))
			w.time = (w.time / Clock.DAY) * Clock.DAY + 23 * Clock.HOUR
		22:
			_shot("7_night")
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


## The parchment about the mark on the screen, in pixels.
func _plate() -> int:
	if DisplayServer.get_name() == "headless":
		return -1   # (nothing is drawn to count; the checks that read this ask first)
	var mv = m.map_view
	var c: Vector2 = mv._pasture.get_global_transform_with_canvas() * ((_mark().at as Vector2) * 16.0)
	var img: Image = root.get_texture().get_image()
	var k: float = img.get_width() / root.get_visible_rect().size.x
	var got := 0
	for y in range(int((c.y - 20) * k), int((c.y + 20) * k)):
		for x in range(int((c.x - 50) * k), int((c.x + 50) * k)):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				var p := img.get_pixel(x, y)
				if absf(p.r - 0.969) < 0.03 and absf(p.g - 0.925) < 0.03 and absf(p.b - 0.816) < 0.03:
					got += 1
	return got


func _button(from: Node, prefix: String):
	for c in from.get_children():
		if c.is_queued_for_deletion() or (c is CanvasItem and not c.visible):
			continue
		if c is Button and String(c.text).begins_with(prefix):
			return c
		var b = _button(c, prefix)
		if b != null:
			return b
	return null


func _text(from: Node) -> String:
	var out := ""
	for c in from.get_children():
		if c.is_queued_for_deletion() or (c is CanvasItem and not c.visible):
			continue
		if c is Label or c is Button or c is RichTextLabel:
			out += String(c.text) + " "
		out += _text(c)
	return out
