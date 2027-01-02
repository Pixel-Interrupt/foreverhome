extends SceneTree
## 0.59 on the real screen, headless: Talk with someone of another village offers your services;
## the sheet says what their village needs (and what it doesn't), what you could take on and what
## it would bring; giving your word shows on Need you; a hand-over row appears for game promised;
## Help has the words.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_serv059_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Disease := preload("res://sim/systems/disease.gd")
const Asks := preload("res://sim/systems/asks.gd")
const Services := preload("res://sim/systems/services.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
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
		if w.entities[id].kind == "person" and w.entities[id].name == name:
			return w.entities[id]
	return null


func _beside(w, b) -> void:
	var pc = w.pc_entity()
	b.action = null
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if w.map.walkable(b.pos + d) and w.structure_at(b.pos + d) == null:
			pc.pos = b.pos + d
			break
	pc.action = null


func _process(_delta: float) -> bool:
	n += 1
	if m.world == null:
		return false
	var w = m.world
	var defs = m.defs
	match n:
		5:
			Services.off = true
			var pc = w.pc_entity()
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
			for e in w.living_people():
				if e.kind == "person" and e.id != w.pc:
					e.skills["medicine"] = 0.0
			var bree = _who(w, "Bree")
			var orrin = _who(w, "Orrin")
			Disease.fall_ill(w, defs, bree, "fever")
			pc.skills["medicine"] = 6.0   # (1.7: a fever wants a practised healer)
			pc.skills["construction"] = 3.0
			_beside(w, orrin)
			m._open_talk(orrin)
			var t := _sheet_text()
			check("Talk offers your services to another village", m.sheet.visible and "Offer your services" in t, t.substr(0, 400))
			m.sheet.close()
			m._open_services(orrin.id)
			t = _sheet_text()
			check("the sheet names the village", "Brackenford" in t, t.substr(0, 200))
			check("it says who needs healing", "Heal Bree" in t and "fever" in t, t.substr(0, 400))
			check("it says what it would bring", "think about" in t, t.substr(0, 600))
			check("it says what isn't needed", "no need of a caster" in t, t.substr(0, 800))
			check("and what you can't offer is said", "You'd need" in t or "no need of" in t, t.substr(0, 800))
			# 0.60 (the lead's playtest: "no such person"): the sheet's own row gives your word. It
			# used to send the one in need as `who`, which Commands reads as who acts.
			var row = _button_starting("Heal Bree")
			check("the sheet has a row to heal Bree", row != null, t.substr(0, 400))
			if row != null:
				row.pressed.emit()
			check("giving your word from the sheet's row", pc.ai.has("pledge") and String(pc.ai.pledge.get("svc", "")) == "healer" and int(pc.ai.pledge.get("who", -1)) == bree.id,
					"%s" % [pc.ai.get("pledge", {})])
			m.sheet.close()
			m._open_need_you()
			t = _sheet_text()
			check("Need you shows it", "You offered to heal Bree at Brackenford" in t, t.substr(0, 300))
			m.sheet.close()
			m._open_talk(orrin)
			t = _sheet_text()
			check("one at a time: the row says so", "given your word already" in t, t.substr(0, 600))
			m.sheet.close()
		8:
			var pc = w.pc_entity()
			pc.ai.erase("pledge")
			var orrin = _who(w, "Orrin")
			for s in Places.stores(w, defs, Places.area(w, "brackenford")):
				for st in s.storage.duplicate():
					if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
						w.ledger_change(st.item, -int(st.qty))
						s.storage.erase(st)
			for o in Places.members(w, "brackenford"):
				for st in o.inventory.duplicate():
					if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
						w.ledger_change(st.item, -int(st.qty))
						o.inventory.erase(st)
			pc.skills["hunting"] = 3.0
			_beside(w, orrin)
			var err: String = m._apply({"type": "offer_service", "of": orrin.id, "kind": "hunter", "task": "bring"})
			check("game offered to a hungry village", err == "" and String(pc.ai.get("pledge", {}).get("task", "")) == "bring", err)
			Inventory.add(pc.inventory, "raw_meat", 3)
			w.ledger_change("raw_meat", 3)
			m._open_talk(orrin)
			var t := _sheet_text()
			check("a hand-over row", "Hand over what you promised" in t and "raw meat" in t, t.substr(0, 600))
			m.sheet.close()
			var help: String = Help.text("talking", defs)
			check("Help says how services work", "Offering your services" in help and "Offer your services" in help, help.substr(0, 200))
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
	return false


func _button_starting(text: String):
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd is Button and String(nd.text).begins_with(text) and not nd.is_queued_for_deletion():
			return nd
		for c in nd.get_children():
			stack.append(c)
	return null


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)
