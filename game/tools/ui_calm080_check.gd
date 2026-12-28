extends SceneTree
## 0.80 on the real screen (411 x 888; designer: "Orrin is really sad for some reason and I can't
## figure out how to find out why in the UI ... or how to 'calm him down' which I'm told is an
## option but there's no button for it", and "I'm 'coughin' should be coughing"):
##   1. Talk on a housemate shows their mood with what's weighing on it (a sickness among it).
##   2. In a bad spell, a "Cast calm on <them>" row; a tap casts it and they are calmed.
##   3. Not knowing the calming, a word on how a bad spell is eased instead.
##   4. The player's own Mood sheet lists their sickness among what's weighing.
##   5. Sick and hurt, the body chip reads "HP n" beside the sickness's word, whole (not clipped).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_calm080_check.gd -- --world-dir /abs/dir --no-new-world

const Breaks := preload("res://sim/systems/breaks.gd")
const Places := preload("res://sim/systems/places.gd")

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


func _text_of(top) -> String:
	var out := PackedStringArray()
	var stack: Array = [top]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if (nd is Label or nd is Button or nd is RichTextLabel) and nd.is_visible_in_tree():
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " | ".join(out)


func _button(top, begins: String) -> Button:
	var stack: Array = [top]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Button and nd.is_visible_in_tree() and String(nd.text).begins_with(begins):
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _fill(defs, e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0


func _run() -> void:
	var w = m.world
	var defs = m.defs
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(2)
	if m.season_card.visible:
		m.season_card.hide()
	var pc = w.pc_entity()
	_fill(defs, pc)
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	# a housemate (the player's home), else anyone of the bubble made one for the check
	var mate = null
	var home := Places.home_id(w, pc)
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != pc.id and o.tier == 1 and home != "" and Places.home_id(w, o) == home:
			mate = o
			break
	if mate == null:
		check("a housemate to talk to", false, "none in the bubble at %s" % home)
		_end()
		return
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if w.map.walkable(pc.pos + d) and w.structure_at(pc.pos + d) == null:
			mate.pos = pc.pos + d
			break
	mate.action = null
	_fill(defs, mate)
	var sick_id := ""
	for did in defs.ids("diseases"):
		sick_id = did
		break
	mate.conditions = [{"id": sick_id, "since": w.time, "stage": 0, "stage_since": w.time, "treated": false}]
	Breaks.start(w, defs, mate, 0.0)

	# --- 1 and 3: their mood and why; not knowing the calming, how it's eased ---
	pc.spells.erase("calm")
	m._open_talk(mate, "about")   # (1.3, talk_sheet_redo: mood and calming are on the About tab)
	await _frames(3)
	var t := _text_of(m.sheet)
	var sick_word := String(defs.get_def("diseases", sick_id).stages[0].get("label", "")).capitalize()
	check("1: a housemate's mood is on their Talk sheet", t.contains("Mood"), t.left(300))
	check("1: what's weighing names their sickness", sick_word != "" and t.contains(sick_word), "%s not in %s" % [sick_word, t.left(400)])
	check("3: not knowing the calming, how a bad spell is eased", t.contains("A calming would ease a bad spell"), t.left(400))
	check("3: no calming row without the spell", _button(m.sheet, "Cast calm on") == null)
	m.sheet.close()
	await _frames(2)

	# --- 2: knowing it, a row that casts it ---
	pc.spells.append("calm")
	m._open_talk(mate, "about")   # (1.3, talk_sheet_redo: mood and calming are on the About tab)
	await _frames(3)
	var b := _button(m.sheet, "Cast calm on %s" % mate.name)
	check("2: a Cast calm row on someone in a bad spell", b != null and not b.disabled, _text_of(m.sheet).left(400))
	if b != null:
		b.pressed.emit()
		await _frames(4)
		check("2: a tap calms them", mate.moodlets.any(func(x): return String(x.why) == "calmed"), "%s" % [mate.moodlets])
	m.sheet.close()
	await _frames(2)

	# --- 4: your own Mood sheet lists your sickness ---
	pc.conditions = [{"id": sick_id, "since": w.time, "stage": 0, "stage_since": w.time, "treated": true}]
	m._open_mood()
	await _frames(3)
	t = _text_of(m.sheet)
	check("4: your Mood sheet lists your sickness", t.contains(sick_word), t.left(400))
	m.sheet.close()
	await _frames(2)

	# --- 5: sick and hurt, the chip reads "HP n" and the word whole ---
	pc.hp = maxi(1, pc.hp_max - 2)
	m._refresh_hud()
	await _frames(6)
	var chip = m.hud._chips.get("_body")
	if chip == null:
		check("5: the body chip", false, "no _chips[_body] on the hud")
	else:
		var nm := String(chip.name.text)
		var st: Label = chip.state
		var font: Font = st.get_theme_font("font")
		var size: int = st.get_theme_font_size("font_size")
		var need_w: float = font.get_string_size(st.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		check("5: sick, the chip says HP without the most", nm == "HP %d" % pc.hp, nm)
		check("5: the sickness's word fits whole", st.text == sick_word and need_w <= st.size.x + 0.5, "%s: %.0f wide in %.0f" % [st.text, need_w, st.size.x])
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
