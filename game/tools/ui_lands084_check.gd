extends SceneTree
## 0.84 (lands) on the real screen (411 x 888): something found, a fight and a death on the first land,
## then off the east edge. The crossing screen shows ansimuz's landscapes over it (one picture, its
## credit under it, panned and crossfaded into the next, nothing past the edge). On the new land: the
## book still holds the first land's finds, its land map is blank but for where you stand, and
## Obituaries, Fights and History list the first land's entries with its name. Back west, the next
## crossing begins with another picture.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_lands084_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Atlas := preload("res://sim/systems/atlas.gd")
const Almanac := preload("res://sim/systems/almanac.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")
const HistoryScreens := preload("res://view/history_screens.gd")
const CrossingScreen := preload("res://view/crossing_screen.gd")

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
	Atlas.build_days = 2   # (the screen is the same with two days)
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


func _text(node) -> String:
	var out := PackedStringArray()
	var stack: Array = [node]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if (nd is Label or nd is Button or nd is RichTextLabel) and nd.is_visible_in_tree():
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


## Nothing of `node`'s ends past the screen's right edge.
func _fits(node) -> String:
	var wide: float = root.get_visible_rect().size.x
	var stack: Array = [node]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Control and nd.is_visible_in_tree() and (nd is Label or nd is Button or nd is CrossingScreen.ArtStrip):
			var r: Rect2 = nd.get_global_rect()
			if r.end.x > wide + 1.0:
				return "%s '%s' ends at %.0f" % [nd.name, String(nd.get("text") if nd.get("text") != null else "").left(40), r.end.x]
		for c in nd.get_children():
			stack.append(c)
	return ""


func _to_edge(w, dir: Vector2i) -> void:
	var pc = w.pc_entity()
	var at := Vector2i(w.map.width - 1 if dir.x > 0 else 0, w.map.height / 3)
	for i in 400:
		for s in [1, -1]:
			var p: Vector2i = at + Vector2i(0, i * s)
			if p.y >= 0 and p.y < w.map.height and w.map.walkable(p) and w.structure_at(p) == null:
				pc.pos = p
				pc.action = null
				return


func _cross(dir: Vector2i, shot_name: String) -> Dictionary:
	var seen := {"art": false, "credit": "", "fits": "", "pieces": {}}
	m._start_cross(dir)
	await _frames(2)
	seen.art = m.crossing_screen.art.is_visible_in_tree() and m.crossing_screen.art.size.y > 60 and m.crossing_screen.art.piece >= 0
	seen.credit = m.crossing_screen.art.credit.text
	seen.fits = _fits(m.crossing_screen)
	seen.first = m.crossing_screen.art.piece
	await _shot(shot_name)
	for i in 20000:
		await process_frame
		if m.crossing_screen.visible:
			seen.pieces[m.crossing_screen.art.piece] = true
		if m._cross.is_empty():
			break
	await _frames(10)
	return seen


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(240)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	check("on_the_world", Atlas.on(w), "cell '%s'" % w.cell)
	if not Atlas.on(w):
		_end()
		return
	var start := String(w.cell)
	var start_name := Atlas.map_name(w.atlas, start)
	var pc = w.pc_entity()
	# the first land: a find, a fight and a death
	Almanac.note(w, ["animal:wolf"])
	var foe = null
	var dead = null
	for e in w.living_people():
		if e.id == pc.id:
			continue
		if foe == null:
			foe = e
		elif dead == null and Places.home_id(w, e) != Places.home_id(w, pc):
			dead = e
	var now := int(w.time)
	w.record("fight", [pc.id, foe.id], {"place": "", "start": now - 600, "end": now,
			"names": {str(pc.id): pc.name, str(foe.id): foe.name}, "beasts": {}, "sides": [[pc.id], [foe.id]],
			"lines": [["struck", pc.id, foe.id, "melee", 2], ["fled", foe.id, -1, ""]]}, true)
	var dead_name: String = dead.name
	Needs.die(w, m.defs, dead, "cold")
	_to_edge(w, Vector2i(1, 0))
	m.map_view.centre()
	await _frames(5)
	# the crossing screen: ansimuz's landscapes over it
	var c := await _cross(Vector2i(1, 0), "crossing_art")
	check("crossing_shows_art", c.art, "")
	check("art_is_credited", String(c.credit).contains("ansimuz"), String(c.credit))
	check("crossing_fits", String(c.fits) == "", String(c.fits))
	var strip = m.crossing_screen.art
	w = m.world
	check("arrived", w.cell != start, w.cell)
	# the strip on its own: panned, then crossfaded into the next, then one picture again
	strip.start(0)
	var was: int = strip.piece
	var credit_was: String = strip.credit.text
	strip._process(CrossingScreen.PIECE_S + 0.1)
	var fading: bool = strip._next != null
	strip._process(CrossingScreen.FADE_S + 0.1)
	check("strip_crossfades_to_the_next", fading and strip.piece == posmod(was + 1, CrossingScreen.ART.size()) and strip.credit.text != credit_was and strip._next == null,
			"fading %s, piece %d -> %d, next %s" % [fading, was, strip.piece, strip._next])
	strip.stop()
	check("strip_lets_go_when_done", strip._tex == null and not strip.is_processing(), "")
	# every picture is ansimuz's and shown nowhere else (tests/test_lands084.py holds the files)
	for a in CrossingScreen.ART:
		check("art_loads " + String(a[0]).get_file(), load(String(a[0])) is Texture2D, "")
	# on the new land: the book, a blank land map, the first land's records
	check("book_kept", Almanac.knows(w, "animal:wolf"), "")
	check("new_land_unseen", Explore.share(w, m.defs) < 0.01, "%.3f" % Explore.share(w, m.defs))
	m.minimap.toggle()
	await _frames(10)
	await _shot("landmap_new_land")
	m.minimap.toggle()
	HistoryScreens.obituaries(m.sheet, w, m.defs)
	await _frames(5)
	var st := _text(m.sheet)
	check("obituaries_list_the_first_land", st.contains(dead_name) and st.contains(start_name), st.left(300))
	check("obituaries_fit", _fits(m.sheet) == "", _fits(m.sheet))
	await _shot("obituaries_other_land")
	HistoryScreens.fights(m.sheet, w, m.defs)
	await _frames(5)
	st = _text(m.sheet)
	check("fights_list_the_first_land", st.contains(foe.name) and st.contains(start_name), st.left(300))
	check("fights_fit", _fits(m.sheet) == "", _fits(m.sheet))
	await _shot("fights_other_land")
	HistoryScreens.homestead(m.sheet, w, m.defs)
	await _frames(5)
	st = _text(m.sheet)
	check("history_lists_the_first_land", st.contains("· " + start_name), st.left(300))
	check("history_fits", _fits(m.sheet) == "", _fits(m.sheet))
	await _shot("history_other_land")
	m.sheet.close()
	# back west: the next crossing begins with another picture
	_to_edge(w, Vector2i(-1, 0))
	var c2 := await _cross(Vector2i(-1, 0), "crossing_art_back")
	check("next_crossing_another_picture", int(c2.first) != int(c.first), "%d then %d" % [c.first, c2.first])
	check("home_again", m.world.cell == start, m.world.cell)
	check("book_back_home", Almanac.knows(m.world, "animal:wolf"), "")
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
