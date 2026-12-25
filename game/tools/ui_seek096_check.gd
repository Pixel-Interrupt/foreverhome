extends SceneTree
## 0.96: Seek a teacher on the real screen (sim/systems/seek.gd; view/main.gd `_open_band`, `_seek_targets`,
## `_seek_note`, `_band_sheet`): Talk → Band shows "Seek a teacher" counting the skills to seek; tapped, a
## row a skill (its icon and name, the walk, where the band goes first, heard of or asked); one tapped, the
## band's sheet names the search and says where; the player heading home leaves someone in charge even
## going alone; out and there, the note reads "The band is at <village>: <teacher> is teaching you
## <skill> (n of m hours)". Help's band page has it. tests/test_seek096.py runs it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_seek096_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Trip := preload("res://sim/systems/trip.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Places := preload("res://sim/systems/places.gd")
const Sim := preload("res://sim/sim.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Clock := preload("res://sim/core/clock.gd")
const Help := preload("res://view/help.gd")
const Rows := preload("res://tools/ui_rows065.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 30000:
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


func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text).begins_with(words) and b.is_visible_in_tree():
			return b
	return null


func _title() -> String:
	return m.sheet._title.text if m.sheet.visible else "(closed)"


func _texts() -> String:
	var out := PackedStringArray()
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			out.append(String(b.text))
	return ", ".join(out)


func _labels() -> String:
	var out := PackedStringArray()
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if l.is_visible_in_tree():
			out.append(String(l.text))
	return " | ".join(out)


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.sheet.visible:
		m.sheet.close()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = 1 << 40
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	pc.action = null
	var hr: int = Clock.hour(w.time)
	if hr < 8 or hr > 14:
		w.time += ((24 + 9 - hr) % 24) * Clock.HOUR - w.time % Clock.HOUR
	var home := Places.home_id(w, pc)
	Trouble.place_entity(w, home).ai["head"] = pc.id
	if Trip.band_of(w, pc) != null:
		m._command({"type": "trip_cancel"})
	await _frames(4)

	m._open_band()
	await _frames(4)
	var seek = _button("Seek a teacher")
	var ns: int = Trip.targets(w, defs, pc, "seek").size()
	check("Talk → Band has Seek a teacher, counting skills", seek != null and not seek.disabled and Rows.has_chip(seek, "realm", "%d %s" % [ns, "skill" if ns == 1 else "skills"], ""),
			"%s %s" % [_texts(), Rows.chips(seek) if seek != null else []])
	if seek == null:
		_finish()
		return
	seek.pressed.emit()
	await _frames(4)
	check("tapped: which skill", _title().begins_with("Seek a teacher"), _title())
	var tg: Dictionary = {}
	for t in Trip.targets(w, defs, pc, "seek"):
		if String(t.to) == "smithing":
			tg = t
	var row = _button("Smithing")
	check("a row a skill: its name, the walk, and the village first", row != null and Rows.chips(row).size() >= 2 and Rows.chips(row)[0][0] == "time"
			and Rows.chips(row).any(func(c): return String(c[0]) == "realm" and String(c[1]) == m._cap(String(tg.get("nm", "")))), "%s %s" % [_texts(), Rows.chips(row) if row != null else []])
	if row == null:
		_finish()
		return
	row.pressed.emit()
	await _frames(4)
	var g = Trip.band_of(w, pc)
	check("tapped: the search set, the band's sheet open", g != null and String(Trip.state(g).k) == "seek" and String(Trip.state(g).to) == "smithing" and _title() == "Your band", "%s %s" % [g, _title()])
	check("the sheet's head names the search", _button("Seek a teacher · ") != null, _texts())
	check("a note says what it is for and where", _labels().contains("For Smithing:"), _labels())
	check("heading home, going alone, someone is left in charge", _button("In charge:") != null, _texts())
	var setout = _button("Set out")
	check("Set out", setout != null and not setout.disabled, _texts())
	setout.pressed.emit()
	await _frames(4)
	var tr: Dictionary = Trip.state(g)
	check("out: someone minds home", int(tr.get("si", -1)) >= 0, "%s" % [tr])
	var hops := 0
	while String(tr.get("stage", "")) != "there" and hops < 6 and Trip.is_trip(g):
		pc.action = null
		pc.pos = Vector2i(int(tr.x), int(tr.y))
		Tiers.update(w, defs)
		Sim.run(w, defs, 60)
		hops += 1
	check("the band reached a teacher", String(tr.get("stage", "")) == "there" and w.entities.has(int(tr.get("tch", -1))), "%s" % [tr])
	var t = w.entities.get(int(tr.get("tch", -1)))
	if t == null:
		_finish()
		return
	pc.learning["smithing"] = 12.0
	m._open_band()
	await _frames(4)
	var need := roundi(float(defs.get_def("skills", "smithing").teaching_hours_to_unlock))
	var want := "The band is at %s: %s is teaching you Smithing (12 of %d hours)." % [m._cap(String(tr.nm)), t.name, need]
	check("there: the note says who is teaching and how far along", _labels().contains(want), "%s / wanted %s" % [_labels(), want])
	var page := Help.text("bands", defs)
	check("Help's band page has Seek a teacher", page.contains("[b]Seek a teacher[/b]") and page.contains("lore"), page.substr(0, 200))
	_finish()


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
