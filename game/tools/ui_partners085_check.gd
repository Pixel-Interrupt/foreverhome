extends SceneTree
## 0.85: more than one partner on the real screen, headless: the player with two partners, one
## at home and one living apart; the Character sheet lists both ("Your partners", "living with
## you", the apart one's days and Let go); the Talk row to ask a third is open.
## tests/test_partners085.py runs it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_partners085_check.gd -- --world-dir /abs/dir

const Social := preload("res://sim/systems/social.gd")
const Requests := preload("res://sim/systems/requests.gd")
const Places := preload("res://sim/systems/places.gd")

var m
var n := 0
var failed := 0
var home_one = null
var away_one = null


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


func _warm(w, a, b) -> void:
	w.opinions[Vector2i(a.id, b.id)] = 85.0
	w.opinions[Vector2i(b.id, a.id)] = 85.0
	if Social.bonds_between(w, a.id, b.id, "friend").is_empty():
		Social.form(w, "friend", a.id, b.id)


func _process(_delta: float) -> bool:
	n += 1
	var w = m.world
	var pc = w.pc_entity()
	match n:
		3:
			for id in w.entity_ids():   # no offers over the sheets
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time
			var home := Places.home_id(w, pc)
			for e in Places.members(w, home):
				if e.id != pc.id and e.kind == "person" and e.alive:
					home_one = e
					break
			for e in Places.members(w, "brackenford"):
				if e.kind == "person" and e.alive and not e.ai.has("trader"):
					if away_one == null:
						away_one = e
			check("someone at home and someone at Brackenford", home_one != null and away_one != null)
			if home_one == null or away_one == null:
				quit(1)
				return false
			for b in w.bonds.duplicate():   # nobody else's partner, for the check
				if b.type == "partner" and (b.a in [home_one.id, away_one.id] or b.b in [home_one.id, away_one.id]):
					w.bonds.erase(b)
			w.touch_bonds()
			_warm(w, pc, home_one)
			_warm(w, pc, away_one)
			Social.form(w, "partner", pc.id, home_one.id)
			var why: String = Requests.partner_refusal(w, m.defs, pc, away_one)
			check("a second may be asked", why == "", why)
			Social.form(w, "partner", pc.id, away_one.id)
			m._open_character()
		5:
			var text := _text()
			check("the Character sheet says Your partners", text.contains("Your partners"), text)
			check("both are named", text.contains(home_one.name) and text.contains(away_one.name), text)
			check("the one at home lives with you", text.contains("living with you"), text)
			check("the one apart can be let go, the one at home not", text.contains("Let %s go" % away_one.name) and not text.contains("Let %s go" % home_one.name), text)
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false
