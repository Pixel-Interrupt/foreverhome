extends SceneTree
## The flags of what the player said yes to (sim/systems/flags.gd `asked`; view/minimap.gd,
## map_view.gd, flag_marks.gd; playtest: "people want me to build shit and I can't find it, if I
## accept a request put a flag on the minimap as well as the main map"), on the real screen:
##  - a hand with someone's plan, accepted from the offer's sheet, puts a pennant with "Help <who>
##    build the <what>" at the plan's middle on the minimap and on the big map; a tap on it reads it
##    (no Remove: it comes down by itself);
##  - kept by the player's hand, it comes down; a second promise let lapse (the plan finished by
##    them) and a third let run out (broken) take theirs down too, and a plan given up takes it at once;
##  - an ask for help (someone sick in another village) answered "I'll come" is a pledge, and its
##    flag stands where the sick one is, with an arrow at the screen's edge toward it while it is
##    out of sight; the sickness passing releases the pledge and the flag;
##  - the other words given (a service, a quarrel, a call to arms, work set) each have a flag;
##  - the player's own flag stays as placed through all of it, and the save holds no asked flag.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_flag0721_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Places := preload("res://sim/systems/places.gd")
const Flags := preload("res://sim/systems/flags.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Asks := preload("res://sim/systems/asks.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Building := preload("res://sim/systems/building.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Sight := preload("res://sim/systems/sight.gd")
const Social := preload("res://sim/systems/social.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const MapView := preload("res://view/map_view.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
	preload("res://view/sheet.gd").guard_ms = 0   # 0.93: this check taps a card the frame it opens; the cards' tap guard is held by ui_ui093_check
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 40000:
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


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _going(c: Node) -> bool:
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _button(start: String) -> Button:
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if not _going(b) and String(b.text).begins_with(start) and b.is_visible_in_tree():
			return b
	return null


func _text() -> String:
	var labels: Array = m.sheet.find_children("*", "Label", true, false).filter(func(l): return not _going(l) and l.is_visible_in_tree())
	return " | ".join(labels.map(func(l): return String(l.text)))


func _touch(at: Vector2, down: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = down
	ev.position = at
	m.minimap._view_input(ev)


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A drying rack planned for `who` in the player's home ground, the `skip`-th free spot nearest the
## player (so the first is on the screen).
func _plan_for(w, defs, who, skip: int) -> Dictionary:
	var pc = w.pc_entity()
	var home := Places.area(w, Places.home_id(w, pc))
	var spots := []
	for y in range(home.position.y, home.end.y):
		for x in range(home.position.x, home.end.x):
			var at := Vector2i(x, y)
			if maxi(absi(at.x - pc.pos.x), absi(at.y - pc.pos.y)) >= 3 and Building.placement_problem(w, defs, "drying_rack", at) == "":
				spots.append(at)
	spots.sort_custom(func(a, b): return (a - pc.pos).length_squared() < (b - pc.pos).length_squared() if (a - pc.pos).length_squared() != (b - pc.pos).length_squared() else (a.y < b.y or (a.y == b.y and a.x < b.x)))
	for at in spots.slice(skip):
		if Building.placement_problem(w, defs, "drying_rack", at) == "" and Building.place(w, defs, "drying_rack", at, who.id) == "":
			return w.plans[-1]
	return {}


## Offers `who`'s plan to the player and accepts it from the offer's sheet.
func _accept_plan(w, defs, who, plan: Dictionary) -> bool:
	w.opinions[Vector2i(who.id, w.pc)] = 60.0
	who.ai.erase("offered_at")
	Offers.make(w, defs, who, {"what": "help_me", "plan": int(plan.id)})
	m._open_offer()
	await _frames(3)
	var b := _button("Accept")
	if b == null:
		return false
	b.pressed.emit()
	await _frames(4)
	if m.sheet.visible:
		m.sheet.close()
		await _frames(2)
	return w.pc_entity().ai.has("promise")


func _materials(w, defs, plan: Dictionary) -> void:
	for inp in defs.get_def("structures", plan.type).build.inputs:
		var short := int(inp.qty) - int(plan.delivered.get(inp.item, 0))
		if short > 0:
			plan.delivered[inp.item] = int(inp.qty)
			w.ledger_change(inp.item, short)


func _on_minimap(tile: Vector2i) -> int:
	return m.minimap.flag_at(m.minimap.to_view(Vector2(tile) + Vector2(0.5, 0.5)) - Vector2(0.0, 4.0))


func _open_minimap() -> void:
	if not m.minimap.visible:
		m.minimap.toggle()
	await _frames(4)
	m.minimap.set_zoom(4.0)
	await _frames(3)


func _close_minimap() -> void:
	if m.minimap.visible:
		m.minimap.toggle()
	await _frames(2)


func _run() -> void:
	m._new_world_due = false
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m._close_new_world()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = 1 << 40   # (no offers but the ones made here)
	await _frames(2)
	# --- the player's own flag, placed first ----------------------------------------------------------
	var mine_tile: Vector2i = pc.pos + Vector2i(-3, 2)
	check("the player places a flag of their own", m._command({"type": "flag", "x": mine_tile.x, "y": mine_tile.y, "note": "Left raft here"}))
	var mine: Array = Flags.all(w).duplicate(true)
	check("nothing asked yet: no asked flag", Flags.asked(w, defs).is_empty())
	# --- a hand with their plan -------------------------------------------------------------------------
	var helper = null
	for o in Places.members(w, Places.home_id(w, pc)):
		if o.id != w.pc and o.kind == "person" and o.alive and o.tier == 1:
			helper = o
			break
	check("someone at home to offer", helper != null)
	if helper == null:
		_finish()
		return
	var plan := _plan_for(w, defs, helper, 0)
	check("they have a plan", not plan.is_empty())
	var ok: bool = await _accept_plan(w, defs, helper, plan)
	check("the offer of a hand with their plan accepted from its sheet: a promise", ok, str(pc.ai.get("promise")))
	var asked: Array = Flags.asked(w, defs)
	var r: Rect2i = Offers.promise_rect(w, defs, pc)
	var mid: Vector2i = r.position + r.size / 2
	var note := "Help %s build the drying rack" % helper.name
	check("a flag goes up at the plan's middle, saying what and for whom", asked.size() == 1 and String(asked[0].note) == note and Vector2i(int(asked[0].x), int(asked[0].y)) == mid,
			"%s, the plan at %s" % [str(asked), r])
	check("the big map draws it at once, with its note", m.map_view._flags_sig.contains(note))
	check("and it is one of the big map's flags: a pennant at its tile", m.map_view._asked.size() == 1 and MapView.flag_foot(m.map_view._asked[0]) == MapView.flag_foot({"x": mid.x, "y": mid.y}))
	check("the player's own flag is untouched", Flags.all(w) == mine)
	await _shot("map_plan_flag")
	await _open_minimap()
	check("the minimap shows it where the plan is", not asked.is_empty() and _on_minimap(mid) == int(asked[0].id) and m.minimap.asked_flags().size() == 1, "%d" % _on_minimap(mid))
	check("and the player's own flag beside it", _on_minimap(mine_tile) == int(mine[0].id))
	await _shot("minimap_plan_flag")
	var at: Vector2 = m.minimap.to_view(Vector2(mid) + Vector2(0.5, 0.5)) - Vector2(0.0, 4.0)
	_touch(at, true)
	_touch(at, false)
	await _frames(4)
	var t := _text()
	check("a tap on it reads it", m.sheet.visible and String(m.sheet._title.text).contains(note), "'%s'" % m.sheet._title.text)
	check("it can't be taken away: no Remove (it comes down by itself; 0.99's text pass dropped saying so)", _button("Remove flag") == null and t.contains("You said you'd help."), t.substr(0, 200))
	await _shot("asked_flag_card")
	check("its button goes back to the map", m.sheet.close_button.text == "Back to the map", m.sheet.close_button.text)   # (1.5: in Close's place, as every page's)
	m.sheet.close_button.pressed.emit()
	await _frames(4)
	check("back to the minimap", m.minimap.visible and not m.sheet.visible)
	# kept: the player's hand on it
	_materials(w, defs, plan)
	Building.add_labour(w, defs, pc, plan, Clock.HOUR / 4)
	Offers.hour(w, defs)
	await _frames(20)
	check("kept by the player's hand: the promise is done", not pc.ai.has("promise"), str(pc.ai.get("promise")))
	check("kept: the flag is down on the big map", m.map_view._asked.is_empty() and not m.map_view._flags_sig.contains(note))
	check("kept: and on the minimap", _on_minimap(mid) != Flags.ASKED_ID and m.minimap.asked_flags().is_empty())
	check("kept: the player's flag stays", Flags.all(w) == mine and _on_minimap(mine_tile) == int(mine[0].id))
	await _close_minimap()
	# lapsed: they finish it themselves first
	var plan2 := _plan_for(w, defs, helper, 3)
	ok = await _accept_plan(w, defs, helper, plan2)
	check("a second promise: its flag", ok and Flags.asked(w, defs).size() == 1)
	_materials(w, defs, plan2)
	Building.add_labour(w, defs, helper, plan2, int(Building.labour_of(defs, plan2) * Clock.HOUR) + 60)
	check("the plan built by them: the flag goes at once, before the hour", Flags.asked(w, defs).is_empty())
	var n0: int = w.events.size()
	Offers.hour(w, defs)
	await _frames(20)
	check("the promise lapses", not pc.ai.has("promise") and w.events.slice(n0).any(func(ev): return String(ev.kind) == "promise_lapsed"))
	check("lapsed: no flag on either map", m.map_view._asked.is_empty() and not m.map_view._flags_sig.contains("Help "))
	# broken: let run out
	var plan3 := _plan_for(w, defs, helper, 6)
	ok = await _accept_plan(w, defs, helper, plan3)
	check("a third promise: its flag", ok and Flags.asked(w, defs).size() == 1)
	pc.ai.promise.until = w.time - 1
	n0 = w.events.size()
	Offers.hour(w, defs)
	await _frames(20)
	check("let run out: broken, and its flag down", not pc.ai.has("promise") and w.events.slice(n0).any(func(ev): return String(ev.kind) == "promise_broken") and m.map_view._asked.is_empty())
	check("the player's flag still as placed", Flags.all(w) == mine)
	# --- an ask for help: a pledge ----------------------------------------------------------------------
	var sick = null
	var home := Places.home_id(w, pc)
	var best := 1 << 30
	for id in w.entity_ids():
		var e = w.entities[id]
		var pid := Places.home_id(w, e)
		if e.kind == "person" and e.alive and id != w.pc and pid != home and pid != "" and w.place_ids.has(pid) and not Places.is_group_home(pid) and not e.ai.has("trader"):
			var d: int = Sight._dist(Sight.where(w, e), pc.pos)
			if d > 40 and d < best:
				best = d
				sick = e
	check("someone in another village, out of sight", sick != null)
	if sick == null:
		_finish()
		return
	var asker = sick
	for o in Places.members(w, Places.home_id(w, sick)):
		if o.id != sick.id and o.kind == "person" and o.alive:
			asker = o
			break
	Disease.fall_ill(w, defs, sick, "fever")
	pc.skills["medicine"] = 3.0
	var p := {"kind": Asks.KIND, "need": "sick", "from": asker.id, "nm": asker.name, "who": sick.id, "place": Places.home_id(w, sick), "what": "fever", "deadly": 0, "hours": Asks.HOURS_HEAL}
	check("they ask the player's help", Petitions.arrive(w, defs, p))
	m._open_petition()
	await _frames(3)
	var go := _button("I'll come")
	check("I'll come is open", go != null and not go.disabled, _text().substr(0, 300))
	if go != null:
		go.pressed.emit()
		go.pressed.emit()   # (0.69.1: a second tap decides it)
	await _frames(4)
	if m.sheet.visible:
		m.sheet.close()
		await _frames(2)
	check("said yes: a pledge", pc.ai.has("pledge") and int(pc.ai.pledge.get("who", -1)) == sick.id, str(pc.ai.get("pledge")))
	asked = Flags.asked(w, defs)
	var pnote := ("%s is sick and asked for help" % sick.name) if asker == sick else ("%s asked for help: %s is sick" % [asker.name, sick.name])
	var where: Vector2i = Sight.where(w, sick)
	check("the pledge's flag stands where the sick one is, saying who asked and why", asked.size() == 1 and String(asked[0].note) == pnote and Vector2i(int(asked[0].x), int(asked[0].y)) == where,
			"%s, them at %s" % [str(asked), where])
	await _frames(20)
	check("the big map has it", m.map_view._flags_sig.contains(pnote))
	var arrow: Array = m.map_view.arrow_for(MapView.flag_foot(asked[0])) if not asked.is_empty() else []
	var vp: Rect2 = m.get_viewport().get_visible_rect()
	var cam = m.map_view._camera
	var on_screen: Vector2 = (arrow[0] - cam.get_screen_center_position()) * cam.zoom + vp.size * 0.5 if not arrow.is_empty() else Vector2(-1, -1)
	var band: Vector2 = m.map_view.name_band
	check("out of sight: an arrow just inside the screen's edge, clear of the bar and the pad", not arrow.is_empty() and vp.grow(-8.0).has_point(on_screen) and on_screen.y > band.x + 8.0 and on_screen.y < band.y - 8.0,
			"%s %s, the map between %s" % [str(arrow), on_screen, band])
	if not arrow.is_empty():
		var toward: Vector2 = (MapView.flag_foot(asked[0]) - arrow[0]).normalized()
		check("pointing toward the flag", toward.dot(arrow[1]) > 0.95, "%s v %s" % [toward, arrow[1]])
	check("a flag on the screen has no arrow", m.map_view.arrow_for(cam.get_screen_center_position() + Vector2(0.0, 6.0)).is_empty())
	await _shot("map_arrow")
	await _open_minimap()
	check("the minimap shows the pledge's flag", not asked.is_empty() and _on_minimap(where) == int(asked[0].id))
	await _shot("minimap_pledge_flag")
	await _close_minimap()
	# the person moved (carried home, say): the flag goes with them
	if sick.pos != null and sick.tier == 1:
		pass
	else:
		var hm: Vector2i = Places.area(w, Places.home_id(w, sick)).get_center()
		check("far off, the flag is at their home's middle", where == hm, "%s v %s" % [where, hm])
	# the saved world holds no asked flag; the player's flag is kept
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	var txt := JSON.stringify(d)
	check("the save holds no asked flag (worked out, never kept)", not txt.contains(pnote) and txt.contains("Left raft here"))
	# released: the fever gone before you got there
	for c in sick.conditions.duplicate():
		if String(c.id) == "fever":
			sick.conditions.erase(c)
	n0 = w.events.size()
	Asks.hour(w, defs)
	await _frames(20)
	check("the sickness passed: the pledge released", not pc.ai.has("pledge") and w.events.slice(n0).any(func(ev): return String(ev.kind) == "pledge_released"), str(pc.ai.get("pledge")))
	check("released: its flag down, and its arrow", Flags.asked(w, defs).is_empty() and m.map_view._asked.is_empty() and not m.map_view._flags_sig.contains(pnote))
	check("the player's flag still as placed", Flags.all(w) == mine)
	# --- the other words given: each has its flag (as the state stands, set here) --------------------
	var vid := Places.home_id(w, sick)
	var vname: String = Places.label(w, vid)
	var cases := [
		[{"svc": "healer", "task": "heal", "kind": "sick", "for": asker.id, "who": sick.id, "place": vid, "t": w.time, "until": w.time + Clock.DAY}, "Heal %s at %s" % [sick.name, vname]],
		[{"svc": "hunter", "task": "guard", "kind": "service", "for": asker.id, "who": -1, "place": vid, "x": 5, "y": 6, "t": w.time, "until": w.time + Clock.DAY}, "Guard %s" % vname],
		[{"svc": "hunter", "task": "bring", "kind": "service", "for": asker.id, "who": -1, "place": vid, "want": 4, "done": 0, "t": w.time, "until": w.time + Clock.DAY}, "Bring game to %s" % vname],
		[{"kind": "quarrel", "for": asker.id, "who": -1, "a": asker.id, "b": sick.id, "place": vid, "t": w.time, "until": w.time + Clock.DAY}, "Talk with %s and %s" % [asker.name, sick.name]],
	]
	for row in cases:
		pc.ai["pledge"] = row[0]
		asked = Flags.asked(w, defs)
		check("a pledge (%s): its flag says \"%s\"" % [String(row[0].get("task", row[0].kind)), row[1]], asked.size() == 1 and String(asked[0].note) == row[1], str(asked))
	pc.ai.erase("pledge")
	var h = w.entities.get(int(w.homestead))
	h.ai["defend"] = [{"id": 1, "p": vid, "on": -1, "nm": "a band", "n": 3, "t": w.time, "at": 0, "d": home, "k": "ally", "ans": "come", "pc": 1, "pct": 0, "res": "", "ids": [], "tg": -1, "there": 0, "hd": w.pc}]
	asked = Flags.asked(w, defs)
	check("I'll come to a call to arms: \"Defend %s\" where those called wait" % vname, asked.size() == 1 and String(asked[0].note) == "Defend %s" % vname and Places.area(w, vid).grow(4).has_point(Vector2i(int(asked[0].x), int(asked[0].y))), str(asked))
	h.ai.defend[0].res = "kept"
	check("judged: its flag down", Flags.asked(w, defs).is_empty())
	h.ai.erase("defend")
	var bond = Social.form(w, "employer", asker.id, pc.id, {})
	bond.state["task"] = {"process": "chop_firewood", "rounds": 2, "due": w.time + Clock.DAY}
	asked = Flags.asked(w, defs)
	check("work set by an employer: \"Bring ... to %s\"" % asker.name, asked.size() == 1 and String(asked[0].note).begins_with("Bring ") and String(asked[0].note).ends_with(" to %s" % asker.name), str(asked))
	bond.state.erase("task")
	check("handed over: its flag down", Flags.asked(w, defs).is_empty())
	check("through it all the player's flag is as placed", Flags.all(w) == mine)
	_finish()
