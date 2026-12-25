extends SceneTree
## 0.68: the Arena playtest's second round on the real screen, headless.
##  - the setup: each person's row shows their stance as two pictures (intent, method); a tap on the
##    row opens their stance for the match (it no longer flips the switch: the switch alone puts
##    them in or out); intents all offered, methods only those they can fight with; a choice is
##    shown on the row, used by their copy in the match, kept for the next, and never touches the
##    real person
##  - the zoom: set once as the match opens (wide enough for both sides) and never again by itself,
##    over many rounds with no touch; Zoom steps closer, normal, and back to the opening view
##  - a person's sheet: healing and warding given and received, as icons and numbers
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_arena068_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Codec := preload("res://sim/save/codec.gd")
const Arena := preload("res://sim/systems/arena.gd")
const ArenaView := preload("res://view/arena_view.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Combat := preload("res://sim/systems/combat.gd")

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
	i = args.find("--world-dir")
	var wd := String(args[i + 1]) if i >= 0 and i + 1 < args.size() else OS.get_user_data_dir()
	var log_dir := wd.path_join("arena_log_check068")
	DirAccess.make_dir_recursive_absolute(log_dir)
	ArenaView.log_dir = log_dir
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 200000:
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
		if String(b.text).begins_with(start) and b.is_visible_in_tree():
			return b
	return null


func _stats(b: Control) -> Array:
	var out := []
	for c in b.find_children("*", "HBoxContainer", true, false):
		if c.has_meta("stat"):
			out.append(String(c.get_meta("stat")))
	return out


func _form(w) -> String:
	var d := Codec.to_dict(w, m.defs, "check")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true)


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	var real = m.world
	var defs = m.defs
	var pc = real.pc_entity()
	await _frames(2)
	var before := _form(real)
	ArenaView.last.stances = {}
	m.arena.open_setup()
	await _frames(6)
	var rows: Array = _buttons().filter(func(b): return b.has_meta("stance_of"))
	var fighters: Array = Arena.fighters(real, defs)
	check("setup: a row for each who can fight (%d)" % fighters.size(), rows.size() == fighters.size(), "%d rows" % rows.size())
	var pictured := rows.all(func(b): return _stats(b).any(func(s): return s.begins_with("intent_")) and _stats(b).any(func(s): return s.begins_with("method_")))
	check("setup: each row shows their stance as two pictures (intent, method)", pictured, str(rows.map(func(b): return _stats(b))))
	await _shot("arena068_setup")
	# someone else's row: a tap opens their stance, the switch stays as it was
	var other = null
	for e in fighters:
		if e != pc:
			other = e
			break
	if other == null:
		check("someone besides you to choose for", false, "")
		_finish()
		return
	var oid: int = other.id
	var row: Button = rows.filter(func(b): return int(b.get_meta("stance_of")) == oid)[0]
	var sw: Button = ArenaView._switch_of(row)
	var was_on: bool = sw.button_pressed
	var side_was: Array = ArenaView.last.side.duplicate()
	row.pressed.emit()
	await _frames(4)
	check("a tap on a name opens their stance for the match", String(m.sheet._title.text) == "Arena · %s" % other.name, m.sheet._title.text)
	check("...and leaves them in or out as they were", ArenaView.last.side == side_was and (not is_instance_valid(sw) or sw.button_pressed == was_on), "%s → %s" % [side_was, ArenaView.last.side])
	var intents: Array = _buttons().filter(func(b): return b.has_meta("intent")).map(func(b): return String(b.get_meta("intent")))
	var methods: Array = _buttons().filter(func(b): return b.has_meta("method")).map(func(b): return String(b.get_meta("method")))
	check("every intent offered (%s)" % ", ".join(intents), intents.size() == defs.listed("intents").size(), str(intents))
	var can: Array = defs.listed("methods").filter(func(mm): return Arena.usable(defs, other, mm))
	check("only the ways they can fight (%s)" % ", ".join(methods), methods == can, "%s, can %s" % [methods, can])
	await _shot("arena068_stance")
	# choose: Protect, and a method other than their own if they have one
	var own: Dictionary = other.stance.duplicate()
	var want_m: String = String(own.method)
	for mm in can:
		if mm != String(own.method):
			want_m = mm
	var ib: Button = _buttons().filter(func(b): return b.has_meta("intent") and String(b.get_meta("intent")) == "protect")[0]
	ib.pressed.emit()
	await _frames(3)
	var mb: Button = _buttons().filter(func(b): return b.has_meta("method") and String(b.get_meta("method")) == want_m)[0]
	mb.pressed.emit()
	await _frames(3)
	var chosen: Dictionary = ArenaView.last.stances.get(oid, {})
	check("a choice is kept (protect · %s)" % want_m, String(chosen.get("intent", "")) == "protect" and String(chosen.get("method", "")) == want_m, str(chosen))
	check("...and the real person keeps their own", other.stance == own, "%s" % [other.stance])
	m.sheet.dismiss()   # (0.69.1: Back, under the sheet)
	await _frames(4)
	var row2: Button = _buttons().filter(func(b): return b.has_meta("stance_of") and int(b.get_meta("stance_of")) == oid)[0]
	check("the row shows the choice", _stats(row2).has("intent_protect") and _stats(row2).has("method_" + want_m), str(_stats(row2)))
	await _shot("arena068_setup_chosen")
	# the match: the copy fights so; the zoom set once
	ArenaView.last.ground = "field"
	ArenaView.last.foe = "band"
	if not ArenaView.last.side.has(oid):
		ArenaView.last.side.append(oid)
	m.arena.start()
	await _frames(3)
	var a = m.world
	var copy = null
	for id in a.arena.sides.you:
		if int(a.arena.real.get(int(id), -1)) == oid:
			copy = a.entities[int(id)]
	check("in the match their copy fights as chosen", copy != null and String(copy.stance.intent) in ["protect", "flee"] and String(copy.stance.method) == want_m,
			"%s" % [copy.stance if copy != null else "no copy"])
	var mv = m.map_view
	var cam: Camera2D = mv._camera
	var z0: float = cam.zoom.x
	var small: bool = mv.get_viewport_rect().size.x < 600.0   # (a phone's width: the closest zoom can't show both sides; headless is wider)
	check("the match opens zoomed out to fit both sides (x%.2f)" % z0, (z0 < 2.0 - 1e-3 or not small) and absf(mv.fit_zoom - z0) < 1e-4 and not mv.auto_zoom, "zoom %.2f fit %.2f" % [z0, mv.fit_zoom])
	await _shot("arena068_match_open")
	var t0: int = a.time
	var zooms := {}
	for k in 1500:
		await process_frame
		zooms[snappedf(cam.zoom.x, 0.0001)] = true
		if m.arena.done:
			break
	var rounds: int = (a.time - t0) / int(defs.config.combat.round_seconds)
	check("over %d rounds with no touch, the zoom never moved" % rounds, zooms.size() == 1 and rounds >= 12, "zooms seen %s over %d rounds" % [zooms.keys(), rounds])
	await _shot("arena068_match_later")
	if not m.arena.done:
		m.map_view.cycle_zoom()
		var z1: float = cam.zoom.x
		m.map_view.cycle_zoom()
		var z2: float = cam.zoom.x
		m.map_view.cycle_zoom()
		var z3: float = cam.zoom.x
		check("Zoom: closer, normal, then the opening view again (x%.2f, x%.2f, x%.2f)" % [z1, z2, z3], absf(z1 - 2.0) < 1e-3 and absf(z2 - 1.0) < 1e-3 and absf(z3 - z0) < 1e-3, "")
		m.map_view.cycle_zoom()
		var zc: float = cam.zoom.x
		for k in 60:
			await process_frame
		check("...and the player's zoom stays where they put it", absf(cam.zoom.x - zc) < 1e-4, "%.2f → %.2f" % [zc, cam.zoom.x])
		a.arena["ended"] = "time"
		m.arena.finish()
	await _frames(6)
	# a person's sheet: healing and warding given and received (the result made so)
	var res: Dictionary = m.arena.result
	if not res.get("people", []).is_empty():
		var p: Dictionary = res.people[0]
		p["healed"] = 7
		p["warded"] = 4
		p["heal_got"] = 3
		p["ward_got"] = 2
		m.arena.open_person(int(p.id))
		await _frames(4)
		var lines: Array = m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(c): return c.has_meta("stat") and not _going(c))
		var said := lines.map(func(c): return "%s:%s" % [c.get_meta("stat"), c.get_meta("chip")])
		var labels: Array = m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree()).map(func(l): return String(l.text).to_lower())
		check("a person's sheet: healing and warding given and received, as icons and numbers",
				said.count("heal:7") >= 1 and said.count("ward:4") >= 1 and said.has("heal:3") and said.has("ward:2") and labels.has("gave") and labels.has("received"), "%s / %s" % [said, labels])
		await _shot("arena068_person")
	m.arena.leave()
	await _frames(4)
	check("Leave: the real world exactly as it was (stances untouched)", m.world == real and _form(real) == before, "")
	# the choice is kept for the next visit
	m.arena.open_setup()
	await _frames(4)
	var row3: Array = _buttons().filter(func(b): return b.has_meta("stance_of") and int(b.get_meta("stance_of")) == oid)
	check("the choice is remembered for the next match", not row3.is_empty() and _stats(row3[0]).has("intent_protect"), "")
	m.sheet.close()
	_finish()
