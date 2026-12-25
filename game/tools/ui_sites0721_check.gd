extends SceneTree
## 0.72.1 on the real screen (view/minimap.gd `site_names`, `site_at`, `site_words`; playtest: "does
## zooming in on the minimap name the ruins?"): zoomed in, each ruin or site found is named on the
## land map with the searches it has left, or "(searched out)"; never at the whole map; a name that
## would run into a place's or another's is left out; a tap on a ruin's square toasts the same at
## any zoom; Help's line under the map says so.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_sites0721_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_ui_sites0721.py runs it.

const Places := preload("res://sim/systems/places.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Minimap := preload("res://view/minimap.gd")
const HelpText := preload("res://view/help.gd")
const UI := preload("res://view/ui_theme.gd")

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


func _clear(w, p: Vector2i, fp: Vector2i) -> bool:
	for dy in range(-1, fp.y + 1):
		for dx in range(-1, fp.x + 1):
			var q := p + Vector2i(dx, dy)
			if not w.map.in_bounds(q) or not w.map.walkable(q) or w.map.has_tag(q, "water") or w.structure_at(q) != null or not Places.base_place_at(w, q).is_empty():
				return false
	return true


## Open ground for a `type` within reach of `near`, clear of anything (-1, -1 if none).
func _spot(w, defs, type: String, near: Vector2i) -> Vector2i:
	var fp: Array = defs.get_def("structures", type).footprint
	for r in range(6, 40):
		for dy in range(-r, r + 1):
			for dx in [-r, r]:
				var p: Vector2i = near + Vector2i(dx, dy)
				if _clear(w, p, Vector2i(int(fp[0]), int(fp[1]))):
					return p
	return Vector2i(-1, -1)


func _names(mm) -> Array:
	return mm.site_names([]).map(func(nm): return String(nm[0]))


func _toasted(words: String) -> bool:
	return m.hud.toasts_up().any(func(t): return String(t).split("\n").has(words))


func _tap(mm, at: Vector2) -> void:
	mm._hold_input(true, at, 1)
	mm._hold_input(false, at, 0)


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

	# --- the words ---
	var mason := {"type": "masons_ruin", "searched": 2}
	var mill := {"type": "old_mill", "searched": 4}
	check("a ruin with searches left says how many", Minimap.site_words(defs, mason) == "Mason's ruin (3 left)" and Minimap.site_words(defs, mason, true) == "Mason's ruin: 3 searches left.",
			"%s / %s" % [Minimap.site_words(defs, mason), Minimap.site_words(defs, mason, true)])
	check("one searched out says so", Minimap.site_words(defs, mill) == "Old mill (searched out)" and Minimap.site_words(defs, mill, true) == "Old mill: searched out.",
			"%s / %s" % [Minimap.site_words(defs, mill), Minimap.site_words(defs, mill, true)])
	check("one search left is one search", Minimap.site_words(defs, {"type": "masons_ruin", "searched": 4}, true) == "Mason's ruin: 1 search left.")

	# --- two sites found near the player ---
	var p1 := _spot(w, defs, "masons_ruin", Vector2i(pc.pos))
	var s1 = w.add_structure(defs, "masons_ruin", p1) if p1.x >= 0 else null
	var p2 := _spot(w, defs, "old_mill", p1 + Vector2i(0, 12)) if p1.x >= 0 else Vector2i(-1, -1)
	var s2 = w.add_structure(defs, "old_mill", p2) if p2.x >= 0 else null
	check("open ground for two sites", s1 != null and s2 != null, "%s %s" % [p1, p2])
	if s1 == null or s2 == null:
		_end()
		return
	s2["searched"] = 4
	Explore.reveal(w, defs, Explore.centre(defs, s1), 20)
	Explore.reveal(w, defs, Explore.centre(defs, s2), 20)
	var mm = m.minimap
	mm.toggle()
	await _frames(6)
	mm.set_zoom(1.0)
	await _frames(3)
	check("at the whole map no ruin is named", _names(mm).is_empty(), "%s" % [_names(mm)])
	var c1 := Explore.centre(defs, s1)
	var at1: Vector2 = mm.to_view(Vector2(c1))
	_tap(mm, at1)
	await _frames(2)
	check("a tap on a ruin's square at the whole map says what it is", _toasted("Mason's ruin: 5 searches left."), "%s" % [m.hud.toasts_up()])
	mm.set_zoom(4.0, at1)
	mm.centre = Vector2(c1)
	mm._settle()
	await _frames(4)
	var names: Array = _names(mm)
	check("zoomed in, the ruin is named with its searches left", names.has("Mason's ruin (5 left)"), "%s" % [names])
	check("...and the searched-out one says so", names.has("Old mill (searched out)"), "%s" % [names])
	var taken := []
	var placed: Array = mm.place_names(w.map.places, mm.scale_px(), mm._view.size, UI.font(600), UI.px(11), mm.origin(), taken)
	var boxes: Array = taken.duplicate()
	var laid: Array = mm.site_names(taken)
	var clash := ""
	for nm in laid:
		for b in boxes:
			if Rect2(nm[3]).intersects(b):
				clash = "%s runs into %s" % [nm[0], b]
		boxes.append(nm[3])
	check("no ruin's name runs into a place's or another's", clash == "", clash)
	var over: Array = Minimap.place_names([{"area": Rect2i(10, 10, 3, 3), "label": "Mason's ruin (5 left)"}, {"area": Rect2i(10, 10, 3, 3), "label": "Old mill (searched out)"},
			{"area": Rect2i(10, 10, 3, 3), "label": "Cave (6 left)"}, {"area": Rect2i(10, 10, 3, 3), "label": "Healer's hut (4 left)"}, {"area": Rect2i(10, 10, 3, 3), "label": "Old mill (2 left)"}],
			8.0, Vector2(400, 400), UI.font(600), UI.px(10), Vector2.ZERO, [], false)
	check("names that can't fit are left out, not laid over each other", over.size() < 5 and over.size() >= 1, "%d laid" % over.size())
	_tap(mm, mm.to_view(Vector2(Explore.centre(defs, s2))))
	await _frames(2)
	check("a tap on the searched-out one says so", _toasted("Old mill: searched out."), "%s" % [m.hud.toasts_up()])
	await _shot("01_sites_named")
	var before: Array = m.hud.toasts_up()
	_tap(mm, mm.to_view(Vector2(c1) + Vector2(5, -5)))
	check("a tap away from any ruin says nothing", m.hud.toasts_up().size() == before.size() and not m.sheet.visible, "%s" % [m.hud.toasts_up()])
	# 0.79.3 (designer: "remove the help text from the minimap"): the words are Help's now.
	var help: String = HelpText.text("pad", m.defs)
	var stray: Array = mm.find_children("*", "Label", true, false).filter(func(l): return String(l.text).begins_with("You are the blinking mark"))
	check("no how-to words under the map", stray.is_empty(), "%d" % stray.size())
	check("Help says ruins are named and tapped", help.contains("zoom in for their names") and help.contains("tap one for the searches left"), help.left(80))
	mm.toggle()
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
