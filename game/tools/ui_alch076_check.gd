extends SceneTree
## 0.76 Alchemist on the real screen: the Character sheet's road (title, step, the fork's ways),
## a villager's title on the Talk sheet, an omen (a sign on the map, a calm toast, a quieter line in
## the bell: never a card), a dream said on waking, luck (one calm toast when beginner's luck
## starts; the day's luck a quiet line on the Character sheet, never the bell), the Do sheet's maps, a cache a map marked on the
## minimap, and Help.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_alch076_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Purpose := preload("res://sim/systems/purpose.gd")
const Aims := preload("res://sim/systems/aims.gd")
const Maps := preload("res://sim/systems/maps.gd")
const Omens := preload("res://sim/systems/omens.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Help := preload("res://view/help.gd")
const Palette := preload("res://view/palette.gd")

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


func _sheet_text() -> String:
	var out := PackedStringArray()
	for nd in m.sheet.find_children("*", "", true, false):
		if nd is CanvasItem and not nd.is_visible_in_tree():
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(String(nd.text))
	return "\n".join(out)


## Scrolls the sheet so the first label saying `words` is in view.
func _scroll_to(words: String) -> void:
	var sc: Array = [m.sheet._scroll]   # (0.84: the list's own; the card has a scroller of its own above it)
	for nd in m.sheet.find_children("*", "Label", true, false):
		if String(nd.text).to_lower().contains(words.to_lower()) and nd.is_visible_in_tree() and not sc.is_empty():
			sc[0].ensure_control_visible(nd)
			await _frames(4)
			sc[0].scroll_vertical += 120
			await _frames(4)
			return


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	# --- the road on the Character sheet, at a fork
	pc.spells.append("firebolt")
	pc.ai["aim"] = {"id": "magic", "skill": "", "since": w.time}
	Purpose._reached(w, defs, pc, pc.ai.aim)
	Purpose._reached(w, defs, pc, pc.ai.aim)   # (straight on to magic_2, then reached: the fork)
	check("the_player_is_at_the_fork", not pc.ai.has("aim") and Aims.continuations(w, defs, pc).size() == 2, str(pc.ai.get("aim")))
	m._open_character()
	await _frames(10)
	var t := _sheet_text()
	check("the_title_is_shown", t.contains("Adept"), t.left(300))
	check("the_fork_is_offered", t.to_lower().contains("the road forks") and t.contains("A healer's hands") and t.contains("Walk the hollow path"), "%s %s %s" % [t.to_lower().contains("the road forks"), t.contains("A healer's hands"), t.contains("Walk the dark path")] + t.replace("\n", " | ").substr(t.find("Purpose"), 900))
	check("each_way_says_what_it_brings", m._purpose_more("healer", "").contains("Reaching it: known as Healer") and not t.contains("Brings:"), m._purpose_more("healer", ""))   # 0.84: held for, not on the row
	m.hud.toast("")
	await _scroll_to("The road forks")
	await _shot("character_fork")
	Purpose.take_up(w, defs, pc, "healer")
	m._open_character()
	await _frames(10)
	t = _sheet_text()
	check("the_step_is_shown", t.contains("Step 3 of 3"), "")
	await _scroll_to("Step 3 of 3")
	await _shot("character_step")
	m.sheet.close()
	# --- a villager's title on Talk
	var who = null
	for o in w.living_people():
		if o != pc and o.kind == "person" and o.pos != null:
			who = o
			break
	if who != null:
		who.ai["aim"] = {"id": "build", "skill": "", "since": w.time}
		Purpose._reached(w, defs, who, who.ai.aim)
		m._open_talk(who, "about")   # (1.3, talk_sheet_redo: what they're known as is on the About tab)
		await _frames(10)
		t = _sheet_text()
		check("a_villagers_title_on_talk", t.contains("Builder"), t.left(300))
		await _shot("talk_title")
		m.sheet.close()
	# --- an omen: a sign on the map, a toast, a line in the bell; no card
	pc.ai["aim"] = {"id": "explore", "skill": "", "since": w.time}
	var tg: Dictionary = Omens.target(w, defs, pc, pc.ai.aim)
	if tg.is_empty():
		tg = {"what": "village", "name": "Far", "x": pc.pos.x + 40, "y": pc.pos.y - 10}
	var bell0: int = m.hud.history.size()
	Omens.show(w, defs, pc, tg)
	m._refresh_hud()
	await _frames(20)
	var up: Array = m.hud.toasts_up()
	check("the_omen_is_toasted", up.any(func(x): return String(x).contains("stag") or String(x).contains("glint") or String(x).contains("hawk")), str(up))
	var bell: Array = m.hud.history.slice(bell0).map(func(h): return str(h))
	check("the_omen_is_in_the_bell", bell.any(func(x): return x.contains("An omen")), str(bell))
	check("no_card_for_an_omen", not m.sheet.visible, "")
	var at: Vector2 = m.map_view._fx.omen_at(pc)
	check("the_sign_is_drawn_near", at.x >= 0.0 and at.distance_to(m.map_view.screen_pos_now(pc)) <= 6.5 * 16.0, str(at))
	await _shot("omen")
	# --- a dream
	w.record("dream", [pc.id], {"goal": "caches"})
	m._refresh_hud()
	await _frames(10)
	up = m.hud.toasts_up()
	check("a_dream_is_said", up.any(func(x): return String(x).contains("You dreamt of")), str(up))
	await _shot("dream")
	# --- luck: one calm toast when beginner's luck starts; the day's luck on the Character sheet alone
	m.hud.toast("")
	pc.ai.erase("aim")
	m.hud.clear_history()
	var h0: int = m.hud.history.size()
	var why := Purpose.take_up(w, defs, pc, "explore")
	m._refresh_hud()
	await _frames(10)
	var said: Array = m.hud.history.slice(h0)
	up = m.hud.toasts_up()
	var lucky := said.filter(func(x): return String(x.text).contains("Beginner's luck"))
	check("beginners_luck_one_calm_toast", why == "" and said.size() == 1 and lucky.size() == 1 and Color(lucky[0].colour) == Palette.TEXT \
			and up.filter(func(x): return String(x).contains("Beginner's luck")).size() == 1, "%s %s %s" % [why, said, up])
	await _shot("beginners_luck")
	m.hud.toast("")
	pc.ai.aim["since"] = w.time - 10 * 86400
	pc.ai.aim["p"] = 0
	m.hud.clear_history()
	h0 = m.hud.history.size()
	var ne: int = w.events.size()
	Aims.daily(w, defs, pc, pc.ai.aim, 0.5)
	m._refresh_hud()
	await _frames(10)
	check("the_days_luck_is_rolled", pc.ai.has("luck") and not pc.ai.luck.has("b"), str(pc.ai.get("luck")))
	check("the_days_luck_says_nothing", m.hud.history.size() == h0 and m.hud.toasts_up().is_empty() \
			and not w.events.slice(ne).any(func(ev): return String(ev.kind) == "luck"), "%s %s" % [m.hud.history.slice(h0), m.hud.toasts_up()])
	pc.ai["luck"] = {"k": "learn", "sk": "smithing"}
	m._open_character()
	await _frames(10)
	t = _sheet_text()
	check("the_days_luck_on_the_sheet", t.contains("Luck is with you today: lessons in smithing come quicker."), t.replace("\n", " | ").substr(t.find("Purpose"), 600))
	await _scroll_to("Luck is with you today")
	await _shot("character_luck")
	m.sheet.close()
	# --- maps in Do
	Inventory.add(pc.inventory, "paper", 2)
	Inventory.add(pc.inventory, "ink", 2)
	w.ledger_change("paper", 2)
	w.ledger_change("ink", 2)
	m._open_craft()   # (0.83.3: the plans are Craft's)
	await _frames(10)
	t = _sheet_text()
	check("do_offers_a_map", t.contains("Map all you've seen") and t.contains("Map the land about here"), t.left(400))
	await _shot("do_maps")
	m.sheet.close()
	# --- a cache a map marked, on the minimap
	var all: Array = Maps.caches(w, defs)
	var near := 0
	var bd := 1 << 30
	for i in all.size():
		var d: int = (Vector2i(int(all[i][0]), int(all[i][1])) - pc.pos).length_squared()
		if d < bd:
			bd = d
			near = i
	Maps.find(w, defs, pc, near, true)
	check("the_cache_is_marked", near in Maps.marked(w, defs, pc), "")
	m.minimap.toggle()
	await _frames(15)
	await _shot("minimap_cache")
	m.minimap.toggle()
	# --- Help
	var h := Help.text("aims", defs)
	check("help_tells_the_roads", h.contains("The roads") and h.contains("Omens") and h.contains("Dreams"), "")
	check("help_tells_maps", Help.text("calligraphy", defs).contains("[b]Maps[/b]") and Help.text("exploring", defs).contains("Glowing cairns"), "")
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
