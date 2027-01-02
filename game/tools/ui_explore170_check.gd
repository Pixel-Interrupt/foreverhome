extends SceneTree
## 1.7 (explore_rumours, explore_tabs, fine_shields): Band, Explore on the real screen (411 x 888; view/explore_rows.gd):
## the places a band could explore in tabs by kind, the ruins only heard of beside the known ones with the map's question
## mark, true and false looking the same; one set out for from its row; moved from the same tabs; the patrol's list; and a
## finely made shield's page. Screenshots to --shots.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_explore170_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Explore := preload("res://sim/systems/explore.gd")
const Tales := preload("res://sim/systems/tales.gd")
const News := preload("res://sim/systems/news.gd")
const Trip := preload("res://sim/systems/trip.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const PHONE_W := 411.0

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
	if n > 120000:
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


## The screen as it stands. (Nothing is drawn between two looks: drawn in software, the nights would take half an hour.)
func _seen() -> Image:
	RenderingServer.render_loop_enabled = true
	await _frames(4)
	var img: Image = root.get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	return img


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	(await _seen()).save_png(shots.path_join(name + ".png"))


func _title() -> String:
	return String(m.sheet._title.text) if m.sheet.visible else "(closed)"


func _button(words: String):
	if not m.sheet.visible:
		return null
	for whole in [true, false]:   # (the Here tab before "Can't build here")
		for b in m.sheet.find_children("*", "Button", true, false):
			var t := String(b.text).to_lower()
			if not b.is_queued_for_deletion() and b.is_visible_in_tree() and (t == words.to_lower() if whole else t.contains(words.to_lower())):
				return b
	return null


func _press(words: String) -> bool:
	var b = _button(words)
	if b == null and m.sheet.visible:
		for c in m.sheet.find_children("*", "Button", true, false):
			if c.is_queued_for_deletion() or not c.is_visible_in_tree():
				continue
			for l in c.find_children("*", "Label", true, false):
				if String(l.text).to_lower().contains(words.to_lower()):
					b = c
	if b == null or b.disabled:
		print("  (no '%s' to press on %s: %s)" % [words, _title(), _sheet_text().left(500)])
		return false
	b.pressed.emit()
	await _frames(4)
	return true


func _sheet_text() -> String:
	var bits := PackedStringArray()
	if m.sheet.visible:
		for c in m.sheet.find_children("*", "Label", true, false) + m.sheet.find_children("*", "Button", true, false):
			if c.is_visible_in_tree() and String(c.text) != "":
				bits.append(c.text)
	return " | ".join(bits)


func _over(top: Node) -> String:
	for c in top.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not (c is ScrollBar) and c.get_global_rect().end.x > PHONE_W + 1.0:
			return "%s '%s' ends at %.0f" % [c.get_class(), String(c.get("text")) if c.get("text") != null else "", c.get_global_rect().end.x]
	return ""


func _rows() -> Array:
	var out := []
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.is_queued_for_deletion():
			out.append(b)
	return out


## What a row shows, as one line: its words, and its chips' (the question mark is a picture alone).
func _face(b) -> String:
	var bits := PackedStringArray([String(b.text)])
	for l in b.find_children("*", "Label", true, false):
		if String(l.text) != "" and not bits.has(String(l.text)):
			bits.append(String(l.text))
	return " ".join(bits)


func _marks(b) -> int:
	return b.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("chip") and String(h.get_meta("chip")) == "" and not h.has_meta("stat")).size()


func _tabs() -> Dictionary:
	var out := {}
	for b in m.sheet._tabs_box.get_children():
		if not b.is_queued_for_deletion():
			out[String(b.get_meta("tab"))] = b
	return out


func _run() -> void:
	await _frames(30)
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(60)
	m.season_card.hide()
	m.sheet.close()
	m._stop_time()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.skills["social"] = 0.0
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	# a known ruin, three only heard of (two of them nothing but tales), and a cave heard of
	var sites: Array = Explore.sites(w, defs)
	var known = sites[0]
	Explore.reveal(w, defs, Explore.centre(defs, known), 10)
	var ruin = sites.filter(func(s): return String(s.type) != "cave" and not Explore.site_seen(w, defs, s))[0]
	var cave = sites.filter(func(s): return String(s.type) == "cave" and not Explore.site_seen(w, defs, s))
	News.learn(w, pc, Explore.piece(w, defs, ruin))
	if not cave.is_empty():
		News.learn(w, pc, Explore.piece(w, defs, cave[0]))
	var spots := []
	for i in 400:
		var p := Vector2i(pc.pos.x + 40 + (i % 20) * 6, pc.pos.y - 60 + (i / 20) * 7)
		if spots.size() < 2 and w.map.in_bounds(p) and w.map.walkable(p) and not Explore.seen(w, defs, p) and spots.all(func(q): return (q - p).length() > 25) \
				and not load("res://sim/systems/land.gd").reach_rect(w, load("res://sim/systems/places.gd").home_id(w, pc)).has_point(p):
			spots.append(p)
	for i in spots.size():
		News.learn(w, pc, {"k": "site", "p": News._nearest_place(w, spots[i]), "t": w.time, "s": "ruin" if i == 0 else "old_mill", "x": spots[i].x, "y": spots[i].y, "f": 1})
	Explore.look(w, defs)
	check("two false tales noted", Tales.unseen(w).size() == 2, str(Tales.unseen(w)))
	m._announce_events()
	m.hud.visible = true
	m._open_band()
	await _frames(20)
	await _shot("explore170_0_band")
	check("explore opens from Band", await _press("Explore"), "")
	await _frames(20)
	await _shot("explore170_1_ruins")
	var tabs := _tabs()
	check("explore_tabs: a tab for each kind", tabs.keys() == ["ruins", "caves", "lands"] and tabs.ruins.button_pressed, str(tabs.keys()))
	check("nothing runs off the screen", _over(m.sheet) == "", _over(m.sheet))
	check("no tab's words cut short", tabs.values().all(func(b): return b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x < b.size.x), "")
	var rows := Trip.targets(w, defs, pc, "explore").filter(func(t): return t.has("st") and String(t.st) != "cave")
	var told := rows.filter(func(t): return t.has("rumour"))
	check("known and rumoured ruins on one tab", rows.size() == _rows().size() and told.size() == 3 and rows.size() > told.size(), "%d rows for %d places, %d rumours" % [_rows().size(), rows.size(), told.size()])
	var marked := _rows().filter(func(b): return _marks(b) == 1)
	check("explore_rumours: marked as rumours", marked.size() == told.size(), "%d marked" % marked.size())
	check("the known ones first", _rows().slice(0, rows.size() - told.size()).all(func(b): return _marks(b) == 0), "")
	check("the sheet says what the mark means, and no more", _sheet_text().contains("Only heard of: it may not be there.") and not _sheet_text().contains("tale"), _sheet_text())
	if not cave.is_empty():
		tabs.caves.pressed.emit()
		await _frames(20)
		await _shot("explore170_2_caves")
		check("caves on theirs", _rows().size() == Trip.targets(w, defs, pc, "explore").filter(func(t): return String(t.get("st", "")) == "cave").size(), _sheet_text())
	_tabs().lands.pressed.emit()
	await _frames(20)
	await _shot("explore170_3_lands")
	check("lands on theirs", _rows().size() == Trip.targets(w, defs, pc, "explore").filter(func(t): return t.has("days")).size(), _sheet_text())
	_tabs().ruins.pressed.emit()
	await _frames(20)
	# the false one, set out for from its row
	check("the false one's row", await _press("Old mill"), _sheet_text())
	await _frames(20)
	await _shot("explore170_4_set")
	var g = Trip.band_of(w, pc)
	check("a band is set to it", g != null and String(Trip.state(g).to).begins_with("tale:"), str(Trip.state(g)) if g != null else "no band")
	check("the band's sheet doesn't tell", not _sheet_text().contains("tale"), _sheet_text())
	m._open_trip_targets("explore", true)
	await _frames(20)
	await _shot("explore170_5_move")
	check("moved from the same tabs", _tabs().size() == 3 and _sheet_text().contains("now"), _sheet_text())
	if g != null:
		m._command({"type": "trip_cancel"})
	m.sheet.close()
	# patrol: the same rumours, marked the same
	if Trip.band_of(w, pc) == null:
		m._open_trip_targets("patrol")
		await _frames(20)
		await _shot("explore170_6_patrol")
		check("patrol's list marks them too", _rows().filter(func(b): return _marks(b) == 1).size() == Trip.targets(w, defs, pc, "patrol").filter(func(t): return t.has("rumour")).size(), _sheet_text())
	else:
		check("the band called off", false, "still set")
	# fine_shields: a finely made shield beside a plain one, its page saying what the making adds
	var sh := "shield"
	m.sheet.close()
	m._open_pack()
	await _frames(10)
	m._item_page(sh, {"item": sh, "qty": 1, "q": 0})
	await _frames(20)
	await _shot("explore170_7_plain_shield")
	m._item_page(sh, {"item": sh, "qty": 1, "q": 2})
	await _frames(20)
	await _shot("explore170_8_fine_shield")
	check("a fine shield's page", m.sheet.visible, "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
