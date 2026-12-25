extends SceneTree
## 0.96: Prospect on the real screen (sim/systems/prospect.gd; view/main.gd `_open_band`, `_trip_icon`):
## Talk → Band shows "Prospect" with its icon, greyed in the red fold while the player carries no ore
## tale; told one, it counts "1 place", and tapped it lists the tale by where it is with the walk; a row
## tapped sets the band. Help's exploring page tells of prospectors. tests/test_ore096.py runs it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_ore096_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Trip := preload("res://sim/systems/trip.gd")
const Tales := preload("res://sim/systems/tales.gd")
const News := preload("res://sim/systems/news.gd")
const Prospect := preload("res://sim/systems/prospect.gd")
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


func _texts() -> String:
	var out := PackedStringArray()
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			out.append(String(b.text))
	return ", ".join(out)


func _has_icon(b) -> bool:
	if b == null:
		return false
	if b is Button and b.icon != null:
		return true
	for t in b.find_children("*", "TextureRect", true, false):
		if t.texture != null:
			return true
	return false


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
	if Trip.band_of(w, pc) != null:
		m._command({"type": "trip_cancel"})
	pc.ai["news"] = pc.ai.get("news", []).filter(func(it): return String(it.get("k", "")) != "ore")
	await _frames(4)

	m._open_band()
	await _frames(4)
	check("no tale carried: Prospect is not among what can be done", _button("Prospect") == null, _texts())
	Rows.open_fold(m.sheet, "Can't do")
	await _frames(4)
	var b = _button("Prospect")
	check("...it is in the red fold, greyed, with its icon", b != null and b.disabled and _has_icon(b) and Rows.fold_of(m.sheet, b).begins_with("Can't do"), _texts())
	var dep: Vector2i = Tales.deposits(w, defs)[0]
	News.learn(w, pc, {"k": "ore", "p": News._nearest_place(w, dep), "t": w.time, "x": dep.x, "y": dep.y})
	m._open_band()
	await _frames(4)
	b = _button("Prospect")
	check("told a tale: one place", b != null and not b.disabled and Rows.has_chip(b, "realm", "1 place", ""), "%s %s" % [_texts(), Rows.chips(b) if b != null else []])
	if b == null:
		_finish()
		return
	b.pressed.emit()
	await _frames(4)
	var rows := Trip.targets(w, defs, pc, "prospect")
	var row = _button(m._cap(String(rows[0].nm))) if not rows.is_empty() else null
	check("tapped: the tale by where it is, the walk, an icon", row != null and Rows.chips(row).size() >= 1 and Rows.chips(row)[0][0] == "time" and _has_icon(row),
			"%s %s" % [_texts(), Rows.chips(row) if row != null else []])
	if row == null:
		_finish()
		return
	row.pressed.emit()
	await _frames(4)
	var g = Trip.band_of(w, pc)
	check("tapped: the band set to prospect", g != null and String(Trip.state(g).k) == "prospect" and String(Trip.state(g).to) == String(rows[0].to), "%s" % [Trip.state(g) if g != null else {}])
	var page := Help.text("exploring", defs)
	check("Help tells of prospectors", page.contains("[b]Prospectors.[/b]") and page.contains("Talk → Band → Prospect"), page.substr(0, 200))
	_finish()


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
