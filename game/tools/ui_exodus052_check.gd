extends SceneTree
## 0.52 exodus on the real screen, headless (view/main.gd `_mine` and `_announce_events`): a group
## leaving another village says nothing aloud (it is in the history and the log); one leaving the
## player's own village is a notice; and the away card names it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_exodus052_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n". tests/test_exodus052.py runs it.

const Exodus := preload("res://sim/systems/exodus.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const AwaySummary := preload("res://view/away_summary.gd")

var m
var n := 0
var failed := 0


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_d: float) -> bool:
	n += 1
	if n > 4000:
		check("the screen came up in time", false)
		_finish()
		return false
	if m.get_script() == null or not m.has_method("_announce_events"):
		check("the game's screen loads", false)
		_finish()
		return false
	if m.world == null or m.hud == null or m._booting or n < 4:
		return false
	_checks()
	_finish()
	return false


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _said() -> String:
	return m.hud._toast.text


func _announce() -> String:
	m._announce_events()
	return _said()


func _place(w, pid: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == pid:
			return p
	return {}


## A real group out of `pid`: `k` strangers made to live there, two of them partners, the pair goes.
func _group_from(w, pid: String, k: int, dest: Dictionary) -> Dictionary:
	var defs = m.defs
	var y := Clock.year_seconds(defs.config.calendar)
	var crowd := []
	for i in k:
		crowd.append(Chronicle._new_adult(w, defs, "Leaver %s %d" % [pid, i], w.time - (28 + i) * y, pid))
	Social.form(w, "partner", crowd[-1].id, crowd[-2].id)   # (the last made: bedless, under nobody's roof)
	var people: Array = Places.members(w, pid).duplicate()
	var g := Exodus.form_group(w, defs, crowd[-1], people)
	if g.is_empty():
		return {}
	return Exodus.go(w, defs, _place(w, pid), g, dest, "crowded")


func _checks() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	check("the player has a home to test with", home != "", home)
	m._announce_events()
	m.hud.toast("")
	# another village's, told of as an event
	w.record("exodus", [], {"place": "brackenford", "to": "city", "city": "Ashby Cross", "names": ["Ada", "Brin"], "children": [], "why": "crowded"}, true)
	var said := _announce()
	check("a group leaving Brackenford for the city says nothing", said == "", said)
	# and a real one, founding a village of its own
	m.hud.toast("")
	var data := _group_from(w, "brackenford", 22, {"kind": Exodus.CITY})
	check("a real group left Brackenford", not data.is_empty())
	said = _announce()
	check("a real group leaving Brackenford says nothing", said == "", said)
	var gone: Array = w.events.filter(func(ev): return ev.kind == "exodus")
	var last: Dictionary = gone[-1] if not gone.is_empty() else {}
	check("it is recorded", not last.is_empty() and String(last.data.place) == "brackenford", "%s" % [last])
	check("but it isn't the homestead's history (0.82: only the main points)", not w.homestead_history.any(func(ev): return ev.kind == "exodus" and String(ev.data.place) == "brackenford"))
	# the player's own village: said
	var since: int = w.time
	m.hud.toast("")
	data = _group_from(w, home, 22, {"kind": Exodus.CITY})
	check("a real group left the player's village", not data.is_empty())
	said = _announce()
	check("a group leaving home is said aloud", said.contains("left") and said.contains("city"), said)
	check("and names who went", data.is_empty() or said.contains(String(data.names[0])), said)
	# a group that left while the player was away is on the away card
	var lines: PackedStringArray = AwaySummary.lines(w, m.defs, since - 1, home)
	var on_card := false
	for l in lines:
		if l.contains("for the city"):
			on_card = true
	check("the away card tells of it", on_card, "%s" % [lines])
	m.hud.toast("")
