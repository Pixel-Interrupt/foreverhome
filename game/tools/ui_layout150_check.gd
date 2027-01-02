extends SceneTree
## 1.5 (sheet_two_sizes, sheet_layout; docs/STYLE.md "Sheets"): every sheet the game can open from an ordinary
## world, opened, measured, and drawn. For each:
##  - size: it is one of the two standard sizes, the one SHEETS says, and stands on the bottom of the screen;
##  - top: what is read starts at the top, no spare room over it;
##  - low: where a few buttons are all there is to press, the last of them is at the sheet's foot, and the
##    spare room is over them;
##  - still: opened again (as every tap redraws it), it is the same size, its buttons where they were.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_layout150_check.gd -- --world-dir /abs/dir --no-new-world [--only a,b] [--shots DIR] [--look]
## `--look`: only opens and draws them (for pictures of how they were).
## tests/test_sheets150.py runs it.

const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Known := preload("res://sim/systems/known.gd")

const NEAR := 3.0   # px

var m: Node
var n := 0
var failed := 0
var started := false
var shots := ""
var look := false
var only: Array = []
var skipped: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		shots = String(args[i + 1])
		DirAccess.make_dir_recursive_absolute(shots)
	i = args.find("--only")
	if i >= 0 and i + 1 < args.size():
		only = Array(String(args[i + 1]).split(","))
	look = args.has("--look")
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	if look:
		return
	if not ok:
		print("FAIL %s: %s" % [name, why])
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


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(200)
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
	var table := _sheets()
	for row in table:
		if not only.is_empty() and not String(row[0]) in only:
			continue
		await _one(String(row[0]), String(row[1]), row[2])
	print("not opened: %s" % ", ".join(skipped))
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _live(c: Node) -> bool:
	return not c.is_queued_for_deletion() and (not (c is CanvasItem) or c.is_visible_in_tree())


## Everything shown in the list, in order, and in its places.
func _kids() -> Array:
	return m.sheet._rows.get_children().filter(func(c): return _live(c) and not c.has_meta("spring") and not c.has_meta("pad_bottom") and c.size.y > 0.5)


func _where() -> Dictionary:
	var out := {}
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if _live(b) and String(b.text) != "":
			out["%s#%d" % [String(b.text), out.size()]] = b.get_global_rect().position.y
	return out


func _one(name: String, size: String, act: Callable) -> void:
	m.sheet.close()
	m.minimap.hide()
	await _frames(2)
	act.call()
	await _frames(10)
	if not m.sheet.visible:
		skipped.append(name)
		return
	if shots != "":
		await _frames(2)
		root.get_texture().get_image().save_png(shots.path_join("sheet_%s.png" % name))
	if look:
		return
	var vh: float = root.get_visible_rect().size.y
	var r: Rect2 = m.sheet._panel.get_global_rect()
	var top_bar: float = m.sheet.top_bar.get_global_rect().end.y + m.sheet.TOP_GAP
	var is_half: bool = absf(r.size.y - vh * m.sheet.HALF) <= NEAR
	var is_full: bool = absf(r.position.y - top_bar) <= NEAR
	check(name, is_half or is_full, "neither size: %.0f tall, its top at %.0f" % [r.size.y, r.position.y])
	check(name, (size == "half") == is_half, "should be %s: %.0f tall" % [size, r.size.y])
	check(name, absf(r.end.y - (vh - 8.0)) <= NEAR, "stands on the bottom of the screen: %.0f of %.0f" % [r.end.y, vh])
	var kids := _kids()
	var list: Rect2 = m.sheet._scroll.get_global_rect()
	var low: bool = m.sheet.low_buttons()
	if not kids.is_empty() and not m.sheet.packed_down():
		var first: Rect2 = kids[0].get_global_rect()
		check(name, first.position.y - list.position.y <= 8.0 or (low and m.sheet.acts(kids[0])), "spare room at the top: %.0f" % (first.position.y - list.position.y))
		if low:
			var last: Rect2 = kids[-1].get_global_rect()
			check(name, last.end.y >= list.end.y - 8.0, "its buttons aren't at the foot: %.0f over it" % (list.end.y - last.end.y))
	# as a tap redraws it
	var was := _where()
	var scrolled: int = m.sheet._scroll.scroll_vertical
	act.call()
	await _frames(8)
	var r2: Rect2 = m.sheet._panel.get_global_rect()
	check(name, absf(r2.size.y - r.size.y) <= 1.0, "changes size when drawn again: %.0f, then %.0f" % [r.size.y, r2.size.y])
	var now := _where()
	if m.sheet._scroll.scroll_vertical == scrolled:
		for k in was:
			if now.has(k) and absf(float(now[k]) - float(was[k])) > 1.0:
				check(name, false, "'%s' moved %.0f px when drawn again" % [k, float(now[k]) - float(was[k])])
				break
	print("%s %s: %s%s" % ["ok" if failed == 0 else "--", name, "half" if is_half else "full", ", buttons low" if low else ""])


func _structure(test: Callable):
	var pc = m.world.pc_entity()
	var best = null
	var d := INF
	for s in m.world.structures:
		if test.call(s):
			var far := (Vector2(int(s.pos[0]), int(s.pos[1])) - Vector2(pc.pos)).length()
			if far < d:
				d = far
				best = s
	return best


func _give(item: String, k: int) -> void:
	Inventory.add(m.world.pc_entity().inventory, item, k)
	m.world.ledger_change(item, k)


func _sheets() -> Array:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var folk: Array = Places.members(w, home).filter(func(x): return x.id != pc.id and x.kind == "person" and x.alive and x.pos != null)
	var who = folk[0]
	pc.pos = Places.free_beside(w, Rect2i(who.pos, Vector2i.ONE), who.pos)
	w.opinions[Vector2i(who.id, pc.id)] = 70.0
	for it in ["axe", "spear", "bread", "wool", "paper", "ink_pot"]:
		if m.defs.has("items", it):
			_give(it, 6 if it in ["bread", "wool", "paper"] else 1)
	pc.skills["calligraphy"] = 3.0
	var others: Array = w.map.places.map(func(p): return String(p.id)).filter(func(id): return id != home and w.place_ids.has(id) and not Places.members(w, id).is_empty())
	var far: String = others[0]
	Known.heard(w, {"k": "ways", "p": far, "s": "trade", "m": 5, "b": 2, "t": w.time})
	var animal = null
	var child = null
	for id in w.entity_ids():
		var e = w.entities[id]
		if animal == null and e.kind == "animal" and e.alive and e.owner != -1 and e.pos != null:
			animal = e
		if child == null and e.kind == "child" and e.alive:
			child = e
	var store = _structure(func(s): return s.has("storage"))
	var building = _structure(func(s): return m.defs.get_def("structures", s.type).get("roof", false) or s.has("storage"))
	var grave = _structure(func(s): return String(s.type).contains("grave"))
	var marker = _structure(func(s): return m.Graves.place_of_marker(m.defs, s) != "")
	var out := [
		["do", "full", func(): m._open_do()],
		["do_craft", "full", func(): m._open_craft()],
		["do_magic", "full", func(): m._open_magic()],
		["do_build", "full", func(): m._open_build_list()],
		["people", "full", func(): m._open_people()],
		["need_you", "full", func(): m._open_need_you()],
		["pack", "full", func(): _pack("pack")],
		["storage", "full", func(): _pack("store")],
		["character", "full", func(): m._open_character()],
		["skills", "full", func(): m._open_skills()],
		["recipes", "full", func(): m._open_recipes()],
		["faith", "full", func(): m._open_faith()],
		["realm", "full", func(): m._open_realm()],
		["news", "full", func(): m._open_news("news")],
		["prices", "full", func(): m._open_news("prices")],
		["trading", "full", func(): m._open_news("trading")],
		["trade", "full", func(): m._open_trade(who)],
		["rest", "full", func(): m._open_rest()],
		["year", "full", func(): m._open_year()],
		["mood", "full", func(): m._open_mood()],
		["health", "full", func(): m._open_health()],
		["stance", "full", func(): m._open_stance()],
		["their_stance", "full", func(): m._open_their_stance(who)],
		["history", "full", func(): m._open_history()],
		["fold", "full", func(): m._open_fold("The day", ["One thing happened.", "Then another."])],
		["fight_log", "full", func(): m._open_fight_log()],
		["roster", "full", func(): m._open_roster(home)],
		["village_known", "full", func(): m._open_village_known(far)],
		["covenant", "full", func(): m._open_covenant(home)],
		["declare", "full", func(): m._open_declare(home)],
		["chores", "full", func(): m._open_chores(home)],
		["project", "full", func(): m._open_project(home)],
		["ask_chore", "full", func(): m._open_ask_chore(home, String(m.defs.ids("chores")[0]) if m.defs.has_method("ids") and not m.defs.ids("chores").is_empty() else "water")],
		["band", "full", func(): m._open_band()],
		["trip_targets", "full", func(): m._open_trip_targets("scout")],
		["explore", "full", func(): m._open_trip_targets("explore")],   # 1.7 (explore_tabs)
		["strike_out", "full", func(): m._camp_rows().open_settle()],   # 1.7
		["family", "full", func(): m._open_family(who.id)],
		["services", "full", func(): m._open_services(who.id)],
		["pact_talk", "full", func(): m._open_pact_talk(who.id)],
		["write", "full", func(): m._open_write(func(): m.sheet.close())],
		["leave_to_sell", "full", func(): m._open_leave(home)],
		["stand_in", "full", func(): m._open_stand_in()],
		["inspect", "full", func(): m._open_inspect(pc.pos + Vector2i(3, 0))],
		["story", "full", func(): m._open_story(pc.id)],
		["obituaries", "full", func(): m.HistoryScreens.obituaries(m.sheet, w, m.defs)],
		["fights", "full", func(): m.HistoryScreens.fights(m.sheet, w, m.defs)],
		["home_history", "full", func(): m.HistoryScreens.homestead(m.sheet, w, m.defs)],
		["stance_cards", "full", func(): m._cards().open_list()],
		["heading", "half", func(): m._open_heading()],
		["begin_again", "half", func(): m._open_begin_again()],
		["who", "half", func(): m._open_which(who)],
		["equip", "half", func(): m._open_equip_choice("axe", 0)],
		["how_many", "half", func(): m._open_quantity("bread", 6, "Drop")],
		["sure", "half", func(): m._confirm("Leave band?", "They will go back without you, each to their own home.", "Leave band", func(): pass)],
		["attack", "half", func(): m._open_assault(who.id)],
		["new_flag", "half", func(): m._open_new_flag(pc.pos + Vector2i(5, 0))],
		["rename", "half", func(): m._open_rename(home)],
		["dream_first", "half", func(): m._dream().offer()],
		["found_here", "half", func(): m._found_card().open()],
	]
	for tab in ["about", "ask", "kindness", "family"]:
		out.append(["talk_" + tab, "full", func(): m._open_talk(who, tab)])
	for need in m.defs.ids("needs") if m.defs.has_method("ids") else ["food"]:
		out.append(["need_" + String(need), "full", func(): m._open_need(String(need))])
	if animal != null:
		out.append(["animal", "full", func(): m._open_animal(animal)])
		out.append(["name_animal", "half", func(): m._open_name_animal(animal.id)])
	if child != null:
		out.append(["child", "full", func(): m._open_child(child)])
	if building != null:
		out.append(["building", "full", func(): m._open_building(building)])
		out.append(["take_down", "half", func(): m._open_dismantle(int(building.id))])
		out.append(["set_alight", "half", func(): m._open_set_alight(building)])
	if grave != null:
		out.append(["grave", "full", func(): m._open_grave(grave)])
	if marker != null:
		out.append(["burial_ground", "full", func(): m._open_ground_marker(marker)])
	var well = _structure(func(s): return String(s.type) == "well")
	if well != null:
		out.append(["poison", "half", func(): m._open_taint(int(well.id))])
	return out


func _pack(tab: String) -> void:
	m._pack_tab = tab
	m._open_pack()
