extends SceneTree
## 1.6 on the real screen (the designer: "Could we do rumours for herds as well?" and "Maybe we do different
## coloured question marks for different types of rumour and a legend above the map?"): word of a feral herd told
## to the player marks the land map (view/minimap.gd); a tap says what, about how far, and how old; a mark
## goes once the ground is seen; each kind of rumour has its own colour and its own frame, told apart on the paper and
## in the dark, and by eyes that don't tell red from green; the legend above the map names the kinds there are
## now and no more, and the map keeps its place whatever it says.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_herds160_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_herds160.py runs it.

const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const News := preload("res://sim/systems/news.gd")
const Feral := preload("res://sim/systems/feral.gd")
const HerdTales := preload("res://sim/systems/herd_tales.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Minimap := preload("res://view/minimap.gd")
const OldMap := preload("res://view/old_map.gd")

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



func _said() -> String:
	var out := PackedStringArray()
	for l in m.minimap.legend.find_children("*", "Label", true, false):
		out.append(String(l.text))
	return " ".join(out)


func _tap(at: Vector2) -> String:
	m.minimap._hold_input(true, at, 1)
	m.minimap._hold_input(false, at, 0)
	await _frames(2)
	return m.minimap.told()


## A colour as an eye without the long (or the middle) cones sees it, near enough to tell two apart.
func _seen_by(c: Color, eye: String) -> Vector3:
	var l := c.srgb_to_linear()
	var v := Vector3(l.r, l.g, l.b)
	if eye == "no red":
		return Vector3(0.152 * v.x + 1.053 * v.y - 0.205 * v.z, 0.115 * v.x + 0.786 * v.y + 0.099 * v.z, -0.004 * v.x - 0.048 * v.y + 1.052 * v.z)
	if eye == "no green":
		return Vector3(0.367 * v.x + 0.861 * v.y - 0.228 * v.z, 0.280 * v.x + 0.673 * v.y + 0.047 * v.z, -0.012 * v.x + 0.043 * v.y + 0.969 * v.z)
	return v


func _light(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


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
	var hearth = w.entities[w.homestead]
	hearth.ai.erase("tales")
	hearth.ai.erase(HerdTales.HEARD)
	pc.ai["news"] = []
	w.time += 6 * Clock.DAY

	# --- the marks' looks ---
	var kinds: Array = Minimap.RUMOUR.keys()
	var frames := {}
	for k in kinds:
		var c: Color = Minimap.RUMOUR[k][0]
		frames[Minimap.RUMOUR[k][1]] = true
		var ratio := (_light(Minimap.RUMOUR_FILL) + 0.05) / (_light(c) + 0.05)
		check("a %s mark is read on its paper" % k, ratio >= 4.5, "%.1f to 1" % ratio)
	check("not_by_colour_alone: a frame each", frames.size() == kinds.size() and kinds.size() == 4, "%s" % [Minimap.RUMOUR])
	for eye in ["", "no red", "no green"]:
		var least := INF
		for i in kinds.size():
			for j in i:
				least = minf(least, (_seen_by(Minimap.RUMOUR[kinds[i]][0], eye) - _seen_by(Minimap.RUMOUR[kinds[j]][0], eye)).length())
		check("the colours told apart%s" % ("" if eye == "" else " by an eye with " + eye), least >= 0.08, "%.3f" % least)

	# --- no rumours, no legend, and the map where it will stay ---
	m.minimap.toggle()
	await _frames(8)
	var place: Rect2 = m.minimap._view.get_global_rect()
	check("with nothing heard the legend is empty", m.minimap.rumours().is_empty() and _said() == "", _said())
	await _shot("01_nothing_heard")

	# --- word of a herd ---
	var teller = Places.members(w, Places.home_id(w, pc)).filter(func(e): return e.id != w.pc)[0]
	var at := Vector2i(-1, -1)
	for r in range(110, 170):
		for v in [Vector2i(-r, 6), Vector2i(r, 6), Vector2i(6, -r), Vector2i(6, r)]:
			var p: Vector2i = pc.pos + v
			if at.x < 0 and w.map.in_bounds(p) and w.map.walkable(p) and w.map.place_at(p).is_empty():
				at = p
	var herd := []
	var hid := -1
	for i in 4:
		var e = Feral._feral_at(w, defs, "cow", at, at, hid)
		hid = int(e.ai.herd)
		herd.append(e)
	var it: Dictionary = HerdTales.piece(w, "cow", hid, herd)
	it.t = w.time - 5 * Clock.DAY
	News.learn(w, pc, it, teller.id)
	m.minimap.refresh_fog()
	await _frames(4)
	check("herd_told: its mark and the legend's word", m.minimap.rumours().size() == 1 and "Herds" in _said() and not "Ore" in _said() and not "Ruins" in _said(), "%s %s" % [m.minimap.rumours(), _said()])
	var q: Vector2 = m.minimap.to_view(Vector2(at.x + 0.5, at.y + 0.5))
	var told: String = await _tap(q + Vector2(3, 2))
	print("  " + told)
	check("herd_tapped: what, how far, and how old", "feral cows" in told and " hour" in told and "5 days ago" in told, told)
	var box: Rect2 = m.minimap._note.get_global_rect()
	check("the note is inside the map", m.minimap._view.get_global_rect().encloses(box) and box.size.y < 110.0, "%s" % box)
	await _shot("02_a_herd_tapped")
	await _tap(Vector2(5, 5))

	# --- all three kinds ---
	hearth.ai["tales"] = [[pc.pos.x - 100, pc.pos.y - 60, "ore", 0, ""], [pc.pos.x - 30, pc.pos.y - 110, "site", 1, "hunters_lodge"]]
	m.minimap.refresh_fog()
	await _frames(4)
	check("legend_of_what_is_there: all three", _said() == "Rumours: Ruins Ore Herds", _said())
	check("the legend is one line above the map, inside the sheet", m.minimap.legend.get_global_rect().end.y <= m.minimap._view.get_global_rect().position.y + 1.0
			and m.minimap.legend.get_combined_minimum_size().x <= m.minimap._view.size.x, "%s %s" % [m.minimap.legend.get_global_rect(), m.minimap._view.get_global_rect()])
	check("the map keeps its place", m.minimap._view.get_global_rect() == place, "%s was %s" % [m.minimap._view.get_global_rect(), place])
	await _shot("03_all_three")

	# --- looked into ---
	hearth.ai["tales"] = []
	pc.pos = at
	Explore.look(w, defs)
	m.minimap.refresh_fog()
	await _frames(4)
	check("herd_seen: its mark and its word go", m.minimap.rumours().is_empty() and _said() == "", "%s %s" % [m.minimap.rumours(), _said()])
	check("the map keeps its place without it", m.minimap._view.get_global_rect() == place, "")
	m.minimap.toggle()

	# --- found gone ---
	herd[0].ai["range"] = [at.x, at.y]
	hearth.ai.erase(HerdTales.HEARD)
	hearth.ai.erase(HerdTales.OUT)
	var away: Vector2i = teller.pos
	it = HerdTales.piece(w, "cow", hid, herd)
	it.t = w.time
	pc.pos = away
	News.learn(w, pc, it, teller.id)
	for e in herd:
		e.pos = away + Vector2i(1, 0)
		e.ai["range"] = [away.x, away.y]
	pc.pos = at
	hearth.ai.erase("seen_at")   # (a step taken)
	Explore.look(w, defs)
	m._announce_events()
	var toasts: Array = []
	for i in 240:   # (every frame: a toast is up five real seconds, and a busy machine can take that long over twenty frames)
		await _frames(1)
		toasts = m.hud.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and "moved on" in String(l.text)).map(func(l): return String(l.text))
		if not toasts.is_empty():
			break
	print("  %s" % [toasts])
	check("herd_gone: a toast says so", toasts.size() >= 1 and "feral cows" in toasts[0], "%s" % [toasts])
	check("herd_gone: told so", w.events.any(func(e): return e.kind == "herd_gone"), "")
	await _shot("04_gone")

	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
