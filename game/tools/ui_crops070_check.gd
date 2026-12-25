extends SceneTree
## 0.70: the new crops and the ground on the real screen (systems/soil.gd): the Do sheet on a
## tired field (the sowings with the ground's share, rice folded with why: a paddy; no manure to
## spread: 0.79); a field's own line (a tap) naming its ground; the paddy's Do sheet; Recipes
## (oat porridge, rye bread, pottage); the Almanac's crop pages; Help (Farming: the ground,
## paddies).
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_crops070_check.gd -- --world-dir /abs/dir
## `-- --shots /abs/dir` (under xvfb-run at 411x888, not headless): pictures for the review.
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_crops070.py runs it.

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Soil := preload("res://sim/systems/soil.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Chores := preload("res://view/chores.gd")
const Help := preload("res://view/help.gd")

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


func _give(w, e, item: String, k: int) -> void:
	Inventory.add(e.inventory, item, k)
	w.ledger_change(item, k)


## A 2x2 site near `from` on dry open ground, water touching it (`wet`) or none within two tiles.
func _site(w, from: Vector2i, wet: bool) -> Vector2i:
	for r in range(0, 90):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := from + Vector2i(dx, dy)
				var ok := true
				var water := false
				for y in range(p.y - 2, p.y + 4):
					for x in range(p.x - 2, p.x + 4):
						var q := Vector2i(x, y)
						if not w.map.in_bounds(q):
							ok = false
							continue
						var inner: bool = x >= p.x and x < p.x + 2 and y >= p.y and y < p.y + 2
						var ring: bool = x >= p.x - 1 and x <= p.x + 2 and y >= p.y - 1 and y <= p.y + 2
						if inner and (not w.map.walkable(q) or w.map.has_tag(q, "water") or w.map.has_tag(q, "forest")):
							ok = false
						if ring and w.structure_at(q) != null:
							ok = false
						if w.map.has_tag(q, "water"):
							if ring:
								water = true
							elif not wet:
								ok = false
				if ok and water == wet:
					return p
	return Vector2i(-1, -1)


func _run() -> void:
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._new_world_due = false   # (a fresh world dir: no setup screen over the world it has made)
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	await _frames(2)
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400   # (no offers over the sheets)
	var cal: Dictionary = defs.config.calendar
	var yd := Clock.year_days(cal)
	w.time = ((Clock.day(w.time) / yd) * yd + 2) * Clock.DAY + 10 * Clock.HOUR   # spring
	if Clock.day(w.time) * Clock.DAY + 10 * Clock.HOUR < w.time:
		w.time += yd * Clock.DAY
	m._season_seen = Clock.season(w.time, cal)
	m._season_due = ""
	m.season_card.visible = false
	var dry := _site(w, pc.pos, false)
	var wet := _site(w, pc.pos, true)
	check("sites for a field and a paddy near home", dry.x >= 0 and wet.x >= 0, "%s %s" % [dry, wet])
	var f: Dictionary = w.add_structure(defs, "field", dry)
	f["soil"] = 520
	f["grew"] = "barley"
	f["grew_run"] = 2
	var p: Dictionary = w.add_structure(defs, "field", wet)
	for it in ["oats_seed", "rye_seed", "rice_seed", "barley_seed", "cabbage_seed"]:
		_give(w, pc, it, 8)
	pc.action = null
	pc.pos = dry
	Tiers.update(w, defs)
	m.map_view.refresh()
	# --- Do on a tired field ---
	m._open_do()
	await _frames(4)
	var t := _all_sheet_text()
	check("Do offers no Spread manure (0.79)", not t.contains("manure"), t.substr(0, 900))
	check("a sowing's share of a full crop is a chip (barley 66%, rye 90%)", t.contains("66%") and t.contains("90%"), t.substr(0, 1200))
	var held: String = Farming.describe(w, defs, "sow_barley", pc)
	check("held, a sowing says the ground and that barley again takes more", held.contains("Ground: tired (52%)") and held.contains("the same again takes more"), held)
	check("rice is folded with why: a paddy", t.contains("paddy"), t.substr(0, 1500))
	await _shot("01_do_tired_field")
	m.sheet._scroll.scroll_vertical = 100000
	await _shot("02_do_tired_field_folded")
	m.sheet.close()
	# --- a tap on the field: its line names the ground ---
	var line: Array = Chores.field_line(w, defs, f)
	check("a field's own line names its ground", String(line[1]).contains("Ground: "), String(line[1]))
	m.hud.toast(String(line[1]), line[2], 6.0)
	await _shot("03_field_line")
	# --- the paddy ---
	pc.pos = wet
	Tiers.update(w, defs)
	m.map_view.refresh()
	m._open_do()
	await _frames(4)
	t = _all_sheet_text()
	check("on a paddy, Sow rice is offered", t.contains("Sow rice") and not t.contains("wants a paddy"), t.substr(0, 1200))
	await _shot("04_do_paddy")
	m.sheet.close()
	# --- Recipes ---
	var seen := ""
	m._open_recipes()
	await _frames(4)
	for b in m.sheet.find_children("*", "Button", true, false):
		if String(b.text).contains("At a lit fire") and not b.is_queued_for_deletion():
			b.pressed.emit()
			break
	await _frames(4)
	seen += _all_sheet_text()
	check("Recipes lists rye bread and pottage", seen.contains("Rye bread") and seen.contains("Pottage"), "%d chars" % seen.length())
	await _shot("05_recipes")
	m.sheet.close()
	# --- Almanac and Help ---
	for k in ["crop:rice", "crop:rye", "crop:oats", "crop:cabbage", "crop:onion", "crop:carrot", "item:pottage", "item:rye_bread", "item:oats"]:
		var words: String = m._almanac_words(k)
		check("the almanac has a page for %s" % k, words.length() > 20, words)
	check("rice's page says paddy", String(m._almanac_words("crop:rice")).contains("paddy"))
	check("rye's page says it minds tired ground hardly", String(m._almanac_words("crop:rye")).contains("hardly less"), m._almanac_words("crop:rye"))
	var known := {}
	for k in ["crop:rice", "crop:rye", "crop:oats", "crop:cabbage", "crop:onion", "crop:carrot"]:
		known[k] = 0
	m.almanac.open(known, m._almanac_words, "crop:rice")
	await _shot("06_almanac_rice")
	m.almanac.visible = false
	var h: String = Help.text("farming", defs)
	check("Help: Farming says the ground and paddies, and no manure", h.contains("The ground") and h.contains("Paddies") and not h.contains("anure") and not h.contains("0.70"), h.substr(0, 300))
	check("Help lists the new crops with their seasons", h.contains("Rye") and h.contains("sown in spring or summer"), h.substr(0, 600))
	m.help_screen.open("farming")
	await _shot("07_help_farming")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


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
