extends SceneTree
## 0.92 on the real screen (view/main.gd): Talk → Band has Explore, with how many places (a ruin heard
## of); tapped, the ruin is a row; set and out, Band status shows what each drew from home for the
## trip (an item chip); 0.92.1: while it gathers the Band sheet offers the player "Take kit from home"
## (a torch here), taken with a tap; the Pack's Equipped has the belt, worn, and the draught marked on it; Help
## has the exploring band, the kit and the potion belt. 1.5: every "where to" row says which way (pictures with
## `--shots <dir>` and a display).
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_explore092_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Trip := preload("res://sim/systems/trip.gd")
const Belt := preload("res://sim/systems/belt.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Clock := preload("res://sim/core/clock.gd")
const Help := preload("res://view/help.gd")
const Rows := preload("res://tools/ui_rows065.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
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


func _title() -> String:
	return m.sheet._title.text if m.sheet.visible else "(closed)"


## Every word on the sheet, folded away or not.
func _all_text() -> String:
	var out := PackedStringArray()
	for c in m.sheet._rows.find_children("*", "", true, false):
		if c.is_queued_for_deletion():
			continue
		if c is Label or c is Button:
			out.append(c.text)
	return "\n".join(out)


func _texts() -> String:
	var out := PackedStringArray()
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if b.is_visible_in_tree():
			out.append(String(b.text))
	return ", ".join(out)


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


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
	# a ruin heard of
	var ruin = null
	for s in w.structures:
		if defs.get_def("structures", s.type).has("finds") and not defs.get_def("structures", s.type).get("fallen", false):
			ruin = s
			break
	check("the map has a ruin", ruin != null)
	if ruin == null:
		_finish()
		return
	w.entities[w.homestead].ai["sites_heard"] = [int(ruin.id)]
	await _frames(4)

	m._open_band()
	await _frames(4)
	var ex = _button("Explore")
	var nt: int = Trip.targets(w, defs, pc, "explore").size()
	check("Talk → Band has Explore, with how many places", ex != null and not ex.disabled and nt >= 1
			and Rows.has_chip(ex, "realm", "%d %s" % [nt, "place" if nt == 1 else "places"], ""), "%s %s" % [_texts(), Rows.chips(ex)])
	if ex != null:
		ex.pressed.emit()
		await _frames(4)
	var label := String(defs.get_def("structures", ruin.type).get("label", "ruin"))
	check("Explore lists the ruin heard of", _title().begins_with("Explore") and _button(label.capitalize()) != null or _all_text().to_lower().contains(label.to_lower()), "%s: %s" % [_title(), _texts()])

	# 1.5 (trip_direction): the hours, and which way from where you stand
	var ways := {Vector2i(0, -150): "3h North", Vector2i(100, -100): "2h North East", Vector2i(50, 0): "1h East", Vector2i(-100, 100): "2h South West"}
	var bad := []
	var stood: Vector2i = pc.pos
	pc.pos = Vector2i(200, 200)   # (well inside the map, so all four are on it)
	for step in ways:
		var got := String(m._walk_chip(maxi(absi(step.x), absi(step.y)), pc.pos + step).text)
		if got != ways[step]:
			bad.append("%s for %s" % [got, ways[step]])
	pc.pos = stood
	for kind in Trip.KINDS:
		if Trip.targets(w, defs, pc, kind).is_empty():
			continue
		m._open_trip_targets(kind)
		await _frames(4)
		var said := _all_text()
		if kind == "explore":   # 1.7 (explore_tabs): a tab for each kind of place
			for tab in ["ruins", "caves", "lands"]:
				m._explore_rows.tab = tab
				m._open_trip_targets(kind)
				await _frames(4)
				said += _all_text()
		for t in Trip.targets(w, defs, pc, kind):
			var chip := String(m._trip_walk(t).text)
			if not said.contains(chip) or not (chip.contains("North") or chip.contains("South") or chip.contains("East") or chip.contains("West")) and Vector2i(int(t.x), int(t.y)) != pc.pos:
				bad.append("%s: %s" % [kind, chip])
		if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--shots"):
			var a := OS.get_cmdline_user_args()
			root.get_texture().get_image().save_png(String(a[a.find("--shots") + 1]).path_join("where_to_%s.png" % kind))
	check("where_to_says_which_way", bad.is_empty(), "%s" % [bad])

	# a band out, a member with kit drawn: Band status shows it
	var home := Places.home_id(w, pc)
	var v = Chronicle._new_adult(w, defs, "Tamar", w.time - 30 * Clock.year_seconds(defs.config.calendar), home)
	v.ai["traits"] = ["curious", "bold"]
	v.ai["offered_at"] = 1 << 40
	Social.shift(w, v.id, pc.id, 70.0 - Social.opinion(w, v.id, pc.id))
	v.pos = Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	v.tier = 1
	v.action = null
	check("an exploring trip is set from the screen", m._command({"type": "trip_set", "k": "explore", "to": "ruin:%d" % int(ruin.id)}), "")
	m._command({"type": "ask_join", "of": v.id})
	# 0.92.1: the player's kit, offered on the Band sheet while the band gathers; one tap takes it
	var store = Places.stores(w, defs, Places.area(w, home))[0]
	Inventory.add(store.storage, "torch", 2)
	w.ledger_change("torch", 2)
	for st in pc.inventory.duplicate():
		if defs.get_def("items", String(st.item)).has("light"):
			pc.inventory.erase(st)
			w.ledger_change(String(st.item), -int(st.qty))
	m._open_band()
	await _frames(4)
	var kit = _button("Take kit from home")
	check("the Band sheet offers Take kit from home, a torch chip", kit != null and not kit.disabled and Rows.chips(kit).any(func(c): return String(c[1]) == "1")
			and not pc.ai.has("trip_kit"), "%s %s" % [_texts(), Rows.chips(kit) if kit != null else []])
	if kit != null:
		kit.pressed.emit()
		await _frames(4)
	check("tapped, the kit is in the pack and the row is gone", int(pc.ai.get("trip_kit", {}).get("torch", 0)) == 1 and Inventory.count(pc.inventory, "torch") >= 1
			and _button("Take kit from home") == null, "%s %s" % [pc.ai.get("trip_kit", {}), _texts()])
	check("set out", m._command({"type": "set_out"}), "")
	Inventory.add(v.inventory, "dried_meat", 2)
	w.ledger_change("dried_meat", 2)
	v.ai["trip_kit"] = {"dried_meat": 2}
	await _frames(2)
	m._open_band_status()
	await _frames(4)
	var row = _button("Tamar")
	check("Band status shows what each drew for the trip", row != null and Rows.chips(row).any(func(c): return String(c[1]) == "2"), "%s %s" % [_texts(), Rows.chips(row)])
	m._command({"type": "trip_cancel"})
	if m.sheet.visible:
		m.sheet.close()

	# the belt in the Pack
	Inventory.add(pc.inventory, "hide_belt", 1)
	Inventory.add(pc.inventory, "healing_draught", 1)
	w.ledger_change("hide_belt", 1)
	w.ledger_change("healing_draught", 1)
	m._pack_tab = "pack"
	m._open_pack()
	await _frames(4)
	var txt := _all_text()
	check("the Pack shows the belt worn", Belt.worn(defs, pc) == "hide_belt" and txt.contains("Hide belt"), txt.substr(0, 300))
	var bchips := []
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if String(l.text).begins_with("Hide belt") and not l.is_queued_for_deletion():
			bchips = l.get_parent().find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("chip")).map(func(h): return String(h.get_meta("chip")))
			if not bchips.is_empty():
				break
	check("the belt's row in Equipped shows the draught on it", bchips.has("1"), "%s" % [bchips])
	if m.sheet.visible:
		m.sheet.close()

	# Help
	var bands: String = Help.text("bands", defs)
	check("Help has the exploring band and the kit", bands.contains("[b]Explore[/b]") and bands.contains("Kit for the trip"), bands.substr(0, 80))
	var pack: String = Help.text("pack", defs)
	check("Help has the potion belt", pack.contains("Potion belt") and pack.contains("hide belt holds 1"), pack.substr(pack.length() - 300))
	_finish()
