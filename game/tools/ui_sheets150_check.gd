extends SceneTree
## 1.5: the second batch of approved screen changes, on the real screen (411 x 888). Scenario names
## (`ui_sheets150::<name>`) are the asks ledger's proof:
##  - doing_under_the_name (talk_doing): a villager's sheet says what they are at now under their name, on every
##    tab, the words that float over them, a fight and a bad spell first, and nowhere twice;
##  - the_item_page (item_screen): the picture at one size, the facts beside it, what it does, "This one" in
##    its box (only what is particular, and what it means), the spare room over how another is made, Close last;
##  - the_kept_list_has_a_filter (1.6, kept_filter): a word leaves the stores that have it, and only it in them;
##  - a_kept_icon_opens_its_page (kept_icons_open): on Kept here, an icon opens its page, whose box says what that
##    store holds of it, and Close goes back to the list where it was;
##  - recipes_say_who_knows (recipe_teachers): on the Recipes tab, a recipe you don't know says who you know of
##    that does, the first few and how many more, and its page says it too;
##  - told_of_a_market (market_notice, help_dream_market): a toast on the morning of your village's market, once,
##    and the help page it brings;
##  - a_page_waits_for_another_card (help_dream_pacing): no help page on a morning with another card;
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_sheets150_check.gd -- --world-dir /abs/dir --no-new-world [--only a,b] [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Pictures := preload("res://view/pictures.gd")
const Sheet := preload("res://view/sheet.gd")

const SCENARIOS := ["doing_under_the_name", "the_item_page", "a_kept_icon_opens_its_page", "the_kept_list_has_a_filter", "recipes_say_who_knows", "told_of_a_market", "a_page_waits_for_another_card"]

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
	if n > 90000:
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
func _text() -> String:
	var out := PackedStringArray()
	for c in m.sheet.find_children("*", "", true, false):
		if not _live(c):
			continue
		if c is Button or c is Label or c is RichTextLabel:
			out.append(String(c.text))
		if c is Button and c.has_meta("inside"):
			out.append(String(c.get_meta("inside")))
	return "\n".join(out)


## The first shown button whose words begin with `head`.
func _button(head: String):
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and String(b.text).begins_with(head):
			return b
	return null


func _open_folds() -> void:
	for b in m.sheet.find_children("*", "Button", true, false):
		if _live(b) and b.has_meta("fold") and not bool(b.get_meta("fold_open", false)):
			b.pressed.emit()


func _give(stacks: Array, item: String, k: int) -> void:
	Inventory.add(stacks, item, k)
	m.world.ledger_change(item, k)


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


# --- talk_doing ---------------------------------------------------------------------------------------

func _villager():
	var w = m.world
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive and id != w.pc and e.pos != null and e.tier == 1:
			return e
	return null


func doing_under_the_name() -> void:
	var w = m.world
	var who = _villager()
	var was_action = who.action
	var was_goal = who.ai.get("goal", "")
	var pid := "dig_roots" if m.defs.has("processes", "dig_roots") else String(m.defs.ids("processes")[0])
	for regard in ["stranger", "friend"]:
		w.opinions[Vector2i(who.id, w.pc)] = 5.0 if regard == "stranger" else 80.0
		for row in [["work", "", ""], ["idle", "", ""], ["gather", "", ""], ["break", "", ""]]:
			who.action = null
			who.in_break = false
			who.ai["goal"] = ""
			var want := ""
			match String(row[0]):
				"work":
					who.action = {"type": "work", "process": pid, "elapsed": 0, "total": 100}
					want = m.map_view._ing(String(m.defs.get_def("processes", pid).label))
				"idle":
					want = "Going about their day"
				"gather":
					who.ai["goal"] = "sleep"
					want = String(m.map_view.GOAL_WORDS.sleep)
				"break":
					who.in_break = true
					who.break_state = {"why": "grieving"}
					want = "Not themselves: grieving"
			for tab in m.TALK_TABS.filter(func(t): return t == "about" or row[0] == "work"):
				m.sheet.close()
				m._open_talk(who, tab)
				await _frames(4)
				var said := []
				for l in m.sheet.find_children("*", "Label", true, false):
					if _live(l) and l.has_meta("talk_doing"):
						said.append(l)
				check("%s, %s, on %s: \"%s\"" % [regard, row[0], tab, want], said.size() == 1 and said[0].text == want
						and said[0].get_global_rect().position.y < 330.0 and said[0].is_visible_in_tree(), "%s; %s" % [said.map(func(l): return l.text), _text().left(200)])
				if tab == "about":
					check("%s, %s: not said again below" % [regard, row[0]], _text().count(want) == 1, _text().left(500))
				if row[0] == "work" and regard == "friend":
					await _shot("doing_%s" % tab)
	who.action = was_action
	who.in_break = false
	who.ai["goal"] = was_goal


# --- item_screen --------------------------------------------------------------------------------------

func _page_says() -> String:
	return String(m.sheet._detail_body.text) if m.sheet._detail.visible and m.sheet._page.visible else ""


func _by_meta(key: String) -> Array:
	return m.sheet._page.find_children("*", "Control", true, false).filter(func(c): return _live(c) and c.has_meta(key))


func the_item_page() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var kept: Array = pc.inventory.duplicate(true)
	pc.inventory.clear()
	Inventory.add(pc.inventory, "maul", 1, 60.0, 2)
	Inventory.add(pc.inventory, "iron", 3)
	Inventory.add(pc.inventory, "poles", 1)
	Inventory.add(pc.inventory, "rye_bread", 5, 60.0)
	Inventory.add(pc.inventory, "hide_cloak", 1)
	Inventory.add(pc.inventory, "wool", 4)
	var wells := {}
	var tops := {}
	for item in ["maul", "hide_cloak", "rye_bread", "wool", "torch", "linen_pouch"]:
		m._open_pack()
		await _frames(6)
		var st := {}
		for s in pc.inventory:
			if String(s.item) == item:
				st = s
		if st.is_empty():
			m._item_page(item)
		else:
			m._stack_card(st)
		await _frames(6)
		await _shot("item_" + item)
		var well: Control = _by_meta("page_picture")[0]
		wells[well.size] = true
		var r: Rect2 = m.sheet._detail.get_global_rect()
		tops[roundi(r.position.y)] = true
		var closes := _by_meta("page_close")
		check("%s: Close is the last thing, at the foot" % item, closes.size() == 1 and closes[0].text == "Close" and closes[0].get_global_rect().end.y > r.end.y - 16.0
				and closes[0].get_global_rect().end.y <= root.get_visible_rect().size.y, str(closes[0].get_global_rect()))
		var mk := _by_meta("page_make")
		if not mk.is_empty():
			check("%s: how it's made is at the foot, over Close" % item, absf(mk[0].get_global_rect().end.y - closes[0].get_global_rect().position.y) < 24.0, "")
		for l in m.sheet._page.find_children("*", "Label", true, false):
			if _live(l) and (l.get_global_rect().position.x < r.position.x or l.get_global_rect().end.x > r.end.x + 1.0):
				check("%s: nothing runs off the page" % item, false, l.text)
		m.sheet.put_away()
		await _frames(4)
		check("%s: put away, the pack is back" % item, m.sheet.visible and not m.sheet._detail.visible and m.sheet._title.is_visible_in_tree())
	check("the picture is one size on every page", wells.size() == 1, str(wells))
	check("a page is one height, whatever it says", tops.size() == 1, str(tops))
	# what each says
	m._stack_card(pc.inventory.filter(func(s): return String(s.item) == "maul")[0])
	await _frames(4)
	var t := _page_says()
	check("the maul: its type and its figures", "Weapon, two-handed" in t or "Tool and weapon, two-handed" in t, t)
	check("the maul: its damage with the grade in it", "+2 damage" in t and "Both hands" in t and "kg" in t, t)
	check("the maul: fine, and what that means", "Fine: hits 2 harder than a plain one, and is worth half as much again in trade." in t, t)
	check("the maul: how worn it is", " uses left" in t, t)
	check("the maul: how another is made, and what you have of it", "another" in t and "you have 3" in t, t)
	var box := _by_meta("this_one")
	check("what is particular is in a box of its own", box.size() == 1 and String(box[0].get_meta("this_one")) == "This one", str(box.size()))
	check("its bar is a share of its life", _by_meta("share").size() == 1 and float(_by_meta("share")[0].get_meta("share")) < 1.0)
	# an ingredient's page, and back
	var tiles := _by_meta("tile")
	check("a tile a thing it's made from", tiles.size() >= 1, str(tiles.size()))
	if not tiles.is_empty():
		var first := String(tiles[0].get_meta("tile"))
		tiles[0].pressed.emit()
		await _frames(4)
		check("a tap on one opens its page", String(m.sheet._detail_title.text).to_lower() == String(m.defs.get_def("items", first).label).to_lower(), m.sheet._detail_title.text)
		check("a kind and not one of them has no box", _by_meta("this_one").is_empty())
		check("its button goes back", _by_meta("page_close")[0].text == "Back")
		_by_meta("page_close")[0].pressed.emit()
		await _frames(4)
		check("to the maul", m.sheet._detail.visible and "maul" in String(m.sheet._detail_title.text).to_lower() and _by_meta("page_close")[0].text == "Close", m.sheet._detail_title.text)
	_by_meta("page_close")[0].pressed.emit()
	await _frames(4)
	check("and Close to the pack", not m.sheet._detail.visible and m.sheet.visible)
	m._stack_card(pc.inventory.filter(func(s): return String(s.item) == "rye_bread")[0])
	await _frames(4)
	t = _page_says()
	check("the bread: how fresh these are", "before it spoils" in t and "These" in t, t)
	m._stack_card(pc.inventory.filter(func(s): return String(s.item) == "wool")[0])
	await _frames(4)
	check("a plain thing has nothing particular to say", _by_meta("this_one").is_empty(), _page_says())
	# a card of words is as it was after a page
	m.sheet.describe("Plain", "Only words.")
	await _frames(4)
	check("a card of words is still a card of words", not m.sheet._page.visible and m.sheet._detail_scroll.is_visible_in_tree() and m.sheet._detail_close.is_visible_in_tree())
	m.sheet.put_away()
	await _frames(4)
	# a map: what is in this very one
	var key := ""
	for k in m.Knowledge.learnable(m.defs):
		if String(k).begins_with("structure:"):
			key = String(k)
			break
	m._plan_card(key)
	await _frames(6)
	await _shot("item_plan")
	check("a written plan says what is written in it", "How to build" in _page_says() and _by_meta("this_one").size() == 1, _page_says())
	m.sheet.put_away()
	pc.inventory.assign(kept)
	# every item's page can be put together
	for id in m.defs.listed("items"):
		var p: Dictionary = m.ItemPage.of(m, String(id), {"item": String(id), "qty": 1, "q": 0, "spoil": 0.0})
		if String(p.type) == "" or p.figures.is_empty():
			check("%s has a page" % id, false, str(p))


# --- 1.6: kept_filter ---------------------------------------------------------------------------------

## The designer: "In village where things are kept, add a filter here too so I can check if we have" something.
func the_kept_list_has_a_filter() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var rows: Array = m.Buildings.kept_where(w, m.defs, Places.area(w, Places.home_id(w, pc)))
	var s: Dictionary = rows[0][0]
	var was: Array = s.storage.duplicate(true)
	s.storage.clear()
	Inventory.add(s.storage, "spear", 2, 0.0, 2)
	Inventory.add(s.storage, "rye_bread", 10, 10.0)
	var stood: Vector2i = pc.pos
	pc.pos = Vector2i(int(s.pos[0]), int(s.pos[1]) + 1)
	if m._store_here(pc) == null:
		pc.pos = Vector2i(int(s.pos[0]), int(s.pos[1]))
	m._pack_tab = "kept"
	m._open_pack()
	await _frames(8)
	var seen := func(): return m.sheet.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and b.has_meta("chip_button")).map(func(b): return String(b.get_meta("chip_button")))
	var heads := func(): return m.sheet._rows.get_children().filter(func(c): return c.has_meta("heading") and c.visible).size()
	var all: Array = seen.call()
	var stores: int = heads.call()
	check("a filter over the list", m.sheet._filter != null and m.sheet._filter.is_visible_in_tree())
	m.sheet._filter.text = "spear"
	m.sheet._filter.text_changed.emit("spear")
	await _frames(4)
	await _shot("kept_filtered")
	check("only what matches, and the stores that have it", not seen.call().is_empty() and seen.call().all(func(k): return "spear" in k) and heads.call() >= 1 and heads.call() <= stores, "%s in %d of %d stores" % [seen.call(), heads.call(), stores])
	m.sheet._filter.text = "zzz"
	m.sheet._filter.text_changed.emit("zzz")
	await _frames(4)
	check("what you haven't got shows nothing", seen.call().is_empty() and heads.call() == 0, str(seen.call()))
	m.sheet._filter.text = ""
	m.sheet._filter.text_changed.emit("")
	await _frames(4)
	check("cleared, the list is as it was", seen.call() == all and heads.call() == stores, "%d of %d" % [seen.call().size(), all.size()])
	m.sheet.close()
	s.storage.assign(was)
	pc.pos = stood
	m._pack_tab = "pack"


# --- kept_icons_open ----------------------------------------------------------------------------------

func a_kept_icon_opens_its_page() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var area: Rect2i = Places.area(w, home)
	var rows: Array = m.Buildings.kept_where(w, m.defs, area)
	check("home has a store", not rows.is_empty(), home)
	if rows.is_empty():
		return
	var s: Dictionary = rows[0][0]
	var was: Array = s.storage.duplicate(true)
	s.storage.clear()
	Inventory.add(s.storage, "spear", 2, 0.0, 2)
	Inventory.add(s.storage, "spear", 1, 0.0, 1)
	Inventory.add(s.storage, "spear", 3, 30.0, 0)
	Inventory.add(s.storage, "rye_bread", 10, 10.0)
	s.storage.append({"item": "rye_bread", "qty": 10, "spoil": 90.0})   # (a second lot)
	Inventory.add(s.storage, "poles", 40)
	var stood: Vector2i = pc.pos
	pc.pos = Vector2i(int(s.pos[0]), int(s.pos[1]) + 1)
	if m._store_here(pc) == null:
		pc.pos = Vector2i(int(s.pos[0]), int(s.pos[1]))
	m._pack_tab = "kept"
	m._open_pack()
	await _frames(8)
	await _shot("kept_list")
	var chips: Array = m.sheet.find_children("*", "Button", true, false).filter(func(b): return _live(b) and b.has_meta("chip_button"))
	check("every icon is a button a thumb can hit", chips.size() >= 3 and chips.all(func(b): return b.size.y >= 44.0 and b.size.x >= 44.0), str(chips.map(func(b): return b.size)))
	var wide: float = root.get_visible_rect().size.x
	check("none runs off the sheet", chips.all(func(b): return b.get_global_rect().end.x <= wide), "")
	m.sheet._scroll.scroll_vertical = 40
	await _frames(2)
	var at: int = m.sheet._scroll.scroll_vertical
	var title: String = m.sheet._title.text
	for item in ["spear", "rye_bread", "poles"]:
		var b = null
		for c in m.sheet.find_children("*", "Button", true, false):
			if c.has_meta("chip_button") and String(c.get_meta("chip_button")) == item and b == null:
				b = c
		b.pressed.emit()
		await _frames(6)
		await _shot("kept_" + item)
		var t := _page_says()
		check("%s: its page opens" % item, t != "" and String(m.sheet._detail_title.text).to_lower() == String(m.defs.get_def("items", item).label).to_lower(), m.sheet._detail_title.text)
		check("%s: the box is what that store holds" % item, _by_meta("this_one").size() == 1 and String(_by_meta("this_one")[0].get_meta("this_one")).begins_with("In the "), t)
		match item:
			"spear":
				check("how many are fine, good, and plain", "2 fine, 1 good, and 3 plain." in t, t)
				check("and what fine means", "Fine: hits 2 harder" in t, t)
			"rye_bread":
				check("how many, and the soonest to spoil", "20 " in t and "The soonest to spoil: " in t, t)
			"poles":
				check("how many", "40 poles." in t, t)
		_by_meta("page_close")[0].pressed.emit()
		await _frames(6)
		check("%s: closed, the list is where it was" % item, m.sheet.visible and m.sheet._title.text == title and not m.sheet._detail.visible and absi(m.sheet._scroll.scroll_vertical - at) <= 1,
				"%s, %d was %d" % [m.sheet._title.text, m.sheet._scroll.scroll_vertical, at])
	s.storage.assign(was)
	pc.pos = stood
	m._pack_tab = "pack"


# --- recipe_teachers ----------------------------------------------------------------------------------

func recipes_say_who_knows() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var folk: Array = Places.members(w, home).filter(func(x): return x.id != pc.id and x.kind == "person" and x.alive)
	check("neighbours at home", folk.size() >= 2, str(folk.size()))
	var far := ""   # (and four of another village you've had word of)
	for pl in w.map.places:
		var id := String(pl.id)
		if id != home and w.place_ids.has(id) and Places.members(w, id).filter(func(x): return x.kind == "person" and x.alive).size() >= 4:
			far = id
			break
	var known_was = w.entities[w.homestead].ai.duplicate(true)
	m.Known.heard(w, {"k": "ways", "p": far, "s": "trade", "m": 5, "b": 2, "t": w.time})
	folk = folk.slice(0, 2) + Places.members(w, far).filter(func(x): return x.kind == "person" and x.alive).slice(0, 4)
	var pid := ""
	for k in m.Knowledge.learnable(m.defs):
		var d: Dictionary = m.defs.get_def("processes", String(k).get_slice(":", 1)) if String(k).begins_with("process:") else {}
		if not d.is_empty() and not m.Knowledge.knows(w, m.defs, pc, String(k)) and not d.get("requires", {}).has("station") and not d.outputs.is_empty():
			pid = String(k).get_slice(":", 1)
			break
	var was := {}
	for id in w.entity_ids():
		var rs: Array = w.entities[id].ai.get("recipes", [])
		was[id] = rs.duplicate()
		var less := rs.duplicate()
		less.erase(pid)
		w.entities[id].ai["recipes"] = less
	for x in folk:
		m.Knowledge._add(x, "process:" + pid)
	m._open_recipes()
	_open_folds()
	await _frames(8)
	var t := _text()
	var line := ""
	for l in t.split("\n"):
		if l.begins_with("Known to"):
			line = l
			break
	check("the row says who knows it, the first few and how many more", " at home; " in line and line.ends_with("; and 2 more."), line)
	var row = null
	for l in m.sheet.find_children("*", "Label", true, false):
		if _live(l) and "; and 2 more." in String(l.text):
			row = l
			break
	if row != null:
		m.sheet._scroll.ensure_control_visible(row)
	await _shot("recipes_known_to")
	var out_item := String(m.defs.get_def("processes", pid).outputs[0].item)
	m._item_page(out_item)
	await _frames(6)
	await _shot("item_known_to")
	check("and its page says so where it is made", "You don't know how to make it yet. Known to " in _page_says(), _page_says())
	m.sheet.put_away()
	for id in was:
		w.entities[id].ai["recipes"] = was[id]
	w.entities[w.homestead].ai = known_was


# --- market_notice, help_dream_market, help_dream_pacing ----------------------------------------------

func told_of_a_market() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var M = m.Mercantile
	if m.Buildings.market(w, m.defs, home) == null:
		var a: Rect2i = Places.area(w, home)
		var put := false
		for y in range(a.position.y, a.end.y):
			for x in range(a.position.x, a.end.x):
				var p := Vector2i(x, y)
				if not put and w.map.walkable(p) and w.map.walkable(p + Vector2i(1, 0)) and w.structure_at(p) == null and w.structure_at(p + Vector2i(1, 0)) == null and p != pc.pos:
					w.add_structure(m.defs, "market_stall", p)
					put = true
	m.sheet.close()
	var d: int = w.time / 86400
	while d % M.MARKET_EVERY != M.market_offset(home):
		d += 1
	var t0: int = w.time
	w.time = d * 86400 + 8 * 3600
	pc.ai.erase("markets")
	m._market_hour = -1
	m._market_watch()
	await _frames(20)
	await _shot("market_toast")
	var said: Array = m.hud.find_children("*", "Label", true, false).filter(func(l): return _live(l) and String(l.text).begins_with("Market day at ") and " today" in String(l.text))
	check("a toast on the morning of your village's market", said.size() == 1, str(said.size()))
	check("told: whole numbers kept", pc.ai.get("markets", {}).get(home, -9) == d and pc.ai.markets[home] is int, str(pc.ai.get("markets")))
	m._market_hour = -1
	m._market_watch()
	check("and only once", m.HelpDreams.met_lately(w, m.defs).has("markets") and m.MarketNotice.due(w, m.defs).filter(func(r): return bool(r.own)).is_empty())
	m._between().open_help(m.defs, Pictures.figure(w, m.defs, pc), "markets", func(): pass)
	await _frames(40)
	await _shot("dream_markets")
	var b = m._between()
	check("a page on markets", String(b._title.text) == "Markets", String(b._title.text))
	b._next.pressed.emit()
	await _frames(20)
	w.time = t0


func a_page_waits_for_another_card() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var home = w.entities[w.homestead]
	var kept = home.ai.get("help_dreams")
	home.ai["help_dreams"] = {"m": {"markets": w.time}}
	check("a page is due", m.HelpDreams.due(w, m.defs) != "")
	pc.ai["petition"] = {"kind": "trip_end", "from": -1, "until": w.time + 86400}
	check("not on a morning with a question to answer", m._card_waits())
	pc.ai.erase("petition")
	m._season_due = "summer"
	check("nor with the season's card", m._card_waits())
	m._season_due = ""
	check("nothing waiting", not m._card_waits())
	check("it keeps for the next", m.HelpDreams.due(w, m.defs) != "")
	if kept == null:
		home.ai.erase("help_dreams")
	else:
		home.ai["help_dreams"] = kept
