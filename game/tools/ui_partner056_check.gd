extends SceneTree
## 0.56: a partner from far away on the real screen, headless: a trader partner goes home
## (the toast says where, that she is still yours, that it fades, and where to let it go), the
## Character sheet's "Your partner" (where, days since, the bar), the family sheet ("away in"),
## Let her go (the toast, the bond gone, no regard lost); the Talk row to ask a trader to stay.
## tests/test_partner056.py runs it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_partner056_check.gd -- --world-dir /abs/dir

const Far := preload("res://sim/systems/far.gd")
const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Settling := preload("res://sim/systems/settling.gd")

var m
var n := 0
var failed := 0
var her := -1


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _text() -> String:
	var out := PackedStringArray()
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if not l.is_queued_for_deletion():
			out.append(l.text)
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion():
			out.append(b.text)
	return "\n".join(out)


func _process(_delta: float) -> bool:
	n += 1
	var w = m.world
	var pc = w.pc_entity()
	match n:
		3:
			for id in w.entity_ids():   # no offers over the sheets
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time
			Far.ensure(w, m.defs)
			var p: Dictionary = w.far.places[0]
			p["people"] = maxi(6, int(p.people))
			w.far.trader = {}
			Far._arrive(w, m.defs, p)
			var tr = Far.trader(w)
			check("a trader came", tr != null)
			if tr == null:
				quit(1)
				return false
			her = tr.id
			tr.pos = pc.pos + Vector2i(1, 0)
			tr.tier = 1
			var rows: Array = Requests.options(w, m.defs, pc, tr).filter(func(o): return o[0] == "move_in")
			check("the Talk sheet offers to ask a trader to stay", not rows.is_empty() and String(rows[0][1]).contains("to stay"), str(rows))
			Social.form(w, "friend", pc.id, tr.id)
			Social.form(w, "partner", pc.id, tr.id)
			w.opinions[Vector2i(pc.id, tr.id)] = 80.0
			w.opinions[Vector2i(tr.id, pc.id)] = 80.0
			tr.ai.trader.stage = "gone"
			Far._depart(w, m.defs, tr)
			m._announce_events()
		5:
			var said: String = m.hud._toast.text
			check("the toast says she's gone home and still yours", said.contains("gone home to") and said.contains("still partners"), said)   # (0.99 text pass: the toast no longer points at the Character sheet)
			m._open_character()
		7:
			var text := _text()
			var name: String = w.entities[her].name
			check("the Character sheet has Your partner", text.to_lower().contains("your partner") and text.contains(name), text)
			check("where she is and how long", text.contains("gone home to") and text.contains("together today"), text)
			check("and letting go", text.contains("Let %s go" % name), text)
			m._open_family(pc.id)
		9:
			var text := _text()
			check("the family sheet says she's away, not dead", text.contains("away in") and not text.contains("died aged"), text)
			check("let her go", m._command({"type": "end_partner", "of": her}))
			check("no longer partners, and nothing held against you", Social.bonds_between(w, pc.id, her, "partner").is_empty() and w.events.filter(func(e): return e.kind == "obligation_broken").is_empty())
			m._announce_events()
		11:
			var said: String = m.hud._toast.text
			check("the toast says it plainly", said.contains("no hard feelings") or said.contains("no longer partners"), said)
			m._open_character()
		13:
			check("nothing left to show", not _text().to_lower().contains("your partner"), _text())
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false
