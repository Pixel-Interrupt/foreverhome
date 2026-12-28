extends SceneTree
## 1.3 on the real screen: a help dream shows "Tutorial dreams can be disabled in settings"
## small under its Wake button, and the first start's pages don't (help_dream_settings_note); the second
## twelve help pages show whole; and a fresh press of the pad another way, while a tree is being sung into
## a thornwall as you walk, stops the singing and leaves the tree standing (thornwall_move_cancels).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_notes130_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Work := preload("res://sim/systems/work.gd")
const Sim := preload("res://sim/sim.gd")
const Oaksong := preload("res://sim/systems/oaksong.gd")
const Between := preload("res://view/between_screens.gd")

const NEW := ["find_goods", "needs_time", "change_life", "own_village", "waterways", "carrying", "stances", "exploring",
		"companions", "oaksinging", "paths", "chores", "hardy", "social"]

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
	await _frames(2)
	root.get_viewport().get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var defs = m.defs
	var vw: float = root.get_visible_rect().size.x
	var vh: float = root.get_visible_rect().size.y
	# --- 1. the settings note ---
	var b = m._between()
	var whole := true
	var bad := ""
	for th in NEW:
		b.open_help(defs, null, th, Callable())
		await _frames(3)
		if b.note_words() != Between.SETTINGS_NOTE:
			whole = false
			bad += th + " (no note) "
		var r: Rect2 = b._note.get_global_rect()
		var wake: Rect2 = b._next.get_global_rect()
		if r.position.y < wake.end.y - 0.5 or r.end.y > vh + 0.5 or r.position.x < -0.5 or r.end.x > vw + 0.5:
			whole = false
			bad += "%s (note at %s, Wake %s) " % [th, r, wake]
		if b._scroll.get_v_scroll_bar().max_value > b._scroll.size.y + 1.0 or b._title.get_line_count() > 2:
			whole = false
			bad += th + " (scrolls) "
		await _shot("notes130_" + th)
		b.finish()
	check("1: every new help page shows whole, the note under Wake", whole, bad)
	b.open(defs, null, Callable())
	await _frames(3)
	check("1: the first start's pages carry no note", b.note_words() == "" and not b._note.visible, b.note_words())
	b.finish()
	b.open_help(defs, null, "wolves", Callable())
	await _frames(3)
	check("1: an older topic's help page has it too", b.note_words() == Between.SETTINGS_NOTE, b.note_words())
	var sz: int = b._note.get_theme_font_size("font_size")
	check("1: the note is small", sz > 0 and sz < b._body.get_theme_font_size("font_size"), "%d" % sz)
	b.finish()
	await _frames(3)
	# --- 2. a turn of the pad stops a thornwall sung as you walk ---
	var w = m.world
	var pc = w.pc_entity()
	pc.action = null
	pc.skills["oaksinging"] = 2.0
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	var run := _grass_run(w, 5, pc.pos)
	if run.is_empty():
		check("2: open ground to sing on", false, "none")
		_end()
		return
	pc.pos = run[0]
	for p in [run[1], run[2]]:
		Work.work_out(w, defs, p, "forest")
		for pid in ["fell_timber", "cut_poles", "chop_firewood"]:
			if w.depleted.has(pid):
				w.depleted[pid].erase(p)
	var year := 4 * int(defs.config.calendar.season_days)
	var day := Clock.day(w.time)
	var into := day % year
	if into >= int(defs.config.calendar.season_days) * 3 - 1:   # (winter, or its eve: no songs then; on to spring)
		day += year - into + 1
	w.time = (day + 1) * Clock.DAY + 9 * Clock.HOUR
	m.map_view.centre()
	var why: String = Commands.apply(w, defs, {"type": "sing_walk", "wall": "thornwall"})
	check("2: singing a thornwall as you walk", why == "", why)
	Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	for k in 4000:   # (the sim walks the step east onto the tree: the screen's pad does no more than this)
		Sim.step(w, defs)
		if pc.action != null and pc.action.has("thorn"):
			break
		if pc.action == null or (pc.action.has("dir") and pc.action.path.is_empty()):
			Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	m._pad_held = false   # (the thumb held east lifted and pressed south in one go: no frame between, which would end an unheld step)
	check("2: the walk stops on the tree to sing it", pc.pos == run[1] and pc.action != null and pc.action.has("thorn"), "at %s, %s" % [pc.pos, pc.action])
	m._on_pad(Vector2i(0, 1))
	check("2: a fresh press south stops the singing", not pc.ai.has(Oaksong.WALKING) and not (pc.action != null and pc.action.has("thorn")), "%s %s" % [pc.ai.get(Oaksong.WALKING), pc.action])
	var waited := 0
	while pc.pos == run[1] and waited < 600:
		await process_frame
		waited += 1
	m._on_pad_released()
	await _frames(30)
	check("2: and the step goes south, the tree left standing", pc.pos != run[1] and w.structure_at(run[1]) == null and w.map.terrain_at(run[1]) == "forest",
			"at %s, tile %s %s" % [pc.pos, w.structure_at(run[1]), w.map.terrain_at(run[1])])
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A run of `n` grass tiles going east near `near`, outside every place, nothing built on or beside it.
func _grass_run(w, k: int, near: Vector2i) -> Array:
	for r in 60:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var a := near + Vector2i(dx, dy)
				var ok := true
				for j in k:
					for yy in [-1, 0, 1]:
						var p := a + Vector2i(j, yy)
						if not w.map.in_bounds(p) or w.map.terrain_at(p) != "grass" or w.structure_at(p) != null or not w.map.place_at(p).is_empty():
							ok = false
				if ok:
					var out := []
					for j in k:
						out.append(a + Vector2i(j, 0))
					return out
	return []
