extends SceneTree
## 1.3 (do_tab_icons, stance_tabs, realm_tabs): every tabbed sheet's tabs in one bar at the sheet's
## foot, directly over Close, on the real screen (411 x 888):
##  - the bar is at the bottom of the sheet, over Close with only the sheet's usual gap between;
##  - it keeps the same place (the same rectangle on the screen) while switching tabs;
##  - every tab has a picture beside its word;
##  - tabs keep fixed slots: the same tabs in the same order on every tab, a tab with nothing to show
##    greyed (an empty Here, a Cast before any magic, no store beside you, Formations when you lead
##    nobody), and a tap on a greyed one toasts why and changes nothing;
##  - Do still opens on Craft when Here is empty;
##  - the Stance sheet has Stances and Formations, the Realm sheet Your village and Elsewhere.
## Sheets: Do, Talk, Skills, Pack, News, Stance, and Realm. Scenario names (`tabs130::<name>`) are the
## ledger's proof: do_bar_at_the_foot, bars_stay_put, every_tab_has_a_picture, greyed_tabs_say_why,
## do_opens_on_craft_when_here_is_empty, stance_has_two_tabs, realm_has_two_tabs.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_tabs130_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Formations := preload("res://sim/systems/formations.gd")
const Commands := preload("res://sim/core/commands.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var scen := {}   # scenario -> failures


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(sc: String, name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + "%s: %s" % [sc, name] + ("" if ok else ": " + why))
	if not scen.has(sc):
		scen[sc] = 0
	if not ok:
		failed += 1
		scen[sc] += 1


func _process(_delta: float) -> bool:
	n += 1
	if n > 90000:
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


func _tabs() -> Array:
	return m.sheet.tab_buttons()


func _ids() -> Array:
	return _tabs().map(func(b): return String(b.get_meta("tab")))


func _tab(id: String) -> Button:
	for b in _tabs():
		if String(b.get_meta("tab")) == id:
			return b
	return null


func _lit() -> String:
	for b in _tabs():
		if b.button_pressed:
			return String(b.get_meta("tab"))
	return ""


func _greyed() -> Array:
	return _tabs().filter(func(b): return b.has_meta("tab_greyed")).map(func(b): return String(b.get_meta("tab")))


func _rect() -> Rect2:
	return m.sheet.tab_bar_rect()


## The bar at the sheet's foot: under the list, over Close with only the sheet's gap between, every tab
## a picture, one lit; then each usable tab pressed in turn: the bar the same rectangle, the same tabs.
func _sheet_bar(sheet_name: String, open: Callable) -> void:
	open.call()
	await _frames(6)
	var r := _rect()
	var close: Rect2 = m.sheet.close_button.get_global_rect()
	var list: Rect2 = m.sheet._scroll.get_global_rect()
	var gap := close.position.y - r.end.y
	var sc := "do_bar_at_the_foot" if sheet_name == "Do" else "bars_at_the_foot"
	check(sc, "%s: a tab bar" % sheet_name, r.size.y > 0.0 and not _tabs().is_empty(), str(r))
	check(sc, "%s: directly over Close (gap %.0f px)" % [sheet_name, gap], gap >= 0.0 and gap <= 10.0, "bar %s close %s" % [r, close])
	check(sc, "%s: under the list" % sheet_name, list.end.y <= r.position.y + 0.5, "list %s bar %s" % [list, r])
	check(sc, "%s: as wide as Close" % sheet_name, absf(r.position.x - close.position.x) <= 8.0 and absf(r.end.x - close.end.x) <= 8.0, "bar %s close %s" % [r, close])
	check(sc, "%s: one tab lit" % sheet_name, _lit() != "", str(_ids()))
	check("every_tab_has_a_picture", "%s: a picture beside every tab's word" % sheet_name,
			_tabs().all(func(b): return b.icon != null and b.get_meta("icon_of", null) is Texture2D and String(b.text) != ""), str(_tabs().map(func(b): return [b.text, b.icon != null])))
	check(sc, "%s: tabs the height of a button" % sheet_name, _tabs().all(func(b): return absf(b.size.y - 48.0) <= 2.0), str(_tabs().map(func(b): return b.size.y)))
	var ids: Array = _ids()
	var greyed: Array = _greyed()
	for id in ids:
		if greyed.has(id):
			continue
		var b := _tab(id)
		b.pressed.emit()
		await _frames(6)
		check("bars_stay_put", "%s → %s: the bar has the same place" % [sheet_name, id], _rect().is_equal_approx(r), "%s then %s" % [r, _rect()])
		check("bars_stay_put", "%s → %s: the same tabs in the same slots" % [sheet_name, id], _ids() == ids, "%s then %s" % [ids, _ids()])
		check("bars_stay_put", "%s → %s: that tab lit" % [sheet_name, id], _lit() == id, _lit())


## A tap on a greyed tab: its why toasted, the sheet as it was.
func _greyed_tap(sheet_name: String, id: String, why_has: String) -> void:
	var b := _tab(id)
	check("greyed_tabs_say_why", "%s: %s greyed" % [sheet_name, id], b != null and b.has_meta("tab_greyed"), str(_greyed()))
	if b == null:
		return
	var title: String = m.sheet._title.text
	var lit := _lit()
	for t in m.hud._stack.duplicate():
		m.hud._stack.erase(t)
	b.pressed.emit()
	await _frames(4)
	var up: Array = m.hud.toasts_up()
	check("greyed_tabs_say_why", "%s: a tap on %s says why" % [sheet_name, id], up.any(func(t): return String(t).contains(why_has)), str(up))
	check("greyed_tabs_say_why", "%s: and changes nothing" % sheet_name, m.sheet.visible and m.sheet._title.text == title and _lit() == lit and not b.button_pressed, "%s / %s, lit %s" % [title, m.sheet._title.text, _lit()])


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(240)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	m._stop_time()
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400   # (no offers over the sheets)
	for k in pc.needs:
		pc.needs[k] = 90.0
	var start: Vector2i = pc.pos

	# --- Do: Here with something (a torch to light), magic known ---
	Inventory.add(pc.inventory, "torch", 1)
	w.ledger_change("torch", 1)
	if not pc.skills.has("magic"):
		pc.skills["magic"] = 1.0
	m._do_last = ""
	await _sheet_bar("Do", func(): m.hud.do_pressed.emit())
	check("do_bar_at_the_foot", "Do: Here, Craft, Cast, and Build in that order", _ids() == ["here", "craft", "magic", "build"] and _tabs().map(func(b): return String(b.text)) == ["Here", "Craft", "Cast", "Build"], str(_ids()))
	m._open_do()
	await _frames(6)
	await _shot("tabs130_do")
	m.sheet.close()

	# --- Do where Here has nothing, and no magic: Here and Cast greyed, still in their slots ---
	var kept_inv: Array = pc.inventory.duplicate(true)
	var kept_skills: Dictionary = pc.skills.duplicate(true)
	var kept_spells: Array = pc.spells.duplicate(true)
	pc.inventory.clear()
	pc.skills.erase("magic")
	pc.skills.erase("oaksinging")
	pc.spells.clear()
	var empty := Vector2i(-1, -1)
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if empty.x >= 0 or (absi(dx) != r and absi(dy) != r):
					continue
				var p := start + Vector2i(dx, dy)
				if not w.map.in_bounds(p) or not w.map.walkable(p) or w.structure_at(p) != null:
					continue
				pc.pos = p
				if not m._here_any():
					empty = p
		if empty.x >= 0:
			break
	check("do_opens_on_craft_when_here_is_empty", "open ground with nothing to do", empty.x >= 0, "")
	if empty.x >= 0:
		pc.pos = empty
		m._do_last = ""
		m.hud.do_pressed.emit()
		await _frames(6)
		check("do_opens_on_craft_when_here_is_empty", "Do opens on Craft", m.sheet.visible and m.sheet._title.text == "What to make" and _lit() == "craft", "%s, lit %s" % [m.sheet._title.text, _lit()])
		check("do_opens_on_craft_when_here_is_empty", "Here keeps its slot, greyed", _ids() == ["here", "craft", "magic", "build"] and _greyed().has("here"), "%s greyed %s" % [_ids(), _greyed()])
		await _shot("tabs130_do_greyed")
		await _greyed_tap("Do", "here", "Nothing to do")
		await _greyed_tap("Do", "magic", "magic")
		await _sheet_bar("Do (greyed)", func(): m._open_craft())
		m.sheet.close()
	pc.pos = start
	pc.inventory.assign(kept_inv)
	pc.skills = kept_skills
	pc.spells.assign(kept_spells)

	# --- Talk ---
	await _sheet_bar("Talk", func(): m._open_people())
	check("bars_at_the_foot", "Talk: About, Need you, and Band", _ids() == ["about", "need", "band"], str(_ids()))
	m.sheet.close()
	# --- Skills ---
	await _sheet_bar("Skills", func(): m._open_skills())
	check("bars_at_the_foot", "Skills: You, Skills, and Recipes", _ids() == ["you", "skills", "recipes"], str(_ids()))
	m.sheet.close()
	# --- Pack: away from any store, Store greyed in its slot ---
	var open_ground := Vector2i(-1, -1)
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if open_ground.x >= 0 or (absi(dx) != r and absi(dy) != r):
					continue
				var p := start + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null and Commands.store_near(w, defs, p) == null and Commands.pile_at(w, defs, p) == null:
					open_ground = p
		if open_ground.x >= 0:
			break
	if open_ground.x >= 0:
		pc.pos = open_ground
	m._pack_tab = "pack"
	await _sheet_bar("Pack", func(): m._open_pack())
	check("bars_at_the_foot", "Pack: Pack then Store", _ids().slice(0, 2) == ["pack", "store"], str(_ids()))
	await _greyed_tap("Pack", "store", "Nothing to keep things in")
	m.sheet.close()
	pc.pos = start
	# --- News ---
	await _sheet_bar("News", func(): m._open_news("news"))
	check("bars_at_the_foot", "News: News, Trading, and Prices", _ids() == ["news", "trading", "prices"], str(_ids()))
	m.sheet.close()

	# --- Stance: two tabs, Formations greyed while you lead nobody ---
	var home := Places.home_id(w, pc)
	var pe = Trouble.place_entity(w, home)
	var mates: Array = Places.members(w, home).filter(func(x): return x != pc)
	if pe != null and not mates.is_empty():
		pe.ai["head"] = mates[0].id
	pc.ai.erase("follow")
	m._stance_tab = "stances"
	m._open_stance()
	await _frames(6)
	check("stance_has_two_tabs", "Stance: Stances and Formations", _ids() == ["stances", "formations"] and _tabs().map(func(b): return String(b.text)) == ["Stances", "Formations"], str(_ids()))
	check("stance_has_two_tabs", "leading nobody, Formations greyed", not Formations.leads(w, defs, pc) and _greyed() == ["formations"], str(_greyed()))
	await _greyed_tap("Stance", "formations", "Formations are for")
	if pe != null:
		pe.ai["head"] = pc.id
	pc.born = mini(int(pc.born), w.time - 25 * 60 * 86400)
	check("stance_has_two_tabs", "heading the village, the player leads", Formations.leads(w, defs, pc), "")
	await _sheet_bar("Stance", func(): m._open_stance("stances"))
	m._open_stance("stances")
	await _frames(6)
	check("stance_has_two_tabs", "Stances: the cards, no formations", not m.sheet._rows.find_children("*", "Control", true, false).any(func(c): return c.has_meta("formation") and not c.is_queued_for_deletion()), "")
	m._open_stance("formations")
	await _frames(6)
	var pics: Array = m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion() and b.has_meta("formation"))
	check("stance_has_two_tabs", "Formations: the six to choose from", _lit() == "formations" and pics.size() == 6, "lit %s, %d" % [_lit(), pics.size()])
	await _shot("tabs130_stance_formations")
	m.sheet.close()
	m._open_stance()
	await _frames(4)
	check("stance_has_two_tabs", "it opens on the tab last shown", _lit() == "formations", _lit())
	m.sheet.close()
	m._stance_tab = "stances"

	# --- Realm: Your village and Elsewhere ---
	m._realm_tab = "home"
	await _sheet_bar("Realm", func(): m._open_realm())
	check("realm_has_two_tabs", "Realm: Your village and Elsewhere", _ids() == ["home", "elsewhere"] and _tabs().map(func(b): return String(b.text)) == ["Your village", "Elsewhere"], str(_ids()))
	m._open_realm("home")
	await _frames(6)
	var home_text := _texts()
	await _shot("tabs130_realm_home")
	check("realm_has_two_tabs", "Your village: the village at a glance", home_text.contains("People") and home_text.contains("Its drive"), home_text.left(300))
	check("realm_has_two_tabs", "Your village: nothing of elsewhere", not home_text.contains("Villages: what you've heard") and not home_text.contains("Borders and draw"), home_text.left(300))
	m._open_realm("elsewhere")
	await _frames(6)
	var away_text := _texts()
	await _shot("tabs130_realm_elsewhere")
	check("realm_has_two_tabs", "Elsewhere: other villages, not your own", not away_text.contains("Its drive") and away_text.contains("Pacts"), away_text.left(300))
	m.sheet.close()

	var names := scen.keys()
	names.sort()
	for k in names:
		print("tabs130::%s %s" % [k, "ok" if int(scen[k]) == 0 else "FAILED %d" % int(scen[k])])
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _texts() -> String:
	var bits := PackedStringArray()
	for c in m.sheet._rows.find_children("*", "Label", true, false):
		if c.is_visible_in_tree() and not c.is_queued_for_deletion():
			bits.append(c.text)
	for c in m.sheet._rows.find_children("*", "Button", true, false):
		if c.is_visible_in_tree() and not c.is_queued_for_deletion():
			bits.append(c.text)
	return " | ".join(bits)
