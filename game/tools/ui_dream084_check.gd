extends SceneTree
## 0.84 (dream) on the real screen (411 x 888; view/dream_view.gd, sim/systems/dreaming.gd):
##   1. "Dream first?" is modal (a tap outside leaves it up); "No, wake now" changes nothing.
##   2. "Dream first": the isle swapped in, the real world put aside; the banner under the top bar
##      with Wake up, the outline on the pad; nothing runs past the right edge.
##   3. Nothing is saved while dreaming (world.json is the real world's, byte for byte).
##   4. The steps advance on the acts: walking moves the banner on and the outline to Do; eating
##      out of order is seen too.
##   5. Menu while dreaming is the dream's own ("Dreaming": Wake up, Back to the dream).
##   6. Wake up (confirmed): the real world back, the same world, the dream's map let go, the skill
##      raised in the dream carried and saved; the banner gone.
##   7. Every step of the first night done: "The night passes", modal; Go on is the second night
##      (0.99); waking brings the real world back.
## Screenshots to --shots.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_dream084_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Dreaming := preload("res://sim/systems/dreaming.gd")
const Sim := preload("res://sim/sim.gd")
const Codec := preload("res://sim/save/codec.gd")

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


## 1.0 (inbetween_screens): "Dream first" shows the five points first (ui_between100_check.gd has
## them): on past them, into the dream.
func _past_between() -> void:
	if m.between_ui != null and m.between_ui.visible:
		m.between_ui.finish()


func _process(_delta: float) -> bool:
	n += 1
	if n > 40000:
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
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await _frames(4)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text).begins_with(words) and b.is_visible_in_tree():
			return b
	return null


func _title() -> String:
	return m.sheet._title.text if m.sheet.visible else "(closed)"


func _over(top: Node) -> String:
	for c in top.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not (c is ScrollBar) and c.get_global_rect().end.x > PHONE_W + 1.0:
			return "%s '%s' ends at %.0f" % [c.get_class(), String(c.get("text")) if c.get("text") != null else "", c.get_global_rect().end.x]
	return ""


func _saved() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(String(m.store.dir).path_join("world.json"))


func _form(w) -> String:
	var d: Dictionary = Codec.to_dict(w, m.defs, "check")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _run() -> void:
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(3)
	if m.season_card.visible:
		m.season_card.hide()
	if m.sheet.visible:
		m.sheet.close()
	var real = m.world
	var defs = m.defs
	m.dirty = true
	m._save_now()
	m.store.flush()
	var on_disk := _saved()
	check("0: the real world is on disk", not on_disk.is_empty())
	var form0 := _form(real)

	# --- 1. the offer, and No ---
	m._dream().offer()
	await _frames(4)
	check("1: Dream first? comes up", _title() == "Dream first?", _title())
	check("1: nothing runs past the right edge", _over(m.sheet) == "", _over(m.sheet))
	await _shot("dream_offer")
	m.sheet._dim_tapped()
	await _frames(3)
	check("1: modal: a tap outside leaves it up", _title() == "Dream first?", _title())
	check("1: No, wake now", String(m.sheet.close_button.text) == "No, wake now", String(m.sheet.close_button.text))
	m._welcome = ["Welcome to the test.", Color.WHITE, 5.0]
	m.sheet.dismiss()
	await _frames(3)
	var said: Array = (m.hud._stack + m.hud._behind).map(func(t): return String(t.text))
	check("1: the welcome waits till you are in the world", "Welcome to the test." in said and m._welcome.is_empty(), "%s" % [said])
	check("1: No closes it", not m.sheet.visible, _title())
	check("1: No changes nothing", m.world == real and not m._in_dream() and _form(real) == form0)

	# --- 2. Dream first ---
	m._dream().offer()
	await _frames(3)
	var yes = _button("Dream first")
	check("2: a Dream first button", yes != null)
	if yes == null:
		_end()
		return
	var real_view = m.map_view
	yes.pressed.emit()
	_past_between()
	await _frames(6)
	var d = m.world
	check("2: the isle is swapped in", d != real and Dreaming.active(d) and m._in_dream() and d.map_id == "dream_isle", String(d.map_id))
	check("2: the real world is put aside untouched", _form(real) == form0)
	var g = m._dream().guide
	check("2: the banner is up", g != null and g.banner.is_visible_in_tree(), "")
	if g == null:
		_end()
		return
	m._refresh_hud()
	await _frames(3)
	# 0.99.1: the first step says where waking is (the Menu), with Got it; no Wake up in the banner
	check("2: it says where to wake", String(g.words.text).contains("Menu, then Wake up") and g.step_button.is_visible_in_tree() and String(g.step_button.text) == "Got it", String(g.words.text))
	check("2: no Wake up in the banner", not g.wake_button.is_visible_in_tree())
	check("2: the outline is on Menu", g.target_control() == m.hud.tutor.menu)
	await _shot("dream_wake")
	g.step_button.pressed.emit()
	await _frames(3)
	check("2: Got it moves on to the walk", d.dreaming.seen.has("wake") and String(g.words.text).contains("pad"), String(g.words.text))
	check("2: the outline is on the pad", g.target_control() == m.hud.tutor.pad)
	check("2: under the top bar", g.banner.get_global_rect().position.y >= m.hud.top_panel.get_global_rect().end.y, "%s" % [g.banner.get_global_rect()])
	check("2: nothing runs past the right edge", _over(g) == "", _over(g))
	await _shot("dream_walk")

	# --- 3. nothing saved ---
	m.dirty = true
	m._save_now()
	m._save_async()
	m.store.flush()
	check("3: nothing saved while dreaming", _saved() == on_disk)
	check("3: no saving-failed toast", not m.hud.toasts_up().any(func(t): return "Saving failed" in str(t)), "%s" % [m.hud.toasts_up()])

	# --- 4. the steps ---
	var pc = d.pc_entity()
	m.hud.tutor.eat.pressed.emit()
	await _frames(3)
	check("4: eating out of order is seen", d.dreaming.seen.has("eat"), "%s" % [d.dreaming.seen])
	var why: String = m._apply({"type": "walk_to", "x": pc.pos.x + 4, "y": pc.pos.y})
	Sim.run(d, defs, 30 * 60)
	m._refresh_hud()
	await _frames(4)
	check("4: the walk is seen", d.dreaming.seen.has("walk"), why)
	check("4: the banner moves on to gathering", String(g.words.text).contains("gather"), String(g.words.text))
	check("4: the outline moves to Do", g.target_control() == m.hud.tutor["do"], "target %s, sheet %s, do visible %s, fight %s" % [g.target, _title(), m.hud.tutor["do"].is_visible_in_tree(), m.hud.in_fight_mode()])
	m._open_do_menu()
	await _frames(3)
	check("4: no outline while a sheet covers it", g.target_control() == null)
	m.sheet.close()
	await _shot("dream_gather")

	# --- 5. the menu ---
	m._open_menu()
	await _frames(3)
	check("5: the dream's own menu", _title() == "Dreaming" and not m.menu.visible, _title())
	check("5: Wake up on it", _button("Wake up") != null)
	m.sheet.dismiss()
	await _frames(2)
	check("5: Back to the dream", not m.sheet.visible and m._in_dream(), _title())

	# --- 6. Wake up ---
	var was := float(real.pc_entity().skills.get("foraging", 0.0))
	pc.skills["foraging"] = was + 1.0
	m._dream().open_pause()   # 0.99.1: Wake up is the Menu's
	await _frames(3)
	var w_b = _button("Wake up")
	check("6: the Menu has Wake up", w_b != null, _title())
	if w_b != null:
		w_b.pressed.emit()   # (the Menu's own: chosen there, so no second asking)
	await _frames(6)
	check("6: the real world is back, the same one", m.world == real and not m._in_dream())
	check("6: the banner is gone", m._dream().guide == null)
	check("6: the skill raised in the dream stays there (0.99: only the apprenticeship comes back)", is_equal_approx(float(real.pc_entity().skills.get("foraging", 0.0)), was), str(real.pc_entity().skills.get("foraging", 0.0)))
	check("6: the real map view is back on screen, the dream's let go", m.map_view == real_view and m.map_view.visible and m.map_view.process_mode == Node.PROCESS_MODE_INHERIT)
	check("6: nothing of the dream saved", float(m.store.load_world(defs).world.pc_entity().skills.get("foraging", 0.0)) < was + 0.5)
	check("6: a toast says you wake", m.hud.toasts_up().any(func(t): return "You wake" in str(t)), "%s" % [m.hud.toasts_up()])
	await _shot("dream_woke")

	# --- 7. every step done ---
	m._dream().offer()
	await _frames(3)
	yes = _button("Dream first")
	if yes != null:
		yes.pressed.emit()
		_past_between()
	await _frames(5)
	var d2 = m.world
	check("7: dreaming again", d2 != real and m._in_dream())
	for s in Dreaming.STEPS:
		Dreaming.mark(d2, String(s.id))
	m._refresh_hud()
	await _frames(6)
	# 0.99 (npe_three_isles): the first night over, the next is the Hearth (ui_dream099_check: all three)
	check("7: the night passes", _title() == Dreaming.passes_words(m.world, m.defs), _title())   # (1.3 dream_time_words: by the clock)
	m.sheet._dim_tapped()
	await _frames(3)
	check("7: modal", _title() == Dreaming.passes_words(m.world, m.defs), _title())   # (1.3 dream_time_words: by the clock)
	await _shot("dream_fades")
	m.sheet.dismiss()
	await _frames(6)
	check("7: Go on: the second night", m._in_dream() and m.world != d2 and String(m.world.map_id) == "dream_hearth", String(m.world.map_id))
	m._dream().wake()
	await _frames(6)
	check("7: Wake: the real world back", m.world == real and not m._in_dream() and not m.sheet.visible, _title())
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
