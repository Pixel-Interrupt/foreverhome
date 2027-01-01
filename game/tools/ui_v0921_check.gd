extends SceneTree
## 0.92.1 (the designer's decisions of 2026-12-17, the screen's side) on the real screen:
##  1. the minimap colours old villages: once a land, the ground under every building of a village the
##     player knows is marked seen (Explore.see_known_built), and only once;
##  2. the explored area is exactly the tiles on screen: the screen tells Explore what the map's band
##     shows at its zoom; at the near zoom less is seen than at the far one, every tile on screen is
##     seen and nothing a few tiles past it;
##  3. world map seasons: summer at the player's row, then autumn, then winter;
##  4. lands drawn from their real ground: a thumb kept on the player's line as a land is left (and for
##     the live land at start-up), drawn instead of the villages' kinds; a land with none falls back;
##  5. "World map" (and the region's title) in a real script face, credited, its licence shipped;
##  6. tabbed sheets (Do's tabs, People, Skills, News) open full height, up to the top bar;
##  7. a teach verb per skill, with the student's name, the gated hours kept;
##  8. a stranger's god hidden until they think 10+ of you (or household, friend, kin, or a day of
##     prayer kept together).
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_v0921_check.gd -- --world-dir /abs/dir --no-new-world --made-map

const Atlas := preload("res://sim/systems/atlas.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Lands := preload("res://sim/systems/lands.gd")
const OldMap := preload("res://view/old_map.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Tutor := preload("res://sim/systems/tutor.gd")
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


func _sheet_text() -> String:
	var out := PackedStringArray()
	for nd in m.sheet.find_children("*", "", true, false):
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(String(nd.text))
	return "\n".join(out)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	_built_seen(w, defs)
	await _explored_is_the_screen(w, defs, pc)
	_seasons(w)
	_thumbs(w, defs)
	await _script_font()
	await _tabbed_full(w, defs, pc)
	await _teach_words(w, defs, pc)
	await _god_hidden(w, defs, pc)
	_end()


# --- 1 -----------------------------------------------------------------------------------------------

func _built_seen(w, defs) -> void:
	var home = w.entities.get(w.homestead)
	check("1: done once at start-up", int(home.ai.get(Explore.SEEN_BUILT, 0)) == 1, str(home.ai.get(Explore.SEEN_BUILT)))
	# a village known (its middle seen) whose buildings' ground isn't: an old village before 0.91.1
	var place = null
	for p in w.map.places:
		var a: Rect2i = p.area
		var has: bool = w.structures.any(func(s): return s.get("pos") != null and a.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))))
		if has and String(p.id) != Places.home_id(w, w.pc_entity()):
			place = p
			break
	check("1: a village with buildings", place != null, "")
	if place == null:
		return
	var saved := String(home.ai.get("seen", ""))
	home.ai["seen"] = Lands.blank(w)
	var a: Rect2i = place.area
	Explore.reveal(w, defs, a.position + a.size / 2, 3)   # its middle only
	home.ai.erase(Explore.SEEN_BUILT)
	var got := Explore.see_known_built(w, defs)
	var g := Explore.grid(w, defs)
	var all_seen := true
	for s in w.structures:
		if s.get("pos") != null and a.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) and not Explore.seen_in(g, w.map, Vector2i(int(s.pos[0]), int(s.pos[1]))):
			all_seen = false
	check("1: a known village's buildings marked seen (%d cells)" % got, got > 0 and all_seen, "")
	check("1: once only", Explore.see_known_built(w, defs) == 0, "")
	home.ai["seen"] = Lands.blank(w)   # a village not known: nothing
	home.ai.erase(Explore.SEEN_BUILT)
	var pc = w.pc_entity()
	var evs: Array = w.events
	var kept := evs.duplicate()
	w.events.assign(evs.filter(func(ev): return not (ev.kind == "entered_place" and String(ev.data.get("place", "")) == String(place.id))))
	var g2 := Explore.grid(w, defs)
	var unknown := not Explore.seen_in(g2, w.map, a.position + a.size / 2)
	Explore.see_known_built(w, defs)
	g2 = Explore.grid(w, defs)
	var none := true
	for s in w.structures:
		if s.get("pos") != null and a.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))) and String(w.map.place_at(Vector2i(int(s.pos[0]), int(s.pos[1]))).get("id", "")) == String(place.id) \
				and Explore.seen_in(g2, w.map, Vector2i(int(s.pos[0]), int(s.pos[1]))):
			none = false
	check("1: an unknown village's buildings stay unseen", not unknown or none, "")
	w.events.assign(kept)
	home.ai["seen"] = saved
	home.ai[Explore.SEEN_BUILT] = 1
	# the minimap paints buildings dark enough to read on a village's ground
	var mm = m.minimap
	var ground: Color = OldMap.muted(OldMap.ground_colour(defs, "village_ground"))
	check("1: buildings inked darker than village ground", mm.BUILT.get_luminance() < ground.get_luminance() - 0.25, "%s vs %s" % [mm.BUILT, ground])


# --- 2 -----------------------------------------------------------------------------------------------

func _set_zoom(i: int) -> void:
	var mv = m.map_view
	mv.zoom_index = i
	mv._camera.zoom = Vector2.ONE * float(mv.ZOOMS[i])
	await _frames(6)
	mv._camera.reset_smoothing()
	await _frames(2)


## The tiles of the map's band on the screen as the camera shows it (the player in the middle).
func _screen_tiles() -> Rect2i:
	var mv = m.map_view
	var z: float = mv._camera.zoom.x
	var vp: Vector2 = mv.get_viewport_rect().size
	var c: Vector2 = mv._camera.get_screen_center_position()
	var band: Vector2 = mv.name_band
	var top := clampf(band.x, 0.0, vp.y)
	var bottom := clampf(band.y, top + 1.0, vp.y)
	var r := Rect2(c + (Vector2(0.0, top) - vp * 0.5) / z, Vector2(vp.x, bottom - top) / z)
	var t := float(TileArt.TILE)
	var p0 := Vector2i(floori(r.position.x / t), floori(r.position.y / t))
	var p1 := Vector2i(ceili(r.end.x / t), ceili(r.end.y / t))
	return Rect2i(p0, p1 - p0)


func _look_fresh(w, defs, pc) -> PackedByteArray:
	var home = w.entities.get(w.homestead)
	home.ai["seen"] = Lands.blank(w)
	home.ai.erase("seen_at")
	Explore.look(w, defs)
	return Explore.grid(w, defs)


func _explored_is_the_screen(w, defs, pc) -> void:
	var home = w.entities.get(w.homestead)
	var saved := String(home.ai.get("seen", ""))
	check("2: the screen tells the explored map what it shows", Explore.view_reach is Vector4, str(Explore.view_reach))
	var counts := []
	for zi in [0, m.map_view.ZOOMS.size() - 1]:
		await _set_zoom(zi)
		var r := _screen_tiles()
		var g := _look_fresh(w, defs, pc)
		var extra: int = Explore.sight_at(w, defs, pc.pos) - Explore.SIGHT
		var missing := 0
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var q := Vector2i(x, y)
				if w.map.in_bounds(q) and not Explore.seen_in(g, w.map, q):
					missing += 1
		var past := 0
		for q in [Vector2i(r.position.x - 3 - extra, pc.pos.y), Vector2i(r.end.x + 2 + extra, pc.pos.y), Vector2i(pc.pos.x, r.position.y - 3 - extra), Vector2i(pc.pos.x, r.end.y + 2 + extra)]:
			if w.map.in_bounds(q) and Explore.seen_in(g, w.map, q):
				past += 1
		var z: float = m.map_view._camera.zoom.x
		check("2: zoom %.1f: every tile on screen seen (%d x %d tiles)" % [z, r.size.x, r.size.y], missing == 0, "%d unseen of %s" % [missing, r])
		check("2: zoom %.1f: nothing a few tiles past the screen" % z, past == 0, "%d" % past)
		counts.append(g.count(255))
	check("2: the near zoom sees less than the far one (%s)" % [counts], counts.size() == 2 and counts[0] < counts[1], "")
	home.ai["seen"] = saved
	await _set_zoom(0)


# --- 3 -----------------------------------------------------------------------------------------------

func _seasons(w) -> void:
	check("3: summer at the player's row", OldMap.season_at(1, 1) == "summer", OldMap.season_at(1, 1))
	check("3: then autumn, then winter", OldMap.season_at(2, 1) == "autumn" and OldMap.season_at(0, 1) == "autumn" and OldMap.season_at(3, 1) == "winter" and OldMap.season_at(4, 0) == "winter", "")


# --- 4 -----------------------------------------------------------------------------------------------

func _thumbs(w, defs) -> void:
	if not Atlas.on(w):
		check("4: on a world of maps", false, "cell '%s'" % w.cell)
		return
	var live := String(w.cell)
	check("4: the live land's thumb, made at start-up", OldMap.thumb_of(w.atlas, live) != "", "")
	var th := Lands.thumb(w.map)
	var cells: Array = Lands.thumb_cells(th)
	check("4: a thumb is %d x %d cells, a few hundred bytes (%d)" % [Lands.THUMB, Lands.THUMB, th.length()], cells.size() == Lands.THUMB * Lands.THUMB and th.length() < 600, th.left(60))
	# its commonest ground is the land's commonest ground
	var counts := {}
	for c in cells:
		counts[c] = int(counts.get(c, 0)) + 1
	var top := ""
	for k in counts:
		if top == "" or counts[k] > counts[top]:
			top = k
	var real := {}
	for i in range(0, w.map.cells.size(), 7):
		var id := String(w.map.terrain_ids[w.map.cells[i]])
		real[id] = int(real.get(id, 0)) + 1
	var real_top := ""
	for k in real:
		if real_top == "" or real[k] > real[real_top]:
			real_top = k
	check("4: drawn from its real ground (%s most)" % top, top == real_top, "thumb %s, land %s" % [top, real_top])
	# left: kept current
	Lands.thumbs(w).erase(live)
	Lands.leave(w)
	check("4: kept as a land is left", OldMap.thumb_of(w.atlas, live) == th, "")
	var with: Image = OldMap.land_image(defs, w.atlas, live, "summer")
	var t2: Dictionary = Lands.thumbs(w)
	var keep = t2[live]
	t2.erase(live)
	var without: Image = OldMap.land_image(defs, w.atlas, live, "summer")
	t2[live] = keep
	check("4: the picture is the thumb's, not the villages' kinds", with.get_size() == Vector2i(32, 32) and with.get_data() != without.get_data(), "")
	var winter: Image = OldMap.land_image(defs, w.atlas, live, "winter")
	check("4: in the season's colours", winter.get_data() != with.get_data(), "")
	# an old atlas (no thumbs at all) still draws every land been to
	var old: Dictionary = w.atlas.duplicate(true)
	old.get("line", {}).erase("thumbs")
	check("4: an old save's atlas falls back", OldMap.thumb_of(old, live) == "" and OldMap.land_image(defs, old, live, "summer").get_width() == 32, "")
	check("4: a broken thumb is no thumb", Lands.thumb_cells("t1:grass:xyz").is_empty() and Lands.thumb_cells("").is_empty(), "")


# --- 5 -----------------------------------------------------------------------------------------------

func _script_font() -> void:
	await _frames(6)
	var mm = m.minimap
	if not mm.visible:
		mm.toggle()
		await _frames(6)
	var f = mm.world_title.get_theme_font("font")
	check("5: World map in the script face", f is FontFile and String(f.resource_path).contains("JacquardaBastarda"), str(f.resource_path if f is Resource else f))
	check("5: the region's title too", mm._title.get_theme_font("font") == f, "")
	check("5: its licence ships with it", FileAccess.file_exists("res://fonts/OFL-jacquardabastarda9.txt"), "")
	var credits := FileAccess.get_file_as_string("res://view/credits_screen.gd")
	check("5: credited in the game", credits.contains("Jacquarda Bastarda"), "")
	mm.toggle()
	await _frames(4)


# --- 6 -----------------------------------------------------------------------------------------------

func _full(name: String) -> void:
	await _frames(12)
	var top_bar: Control = m.sheet.top_bar
	var sheet_top: float = m.sheet._panel.get_global_rect().position.y
	var bar_end: float = top_bar.get_global_rect().end.y if top_bar != null else 0.0
	check("6: %s opens full height" % name, m.sheet.visible and sheet_top <= bar_end + 40.0, "sheet top %.0f, top bar ends %.0f" % [sheet_top, bar_end])
	m.sheet.close()
	await _frames(4)


func _tabbed_full(w, defs, pc) -> void:
	m._open_craft()
	await _full("Do: Craft")
	m._open_build_list()
	await _full("Do: Build")
	m._open_people()
	await _full("People: About")
	m._open_need_you()
	await _full("People: Need you")
	m._open_character()
	await _full("Character: You")
	m._open_skills()
	await _full("Character: Skills")
	m._open_news("news")
	await _full("News")


# --- 7 -----------------------------------------------------------------------------------------------

func _teach_words(w, defs, pc) -> void:
	var every := true
	var long := ""
	for sk in defs.listed("skills"):
		if not load("res://sim/systems/skill_split.gd").taught_by_people(sk):
			continue   # 1.6: forestry, mining, and fishing grow by doing alone: nobody teaches them
		if not Tutor.TEACH_AS.has(sk):
			every = false
		for s in [Tutor.teach_words(defs, sk, "Brida"), Tutor.improve_words(defs, sk, "Brida")]:
			if not s.contains("Brida") or s.length() > 36:
				long = s
	check("7: every skill has its own words", every, "")
	check("7: short, with the name", long == "", long)
	check("7: melee", Tutor.teach_words(defs, "melee", "Brida") == "Train Brida with a blade", Tutor.teach_words(defs, "melee", "Brida"))
	check("7: smithing", Tutor.teach_words(defs, "smithing", "Brida") == "Show Brida the forge's work", "")
	check("7: magic", Tutor.teach_words(defs, "magic", "Brida") == "Teach Brida the craft of magic", "")
	var pupil = null
	for o in w.living_people():
		if o.id != pc.id and o.pos != null and o.tier == 1 and o.kind == "person":
			pupil = o
			break
	if pupil == null:
		check("7: someone to teach", false, "")
		return
	pupil.pos = pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos + Vector2i(0, 1)
	pupil.action = null
	w.opinions[Vector2i(pupil.id, pc.id)] = 90.0
	pc.skills["magic"] = 25.0
	pupil.skills.erase("magic")
	pupil.learning["magic"] = 10.6
	pc.skills["melee"] = 25.0
	pupil.skills["melee"] = 3.0
	m._open_talk(pupil)
	await _frames(10)
	for b in m.sheet.find_children("*", "Button", true, false):
		if String(b.text).contains("Offer to teach ("):
			b.pressed.emit()
			break
	await _frames(8)
	var t := _sheet_text()
	var hours := int(defs.get_def("skills", "magic").teaching_hours_to_unlock)
	check("7: the row: magic's words and the hours had", t.contains("Teach %s the craft of magic (10 of %d hours)" % [pupil.name, hours]), t.replace("\n", " | ").left(1500))
	check("7: the row: improving melee", t.contains("Spar with %s" % pupil.name), "")
	m.sheet.close()
	await _frames(4)


# --- 8 -----------------------------------------------------------------------------------------------

func _talk_says_god(who) -> bool:
	m._open_talk(who, "about")   # (1.3, talk_sheet_redo: worship is on the About tab)
	await _frames(10)
	var t := _sheet_text()
	m.sheet.close()
	await _frames(4)
	return t.contains("Worships:")


func _god_hidden(w, defs, pc) -> void:
	if Gods.ids(defs).is_empty():
		check("8: gods in the data", false, "")
		return
	var god := String(Gods.ids(defs)[0])
	var home := Places.home_id(w, pc)
	var stranger = null
	var mate = null
	for o in w.living_people():
		if o.id == pc.id or o.pos == null or o.tier != 1 or o.kind != "person":
			continue
		var same := Places.home_id(w, o) == home and home != ""
		if same and mate == null:
			mate = o
		elif not same and stranger == null and Social.bonds_between(w, pc.id, o.id).is_empty() and not load("res://sim/systems/couples.gd").kin(w, pc, o):
			stranger = o
	check("8: a stranger to look at", stranger != null, "")
	if stranger == null:
		return
	stranger.ai[Gods.KEY] = {"g": god, "f": 0}
	stranger.pos = pc.pos + Vector2i(2, 0)
	Social.shift(w, stranger.id, pc.id, 0.0 - Social.opinion(w, stranger.id, pc.id))
	check("8: a stranger's god hidden (regard 0)", not await _talk_says_god(stranger), "")
	Social.shift(w, stranger.id, pc.id, 9.0 - Social.opinion(w, stranger.id, pc.id))
	check("8: ...and at 9", not await _talk_says_god(stranger), "")
	Social.shift(w, stranger.id, pc.id, 10.0 - Social.opinion(w, stranger.id, pc.id))
	check("8: shown at regard 10", await _talk_says_god(stranger), "")
	Social.shift(w, stranger.id, pc.id, 0.0 - Social.opinion(w, stranger.id, pc.id))
	w.record("worshipped", [pc.id, stranger.id], {"place": "", "n": 2, "house": 0}, false)
	check("8: shown once you've kept a day of prayer beside them", await _talk_says_god(stranger), "")
	w.events.pop_back()
	if mate != null:
		mate.ai[Gods.KEY] = {"g": god, "f": 0}
		Social.shift(w, mate.id, pc.id, 0.0 - Social.opinion(w, mate.id, pc.id))
		check("8: your household's shown whatever they think of you", await _talk_says_god(mate), "")
	m._open_character()
	await _frames(8)
	pc.ai[Gods.KEY] = {"g": god, "f": 0}
	m._open_character()
	await _frames(8)
	check("8: your own always", _sheet_text().contains("Worships:"), "")
	m.sheet.close()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "%d FAILED" % failed)
	quit(0 if failed == 0 else 1)
