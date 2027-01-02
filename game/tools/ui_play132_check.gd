extends SceneTree
## 1.3.2 (the screens after a first play of 1.3.1), on the real screen (411 x 888). Scenario names
## (`play132::<name>`) are the ledger's proof:
##  - smelter_sheet: the designer's four steps at a smelter: firewood got, the smelter opened, the wood put in
##    and the switch on, and back with more; what each shows, and its fire never fed with the charring wood;
##  - store_tab_words: beside a home store and a chest the Pack sheet's tabs read Pack, Storage, Chest, and
##    Village, whole, and each one's count is in its tab;
##  - talk_pinned_line: a line between the list and the pinned Chat on every Talk tab, and none on a sheet
##    with nothing pinned at its foot;
##  - equip_buttons_low: Equip reads at the top (picture, what it does, what you have now), its buttons at the foot;
##  - dye_plants_seen: woad and weld show on meadow and madder at the wood's edge, a few and never one a tile, each
##    in its own seasons, gone where picked; the walk pays for a look only every eight tiles;
##  - home_prices: News's Prices begins with your own village, as its prices stand, with the same chips;
##  - do_tabs_quick: Craft's and Build's closed folds are filled when opened, with the very rows they had; and what
##    can be worked at is worked out once for the tabs, afresh when anything changes;
##  - realm_home_tidy: no chip at the top, who makes the pacts said by name under Pacts, Food and Defences read and
##    not pressed, and You first in the Grown list, nobody there greyed;
##  - realm_no_map: no Map button on either tab;
##  - realm_pact_back: a pact's, a village's, and a band's page go back to the Realm tab they came from by the
##    button where Close is;
##  - realm_village_order: the villages seen on your map nearest first, then the rest by name, whatever is heard of
##    them (--world-dir with that third world in it: Erivass, then the others by name, Lirithen among them);
##  - recipes_known_shown: a dyer who isn't a friend: one greyed line for the recipes they know and you don't, dyeing
##    by its name, every one in the card a hold shows, and what it takes; no hollow art named; gone once a friend
##    (--world-dir with the designer's third world of that day in it: by Grunnok, id 13333);
##  - toasts_wait_sheets: news waits behind an open sheet and shows when it closes; the urgent shows over it, and
##    so does the answer to a tap in it; what was up before it opened goes behind it;
##  - fight_closes_sheets: set upon with a sheet open: it closes; Stance opened during the fight stays;
##  - first_tap_counts: a notification up as a sheet opens doesn't take the first tap on the row under it;
##  - two_things_counted: felling says its poles and its firewood each by their own count;
##  - no_summer_flash: ground dug out in winter, its new edge piece remaking the tiles, leaves the land in snow
##    at once, not for the next look to put back;
##  - a_lost_tap_is_logged: a tap on a row does what the row says, at once after the sheet opens too; one that
##    comes to nothing is known to have;
##  - toasts_wait_dream: from the night's end till the help dream is closed no toast shows; then they do;
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_play132_check.gd -- --world-dir /abs/dir --no-new-world --help-dreams [--only a,b] [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Charring := preload("res://sim/systems/charring.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Social := preload("res://sim/systems/social.gd")
const Tiers := preload("res://sim/systems/tiers.gd")

const HelpDreams := preload("res://sim/systems/help_dreams.gd")
const Clock := preload("res://sim/core/clock.gd")
const Chest := preload("res://sim/systems/chest.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Tools := preload("res://sim/systems/tools.gd")
const UI := preload("res://view/ui_theme.gd")
const TileArt := preload("res://view/tile_art.gd")
const Sheet := preload("res://view/sheet.gd")
const Farming := preload("res://sim/systems/farming.gd")
const News := preload("res://sim/systems/news.gd")
const Pacts := preload("res://sim/systems/pacts.gd")
const Known := preload("res://sim/systems/known.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const Dark := preload("res://sim/systems/dark.gd")

const SCENARIOS := ["smelter_sheet", "store_tab_words", "talk_pinned_line", "equip_buttons_low",
		"dye_plants_seen", "home_prices", "do_tabs_quick", "realm_home_tidy", "realm_no_map", "realm_pact_back", "realm_village_order", "recipes_known_shown",
		"toasts_wait_dream", "toasts_wait_sheets", "fight_closes_sheets", "first_tap_counts", "two_things_counted", "no_summer_flash", "a_lost_tap_is_logged"]

const DYER := 13333   # Grunnok, in the third world of the designer's notes of 2026-12-28 (a --world-dir with it in)

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var only: Array = []
var sc := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--only")
	if i >= 0 and i + 1 < args.size():
		only = Array(String(args[i + 1]).split(","))
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + "%s: %s" % [sc, name] + ("" if ok else ": " + why))
	if not ok:
		failed += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 120000:
		print("FAIL timed out")
		quit(1)
		return true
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
	await _frames(4)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _live(c: Node) -> bool:
	return not c.is_queued_for_deletion() and (not (c is CanvasItem) or c.is_visible_in_tree())


## The sheet's words as shown, a line each, top to bottom.
func _texts() -> Array:
	var out := []
	for c in m.sheet.find_children("*", "", true, false):
		if not _live(c):
			continue
		if c is Button or c is Label:
			out.append(String(c.text))
		if c is Button and c.has_meta("inside"):
			out.append(String(c.get_meta("inside")))
	return out


func _text() -> String:
	return "\n".join(_texts())


## The first shown button whose words begin with `head`.
func _button(head: String):
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and String(b.text).begins_with(head):
			return b
	return null


func _showing(words: String) -> bool:
	return m.hud._toast_panel.is_visible_in_tree() and m.hud._toast_panel.modulate.a > 0.0 and m.hud.toasts_up().any(func(t): return words in t)


func _need_stage(need: String, last: bool) -> String:
	var st: Array = m.defs.get_def("needs", need).stages
	var s: Dictionary = st[-1] if last else st[0]
	m.world.record("need_stage", [m.world.pc], {"need": need, "stage": s.id, "worse": true})
	return String(s.label).to_lower()


func toasts_wait_sheets() -> void:
	m.hud.toast("")
	await _frames(4)
	m.hud.toast("Said before the sheet.", Color.BLACK, 6.0)
	await _frames(6)
	m._open_pack()
	await _frames(6)
	check("what was up goes behind the sheet", not _showing("Said before"), str(m.hud.toasts_up()))
	var mild := _need_stage("food", false)
	await _frames(6)
	check("news waits", not _showing(mild), str(m.hud.toasts_up()))
	check("and is in the bell", m.hud.history.any(func(h): return mild in String(h.text)), "")
	await _shot("sheet_no_toast")
	var worst := _need_stage("rest", true)
	await _frames(6)
	check("about to collapse is said over it", _showing(worst), str(m.hud.toasts_up()))
	m.hud._stack.clear()
	m.hud._show_stack()
	m._command({"type": "drop", "item": "no_such_thing", "qty": 1})
	await _frames(3)
	check("a refused tap is answered over it", not m.hud.toasts_up().is_empty() and m.hud._toast_panel.is_visible_in_tree(), "")
	m.hud._stack.clear()
	m.hud._show_stack()
	var from: int = m.world.events_purged + m.world.events.size()
	var told := _need_stage("water", false)
	m._answers.append([from, from + 1])
	await _frames(3)
	check("so is what a tap's command brought about", _showing(told), str(m.hud.toasts_up()))
	m.hud._stack.clear()
	m.hud._show_stack()
	await _frames(60)
	m.sheet.close()
	await _frames(4)
	check("closed, what waited shows, its time whole", _showing(mild) and _showing("Said before"), str(m.hud.toasts_up()))
	check("nothing waits after", m.hud._behind.is_empty(), "")
	m.hud.toast("")


func fight_closes_sheets() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var spot := Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	m._open_pack()
	await _frames(6)
	var wolf = load("res://sim/systems/animals.gd").spawn_at(w, m.defs, "wolf", spot)
	await _frames(6)
	check("a wolf only near leaves the sheet", m.sheet.visible, "")
	load("res://sim/systems/combat.gd").engage(w, m.defs, wolf, pc)
	m._hud_due = true
	await _frames(12)
	check("set upon, the sheet closes", load("res://sim/systems/combat.gd").in_combat(w, pc) and not m.sheet.visible, "")
	m._open_pack()
	await _frames(12)
	check("one opened during the fight stays", m.sheet.visible, "")
	m.sheet.close()
	load("res://sim/systems/combat.gd").leave_combat(w, pc)
	wolf.alive = false
	w.entities.erase(wolf.id)
	m._hud_due = true
	await _frames(12)


func _touch(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)


func first_tap_counts() -> void:
	var hits := [0]
	m.sheet.close()
	m.hud.toast("")
	await _frames(4)
	m.hud.toast("The word you had just before you opened it.", Color.BLACK, 20.0)
	await _frames(6)
	m.sheet.open("Taps")
	for i in 30:
		m.sheet.compact({"words": "Row %d" % i, "enabled": true, "sub": "words", "act": func(): hits[0] += 1})
	m.sheet.fit()
	await _frames(12)
	var slot: Rect2 = m.hud.toast_rect()   # where a notification stands with a sheet open: over its last rows
	var at := slot.get_center()
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if _live(b) and b.get_global_rect().intersects(slot):
			at = b.get_global_rect().intersection(slot).get_center()
	_touch(at, true)
	await _frames(3)
	_touch(at, false)
	await _frames(3)
	check("the first tap on the row under where a notification was does what it says", hits[0] == 1, "%d" % hits[0])
	m.hud.toast("")


func two_things_counted() -> void:
	var pc = m.world.pc_entity()
	var was = pc.action
	pc.action = {"type": "work", "process": "fell_timber", "done": 0}
	m._run_done(pc)
	for made in [{"poles": 9, "firewood": 12}, {"poles": 11, "firewood": 14}]:
		m._count_made(pc, {"data": {"process": "fell_timber", "made": made}})
	var said: String = m._work_tally("fell_timber", m._run_done(pc), -1)
	check("poles and firewood are told apart", said.contains("20 poles") and said.contains("26 firewood") and not said.contains("46"), said)
	print("  ", said)
	pc.action = was


func no_summer_flash() -> void:
	var w = m.world
	var mv = m.map_view
	var was: int = w.time
	var pc = w.pc_entity()
	w.time = _season_time("winter")
	await _frames(10)
	var remade := 0
	var summer := 0
	for r in range(2, 12):
		for off in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r), Vector2i(r, 1), Vector2i(-r, -1)]:
			var p: Vector2i = pc.pos + off
			if not w.map.in_bounds(p) or not w.map.terrain_at(p) in ["grass", "meadow"]:
				continue
			var ts = mv._tile_set
			w.map.set_terrain(p, "spoil")
			mv.repaint_tile(p)
			if mv._tile_set != ts:
				remade += 1   # (a piece the atlas didn't have: looked at before a frame is drawn)
				if not String(mv._tile_set.get_meta("seasoned_key", "")).begins_with("winter"):
					summer += 1
	check("digging needed new pieces", remade > 0, "none: nothing tried")
	check("the land stays in winter when it does", summer == 0, "%d of %d drawn in summer" % [summer, remade])
	w.time = was
	await _frames(5)


func a_lost_tap_is_logged() -> void:
	var hits := [0]
	for wait in [2, 6, 30]:
		m.sheet.open("Taps")
		for i in 30:
			m.sheet.compact({"words": "Row %d" % i, "enabled": true, "sub": "words", "act": func(): hits[0] += 1})
		m.sheet.fit()
		await _frames(wait)
		var at: Vector2 = m.sheet._scroll.get_global_rect().get_center()
		_touch(at, true)
		await _frames(3)
		_touch(at, false)
		await _frames(3)
		check("a tap %d frames after it opens counts" % wait, hits[0] == 1 and m.sheet.lost_taps == 0, "%d, lost %d" % [hits[0], m.sheet.lost_taps])
		hits[0] = 0
		m.sheet.close()
		await _frames(3)
	m.sheet.open("Taps")
	for i in 30:
		m.sheet.compact({"words": "Row %d" % i, "enabled": true, "act": func(): hits[0] += 1})
	m.sheet.fit()
	await _frames(20)
	m.sheet._block_presses(true)
	var at2: Vector2 = _button("Row 3").get_global_rect().get_center()
	for k in 5:   # (a frame on a busy machine can be as long as a hold: then it is a hold, and not logged)
		if m.sheet.lost_taps == 0:
			_touch(at2, true)
			await _frames(1)
			_touch(at2, false)
			await _frames(3)
	m.sheet._block_presses(false)
	check("one that comes to nothing is logged", hits[0] == 0 and m.sheet.lost_taps == 1, "%d, lost %d" % [hits[0], m.sheet.lost_taps])


func _press(head: String) -> bool:
	var b = _button(head)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	await _frames(8)
	return true


func _give(stacks: Array, item: String, k: int) -> void:
	Inventory.add(stacks, item, k)
	m.world.ledger_change(item, k)


func _take(stacks: Array, item: String) -> void:
	var k := Inventory.count(stacks, item)
	if k > 0:
		m.world.ledger_change(item, -int(Inventory.take(stacks, item, k).qty))


## A building of `type` put up in or about home, clear of other fires and stores, and the player beside it.
## On your own ground (each run's world is another: the nearest free spot round it may be a neighbour's).
func _build(type: String, fuel := 0.0) -> Dictionary:
	var w = m.world
	var home := Places.home_id(w, w.pc_entity())
	for apart in [4, 3, 2]:
		var r: Rect2i = Places.area(w, home)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var at := Vector2i(x, y)
				if String(w.map.place_at(at).get("id", "")) == home and Building.placement_problem(w, m.defs, type, at) == "" and w.structures.all(func(s): return absi(int(s.pos[0]) - x) > apart or absi(int(s.pos[1]) - y) > apart):
					var s: Dictionary = w.add_structure(m.defs, type, at, fuel)
					w.index_structures(m.defs)
					return s
	check("room to build a %s at home" % type, false, home)
	return {}


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(200)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var pc = w.pc_entity()
	m._stop_time()
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	for k in pc.needs:
		pc.needs[k] = 90.0
	m._announce_events()
	for name in SCENARIOS:
		if not only.is_empty() and not name in only:
			continue
		sc = name
		await call(name)
		m.sheet.close()
		await _frames(4)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- smelter_sheet ------------------------------------------------------------------------------------

func _switch() -> Button:
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and b.has_meta("charring"):
			return b
	return null


func _flip() -> void:
	var b := _switch()
	b.button_pressed = not b.button_pressed   # (as a tap does)
	b.pressed.emit()
	await _frames(8)


## (The sheet scrolled to the smelter's section, for the picture.)
func _smelter_shot(name: String) -> void:
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if _live(l) and l.has_meta("heading") and String(l.text) == "Smelter":
			m.sheet._scroll.scroll_vertical += int(l.get_global_rect().position.y - m.sheet._scroll.get_global_rect().position.y)
	await _shot(name)


func smelter_sheet() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var was: Vector2i = pc.pos
	var sm := _build("smelter")
	check("a smelter at home", not sm.is_empty())
	if sm.is_empty():
		return
	pc.pos = Places.beside(w, m.defs, sm, pc.pos)
	_take(pc.inventory, "firewood")
	# 1: get firewood; 2: open the smelter
	_give(pc.inventory, "firewood", 10)
	m._open_do()
	await _frames(12)
	var t := _text()
	check("one Smelter section, in two parts", _texts().count("Smelter") == 1 and "Charcoal" in t and "Smelting fire" in t, t.left(600))
	var line: Array = m.sheet._rows.find_children("*", "MarginContainer", true, false).filter(func(x): return String(x.get_meta("part_line", "")) == "Smelting fire")
	var add_b = _button("Add 10 firewood")
	check("smelter_parts: a line between charring and smelting, clear of the button over it", line.size() == 1 and add_b != null and line[0].get_child(0).get_global_rect().position.y >= add_b.get_global_rect().end.y + 10.0,
			"%d; %s, %s" % [line.size(), line[0].get_child(0).get_global_rect() if line.size() > 0 else "", add_b.get_global_rect() if add_b != null else ""])
	check("no Add firewood that could be either", _button("Add firewood") == null or String(_button("Add firewood").text).ends_with("to char"), "")
	check("the switch is off and says what on does", _switch() != null and not _switch().button_pressed and "Switched on" in t, t.left(600))
	check("the fire says what it is for", "only needed for smelting" in t, t.left(600))
	await _smelter_shot("smelter_1_off")
	# 3: add it, and switch on
	check("Add 10 firewood to char", await _press("Add 10 firewood to char"), _text().left(500))
	check("all ten are in it", Inventory.count(sm.storage, "firewood") == 10 and Inventory.count(pc.inventory, "firewood") == 0, str(sm.storage))
	check("and nothing chars till the switch is on", not Charring.switched(sm), "")
	await _flip()
	t = _text()
	check("switched on it chars", Charring.charring(sm) and _switch().button_pressed and "charring now" in t, t.left(600))
	check("it says what off does", "Switched off" in t, t.left(600))
	check("made, wood in it, and batches left", "0 charcoal made · 10 firewood · 2 batches left" in t, t.left(700))
	check("a bar for this batch with its time left", "This batch" in t and "left" in t, "")
	Charring.step(w, m.defs, sm, 4 * 3600)
	m._open_do()
	await _frames(8)
	t = _text()
	check("a batch on: 2 made, 6 firewood, 1 batch left", "2 charcoal made · 6 firewood · 1 batch left" in t, t.left(700))
	var bars: Array = m.sheet.find_children("*", "ProgressBar", true, false).filter(func(b): return _live(b))
	check("the bar is a third through", bars.any(func(b): return absf(b.value / b.max_value - 1.0 / 3.0) < 0.02), str(bars.map(func(b): return b.value / b.max_value)))
	await _smelter_shot("smelter_2_charring")
	# its fire, with none carried: not the wood to be charred
	var fb = _button("Feed the fire")
	check("Feed the fire is there, greyed, and says why", fb != null and fb.disabled and "for charring" in _text(), _text().left(800))
	# out of wood: it stays on
	Charring.step(w, m.defs, sm, 3 * 3600)
	m._open_do()
	await _frames(8)
	t = _text()
	check("out of wood it stays on and says what it needs", _switch().button_pressed and not Charring.charring(sm) and "needs 4 firewood" in t, t.left(700))
	await _smelter_shot("smelter_3_waiting")
	# 4: come back with more
	_give(pc.inventory, "firewood", 12)
	m._open_do()
	await _frames(8)
	fb = _button("Feed the fire")
	check("carrying some, the fire can be fed", fb != null and not fb.disabled, "")
	await _press("Feed the fire")
	check("five of yours went on the fire", Fire.lit(sm) and Inventory.count(pc.inventory, "firewood") == 7 and Inventory.count(sm.storage, "firewood") == 2, str(sm.storage))
	check("Add 7 firewood to char", await _press("Add 7 firewood to char"), _text().left(500))
	t = _text()
	check("it goes on charring by itself", Charring.charring(sm) and "0 charcoal made · 9 firewood · 2 batches left" in t, t.left(700))
	await _smelter_shot("smelter_4_more")
	await _flip()
	check("switched off, the wood stays in it", not Charring.switched(sm) and Inventory.count(sm.storage, "firewood") == 9 and "9 firewood · 2 batches left" in _text(), _text().left(600))
	# 1.5 (smelter_heat): the fire's heat, what it is worth, and what it costs
	check("a fire just lit is warming", "Heat" in _text() and "Warming" in _text(), _text().left(900))
	sm["heat"] = 6 * 3600
	m._open_do()
	await _frames(8)
	check("hot, it says so", "Hot" in _texts() and "half as much iron again" in _text(), _text().left(900))
	m.sheet._scroll.scroll_vertical = 100000
	await _shot("smelter_5_hot")
	# not yours: said, and nothing to press
	pc.pos = was


# --- store_tab_words ----------------------------------------------------------------------------------

func _tabs() -> Array:
	return m.sheet.tab_buttons()


## The tabs whose word is wider than its room beside the picture.
func _cut_tabs() -> Array:
	var out := []
	for b in _tabs():
		var room: float = b.size.x - b.get_theme_stylebox("normal").get_minimum_size().x - (float(b.get_theme_constant("icon_max_width")) + b.get_theme_constant("h_separation") if b.icon != null else 0.0)
		if b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x > room:
			out.append(b.text)
	return out


func store_tab_words() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var was: Vector2i = pc.pos
	var hut := _build("stone_house")
	_build("forge")   # (a second store: there is somewhere else things are kept)
	pc.pos = Places.beside(w, m.defs, hut, pc.pos)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var at: Vector2i = pc.pos + d
		if w.map.walkable(at) and w.structure_at(at) == null:
			var c = w.add_structure(m.defs, Chest.kind(m.defs), at)
			c["owner"] = int(pc.id)
			break
	_give(hut.storage, "firewood", 3)
	_give(hut.storage, "stone", 2)
	_give(pc.inventory, "berries", 4)
	for tab in ["pack", "store", "chest", "kept"]:
		m._pack_tab = tab
		m._open_pack()
		await _frames(10)
		var words: Array = _tabs().map(func(b): return String(b.text))
		check("%s: the four tabs, in full" % tab, words == ["Pack", "Storage", "Chest", "Village"] and _cut_tabs().is_empty(), "%s, cut %s" % [words, _cut_tabs()])
		await _shot("pack_tab_" + tab)
		var t := _text()
		if tab == "pack":
			check("the pack's count is in its tab", "Carried (" in t, t.left(500))
		elif tab == "store":
			check("the store's count is in its tab", "In the stone house (2)" in t, t.left(500))
		elif tab == "chest":
			check("the chest's count is in its tab", " of %d kinds" % int(m.defs.get_def("structures", Chest.kind(m.defs)).storage.slots) in t, t.left(500))
	m._pack_tab = "pack"
	pc.pos = was
	m._open_pack()
	await _frames(8)


# --- talk_pinned_line ---------------------------------------------------------------------------------

func talk_pinned_line() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var who = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if id != w.pc and e.kind == "person" and e.alive and e.pos != null and e.tier == 1:
			who = e
			break
	check("someone to talk to", who != null)
	if who == null:
		return
	for tab in ["about", "ask", "kindness"]:
		m._open_talk(who, tab)
		await _frames(10)
		var line: Control = m.sheet._foot_line
		var r: Rect2 = line.get_global_rect()
		var list: Rect2 = m.sheet._scroll.get_global_rect()
		var foot: Rect2 = m.sheet.foot_rect()
		check("%s: a line over the pinned rows, under the list" % tab, line.is_visible_in_tree() and r.size.y >= 2.0 and r.size.x >= list.size.x - 1.0 and list.end.y <= r.position.y + 0.5 and r.end.y <= foot.position.y + 0.5, "line %s list %s foot %s" % [r, list, foot])
		check("%s: the sheet stays under the top bar" % tab, m.sheet.top_edge() >= m.sheet.top_bar.get_global_rect().end.y, "")
		await _shot("talk_line_" + tab)
	m._pack_tab = "pack"
	m._open_pack()
	await _frames(8)
	check("a sheet with nothing pinned at its foot has none", not m.sheet._foot_line.visible, "")


# --- equip_buttons_low --------------------------------------------------------------------------------

func equip_buttons_low() -> void:
	var w = m.world
	var pc = w.pc_entity()
	for it in ["knife", "club", "stone_axe"]:
		if m.defs.has("items", it) and Inventory.count(pc.inventory, it) == 0:
			_give(pc.inventory, it, 1)
	m._command({"type": "wield", "item": "club", "q": 0})
	m._open_equip_choice("knife", 0)
	await _frames(12)
	var vh: float = root.get_visible_rect().size.y
	var tool_b = _button("As a tool")
	var hand_b = _button("As a weapon")
	var back: Button = m.sheet.close_button
	check("As a tool, As a weapon, and Back are at the foot, in that order", tool_b != null and hand_b != null and back.text == "Back" and tool_b.get_global_rect().end.y <= hand_b.get_global_rect().position.y and hand_b.get_global_rect().end.y <= back.get_global_rect().position.y and tool_b.get_global_rect().position.y > vh * 0.6, "")
	var t := _text()
	check("at the top, what it does", "Club" in t or "club" in t, t.left(500))
	check("and what you have now, in each place", "What you have now" in t and "as a weapon: club." in t.to_lower(), t.left(700))
	var pics: Array = m.sheet._rows.find_children("*", "TextureRect", true, false).filter(func(p): return _live(p) and p.size.x >= 48.0)
	check("its picture, large, at the top of the sheet", pics.size() == 1 and pics[0].get_global_rect().position.y < m.sheet.top_edge() + 70.0, str(pics.size()))   # (1.5, sheet_two_sizes: half the screen)
	await _shot("equip_choice")
	back.pressed.emit()
	await _frames(8)
	check("Back goes to the pack", m.sheet.visible and m.sheet._title.text.begins_with("Pack & Storage"), m.sheet._title.text)


# --- dye_plants_seen ----------------------------------------------------------------------------------

## The first day of a season, at ten in the morning.
func _season_time(name: String) -> int:
	var t := 10 * Clock.HOUR
	while Clock.season(t, m.defs.config.calendar) != name:
		t += Clock.DAY
	return t


func dye_plants_seen() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var was: Vector2i = pc.pos
	var then: int = w.time
	# a spot with meadow and a wood's edge about it
	var best := Vector2i(-1, -1)
	var most := 0
	for y in range(20, w.map.height - 20, 9):
		for x in range(20, w.map.width - 20, 9):
			if not w.map.walkable(Vector2i(x, y)):
				continue
			var mead := 0
			var wood := 0
			for dy in range(-6, 7, 2):
				for dx in range(-6, 7, 2):
					mead += int(w.map.has_tag(Vector2i(x + dx, y + dy), "meadow"))
					wood += int(w.map.has_tag(Vector2i(x + dx, y + dy), "forest"))
			if mini(mead, wood) > most:
				most = mini(mead, wood)
				best = Vector2i(x, y)
	check("ground to look at", most > 5, str(most))
	pc.pos = best
	var seasons := {"spring": ["gather_woad"], "summer": ["gather_woad", "gather_weld", "dig_madder"], "autumn": ["gather_weld", "dig_madder"], "winter": []}
	for se in seasons:
		w.time = _season_time(se)
		var kinds := {}
		for r in m.map_view.wild_shown():
			kinds[r[2]] = int(kinds.get(r[2], 0)) + 1
		var want: Array = seasons[se]
		check("%s: %s" % [se, "none" if want.is_empty() else ", ".join(want)], kinds.size() == want.size() and want.all(func(k): return kinds.has(k)), str(kinds))
	w.time = _season_time("summer")
	var shown: Array = m.map_view.wild_shown()
	var gives := 0
	for r in shown:
		var d: Dictionary = m.defs.get_def("processes", r[2])
		gives += int(w.map.has_tag(r[0], String(d.requires.terrain_tag)) and Farming.in_season(w, m.defs, r[2]))
	check("each stands on ground that gives it", gives == shown.size(), "%d of %d" % [gives, shown.size()])
	var ground := 0
	for dy in range(-40, 41):
		for dx in range(-40, 41):
			var p: Vector2i = pc.pos + Vector2i(dx, dy)
			ground += int(w.map.has_tag(p, "meadow"))
	var on_mead := shown.filter(func(r): return w.map.has_tag(r[0], "meadow")).size()
	check("indicative: a few, not one a tile", on_mead * 5 < ground and on_mead * 20 > ground, "%d on %d meadow tiles" % [on_mead, ground])
	check("the same places every time", m.map_view.wild_shown() == shown, "")
	# picked, it is gone from there
	var one: Array = shown[0]
	if not w.depleted.has(one[2]):
		w.depleted[one[2]] = {}
	w.depleted[one[2]][one[0]] = w.time + 5 * Clock.DAY
	var after: Array = m.map_view.wild_shown()
	check("picked, gone from there and only there", after.size() == shown.size() - 1 and not after.any(func(r): return r[0] == one[0]), "%d then %d" % [shown.size(), after.size()])
	w.depleted[one[2]].erase(one[0])
	var t0 := Time.get_ticks_usec()
	for i in 10:   # (as eight more tiles are walked, each time)
		pc.pos.x += 8 if best.x < w.map.width / 2 else -8
		m.map_view.wild_shown()
	var ms := (Time.get_ticks_usec() - t0) / 10000.0
	print("  a look about takes %.2f ms, once every eight tiles walked" % ms)
	check("cheap", ms < 15.0, "%.2f ms" % ms)
	pc.pos = best
	m._refresh_hud()
	m.map_view.refresh()
	await _frames(40)
	m.season_card.hide()
	await _frames(20)
	await _shot("dyes_summer")
	w.time = _season_time("winter")
	await _frames(40)
	m.season_card.hide()
	await _frames(20)
	await _shot("dyes_winter")
	w.time = then
	pc.pos = was
	m.map_view.refresh()
	await _frames(20)


# --- home_prices --------------------------------------------------------------------------------------

func home_prices() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var kept: Array = pc.ai.get("news", [])
	pc.ai["news"] = []
	m._open_news("prices")
	await _frames(10)
	var here := Places.label(w, home)
	var heads := _heads()
	check("with nothing heard, your own village is there", heads.size() == 1 and String(heads[0]) == "%s, your home · now" % here, str(heads))
	check("and it says none are heard from elsewhere", "No prices heard from anywhere else yet." in _text(), _text().left(500))
	var other := ""
	for pl in w.map.places:
		if String(pl.id) != home and not Places.members(w, String(pl.id)).is_empty():
			other = String(pl.id)
			break
	var it: Dictionary = News.prices_of(w, m.defs, other).duplicate(true)
	it["id"] = "prices|" + other
	it["h"] = 1
	it["by"] = -1
	it["got"] = w.time
	for k in it.w:
		it.w[k] = int(News.prices_of(w, m.defs, home).w[k]) * 3
	pc.ai["news"] = [it]
	m._open_news("prices")
	await _frames(10)
	heads = _heads()
	check("home first, then what was heard", heads.size() == 3 and String(heads[0]) == "Buy cheap, sell dear" and String(heads[1]).begins_with(here + ", your home") and String(heads[2]).begins_with(Places.label(w, other)), str(heads))
	check("and home is in the gaps", " coin at %s" % here in _text() or " at %s," % here in _text(), _text().left(500))
	var lines: Array = m.sheet._rows.find_children("*", "HFlowContainer", true, false).filter(func(f): return _live(f) and f.get_child_count() >= 4)
	check("the same chips for each", lines.size() == 2 and lines[0].get_child_count() == lines[1].get_child_count(), str(lines.map(func(f): return f.get_child_count())))
	await _shot("prices_home")
	pc.ai["news"] = kept


## The headings shown, top to bottom.
func _heads() -> Array:
	return m.sheet._rows.find_children("*", "Label", true, false).filter(func(l): return _live(l) and l.has_meta("heading")).map(func(l): return String(l.text))


# --- do_tabs_quick ------------------------------------------------------------------------------------

## Every row on the sheet, shown or in a closed fold: [the fold it is in, its words].
func _all_rows() -> Array:
	var out := []
	for c in m.sheet._rows.get_children():
		if c.is_queued_for_deletion():
			continue
		var inside: Array = c.find_children("*", "Button", true, false)
		if c is Button:
			inside.push_front(c)
		for b in inside:
			if not b.is_queued_for_deletion():
				out.append([String(c.get_meta("header").text) if c.has_meta("header") else "", String(b.text), b.disabled])
	return out


func _took(open: Callable) -> float:
	var ts := []
	for i in 5:
		var t0 := Time.get_ticks_usec()
		open.call()
		ts.append((Time.get_ticks_usec() - t0) / 1000.0)
		await _frames(3)
	ts.sort()
	return ts[2]


func do_tabs_quick() -> void:
	var w = m.world
	var pc = w.pc_entity()
	_give(pc.inventory, "poles", 3)
	check("a check's own closed folds are filled as they are made", Sheet.fills_closed(), "")
	for t in [["craft", m._open_craft], ["build", m._open_build_list]]:
		var tab: String = t[0]
		var open: Callable = t[1]
		Sheet._open_folds = {}
		Sheet.fill_closed = true
		m.row_memo = false
		open.call()
		await _frames(6)
		var full := _all_rows()
		var full_heads := _fold_heads()
		var before: float = await _took(open)
		m.row_memo = true
		Sheet.fill_closed = false
		open.call()
		await _frames(6)
		var closed := _all_rows()
		check("%s: the same folds, with the same counts" % tab, _fold_heads() == full_heads and full_heads.size() > 0, "%s / %s" % [_fold_heads(), full_heads])
		check("%s: closed, their rows aren't made" % tab, closed.size() * 2 < full.size(), "%d of %d" % [closed.size(), full.size()])
		var quick: float = await _took(open)
		print("  %s: every row made %.0f ms, as the game does it %.0f ms (rows %d, %d at once)" % [tab, before, quick, full.size(), closed.size()])
		check("%s: at least twice as quick" % tab, quick * 2.0 < before, "%.0f ms, %.0f ms" % [before, quick])
		open.call()
		await _frames(6)
		await _shot("do_%s_closed" % tab)
		var opened: Array = []
		for b in m.sheet._rows.get_children():
			if b is Button and b.has_meta("fold") and not b.is_queued_for_deletion():
				opened.append(b)
		for b in opened:
			b.pressed.emit()
			await _frames(2)
		check("%s: opened, the very rows it had" % tab, _all_rows() == full, _differ(_all_rows(), full))
		var held: Array = m.sheet._rows.find_children("*", "BaseButton", true, false).filter(func(b): return b.mouse_filter != Control.MOUSE_FILTER_PASS)
		check("%s: opened, a drag begun on any row scrolls the list" % tab, held.is_empty(), "%d buttons keep the drag" % held.size())
		await _shot("do_%s_opened" % tab)
		for b in opened:
			b.pressed.emit()
		Sheet._open_folds = {}
	# what can be worked at: once for the tabs, and again when anything changes
	m._open_craft()
	var a: Array = m._opts
	m._open_do()
	m._open_craft()
	check("worked out once for the tabs", is_same(a, m._opts), "")
	_give(pc.inventory, "thatch", 9)
	m._open_craft()
	check("something more in the pack: worked out again", not is_same(a, m._opts), "")
	a = m._opts
	m._command({"type": "stop"})
	m._open_craft()
	check("a command given: worked out again", not is_same(a, m._opts), "")
	Sheet.fill_closed = true


func _fold_heads() -> Array:
	return m.sheet._rows.get_children().filter(func(b): return b is Button and b.has_meta("fold") and not b.is_queued_for_deletion()).map(func(b): return String(b.text))


func _differ(a: Array, b: Array) -> String:
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return "%d: %s / %s" % [i, a[i], b[i]]
	return "%d / %d" % [a.size(), b.size()]


# --- the Realm ----------------------------------------------------------------------------------------

func _head_is(home: String, id: int) -> void:
	var pe = Trouble.place_entity(m.world, home)
	pe.ai["head"] = id


func realm_home_tidy() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var here := Places.label(w, home)
	var pe = Trouble.place_entity(w, home)
	var had = pe.ai.get("head")
	var born: int = pc.born
	pc.born = mini(int(pc.born), w.time - 25 * 60 * Clock.DAY)
	var other = null
	for o in Places.members(w, home):
		if int(o.id) != int(w.pc):
			other = o
			break
	_head_is(home, int(other.id))
	m._open_realm("home")
	await _frames(10)
	var t := _text()
	check("the chip at the top is gone", not "head makes its pacts" in t and not "You head %s" % here in t, t.left(400))
	check("Pacts says who makes them, by name", "%s's head, %s, makes its pacts. No pacts now." % [here, other.name] in t, t.left(1200))
	check("Food and Defences are read, not pressed", _button("Food") == null and _button("Defences") == null and _readings().slice(0, 2) == ["Food", "Defences"], str(_readings()))
	check("with their figures and their words", "who live there" in t and "who can fight" in t, t.left(900))
	await _shot("realm_home")
	m.sheet._scroll.scroll_vertical = 9999
	await _shot("realm_home_low")
	m._open_roster(home)
	await _frames(10)
	var names := _people_listed()
	check("You first in the Grown list", not names.is_empty() and String(names[0]).begins_with("You"), str(names))
	check("nobody under Can't do now", not "Can't do now" in _text() and _heads().size() >= 1 and names.size() == Places.members(w, home).size() + int(_kids(home)), "%s of %d" % [names, Places.members(w, home).size()])
	await _shot("realm_people")
	await _at_a_glance(home)
	# with a pact, as head, and with nobody at the head
	var far: String = _others(home)[0]
	Pacts.make(w, m.defs, "alliance", home, far, 0, false, "allied")
	m._open_realm("home")
	await _frames(8)
	t = _text()
	check("with a pact: who makes them, and the pact", "%s, makes its pacts." % other.name in t and not "No pacts now" in t and "Allied" in t, t.left(1200))
	Pacts.end(w, m.defs, Pacts.between(w, home, far), "honest", home)
	_head_is(home, int(w.pc))
	m._open_realm("home")
	await _frames(8)
	check("heading it, you make them", "You make %s's pacts. No pacts now." % Places.mid(w, home) in _text(), _text().left(1200))
	if had == null:
		pe.ai.erase("head")
	else:
		pe.ai["head"] = had
	pc.born = born


func _kids(home: String) -> int:
	return load("res://sim/systems/children.gd").of_home(m.world, home).size()


## The things only to be read on the sheet, by their names, top to bottom.
func _readings() -> Array:
	return m.sheet._rows.find_children("*", "HBoxContainer", true, false).filter(func(h): return _live(h) and h.has_meta("reading")).map(func(h): return String(h.get_meta("reading")))


## Everyone on the roster, in order, whether a button or a reading.
func _people_listed() -> Array:
	var out := []
	for c in m.sheet._rows.get_children():
		if not _live(c):
			continue
		if c.has_meta("reading"):
			out.append(String(c.get_meta("reading")))
		elif c is Button and c.has_meta("compact"):
			out.append(String(c.text))
		else:
			for b in c.find_children("*", "Button", true, false):
				if _live(b) and b.has_meta("compact"):
					out.append(String(b.text))
	return out


## The other villages with people.
func _others(home: String) -> Array:
	return m.world.map.places.map(func(p): return String(p.id)).filter(func(id): return id != home and not Places.members(m.world, id).is_empty())


func realm_no_map() -> void:
	for tab in ["home", "elsewhere"]:
		m._open_realm(tab)
		await _frames(8)
		check("%s: no Map button" % tab, _button("Map") == null, "")
	var Help = load("res://view/help.gd")
	check("Help doesn't send anyone to one", Help.TITLES.keys().all(func(k): return not "Realm → Map" in Help.text(k, m.defs)), "")


func realm_pact_back() -> void:
	var w = m.world
	var home := Places.home_id(w, w.pc_entity())
	var others := _others(home)
	var mine = Pacts.make(w, m.defs, "alliance", home, others[0], 0, false, "allied")
	Pacts.make(w, m.defs, "alliance", others[0], others[1], 0, false, "allied")
	for tab in ["home", "elsewhere"]:
		m._open_realm(tab)
		await _frames(8)
		var row = null
		for b in m.sheet._rows.find_children("*", "Button", true, false):
			if _live(b) and "llied" in String(b.text) and not b.has_meta("fold"):
				row = b
				break
		check("%s: a pact to open" % tab, row != null, _text().left(500))
		if row == null:
			continue
		row.pressed.emit()
		await _frames(8)
		await _pages_back(tab, "a pact")
	m._open_realm("elsewhere")
	await _frames(4)
	m._open_village_known(others[0])
	await _frames(8)
	await _pages_back("elsewhere", "a village")
	for pid in [[home, others[0]], [others[0], others[1]]]:
		Pacts.end(w, m.defs, Pacts.between(w, pid[0], pid[1]), "honest", pid[0])


## The page open now: no Back in its list, and the button where Close is goes back to `tab` of Realm.
func _pages_back(tab: String, what: String) -> void:
	var foot: Button = m.sheet.close_button
	check("%s: %s goes back from the foot" % [tab, what], foot.text == "Back to Realm" and not m.sheet._rows.find_children("*", "Button", true, false).any(func(b): return _live(b) and String(b.text) == "Back"), foot.text)
	await _shot("realm_page_%s_%s" % [tab, what.get_slice(" ", 1)])
	foot.pressed.emit()
	await _frames(8)
	check("%s: %s goes back to that tab" % [tab, what], m.sheet.visible and m.sheet._title.text == "Realm" and m._realm_tab == tab, "%s, %s" % [m.sheet._title.text, m._realm_tab])


func realm_village_order() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var book = w.entities[w.homestead].ai.get(Known.KEY, {}).duplicate(true)
	var ids: Array = w.map.places.map(func(p): return String(p.id)).filter(func(id): return id != home and w.place_ids.has(id))
	var far := func(id): return (Places.area(w, id).get_center() - Places.area(w, home).get_center()).length_squared()
	ids.sort_custom(func(a, b): return far.call(a) < far.call(b))
	var Explore = load("res://sim/systems/explore.gd")
	var is_seen := func(id): return Explore.seen(w, m.defs, Places.area(w, id).get_center())
	var by_name := func(a, b): return a.naturalnocasecmp_to(b) < 0
	if w.entities.get(DYER) != null:   # the designer's own: Erivass seen, and of Lirithen only the price of its food heard
		m._open_realm("elsewhere")
		await _frames(10)
		var his := _villages_listed()
		var others: Array = his.slice(1)
		others.sort_custom(by_name)
		print("  %s" % [his])
		check("the one seen, then the others by name", his.size() > 4 and his[0] == "Erivass" and his.slice(1) == others and "Lirithen" in others, str(his))
		_villages_up()
		await _shot("realm_villages")
		return
	var unseen: Array = ids.filter(func(id): return not is_seen.call(id))
	check("villages enough", unseen.size() >= 4, "%d of %d" % [unseen.size(), ids.size()])
	# of the nearest never seen, a price heard; of the furthest, seen, nothing; and more heard of the rest
	var new := {unseen[0]: {"t": w.time, "f": 30, "ft": w.time}}
	for i in range(1, ids.size() - 1):
		if ids[i] != unseen[0]:
			new[ids[i]] = {"t": w.time - (ids.size() - i) * Clock.DAY, "n": 4 + i, "nt": w.time - 3 * Clock.DAY}
	w.entities[w.homestead].ai[Known.KEY] = new
	for id in [unseen[2], unseen[-1]]:
		Explore.reveal(w, m.defs, Places.area(w, id).get_center(), 12)
	m._open_realm("elsewhere")
	await _frames(10)
	var listed: Array = ids.filter(func(id): return new.has(id) or is_seen.call(id))
	var want: Array = listed.filter(is_seen).map(func(id): return Places.label(w, id))
	var rest: Array = listed.filter(func(id): return not is_seen.call(id)).map(func(id): return Places.label(w, id))
	rest.sort_custom(by_name)
	var got := _villages_listed()
	check("some seen, some only heard of", want.size() >= 2 and rest.size() >= 2 and Places.label(w, unseen[0]) in rest, "%s; %s" % [want, rest])
	check("the seen nearest first, then the rest by name", got == want + rest, "%s, wanted %s" % [got, want + rest])
	var row = _button(Places.label(w, unseen[-1]))
	check("one seen and nothing heard of says so", row != null and String(row.get_meta("note", "")) == "Nothing heard", str(row.get_meta("note", "")) if row != null else "")
	_villages_up()
	await _shot("realm_villages")
	w.entities[w.homestead].ai[Known.KEY] = book


## The villages' heading brought to the top of the list, for the picture.
func _villages_up() -> void:
	for l in m.sheet._rows.find_children("*", "Label", true, false):
		if _live(l) and l.has_meta("heading") and String(l.text).begins_with("Villages"):
			m.sheet._scroll.scroll_vertical += int(l.get_global_rect().position.y - m.sheet._scroll.get_global_rect().position.y)


func _villages_listed() -> Array:
	var out := []
	var on := false
	for c in m.sheet._rows.get_children():
		if not _live(c):
			continue
		for l in ([c] if c is Label else c.find_children("*", "Label", true, false)):
			if l.has_meta("heading"):
				on = String(l.text).begins_with("Villages")
		if on:
			for b in ([c] if c is Button else c.find_children("*", "Button", true, false)):
				if b.has_meta("compact"):
					out.append(String(b.text))
	return out


# --- recipes_known_shown ------------------------------------------------------------------------------

func recipes_known_shown() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var who = w.entities.get(DYER)
	var real: bool = who != null and who.kind == "person" and who.alive and int(who.tier) == 1
	var kept := {}
	if not real:
		for id in w.entity_ids():
			var e = w.entities[id]
			if id != w.pc and e.kind == "person" and e.alive and e.pos != null and int(e.tier) == 1:
				who = e
				break
		kept = {"recipes": who.ai.get("recipes", []).duplicate(), "plans": who.ai.get("plans", []).duplicate(), "spells": who.spells.duplicate()}
		who.ai["recipes"] = m.defs.listed("processes").filter(func(id): return String(id).begins_with("dye_")) + ["sew_wool_cape", "sew_wool_tunic", "knit_mittens", "make_bow", "make_tent", "make_shield"]
		who.ai["plans"] = ["dye_vat"]
		who.spells = ["mend"] + m.defs.listed("spells").filter(func(sp): return Dark.is_art(m.defs, sp)).slice(0, 1)
	var regard: float = Social.opinion(w, who.id, pc.id)
	var ties: Array = w.bonds.duplicate()
	if not real:
		w.bonds = w.bonds.filter(func(b): return not (who.id in [b.a, b.b] and pc.id in [b.a, b.b]))
		w.touch_bonds()
	Social.shift(w, who.id, pc.id, -2.0 - regard)
	m._open_talk(who, "ask")
	await _frames(12)
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if _live(b) and b.has_meta("fold") and String(b.text).begins_with("Can't ask now"):
			b.pressed.emit()
	await _frames(8)
	var knows: Array = Knowledge.teachable(m.defs, who, pc).filter(func(k): return String(k).begins_with(Knowledge.PROCESS))
	var row = _button("Recipes %s knows" % who.name)
	check("one line for the recipes they know", row != null and row.disabled, _text().left(900))
	if row == null:
		return
	var said := String(row.get_meta("inside", ""))
	if said == "":
		said = _text()
	check("dyeing by its name, and what it takes", "yeing" in said and "teaches friends" in said, said.left(600))
	check("not a row a recipe", m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return String(b.text).contains("Dye ") or String(b.text).begins_with("Ask how to make")).is_empty(), "")
	check("the building they know", _button("Buildings %s knows" % who.name) != null, "")
	if not real:
		check("their spell, and no word of the hollow art", _button("Spells %s knows" % who.name) != null and not String(m.defs.get_def("spells", who.spells[1]).label).to_lower() in _text().to_lower(), _text().left(900))
	m.sheet._scroll.ensure_control_visible(row)
	await _frames(4)
	await _shot("talk_knows")
	var ev := InputEventMouseButton.new()   # (held: a greyed row's hold is read off the touch itself)
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	row.gui_input.emit(ev)
	await create_timer((UI.LONG_MS + 200) / 1000.0).timeout
	await _frames(6)
	check("every one of them in the card", knows.size() > 5 and knows.all(func(k): return (Knowledge.label(m.defs, k) if Knowledge.named(k) else String(m.defs.get_def("processes", Knowledge.id_of(k)).label)).to_lower() in String(m.sheet._detail_body.text).to_lower()) and m.sheet._detail.visible, "%d; %s" % [knows.size(), String(m.sheet._detail_body.text).left(600)])
	await _shot("talk_knows_card")
	if not real:
		Social.form(w, "friend", who.id, pc.id, {}, true)
		m._open_talk(who, "ask")
		await _frames(8)
		check("a friend: a row to ask for each, and no line", _button("Recipes %s knows" % who.name) == null and _button("Ask how to make (%d)" % knows.size()) != null, _text().left(700))
		w.bonds = ties
		w.touch_bonds()
		w._home_cache = {}
		who.ai["recipes"] = kept.recipes
		who.ai["plans"] = kept.plans
		who.spells = kept.spells
	Social.shift(w, who.id, pc.id, regard - Social.opinion(w, who.id, pc.id))


# --- toasts_wait_dream --------------------------------------------------------------------------------

func toasts_wait_dream() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home = w.entities.get(w.homestead)
	home.ai.erase(HelpDreams.KEY)
	var book: Dictionary = home.ai.get("almanac", {})
	book["disease:chill"] = Clock.day(w.time) + 1
	home.ai["almanac"] = book
	pc.action = null
	for id in m.defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.needs["rest"] = 20.0
	w.time = (Clock.day(w.time) + 1) * Clock.DAY + 22 * Clock.HOUR
	m.hud.toast("")
	for card in ["petition", "offer"]:   # (1.5, help_dream_pacing: a dream waits for a morning with no card to answer)
		pc.ai.erase(card)
	m._on_sleep()
	var k := 0
	var seen := []
	var waited := false
	while (m._sleeping or not m._night.is_empty()) and k < 6000:
		await process_frame
		k += 1
		if not m._between_up():
			for card in ["petition", "offer"]:   # (nor one that comes in the night, nor a season's turn)
				pc.ai.erase(card)
			m._season_due = ""
			m.season_card.visible = false
		if not m._night.is_empty() and bool(m._night.get("done", false)) or m._between_up():
			waited = waited or not m.hud.toasts_up().is_empty()
			if m.hud._toast_panel.is_visible_in_tree() and not m.hud.toasts_up().is_empty():
				seen.append(m.hud.toasts_up())
	await _frames(30)
	check("a help dream opened", m._between_up(), "due %s, a card %s (%s), season %s, state %s" % [HelpDreams.due(w, m.defs), m._card_waits(), [pc.ai.get("petition"), pc.ai.get("offer"), m.season_card.visible], m._season_due, HelpDreams.state(w)])
	check("waking was told, and waits", waited and not m.hud.toasts_up().is_empty(), str(m.hud.toasts_up()))
	check("no toast showed from the night's end to the dream", seen.is_empty(), str(seen))
	m.hud.toast("Something else happens.", m.hud.Palette.TEXT, 60.0)   # (long: a slow machine draws the next frames over more than three seconds)
	await _frames(300)
	check("nor over the dream, nor any that comes under it", not m.hud._toast_panel.is_visible_in_tree() and m.hud.toasts_up().size() >= 2, str(m.hud.toasts_up()))
	await _shot("dream_no_toast")
	m.between_ui._next.pressed.emit()
	await _frames(12)
	check("closed, they show, their time still to run", not m._between_up() and m.hud._toast_panel.is_visible_in_tree() and m.hud.toasts_up().has("Something else happens."), str(m.hud.toasts_up()))
	await _shot("dream_closed_toasts")
	check("nothing is held after", not m.hud.waiting, "")
	m.hud.toast("")
	home.ai.erase(HelpDreams.KEY)
	# a night with no dream due says its piece at once
	home.ai["almanac"] = {}


## 1.7 (everyone_at_a_glance): out of sight, a row says so; in sight, what they're doing; what they're best at is on it,
## and the nature only of those you know. (stall_overview): the stall at home says what is yours elsewhere.
func _at_a_glance(home: String) -> void:
	var w = m.world
	var pc = w.pc_entity()
	var other = Places.members(w, home).filter(func(x): return x.id != pc.id)[0]
	other.skills["medicine"] = 77.0
	m._open_roster(home)
	await _frames(6)
	var t := _text()
	check("glance: the best skill's level", "77" in t, t.left(600))
	check("glance: what somebody in sight is doing, or that they're out of sight", m._doing_now(other) in t or "Out of sight" in t, t.left(600))
	check("glance: a stranger's nature isn't told", m._nature_words(other, false).is_empty() or m._knows_how_they_fight(other))
	var far: String = _others(home)[0]
	var Consign = load("res://sim/systems/consign.gd")
	var pe = Consign._pe(w, far)
	m.sheet.open("Market stall")
	check("stall: nothing elsewhere, and it says so", m._stalls_elsewhere(pc, home) == 0 and "Nothing of yours is for sale anywhere else" in _text(), _text().left(400))
	pe.ai["consign"] = {"%d|wool_cloak" % pc.id: 2}
	pe.ai["owed"] = {str(pc.id): 31}
	pe.ai["sold"] = {"knife": 1}
	m.sheet.open("Market stall")
	var n: int = m._stalls_elsewhere(pc, home)
	m.sheet.fit()
	await _frames(6)
	t = _text()
	check("stall: what is where, what has sold, and the coin", n == 1 and "31" in t and "Sold 1" in t and "still for sale: 2" in t, t.left(500))
	await _shot("stall_elsewhere")
	for k in ["consign", "owed", "sold"]:
		pe.ai.erase(k)
	m._open_roster(home)
	await _frames(6)
