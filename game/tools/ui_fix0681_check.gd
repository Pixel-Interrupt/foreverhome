extends SceneTree
## 0.68.1 on the real screen, headless:
##  - rest's trend arrow is solid: rest falling about as slowly as it does by day always shows its
##    arrow (it came and went at the line), while other needs keep the line
##  - the Arena's stance sheet lists what the household's armoury holds, the best-fitting chosen, and
##    a tap swaps it; the setup row counts what they draw; the real armoury is untouched
##  - after a match a person's sheet has their blow-by-blow, line by line, with the match's time
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_fix0681_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Arena := preload("res://sim/systems/arena.gd")
const ArenaView := preload("res://view/arena_view.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Main := preload("res://view/main.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--world-dir")
	var wd := String(args[i + 1]) if i >= 0 and i + 1 < args.size() else OS.get_user_data_dir()
	var log_dir := wd.path_join("arena_log_check0681")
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


func _going(c: Node) -> bool:
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not _going(b))


func _texts() -> Array:
	return m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return not _going(l)).map(func(l): return String(l.text))


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(2)
	# --- rest's arrow: solid ---
	var hist := []
	for k in 8:   # rest falling 1.33 an hour (by day), sampled every two minutes
		hist.append([k * 120, 80.0 - 1.33 * k * 120 / 3600.0])
	var now := 8 * 120
	var lvl := 80.0 - 1.33 * now / 3600.0
	check("rest falling slowly shows its arrow (it used to come and go)", Main.TREND_STEADY.has("rest") and Main._trend_of(hist, now, lvl, 0.0) == -1, "%d" % Main._trend_of(hist, now, lvl, 0.0))
	check("...other needs keep the line (no arrow at that pace)", Main._trend_of(hist, now, lvl) == 0, "%d" % Main._trend_of(hist, now, lvl))
	# --- the armoury in the Arena ---
	var real = m.world
	var defs = m.defs
	var pc = real.pc_entity()
	var home: Rect2i = Places.home_area(real, pc)
	var arm: Dictionary = {}
	for y in range(home.position.y, home.end.y - 2):
		for x in range(home.position.x, home.end.x - 2):
			var ok := true
			for dy in range(-1, 3):
				for dx in range(-1, 3):
					var p := Vector2i(x + dx, y + dy)
					if not real.map.walkable(p) or real.structure_at(p) != null:
						ok = false
			if ok and arm.is_empty():
				arm = real.add_structure(defs, "armoury", Vector2i(x, y))
	if arm.is_empty():
		check("an armoury at home", false, "")
		_finish()
		return
	Inventory.add(arm.storage, "iron_cap", 2)
	real.ledger_change("iron_cap", 2)
	Inventory.add(arm.storage, "longbow", 1)
	real.ledger_change("longbow", 1)
	var other = null
	for e in Arena.fighters(real, defs):
		if e != pc and Inventory.count(e.inventory, "iron_cap") == 0:
			other = e
			break
	if other == null:
		check("someone to fight beside you", false, "")
		_finish()
		return
	if not ArenaView.last.side.has(other.id):
		ArenaView.last.side.append(other.id)
	ArenaView.last["draws"] = {}
	m.arena.open_stance_for(other.id)
	await _frames(4)
	var rows: Array = _buttons().filter(func(b): return b.has_meta("draw"))
	var items: Array = rows.map(func(b): return String(b.get_meta("draw")))
	check("their sheet lists the armoury's arms (%s)" % ", ".join(items), items.has("iron_cap") and items.has("longbow"), str(items))
	var mine: Array = m.arena.draws_of(real, defs, other.id)
	check("the best-fitting is offered: an iron cap (%s)" % [mine], mine.any(func(p): return String(p[0]) == "iron_cap"), "")
	var cap_row: Button = rows.filter(func(b): return String(b.get_meta("draw")) == "iron_cap")[0]
	cap_row.pressed.emit()
	await _frames(3)
	mine = m.arena.draws_of(real, defs, other.id)
	check("a tap puts it back", not mine.any(func(p): return String(p[0]) == "iron_cap"), str(mine))
	var again: Array = _buttons().filter(func(b): return b.has_meta("draw") and String(b.get_meta("draw")) == "iron_cap")
	if not again.is_empty():
		again[0].pressed.emit()
		await _frames(3)
	mine = m.arena.draws_of(real, defs, other.id)
	check("...and another takes it up again", mine.any(func(p): return String(p[0]) == "iron_cap"), str(mine))
	m.arena.open_setup()
	await _frames(4)
	var row: Array = _buttons().filter(func(b): return b.has_meta("stance_of") and int(b.get_meta("stance_of")) == other.id)
	var said: Array = row[0].find_children("*", "Label", true, false).map(func(l): return String(l.text)) if not row.is_empty() else []
	# 0.72 (playtest: "The '+1 armoury' text in the arena setup isn't visible as it goes under the
	# toggle, probably just remove that"): the row no longer counts it (their stance sheet lists it)
	check("the setup row has no armoury count (it went under the switch)", not row.is_empty() and not said.any(func(t): return t.contains("armoury")), str(said))
	# the match
	ArenaView.last.ground = "field"
	ArenaView.last.foe = "band"
	m.arena.start()
	await _frames(3)
	var a = m.world
	var copy = null
	for id in a.arena.sides.you:
		if int(a.arena.real.get(int(id), -1)) == other.id:
			copy = a.entities[int(id)]
	check("their copy carries the cap", copy != null and Inventory.count(copy.inventory, "iron_cap") >= 1, "")
	check("...and the real armoury keeps its own", Inventory.count(arm.storage, "iron_cap") == 2 and Inventory.count(other.inventory, "iron_cap") == 0, "")
	for k in 3000:
		await process_frame
		if m.arena.done:
			break
	if not m.arena.done:
		a.arena["ended"] = "time"
		m.arena.finish()
	await _frames(6)
	var who := -1
	for p in m.arena.result.get("people", []):
		if Arena.lines_for(a, defs, int(p.id)).size() > 0:
			who = int(p.id)
			break
	check("someone did something in the match", who >= 0, "")
	if who >= 0:
		m.arena.open_person(who)
		await _frames(4)
		var fold: Array = _buttons().filter(func(b): return String(b.text).to_lower().contains("blow by blow"))
		var lines: Array = Arena.lines_for(a, defs, who)
		var texts := _texts()
		var first := "%s  %s" % [lines[0][0], lines[0][1]]
		check("a person's sheet: the blow by blow (%d lines; \"%s\")" % [lines.size(), first], not fold.is_empty() and texts.has(first), str(texts.slice(0, 12)))
	m.arena.leave()
	await _frames(4)
	m.sheet.close()
	_finish()
