extends SceneTree
## 0.83.2 on the real screen:
##  - the Stance sheet and the card editor's pickers: no row shows its title twice (the designer saw
##    "Flee/Flee, Defensive/defensive" drawn over one another: a lit row's font colour brought the
##    button's own text back under its title label); no row's line repeats its own title;
##  - a fight beginning with no foe on screen zooms the map out until one is, and back after;
##  - names: one of your own village is sky blue, a hostile stranger red, and one of your own village
##    out raiding elsewhere never red.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_camp0832_check.gd -- --world-dir DIR --no-new-world [--shots DIR]

const Magic := preload("res://sim/systems/magic.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Clock := preload("res://sim/core/clock.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Palette := preload("res://view/palette.gd")
const Cards := preload("res://sim/systems/cards.gd")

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


func _going(c: Node) -> bool:
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b) and b.is_visible_in_tree())


func _bare(t: String) -> String:
	return t.trim_prefix("● ").strip_edges().to_lower()


## Each row with lines inside: its own text unseen (the title label draws it), and its first line
## doesn't begin with the title again.
func _no_doubles(name: String) -> void:
	var twice := []
	var repeats := []
	var rows := 0
	for b in _buttons():
		if not b.has_meta("inside"):
			continue
		rows += 1
		if b.get_theme_color("font_color").a > 0.01:
			twice.append(b.text)
		var title := _bare(String(b.text))
		var lines := String(b.get_meta("inside")).split("\n")
		var first := _bare(lines[0]) if not lines.is_empty() else ""
		if title.length() > 2 and (first.rstrip(".") == title or first.begins_with(title + ":") or first.begins_with(title + ",") or first.begins_with(title + "/")):
			repeats.append([b.text, lines[0]])
	check(name + ": rows with lines inside", rows >= 3, "%d" % rows)
	check(name + ": no title drawn twice", twice.is_empty(), str(twice))
	check(name + ": no line repeats its row's title", repeats.is_empty(), str(repeats))


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(10)
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for it in ["bow", "axe"]:
		Inventory.add(pc.inventory, it, 1)
		w.ledger_change(it, 1)
	for sp in ["mend", "bulwark", "ward"]:
		Magic.learn(w, defs, pc, sp)
	for k in defs.ids("needs"):
		pc.needs[k] = 100.0
	# --- the Stance sheet: Flee (red), the chosen intent and method (lit)
	m._command({"type": "stance", "intent": "defensive", "method": "ranged"})
	m._command({"type": "card_save", "slot": -1, "card": {"name": "Ward", "open": [{"use": "bulwark"}], "react": [{"when": "ally_hurt", "do": "mend"}], "close": "keep", "else": "ranged"}})
	pc.ai.erase("card")
	m._open_stance()
	await _frames(8)
	_no_doubles("the Stance sheet")
	await _shot("camp0832_stance")
	# --- the card editor and a picker
	m._cards().back = func(): m._open_stance()
	m._cards().edit(0)
	await _frames(8)
	_no_doubles("the card editor")
	m._cards()._pick_reaction(0)
	await _frames(8)
	_no_doubles("a reaction's picker")
	await _shot("camp0832_reaction")
	m.sheet.close()
	await _frames(4)
	# --- a fight begins with no foe on screen: the map zooms out, and back after
	var mv = m.map_view
	mv.zoom_index = 0
	mv._camera.zoom = Vector2.ONE * mv.ZOOMS[0]
	await _frames(4)
	var away := ""   # (a village not the player's)
	for pid in w.place_ids:
		if String(pid) != Places.home_id(w, pc) and not Places.members(w, String(pid)).is_empty():
			away = String(pid)
			break
	var off := Vector2i(-1, -1)
	for d in range(4, 60):
		for p in [pc.pos + Vector2i(d, 0), pc.pos + Vector2i(-d, 0), pc.pos + Vector2i(0, d)]:
			if not mv.tile_in_view(p, float(mv.ZOOMS[0])) and mv.tile_in_view(p, float(mv.ZOOMS[1])):
				off = p
				break
		if off.x >= 0:
			break
	check("a tile out of sight close in, in sight wide", off.x >= 0)
	if off.x >= 0:
		var foe = Chronicle._new_adult(w, defs, "Rook", w.time - 28 * Clock.year_seconds(defs.config.calendar), away)
		foe.pos = off
		foe.hostile = true
		m._fight_zoom(pc, true, [foe], [])
		check("a fight begun with its foe off screen zooms out", mv.zoom_index == 1, "%d" % mv.zoom_index)
		await _shot("camp0832_zoomed")
		m._fight_zoom(pc, false, [], [])
		check("...and back once it's over", mv.zoom_index == 0, "%d" % mv.zoom_index)
		# a foe in view: no zoom
		foe.pos = pc.pos + Vector2i(2, 0)
		m._fight_zoom(pc, true, [foe], [])
		check("a foe on screen: the zoom is left be", mv.zoom_index == 0, "%d" % mv.zoom_index)
		m._fight_zoom(pc, false, [], [])
		mv.zoom_index = 0
		mv._camera.zoom = Vector2.ONE * mv.ZOOMS[0]
		foe.alive = false
	# --- names
	var home := Places.home_id(w, pc)
	var ours = Chronicle._new_adult(w, defs, "Hob", w.time - 28 * Clock.year_seconds(defs.config.calendar), home)
	var stranger = Chronicle._new_adult(w, defs, "Ulf", w.time - 28 * Clock.year_seconds(defs.config.calendar), away)
	stranger.hostile = true
	check("one of your own village is sky blue", mv.name_colour(ours) == Palette.ON_MAP_HOME, str(mv.name_colour(ours)))
	check("a hostile stranger is red", mv.name_colour(stranger) == Palette.on_map(Palette.DANGER), str(mv.name_colour(stranger)))
	ours.ai["raid"] = {"stage": "going", "place": away, "store": -1, "since": w.time}
	ours.hostile = true
	check("one of your own village out raiding elsewhere isn't red", mv.name_colour(ours) != Palette.on_map(Palette.DANGER), str(mv.name_colour(ours)))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
