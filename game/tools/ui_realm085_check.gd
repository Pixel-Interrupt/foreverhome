extends SceneTree
## 0.85 (realm) on the real screen, at the phone's portrait size:
##   - fuel: a fire beside you has the firewood row, saying how long one burns; "Add firewood" burns
##     firewood only; charcoal has no row at a fire (1.3: it's for smelting and lanterns);
##   - realm: Realm opens on your own village: people (grown and children), who heads it, its drive in
##     plain words (no theme's label or folk word), its covenant, food days and defences;
##   - roster: the people row opens everyone of the village, a row each with what they fight with
##     (armour, the stance's picture) and the stance; a row is live only for one in sight (tier 1),
##     and a tap on it opens Talk;
##   - prayers: a prayer's line is its god's (a few each, by a hash), never "Amen"; rising from your
##     own prayer says one;
##   - craft: refining crafts (charcoal before iron, spinning before weaving) head the Craft sheet
##     under "Materials", ordered by their steps then time; nothing else is among them.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_realm085_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Commands := preload("res://sim/core/commands.gd")
const Gods := preload("res://sim/systems/gods.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Covenant := preload("res://sim/systems/covenant.gd")
const Children := preload("res://sim/systems/children.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Clock := preload("res://sim/core/clock.gd")
const Villages := preload("res://sim/systems/villages.gd")
const Main := preload("res://view/main.gd")
const Work := preload("res://sim/systems/work.gd")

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


func _live(list: Array) -> Array:
	return list.filter(func(nd): return not nd.is_queued_for_deletion())


func _buttons() -> Array:
	return _live(m.sheet._rows.find_children("*", "Button", true, false))


func _button(start: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(start):
			return b
	return null


## What the sheet says, in tree order (labels and buttons, folded rows too).
func _sheet_text() -> String:
	var out := PackedStringArray()
	for nd in _live(m.sheet.find_children("*", "", true, false)):
		if nd is Label or nd is Button:
			out.append(String(nd.text))
	return "\n".join(out)


## The sheet's headings and compact rows in order: ["h", text] / ["b", text].
func _order() -> Array:
	var out := []
	for nd in _live(m.sheet._rows.find_children("*", "", true, false)):
		if nd is Label and nd.has_meta("heading"):
			out.append(["h", String(nd.text)])
		elif nd is Button and nd.has_meta("compact"):
			out.append(["b", String(nd.text)])
	return out


## A compact button's chips' stat ids (Rows.chip's `stat` meta).
func _stats_of(b: Control) -> Array:
	var out := []
	for nd in b.find_children("*", "HBoxContainer", true, false):
		if nd.has_meta("stat"):
			out.append(String(nd.get_meta("stat")))
	return out


func _give(item: String, qty: int) -> void:
	Inventory.add(m.world.pc_entity().inventory, item, qty)
	m.world.ledger_change(item, qty)


func _clear(item: String) -> void:
	var pc = m.world.pc_entity()
	var have := Inventory.count(pc.inventory, item)
	if have > 0:
		Inventory.take(pc.inventory, item, have)
		m.world.ledger_change(item, -have)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	print("screen %s" % m.get_viewport().get_visible_rect().size)
	await _fuel(w, defs, pc)
	await _realm(w, defs, pc)
	_prayers(w, defs, pc)
	await _craft(w, defs, pc)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- 1. a row for each fuel ---------------------------------------------------------------------

func _fuel(w, defs, pc) -> void:
	var fire = null
	for s in w.structures:
		var sd: Dictionary = defs.get_def("structures", s.type)
		if sd.has("burns") and String(sd.burns.get("fuel", "")) == "" and not bool(sd.burns.get("magic", false)) and Places.area(w, Places.home_id(w, pc)).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			fire = s
			break
	if fire == null:
		check("a fire at home", false)
		return
	var fp: Array = defs.get_def("structures", fire.type).footprint
	pc.pos = Places.free_beside(w, Rect2i(Vector2i(int(fire.pos[0]), int(fire.pos[1])), Vector2i(fp[0], fp[1])), pc.pos)
	m.map_view.refresh()
	_clear("charcoal")
	_clear("firewood")
	_give("charcoal", 2)
	_give("firewood", 3)
	# 1.3 (charcoal_unattended): firewood is a fire's one fuel; charcoal is for smelting and lanterns.
	check("the fuels: firewood alone", m.fuel_items() == ["firewood"], str(m.fuel_items()))
	check("a lantern's fuel: charcoal", m.fuel_items("charcoal") == ["charcoal"], str(m.fuel_items("charcoal")))
	m._open_do()
	await _frames(6)
	var wood := _button("Add firewood")
	check("fuel_firewood_row", wood != null, str(_buttons().map(func(b): return b.text)))
	check("fuel_no_charcoal_row_at_a_fire", _button("Add charcoal") == null, str(_buttons().map(func(b): return b.text)))
	if wood == null:
		return
	var wood_words: String = m._fuel_good_for("firewood", fire, "")
	check("fuel_says_how_long_one_burns", wood_words.begins_with("One burns about"), wood_words)
	check("fuel_no_reserve_charcoal_tip", not wood_words.contains("everyday") and String(m._fuel_gist("firewood", "")) == "", wood_words)
	await _shot("fuel_rows")
	var before := float(fire.get("fuel", 0.0))
	wood.pressed.emit()
	await _frames(4)
	check("fuel_firewood_burns_firewood_only", Inventory.count(pc.inventory, "firewood") == 2 and Inventory.count(pc.inventory, "charcoal") == 2 and float(fire.fuel) > before,
			"firewood %d charcoal %d fuel %s" % [Inventory.count(pc.inventory, "firewood"), Inventory.count(pc.inventory, "charcoal"), fire.fuel])
	m.sheet.close()
	await _frames(3)
	m.sheet.close()
	await _frames(3)
	var why: String = Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": int(fire.id), "item": "charcoal"})
	check("fuel_command_refuses_charcoal_not_carried", why != "" and Inventory.count(pc.inventory, "firewood") == 2, why)
	why = Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": int(fire.id), "item": "stone"})
	check("fuel_command_refuses_what_doesnt_burn", why != "", why)
	why = Commands.apply(w, defs, {"type": "feed_fire", "qty": 1, "fire": int(fire.id), "item": "firewood"})
	check("fuel_command_feeds_the_named_fuel", why == "" and Inventory.count(pc.inventory, "firewood") == 1, why)


# --- 2. and 3. your village, and everyone in it -------------------------------------------------

func _realm(w, defs, pc) -> void:
	var home := Places.home_id(w, pc)
	check("the player has a village", home != "" and w.place_ids.has(home), home)
	if home == "":
		return
	# the drive's words never name a way
	var bad := []
	for th in Bent.ids(defs):
		var t: Dictionary = Bent.theme(defs, th)
		if not Main.DRIVE.has(th):
			bad.append("%s: no words" % th)
			continue
		var words := String(Main.DRIVE[th]).to_lower()
		for k in ["label", "folk"]:
			if words.contains(String(t.get(k, "~")).to_lower()):
				bad.append("%s names its %s" % [th, k])
	check("realm_drive_words_never_name_the_way", bad.is_empty(), str(bad))
	m._open_realm()
	await _frames(8)
	var text := _sheet_text()
	var grown: Array = Places.members(w, home)
	var kids: Array = Children.of_home(w, home)
	var head = Places.head_of(w, defs, home)
	check("realm_people_row", _button("People") != null and text.contains("%d grown" % grown.size()) and text.contains("%d child" % kids.size()), text.left(400))
	check("realm_head_named", head == null or text.contains("%s heads it" % head.name) or (int(head.id) == int(w.pc) and text.contains("You head it")), text.left(400))
	var dw: String = m.drive_words(home)
	check("realm_drive_shown", text.contains("Its drive · " + (dw if dw != "" else "No one way")), text.left(600))
	var cw: String = Covenant.words(w, home)
	check("realm_covenant_shown", text.contains("Its covenant · " + (cw if cw != "" else "None kept.")), text.left(600))
	check("realm_food_and_defences", _reading("Food") != null and _reading("Defences") != null and _button("Food") == null and _button("Defences") == null, text.left(600))   # (1.3.2: read, not pressed)
	var order := _order()
	var first_heading := ""
	for x in order:
		if x[0] == "h":
			first_heading = String(x[1])
			break
	check("realm_your_village_first", first_heading.to_lower() == Villages.name_of(w, home).to_lower(), first_heading)
	await _shot("realm_home")
	# the roster
	var in_sight = null
	for e in grown:
		if int(e.id) != int(w.pc) and int(e.tier) == 1 and e.pos != null:
			in_sight = e
			break
	if in_sight == null:   # (the check needs one: a housemate set down beside the player)
		for e in grown:
			if int(e.id) != int(w.pc) and e.pos != null:
				e.tier = 1
				in_sight = e
				break
	_button("People").pressed.emit()
	await _frames(8)
	check("roster_opens", String(m.sheet._title.text).begins_with("Everyone"), String(m.sheet._title.text))
	var rows: Array = _buttons().filter(func(b): return b.has_meta("compact")) + _readings()   # (1.3.2: you, and whoever is out of sight, are read, not pressed)
	check("roster_a_row_each", rows.size() == grown.size() + kids.size(), "%d rows, %d + %d" % [rows.size(), grown.size(), kids.size()])
	var gear_ok := true
	var live_ok := true
	for e in grown:
		var b := _row_for(rows, "You" if int(e.id) == int(w.pc) else String(e.name))
		if b == null:
			gear_ok = false
			continue
		var st := _stats_of(b)
		var intent := String(e.stance.get("intent", "defensive"))
		if not "armour" in st or not ("intent_" + intent in st):
			gear_ok = false
			print("  %s: %s" % [e.name, st])
		var want_live: bool = int(e.id) != int(w.pc) and int(e.tier) == 1 and e.pos != null
		if (b is Button and not b.disabled) != want_live:
			live_ok = false
			print("  %s: %s, tier %d" % [e.name, "a button" if b is Button else "read", int(e.tier)])
	check("roster_gear_and_stance_chips", gear_ok)
	check("roster_live_only_in_sight", live_ok)
	await _shot("roster")
	if in_sight != null:
		var b := _row_for(rows, String(in_sight.name))
		if b != null and not b.disabled:
			b.pressed.emit()
			await _frames(8)
		check("roster_tap_talks", String(m.sheet._title.text) == String(in_sight.name), String(m.sheet._title.text))
	m.sheet.close()
	await _frames(3)


func _row_for(rows: Array, name: String) -> Control:
	for b in rows:
		var words := String(b.text) if b is Button else String(b.get_meta("reading"))
		if words == name or words.begins_with(name + " · "):
			return b
	return null


## 1.3.2: what is only to be read on the sheet (Sheet.reading).
func _readings() -> Array:
	return m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(h): return h.has_meta("reading") and h.is_visible_in_tree() and not h.is_queued_for_deletion())


func _reading(title: String) -> Control:
	for h in _readings():
		if String(h.get_meta("reading")) == title:
			return h
	return null


# --- 4. prayers ---------------------------------------------------------------------------------

func _prayers(w, defs, pc) -> void:
	var bad := []
	for g in Gods.ids(defs):
		var lines: Array = Gods.god(defs, g).get("prayer_words", [])
		if lines.size() < 3:
			bad.append("%s has %d lines" % [g, lines.size()])
	check("prayers_a_few_lines_a_god", bad.is_empty(), str(bad))
	var keep: Dictionary = pc.ai.get(Gods.KEY, {}).duplicate(true) if pc.ai.get(Gods.KEY) is Dictionary else {}
	var had: bool = pc.ai.has(Gods.KEY)
	var themed := true
	var seen := {}
	for g in Gods.ids(defs):
		pc.ai[Gods.KEY] = {"g": g, "f": 0}
		var lines: Array = Gods.god(defs, g).prayer_words
		var line: String = Gods.prayer_line(w, defs, pc)
		if not line in lines:
			themed = false
		seen[line] = true
		var toast: String = m.prayer_words()
		if not toast.contains(line) or not toast.contains(Gods.name_of(defs, g)):
			themed = false
			print("  %s: %s" % [g, toast])
	check("prayers_themed_by_god", themed)
	# a few lines each, picked by a hash: the same person and day says the same; others vary
	pc.ai[Gods.KEY] = {"g": "sower", "f": 0}
	var a: String = Gods.prayer_line(w, defs, pc)
	check("prayers_steady_for_a_person_and_day", a == Gods.prayer_line(w, defs, pc))
	var lines_seen := {}
	for e in w.living_people():
		lines_seen[Gods.prayer_line(w, defs, e)] = true
	check("prayers_vary_by_person", lines_seen.size() >= 2 or w.living_people().size() < 4, str(lines_seen.keys()))
	pc.ai.erase(Gods.KEY)
	check("prayers_godless_have_lines", Gods.prayer_line(w, defs, pc) in defs.config.gods.get("godless_prayer_words", []), Gods.prayer_line(w, defs, pc))
	check("prayers_never_amen", not seen.has("Amen") and not seen.has("Amen."))
	if had:
		pc.ai[Gods.KEY] = keep


# --- 5. Craft: materials first --------------------------------------------------------------------

func _craft(w, defs, pc) -> void:
	var ch: Array = m.refining_rank("make_charcoal")
	var fe: Array = m.refining_rank("smelt_iron")
	check("craft_charcoal_and_iron_are_materials", not ch.is_empty() and not fe.is_empty(), "%s %s" % [ch, fe])
	check("craft_charcoal_before_iron", not ch.is_empty() and not fe.is_empty() and int(ch[0]) < int(fe[0]), "%s %s" % [ch, fe])
	if defs.has("processes", "spin_wool") and defs.has("processes", "weave_wool_cloth"):
		check("craft_spinning_before_weaving", int(m.refining_rank("spin_wool")[0]) < int(m.refining_rank("weave_wool_cloth")[0]), "%s %s" % [m.refining_rank("spin_wool"), m.refining_rank("weave_wool_cloth")])
	var stray := []
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if m.refining_rank(String(pid)).is_empty():
			continue
		for o in d.outputs:
			var it: Dictionary = defs.get_def("items", String(o.item))
			if it.has("weapon") or "clothing" in it.get("tags", []) or "tool" in it.get("tags", []) or float(it.get("properties", {}).get("nutrition", 0.0)) > 0.0:
				stray.append(pid)
	check("craft_no_gear_or_food_among_materials", stray.is_empty(), str(stray))
	check("craft_a_club_is_not_a_material", not defs.has("processes", "make_club") or m.refining_rank("make_club").is_empty())
	# on the sheet: by a fire, with charcoal's makings and the recipe known
	for pid in ["make_charcoal", "spin_wool", "smelt_iron"]:
		if defs.has("processes", pid):
			Knowledge.learn(w, defs, pc, "process:" + pid, "taught")
	_give("firewood", 8)
	_give("wool", 4)
	_give("drop_spindle", 1)
	m._open_craft()
	await _frames(8)
	var order := _order()
	var heads := order.filter(func(x): return x[0] == "h").map(func(x): return x[1])
	check("craft_materials_heading_first", not heads.is_empty() and heads[0] == "Materials", str(heads))
	# what should be under it: the refining crafts Craft would show, ready first then the rest, each
	# part by steps then time; the compact rows after the heading, in order, are those
	var opts: Array = Work.options(w, defs, pc).filter(func(o): return m._is_craft(String(o[0])) and m._knows_lore(pc, String(o[0])) and not m.refining_rank(String(o[0])).is_empty())
	var ready := opts.filter(func(o): return o[1] == "").map(func(o): return String(o[0]))
	var later := opts.filter(func(o): return o[1] != "" and Knowledge.can_make(defs, pc, String(o[0]))).map(func(o): return String(o[0]))
	var by := func(x, y):
		var a: Array = m.refining_rank(x)
		var b: Array = m.refining_rank(y)
		return int(a[0]) < int(b[0]) or (int(a[0]) == int(b[0]) and (int(a[1]) < int(b[1]) or (int(a[1]) == int(b[1]) and String(a[2]) < String(b[2]))))
	ready.sort_custom(by)
	later.sort_custom(by)
	# 0.91: what can't be made yet waits in the sheet's red fold at the foot, not under the heading
	var want: Array = ready.map(func(pid): return Main._row_words(String(defs.get_def("processes", pid).label)))
	var later_words: Array = later.map(func(pid): return Main._row_words(String(defs.get_def("processes", pid).label)))
	var rows := []
	var inside := false
	for x in order:
		if x[0] == "h":
			inside = x[1] == "Materials"
			continue
		if inside:
			rows.append(String(x[1]).get_slice(" · ", 0))
	var got := rows.slice(0, want.size())
	check("craft_materials_by_steps_then_time", not want.is_empty() and got == want, "%s / %s" % [got, want])
	var all_rows: Array = order.filter(func(x): return x[0] == "b").map(func(x): return String(x[1]).get_slice(" · ", 0))
	var lost: Array = later_words.filter(func(x): return not all_rows.has(x))
	check("craft_materials_not_yet_in_the_sheet", lost.is_empty(), "%s" % [lost])
	check("craft_charcoal_is_shown_there", got.has(Main._row_words(String(defs.get_def("processes", "make_charcoal").label))), str(got))
	print("materials: %s" % str(got))
	await _shot("craft_materials")
	m.sheet.close()
	await _frames(3)
