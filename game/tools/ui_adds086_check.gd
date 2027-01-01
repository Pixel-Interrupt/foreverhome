extends SceneTree
## 0.86 playtest notes on the real screen, headless, with the phone's touch guard on:
##  - "Time stops with the tile half laid", laying a stone path as you walk with a part-loaded
##    handcart: the thumb held, then lifted while a tile is being laid (the next step already asked
##    for), finishes that tile alone (no walking on to lay the next), with no runaway stop;
##  - and the same when the frames are slow (real time running out before the tile's own labour,
##    as on the phone in a big world, tired, or with a tree to clear): the tile's game-time labour
##    bounds the finish, not the real-time `lay_most_ms`.
##  - spells you can see: a spell cast on another flies to them with its trail (mend's motes, not only
##    a bolt's), splashes where it lands for longer than the burst, and leaves an afterglow on the
##    caster; a firebolt's are embers, a frost shard's shards; all of it gone after a few seconds.
##  - working tired: a run of gear-making begun below full capacity says "Tired: crafted items likely
##    plain" once, on the play screen as it starts (not on the rows, not every round); fit, nothing.
##  - teaching: the player's own lesson given (Tutor) ends, however it ends (learned, the student
##    walking off, the student breaking off), and the Wait toggle goes off with it, time stopped;
##  - Talk's Offer to teach: a gated skill shows the hours had, a skill they have is offered to improve,
##    and below level 20 the row stays greyed with why;
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_adds086_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Paths := preload("res://sim/systems/paths.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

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


func _finger(down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = down
	ev.position = Vector2(200, 800)
	m._input(ev)


func _press_pad() -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(m.hud.pad.SIZE - 12.0, m.hud.pad.SIZE * 0.5)   # the right arm
	m.hud.pad._gui_input(ev)


func _sheet_text() -> String:
	var out := PackedStringArray()
	for nd in m.sheet.find_children("*", "", true, false):
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(String(nd.text))
	return "\n".join(out)


func _until_still(most: int) -> void:
	for i in most:
		if not m.holding:
			return
		await process_frame


func _state() -> String:
	var a = m.world.pc_entity().action
	return "holding %s, pad held %s, finishing %s, runaways %d, action %s" % [m.holding, m._pad_held, m._finishing_step, m.runaways, a]


## A run of `k` tiles east of somewhere near home that each take a stone path (open, walkable ground).
func _open_run(w, defs, pc, k: int) -> Vector2i:
	for r in range(2, 40):
		for dy in range(-r, r + 1):
			for dx in [-r, r]:
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				var ok := true
				for i in k:
					var q := p + Vector2i(i, 0)
					if not w.map.in_bounds(q) or not w.map.walkable(q) or w.dwelling_at(q) != null or Paths.lay_refusal(w, defs, pc, "stone_path", q, false) != "":
						ok = false
						break
				if ok:
					return p
	return Vector2i(-1, -1)


func _run() -> void:
	m.touch_guard = 1
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	await _frames(10)
	for st in pc.inventory.duplicate():   # (an empty pack: the cart's load is the stones alone)
		w.ledger_change(String(st.item), -int(st.qty))
	pc.inventory.clear()
	Inventory.add(pc.inventory, "handcart", 1)
	w.ledger_change("handcart", 1)
	var stones := 1
	while Inventory.pace_mult(defs, pc) < 1.4 and stones < 400:
		Inventory.add(pc.inventory, "stone", 1)
		w.ledger_change("stone", 1)
		stones += 1
	var pace: float = Inventory.pace_mult(defs, pc)
	check("a part-loaded handcart", pace > 1.1 and pace < 1.9, "pace x%.2f with %d stones" % [pace, stones])
	var start := _open_run(w, defs, pc, 8)
	check("open ground for a stone path", start.x >= 0, "")
	if start.x < 0:
		_end()
		return
	pc.pos = start
	pc.action = null
	check("laying stone paths as you walk", m._apply({"type": "pave", "path": "stone_path"}) == "", "")

	for slow in [false, true]:
		var label := " (slow frames)" if slow else ""
		var before: int = m.runaways
		_finger(true)
		_press_pad()
		var waited := 0
		# held until a tile is being laid with the next step already asked for
		while waited < 3000 and not (pc.action != null and pc.action.has("lay") and pc.action.has("path") and not pc.action.path.is_empty()):
			await process_frame
			waited += 1
		var a_tile: Vector2i = pc.pos
		var queued: bool = pc.action != null and pc.action.has("lay") and not pc.action.path.is_empty()
		check("held, a tile is laid with the next step asked for" + label, queued, _state())
		if slow:
			m.lay_most_ms = 200   # the phone's frames: real time out long before the tile's labour
			pc.action.lay_left = 3 * 3600 - int(pc.action.progress)   # tired, a tree first: three hours of it
		_finger(false)   # the lift (the screen hears it, and lets the pad go)
		await _until_still(20000)
		m.lay_most_ms = 30000
		check("lifted, the tile is finished" + label, Paths.at(w, a_tile) == "stone_path", "%s at %s: %s" % [Paths.at(w, a_tile), a_tile, _state()])
		check("and time stops with no runaway (no \"half laid\")" + label, m.runaways == before and not m.holding, _state())
		check("standing on it: no step on to lay the next" + label, pc.pos == a_tile and Paths.at(w, a_tile + Vector2i(1, 0)) != "stone_path", "at %s from %s" % [pc.pos, a_tile])
		pc.action = null
		await _frames(5)

	# Working tired: the warning when a run starts, once.
	var Quality = load("res://sim/systems/quality.gd")
	var src := FileAccess.get_file_as_string("res://view/main.gd")
	check("no tired warning on the rows", not src.contains("spec[\"gist\"] = TIRED_CRAFT"), "")
	pc.action = null
	pc.ai.erase("pave")
	var club: Dictionary = defs.get_def("processes", "make_club")
	for inp in club.get("inputs", []):
		Inventory.add(pc.inventory, String(inp.item), int(inp.qty) * 4)
		w.ledger_change(String(inp.item), int(inp.qty) * 4)
	for k in pc.needs.keys():
		pc.needs[k] = 100.0
	pc.needs["rest"] = 35.0   # exhausted: capacity 0.7
	pc._stages = {}
	check("worn out, below full capacity", not Quality.fit(defs, pc), "")
	var warned: int = m.tired_warned
	m._start_work("make_club", true)
	check("a club-making run begun tired starts", pc.action != null and String(pc.action.type) == "work", str(pc.action))
	var last := String(m.hud.history[-1].text) if not m.hud.history.is_empty() else ""
	check("it says so once as it starts", m.tired_warned == warned + 1 and last == "Tired: crafted items likely plain", "%d, '%s'" % [m.tired_warned - warned, last])
	var mine := func(ev) -> bool: return ev.kind == "made" and String(ev.data.get("process", "")) == "make_club" and not ev.who.is_empty() and int(ev.who[0]) == pc.id
	var made0: int = w.events.filter(mine).size()
	var frames := 0
	var made := 0
	while frames < 6000 and made < 2 and pc.action != null:
		await process_frame
		frames += 1
		if frames % 60 == 0:
			made = w.events.filter(mine).size() - made0
	check("its rounds don't say it again", made >= 2 and m.tired_warned == warned + 1, "%d made, %d warnings" % [made, m.tired_warned - warned])
	m._stop_time()
	pc.action = null
	for k in pc.needs.keys():
		pc.needs[k] = 100.0
	pc._stages = {}
	m._start_work("make_club", true)
	check("fit, a run says nothing", m.tired_warned == warned + 1, "%d" % (m.tired_warned - warned))
	m._stop_time()
	pc.action = null
	await _frames(5)

	# Teaching: the toggle goes off when the player's lesson ends, however it ends.
	var Tutor = load("res://sim/systems/tutor.gd")
	var pupil = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != pc.id and o.pos != null and not o.ai.has("trader"):
			pupil = o
			break
	if pupil == null:
		check("someone to teach", false, "")
	else:
		pc.skills["crafting"] = 20.0
		for how in ["learned", "walked off", "broke off"]:
			pc.action = null
			pupil.skills["crafting"] = 0.0
			pupil.pos = pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos + Vector2i(0, 1)
			for k in pupil.needs.keys():
				pupil.needs[k] = 100.0
			Tutor._begin(w, defs, pc, pupil, "skill:crafting")
			m._begin()
			await _frames(3)
			check("teaching (%s): the toggle on, time running" % how, pc.action != null and String(pc.action.type) == "tutor" and m.hud.hold_button.button_pressed and m.holding, _state())
			if how == "walked off":
				pupil.action = null
				pupil.pos = pc.pos + Vector2i(6, 0)
			elif how == "broke off":
				pupil.action = null
			var waited := 0
			while waited < 4000 and (pc.action != null or m.hud.hold_button.button_pressed):
				await process_frame
				waited += 1
			await _frames(3)
			check("the lesson over (%s), the toggle goes off and time stops" % how, pc.action == null and not m.hud.hold_button.button_pressed and not m.holding, _state() + ", %d frames" % waited)
		pupil.action = null
		# Talk's Offer to teach fold: progress, improving, the level-20 floor.
		pc.action = null
		pupil.pos = pc.pos + Vector2i(1, 0) if w.map.walkable(pc.pos + Vector2i(1, 0)) else pc.pos + Vector2i(0, 1)
		w.opinions[Vector2i(pupil.id, pc.id)] = 90.0
		pc.skills["magic"] = 12.0
		pupil.skills.erase("magic")
		pupil.learning["magic"] = 10.6
		pc.skills["crafting"] = 25.0
		pupil.skills["crafting"] = 5.0
		m._open_talk(pupil)
		await _frames(10)
		var all := _sheet_text()
		var hours := int(defs.get_def("skills", "magic").teaching_hours_to_unlock)
		check("the magic row shows the hours had", all.contains("Teach %s the craft of magic (10 of %d hours)" % [pupil.name, hours]), all.replace("\n", " | ").substr(0, 1500))
		check("and, at level 12, why not", all.contains("You need level 20 in magic to teach it"), all.replace("\n", " | ").substr(0, 1500))
		check("crafting they have, offered to improve", all.contains("Hone %s's handiwork" % pupil.name), "")
		m.sheet.close()
		# 1.6 (teaching_regard): what they'd think of you for it is on the row
		var thanks := roundi(load("res://sim/systems/gratitude.gd").worth(w, defs, pupil, "skill:magic"))
		m._open_talk(pupil)
		await _frames(10)
		check("and what they'd think of you for it", thanks > 0 and _sheet_text().contains("+%d" % thanks), "+%d: %s" % [thanks, _sheet_text().replace("\n", " | ").substr(0, 1500)])
		if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--shots"):
			root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[OS.get_cmdline_user_args().find("--shots") + 1].path_join("offer_teach.png"))
		m.sheet.close()
		await _frames(4)

	# Spells you can see.
	var fx = m.map_view._fx
	var other = null
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != pc.id and o.pos != null:
			other = o
			break
	if other == null:
		check("someone to cast on", false, "")
		_end()
		return
	other.pos = pc.pos + Vector2i(3, 0)
	m.map_view.refresh()
	await _frames(5)
	for sp in [["mend", "motes"], ["firebolt", "embers"], ["frost_shard", "shards"]]:
		fx._flights.clear()
		fx._bursts.clear()
		fx._afters.clear()
		m.map_view.spell_burst(other.id, sp[0], pc.id)
		var flew: bool = fx._flights.size() == 1
		var trail := String(fx._flights[0].trail) if flew else ""
		check("%s cast on another flies to them" % sp[0], flew and (trail == sp[1] or sp[0] != "mend"), "%s" % [fx._flights])
		check("%s leaves an afterglow on the caster" % sp[0], fx._afters.size() == 1 and int(fx._afters[0].id) == pc.id and String(fx._afters[0].style) == sp[1], "%s" % [fx._afters])
		check("%s splashes where it lands" % sp[0], fx._bursts.size() == 1 and String(fx._bursts[0].splash) == sp[1], "%s" % [fx._bursts])
		var t0: float = fx._t
		while fx._t - t0 < fx.FLIGHT_SECONDS + fx.BURST_SECONDS + 0.2:
			await process_frame
		check("%s's splash outlasts its burst" % sp[0], fx._bursts.size() == 1, "%d" % fx._bursts.size())
		while fx._t - t0 < fx.FLIGHT_SECONDS + maxf(fx.SPLASH_SECONDS, fx.AFTER_SECONDS) + fx.TRAIL_SECONDS + 0.2:
			await process_frame
		check("%s's all gone after a few seconds" % sp[0], fx._bursts.is_empty() and fx._afters.is_empty() and fx._flights.is_empty(), "%d %d %d" % [fx._bursts.size(), fx._afters.size(), fx._flights.size()])
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
