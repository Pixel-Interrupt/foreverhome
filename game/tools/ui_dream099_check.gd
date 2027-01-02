extends SceneTree
## 0.99 (npe_three_isles and the rest of the designer's 2026-12-22 asks) on the real screen
## (411 x 888; view/dream_view.gd, view/apprentice_card.gd, sim/systems/dreaming.gd, vision.gd):
##   1. The first night, the Shore: its banner; gathering starts the work by itself (the Wait toggle
##      comes on, nothing to tap); a need chip opens what's behind it and is the step; the campfire
##      step's words; every step done: "The night passes", modal.
##   2. Go on: the apprenticeship card, chosen on the real world from inside the dream and saved
##      there; "Dream on" is the second night, built from the character as they now are.
##   3. The second night, the Hearth: a chat, a good turn, someone coming over with an offer (the
##      offer card), the lesson, "Choose" on the banner for what you live for (first steps only),
##      a try of each skill with its prompt; every step done: "The night passes".
##   4. The Vision: the HUD put away, a scene at a time, its words at the foot, Go on and Wake up;
##      the camera on the scene's folk; nothing overlapping or past the edge; the last Go on: "The
##      dream fades"; Wake: the real world back with the apprenticeship, the HUD back.
##   5. Wake up on the first night, before the apprenticeship: woken, it is asked next.
## Screenshots to --shots.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_dream099_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Dreaming := preload("res://sim/systems/dreaming.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Vision := preload("res://sim/systems/vision.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Sim := preload("res://sim/sim.gd")

const PHONE_W := 411.0
const PHONE_H := 888.0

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
	if n > 90000:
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


func _title() -> String:
	return String(m.sheet._title.text) if m.sheet.visible else "(closed)"


func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and b.is_visible_in_tree() and String(b.text).to_lower().contains(words.to_lower()):
			return b
	return null


func _over(top: Node) -> String:
	for c in top.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and not (c is ScrollBar) and c.get_global_rect().end.x > PHONE_W + 1.0:
			return "%s '%s' ends at %.0f" % [c.get_class(), String(c.get("text")) if c.get("text") != null else "", c.get_global_rect().end.x]
	return ""


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			bits.append("[%s]" % b.text)
	return " | ".join(bits)


## Where `e` is drawn on the screen.
func _on_screen(e) -> Vector2:
	var mv = m.map_view
	return mv.get_global_transform_with_canvas() * mv._screen_at(e, 0.0)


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
	var rpc = real.pc_entity()
	rpc.ai.erase("offer")
	rpc.ai.erase("petition")
	Apprentice.mark_due(rpc)
	m.dirty = true
	m._save_now()
	m.store.flush()

	# --- 1. the Shore ---
	m._dream().offer()
	await _frames(3)
	check("1: the offer says three dreams", _sheet_text().contains("three short dreams"), _sheet_text().left(200))
	await _shot("dream099_offer")
	var yes = _button("Dream first")
	check("1: Dream first", yes != null)
	if yes == null:
		_end()
		return
	yes.pressed.emit()
	_past_between()
	await _frames(6)
	var d = m.world
	var g = m._dream().guide
	check("1: the Shore", m._in_dream() and String(d.map_id) == "dream_isle" and Dreaming.night_of(d) == "shore", String(d.map_id))
	m._refresh_hud()
	await _frames(3)
	check("1: the first step says where to wake", g != null and String(g.words.text).contains("Menu, then Wake up"), String(g.words.text) if g != null else "")
	if g != null:
		g.step_button.pressed.emit()   # Got it
	m._refresh_hud()
	await _frames(3)
	check("1: the banner says the walk", g != null and String(g.words.text).contains("pad"), String(g.words.text) if g != null else "")
	await _shot("dream099_shore_walk")
	# gathering: the work starts by itself
	var pc = d.pc_entity()
	Dreaming.mark(d, "walk")
	pc.action = null
	pc.pos = Vector2i(25, 12)
	m.map_view.centre()
	m._refresh_hud()
	await _frames(3)
	check("1: the gathering words say it starts by itself, not Wait", String(g.words.text).contains("starts by itself") and not String(g.words.text).contains("Wait"), String(g.words.text))
	await _shot("dream099_shore_gather")
	m._open_do_menu()
	await _frames(3)
	var pick = _button("berr")
	check("1: a berry-picking row by the thicket", pick != null, _sheet_text().left(300))
	if pick != null:
		pick.pressed.emit()
		await _frames(4)
		check("1: the work runs at once (the Wait toggle on by itself)", m.hud.hold_button.button_pressed and pc.action != null and String(pc.action.type) == "work", "toggle %s, action %s" % [m.hud.hold_button.button_pressed, pc.action])
		for k in 1200:
			if d.dreaming.seen.has("gather") or m.sheet.visible:
				break
			await _frames(1)
		check("1: gathering is seen", d.dreaming.seen.has("gather"), "%s" % [d.dreaming.seen])
	m.hud.hold_button.button_pressed = false
	m._stop_time()
	if m.sheet.visible:
		m.sheet.close()
	Dreaming.mark(d, "eat")
	Dreaming.mark(d, "drink")
	Dreaming.mark(d, "draw")
	m._refresh_hud()
	await _frames(3)
	check("1: the need step outlines the chips", String(g.words.text).contains("needs come first") and g.target_control() == m.hud.tutor["needs"], "%s / %s" % [g.words.text, g.target])
	await _shot("dream099_shore_need_step")
	m.hud.need_tapped.emit("food")
	await _frames(4)
	check("1: a need's card opens and is the step", m.sheet.visible and d.dreaming.seen.has("need"), "%s %s" % [_title(), d.dreaming.seen])
	await _shot("dream099_shore_need_card")
	m.sheet.close()
	m._refresh_hud()
	await _frames(3)
	var cw := String(g.words.text)
	check("1: the campfire step: walk up to it, then Do, Here, work on it", cw.contains("walk up to it") and cw.contains("Here") and cw.contains("work on it") and g.target_control() == m.hud.tutor["do"], cw)
	check("1: nothing past the right edge", _over(g) == "", _over(g))
	await _shot("dream099_shore_campfire")
	Dreaming.mark(d, "campfire")
	# 1.6 (1.7: the order, check_dream170): water drawn, the first hunt, and the way to the village (the acts themselves: check_dream160)
	d.dreaming.seen.erase("draw")
	pc.action = null
	pc.pos = d.map.spawn
	m.map_view.centre()
	for want in ["draw", "thatch", "sling", "rabbit", "cook", "meal", "pelts", "hood", "worn", "village", "talk"]:
		check("1: the next step is %s" % want, String(Dreaming.current(d).get("id", "")) == want, "%s" % [Dreaming.current(d)])
		if want == "rabbit":
			pc.inventory.append({"item": "sling", "qty": 1, "spoil": 0.0})
			Sim.run(d, defs, 120)
		m._refresh_hud()
		await _frames(4)
		var said := String(g.words.text)
		check("1: %s: its words fit the banner" % want, said != "" and not said.contains("%") and _over(g) == "", "%s / %s" % [said, _over(g)])
		await _shot("dream160_" + want)
		if want == "rabbit":
			var r = Dreaming.nearest_rabbit(d, Dreaming.RABBIT_NEAR)
			check("1: a rabbit in reach", r != null)
			if r != null:
				m._open_animal(r)
				await _frames(4)
				check("1: its sheet has Hunt", _button("Hunt") != null, _title())
				await _shot("dream160_rabbit_sheet")
				if _button("Hunt") != null:
					_button("Hunt").pressed.emit()
				await _frames(4)
				check("1: Hunt goes after it with the sling", String(pc.stance.get("method", "")) == "ranged" and not pc.combat.is_empty(), "%s" % [pc.stance])
				m._stop_time()
				pc.combat = {}
				r.combat = {}
				if m.sheet.visible:
					m.sheet.close()
		Dreaming.mark(d, want)
	Dreaming.mark(d, "sleep")
	m._refresh_hud()
	await _frames(6)
	check("1: the night passes", _title() == Dreaming.passes_words(m.world, m.defs), _title())   # (1.3 dream_time_words: by the clock)
	m.sheet._dim_tapped()
	await _frames(2)
	check("1: modal", _title() == Dreaming.passes_words(m.world, m.defs), _title())   # (1.3 dream_time_words: by the clock)
	await _shot("dream099_night1_over")

	# --- 2. the apprenticeship, between the nights ---
	m.sheet.dismiss()
	await _frames(4)
	check("2: the apprenticeship card, in the dream", _title() == "Your apprenticeship" and m._in_dream(), _title())
	await _shot("dream099_apprenticeship")
	var smith = null
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.has_meta("appr") and String(b.get_meta("appr")) == "smithing":
			smith = b
	check("2: smithing on offer", smith != null)
	if smith == null:
		_end()
		return
	smith.pressed.emit()
	await _frames(4)
	check("2: taken on the real character", Apprentice.taken(rpc) == "smithing" and not Apprentice.due(rpc), Apprentice.taken(rpc))
	check("2: and saved", String(m.store.load_world(defs).world.pc_entity().ai.get(Apprentice.KEY, "")) == "smithing")
	check("2: Dream on", String(m.sheet.close_button.text) == "Dream on", String(m.sheet.close_button.text))
	await _shot("dream099_apprenticed")
	m.sheet.dismiss()
	await _frames(6)

	# --- 3. the Hearth ---
	var h = m.world
	g = m._dream().guide
	check("3: the Hearth", m._in_dream() and String(h.map_id) == "dream_hearth" and h != d, String(h.map_id))
	var hp = h.pc_entity()
	check("3: built from the apprentice", float(hp.skills.get("smithing", 0.0)) >= 1.0 and "smithing" in h.dreaming.tries, "%s" % [h.dreaming.tries])
	m._refresh_hud()
	await _frames(3)
	check("3: the banner says a good turn", g != null and String(g.words.text).contains("good turn"), String(g.words.text) if g != null else "")
	await _shot("dream099_hearth_good_turn")
	Dreaming.mark(h, "kindness")
	h.time = int(h.time / 86400) * 86400 + 10 * 3600
	var asked := false
	for i in 240:
		Sim.run(h, defs, 60)
		if hp.ai.has("offer"):
			asked = true
			break
	m._refresh_hud()
	await _frames(3)
	check("3: someone comes over to ask", asked, "")
	await _frames(8)
	if not m.sheet.visible:
		m._open_offer()
		await _frames(3)
	check("3: the offer card", _title().ends_with("has an offer"), _title())
	await _shot("dream099_hearth_offer")
	await _frames(60)   # (a centred card's buttons are deaf for a moment: Sheet.centre_card)
	var acc = _button("Accept")
	if acc != null:
		acc.pressed.emit()
	await _frames(4)
	check("3: answered", h.dreaming.seen.has("answer"), "%s" % [h.dreaming.seen])
	m._refresh_hud()
	await _frames(3)
	check("3: the lesson's words", String(g.words.text).contains("teaching you"), String(g.words.text))
	await _shot("dream099_hearth_lesson")
	Dreaming.mark(h, "lesson")
	m._refresh_hud()
	await _frames(3)
	check("3: Choose on the banner for what you live for", g.step_button.is_visible_in_tree() and String(g.words.text).contains("live for"), String(g.words.text))
	await _shot("dream099_hearth_aim_step")
	g.step_button.pressed.emit()
	await _frames(3)
	check("3: What you live for", _title() == "What you live for", _title())
	check("3: nothing past the right edge", _over(m.sheet) == "", _over(m.sheet))
	await _shot("dream099_hearth_aims")
	var first = null
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b != m.sheet.close_button and b.disabled == false and String(b.text) != "":
			first = b
			break
	if first != null:
		first.pressed.emit()
	await _frames(4)
	check("3: a purpose chosen is the step", h.dreaming.seen.has("aim"), "%s" % [h.dreaming.seen])
	m._refresh_hud()
	await _frames(3)
	var tried := 0
	for s in Dreaming.steps(h):
		if String(s.id).begins_with("try:"):
			m._refresh_hud()
			await _frames(2)
			var w := String(g.words.text)
			check("3: the %s try has its prompt" % s.skill, w.begins_with("You know") and not w.contains("%"), w)
			if tried == 0 or String(s.skill) == "smithing":
				await _shot("dream099_hearth_try_" + String(s.skill))
			Dreaming.mark(h, String(s.id))
			tried += 1
	check("3: a try for each skill known", tried == h.dreaming.tries.size() and tried >= 3, str(tried))
	Dreaming.mark(h, "sleep")
	m._refresh_hud()
	await _frames(6)
	check("3: the night passes", _title() == Dreaming.passes_words(m.world, m.defs), _title())   # (1.3 dream_time_words: by the clock)
	await _shot("dream099_night2_over")

	# --- 4. the Vision ---
	m.sheet.dismiss()
	await _frames(6)
	var dv = m._dream()
	var vp = dv.vision
	check("4: the Vision", dv.night == "vision" and vp != null and vp.is_visible_in_tree(), dv.night)
	check("4: the HUD put away", not m.hud.visible)
	if vp == null:
		_end()
		return
	var ids: Array = Vision.ids(defs)
	for i in ids.size():
		var id := String(ids[i])
		await _frames(2)
		var w = m.world
		check("4: %s on screen" % id, dv._scene.get("id", "") == id and w == dv._scene.world, String(dv._scene.get("id", "")))
		check("4: %s's words" % id, String(vp.words.text) == Vision.caption(id) and String(vp.words.text) != "", String(vp.words.text))
		# let it run a while on its own clock (a scene a few real seconds), then look
		var run := 150 if id != "wizard" else 90
		await _frames(run)
		if id == "longships":
			Sim.run(w, defs, 10 * 60)   # (out on the water for the picture)
			await _frames(30)
		var focus: Array = dv._focus()
		var shown := 0
		var foot_top: float = vp.foot.get_global_rect().position.y
		var top_end: float = vp.top.get_global_rect().end.y
		for e in focus:
			var p := _on_screen(e)
			if p.x >= 0.0 and p.x <= PHONE_W and p.y >= top_end - 8.0 and p.y <= foot_top + 8.0:
				shown += 1
		check("4: %s: the camera on its folk (%d of %d in view)" % [id, shown, focus.size()], focus.size() > 0 and shown * 2 >= focus.size(), "")
		if id == "wizard":   # 0.99.1 (npe_vision_wolves): a wolf that breaks and runs leaves the frame; the pair stay in it
			var ran := focus.filter(func(e): return w.arena.get("sides", {}).get("foe", []).has(int(e.id)) and not Arena.standing(w, e))
			var pair_in := 0
			for fid in w.arena.get("sides", {}).get("you", []):
				var pe = w.entities.get(int(fid))
				var pp := _on_screen(pe) if pe != null and pe.pos != null else Vector2(-1, -1)
				if pp.x >= 0.0 and pp.x <= PHONE_W and pp.y >= top_end - 8.0 and pp.y <= foot_top + 8.0:
					pair_in += 1
			check("4: wizard: wolves that run leave the frame, the pair stay in view", ran.is_empty() and pair_in == 2, "%d running in the frame, %d of the pair in view" % [ran.size(), pair_in])
		check("4: %s: the panels don't overlap" % id, top_end < foot_top - 40.0, "%.0f %.0f" % [top_end, foot_top])
		check("4: %s: nothing past the right edge" % id, _over(vp) == "", _over(vp))
		check("4: %s: Go on and Wake up" % id, vp.go_button.is_visible_in_tree() and vp.wake_button.is_visible_in_tree())
		await _shot("dream099_vision_%02d_%s" % [i + 1, id])
		vp.go_button.pressed.emit()
	await _frames(4)
	check("4: the dream fades", _title() == "The dream fades", _title())
	await _shot("dream099_fades")
	m.sheet.dismiss()
	await _frames(6)
	check("4: Wake: the real world back", m.world == real and not m._in_dream() and m.hud.visible, _title())
	check("4: with the apprenticeship", Apprentice.taken(real.pc_entity()) == "smithing")
	check("4: no apprenticeship card again", not m.sheet.visible or _title() != "Your apprenticeship", _title())
	await _shot("dream099_woke")

	# --- 5. Wake up before the apprenticeship ---
	var rp2 = real.pc_entity()
	rp2.ai.erase(Apprentice.KEY)
	rp2.skills.erase("smithing")
	Apprentice.mark_due(rp2)
	if m.sheet.visible:
		m.sheet.close()
	m._dream().offer()
	await _frames(3)
	_button("Dream first").pressed.emit()
	_past_between()
	await _frames(6)
	m._dream().guide.wake_pressed.emit()
	await _frames(3)
	var wu = _button("Wake up")
	if wu != null:
		wu.pressed.emit()
	await _frames(6)
	check("5: woken early, the apprenticeship is asked", not m._in_dream() and _title() == "Your apprenticeship", _title())
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
