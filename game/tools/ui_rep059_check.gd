extends SceneTree
## 0.59 on the real screen, headless: the Character sheet's "What people say of you" says what the
## player is known for and where; a village's board says what they've heard of you there; a stranger
## who has heard of you greets you with it on their Talk sheet, and one who has heard ill of you
## says so and refuses; the help page says how it works and where to see it.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_rep059_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Places := preload("res://sim/systems/places.gd")
const Repute := preload("res://sim/systems/repute.gd")
const News := preload("res://sim/systems/news.gd")
const Help := preload("res://view/help.gd")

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


func _who(w, name: String):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.name == name:
			return e
	return null


func _piece(w, by, kind: String, nn: int) -> Dictionary:
	return {"k": "repute", "p": Places.home_id(w, by), "t": w.time, "a": by.id, "nm": by.name, "s": kind, "n": nn}


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	match n:
		5:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			Repute.deed(w, defs, pc, "healer", 60.0, "", null, false, w.time, null)
			Repute.deed(w, defs, pc, "thief", 40.0, "", null, false, w.time, null)
			for o in Places.members(w, "brackenford"):
				News.learn(w, o, _piece(w, pc, "healer", 60), -1)
			for o in Places.members(w, "eastmere"):
				w.opinions.erase(Vector2i(o.id, pc.id))
				News.learn(w, o, _piece(w, pc, "thief", 90), -1)
			m._open_character()
			var t := _sheet_text()
			var at := t.to_lower().find("what people say of you")
			check("the Character sheet says what people say of you", at >= 0 and "Brackenford" in t and "as a healer" in t, t.substr(maxi(0, at - 300), 600) if at >= 0 else "no heading in: " + t.substr(0, 300))
			check("and the ill of it", "Eastmere" in t and "steal" in t, t.substr(0, 500))
			m.sheet.close()
		8:
			m._open_chores("brackenford")
			var t := _sheet_text()
			check("a village's board says what they've heard of you", "what they've heard of you" in t.to_lower() and "healer" in t, t.substr(0, 600))
			m.sheet.close()
		11:
			var wynn = _who(w, "Wynn")
			m._open_talk(wynn, "about")   # (1.3, talk_sheet_redo: a stranger's greeting is on the About tab)
			var t := _sheet_text()
			check("a stranger who has heard ill of you says so", "We've heard about you. Go on, get out of here." in t, t.substr(0, 600))
			m.sheet.close()
			var orrin = _who(w, "Orrin")
			w.opinions.erase(Vector2i(orrin.id, pc.id))
			orrin.ai.erase("news")
			News.learn(w, orrin, _piece(w, pc, "healer", 60), -1)
			m._open_talk(orrin, "about")
			t = _sheet_text()
			check("a stranger who has heard you heal greets you with it", "the healer from" in t, t.substr(0, 600))
			m.sheet.close()
		14:
			var page: String = Help.text("reputation", m.defs)
			check("the help page", "Hearsay sets first regard" in page, page.substr(0, 200))
			check("the help page says where to see it", "What people say of you" in page and "There is no score" in page, page.substr(0, 200))
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)
