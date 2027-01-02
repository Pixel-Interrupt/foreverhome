extends SceneTree
## 0.95 (the designer's decisions of 2026-12-19) on the real screen:
##  1. a parry floats "Parried" over the one who turned it, a riposte "Riposte -n" over the one struck,
##     a shot taken on a shield "Blocked"; the event lines say so;
##  2. a shield cracked by a shot is its own red toast ("Your shield broke.");
##  3. for a follower of the Green on ground worked bare, Do's gathering row carries a red "Bare" chip
##     (and not for a follower of another god);
##  4. the Anvil's warning is toasted: "Your promise to ... lapses in 4 hours: a broken word is the Anvil's taboo."
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_combat095_check.gd -- --world-dir /abs/dir --no-new-world --made-map

const Gods := preload("res://sim/systems/gods.gd")
const Land := preload("res://sim/systems/land.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const EventText := preload("res://view/event_text.gd")
const Palette := preload("res://view/palette.gd")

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
	if n > 60000:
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


func _toasts() -> String:
	return " | ".join(m.hud.history.map(func(h): return String(h.text)))


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet.find_children("*", "Label", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			bits.append("[%s]" % b.text)
	return " | ".join(bits)


func _someone(w, pc):
	var best = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.id != pc.id and e.pos != null and (best == null or Vector2(e.pos - pc.pos).length() < Vector2(best.pos - pc.pos).length()):
			best = e
	return best


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	m._announce_events()
	await _floats(w, defs, pc)
	await _shield_broke(w, defs, pc)
	await _green(w, defs, pc)
	await _anvil(w, defs, pc)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _floats(w, defs, pc) -> void:
	var o = _someone(w, pc)
	o.pos = pc.pos + Vector2i(1, 0)
	m.map_view.refresh()
	await _frames(2)
	m.map_view.floated.clear()
	w.record("attacked", [o.id, pc.id], {"target": pc.id, "damage": 0, "method": "melee", "missed": true, "parried": true, "item": "club", "by": "knife"}, true)
	w.record("attacked", [pc.id, o.id], {"target": o.id, "damage": 3, "method": "melee", "riposte": true, "item": "knife"}, true)
	w.record("attacked", [o.id, pc.id], {"target": pc.id, "damage": 0, "method": "ranged", "missed": true, "blocked": true, "item": "bow", "by": "shield"}, true)
	m._announce_events()
	await _frames(2)
	var fl: Array = m.map_view.floated
	check("1: Parried, Riposte, and Blocked float", fl.has("Parried") and fl.has("Riposte -3") and fl.has("Blocked"), "%s" % [fl])
	var evs: Array = w.events.slice(w.events.size() - 3)
	var lines := evs.map(func(ev): return EventText.told(ev, w, defs))
	check("1: the lines say so", String(lines[0]).contains("parried") and String(lines[1]).contains("struck back") and String(lines[2]).contains("on their shield"), "%s" % [lines])


func _shield_broke(w, defs, pc) -> void:
	w.record("tool_broke", [pc.id], {"item": "shield", "process": "", "shot": 1})
	m._announce_events()
	await _frames(2)
	var last: Dictionary = m.hud._stack[m.hud._stack.size() - 1] if not m.hud._stack.is_empty() else {}
	check("2: a shield cracked by a shot is a red toast", String(last.get("text", "")).begins_with("Your shield broke") and last.get("colour") == Palette.DANGER, "%s / %s" % [last, _toasts().right(300)])


func _green(w, defs, pc) -> void:
	var spot: Vector2i = AI._nearest_tag_spot(w, defs, pc.pos, "forest", "chop_firewood")
	if spot.x < 0:
		check("3: a forest near", false, "none")
		return
	pc.pos = spot
	m.map_view.refresh()
	pc.ai[Gods.KEY] = {"g": "green", "f": 50, "n": 0, "d": 0}
	for k in 40:   # (the wood the work would take, which may lie in the next square of land over from where they stand)
		if m.green_bare(pc, "chop_firewood"):
			break
		var from = Work.check(w, defs, pc, "chop_firewood").source
		if not from is Vector2i:
			break
		Land.draw(w, defs, "chop_firewood", Land.cell_of(w, defs, from), 50.0)
	pc.ai[Gods.KEY] = {"g": "sower", "f": 50, "n": 0, "d": 0}
	m._open_do()
	await _frames(3)
	var sower := _sheet_text()
	m.sheet.close()
	pc.ai[Gods.KEY]["g"] = "green"
	m._open_do()
	await _frames(3)
	var green := _sheet_text()
	m.sheet.close()
	check("3: the Green's follower sees a Bare chip on the gathering", m.green_bare(pc, "chop_firewood") and green.contains("Bare"), green.left(600))
	check("3: a follower of another god doesn't", not sower.contains("Bare"), sower.left(400))


func _anvil(w, defs, pc) -> void:
	var o = _someone(w, pc)
	pc.ai[Gods.KEY]["g"] = "anvil"
	w.record("word_due", [pc.id, o.id], {"kind": "promise", "h": 4}, true)
	m._announce_events()
	await _frames(2)
	var t := _toasts()
	check("4: the Anvil's warning is toasted", t.contains("Your promise to %s" % EventText._name(w, o.id)) and t.contains(" lapses in 4 hours") and t.contains("Anvil"), t.right(300))
