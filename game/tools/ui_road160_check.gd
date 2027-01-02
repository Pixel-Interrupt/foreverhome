extends SceneTree
## 1.6 (the road) on the real screen: `--what hire` the trading band's sheet has the mercenaries it could hire, and one
## is hired; `--what guard` a village asks the player to guard its load; `--what waylay` robbers ask for what they carry.
## The worlds are check_escort160's and check_waylay160's (`--save`).
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_road160_check.gd -- --world-dir DIR --no-new-world --what W [--shots DIR]

const Escort := preload("res://sim/systems/escort.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var what := "hire"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--shots"):
		shots = args[args.find("--shots") + 1]
		DirAccess.make_dir_recursive_absolute(shots)
	what = args[args.find("--what") + 1] if args.has("--what") else "hire"
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	failed += 0 if ok else 1


func _process(_d: float) -> bool:
	n += 1
	if n > 20000:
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
	if shots != "":
		await _frames(3)
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _words() -> String:
	return " | ".join(m.sheet.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text))


## What is cut short on the rows' own names ("Hand it …").
func _cut() -> Array:
	return m.sheet.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and l.has_meta("words") and l.size.x + 1.0 < l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x).map(func(l): return l.text)


func _run() -> void:
	await _frames(20)
	if what == "hire":
		if m.world.made_kinds.is_empty():   # (the atlas a real game keeps beside the save has them)
			for p in m.world.map.places:
				if String(p.id) == "hruzdakk":
					m.world.made_kinds["hruzdakk"] = Escort.KIND
		m._open_band()
		await _frames(10)
		var rows := Escort.for_hire(m.world, m.defs)
		check("somebody for hire", not rows.is_empty())
		check("on the sheet", _words().contains("Hire %s" % rows[0].m.name), _words())
		check("its names whole", _cut().is_empty(), str(_cut()))
		await _shot("hire")
		check("hired", m._command({"type": "hire_guard", "of": rows[0].m.id}))
		m._open_band()
		await _frames(10)
		check("...and of the band", _words().contains(rows[0].m.name) and not _words().contains("Hire %s" % rows[0].m.name), _words())
		await _shot("hired")
		await _after_hiring(rows[0].m)
	else:
		m._open_petition()
		await _frames(10)
		check("the card", _words().contains("robbed on that road" if what == "guard" else "Leave the load"), _words())
		check("its names whole", _cut().is_empty(), str(_cut()))
		await _shot(what)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## 1.7 (the designer's first notes on 1.7.0): how far off a hired guard is, and how well they fight; setting out without them
## asks first; the question at a caravan's end at the foot of the screen, all of it in sight; and whose taboo was broken.
func _after_hiring(g) -> void:
	var w = m.world
	var pc = w.pc_entity()
	var Trip = load("res://sim/systems/trip.gd")
	var Threat = load("res://sim/systems/threat.gd")
	var told := ""
	for ev in w.events:
		if String(ev.kind) == "hired_guards":
			told = load("res://view/event_text.gd").told(ev, w, m.defs)
	check("says when they will be here", told.contains("They'll be here in about"), told)
	check("how far off they are", _words().contains("h away") and not _words().contains("too far off"), _words())
	check("how well they fight", _words().contains("%.1f" % Threat.fighter(w, m.defs, g)), _words())
	check("and that they'd be left behind", _words().contains("%s isn't here yet" % g.name), _words())
	var out := []
	for b in m.sheet.find_children("*", "BaseButton", true, false):
		if b.is_visible_in_tree() and b.has_meta("sure") and b.find_children("*", "Label", true, false).any(func(l): return l.text.contains("Set out")):
			out.append(b)
	check("Set out asks first", out.size() == 1, "%d buttons ask first" % out.size())
	if out.size() == 1:
		out[0].pressed.emit()
		await _frames(3)
		check("one tap leaves nobody behind", String(Trip.state(Trip.band_of(w, pc)).stage) == "set" and Trip.band_of(w, g) != null)
	g.pos = load("res://sim/systems/places.gd").free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	g.tier = 1
	m._open_band()
	await _frames(10)
	check("here, and nothing said of it", not _words().contains("On their way") and _words().count("h away") == _words().count("Hire ") and not _words().contains("here yet"), _words())
	check("out", m._command({"type": "set_out"}))
	var tr: Dictionary = Trip.state(Trip.band_of(w, pc))
	tr["stage"] = "there"
	Trip.finish(w, m.defs, Trip.band_of(w, pc), "no_deal")
	m.sheet.close()
	m._open_petition()
	await _frames(20)
	await _shot("trip_end")
	check("the question, in two", _words().contains("Home together, or go on?") and not _words().contains("Stay on"), _words())
	var box: Control = m.sheet._panel
	check("at the foot", box.get_global_rect().end.y > root.get_visible_rect().size.y - 60.0, str(box.get_global_rect()))
	var bar: VScrollBar = m.sheet._scroll.get_v_scroll_bar()
	check("with nothing to scroll", bar.max_value <= bar.page + 1.0, "%s of %s" % [bar.page, bar.max_value])
	m.sheet.close()
	g.ai["faith"] = {"g": "sower", "favour": 10.0}
	load("res://sim/systems/social.gd").add_moodlet(w, g, -10.0, 12.0, "broken_taboo")
	var said: Array = m._mood_weighing(g).map(func(c): return String(c.text))
	check("whose taboo, and who broke it", said.any(func(t): return t.contains("%s broke " % g.name) and t.contains("taboo -")), str(said))
