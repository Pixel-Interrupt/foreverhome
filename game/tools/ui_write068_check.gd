extends SceneTree
## 0.68: calligraphy, hemp, paper and ink on the real screen (systems/calligraphy.gd, hemp.gd):
## the Do sheet's Plans (Read: a plan by what it teaches; Write a plan with the paper and ink
## carried) and Hemp (Lay in the water; Lift the hemp beside it); the Write a plan sheet (each
## thing known with its chance); the writing's status and bar; the Pack's plan rows by what they
## teach and a plan's card; a plan on the Trade sheet; Recipes, the Almanac and Help.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_write068_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_write068.py runs it.

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Cal := preload("res://sim/systems/calligraphy.gd")
const Hemp := preload("res://sim/systems/hemp.gd")
const Help := preload("res://view/help.gd")
const Palette := preload("res://view/palette.gd")

const BRIDGE := "structure:stone_bridge"
var FORGE := "structure:forge"     # (the first and second learnable things the player doesn't know)
var GRANARY := "structure:granary"

var m
var n := 0
var failed := 0
var started := false
var shots := ""


func _initialize() -> void:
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
	if n > 20000:
		print("FAIL timed out")
		quit(1)
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	if shots == "":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _give(w, e, item: String, k: int, plan := "") -> void:
	Inventory.add(e.inventory, item, k, 0.0, 0, Inventory.NO_EN, plan)
	w.ledger_change(item, k)


## A walkable bank beside open water, nearest `from`.
func _bank(w, defs, from: Vector2i) -> Vector2i:
	for r in range(1, 80):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null and Hemp.water_beside(w, defs, p).x >= 0:
					return p
	return Vector2i(-1, -1)


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	if is_instance_valid(m.title):
		m.title.queue_free()
	# two things the player doesn't know, for plans to read (any world: the player's knows some)
	var unknown: Array = Cal.learnable(defs).filter(func(k): return k != BRIDGE and Cal.kind_of(k) == "structure" and not Cal.knows(w, defs, pc, k))   # (1.5: buildings' plans: read under Build)
	if unknown.size() < 2:   # (a world where the player knows every building: two forgotten, in this copy only)
		for k in Cal.learnable(defs):
			if unknown.size() >= 2:
				break
			if k != BRIDGE and Cal.kind_of(k) == "structure" and not k in unknown:
				pc.ai["plans"] = pc.ai.get("plans", []).filter(func(p): return String(p) != Cal.id_of(k))
				unknown.append(k)
	if unknown.size() < 2 or unknown.any(func(k): return Cal.knows(w, defs, pc, k)):
		check("two things the player doesn't know", false, "%s" % [unknown])
		quit(1)
		return
	FORGE = String(unknown[0])
	GRANARY = String(unknown[1])
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400   # (no offers over the sheets)
	var cal: Dictionary = defs.config.calendar
	var yd := Clock.year_days(cal)
	w.time = ((Clock.day(w.time) / yd) * yd + int(cal.seasons.find("summer")) * int(cal.season_days) + 2) * Clock.DAY + 10 * Clock.HOUR
	m._season_seen = Clock.season(w.time, cal)   # (no "Summer has arrived" card over the sheets)
	m._season_due = ""
	m.season_card.visible = false
	pc.skills["calligraphy"] = 22.0
	Cal.learn(w, defs, pc, BRIDGE, "taught")
	_give(w, pc, "paper", 2)
	_give(w, pc, "ink", 2)
	_give(w, pc, "written_plan", 1, FORGE)
	_give(w, pc, "written_plan", 2, GRANARY)
	_give(w, pc, "hemp_stalks", 10)
	var bank := _bank(w, defs, pc.pos)
	check("there is water near home", bank.x >= 0)
	pc.pos = bank
	Tiers.update(w, defs)
	# --- Do: Plans (Craft, 0.83.3) and Hemp (Here) ---
	m._open_build_list()   # (1.5, written_plans_tabs: a building's plan is read under Build)
	await _frames(4)
	var t := _sheet_text()
	check("Build offers a plan to read by what it teaches", t.contains("Read: " + Cal.thing_words(defs, FORGE)), t)
	m._open_craft()
	await _frames(4)
	t = _sheet_text()
	check("Craft offers Write a plan, with the paper and ink carried", t.contains("Write a plan") and t.contains("×%d" % Inventory.count(pc.inventory, "paper")), t.substr(0, 600))
	m.sheet._scroll.scroll_vertical = 100000
	await _shot("01_craft_plans")
	m._open_do()
	await _frames(4)
	t = _sheet_text()
	check("Here has no plans now", not t.contains("Write a plan") and not t.contains("Read: "), t.substr(0, 600))
	check("Do offers to lay the hemp in the water", t.contains("Lay in the water"), t.substr(0, 600))
	m.sheet._scroll.scroll_vertical = 100000   # (the Plans and Hemp rows, at the list's end, for the picture)
	await _shot("01_do_plans")
	# --- Write a plan ---
	m._open_write(func(): m.sheet.close())
	await _frames(4)
	t = _sheet_text()
	check("Write a plan lists what you know, with your chance", t.contains("Stone bridge") and t.contains("%"), t.substr(0, 600))
	check("and not what everyone knows", not t.contains("Hut"), t.substr(0, 600))
	await _shot("02_write_sheet")
	m.sheet.close()
	check("the writing begins", m._command({"type": "write_plan", "plan": BRIDGE}))
	m._begin()
	await _frames(30)
	m._stop_time()
	await _frames(2)
	m._refresh_hud()
	check("the status says what's being written", _hud_text().contains("Writing a plan"), _hud_text().substr(0, 300))
	await _shot("03_writing")
	# finish it
	pc.ai["write"]["until"] = w.time
	m._command({"type": "wait", "hours": 1})
	var wrote: bool = Inventory.count_plan(pc.inventory, "written_plan", BRIDGE) > 0 or w.events.any(func(ev): return ev.kind == "plan_ruined")
	check("the writing ends in a plan or a spoiled sheet", wrote)
	# --- Pack rows and the card ---
	if Inventory.count_plan(pc.inventory, "written_plan", BRIDGE) == 0:
		_give(w, pc, "written_plan", 1, BRIDGE)
	m._open_pack()
	await _frames(4)
	t = _sheet_text()
	check("the Pack lists plans by what they teach", t.contains(Cal.label(defs, FORGE) + " ×1") and t.contains(Cal.label(defs, GRANARY) + " ×2"), t.substr(0, 800))
	await _shot("04_pack_plans")
	m._plan_card(FORGE)
	await _frames(4)
	t = _sheet_text()
	check("a plan's card says what it teaches and that reading uses it up", t.contains(Cal.thing_words(defs, FORGE)) and t.contains("uses it up"), t.substr(0, 600))
	await _shot("05_plan_card")
	m.sheet.close()
	# --- Read it ---
	check("reading a plan from Do", m._command({"type": "read", "item": "written_plan", "plan": FORGE}) and Cal.knows(w, defs, pc, FORGE))
	check("and it's used up", Inventory.count_plan(pc.inventory, "written_plan", FORGE) == 0)
	# --- Hemp in the water ---
	check("laying the hemp", m._command({"type": "ret", "qty": 10}))
	m._open_do()
	await _frames(4)
	t = _sheet_text()
	check("Do offers to lift the hemp beside it", t.contains("Lift the hemp"), t.substr(0, 600))
	m.sheet._scroll.scroll_vertical = 100000
	await _shot("06_hemp_in_water")
	m.sheet.close()
	# --- Trade: a plan on offer ---
	var orrin = null
	for id in w.entity_ids():
		if w.entities[id].name == "Orrin":
			orrin = w.entities[id]
	if orrin != null:
		_give(w, orrin, "written_plan", 1, "structure:stone_house")
		pc.pos = Places.free_beside(w, Rect2i(orrin.pos, Vector2i.ONE), orrin.pos)
		Tiers.update(w, defs)
		m._open_trade(orrin)
		await _frames(4)
		t = _sheet_text()
		check("the Trade sheet shows a plan by what it teaches", t.contains("Plan: stone house"), t.substr(0, 900))
		await _shot("07_trade_plan")
		m.sheet.close()
	# --- Recipes, Almanac, Help ---
	var seen := ""
	for fold in ["By hand, anywhere", "At a lit fire"]:
		m._open_recipes()
		await _frames(4)
		for b in m.sheet.find_children("*", "Button", true, false):
			if String(b.text).contains(fold) and not b.is_queued_for_deletion():
				b.pressed.emit()
				break
		await _frames(4)
		seen += _all_sheet_text()
	check("Recipes lists the paper and ink", seen.contains("Paper ×3") and seen.contains("Ink pot ×1") and seen.contains("Hemp pulp ×1") and seen.contains("Rope ×"), "%d chars" % seen.length())
	await _shot("08_recipes")
	m.sheet.close()
	for k in ["item:paper", "item:ink", "item:hemp_stalks", "crop:hemp", "item:written_plan"]:
		var words: String = m._almanac_words(k)
		check("the almanac has a page for %s" % k, words.length() > 20, words)
	for k in ["calligraphy", "hemp"]:
		var h: String = Help.text(k, defs)
		check("Help: %s" % k, h.length() > 200 and not h.contains("0.68"), h.substr(0, 200))
	m.help_screen.open("calligraphy")
	await _shot("09_help_calligraphy")
	# 0.99 (help_tabs_reorg; the designer: "put a section break between the top tabs... and the subtabs...
	# and make the main tabs full caps or a different colour"): sections in capitals, a rule, then "Topics"
	var hs = m.help_screen
	var secs: Array = hs._group_buttons
	check("Help: the sections are in capitals, in the accent colour", not secs.is_empty() and secs.all(func(b): return String(b.text) == String(b.text).to_upper() and b.get_theme_color("font_color") == Palette.HEARTH), str(secs.map(func(b): return b.text)))
	var rules: Array = hs.find_children("*", "ColorRect", true, false).filter(func(r): return r.has_meta("help_rule") and r.is_visible_in_tree())
	check("Help: a rule between the sections and the topics, and Topics over them", rules.size() == 1 and hs._topics_head.is_visible_in_tree() and hs._topics_head.text == "Topics" and rules[0].get_global_rect().position.y > hs._groups_row.get_global_rect().end.y - 1.0 and hs._topics_row.get_global_rect().position.y > rules[0].get_global_rect().end.y, "")
	m.help_screen.open("hemp")
	await _shot("10_help_hemp")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _hud_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.hud]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


## Every label in the sheet, shown or scrolled out of sight.
func _all_sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)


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
