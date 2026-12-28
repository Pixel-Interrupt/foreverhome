extends SceneTree
## 0.94 (the designer's notes and answers of 2026-12-18) on the real screen:
##  1. the Talk sheet's first line and the Character sheet's People chip show the people and the naming
##     culture ("Elf · Norse");
##  2. falling ill and getting over it are toasted ("You fell ill: …", "You got over …");
##  3. drinking at a well says "drinks from the well";
##  4. with no food at all, the store says "No food in the stores." and its chip "none";
##  5. Do → Add firewood with none carried and firewood in the hut's store: enabled, says where it comes
##     from, and a tap puts one on from the store.
## And the designer's answers of 2026-12-19:
##  6. a healing draught on the potion belt isn't listed again under Carried (one more than the belt holds is);
##  7. a snare breaking is its own red toast, the newest, after the round's catch and its "Stopped"; a
##     staff or idol cracking too;
##  8. a rabbit or deer come to a young planting of yours is toasted ("walk near to chase it off");
##  9. the temple is drawn 3x3 (48 x 64 with its rise).
## And later that day:
## 10. a toast up when a sheet opens stays where it was (not lifted to the sheet's top, over its tabs),
##     drawn over the sheet; a tap on it puts the toasts away at once (both of a stack), and the tap
##     reaches nothing beneath (the sheet, or the map with none open); a tap there after reaches the
##     sheet as ever.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_ui094_check.gd -- --world-dir /abs/dir --no-new-world --made-map

const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Tongues := preload("res://sim/systems/tongues.gd")
const Peoples := preload("res://sim/systems/peoples.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Remedies := preload("res://sim/systems/remedies.gd")
const TileArt := preload("res://view/tile_art.gd")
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


func _button(words: String) -> Button:
	for nd in m.sheet.find_children("*", "Button", true, false):
		if not nd.is_queued_for_deletion() and nd.is_visible_in_tree() and String(nd.text).begins_with(words):
			return nd
	return null


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet._pinned.find_children("*", "Label", true, false) + m.sheet._rows.find_children("*", "Label", true, false):   # (1.3, talk_sheet_redo: who they are is in the pinned header)
		bits.append(c.text)
	for b in m.sheet.find_children("*", "Button", true, false):
		bits.append("[%s]%s" % [b.text, "" if b.is_visible_in_tree() else " (hidden)"])
	return " | ".join(bits)


func _toasts() -> String:
	return " | ".join(m.hud.history.map(func(h): return String(h.text)))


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
	await _culture(w, defs, pc)
	await _sickness(w, defs, pc)
	_well(w, defs, pc)
	await _no_food(w, defs, pc)
	await _firewood(w, defs, pc)
	await _belt(w, defs, pc)
	await _broke(w, defs, pc)
	await _browser(w, defs, pc)
	_temple(w, defs)
	await _toast_tap()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _someone(w, pc):
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and e.id != pc.id:
			return e
	return null


func _culture(w, defs, pc) -> void:
	var who = _someone(w, pc)
	var folk: String = Peoples.label(defs, who) + " · " + Tongues.label(defs, Tongues.of_person(defs, who))
	m._open_talk(who)
	await _frames(3)
	var t := _sheet_text()
	check("1: the Talk sheet shows %s's people and culture (%s)" % [who.name, folk], t.contains(folk), t.left(300))
	m.sheet.close()
	m._open_character()
	await _frames(3)
	var mine: String = Peoples.label(defs, pc) + " · " + Tongues.label(defs, Tongues.of_person(defs, pc))
	t = _sheet_text()
	check("1: the Character sheet's People chip (%s)" % mine, t.contains("[" + mine + "]") or t.contains(mine), t.left(400))
	m.sheet.close()
	await _frames(2)


func _sickness(w, defs, pc) -> void:
	var dz := "cough" if defs.has("diseases", "cough") else String(defs.ids("diseases")[0])
	var label := String(defs.get_def("diseases", dz).get("label", dz)).to_lower()
	var why: String = Disease.fall_ill(w, defs, pc, dz)
	m._announce_events()
	await _frames(2)
	check("2: falling ill is toasted", why == "" and _toasts().contains("You fell ill: %s" % label), why + " / " + _toasts().right(300))
	for c in pc.conditions.duplicate():
		if String(c.id) == dz:
			pc.conditions.erase(c)
	w.record("recovered", [pc.id], {"disease": dz}, true)
	m._announce_events()
	await _frames(2)
	check("2: getting over it is toasted", _toasts().contains("You got over %s" % label), _toasts().right(300))
	w.record("recovered", [pc.id], {"strength": 1})   # (strength back after a fight: not a sickness)
	var before: int = m.hud.history.size()
	m._announce_events()
	check("2: strength coming back is not told as a sickness", m.hud.history.size() == before, _toasts().right(200))


func _well(w, defs, pc) -> void:
	w.record("satisfied", [pc.id], {"need": "thirst", "from": "well"})
	var words: String = m._had_words("hydration")
	check("3: drinking at a well says the well", words.ends_with("drinks from the well."), words)


func _home_hut(w, defs, pc):
	for s in Places.stores(w, defs, Places.home_area(w, pc)):
		if String(s.type) == "hut":
			return s
	return null


func _stand_at_door(w, defs, pc, hut) -> void:
	var fp: Array = defs.get_def("structures", "hut").footprint
	pc.pos = Vector2i(int(hut.pos[0]) + 1, int(hut.pos[1]) + int(fp[1]))
	pc.action = null


func _no_food(w, defs, pc) -> void:
	var hut = _home_hut(w, defs, pc)
	check("4: a hut at home", hut != null, "")
	if hut == null:
		return
	var area: Rect2i = Places.home_area(w, pc).grow(30)
	for s in w.structures:
		if s.has("storage") and area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			for st in s.storage.duplicate():
				if float(defs.get_def("items", String(st.item)).get("properties", {}).get("nutrition", 0.0)) > 0.0:
					var q := int(st.qty)
					Inventory.take(s.storage, String(st.item), q)
					w.ledger_change(String(st.item), -q)
	_stand_at_door(w, defs, pc, hut)
	m._pack_tab = "store"
	m._open_pack()
	await _frames(3)
	var t := _sheet_text()
	check("4: the store says there's none", t.contains("No food in the stores.") and not t.contains("less than a day"), t.left(500))
	m.sheet.close()
	await _frames(2)


func _firewood(w, defs, pc) -> void:
	var hut = _home_hut(w, defs, pc)
	if hut == null:
		return
	for item in ["firewood", "charcoal"]:
		var c := Inventory.count(pc.inventory, item)
		if c > 0:
			Inventory.take(pc.inventory, item, c)
			w.ledger_change(item, -c)
	var have := Inventory.count(hut.storage, "firewood")
	if have < 5:
		Inventory.add(hut.storage, "firewood", 5 - have)
		w.ledger_change("firewood", 5 - have)
	_stand_at_door(w, defs, pc, hut)
	m._open_do()
	await _frames(3)
	var b := _button("Add firewood")
	var t := _sheet_text()
	check("5: Add firewood is offered with none carried", b != null and not b.disabled, t.left(500))
	check("5: it says it comes from the store", t.contains("From the hut's store"), t.left(500))
	if b == null:
		return
	var fuel := float(hut.get("fuel", 0.0))
	var left := Inventory.count(hut.storage, "firewood")
	b.pressed.emit()
	await _frames(3)
	check("5: a tap puts one on from the hut's store", Inventory.count(hut.storage, "firewood") == left - 1 and float(hut.fuel) > fuel,
			"store %d -> %d, fuel %.1f -> %.1f" % [left, Inventory.count(hut.storage, "firewood"), fuel, float(hut.get("fuel", 0.0))])
	m.sheet.close()


## The labels after the pack's "Carried" heading.
func _carried_text() -> String:
	var bits := PackedStringArray()
	var on := false
	for c in m.sheet._rows.find_children("*", "Label", true, false):
		if String(c.text).begins_with("Carried"):
			on = true
			continue
		if on:
			bits.append(c.text)
	return " | ".join(bits)


func _belt(w, defs, pc) -> void:
	var draught := String(Remedies.hp_items(defs)[0])
	var label := String(defs.get_def("items", draught).label)
	for item in [draught, "hide_belt", "leather_belt"]:
		var c := Inventory.count(pc.inventory, item)
		if c > 0:
			Inventory.take(pc.inventory, item, c)
			w.ledger_change(item, -c)
	Inventory.add(pc.inventory, "hide_belt", 1)
	Inventory.add(pc.inventory, draught, 1)
	w.ledger_change("hide_belt", 1)
	w.ledger_change(draught, 1)
	m.sheet.close()
	m._pack_tab = "pack"
	m._open_pack()
	await _frames(3)
	var t := _carried_text()
	check("6: a draught on the belt isn't under Carried too", not t.contains(label), t.left(400))
	Inventory.add(pc.inventory, draught, 1)
	w.ledger_change(draught, 1)
	m._open_pack(true)
	await _frames(3)
	t = _carried_text()
	check("6: one more than the belt holds is", t.contains(label), t.left(400))
	m.sheet.close()
	await _frames(2)


func _broke(w, defs, pc) -> void:
	m._announce_events()
	w.record("made", [pc.id], {"process": "hunt_small_game", "made": {"raw_meat": 1}})
	m._announce_events()
	await _frames(2)
	w.record("tool_broke", [pc.id], {"item": "snare", "process": "hunt_small_game"})
	w.record("made", [pc.id], {"process": "hunt_small_game", "made": {"raw_meat": 2}})
	w.record("work_stopped", [pc.id], {"process": "hunt_small_game", "done": 6, "why": "Needs a snare."})
	m._announce_events()
	await _frames(2)
	var last: Dictionary = m.hud._stack[m.hud._stack.size() - 1] if not m.hud._stack.is_empty() else {}
	check("7: a broken snare is the newest toast, in red", String(last.get("text", "")) == "Your snare broke. Make another to go on." and last.get("colour") == Palette.DANGER,
			"%s / %s" % [last, _toasts().right(300)])
	if defs.has("items", "staff"):
		w.record("focus_broke", [pc.id], {"item": "staff", "spell": "firebolt", "q": 0}, true)
		m._announce_events()
		await _frames(2)
		check("7: a staff cracking is told", _toasts().contains("Your staff cracked and is gone. Make another to go on."), _toasts().right(300))


func _browser(w, defs, pc) -> void:
	var p: Vector2i = pc.pos + Vector2i(2, 0)
	w.record("browser_came", [pc.id + 100000], {"type": "young_tree", "x": p.x, "y": p.y, "by": pc.id, "animal": "deer"})
	m._announce_events()
	await _frames(2)
	check("8: a deer at your young tree is toasted", _toasts().contains("A deer is at the young tree") and _toasts().contains("walk near to chase it off"), _toasts().right(300))


func _temple(w, defs) -> void:
	var img: Image = TileArt.structure(defs.get_def("structures", "god_temple"), true).get_image()
	check("9: the temple is drawn 3x3", img.get_width() == 48 and img.get_height() == 64, "%s" % img.get_size())


# --- 10. toasts stay put, and a tap puts them away ---------------------------------------------------

var _probe_hits := 0
var _map_taps := 0


func _tap(at: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = at
	down.global_position = at
	m.get_viewport().push_input(down, true)
	await _frames(2)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = at
	up.global_position = at
	m.get_viewport().push_input(up, true)
	await _frames(2)


func _toast_tap() -> void:
	var hud = m.hud
	m.sheet.close()
	await _frames(4)
	hud.toast("")
	hud.toast("The well's rope is frayed.", Palette.TEXT, 30.0)
	hud.toast("A toast to tap.", Palette.HEARTH, 30.0)
	await _frames(4)
	var r0: Rect2 = hud._toast_panel.get_global_rect()
	m._open_pack()
	m.sheet.min_frac = 1.0
	m.sheet.fit(1.0)   # as tall as a sheet gets: its tabs where the toast used to be lifted to
	await _frames(6)
	# (1.3.2, toasts_wait_sheets: what was up goes behind the sheet; what a tap says then shows over it)
	check("10. ...what was up waits behind the sheet", hud.toasts_up().is_empty(), str(hud.toasts_up()))
	hud.toast("")
	hud.toast("The well's rope is frayed.", Palette.TEXT, 30.0)
	hud.toast("A toast to tap.", Palette.HEARTH, 30.0)
	await _frames(6)
	var r1: Rect2 = hud._toast_panel.get_global_rect()
	var top: float = m.sheet.top_edge()
	check("10. a sheet tall enough to have lifted it (its top %.0f over the toast's foot %.0f)" % [top, r0.end.y], top < r0.position.y, "")
	var cb0: Rect2 = m.sheet.close_button.get_global_rect()   # 0.98: with a sheet open it sits just above Close, never over it
	check("10. ...the toast sits just above the sheet's Close bar, drawn over the sheet", r1.end.y <= cb0.position.y + 0.5 and cb0.position.y - r1.end.y < 12.0 and absf(r1.size.y - r0.size.y) < 1.0 and hud._toast_panel.z_index > m.sheet.z_index,
			"before %s, with the sheet %s, Close %s" % [r0, r1, cb0])
	# a probe over the toast's spot, the topmost control of the sheet: what a tap falling through would hit
	var probe := Control.new()
	probe.mouse_filter = Control.MOUSE_FILTER_STOP
	m.sheet.add_child(probe)
	probe.global_position = r1.position - Vector2(10, 10)
	probe.size = r1.size + Vector2(20, 20)
	probe.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: _probe_hits += 1)
	m.map_view.tapped.connect(func(_t): _map_taps += 1)
	await _frames(2)
	var at: Vector2 = hud.toast_screen_rect().get_center()
	await _tap(at)
	check("10. a tap on the toasts puts them away at once, both of the stack", hud.toasts_up().is_empty() and hud._toast.text == "" and hud._toast_panel.modulate.a == 0.0, str(hud.toasts_up()))
	check("10. ...and the tap reaches nothing beneath (the sheet's control under it, the map)", _probe_hits == 0 and _map_taps == 0, "probe %d, map %d" % [_probe_hits, _map_taps])
	check("10. ...still in the bell", _toasts().contains("A toast to tap."), _toasts())
	await create_timer(0.6).timeout
	await _tap(at)
	check("10. with no toast there, a tap on the spot reaches the sheet as ever (so the above means something)", _probe_hits == 1, "probe %d" % _probe_hits)
	probe.queue_free()
	m.sheet.close()
	await _frames(4)
	# with no sheet open: the map doesn't take it either
	hud.toast("One more toast.", Palette.TEXT, 30.0)
	await _frames(4)
	var at2: Vector2 = hud.toast_screen_rect().get_center()
	_map_taps = 0
	await _tap(at2)
	check("10. with no sheet open, a tap puts it away and the map isn't tapped", hud.toasts_up().is_empty() and _map_taps == 0 and not m.sheet.visible, "up %s, map %d" % [hud.toasts_up(), _map_taps])
	await create_timer(0.6).timeout

