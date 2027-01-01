extends SceneTree
## 0.72 on the real screen: the home's ground drawn on the map (view/map_view.gd `_draw_home_line`,
## the faint line and its name) as `Places.area` has it, and following it when the household builds
## past its edge; the land map's pale patch (view/minimap.gd `_draw_home`); every other village seen
## outlined too, each in a colour of its own (view/borders.gd), the home keeping its parchment; Menu → Realm's villages
## (view/main.gd `_realm_villages`, `_open_village_known`): a village heard of with its ways, people
## and standing, one only seen with "Nothing heard.", the village's own sheet; the fescue meadow's
## new tile (view/tile_art.gd `_fescue`: long wavy blades); Help's words.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_map072_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_ui_map072.py runs it.

const Work := preload("res://sim/systems/work.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const News := preload("res://sim/systems/news.gd")
const Known := preload("res://sim/systems/known.gd")
const Explore := preload("res://sim/systems/explore.gd")
const TileArt := preload("res://view/tile_art.gd")
const Help := preload("res://view/help.gd")
const Borders := preload("res://view/borders.gd")
const Rows := preload("res://tools/ui_rows065.gd")   # 0.82: a row's chips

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
	if n > 20000:
		print("FAIL timed out")
		quit(1)
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text).begins_with(words) and b.is_visible_in_tree():
			return b
	return null


## 0.82: the sheet's row (a button) whose words begin `start`, or null.
func _row(start: String) -> Button:
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and String(b.text).begins_with(start):
			return b
	return null


## 0.82: the words inside a row's button (its second line and the rest), one string.
func _inside(b: Button) -> String:
	if b == null:
		return ""
	return " | ".join(b.find_children("*", "Label", true, false).map(func(l): return String(l.text)))


func _labels() -> String:
	var out := PackedStringArray()
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			out.append(String(l.text))
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			out.append(String(b.text))
	return " | ".join(out)


func _clear(w, p: Vector2i, fp: Vector2i) -> bool:
	for dy in fp.y:
		for dx in fp.x:
			var q := p + Vector2i(dx, dy)
			if not w.map.in_bounds(q) or not w.map.walkable(q) or w.map.has_tag(q, "water") or w.structure_at(q) != null or not Places.base_place_at(w, q).is_empty():
				return false
	return true


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(2)
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	var home := Places.home_id(w, pc)

	# --- the home's ground on the map ---
	m.map_view.refresh()
	await _frames(12)
	check("the map draws the home's ground as Places.area has it", m.map_view.home_line_rect() == Places.area(w, home), "%s vs %s" % [m.map_view.home_line_rect(), Places.area(w, home)])
	var a0 := Places.area(w, home)
	var at := Vector2i(-1, -1)
	for d in range(3, 7):
		for dy in range(-6, 7):
			var p := Vector2i(a0.end.x - 1 + d, a0.get_center().y + dy)
			if _clear(w, p, Vector2i(3, 3)):
				at = p
				break
		if at.x >= 0:
			break
	if at.x < 0:   # (a made world whose home has water or trees all along that side: a patch of it cleared for the hut)
		at = Vector2i(a0.end.x + 3, a0.get_center().y)
		for y in range(at.y - 1, at.y + 4):
			for x in range(a0.end.x - 1, at.x + 4):
				if w.map.in_bounds(Vector2i(x, y)) and w.structure_at(Vector2i(x, y)) == null:
					Work.work_out(w, defs, Vector2i(x, y), "grass")
		if not _clear(w, at, Vector2i(3, 3)):
			at = Vector2i(-1, -1)
	check("open ground east of home", at.x >= 0, "%s" % a0)
	if at.x >= 0:
		w.add_structure(defs, "hut", at)
		pc.pos = at + Vector2i(-1, 1) if w.map.walkable(at + Vector2i(-1, 1)) else pc.pos
		for k in 4:
			m.map_view.refresh()
			await _frames(6)
		var a1 := Places.area(w, home)
		check("a hut past the edge grows the ground, and the map follows it", a1 != a0 and a1.encloses(Rect2i(at, Vector2i(3, 3))) and m.map_view.home_line_rect() == a1,
				"%s -> %s, drawn %s" % [a0, a1, m.map_view.home_line_rect()])
	await _shot("01_home_ground")
	m.minimap.toggle()
	await _frames(8)
	check("the land map opens with the home's ground on it", m.minimap.visible, "")
	await _shot("02_land_map")
	# 1.5 (rumour_tapped): a tap on a question mark says what they say is there, a false one as a true one does
	var hearth = w.entities[w.homestead]
	var was_tales = hearth.ai.get("tales", [])
	var said := []
	for tale in [[pc.pos.x + 30, pc.pos.y + 12, "ore", 0, ""], [pc.pos.x + 30, pc.pos.y + 12, "ore", 1, ""], [pc.pos.x - 30, pc.pos.y + 12, "site", 1, "hunters_lodge"]]:
		hearth.ai["tales"] = [tale]
		var qp: Vector2 = m.minimap.to_view(Vector2(int(tale[0]) + 0.5, int(tale[1]) + 0.5))
		m.minimap._hold_input(true, qp + Vector2(4, 3), 1)
		m.minimap._hold_input(false, qp + Vector2(4, 3), 0)
		await _frames(2)
		said.append(m.minimap.told())
		var box: Rect2 = m.minimap._note.get_global_rect()
		check("the note is a few lines, inside the map", box.size.y < 110.0 and m.minimap._view.get_global_rect().encloses(box), "%s in %s" % [box, m.minimap._view.get_global_rect()])
		await _shot("02_rumour_%d" % said.size())
	hearth.ai["tales"] = was_tales
	m.minimap._hold_input(true, Vector2(5, 5), 1)
	check("the note goes at the next touch", m.minimap.told() == "", m.minimap.told())
	m.minimap._hold = {}
	check("a_tapped_rumour_says_what_it_is", "ore in the ground" in said[0] and said[1] == said[0] and "lodge" in said[2] and " hour" in said[2], "%s" % [said])
	m.minimap.toggle()
	await _frames(2)

	# --- the Realm's villages ---
	w.entities[w.homestead].ai.erase(Known.KEY)
	var heard := ""
	var seen := ""
	for p in w.map.places:
		var pid := String(p.id)
		if pid == home or not w.place_ids.has(pid) or Places.members(w, pid).is_empty():
			continue
		if heard == "":
			heard = pid
		elif seen == "":
			seen = pid
	check("two other villages", heard != "" and seen != "", "%s %s" % [heard, seen])
	var teller = Places.members(w, heard)[0]
	News.learn(w, pc, {"k": "ways", "p": heard, "s": "farming,anti_magic", "t": w.time, "m": 9, "b": 2}, teller.id)
	w.time += Clock.DAY
	News.learn(w, pc, {"k": "raided", "p": heard, "t": w.time - Clock.HOUR, "n": 3}, teller.id)
	Explore.reveal(w, defs, Places.area(w, seen).get_center(), 12)
	var hn := Places.label(w, heard)
	var sn := Places.label(w, seen)
	m._open_realm("elsewhere")   # (1.3 realm_tabs: the villages heard of are elsewhere)
	await _frames(4)
	var t := _labels()
	check("Realm: the villages heard of", t.to_lower().contains("villages: what you've heard"), t.substr(0, 600))
	# 0.82 (the designer: "Use icons + numbers, not sentences"; Realm "all that text man"): how many
	# live there is a people chip on the village's row ("9"), not "9 people" in words; its ways are
	# the row's second line, how well off a coin chip
	var hrow := _row(hn)
	check("Realm: a village heard of says its ways, people and standing", hrow != null and _inside(hrow).contains("against magic") and Rows.has_chip(hrow, "people", "9", "")
			and Rows.chips(hrow).any(func(c): return String(c[1]) == "comfortable"), "%s %s | %s" % [_inside(hrow), Rows.chips(hrow), t.substr(0, 900)])
	check("Realm: and its trouble, dated", t.contains("Raided today"), t.substr(0, 900))
	var srow := _row(sn)   # (0.82: "Nothing heard" is the row's own second line, without the full stop; 1.6: how far it is, a chip)
	check("Realm: a village only seen says nothing heard", srow != null and _inside(srow).contains("Nothing heard")
			and not Rows.chips(srow).any(func(c): return String(c[0]) != "time"), "%s %s | %s" % [_inside(srow), Rows.chips(srow), t.substr(0, 900)])
	var fresh_world_unseen := true
	for p in w.map.places:
		var pid := String(p.id)
		if pid != home and pid != heard and pid != seen and t.contains(Places.label(w, pid) + "\n"):
			fresh_world_unseen = false
	check("Realm: villages neither heard of nor seen aren't listed", fresh_world_unseen, t.substr(0, 900))
	await _shot("03_realm")
	var row = _button(hn)
	check("the village's row is a button", row != null, t.substr(0, 400))
	if row != null:
		row.pressed.emit()
		await _frames(4)
		var d := _labels()
		check("its own sheet: each piece with how long ago", m.sheet._title.text.begins_with(hn) and d.contains("Their ways:") and d.contains("1d ago") and d.contains("People: 9") and d.contains("How well off: Comfortable"), "%s: %s" % [m.sheet._title.text, d.substr(0, 800)])
		await _shot("04_village")
		var back = _button("Back")
		if back != null:
			back.pressed.emit()
			await _frames(3)
	m.sheet.close()

	# --- every village's ground, each in its own colour (playtest: "Other villages areas outlined too") ---
	var home_at: Vector2i = pc.pos
	var home_line = null
	for p in m.map_view.area_lines():
		if p.id == home:
			home_line = p
	check("at home: the home's ground keeps its parchment look", home_line != null and home_line.home and home_line.colour == Borders.HOME, "%s" % [home_line])
	Explore.reveal(w, defs, Places.area(w, heard).get_center(), 12)
	var cols := {}
	for pid in [heard, seen]:
		var a: Rect2i = Places.area(w, pid)
		var stand := a.get_center()
		for r in range(0, 8):
			if w.map.walkable(stand + Vector2i(r, 0)) and w.structure_at(stand + Vector2i(r, 0)) == null:
				stand += Vector2i(r, 0)
				break
		pc.pos = stand
		for k in 3:
			m.map_view.refresh()
			m.map_view._camera.reset_smoothing()
			await _frames(6)
		var line = null
		for p in m.map_view.area_lines():
			if p.id == pid:
				line = p
		check("%s's ground drawn as Places.area has it, in a colour of its own" % Places.label(w, pid), line != null and line.area == a and not line.home and line.colour != Borders.HOME,
				"%s vs %s" % [line, a])
		if line != null:
			cols[pid] = line.colour
		await _shot("05_ground_" + pid)
	check("two villages' outlines in different colours", cols.size() == 2 and cols[heard] != cols[seen], "%s" % [cols])
	var banners := {}
	for p in w.map.places:
		banners[Borders.colour_of(w, String(p.id), "")] = true
	check("every village its own banner while there are enough", banners.size() == mini(w.map.places.size(), Borders.BANNERS.size()), "%d for %d places" % [banners.size(), w.map.places.size()])
	check("the colours are the place's own: the same asked again, the home's not taken from another", Borders.colour_of(w, heard, home) == cols[heard] and Borders.colour_of(w, heard, seen) == cols[heard], "")
	var b: PackedByteArray = Explore.grid(w, defs)
	var unseen_drawn := false
	var shown_ids := Borders.shown(w, defs, home).map(func(p): return p.id)
	for p in w.map.places:
		var a: Rect2i = p.area
		if String(p.id) != home and not Explore.seen_in(b, w.map, a.position + a.size / 2) and shown_ids.has(String(p.id)):
			unseen_drawn = true
	check("a village not yet seen isn't outlined; the ones seen are", not unseen_drawn and shown_ids.has(heard) and shown_ids.has(seen) and shown_ids.has(home), "%s" % [shown_ids])
	m.minimap.toggle()
	await _frames(8)
	await _shot("06_land_borders")
	m.minimap.toggle()
	pc.pos = home_at
	for k in 3:
		m.map_view.refresh()
		m.map_view._camera.reset_smoothing()
		await _frames(4)
	check("home again: its ground parchment once more", m.map_view.home_line_rect() == Places.area(w, home), "%s" % m.map_view.home_line_rect())

	# --- the fescue tile ---
	var fes: Image = TileArt.terrain_picture(defs, "fescue").get_image()
	var mea: Image = TileArt.terrain_picture(defs, "meadow").get_image()
	var blades := 0
	var seed := 0
	var top := 16
	for y in 16:
		for x in 16:
			var c := fes.get_pixel(x, y)
			if c.is_equal_approx(TileArt.FESCUE_MID) or c.is_equal_approx(TileArt.FESCUE_ROOT) or c.is_equal_approx(TileArt.FESCUE_HI):
				blades += 1
				top = mini(top, y)
			if c.is_equal_approx(TileArt.FESCUE_SEED):
				seed += 1
	check("fescue is long blades, not the meadow's tufts", fes.get_data() != mea.get_data() and blades >= 30 and top <= 6, "%d blade pixels, tallest to row %d" % [blades, top])
	var looks := {}
	for v in TileArt.VARIANTS:
		looks[TileArt._terrain_image(TileArt.TERRAIN.fescue, v, 0).get_data().hex_encode().md5_text()] = true
	check("every fescue variant its own", looks.size() == TileArt.VARIANTS, "%d of %d" % [looks.size(), TileArt.VARIANTS])

	# --- Help ---
	var hh: String = Help.text("household", defs)
	check("Help: home's ground grows", hh.contains("Home's ground") and hh.contains("grows as you build"), hh.right(500))
	var hp: String = Help.text("pacts", defs)
	check("Help: the Realm's villages", hp.contains("What you've heard") and hp.contains("Only what has reached you"), "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
