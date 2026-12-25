extends SceneTree
## The chore board (0.38 playtest, view/chores.gd): what wants doing at a home, and who did
## it last. tests/test_chores.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Chores := preload("res://view/chores.gd")
const Commands := preload("res://sim/core/commands.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["the_board_lists_the_homes_chores", "who_did_it_comes_from_the_log", "a_field_has_its_own_line",
			"a_village_says_it_keeps_its_last_animal"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.time = 2 * Clock.DAY + 10 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	return w


func _texts(rows: Array) -> String:
	return "\n".join(rows.map(func(r): return "%s %s" % [r[0], r[1]]))


func the_board_lists_the_homes_chores() -> String:
	var w := _world()
	var t := _texts(Chores.rows(w, defs, "brackenford"))
	for want in ["head Now", "goats"]:   # 0.43: Now and Later, chores only (stores and food days are on the hut's own sheet)
		if not want in t:
			return "Brackenford's board should have %s:\n%s" % [want, t]
	return "" if not Chores.rows(w, defs, "homestead").is_empty() else "the homestead has a board"


func who_did_it_comes_from_the_log() -> String:
	var w := _world()
	var bree = null
	for id in w.entity_ids():
		if w.entities[id].name == "Bree":
			bree = w.entities[id]
	w.record("made", [bree.id], {"process": "milk_goat", "made": {"milk": 2}})
	for a in Livestock.owned(w, "brackenford"):   # all milked: the next milking is Later, with who did it last
		if a.animal == "goat":
			a.ai["yielded_day"] = Clock.day(w.time)
	w.time += 3 * Clock.HOUR
	var t := _texts(Chores.rows(w, defs, "brackenford"))
	return "" if "Bree, 3 hours ago" in t else "the board names who milked the goats:\n%s" % t


func a_field_has_its_own_line() -> String:
	var w := _world()
	var f := w.add_structure(defs, "field", Vector2i(44, 132))
	var line: Array = Chores.field_line(w, defs, f)
	return "" if String(line[1]).contains("bare") or String(line[1]).contains("field") or String(line[1]).contains("Field") else "a field's line: %s" % [line]


func a_village_says_it_keeps_its_last_animal() -> String:
	var w := _world()
	var orrin = null
	for id in w.entity_ids():
		if w.entities[id].name == "Orrin":
			orrin = w.entities[id]
	# Brackenford keeps its last goat: down to one, the row says why.
	var goats: Array = Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "goat")
	for i in range(1, goats.size()):
		Needs.die(w, defs, goats[i]) if goats[i].kind == "person" else null
		goats[i].alive = false
	var pc := w.pc_entity()
	pc.pos = orrin.pos + Vector2i(1, 0)
	var rows := Requests.options(w, defs, pc, orrin).filter(func(o): return String(o[0]) == "buy_animal:goat")
	if rows.is_empty() or not String(rows[0][2]).contains("won't sell"):
		return "a greyed row with the reason: %s" % [rows]
	return ""
