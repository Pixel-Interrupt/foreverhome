extends SceneTree
## 0.62.1: small things from the overnight phone playtest of 0.61 (build/logs/phone/findings063.md),
## on the real screen, headless, with real taps where the trouble was taps:
##  1. the Pack sheet: four taps at one spot on a row drop that thing and nothing else, and
##     never another (the pile appearing, the rows re-sorting, the header's "Tap Store", a row
##     emptied); the same for Take on the pile's tab, the pile emptied too.
##  2. at a store at home with nothing in the pack that belongs near: no "Put away" button, a
##     muted line.
##  3. a plan's "Work on it" row says what's missing on the row.
##  4. a greyed row in the Do list says why, briefly, on one clipped line.
##  5. the tired hint never sends you to a hut whose door is shut to you.
##  6. "fighting an old guardian" mid-sentence; "treated their own limp".
##  7. a dead body's name stands upright.
##  8. the hunger hint names every food carried.
## 10. a tap on the d-pad is a step: the press and the lift in one frame, and a second tap while
##     the first step lands.
## 11. a redrawn sheet takes taps within SETTLE_MS, even with the phone's slow frames; a sheet
##     just opened takes a tap on its first frame.
## 12. Talk: the gifts are the Kindness tab (1.3, talk_sheet_redo; was one "Give something" row, its own page).
## 15. a pile's sheet says it holds what's dropped, not the storehouse's rule.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_ux0621_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Doors := preload("res://sim/systems/doors.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const EventText := preload("res://view/event_text.gd")
const Sheet := preload("res://view/sheet.gd")

var m
var n := 0
var failed := 0
var started := false
var slow_ms := 0   # (11: the phone's slow frames, as a delay each frame)


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if slow_ms > 0:
		OS.delay_msec(slow_ms)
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
	var kept_pos: Vector2i = m.world.pc_entity().pos
	var kept_pack: Array = m.world.pc_entity().inventory.duplicate(true)
	await _pack()
	await _settle()
	_back(kept_pos, kept_pack)
	await _put_away()
	_back(kept_pos, kept_pack)
	await _plan_row()
	await _why_rows()
	_back(kept_pos, kept_pack)
	_tired()
	_back(kept_pos, kept_pack)
	_words()
	await _dead_label()
	_hunger()
	_back(kept_pos, kept_pack)
	await _dpad()
	_back(kept_pos, kept_pack)
	await _gifts()
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers -----------------------------------------------------------------------------------

func _back(pos: Vector2i, pack: Array) -> void:
	var pc = m.world.pc_entity()
	if m.sheet.visible:
		m.sheet.close()
	pc.pos = pos
	pc.action = null
	pc.inventory = pack.duplicate(true)


func _living(pred: Callable) -> Array:
	return m.world.living_people().filter(func(e): return e.kind == "person" and e.id != m.world.pc and not e.hostile and not e.ai.has("undead") and pred.call(e))


func _beside(e) -> void:
	var w = m.world
	var pc = w.pc_entity()
	e.action = null
	pc.action = null
	for open_ground in [true, false]:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if w.map.walkable(pc.pos + d) and (not open_ground or w.structure_at(pc.pos + d) == null):
				e.pos = pc.pos + d
				e.tier = 1
				return
	e.tier = 1


## Open ground near `from`: walkable, nothing built or planned, no pile, no store or dwelling beside.
func _open_spot(from: Vector2i, room := Vector2i.ZERO) -> Vector2i:
	var w = m.world
	var defs = m.defs
	for r in range(0, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = from + Vector2i(dx, dy)
				if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null or w.dwelling_at(p) != null:
					continue
				if Commands.store_near(w, defs, p) != null or Building.plan_at(w, defs, p) != null:
					continue
				if room != Vector2i.ZERO and not (w.map.walkable(p + room) and w.map.walkable(p + room * 2) and w.structure_at(p + room) == null and w.structure_at(p + room * 2) == null \
						and w.dwelling_at(p + room) == null and w.dwelling_at(p + room * 2) == null):
					continue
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


func _mouse(p: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = p
	ev.global_position = p
	root.push_input(ev, true)


func _tap_at(p: Vector2, same_frame := false) -> void:
	_mouse(p, true)
	if not same_frame:
		await process_frame
	_mouse(p, false)


func _live_buttons(node: Node) -> Array:
	return node.find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion() and b.is_visible_in_tree())


## A row of the list by its words' start: [label text, its button] or [].
func _row(words: String) -> Array:
	for h in m.sheet._rows.find_children("*", "HBoxContainer", true, false):   # (0.65: the Pack's rows are in its Carried fold)
		if h.is_queued_for_deletion() or not h.is_visible_in_tree() or (h.get_parent() != null and h.get_parent().is_queued_for_deletion()):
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


## The Pack's "Tap ... for one" line.
func _header() -> String:
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if not l.is_queued_for_deletion() and String(l.text).begins_with("Tap ") and String(l.text).contains("for one") or String(l.text).begins_with("Tap Drop"):
			return String(l.text)
	return ""


func _qty(item: String, q := -1) -> int:
	var pc = m.world.pc_entity()
	return Inventory.count(pc.inventory, item) if q < 0 else Inventory.count_grade(pc.inventory, item, q)


# --- 1, 15 -------------------------------------------------------------------------------------

func _pack() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var spot := _open_spot(pc.pos)
	if spot.x < 0:
		check("1: open ground with no store by it", false, "none near %s" % pc.pos)
		return
	pc.pos = spot
	pc.action = null
	pc.inventory = pc.inventory.filter(func(st): return m._held_mark(pc, String(st.item), Inventory.grade(st)) != "")   # (what's worn and held stays)
	for spec in [["stone", 3, 0], ["turnip", 2, 0], ["roots", 2, 0], ["poles", 2, 0], ["longbow", 1, 0], ["longbow", 1, 2]]:
		if defs.has("items", spec[0]):
			Inventory.add(pc.inventory, spec[0], spec[1], 0.0, spec[2])
			w.ledger_change(spec[0], spec[1])
	# the order: a fine longbow and a longbow keep their places whichever way the pack holds them
	var a: Array = m._sorted_stacks(pc.inventory).map(func(st): return "%s|%d" % [st.item, Inventory.grade(st)])
	var flipped: Array = pc.inventory.duplicate()
	flipped.reverse()
	var b: Array = m._sorted_stacks(flipped).map(func(st): return "%s|%d" % [st.item, Inventory.grade(st)])
	check("1: the pack's order is one order, ties and all (%s)" % ", ".join(a), a == b, ", ".join(b))
	m._open_pack()
	await _frames(4)
	var r := _row("Stone")
	if r.is_empty():
		check("1: a Stone row", false, _all_text(m.sheet._rows).substr(0, 300))
		return
	m.sheet._scroll.ensure_control_visible(r[1].get_parent())
	await _frames(3)
	r = _row("Stone")
	var spot_px: Vector2 = r[1].get_global_rect().get_center()
	var y0: float = r[1].get_global_rect().position.y
	var header := _header()
	var others := {}
	for it in ["turnip", "roots", "poles", "longbow"]:
		others[it] = _qty(it)
	if OS.has_environment("FH_DEBUG0621"):
		print("  pack: title %s, stone button %s at %s, blocked %s, under: %s" % [m.sheet._title.text, r[1].text, r[1].get_global_rect(), r[1].is_blocking_signals(),
				_live_buttons(root).filter(func(x): return x.get_global_rect().has_point(spot_px)).map(func(x): return x.text)])
	var worst := 0.0
	var mis := ""   # a frame when a press at the spot would have reached another row
	var verbs := {}
	for k in 4:
		await _tap_at(spot_px)
		for f in 12:
			await process_frame
			var now := _row("Stone")
			if now.is_empty():
				mis = "no Stone row after tap %d" % (k + 1)
				continue
			verbs[String(now[1].text)] = true
			var d := absf(now[1].get_global_rect().position.y - y0)
			worst = maxf(worst, d) if f >= 6 else worst
			if d > 1.0 and not now[1].is_blocking_signals():
				var under := ""
				for o in _live_buttons(m.sheet._rows):
					if o.get_global_rect().has_point(spot_px) and o != now[1]:
						under = o.text
				if under != "":
					mis = "tap %d, frame %d: %s under the thumb, open" % [k + 1, f, under]
	check("1: four taps at one spot on Stone ×3 drop three stones and nothing else (stone %d, %s)" % [_qty("stone"), others],
			_qty("stone") == 0 and others.keys().all(func(it): return _qty(it) == int(others[it])),
			"turnip %d roots %d poles %d longbow %d" % [_qty("turnip"), _qty("roots"), _qty("poles"), _qty("longbow")])
	check("1: the row stays under the thumb (worst %.0f px once settled; %s)" % [worst, mis if mis != "" else "never another row open there"], worst <= 1.0 and mis == "", mis)
	var last := _row("Stone")
	check("1: emptied, it is a greyed row where it was ('%s')" % (last[0] if not last.is_empty() else "-"), not last.is_empty() and String(last[0]).contains("none left") and last[1].disabled, "")
	check("1: its button kept its word (%s) and the header its words ('%s')" % [", ".join(verbs.keys()), header.left(40)], verbs.keys() == ["Drop"] and header == "" and _header() == "", _header())   # (0.66.1: no "Tap Drop for one" line any more)
	var pile = Commands.pile_at(w, defs, pc.pos)
	check("1: and the stones are in a pile underfoot", pile != null and Inventory.count(pile.storage, "stone") == 3, "")
	# 15: the pile's sheet
	if pile == null:
		return
	m._pack_tab = "store"
	m._open_pack()
	await _frames(4)
	var t := _all_text(m.sheet)
	# 0.66.1 (playtest: "rinse and repeat that for all the building text"): a pile says nothing of a store's rule
	check("15: the pile's sheet has no store's rule", not t.contains("before the huts") and not t.contains("Keeps") and not t.contains("takes anything"), t.substr(0, 400).replace("\n", " | "))
	# Take: four taps at one spot on the pile's only row; the pile goes with the last stone
	r = _row("Stone")
	if r.is_empty():
		check("1: a Stone row on the pile", false, t.substr(0, 300))
		return
	m.sheet._scroll.ensure_control_visible(r[1].get_parent())
	await _frames(3)
	r = _row("Stone")
	spot_px = r[1].get_global_rect().get_center()
	y0 = r[1].get_global_rect().position.y
	var before := {}
	for it in ["turnip", "roots", "poles", "longbow"]:
		before[it] = Inventory.count(pc.inventory, it)
	worst = 0.0
	mis = ""
	for k in 4:
		await _tap_at(spot_px)
		for f in 12:
			await process_frame
			var now := _row("Stone")
			if now.is_empty():
				mis = "no Stone row after take %d (title %s)" % [k + 1, m.sheet._title.text]
				continue
			if f >= 6:
				worst = maxf(worst, absf(now[1].get_global_rect().position.y - y0))
	var dropped := before.keys().filter(func(it): return Inventory.count(pc.inventory, it) != int(before[it]))
	check("1: four Takes at one spot take the three stones, the pile goes, nothing is dropped (stone %d, %s changed)" % [_qty("stone"), dropped],
			_qty("stone") == 3 and dropped.is_empty() and Commands.pile_at(w, defs, pc.pos) == null, "")
	check("1: and the Take row stays put (worst %.0f px; %s)" % [worst, mis if mis != "" else "always there"], worst <= 1.0 and mis == "" and m.sheet._title.text.begins_with("The pile"), "title %s" % m.sheet._title.text)
	m.sheet.close()
	m._pack_tab = "pack"


# --- 11 ----------------------------------------------------------------------------------------

## A redraw's presses wait SETTLE_MS at most, by the clock, with frames as slow as the phone's.
func _settle() -> void:
	var w = m.world
	var pc = w.pc_entity()
	pc.pos = _open_spot(pc.pos)
	pc.action = null
	Inventory.add(pc.inventory, "stone", 6)
	w.ledger_change("stone", 6)
	m._open_pack()
	await _frames(4)
	var r := _row("Stone")
	if r.is_empty():
		check("11: a Stone row", false, "")
		return
	m.sheet._scroll.ensure_control_visible(r[1].get_parent())
	await _frames(3)
	r = _row("Stone")
	var at: Vector2 = r[1].get_global_rect().get_center()
	await _tap_at(at)   # (the first: the pile comes)
	await _frames(12)
	slow_ms = 300   # (each frame longer than SETTLE_MS: the wait is over at the sheet's first frame)
	await _frames(2)
	var stone0 := _qty("stone")
	_mouse(at, true)
	await process_frame
	_mouse(at, false)
	var t0 := Time.get_ticks_msec()
	var free_at := -1
	var frames := 0
	for f in 20:
		await process_frame
		frames += 1
		var now := _row("Stone")
		if not now.is_empty() and not now[1].is_blocking_signals():
			free_at = Time.get_ticks_msec() - t0
			break
	check("11: redrawn with %d ms frames, the rows take taps again %d frames on (%d ms; at most 2 frames)" % [slow_ms, frames, free_at], free_at >= 0 and frames <= 2, "")
	var stone1 := _qty("stone")
	await _tap_at(at)
	await _frames(3)
	check("11: and a tap then is taken (stone %d → %d → %d)" % [stone0, stone1, _qty("stone")], stone1 == stone0 - 1 and _qty("stone") == stone1 - 1, "")
	slow_ms = 0
	await _frames(12)
	m.sheet.close()
	await _frames(3)
	# a sheet just opened: a tap on its first frame
	var do_b = null
	for b in _live_buttons(m.hud):
		if b.text == "Do":
			do_b = b
	if do_b == null:
		check("11: the Do button", false, "")
		return
	m.world.pc_entity().inventory.append({"item": "torch", "qty": 1, "spoil": 0.0})   # (0.66.1: Here is a tab only with something on it)
	m.world.ledger_change("torch", 1)
	slow_ms = 120
	await _tap_at(do_b.get_global_rect().get_center())
	await process_frame
	var here = null
	for b in _live_buttons(m.sheet._tabbar):   # (1.3: the tabs are the bar at the sheet's foot)
		if b.text == "Here":
			here = b
	var title0: String = m.sheet._title.text
	var found: bool = here != null   # (the tap frees it: a freed button reads as null)
	if found:
		await _tap_at(here.get_global_rect().get_center())
		await _frames(3)
	check("11: Do opened, a tap on its first frame is taken (%s → %s)" % [title0, m.sheet._title.text], found and m.sheet._title.text == "What to do here", "")
	slow_ms = 0
	await _frames(3)
	m.sheet.close()


# --- 2 -----------------------------------------------------------------------------------------

func _put_away() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var home := Places.home_area(w, pc)
	if home.size == Vector2i.ZERO:
		check("2: (the player has no home: nothing to put away)", true)
		return
	var worn: Array = pc.inventory.filter(func(st): return m._held_mark(pc, String(st.item), Inventory.grade(st)) != "")
	var found := false
	var near_ok := false
	for s in w.structures:
		if found and near_ok:
			break
		if not s.has("storage") or Commands.is_loose(defs, s) or not Places.is_store(defs, s):
			continue
		var sp := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if not Places.on_outskirts(w, home, sp):
			continue
		var fp: Array = defs.get_def("structures", s.type).footprint
		for p in [sp + Vector2i(-1, 0), sp + Vector2i(int(fp[0]), 0), sp + Vector2i(0, -1), sp + Vector2i(0, int(fp[1]))]:
			if not w.map.walkable(p) or w.dwelling_at(p) != null or Commands.store_near(w, defs, p) != s:
				continue
			pc.pos = p
			pc.action = null
			for item in ["stone", "poles"] + Array(defs.ids("items")):
				if (found and near_ok) or not defs.has("items", item) or float(defs.get_def("items", item).get("carry_mult", 0.0)) > 1.0:
					continue
				pc.inventory = worn.duplicate(true)
				Inventory.add(pc.inventory, item, 2)
				var plan: Array = Buildings.put_away_plan(w, defs, pc)
				if plan.is_empty():
					continue
				var none_near := plan.all(func(x): return x.to == null)
				if none_near and not found:
					found = true
					m._pack_tab = "pack"
					m._open_pack()
					await _frames(3)
					var t := _all_text(m.sheet)
					var button := _live_buttons(m.sheet._rows).any(func(b): return b.text.begins_with("Put away"))
					check("2: by the %s with %s, which belongs further off: no Put away row, no words (0.66.1)" % [defs.get_def("structures", s.type).label.to_lower(), item],
							not button and not t.contains("Nothing in your pack belongs"), t.substr(0, 300).replace("\n", " | "))
					m.sheet.close()
				elif not none_near and not near_ok:
					near_ok = true
					m._pack_tab = "pack"
					m._open_pack()
					await _frames(3)
					var button := _live_buttons(m.sheet._rows).any(func(b): return b.text.begins_with("Put away"))
					check("2: with %s that belongs right here, the button is there" % item, button, _all_text(m.sheet).substr(0, 300).replace("\n", " | "))
					m.sheet.close()
	if not found and defs.has("structures", "granary"):
		# a granary at the edge of home, away from the huts: stone, carried there, belongs in a hut
		var site := Vector2i(-1, -1)
		for y in range(home.position.y - 3, home.end.y + 3):
			for x in range(home.position.x - 3, home.end.x + 3):
				var p := Vector2i(x, y)
				if site.x >= 0 or Building.placement_problem(w, defs, "granary", p) != "" or not Places.on_outskirts(w, home, p):
					continue
				if w.structures.any(func(o): return o.has("storage") and Buildings.tiles_to(defs, o, p) <= Buildings.PUT_AWAY_REACH + 3):
					continue
				site = p
		if site.x >= 0:
			var g: Dictionary = w.add_structure(defs, "granary", site)
			var fp: Array = defs.get_def("structures", "granary").footprint
			for p in [site + Vector2i(-1, 0), site + Vector2i(int(fp[0]), 0), site + Vector2i(0, -1), site + Vector2i(0, int(fp[1]))]:
				if found or not w.map.walkable(p) or Commands.store_near(w, defs, p) != g:
					continue
				pc.pos = p
				pc.action = null
				pc.inventory = worn.duplicate(true)
				Inventory.add(pc.inventory, "stone", 2)
				var plan: Array = Buildings.put_away_plan(w, defs, pc)
				if plan.is_empty() or not plan.all(func(x): return x.to == null):
					continue
				found = true
				m._pack_tab = "pack"
				m._open_pack()
				await _frames(3)
				var t := _all_text(m.sheet)
				var button := _live_buttons(m.sheet._rows).any(func(b): return b.text.begins_with("Put away"))
				check("2: by a granary at the edge of home with stone, which belongs in a hut further off: no Put away row, no words (0.66.1)",
						not button and not t.contains("Nothing in your pack belongs"), t.substr(0, 300).replace("\n", " | "))
				m.sheet.close()
			w.structures.erase(g)
			w.index_structures(defs)
	if not found:
		var kinds := {}
		for s in w.structures:
			if s.has("storage") and Places.is_store(defs, s) and Places.on_outskirts(w, home, Vector2i(int(s.pos[0]), int(s.pos[1]))):
				kinds[String(s.type)] = true
		check("2: (no store at home where nothing belongs near: tried every one: %s)" % ", ".join(kinds.keys()), near_ok)
	pc.inventory = worn


# --- 3 -----------------------------------------------------------------------------------------

func _plan_row() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var site := Vector2i(-1, -1)
	var c: Vector2i = pc.pos
	for r in range(2, 25):
		if site.x >= 0:
			break
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := c + Vector2i(dx, dy)
				if site.x < 0 and w.map.in_bounds(p) and Building.placement_problem(w, defs, "drying_rack", p) == "" \
						and w.map.walkable(p + Vector2i(0, -1)) and w.structure_at(p + Vector2i(0, -1)) == null and Building.plan_at(w, defs, p + Vector2i(0, -1)) == null:
					site = p
	if site.x < 0 or Building.place(w, defs, "drying_rack", site) != "":
		check("3: a plan laid near the player", false, "%s" % site)
		return
	var pl = w.plans[-1]
	pc.pos = site + Vector2i(0, -1)
	pc.action = null
	var need: Dictionary = Building.missing(defs, pl)
	m._open_do()
	await _frames(3)
	var said := []
	for b in _live_buttons(m.sheet._rows):
		if b.text.begins_with("Work on"):   # (0.66.1: a compact row, what it needs as red chips in it)
			for h in b.find_children("*", "HBoxContainer", true, false):
				if h.has_meta("chip"):
					said.append([String(h.get_meta("chip")), String(h.get_meta("tone", ""))])
	var want := need.keys().map(func(it): return [str(int(need[it])), "bad"])
	check("3: the plan's row shows what it needs before the tap (%s)" % [said], not need.is_empty() and want.all(func(x): return x in said) and said.size() == want.size(), "want %s" % [want])
	m.sheet.close()
	w.plans.erase(pl)


# --- 4 -----------------------------------------------------------------------------------------

func _why_rows() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	# where there's something to gather, a full pack: it can't be gathered
	var Work = load("res://sim/systems/work.gd")
	var from: Vector2i = pc.pos
	var best := Vector2i(-1, -1)
	for r in range(0, 30):
		if best.x >= 0:
			break
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = from + Vector2i(dx, dy)
				if best.x >= 0 or maxi(absi(dx), absi(dy)) != r or not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null:
					continue
				pc.pos = p
				if Work.options(w, defs, pc).any(func(o): return String(defs.get_def("processes", o[0]).get("kind", "")) == "gather" and o[1] == ""):
					best = p
	pc.pos = best if best.x >= 0 else from
	var room: float = Inventory.carry_limit(defs, pc) - Inventory.weight(defs, pc.inventory)
	var per: float = float(defs.get_def("items", "stone").get("weight", 1.0))
	Inventory.add(pc.inventory, "stone", maxi(1, int(room / maxf(0.1, per))))
	m._open_do()
	await _frames(3)
	var greyed := _live_buttons(m.sheet._rows).filter(func(b): return b.disabled)
	var all_greyed: Array = m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return b.disabled and not b.is_queued_for_deletion())
	var told := 0
	var full := ""
	var long := ""
	var untold := []
	for b in all_greyed:
		var why = null
		for l in b.get_parent().get_children() + b.find_children("*", "Label", true, false):   # (0.82: inside the row's button)
			if l is Label and l.has_meta("why"):
				why = l
		if why == null:
			untold.append(b.text)
			continue
		told += 1
		if String(why.text).contains("too full"):
			full = "%s: %s" % [b.text, why.text]
		if why.autowrap_mode != TextServer.AUTOWRAP_OFF or not why.clip_text or why.text.length() > int((load("res://view/sheet.gd") as Script).get_script_constant_map().get("WHY_MAX", 64)):
			long = why.text
	check("4: every greyed row in Do → Here says why on it (%d of %d)" % [told, all_greyed.size()], not all_greyed.is_empty() and told == all_greyed.size(), "%d shown; not saying why: %s" % [greyed.size(), untold])
	check("4: one line, clipped, short", long == "", long)
	check("4: with the pack full, a gathering says so on its row ('%s')" % full, full != "", "")
	m.sheet.close()


# --- 5 -----------------------------------------------------------------------------------------

func _tired() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var shut = null
	var at := Vector2i(-1, -1)
	for s in w.structures:
		if shut != null:
			break
		if not Doors.is_dwelling(defs, s) or Doors.door(w, defs, s, pc).open:
			continue
		var r := Doors.rect(defs, s)
		for p in [r.position + Vector2i(-1, 0), r.position + Vector2i(r.size.x, 0), r.position + Vector2i(0, r.size.y), r.position + Vector2i(0, -1)]:
			if w.map.in_bounds(p) and w.map.walkable(p) and w.dwelling_at(p) == null:
				shut = s
				at = p
				break
	if shut == null:
		check("5: a hut shut to the player", false, "none")
		return
	pc.pos = at
	var words := _tired_words()
	var label := String(defs.get_def("structures", shut.type).label).to_lower()
	# the dwelling the words send you to, if any, must be open to you
	var named_open := true
	if words.begins_with("Sleep, best in the "):
		named_open = false
		for s in w.structures:
			if Doors.is_dwelling(defs, s) and Doors.door(w, defs, s, pc).open and words.begins_with("Sleep, best in the %s" % String(defs.get_def("structures", s.type).label).to_lower()):
				named_open = true
	check("5: beside %s (shut to you): '%s'" % [Doors.whose_words(w, defs, shut), words], words != "Sleep, best in the hut." and named_open and (words.begins_with("Sleep, best") or words.contains("ask") or words == "Find somewhere to sleep."), "the %s" % label)   # (0.85 playtest: no "their doors are shut to you")
	# at home: your own
	var home := Places.home_area(w, pc)
	var mine = null
	for s in w.structures:
		if Doors.is_dwelling(defs, s) and Doors.lives_in(w, defs, s, pc):
			mine = s
			break
	if mine != null:
		var r := Doors.rect(defs, mine)
		pc.pos = r.position
		words = _tired_words()
		check("5: in your own: '%s'" % words, words.begins_with("Sleep, best in your "), "%s" % home)


## The tired hint as the status line has it (the code before 0.62.1 had one line for it).
func _tired_words() -> String:
	if "_sleep_memo" in m:
		m._sleep_memo = ["", null]
	for id in m.defs.ids("needs"):
		if String(m.defs.get_def("needs", id).change.driver) == "awake":
			return m._hint(id)
	return ""


# --- 6 -----------------------------------------------------------------------------------------

func _words() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var them := _living(func(e): return true)
	if them.is_empty():
		check("6: someone", false, "")
		return
	var g = them[0]
	var name0: String = g.name
	g.name = "An old guardian"
	var kept_target = pc.combat.get("target", null)
	pc.combat["target"] = g.id
	var foe: String = m._foe_words(pc, [])
	var hit := EventText.sentence({"kind": "attacked", "who": [g.id, pc.id], "data": {}}, w, defs)
	check("6: mid-sentence, '%s'; at its start, '%s'" % [foe, hit.substr(0, 40)], foe == "an old guardian" and hit.begins_with("An old guardian"), "")
	g.name = name0
	if kept_target == null:
		pc.combat.erase("target")
	else:
		pc.combat["target"] = kept_target
	var inj := ""
	for id in defs.ids("injuries"):
		inj = id
		break
	var own := EventText.sentence({"kind": "treated", "who": [g.id], "data": {"by": g.id, "injury": inj}}, w, defs)
	var other := EventText.sentence({"kind": "treated", "who": [pc.id, g.id], "data": {"by": pc.id, "injury": inj}}, w, defs)
	check("6: '%s' / '%s'" % [own, other], own.begins_with("%s treated their own " % g.name) and other.begins_with("%s treated %s's " % [pc.name, g.name]), "")


# --- 7 -----------------------------------------------------------------------------------------

func _dead_label() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var mv = m.map_view
	var near := _living(func(e): return e.tier == 1 and e.pos != null and mv._people.has(e.id))
	if near.is_empty():
		check("7: someone drawn on the map", false, "")
		return
	var e = near[0]
	_beside(e)
	e.alive = false
	await _frames(4)
	var spr: Sprite2D = mv._people.get(e.id)
	var l: Label = mv._labels.get(e.id)
	var rot: float = l.get_global_transform().get_rotation() if l != null else 99.0
	var above: bool = l != null and l.get_global_rect().get_center().y < spr.global_position.y if spr != null else false
	check("7: %s dead: the body lies (%.2f rad), the name stands (%.2f rad), over it" % [e.name, spr.rotation if spr != null else -1.0, rot],
			spr != null and is_equal_approx(spr.rotation, PI * 0.5) and absf(rot) < 0.01 and above, "")
	e.alive = true
	await _frames(3)
	check("7: alive again, upright both", spr != null and is_zero_approx(spr.rotation) and absf(l.get_global_transform().get_rotation()) < 0.01, "")
	pc.action = null


# --- 8 -----------------------------------------------------------------------------------------

func _hunger() -> void:
	var w = m.world
	var pc = w.pc_entity()
	pc.inventory = pc.inventory.filter(func(st): return float(m.defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) <= 0.0)
	Inventory.add(pc.inventory, "turnip", 3)
	Inventory.add(pc.inventory, "roots", 10)
	m._eat_memo = ["", null]
	var words: String = m._eat_hint()
	check("8: '%s'" % words, words.contains("3 turnips") and words.contains("10 roots"), "")


# --- 10 ----------------------------------------------------------------------------------------

func _dpad() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var spot := _open_spot(pc.pos, Vector2i(1, 0))
	if spot.x < 0:
		check("10: open ground to step on", false, "")
		return
	pc.pos = spot
	pc.action = null
	m.map_view.centre()
	await _frames(3)
	var pad: Control = m.hud.pad
	var r := pad.get_global_rect()
	var right := r.position + Vector2(r.size.x * 0.85, r.size.y * 0.5)
	await _tap_at(right, true)   # the press and the lift in one frame
	await _frames(40)
	check("10: a tap, press and lift in one frame, is a step (%s → %s)" % [spot, pc.pos], pc.pos == spot + Vector2i(1, 0) and pc.action == null, "%s" % [pc.action])
	pc.pos = spot
	pc.action = null
	await _frames(3)
	await _tap_at(right)
	await _frames(2)
	await _tap_at(right)   # while the first step lands
	await _frames(60)
	check("10: two quick taps are two steps (%s → %s)" % [spot, pc.pos], pc.pos == spot + Vector2i(2, 0) and pc.action == null, "%s" % [pc.action])


# --- 12 ----------------------------------------------------------------------------------------

func _gifts() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	var them := _living(func(e): return e.pos != null)
	if them.is_empty():
		check("12: someone to talk to", false, "")
		return
	var who = them[0]
	_beside(who)
	for item in ["berries", "turnip", "hide", "wool", "yarn", "dried_berries", "rabbit_pelt"]:
		if defs.has("items", item):
			Inventory.add(pc.inventory, item, 2)
	var gifts: Array = Kindness.gifts(w, defs, pc, who)
	# 1.3 (talk_sheet_redo): the gifts are the Talk sheet's Kindness tab, no longer a "Give something"
	# row on the one page; on the Ask tab, where Talk opens, there is no gift row at all
	m._open_talk(who)
	await _frames(3)
	var on_ask := _live_buttons(m.sheet._rows).filter(func(b): return String(b.text).begins_with("Give") and (String(b.text) == "Give something" or String(b.text).contains("(you have")))
	var tab: Button = null
	for t in m.sheet.tab_buttons():
		if String(t.get_meta("tab")) == "kindness":
			tab = t
	check("12: %d gifts to hand: no gift rows on Ask, a Kindness tab" % gifts.size(), gifts.size() > 1 and on_ask.is_empty() and tab != null and not tab.has_meta("tab_greyed"), "%d on Ask" % on_ask.size())
	if tab == null:
		return
	await _tap_at(tab.get_global_rect().get_center())
	await _frames(3)
	var rows := _live_buttons(m.sheet._rows).filter(func(x): return String(x.text).begins_with("Give "))
	# (what you wear or hold is folded above the rest, a row each once opened: main._talk_kindness)
	var worn: int = gifts.filter(func(g): return m._worn_or_held(pc, String(g[0]), int(g[3]))).size()   # (0.84 folk: anything worn or held, spares or no)
	var fold_ok: bool = worn == 0 or _live_buttons(m.sheet._rows).any(func(x): return String(x.text).contains("What you're wearing or holding (%d)" % worn))
	check("12: a tap on Kindness, a row a gift (%d, %d worn folded)" % [rows.size(), worn], m._talk_tab == "kindness" and rows.size() == gifts.size() - worn and fold_ok,
			"%d gifts, %d rows, %d worn, fold %s" % [gifts.size(), rows.size(), worn, fold_ok])
	m.sheet.close()
