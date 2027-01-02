extends SceneTree
## 1.7: the tutorial dream after the designer's new-player test of 1.6.1, on the real screen (411 x 888;
## view/dream_view.gd, sim/systems/dreaming.gd): both nights played from the first step to the last as a new
## player would: the pad to walk, the buttons the banner outlines, the rows of the sheets they open, a tap on the land to
## place a fire, the rest waited for. The ledger's proofs (a name each, "ROW: ..."):
##  - npe_step_buttons_glow: the banner's button blue, in the game's own type and button shape, with a glow over it
##  - npe_arrow_to_things: an arrow at the screen's edge toward what is off it; a flag on it once it is in sight
##  - npe_drink_then_draw, npe_meat_in_pack, npe_second_rabbit, npe_hood_worn, npe_steps_wait, npe_pottage,
##    npe_no_second_forage, npe_purpose_once: the steps in their order, each moving on as its act ends
##  - npe_fades_portrait: "The dream fades" shows the character made, large and crisp, clear of the words and Wake
## Screenshots to --shots.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_dream170_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Dreaming := preload("res://sim/systems/dreaming.gd")
const Flags := preload("res://sim/systems/flags.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Apprentice := preload("res://sim/systems/apprentice.gd")
const Purpose := preload("res://sim/systems/purpose.gd")
const UI := preload("res://view/ui_theme.gd")
const Palette := preload("res://view/palette.gd")

const PHONE_W := 411.0
const PHONE_H := 888.0
const PACE := 12.0   # game minutes a real second here (the game's 5: the same play, sooner over)

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var g = null      # the banner
var order := []   # the steps as the banner showed them
var early := ""   # a step that moved on with its work still under way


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


## A row of the sheet up: by its button's words, its title, or the words beside it.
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


func _step() -> String:
	return String(Dreaming.current(m.world).get("id", ""))


func _pc():
	return m.world.pc_entity()


## Something on the ground beside them (or on it) walked to with the pad.
func _walk(to: Vector2i, near := 0) -> bool:
	for k in 4000:
		var pc = _pc()
		if maxi(absi(pc.pos.x - to.x), absi(pc.pos.y - to.y)) <= near:
			break
		if k % 3 == 0:
			var goal := to
			var path: Array = []
			if near == 0 or m.world.map.walkable(to):
				path = Array(Pathing.find(m.world.map, pc.pos, to))
			if path.is_empty():
				for off in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
					goal = to + off
					if m.world.map.walkable(goal):
						path = Array(Pathing.find(m.world.map, pc.pos, goal))
						if not path.is_empty() or pc.pos == goal:
							break
			while not path.is_empty() and Vector2i(path[0]) == pc.pos:
				path.pop_front()
			if path.is_empty():
				break
			m.hud.pad_direction.emit(Vector2i(path[0]) - pc.pos)
		await process_frame
	m.hud.pad_released.emit()
	await _frames(20)
	return maxi(absi(_pc().pos.x - to.x), absi(_pc().pos.y - to.y)) <= maxi(1, near)


func _flag() -> Dictionary:
	var f: Array = Flags.asked(m.world, m.defs)
	return f[0] if f.size() == 1 else {}


## Walks to the step's flag.
func _to_flag(near := 1) -> bool:
	var f := _flag()
	return false if f.is_empty() else await _walk(Vector2i(int(f.x), int(f.y)), near)


## Waits for the banner to leave `step`; notes one that left it with the work still at its first round.
func _leaves(step: String, frames := 6000) -> bool:
	var was = null
	for k in frames:
		if _step() != step:
			if was != null and _pc().action != null and String(_pc().action.type) == String(was[0]) and int(_pc().action.get("done", 0)) == int(was[1]):
				early += step + " "
			break
		var a = _pc().action
		was = [String(a.type), int(a.get("done", 0))] if a != null else null
		if m.sheet.visible and m.sheet.centred:   # (a card that came up by itself)
			m.sheet.dismiss()
		await process_frame
	m.hud.hold_button.button_pressed = false
	m._stop_time()
	await _frames(6)
	if _step() != step:
		order.append(step)
	return _step() != step


## A picture of the banner's step, and its words and everything else on it within the screen.
func _look(name: String) -> void:
	m._refresh_hud()
	await _frames(4)
	var said := String(g.words.text)
	check("the %s step: its words fit" % _step(), said != "" and not said.contains("%") and _over(g) == "" and g.banner.get_global_rect().end.y < PHONE_H * 0.5, "%s / %s" % [said, _over(g)])
	await _shot(name)


func _do(tab: String, row: String) -> bool:
	m.hud.tutor["do"].pressed.emit()
	await _frames(4)
	if tab != "":
		await _press(tab)
	return await _press(row)


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(3)
	m.season_card.hide()
	if m.sheet.visible:
		m.sheet.close()
	var real = m.world
	var defs = m.defs
	defs.config.clock["game_minutes_per_real_second"] = PACE
	var rpc = real.pc_entity()
	rpc.ai.erase("offer")
	rpc.ai.erase("petition")
	rpc.ai["aim"] = {"id": String(Purpose.choices(real, defs, rpc)[0]), "skill": "", "since": int(real.time)}   # (chosen as they were made)
	Apprentice.mark_due(rpc)
	m._dream().offer()
	await _frames(3)
	await _press("Dream first")
	if m.between_ui != null and m.between_ui.visible:
		m.between_ui.finish()
	await _frames(8)
	g = m._dream().guide
	var d = m.world
	check("the first night", m._in_dream() and g != null)
	if g == null:
		_end()
		return

	if "--second" in OS.get_cmdline_user_args():   # (the second night by itself)
		for id in Dreaming.steps(d).map(func(s): return String(s.id)):
			Dreaming.mark(d, id)
		await _frames(10)
	else:
		await _first(defs)
	await _second(real, defs)
	_end()


func _first(defs) -> void:
	var d = m.world
	# --- the panel's button ---
	await _look("d170_01_wake")
	var b: Button = g.step_button
	var bg: Color = (b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	check("ROW npe_step_buttons_glow: the banner's button is blue, in the game's type", b.is_visible_in_tree() and bg.b > 0.9 and bg.b > bg.r + 0.3 and b.get_theme_font("font") == UI.font(600) \
			and g.words.get_theme_font("font") == UI.font(400) and b.size.y >= 44.0, "%s %s" % [bg, b.size])
	if DisplayServer.get_name() != "headless":   # its glow, over the banner's own parchment
		var img: Image = await _seen()
		var r: Rect2 = b.get_global_rect()
		var blue := 0
		for k in range(4, 12):
			var c := img.get_pixel(int(r.position.x) - k, int(r.get_center().y))
			blue += 1 if c.b > c.r + 0.05 else 0
		check("ROW npe_step_buttons_glow: it glows over the panel", blue >= 2, "%d of 8 pixels beside it are blue" % blue)
	b.pressed.emit()
	await _frames(4)
	order.append("wake")

	# --- a few steps, and stopped ---
	var at0: Vector2i = _pc().pos
	m.hud.pad_direction.emit(Vector2i(1, 0))
	for k in 900:
		if _pc().pos.x >= at0.x + 5:
			break
		m.hud.pad_direction.emit(Vector2i(1, 0))
		await process_frame
	check("ROW npe_steps_wait: the walk isn't done while the pad is held", _step() == "walk", _step())
	m.hud.pad_released.emit()
	await _frames(40)
	check("ROW npe_steps_wait: it is once they stop", _step() == "gather", _step())
	order.append("walk")

	# --- the berries: an arrow, then the flag ---
	await _walk(d.map.spawn + Vector2i(7, 0))
	await _frames(20)
	await _look("d170_02_gather_arrow")
	var f := _flag()
	check("ROW npe_arrow_to_things: the berries are off the screen, with an arrow to them", not f.is_empty() and String(f.note) == "Berries" and not m.map_view.arrow_for(m.map_view.flag_foot(f)).is_empty(), "%s" % [f])
	check("the berries walked to", await _to_flag())
	await _frames(20)
	check("ROW npe_arrow_to_things: in sight, a flag on them and no arrow", not _flag().is_empty() and m.map_view.arrow_for(m.map_view.flag_foot(_flag())).is_empty() and m.map_view._asked.size() == 1, "%s" % [m.map_view._asked])
	await _shot("d170_03_gather_flag")
	await _do("Here", "Forage berries")
	check("gathered", await _leaves("gather"), _step())
	m.hud.tutor.eat.pressed.emit()
	await _frames(6)
	check("eaten", _step() == "drink", _step())
	order.append("eat")

	# --- drink, then draw ---
	await _look("d170_04_drink")
	check("the stream walked to", await _to_flag())
	await _shot("d170_05_stream")
	m.hud.tutor.drink.pressed.emit()
	await _frames(6)
	check("ROW npe_drink_then_draw: drunk from the stream, and now some to carry", _step() == "draw" and Inventory.count(_pc().inventory, "water") == 0, _step())
	order.append("drink")
	await _look("d170_06_draw")
	await _do("Here", "Draw water")
	check("ROW npe_drink_then_draw: drawn", await _leaves("draw") and Inventory.count(_pc().inventory, "water") > 0, _step())
	m.hud.need_tapped.emit("food")
	await _frames(4)
	m.sheet.close()
	await _frames(6)
	check("a need looked at", _step() == "campfire", _step())
	order.append("need")

	# --- the campfire ---
	await _walk(d.map.spawn)
	await _do("Build", "Campfire")
	if m._placing == "" and m.sheet.visible:
		await _press("Place")
	var spot: Vector2i = _pc().pos + Vector2i(2, 0)
	m._on_map_tapped(spot)
	await _frames(3)
	m._on_map_tapped(spot)
	await _frames(20)
	check("ROW npe_arrow_to_things: a flag on the campfire laid out", String(_flag().get("note", "")) == "Campfire", "%s, plans %s" % [_flag(), d.plans])
	check("it isn't the step yet", _step() == "campfire", _step())
	await _look("d170_07_campfire")
	await _to_flag()
	await _do("Here", "ampfire")
	check("the campfire built", await _leaves("campfire"), _step())
	var fire: Vector2i = _pc().pos

	# --- the sling ---
	await _look("d170_08_reeds")
	check("the reeds walked to", await _to_flag())
	await _shot("d170_09_reeds_flag")
	await _do("Here", "Cut thatch")
	check("thatch cut", await _leaves("thatch"), _step())
	await _do("Craft", "Craft sling")
	check("a sling made", await _leaves("sling"), _step())

	# --- the rabbits ---
	check("ROW npe_second_rabbit: no pelts yet", Inventory.count(_pc().inventory, "rabbit_pelt") == 0)
	check("a rabbit", await _rabbit("d170_10_rabbit"), _step())
	order.append("rabbit")
	check("ROW npe_meat_in_pack: the cooking step says the meat is in the pack, and it is", _step() == "cook" and String(g.words.text).contains("already in your pack") and Inventory.count(_pc().inventory, "raw_meat") > 0, String(g.words.text))
	await _look("d170_11_cook")
	await _walk(fire)
	await _do("Craft", "Cook meat")
	check("the meat cooked", await _leaves("cook"), _step())
	m.hud.hold_button.button_pressed = true   # (time enough to be hungry again)
	for k in 60:
		await process_frame
	m.hud.hold_button.button_pressed = false
	m.hud.tutor.eat.pressed.emit()
	await _frames(8)
	check("the meat eaten", _step() == "pelts", _step())
	order.append("meal")
	check("ROW npe_second_rabbit: one pelt of three, its picture on the banner", g.tally_row.is_visible_in_tree() and String(g.tally_words.text) == "1/3" and g.tally_pic.texture != null, String(g.tally_words.text))
	await _look("d170_12_pelts")
	check("a second rabbit", await _rabbit("d170_13_second"), _step())
	check("ROW npe_second_rabbit: two of three", _step() == "pelts" and String(g.tally_words.text) == "2/3", "%s %s" % [_step(), g.tally_words.text])
	check("a third rabbit", await _rabbit(""), _step())
	check("ROW npe_second_rabbit: three rabbits, three pelts", _step() == "hood" and Inventory.count(_pc().inventory, "rabbit_pelt") == 3, "%s %d" % [_step(), Inventory.count(_pc().inventory, "rabbit_pelt")])
	order.append("pelts")
	await _look("d170_14_hood")
	await _do("Craft", "Sew fur hood")
	check("the hood sewn", await _leaves("hood"), _step())
	await _look("d170_15_worn")
	check("ROW npe_hood_worn: it went on by itself, and the pack is outlined", _step() == "worn" and String(g.words.text).contains("went on by itself") and g.target_control() == m.hud.tutor.pack, "%s / %s" % [g.words.text, g.target])
	m.hud.tutor.pack.pressed.emit()
	await _frames(6)
	check("ROW npe_hood_worn: the pack opened isn't the step", _step() == "worn", _step())
	await _press("Equipped (")
	await _frames(6)
	await _shot("d170_16_equipped")
	check("ROW npe_hood_worn: Equipped opened is, with the hood in it", _step() == "village" and _sheet_text().contains("ur hood"), "%s / %s" % [_step(), _sheet_text().left(400)])
	order.append("worn")
	m.sheet.close()

	# --- the village ---
	await _look("d170_17_village")
	check("the village walked to", await _to_flag(4), "%s" % [_pc().pos])
	check("the village found", _step() == "talk", _step())
	order.append("village")
	await _look("d170_18_talk")
	await _chat()
	check("ROW npe_steps_wait: a chat agreed isn't the step", _step() == "talk" and _pc().action != null, "%s %s" % [_step(), _pc().action])
	check("a chat had", await _leaves("talk"), _step())
	await _look("d170_19_sleep")
	check("a hut gone into", await _to_flag())
	await _sleep()
	check("the first night is over", _title() == Dreaming.passes_words(m.world, defs), _title())
	order.append("sleep")
	await _shot("d170_20_night1_over")
	var want: Array = Dreaming.SHORE_STEPS.map(func(s): return String(s.id))
	check("ROW npe_steps_wait: the first night's steps, one after another, none before its work was done", order == want and early == "", "%s; early: %s" % [order, early])


func _second(real, defs) -> void:
	var d = m.world
	var rpc = real.pc_entity()
	var spot: Vector2i
	# --- the second night ---
	m.sheet.dismiss()
	await _frames(6)
	for c in m.sheet.find_children("*", "Button", true, false):
		if c.is_visible_in_tree() and c.has_meta("appr") and String(c.get_meta("appr")) == "melee":
			c.pressed.emit()
			break
	await _frames(4)
	m.sheet.dismiss()
	await _frames(8)
	d = m.world
	g = m._dream().guide
	order = []
	var ids: Array = Dreaming.steps(d).map(func(s): return String(s.id))
	check("the second night", String(d.map_id) == "dream_hearth", String(d.map_id))
	check("ROW npe_purpose_once: what you live for, chosen already, isn't asked again", not "aim" in ids, "%s" % [ids])
	check("ROW npe_no_second_forage: no foraging and no hunting", not "try:foraging" in ids and not "try:hunting" in ids, "%s" % [ids])
	for k in 400:   # (into the morning)
		if int(d.time % 86400) >= 8 * 3600:
			break
		m.hud.hold_button.button_pressed = true
		await process_frame
	m.hud.hold_button.button_pressed = false
	await _look("d170_21_kindness")
	var gift := ""
	for s in _pc().inventory:
		if load("res://sim/systems/kindness.gd").giftable(defs, String(s.item)):
			gift = String(s.item)
	var why := ""
	for tries in 6:   # (they have work of their own, and walk off)
		var friend = _nearest_folk()
		await _walk(friend.pos, 1)
		why = m._apply({"type": "gift", "of": friend.id, "item": gift})
		await _frames(8)
		if _step() != "kindness":
			break
	check("a gift given", _step() == "answer", "%s (%s: %s)" % [_step(), gift, why])
	order.append("kindness")
	m.hud.hold_button.button_pressed = true
	for k in 3000:
		if _pc().ai.has("offer"):
			break
		await process_frame
	m.hud.hold_button.button_pressed = false
	m._stop_time()
	await _frames(10)
	if not m.sheet.visible:
		m._open_offer()
	await _frames(70)
	await _press("Accept")
	check("an offer answered", _step() == "lesson", _step())
	order.append("answer")
	await _look("d170_22_lesson")
	# four games (their scores as the games' own screen gives them)
	for k in Dreaming.LESSON_ROUNDS:
		for w in 2000:   # (beside the teacher, who is teaching)
			var t = m._teacher_of(_pc())
			if t != null and (t.pos - _pc().pos).length() <= 1.5:
				break
			m.hud.hold_button.button_pressed = true
			await process_frame
		m.hud.hold_button.button_pressed = false
		m._stop_time()
		_pc().action = null
		m._on_practice_round(0.8)
		if k == Dreaming.LESSON_ROUNDS - 1:
			check("ROW npe_steps_wait: the lesson waits for the last game's end", _step() == "lesson" and not m._busy.is_empty(), "%s %s" % [_step(), m._busy])
		for w in 4000:
			if m._busy.is_empty():
				break
			await process_frame
	await _frames(8)
	check("four games are the lesson", _step() == "try:cooking", "%s %s" % [_step(), d.dreaming.get("lesson")])
	order.append("lesson")
	if m.sheet.visible:
		m.sheet.close()

	# --- the pottage ---
	await _look("d170_23_pottage")
	check("ROW npe_pottage: the step is a pottage, and what it wants is in the pack", String(g.words.text).contains("pottage") and defs.get_def("processes", "cook_pottage").inputs.all(func(s): return Inventory.count(_pc().inventory, String(s.item)) >= int(s.qty)), String(g.words.text))
	check("the fire walked to", await _to_flag())
	m.hud.tutor["do"].pressed.emit()
	await _frames(4)
	await _press("Craft")
	await _shot("d170_24_pottage_craft")
	await _press("Cook pottage")
	check("ROW npe_steps_wait: the pottage on the fire isn't the step", _step() == "try:cooking" and _pc().action != null, "%s %s" % [_step(), _pc().action])
	check("ROW npe_pottage: cooked", await _leaves("try:cooking") and Inventory.count(_pc().inventory, "pottage") > 0, _step())

	# --- the rest of the tries ---
	await _look("d170_25_torch")
	await _do("Build", "tanding torch")
	spot = _open_ground()
	m._on_map_tapped(spot)
	await _frames(3)
	m._on_map_tapped(spot)
	await _frames(20)
	await _to_flag()
	await _do("Here", "tanding torch")
	check("the torch raised", await _leaves("try:construction"), _step())
	await _look("d170_26_melee")
	check("the yard walked to", await _to_flag())
	await _do("Here", "Drill")
	check("drilled", await _leaves("try:melee", 9000), _step())
	await _look("d170_27_hearth_sleep")
	await _to_flag()
	await _sleep()
	check("the second night is over", _title() == Dreaming.passes_words(m.world, defs), _title())
	check("ROW npe_purpose_once: nor does its last card say it was chosen there", not _sheet_text().contains("live for"), _sheet_text().left(300))
	await _shot("d170_28_night2_over")
	check("ROW npe_steps_wait: none of the second night's steps left its work under way", early == "", early)

	# --- the last card ---
	m.sheet.dismiss()
	await _frames(6)
	var dv = m._dream()
	dv._scene_i = dv._scenes.size() - 1   # (the Vision's own checks watch it through)
	dv.next_scene()
	await _frames(10)
	check("the dream fades", _title() == "The dream fades", _title())
	var pic = null
	for c in m.sheet.find_children("*", "TextureRect", true, false):
		if c.is_visible_in_tree() and c.size.y >= 150.0:
			pic = c
	check("ROW npe_fades_portrait: a large picture of the character", pic != null)
	if pic != null:
		var made: Texture2D = load("res://view/pictures.gd").dressed(real, defs, rpc, load("res://view/dress.gd").of(real, defs, rpc))
		var r: Rect2 = pic.get_global_rect()
		var words_end := 0.0
		for l in m.sheet._rows.find_children("*", "Label", true, false):
			if l.is_visible_in_tree() and String(l.text) != String(rpc.name):
				words_end = maxf(words_end, l.get_global_rect().end.y)
		check("ROW npe_fades_portrait: theirs, crisp, at a whole number of pixels", pic.texture == made and pic.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST and is_zero_approx(fmod(r.size.y, float(made.get_height()))), "%s of %s" % [r.size, made.get_size()])
		check("ROW npe_fades_portrait: clear of the words above it and Wake under it", r.position.y >= words_end and r.end.y < m.sheet.close_button.get_global_rect().position.y and r.position.x >= 0.0 and r.end.x <= PHONE_W, "%s, words to %.0f, Wake at %.0f" % [r, words_end, m.sheet.close_button.get_global_rect().position.y])
		check("...and nothing to scroll for", m.sheet._rows.size.y <= m.sheet._scroll.size.y + 1.0, "%.0f in %.0f" % [m.sheet._rows.size.y, m.sheet._scroll.size.y])
	await _shot("d170_29_fades")
	m.sheet.dismiss()
	await _frames(6)
	check("woken: the real world, with no flag of the dream's", m.world == real and not m._in_dream() and Flags.asked(real, defs).is_empty())
	check("nothing of the dream came with them", Inventory.count(rpc.inventory, "fur_hood") == 0 and Inventory.count(rpc.inventory, "pottage") == 0)


## The step's rabbit: tapped, its sheet's Hunt, and the fight let run.
func _rabbit(shot: String) -> bool:
	var was := int(m.world.dreaming.get("rabbits", 0))
	for tries in 40:
		if int(m.world.dreaming.get("rabbits", 0)) > was:
			break
		var r = Dreaming.nearest_rabbit(m.world, Dreaming.RABBIT_NEAR)
		if r == null or not _pc().combat.is_empty():
			m.hud.hold_button.button_pressed = true
			await _frames(30)
			continue
		m.hud.hold_button.button_pressed = false
		m._stop_time()
		if shot != "" and tries < 3:
			await _frames(20)
			await _look(shot)
			check("ROW npe_arrow_to_things: the rabbit has a flag", String(_flag().get("note", "")) == "Rabbit", "%s" % [_flag()])
			shot = ""
		m._open_animal(r)
		await _frames(4)
		if not await _press("Hunt"):
			m.sheet.close()
			continue
		for k in 1500:
			if int(m.world.dreaming.get("rabbits", 0)) > was or (_pc().combat.is_empty() and k > 30):
				break
			if not m.holding:
				m.hud.hold_button.button_pressed = true
			await process_frame
	m.hud.hold_button.button_pressed = false
	m._stop_time()
	_pc().combat = {}
	_pc().action = null
	m._refresh_hud()
	await _frames(6)
	if m.sheet.visible:
		m.sheet.close()
	m._refresh_hud()
	await _frames(4)
	return int(m.world.dreaming.get("rabbits", 0)) > was


func _nearest_folk():
	var best = null
	for e in m.world.living_people():
		if e.id == m.world.pc or e.pos == null or (e.action != null and String(e.action.type) == "sleep"):
			continue
		if best == null or (e.pos - _pc().pos).length() < (best.pos - _pc().pos).length():
			best = e
	return best


func _chat() -> void:
	for tries in 6:
		var o = _nearest_folk()
		await _walk(o.pos, 1)
		if m._command({"type": "ask", "of": o.id, "request": "chat"}) and _pc().action != null:
			m._begin()
			await _frames(4)
			return


## Somewhere near to stand a torch.
func _open_ground() -> Vector2i:
	for r in range(1, 5):
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				var p: Vector2i = _pc().pos + Vector2i(x, y)
				if p != _pc().pos and load("res://sim/systems/building.gd").placement_problem(m.world, m.defs, "standing_torch", p) == "":
					return p
	return _pc().pos


func _sleep() -> void:
	_pc().needs["rest"] = minf(float(_pc().needs.rest), 70.0)
	m.hud.tutor.rest.pressed.emit()
	await _frames(4)
	await _press("Sleep til rested")
	for k in 6000:
		if not m._sleeping and m._night.is_empty() and m.sheet.visible:
			break
		await process_frame
	await _frames(10)


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
