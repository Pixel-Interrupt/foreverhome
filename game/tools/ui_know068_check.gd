extends SceneTree
## 0.68: knowing how, on the real screen (sim/systems/knowledge.gd).
##  - Do → Craft: a recipe not known (a longbow, with crafting enough and the makings carried) is
##    folded under "Don't know how yet", greyed, its red line saying how it's learned; a default (a
##    club) is ready; known, the longbow is ready too
##  - Do → Build: a plan not known (the stone house) isn't listed (0.40, kept); learned, it is. Was: with how
##    it's learned; the hut is not
##  - Skills → Recipes marks what isn't known ("not known yet")
##  - Talk to a friend who knows recipes: "Ask how to make (n)" folds them, each "Ask how to make …"
##  - Help → Teaching and learning says what knowing is; the history's line for a recipe learned
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_know068_check.gd -- --world-dir /abs/dir
## `--shots /abs/dir` (under xvfb-run at 411x888): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Social := preload("res://sim/systems/social.gd")
const Help := preload("res://view/help.gd")
const EventText := preload("res://view/event_text.gd")
const RowsCheck := preload("res://tools/ui_rows065.gd")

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
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b))


func _button(start: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start):
			return b
	return null


func _folds() -> Array:
	return _buttons().filter(func(b): return b.has_meta("fold")).map(func(b): return String(b.text).strip_edges())


func _open_fold(word: String) -> void:
	for b in _buttons():
		if b.has_meta("fold") and not bool(b.get_meta("fold_open", false)) and String(b.text).contains(word):
			b.pressed.emit()


func _text() -> String:
	var labels: Array = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree())
	var words: Array = labels.map(func(l): return String(l.text))
	for b in _buttons():
		words.append(String(b.text))
	return " | ".join(words)


func _give(item: String, qty: int) -> void:
	Inventory.add(m.world.pc_entity().inventory, item, qty)
	m.world.ledger_change(item, qty)


func _run() -> void:
	await _frames(10)
	if is_instance_valid(m.title):
		m.title.queue_free()   # (the title, behind the sheets in the pictures)
	var w = m.world
	var pc = w.pc_entity()
	m._stop_time()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
	for k in pc.needs:
		pc.needs[k] = 90.0
	pc.skills["crafting"] = 12.0
	pc.ai.erase("recipes")
	_give("poles", 6)
	_give("hide", 4)

	# --- Craft ---
	m._open_craft()
	await _frames(3)
	var folds := _folds()
	check("Craft folds what isn't known under Don't know how yet", folds.any(func(f): return f.begins_with("Don't know how yet")), str(folds))
	_open_fold("Don't know how yet")
	await _frames(8)
	var bow := _button("Craft longbow")
	check("the longbow is there", bow != null, _text().left(400))
	if bow != null:
		check("in that fold", RowsCheck.fold_of(m.sheet, bow).begins_with("Don't know how yet"), RowsCheck.fold_of(m.sheet, bow))
		check("greyed", bow.disabled)
		check("saying how it's learned", _text().contains("Not known yet: a teacher, a written plan or taking one apart"), _text().left(600))
	var club := _button("Craft club")
	check("a club is anyone's, ready", club != null and not club.disabled and RowsCheck.fold_of(m.sheet, club) == "", _text().left(300))
	if bow != null:
		m.sheet._scroll.ensure_control_visible(bow)
	await _shot("craft_unknown")
	Knowledge.learn(w, m.defs, pc, "process:make_longbow", "taught")
	m._open_craft()
	await _frames(3)
	bow = _button("Craft longbow")
	check("known, the longbow is ready", bow != null and not bow.disabled and not RowsCheck.fold_of(m.sheet, bow).begins_with("Don't know"), str(_folds()))

	# --- Build ---
	pc.skills["construction"] = 20.0
	m._open_build_list()
	await _frames(3)
	var unknown_sid := ""   # (the first planned building the player doesn't know: a fresh world's stone house)
	for sid in m.defs.listed("structures"):
		var sd: Dictionary = m.defs.get_def("structures", sid)
		if bool(sd.get("build", {}).get("plan", false)) and not sd.has("bridge") and not Knowledge.knows(w, m.defs, pc, "structure:" + sid):
			unknown_sid = sid
			break
	for f in _folds():
		_open_fold(f.get_slice(" (", 0))
	await _frames(3)
	var house := _button(String(m.defs.get_def("structures", unknown_sid).get("label", "?"))) if unknown_sid != "" else null
	# 0.40 (playtest: "make me go exploring"), kept in 0.68 (playtest: "hidden"): a building whose
	# plan isn't known isn't listed at all
	check("an unknown building isn't listed", unknown_sid == "" or house == null, "%s: %s" % [unknown_sid, _folds()])
	var hut := _button("Hut")
	check("the hut is anyone's", hut != null and not RowsCheck.fold_of(m.sheet, hut).begins_with("Don't know"), str(_folds()))
	if unknown_sid != "":
		Knowledge.learn(w, m.defs, pc, "structure:" + unknown_sid, "taught")
		m._open_build_list()
		await _frames(3)
		for f in _folds():
			_open_fold(f.get_slice(" (", 0))
		await _frames(3)
		house = _button(String(m.defs.get_def("structures", unknown_sid).get("label", "?")))
		check("learned, it is listed", house != null, str(_folds()))
		if house != null:
			m.sheet._scroll.ensure_control_visible(house)
	await _shot("build_unknown")

	# --- Recipes ---
	m._open_recipes()
	await _frames(3)
	for f in _folds():
		_open_fold(f.get_slice(" (", 0))
	await _frames(3)
	m._open_recipes()   # (the folds remember being open: the sheet drawn at its height)
	await _frames(3)
	for b in _buttons():
		if String(b.text).contains("not known yet"):
			m.sheet._scroll.ensure_control_visible(b)
			break
	var t := _text()
	check("Recipes marks what isn't known", t.contains("not known yet") and t.contains("Grey: not known yet"), t.left(300))
	await _shot("recipes")

	# --- Talk: ask how to make ---
	var orrin = null
	for id in w.entity_ids():
		if w.entities[id].name == "Orrin" and w.entities[id].alive:
			orrin = w.entities[id]
	if orrin != null:
		Social.form(w, "friend", pc.id, orrin.id)
		Social.shift(w, orrin.id, pc.id, 90.0)
		pc.pos = orrin.pos + Vector2i(1, 0)
		m._open_talk(orrin)
		await _frames(3)
		var tf := _folds()
		check("a friend's recipes fold under Ask how to make", tf.any(func(f): return f.begins_with("Ask how to make")), str(tf))
		_open_fold("Ask how to make")
		await _frames(3)
		check("each one asked for", _buttons().any(func(b): return String(b.text).begins_with("Ask how to make ")), _text().left(400))
		var first := _button("Ask how to make ")
		if first != null:
			m.sheet._scroll.ensure_control_visible(first)
		await _shot("talk_recipes")

	# --- words ---
	var help: String = Help.text("teaching", m.defs)
	check("Help says what knowing is", help.contains("Knowing how") and help.contains("Don't know how yet") and not help.contains("0.68"), help.left(200))
	# (0.68: the longbow's line, not the last one: the building learned after it is the last)
	var ev = w.events.filter(func(e): return e.kind == "learned_recipe" and String(e.data.get("key", "")) == "process:make_longbow")
	check("the history's line", not ev.is_empty() and EventText.sentence(ev[-1], w, m.defs).contains("how to make a longbow"), EventText.sentence(ev[-1], w, m.defs) if not ev.is_empty() else "none")
	var bev = w.events.filter(func(e): return e.kind == "learned_recipe" and String(e.data.get("key", "")).begins_with("structure:"))
	var bline: String = EventText.sentence(bev[-1], w, m.defs) if not bev.is_empty() else ""
	check("a building's line, with nobody to name, names nobody", unknown_sid == "" or (bline.contains("is built") and not bline.contains("someone")), bline)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
