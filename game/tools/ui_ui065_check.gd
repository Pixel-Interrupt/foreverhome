extends SceneTree
## 0.65: the UI overhaul, phase 1 (playtest: "Our UI is A) very verbose. Wordy. B) lots of
## screen-wide buttons. I'm keen to use more visual indicators"), on the real screen, headless:
##  - Do has no Now tab: Here, Craft, Cast (for anyone who knows magic), Build; it opens on Here the
##    first time and then on the tab last used; Here has no Pack row; Cast has no "The way on";
##  - Craft's rows are compact: "Craft club" (not "Make a club"), a time ("1hr"), the club's stats
##    as chips (melee, damage); the bow's ranged 8, damage, two hands; every row a thumb high;
##  - a loss reads red, a gain green (the chips' numbers);
##  - Build folds what can't be built in three: Not enough materials, Can't build here, Don't
##    know how yet;
##  - Rest: the rest bar with "n/100", "Relax for an hour", "Nap for two hours", "Sleep til
##    rested", and no words under them;
##  - times read "30min", "1hr", "1hr 30min", "2 days";
##  - every need chip on the top bar has its picture;
##  - holding a compact row shows its card.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_ui065_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Palette := preload("res://view/palette.gd")
const Rows := preload("res://view/rows.gd")
const Sheet := preload("res://view/sheet.gd")
const UI := preload("res://view/ui_theme.gd")
const Pictures := preload("res://view/pictures.gd")
const ItemChips := preload("res://view/item_chips.gd")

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
	if n > 20000:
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


func _live(list: Array) -> Array:
	return list.filter(func(c): return not _going(c))


func _going(c: Node) -> bool:
	while c != null and c != m.sheet:
		if c.is_queued_for_deletion():
			return true
		c = c.get_parent()
	return false


func _buttons() -> Array:
	return _live(m.sheet._rows.find_children("*", "Button", true, false))


func _button(start: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start):
			return b
	return null


func _tabs() -> Array:   # 1.3 (do_tab_icons): the bar at the sheet's foot
	return m.sheet.tab_buttons().map(func(b): return [String(b.text), b.button_pressed])


func _folds() -> Array:
	return _buttons().filter(func(b): return b.has_meta("fold")).map(func(b): return String(b.text).strip_edges())


func _open_fold(word: String) -> void:
	for b in _buttons():
		if b.has_meta("fold") and not bool(b.get_meta("fold_open", false)) and String(b.text).contains(word):
			b.pressed.emit()


func _on_button(c: Node) -> bool:
	var p := c.get_parent()
	while p != null and p != m.sheet._rows:
		if p is Button:
			return true
		p = p.get_parent()
	return false


func _chips(b: Button) -> Array:   # [stat id, text, tone] of a compact row's chips
	var out := []
	for h in b.find_children("*", "HBoxContainer", true, false):
		if h.has_meta("chip"):
			out.append([String(h.get_meta("stat", "")), String(h.get_meta("chip")), String(h.get_meta("tone", ""))])
	return out


## A tap as the finger gives it (held `hold_ms`): down, then up where it went down.
func _tap(c: Control, hold_ms := 0) -> void:
	var p: Vector2 = c.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p
	down.global_position = p
	root.push_input(down, true)
	if hold_ms > 0:
		await create_timer(hold_ms / 1000.0).timeout
	else:
		await process_frame
	var up := down.duplicate()
	up.pressed = false
	root.push_input(up, true)


func _give(item: String, qty: int) -> void:
	Inventory.add(m.world.pc_entity().inventory, item, qty)
	m.world.ledger_change(item, qty)


func _run() -> void:
	await _frames(10)
	var w = m.world
	var pc = w.pc_entity()
	m._stop_time()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time   # (no offers over the sheets)
	for k in pc.needs:
		pc.needs[k] = 90.0

	# --- times ---
	check("times: 30min, 1hr, 1hr 30min, 2 days", m._duration(30) == "30min" and m._duration(60) == "1hr" and m._duration(90) == "1hr 30min" and m._duration(2880) == "2 days",
			"%s | %s | %s | %s" % [m._duration(30), m._duration(60), m._duration(90), m._duration(2880)])
	check("the craft words: Make a club -> Craft club, Sew a hide cloak -> Sew hide cloak", m._row_words("Make a club") == "Craft club" and m._row_words("Sew a hide cloak") == "Sew hide cloak", m._row_words("Make a club"))

	# --- Do's tabs ---
	pc.skills["magic"] = maxf(1.0, float(pc.skills.get("magic", 0.0)))
	_give("torch", 1)   # (0.66.1: Here is a tab only with something on it; a torch to light is something)
	m._do_last = ""
	m.hud.do_pressed.emit()
	await _frames(3)
	var tabs := _tabs()
	check("Do opens on Here the first time", m.sheet.visible and m.sheet._title.text == "What to do here" and not tabs.is_empty() and tabs[0] == ["Here", true], str(tabs))
	check("the tabs are Here, Craft, Cast, Build: no Now, Cast not Magic", tabs.map(func(t): return t[0]) == ["Here", "Craft", "Cast", "Build"], str(tabs))
	check("Here has no Pack row", _button("Pack") == null, str(_buttons().map(func(b): return b.text)))
	m._open_craft()
	await _frames(2)
	m.sheet.close()
	m.hud.do_pressed.emit()
	await _frames(2)
	check("Do reopens on the tab last used (Craft)", m.sheet._title.text == "What to make", m.sheet._title.text)
	m._open_magic()
	await _frames(2)
	check("Cast's sheet", m.sheet._title.text == "Cast" and _tabs().any(func(t): return t == ["Cast", true]), m.sheet._title.text)
	m.sheet.close()
	m.hud.do_pressed.emit()
	await _frames(2)
	check("and then on Cast", m.sheet._title.text == "Cast", m.sheet._title.text)
	pc.spells = ["hearthglow", "ward"]
	m._open_magic()
	await _frames(2)
	check("Cast has no The way on fold", not _folds().any(func(f): return f.contains("The way on")), str(_folds()))
	pc.spells = []
	m.sheet.close()

	# --- Craft: compact rows ---
	pc.skills["crafting"] = maxf(5.0, float(pc.skills.get("crafting", 0.0)))
	_give("poles", 3)
	_give("hide", 2)
	m._open_craft()
	await _frames(4)
	var club := _button("Craft club")
	check("Craft says \"Craft club\", not \"Make a club\"", club != null and _button("Make a club") == null, str(_buttons().map(func(b): return b.text)))
	if club != null:
		var ch := _chips(club)
		var dmg := String(m.defs.get_def("items", "club").weapon.damage)
		check("the club's row: a time and the melee and damage chips (%s)" % [ch], club.has_meta("compact") and String(club.text).contains(" · 1hr")
				and ch.any(func(c): return c[0] == "melee") and ch.any(func(c): return c[0] == "damage" and c[1] == dmg), str(ch))
		check("the club's row carries the club", club.get_meta("icon_of", null) == UI.icon(m.defs, "club"))
		check("a compact row is at least a thumb high (%d)" % roundi(club.size.y), club.size.y >= 44.0, "")
		check("and holdable (the folded corner)", club.get_children().any(func(c): return c is Sheet.DogEar))
	var bow := _button("Craft bow")
	if bow != null:
		var ch := _chips(bow)
		var wd: Dictionary = m.defs.get_def("items", "bow").weapon
		check("the bow's row: ranged %d, damage %s, two hands (%s)" % [int(wd.range), String(wd.damage), ch], ch.any(func(c): return c[0] == "ranged" and c[1] == str(int(wd.range)))
				and ch.any(func(c): return c[0] == "damage" and c[1] == String(wd.damage)) and ch.any(func(c): return c[0] == "two_handed"), str(ch))
	else:
		check("the bow's row is there", false, str(_buttons().map(func(b): return b.text)))
	var under := _live(m.sheet._rows.find_children("*", "Label", true, false)).filter(func(l): return not _on_button(l) and l.text != l.text.to_upper() and not l.has_meta("heading") and not l.has_meta("why"))
	check("nothing but a why under Craft's rows", under.is_empty(), str(under.map(func(l): return l.text)))
	var small := _buttons().filter(func(b): return b.is_visible_in_tree() and not b.toggle_mode and b.size.y < 44.0)
	check("every button on Craft is a thumb high", small.is_empty(), str(small.map(func(b): return "%s %d" % [b.text, b.size.y])))
	# holding a row shows its card
	if club != null:
		m.sheet._scroll.ensure_control_visible(club)
		await _frames(3)
		await _tap(club, UI.LONG_MS + 200)
		await _frames(2)
		check("holding a compact row shows its card", m.sheet._detail.visible and m.sheet._detail_title.text == club.text and m.sheet._detail_body.text != "", m.sheet._detail_title.text)
	m.sheet.close()

	# --- red and green ---
	m.sheet.open("Chips")
	m.sheet.chip_line([{"id": "food", "text": Rows.signed(-20)}, {"text": "Warmth +12C 4hr"}, {"id": "damage", "text": "d8"}])
	await _frames(2)
	var labels := _live(m.sheet._rows.find_children("*", "Label", true, false))
	var colour := func(t: String):
		for l in labels:
			if l.text == t:
				return l.get_theme_color("font_color")
		return null
	check("a loss reads red (−20)", Rows.signed(-20) == "−20" and colour.call("−20") == Palette.DANGER, str(colour.call("−20")))
	check("a gain reads green (Warmth +12C 4hr)", colour.call("Warmth +12C 4hr") == Palette.GOOD, str(colour.call("Warmth +12C 4hr")))
	check("a plain stat reads as ink (d8)", colour.call("d8") == Palette.TEXT, str(colour.call("d8")))
	check("a chip with a stat has its picture", m.sheet._rows.find_children("*", "TextureRect", true, false).any(func(t): return t.texture != null))
	# a compact row with a small button at its end (phase 2's Cast and Pack rows): both a thumb wide and high
	var hit := {"row": 0, "side": 0}
	m.sheet.compact({"icon": Pictures.of(m.defs, "spell:hearthglow"), "words": "Hearthglow", "time": "4hr",
			"chips": [ItemChips.cost("food", 20.0), {"text": "Warmth +12C"}], "sub": "Warms you.", "act": func(): hit.row += 1,
			"side": {"icon": Pictures.stat("time"), "text": "Later", "act": func(): hit.side += 1, "body": "A side button's card."}})
	await _frames(3)
	var side: Button = null
	var row: Button = null
	for b in _buttons():
		if b.has_meta("side"):
			side = b
		elif b.has_meta("compact"):
			row = b
	check("a side button sits at the row's right end, a thumb wide and high", side != null and row != null and side.size.x >= 44.0 and side.size.y >= 44.0
			and side.get_global_rect().position.x > row.get_global_rect().end.x - 1.0, "%s %s" % [side.size if side != null else null, row.size if row != null else null])
	if side != null and row != null:
		await _tap(side)
		await _frames(2)
		await _tap(row)
		await _frames(2)
		check("each keeps its own tap", hit.side == 1 and hit.row == 1, str(hit))
		var cost := _chips(row)
		check("a spell's price reads red ([food]−20) and its gain green", cost.any(func(c): return c[0] == "food" and c[1] == "−20" and c[2] == "bad") and cost.any(func(c): return c[1] == "Warmth +12C" and c[2] == "good"), str(cost))
	m.sheet.close()

	# --- Build's folds ---
	for st in pc.inventory.duplicate():
		Inventory.take(pc.inventory, String(st.item), int(st.qty))
		w.ledger_change(String(st.item), -int(st.qty))
	m._open_build_list()
	await _frames(3)
	var folds := _folds()
	# 0.82 (the designer: "Make 'Raise what stands' and Paths collapsible"): those two are folds too
	# 0.91: and a path that can't be laid now waits in Paths' own red "Can't do now" fold
	check("Build folds with the three words only (and Paths, Raise what stands)", not folds.is_empty() and folds.all(func(f): return f.begins_with("Not enough materials") or f.begins_with("Can't build here") or f.begins_with("Don't know how yet") or f.begins_with("Paths (") or f.begins_with("Raise what stands (") or f.begins_with("Can't do now (")) and folds.any(func(f): return f.begins_with("Not enough materials")), str(folds))
	check("an empty pack puts the hut under Not enough materials", folds.any(func(f): return f.begins_with("Not enough materials")), str(folds))
	_open_fold("Not enough materials")
	await _frames(2)
	var hut: Button = null
	for b in _buttons():
		if b.has_meta("compact") and String(b.text).begins_with(String(m.defs.get_def("structures", "hut").label) + " · "):
			hut = b
	check("the hut's row is compact, still tappable (the plan is laid out first, the materials later)", hut != null and not hut.disabled, str(_buttons().map(func(b): return [b.text, b.has_meta("compact"), b.disabled])))
	# 0.66.1 (playtest: "replace the words 'Needs 24 poles and 24 thatch' with icons and numbers inside the button"):
	# what it needs is in the row, each material a red chip while it's short; no words under it
	var hut_need := {}
	for inp in m.defs.get_def("structures", "hut").build.inputs:
		hut_need[String(inp.item)] = int(inp.qty)
	var hut_chips: Array = _chips(hut) if hut != null else []
	check("and its materials are red chips in the row (%s)" % [hut_chips], hut != null and hut_need.values().all(func(q): return hut_chips.any(func(c): return c[1] == str(q) and c[2] == "bad"))
			and not _live(hut.get_parent().find_children("*", "Label", false, false)).any(func(l): return String(l.text).begins_with("Needs ")), "")
	check("the old fold is gone", not folds.any(func(f): return f.begins_with("Can't build yet")), str(folds))
	m.sheet.close()
	# 1.7.1 (last_building_first): the last one placed is the first row under Buildings, its materials at hand or not
	await _last_placed(hut.text if hut != null else "")
	await _trodden_taken_up()
	await _says_real_time()

	# --- Rest ---
	pc.needs["rest"] = 30.0
	m.hud.sleep_pressed.emit()
	await _frames(3)
	var bars := _live(m.sheet._rows.find_children("*", "HBoxContainer", true, false)).filter(func(h): return h.has_meta("bar_row"))
	check("Rest shows the rest bar and 30/100", bars.size() == 1 and bars[0].find_children("*", "ProgressBar", true, false).size() == 1
			and bars[0].find_children("*", "Label", true, false).any(func(l): return l.text == "30/100"), str(bars.size()))
	var rows := _buttons().map(func(b): return String(b.text))
	check("Rest's rows: Relax for an hour, Nap for two hours, Sleep til rested", "Relax for an hour" in rows and "Nap for two hours" in rows and "Sleep til rested" in rows, str(rows))
	check("and the old words are gone", not rows.any(func(t): return t.contains(" · ")) and not _live(m.sheet._rows.find_children("*", "Label", true, false)).any(func(l): return l.text.begins_with("Rest ") and l.text.contains(" of 100")), str(rows))
	under = _live(m.sheet._rows.find_children("*", "Label", true, false)).filter(func(l): return not _on_button(l) and not l.get_parent().has_meta("bar_row") and not l.has_meta("why"))
	check("no descriptions under Rest's rows", under.is_empty(), str(under.map(func(l): return l.text)))
	m.sheet.close()

	# --- the top bar ---
	var missing := []
	for id in m.hud._chips:
		var c: Dictionary = m.hud._chips[id]
		if not c.has("pic") or c.pic.texture == null:
			missing.append(id)
	check("every need chip on the top bar has its picture", missing.is_empty() and not m.hud._chips.is_empty(), str(missing))

	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## 1.7.1 (last_building_first): with an empty pack, place a hut and then another kind from the sheet by the player's
## own taps; each is the first row under Buildings when Build is opened again, and in no fold.
func _last_placed(_hut_row: String) -> void:
	var w = m.world
	var pc = w.pc_entity()
	var Building = load("res://sim/systems/building.gd")
	var Plans = load("res://sim/systems/plans.gd")
	var kinds := ["hut"]
	for id in m.defs.listed("structures"):
		var d: Dictionary = m.defs.get_def("structures", id)
		if kinds.size() < 2 and id != "hut" and d.has("build") and not d.build.get("inputs", []).is_empty() and not d.has("bridge") and not d.has("grows") and not d.has("god_shrine") \
				and not bool(d.get("chest", false)) and not bool(d.get("grave", false)) and Plans.place_refusal(m.defs, pc, id) == "" and not (Plans.needs_plan(m.defs, id) and not Plans.knows(pc, id)):
			kinds.append(id)
	check("two kinds to place in turn", kinds.size() == 2, str(kinds))
	for id in m.defs.listed("structures"):
		var t := String(m.defs.get_def("structures", id).get("turned", ""))
		if t != "":
			check("%s and %s go together, either placed" % [id, t], m._turned_pair(id).has(t) and m._turned_pair(t).has(id) and m._turned_pair(id).size() == 2 and m._turned_pair(t).size() == 2, str([m._turned_pair(id), m._turned_pair(t)]))
	for id in kinds:
		var at := Vector2i(-1, -1)
		for r in range(3, 24):
			for dx in range(-r, r + 1):
				for dy in [-r, r]:
					var p: Vector2i = pc.pos + Vector2i(dx, dy)
					if at.x < 0 and Building.placement_problem(w, m.defs, id, p) == "":
						at = p
		var before: int = w.plans.size()
		m._open_build_list()
		await _frames(2)
		m.sheet.close()
		m._stop_placing()
		m._placing = id
		m._on_map_tapped(at)
		await _frames(1)
		m._on_map_tapped(at)
		await _frames(2)
		check("a %s is planned with nothing in the pack" % id, w.plans.size() == before + 1, "at %s" % at)
		m._open_build_list()
		await _frames(3)
		var label := String(m.defs.get_def("structures", id).label)
		var rows := _buttons().filter(func(b): return b.has_meta("compact") and not b.disabled).map(func(b): return String(b.text))
		var mine := rows.filter(func(t): return t.begins_with(label + " · "))
		var first := ""
		var seen := false
		for c in _live(m.sheet._rows.find_children("*", "", true, false)):
			if c is Label and String(c.text) == "Buildings":
				seen = true
			elif seen and c is Button and c.has_meta("compact"):
				first = String(c.text)
				break
		check("the last one placed comes first under Buildings (%s)" % id, seen and first.begins_with(label + " · "), "%s: first %s, rows %s" % [seen, first, rows])
		check("and is listed once (%s)" % id, mine.count(first) == 1, str(mine))   # (a palisade has a row each way it runs)
		var twins: Array = m._turned_pair(id)
		if twins.size() > 1:
			var top := rows.slice(rows.find(first), rows.find(first) + twins.size())
			check("both ways it runs come first together (%s)" % id, top.size() == twins.size() and top.all(func(t): return t.begins_with(label + " · ")) and top[0] != top[1], str(top))
		m.sheet.close()


## 1.7.1 (worn_path_taken_up): standing on a path feet wore, Build's Paths takes it up, as it does a laid one.
func _trodden_taken_up() -> void:
	var Paths = load("res://sim/systems/paths.gd")
	var w = m.world
	var pc = w.pc_entity()
	var was: Vector2i = pc.pos
	for r in range(1, 30):
		var p: Vector2i = was + Vector2i(r, 0)
		if w.map.in_bounds(p) and w.map.terrain_at(p) in ["grass", "meadow"] and w.structure_at(p) == null and Paths.at(w, p) == "" and Paths.take_up_refusal(w, m.defs, pc, p) == "There's no path here.":
			pc.pos = p
			break
	Paths.set_kind(w, m.defs, pc.pos, "worn_path")
	w.footfall[Paths.index(w, pc.pos)] = 60
	m._open_build_list()
	await _frames(2)
	_open_fold("Paths (")
	await _frames(2)
	var b := _button("Take up the trodden path here")
	check("a trodden path can be taken up", b != null and not b.disabled, str(_buttons().map(func(x): return x.text)).left(600))
	if b != null:
		b.pressed.emit()
		await _frames(2)
	check("and it is gone, with its steps", Paths.at(w, pc.pos) == "" and not w.footfall.has(Paths.index(w, pc.pos)), Paths.at(w, pc.pos))
	check("and the toast says so", m.hud._toast.text.contains("You take up the trodden path"), m.hud._toast.text)
	pc.pos = was
	m.sheet.close()


## 1.7.1 (button_says_real_time; the designer: "the stated duration is about 5h but it only takes about 3h"): a work
## button says how long it will take them: their strength, how they feel, their tool, and a quarry near by all counted.
func _says_real_time() -> void:
	var Work = load("res://sim/systems/work.gd")
	var w = m.world
	var pc = w.pc_entity()
	var was: Dictionary = pc.attributes.duplicate()
	for a in pc.attributes:
		pc.attributes[a] = 17
	Inventory.add(pc.inventory, "steel_pickaxe", 1)
	w.ledger_change("steel_pickaxe", 1)
	m.row_memo = false
	var off := []
	for id in m.defs.ids("processes"):
		var d: Dictionary = m.defs.get_def("processes", id)
		var real: int = roundi(Work.labour_seconds(m.defs, pc, id, w) / 60.0)
		if absi(m._minutes_of(pc, id, d) - real) > 1:
			off.append("%s %d not %d" % [id, m._minutes_of(pc, id, d), real])
	check("every work's button says how long it will really take", off.is_empty(), str(off.slice(0, 8)))
	var dig: Dictionary = m.defs.get_def("processes", "dig_out_ground")
	var plain: int = roundi(float(dig.labour_minutes) * 0.64)
	var mins: int = m._minutes_of(pc, "dig_out_ground", dig)
	check("the strong dig quicker, and the button knows (%d min, not %d)" % [mins, plain], mins < plain * 0.95, "")
	m.sheet.open("Here")
	m._work_rows([["dig_out_ground", "", 1]])
	await _frames(2)
	var b: Button = null
	for x in _buttons():
		if x.has_meta("compact") and String(x.text).contains("Dig the ground out"):
			b = x
	check("the row says it", b != null and String(b.text).contains(m._duration(mins)), b.text if b != null else str(_buttons().map(func(x): return x.text)))
	m.row_memo = true
	m.sheet.close()
	pc.attributes = was
