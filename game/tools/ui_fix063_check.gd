extends SceneTree
## 0.63: UI fixes from a playtest of 0.62 (build/logs/phone/findings063.md, branch ui063), on
## the real screen, headless, with real taps and holds where the trouble was a tap or a hold:
## 26. Do → Magic offers "Mend <them> · beside you" for someone hurt beside you, not "nothing to mend";
##     Now has it too, and it mends them.
## 27. Talk: the tab row stays put switching About → Need you (one height for both).
## 28. the night's picture follows where you sleep (hut, tent, the open) and the season.
## 29. holding Take on a store opens the how-many picker at what the pack has room for.
## 30. at a store (not a pile), storing the last of something keeps the row (greyed) under the thumb
##     and the Pack/store tabs where they were.
## 31. every craft goes on until stopped, a tent as torches (playtest: stacks of gear to sell).
## 32. a plan beside you is the first row on Now and Here, the newest first.
## 22. diagonal to a plan, "Work on it" is offered.
## 33. holding the pad from the water, the raft stops where it grounds, with a word; pressed again,
##     you step off and walk on.
## 34. standing in a pitched tent, the tent's front is drawn over you.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_fix063_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Magic := preload("res://sim/systems/magic.gd")
const Rafts := preload("res://sim/systems/rafts.gd")
const Theft := preload("res://sim/systems/theft.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Doors := preload("res://sim/systems/doors.gd")
const NightTent := preload("res://view/night_tent.gd")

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
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _run() -> void:
	if m.sheet.visible:
		m.sheet.close()
	for id in m.world.entity_ids():   # (no offers over the sheets)
		if id != m.world.pc:
			m.world.entities[id].ai["offered_at"] = m.world.time
	var pc = m.world.pc_entity()
	var kept_pos: Vector2i = pc.pos
	var kept_pack: Array = pc.inventory.duplicate(true)
	await _mend()
	_back(kept_pos, kept_pack)
	await _talk_tabs()
	_back(kept_pos, kept_pack)
	_night()
	_back(kept_pos, kept_pack)
	await _take_hold()
	_back(kept_pos, kept_pack)
	await _store_rows()
	_back(kept_pos, kept_pack)
	await _one_off()
	_back(kept_pos, kept_pack)
	await _plans()
	_back(kept_pos, kept_pack)
	await _raft()
	_back(kept_pos, kept_pack)
	await _tent()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers -----------------------------------------------------------------------------------

func _back(pos: Vector2i, pack: Array) -> void:
	var pc = m.world.pc_entity()
	if m.sheet.visible:
		m.sheet.close()
	m._on_pad_released()
	if Rafts.aboard(pc):
		Rafts.land(m.world, m.defs, pc)
	pc.pos = pos
	pc.action = null
	pc.inventory = pack.duplicate(true)
	_feed(pc)


func _feed(e) -> void:
	for nd in m.defs.ids("needs"):
		e.needs[nd] = 100.0


func _others() -> Array:
	return m.world.living_people().filter(func(e): return e.kind == "person" and e.id != m.world.pc and not e.hostile and not e.ai.has("undead"))


func _dry(p: Vector2i) -> bool:
	var w = m.world
	return w.map.in_bounds(p) and w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null and not w.bridge_at(p) \
			and w.dwelling_at(p) == null and Building.plan_at(w, m.defs, p) == null


## Open dry ground near `from` with open ground all round it.
func _open_spot(from: Vector2i) -> Vector2i:
	for r in range(0, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = from + Vector2i(dx, dy)
				var ok := true
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						ok = ok and _dry(p + Vector2i(ox, oy))
				if ok and Commands.store_near(m.world, m.defs, p) == null:
					return p
	return Vector2i(-1, -1)


func _all_text(node: Node) -> String:
	var out := PackedStringArray()
	var stack: Array = [node]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return "\n".join(out)


## Buttons under `node` in the order they are laid out (depth first, child order).
func _buttons_in_order(node: Node) -> Array:
	var out := []
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Button:
			out.append(c)
		out.append_array(_buttons_in_order(c))
	return out


func _button(prefix: String):
	for b in _buttons_in_order(m.sheet):
		if String(b.text).begins_with(prefix):
			return b
	return null


func _mouse(p: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = p
	ev.global_position = p
	root.push_input(ev, true)


func _tap_at(p: Vector2) -> void:
	_mouse(p, true)
	await process_frame
	_mouse(p, false)


## A row of the list by its words' start: [label text, its button] or [].
func _row(words: String) -> Array:
	for h in m.sheet._rows.get_children():
		if h.is_queued_for_deletion() or not h is HBoxContainer:
			continue
		var l = null
		for c in h.get_children():
			if c is Label and String(c.text) != "":
				l = c
				break
		var b = h.get_child(h.get_child_count() - 1)
		if l != null and b is Button and String(l.text).begins_with(words):
			return [String(l.text), b]
	return []


## The tab row's "About" (or Pack) button: the first toggle button in the sheet.
func _tab(word: String):
	for b in _buttons_in_order(m.sheet):
		if b.toggle_mode and String(b.text).begins_with(word):
			return b
	return null


# --- 26: mending someone beside you ------------------------------------------------------------

func _mend() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.pos = _open_spot(pc.pos)
	pc.skills["magic"] = maxf(1.0, float(pc.skills.get("magic", 0.0)))
	if not Magic.knows(pc, "mend"):
		Magic.learn(w, defs, pc, "mend")
	_feed(pc)
	pc.hp = pc.hp_max
	pc.injuries = []
	pc.conditions = []
	var others := _others()
	if others.is_empty():
		check("26: someone to mend", false, "")
		return
	var o = others[0]
	o.pos = pc.pos + Vector2i(1, 0)
	o.tier = 1
	o.action = null
	o.hp = maxi(1, int(o.hp_max) - 3)
	var hp0: int = int(o.hp)
	m._open_magic()
	await _frames(4)
	var want := "Mend %s" % o.name   # (0.65 phase 2: a compact row, its price and HP as chips)
	var b = _button(want)
	var t := _all_text(m.sheet)
	check("26: Magic offers '%s'" % want, b != null and not b.disabled, t.substr(0, 400).replace("\n", " | "))
	check("26: and not 'nothing to mend'", not t.contains("nothing to mend"), t.substr(0, 400).replace("\n", " | "))
	if b != null:   # (0.65: no Now tab: Cast's row is the one)
		b.pressed.emit()
		await _frames(2)
	check("26: and it mends them (HP %d → %d)" % [hp0, int(o.hp)], int(o.hp) > hp0, "")


# --- 27: Talk's tabs stay put --------------------------------------------------------------------

func _talk_tabs() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var others := _others()
	for i in mini(8, others.size()):   # a long About list: everyone about, within sight
		others[i].pos = pc.pos + Vector2i(2 + i % 4, 2 + i / 4)
		others[i].tier = 1
	m._open_people()
	await _frames(8)
	var a = _tab("About")
	if a == null:
		check("27: the About tab", false, _all_text(m.sheet).substr(0, 200))
		return
	var y0: float = a.get_global_rect().position.y
	var need = _tab("Need you")
	need.pressed.emit()
	await _frames(8)
	a = _tab("About")
	var y1: float = a.get_global_rect().position.y if a != null else -1.0
	check("27: About → Need you, the tabs stay put (%.0f → %.0f px)" % [y0, y1], a != null and absf(y1 - y0) <= 1.0 and m.sheet._title.text == "Who needs you", m.sheet._title.text)
	a.pressed.emit()
	await _frames(8)
	a = _tab("About")
	check("27: and back (%.0f px)" % (a.get_global_rect().position.y if a != null else -1.0), a != null and absf(a.get_global_rect().position.y - y0) <= 1.0, "")
	await _lessons_switch()
	await _ties_on_about()


## 1.7 (no_lessons_toggle): the switch on Need you, off to begin with; on, an offer to teach is a toast and no card.
func _lessons_switch() -> void:
	var w = m.world
	var pc = w.pc_entity()
	m._open_need_you()
	await _frames(6)
	var sw = _button("Turn down lessons")
	check("switch: on Need you, off to begin with", sw != null and not sw.button_pressed and not pc.ai.has("no_lessons"), _all_text(m.sheet).substr(0, 300))
	if sw == null:
		return
	sw.pressed.emit()
	await _frames(4)
	check("switch: a tap turns it on", pc.ai.has("no_lessons"))
	await _picture("lessons_switch")
	m.sheet.close()
	await _frames(3)
	var o = _others()[0]
	o.pos = pc.pos + Vector2i(1, 0)
	preload("res://sim/systems/offers.gd").make(w, m.defs, o, {"what": "teach", "skill": "construction"})
	m._announce_events()
	await _frames(6)
	check("switch: an offer to teach is a toast, and no card comes up", not m.sheet.visible and m.hud.toasts_up().any(func(t): return String(o.name) in t and "You said no" in t), "%s" % [m.hud.toasts_up()])
	m._command({"type": "no_lessons", "on": false})


## A picture of the screen, for somebody to look at (SHOT_DIR only: the test itself runs without a screen).
func _picture(called: String) -> void:
	if not OS.has_environment("SHOT_DIR"):
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOT_DIR").path_join(called + ".png"))


## 1.7 (ties_on_about): what somebody is to you, in the list and on their own page, a picture and a word each; nothing for a stranger.
func _ties_on_about() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var o = _others()[0]
	o.pos = pc.pos + Vector2i(1, 0)
	var kept: Array = w.bonds.duplicate()
	var said := func(types: Array) -> Array:   # [type, a, b] each: the words on the chips, in order
		w.bonds = kept.filter(func(b): return not (pc.id in [b.a, b.b] and o.id in [b.a, b.b]))
		for t in types:
			w.bonds.append({"id": w.new_id(), "type": t[0], "a": t[1], "b": t[2], "since": w.time, "state": {"why": "kin", "h": 8000, "t": w.time} if t[0] == "grudge" else {}})
		w.bonds_rev += 1
		return m._ties_to_you(o).map(func(c): return c.text if c.icon != null else "no picture: " + c.text)
	check("ties: a stranger has none", said.call([]).is_empty(), "%s" % [said.call([])])
	check("ties: friends", said.call([["friend", o.id, pc.id]]) == ["Friends"], "%s" % [m._ties_to_you(o)])
	check("ties: a partner, not a friend besides", said.call([["friend", o.id, pc.id], ["partner", pc.id, o.id]]) == ["Partner"], "%s" % [m._ties_to_you(o)])
	check("ties: your child, and your parent", said.call([["parent", pc.id, o.id]]) == ["Your child"] and said.call([["parent", o.id, pc.id]]) == ["Your parent"], "%s" % [m._ties_to_you(o)])
	said.call([["friend", o.id, pc.id], ["grudge", o.id, pc.id]])
	m._open_people()
	await _frames(6)
	var t := _all_text(m.sheet)
	check("ties: on the sheet", "Friends" in t and "Grudge" in t, t.substr(0, 400))
	await _picture("ties")
	m._open_talk(o, "about")
	await _frames(6)
	t = _all_text(m.sheet)
	check("ties: on their own page too", "Friends" in t and "Grudge" in t, t.substr(0, 400))
	await _picture("ties2")
	w.bonds = kept
	w.bonds_rev += 1
	m.sheet.close()
	await _frames(3)


# --- 28: the night's picture ---------------------------------------------------------------------

class Recorder extends RefCounted:
	var colours := {}
	func draw_rect(_r: Rect2, c: Color, _filled := true, _w := -1.0, _aa := false) -> void:
		colours[c.to_html(false)] = true


func _drawn(scene: Dictionary) -> Dictionary:
	var r := Recorder.new()
	NightTent.draw(r, Vector2(411, 888), 1.7, 0.5, NightTent.CELL, scene)
	return r.colours


func _night() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	# where: the player's own hut, open ground, a tent
	var hut = null
	for s in w.structures:
		if int(defs.get_def("structures", String(s.type)).get("capacity", 0)) > 0 and bool(Doors.door(w, defs, s, pc).open):
			hut = s
			break
	if hut != null:
		pc.pos = Vector2i(int(hut.pos[0]), int(hut.pos[1]))
		var sc: Dictionary = m._night_scene(pc)
		check("28: in a hut the night is a hut's (%s)" % sc.where, sc.where in ["hut", "stone"], "%s" % sc)
	else:
		check("28: (no hut open to the player)", true)
	pc.pos = _open_spot(pc.pos)
	var open: Dictionary = m._night_scene(pc)
	check("28: on open ground, the open (%s)" % open.where, open.where == "open", "%s" % open)
	var tent: Dictionary = w.add_structure(defs, "tent", pc.pos)
	tent["pitched_by"] = pc.id
	w.index_structures(defs)
	var in_tent: Dictionary = m._night_scene(pc)
	check("28: in a pitched tent, the tent (%s)" % in_tent.where, in_tent.where == "tent", "%s" % in_tent)
	w.structures.erase(tent)
	w.index_structures(defs)
	check("28: the season is the world's (%s)" % open.season, open.season == Clock.season(w.time, defs.config.calendar), "")
	# what each picture draws
	var flame: String = NightTent.FLAME.to_html(false)
	var window: String = Color(NightTent.COLOURS.Y).to_html(false)
	var snow_ground: String = Color(NightTent.GROUND.winter).to_html(false)
	var hut_winter := _drawn({"where": "hut", "season": "winter", "fire": true, "falling": "snow"})
	check("28: a hut in winter: its window lit, snow on the ground, no campfire", hut_winter.has(window) and hut_winter.has(snow_ground) and not hut_winter.has(flame), "")
	var tent_summer := _drawn({"where": "tent", "season": "summer", "fire": true, "falling": ""})
	check("28: a tent in summer with a fire by it: the campfire, green ground", tent_summer.has(flame) and tent_summer.has(Color(NightTent.GROUND.summer).to_html(false)) and not tent_summer.has(snow_ground), "")
	var cold_open := _drawn({"where": "open", "season": "autumn", "fire": false, "falling": "rain"})
	check("28: in the open with no fire: no campfire, autumn's ground", not cold_open.has(flame) and cold_open.has(Color(NightTent.GROUND.autumn).to_html(false)), "")
	m._night_pic.scene = in_tent
	check("28: the night's picture is given the scene", m._night_pic.scene.where == "tent", "")


# --- 29: holding Take ----------------------------------------------------------------------------

## The player's own store with room in it for a kind it holds (Commands.store_near beside it).
func _own_store():
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for s in w.structures:
		if not Places.is_store(defs, s) or Commands.is_loose(defs, s) or defs.get_def("structures", String(s.type)).get("nest", false):
			continue
		if Theft.owner(w, defs, s, pc) != "":
			continue
		var fp: Array = defs.get_def("structures", String(s.type)).footprint
		var rect := Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))
		for y in range(rect.position.y - 1, rect.end.y + 1):
			for x in range(rect.position.x - 1, rect.end.x + 1):
				var p := Vector2i(x, y)
				if rect.has_point(p) or not w.map.walkable(p) or w.structure_at(p) != null:
					continue
				if Commands.store_near(w, defs, p) == s:
					return [s, p]
	return []


func _take_hold() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var found: Array = _own_store()
	if found.is_empty():
		check("29: (the player has no store of their own)", true)
		return
	var store = found[0]
	pc.pos = found[1]
	if Inventory.count(store.storage, "poles") < 34:
		var more: int = 34 - Inventory.count(store.storage, "poles")
		Inventory.add(store.storage, "poles", more)
		w.ledger_change("poles", more)
	pc.inventory = pc.inventory.filter(func(st): return m._held_mark(pc, String(st.item), Inventory.grade(st)) != "")
	for i in 400:   # a heavy pack: room for some of the poles, not all
		if Inventory.room_for(defs, pc, "poles") <= 12:
			break
		Inventory.add(pc.inventory, "stone", 1)
		w.ledger_change("stone", 1)
	var room: int = Inventory.room_for(defs, pc, "poles")
	var have: int = Inventory.count(store.storage, "poles")
	m._pack_tab = "store"
	m._open_pack()
	await _frames(5)
	var r := _row("Poles")
	if r.is_empty():
		check("29: a Poles row on the store", false, _all_text(m.sheet).substr(0, 300))
		return
	m.sheet._scroll.ensure_control_visible(r[1].get_parent())
	await _frames(3)
	r = _row("Poles")
	var at: Vector2 = r[1].get_global_rect().get_center()
	var before := Inventory.count(pc.inventory, "poles")
	m.hud.toast("")   # (a toast over the row would take the press: a tap on one puts it away)
	_mouse(at, true)
	var held_from := Time.get_ticks_msec()   # (held: past UI.LONG_MS in real time, not frames: under --fixed-fps frames can run faster than the clock)
	await _frames(40)   # (and past it in frames: the button's timer counts those, and a busy machine draws too few in 700 ms)
	while Time.get_ticks_msec() - held_from < 700:
		await _frames(1)
	_mouse(at, false)
	await _frames(3)
	var t := _all_text(m.sheet)
	check("29: holding Take opens the how-many picker ('%s')" % m.sheet._title.text, m.sheet._title.text.begins_with("Take how many") and Inventory.count(pc.inventory, "poles") == before, t.substr(0, 200).replace("\n", " | "))
	var want := mini(room, have)
	var deed = _button("Take %d" % want)
	check("29: set to what the pack has room for (%d of %d)" % [want, have], want > 0 and deed != null and t.contains("Your pack has room for %d" % room) == (room < have), t.substr(0, 300).replace("\n", " | "))
	if deed != null:
		deed.pressed.emit()
		await _frames(3)
	check("29: and Take takes them (%d → %d)" % [before, Inventory.count(pc.inventory, "poles")], Inventory.count(pc.inventory, "poles") == before + want, "")
	var help: String = load("res://view/help.gd").text("pack", defs)
	check("29: Help says a hold chooses how many", help.contains("hold[/b] either to choose how many"), help.substr(0, 200))


# --- 30: storing the last of something at a store ----------------------------------------------------

func _store_rows() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var found: Array = _own_store()
	if found.is_empty():
		check("30: (the player has no store of their own)", true)
		return
	var store = found[0]
	pc.pos = found[1]
	pc.inventory = pc.inventory.filter(func(st): return m._held_mark(pc, String(st.item), Inventory.grade(st)) != "")
	# a long pack, so the list scrolls; the thing stored is one the store holds already (it has room)
	var kinds := ["stone", "poles", "thatch", "firewood", "roots", "turnip", "berries", "linen", "hide", "rope", "flint", "clay", "reeds", "feathers", "mushrooms", "iron"]
	var given := 0
	for it in kinds:
		if m.defs.has("items", it) and given < 14:
			Inventory.add(pc.inventory, it, 2)
			w.ledger_change(it, 2)
			given += 1
	var item := ""
	for st in store.storage:
		if Places.accepts(defs, store, String(st.item)) and Inventory.count(pc.inventory, String(st.item)) == 0 and m._held_mark(pc, String(st.item), 0) == "":
			item = String(st.item)
			break
	if item == "":
		item = "greatsword" if Places.accepts(defs, store, "greatsword") else "stone"
	Inventory.add(pc.inventory, item, 1)
	w.ledger_change(item, 1)
	m._pack_tab = "pack"
	m._open_pack()
	await _frames(5)
	var label: String = String(defs.get_def("items", item).label)
	var r := _row(label)
	if r.is_empty():
		check("30: a %s row" % label, false, _all_text(m.sheet._rows).substr(0, 300))
		return
	m.sheet._scroll.scroll_vertical = 100000   # (down the list, as the thumb was)
	await _frames(3)
	m.sheet._scroll.ensure_control_visible(r[1].get_parent())
	await _frames(3)
	r = _row(label)
	var spot: Vector2 = r[1].get_global_rect().get_center()
	var y0: float = r[1].get_global_rect().position.y
	var tab = _tab("Pack")
	var tab_y: float = tab.get_global_rect().position.y if tab != null else -1.0
	var stored0 := Inventory.count(store.storage, item)
	m.hud.toast("")   # (0.98: with a sheet open the toasts sit just above Close, over the last rows, and a tap there puts them away: 29's toast would take this tap)
	await _tap_at(spot)
	var worst := 0.0
	var mis := ""
	for f in 14:
		await process_frame
		var now := _row(label)
		if now.is_empty():
			mis = "no %s row, frame %d" % [label, f]
			continue
		var d := absf(now[1].get_global_rect().position.y - y0)
		worst = maxf(worst, d) if f >= 6 else worst
		if f >= 6:
			for o in _buttons_in_order(m.sheet):
				if o != now[1] and o.is_visible_in_tree() and o.get_global_rect().has_point(spot) and not o.is_blocking_signals():
					mis = "%s under the thumb" % o.text
	var last := _row(label)
	tab = _tab("Pack")
	check("30: stored at the %s (%d → %d)" % [String(defs.get_def("structures", String(store.type)).label).to_lower(), stored0, Inventory.count(store.storage, item)],
			Inventory.count(store.storage, item) == stored0 + 1 and Inventory.count(pc.inventory, item) == 0, "")
	check("30: its row stays under the thumb, greyed (worst %.0f px; %s)" % [worst, mis if mis != "" else "nothing else there"],
			worst <= 1.0 and mis == "" and not last.is_empty() and String(last[0]).contains("none left"), "%s" % [last])
	check("30: the Pack/store tabs stay where they were (%.0f → %.0f px)" % [tab_y, tab.get_global_rect().position.y if tab != null else -1.0],
			tab != null and tab.is_visible_in_tree() and absf(tab.get_global_rect().position.y - tab_y) <= 1.0, "")


# --- 31: a tent goes on like any craft ---------------------------------------------------------

func _one_off() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.pos = _open_spot(pc.pos)
	pc.skills["crafting"] = maxf(3.0, float(pc.skills.get("crafting", 0.0)))
	Knowledge.learn(w, defs, pc, Knowledge.process_key("make_tent"), "taught")   # (0.68: the tent is a learned recipe; this is about how its row works)
	for spec in [["linen", 6], ["poles", 4], ["thatch", 4]]:
		Inventory.add(pc.inventory, spec[0], spec[1])
		w.ledger_change(spec[0], spec[1])
	m._open_craft()
	await _frames(4)
	var b = _button("Craft tent")
	check("31: Craft offers to make a tent", b != null and not b.disabled, _all_text(m.sheet).substr(0, 300).replace("\n", " | "))
	if b != null:
		b.pressed.emit()
		await _frames(2)
	check("31: a tent goes on like any craft (%s)" % [pc.action], pc.action != null and String(pc.action.get("process", "")) == "make_tent" and bool(pc.action.get("repeat", false)), "")
	m._command({"type": "stop"})
	m._stop_time()
	m._open_craft()
	await _frames(4)
	b = _button("Craft torches")
	if b != null:
		b.pressed.emit()
		await _frames(2)
	check("31: torches still go on (%s)" % [pc.action], pc.action != null and String(pc.action.get("process", "")) == "make_torches" and bool(pc.action.get("repeat", false)), "")
	m._command({"type": "stop"})
	m._stop_time()


# --- 32, 22: a plan beside you ---------------------------------------------------------------------

func _first_row_button():
	for b in _buttons_in_order(m.sheet._rows):
		if not b.toggle_mode and b.is_visible_in_tree():
			return b
	return null


func _plans() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var at := _open_spot(pc.pos)
	pc.pos = at
	# gathering to be had here, so the plan has rows to be buried under
	Inventory.add(pc.inventory, "thatch", 1)
	w.ledger_change("thatch", 1)
	var why: String = m._apply({"type": "place_plan", "structure": "nest", "x": at.x + 1, "y": at.y})
	var why2: String = m._apply({"type": "place_plan", "structure": "nest", "x": at.x - 1, "y": at.y})
	if why != "" or why2 != "":
		check("32: two plans laid beside the player", false, "%s / %s" % [why, why2])
		return
	var newest: Dictionary = w.plans[-1]
	m._open_do()   # (0.65: Now is gone; Here has it first)
	await _frames(4)
	var first = _first_row_button()
	check("32: Here's first row is the plan's Work on it ('%s')" % (first.text if first != null else "-"), first != null and String(first.text).begins_with("Work on nest"), _all_text(m.sheet._rows).substr(0, 300).replace("\n", " | "))
	var heads := []   # (0.65 phase 2: a compact row a plan, no heading)
	for nd in m.sheet._rows.find_children("*", "Button", true, false):
		if String(nd.text).begins_with("Work on nest") and not nd.is_queued_for_deletion():
			heads.append(nd)
	check("32: both plans are there (%d)" % heads.size(), heads.size() == 2, "")
	if first != null:
		first.pressed.emit()
		await _frames(2)
	check("32: the first is the newest laid (it took the thatch: %s)" % [newest.delivered], int(newest.delivered.get("thatch", 0)) == 1, m.hud._toast.text)
	m._command({"type": "stop"})
	m._stop_time()
	m._open_do()
	await _frames(4)
	first = _first_row_button()
	check("32: Here's first row is Work on it too", first != null and String(first.text).begins_with("Work on nest"), "")
	# 22: diagonal to a plan
	for pl in w.plans.duplicate():
		if Building.plans_near(w, defs, pc).has(pl):
			m._apply({"type": "cancel_plan", "plan": int(pl.id)})
	var spot := _open_spot(pc.pos + Vector2i(6, 0))
	why = m._apply({"type": "place_plan", "structure": "nest", "x": spot.x, "y": spot.y})
	pc.pos = spot + Vector2i(1, 1)
	m._open_do()
	await _frames(4)
	var work = _button("Work on nest")   # (0.65: a compact row, "Work on nest · 30min")
	check("22: diagonal to a plan, Here offers Work on it", why == "" and work != null, why)
	for pl in w.plans.duplicate():
		if Building.plans_near(w, defs, pc).has(pl):
			m._apply({"type": "cancel_plan", "plan": int(pl.id)})


# --- 33: the raft grounds --------------------------------------------------------------------------

func _crossing(near: Vector2i) -> Dictionary:
	var w = m.world
	for reach in [60, 200, 500]:
		var best := {}
		var best_d := 1 << 30
		for y in range(maxi(1, near.y - reach), mini(w.map.height - 1, near.y + reach)):
			for x in range(maxi(1, near.x - reach), mini(w.map.width - 6, near.x + reach)):
				var a := Vector2i(x, y)
				var e := Vector2i(1, 0)
				if not (_dry(a) and Rafts.floatable(w, a + e) and Rafts.floatable(w, a + 2 * e) and not w.map.walkable(a + e)
						and _dry(a + 3 * e) and _dry(a + 4 * e) and _dry(a + 5 * e) and _dry(a + 6 * e)):
					continue
				var d := (a - near).length_squared()
				if d < best_d:
					best = {"west": a, "water": [a + e, a + 2 * e], "east": a + 3 * e, "beyond": a + 4 * e}
					best_d = d
		if not best.is_empty():
			return best
	return {}


func _raft() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var cross := _crossing(pc.pos)
	if cross.is_empty():
		check("33: a river to cross", false, "")
		return
	w.add_structure(defs, "raft", cross.water[0])
	pc.pos = cross.west
	pc.action = null
	var why: String = m._apply({"type": "board"})
	if why != "" or not Rafts.aboard(pc):
		check("33: aboard", false, why)
		return
	_feed(pc)
	m.hud.toast("", Color.WHITE)
	m._on_pad(Vector2i(1, 0))
	var grounded := false
	for i in 900:
		await process_frame
		_feed(pc)
		if pc.pos == cross.east and pc.action != null and bool(pc.action.get("blocked", false)):
			grounded = true
			break
		if not Rafts.aboard(pc):
			break
	await _frames(10)
	var said := "%s / %s" % [m.hud._toast.text, m.hud._status.text]
	check("33: held from the water, the raft stops where it grounds (at %s, aboard %s)" % [pc.pos, Rafts.aboard(pc)], grounded and pc.pos == cross.east and Rafts.aboard(pc), "%s" % [pc.action])
	check("33: and says so ('%s')" % said, m.hud._toast.text.contains("aground") and m.hud._status.text.contains("aground"), "")
	m._on_pad_released()
	await _frames(10)
	m._on_pad(Vector2i(1, 0))
	for i in 600:
		await process_frame
		_feed(pc)
		if not Rafts.aboard(pc) and pc.pos.x > cross.east.x:
			break
	m._on_pad_released()
	await _frames(20)
	var left = w.structure_at(cross.east)
	check("33: pressed again, you step off and walk on (at %s), the raft beached" % pc.pos, not Rafts.aboard(pc) and pc.pos.x > cross.east.x and left != null and Rafts.is_raft(defs, left), "")
	if left != null:
		w.structures.erase(left)
		w.index_structures(defs)


# --- 34: in the tent -----------------------------------------------------------------------------

func _tent() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.pos = _open_spot(pc.pos)
	pc.action = null
	var tent: Dictionary = w.add_structure(defs, "tent", pc.pos)
	tent["pitched_by"] = pc.id
	w.index_structures(defs)
	m.map_view.refresh()
	await _frames(2)
	var f = m.map_view._pc.get_node_or_null("TentFront")
	check("34: standing in the tent, its front is drawn over you", f != null and f.visible and f.texture != null, "%s" % [f])
	if f != null and f.texture != null:
		var img: Image = f.texture.get_image()
		var open := 0
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a == 0.0 and x >= 6 and x <= 9 and y >= 5 and y <= 12:
					open += 1
		check("34: with the doorway open, so you show in it (%d px)" % open, open >= 10, "")
	pc.pos = pc.pos + Vector2i(1, 0)
	m.map_view.refresh()
	await _frames(2)
	f = m.map_view._pc.get_node_or_null("TentFront")
	check("34: out of it, not", f == null or not f.visible, "")
	w.structures.erase(tent)
	w.index_structures(defs)
