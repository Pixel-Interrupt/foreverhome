extends SceneTree
## 1.3 Mercantile, the traders' half, on the real screen (411 x 888; asks carrying_trade,
## trading_partners, market_day, leave_to_sell):
##  1. News → Prices shows where a thing is cheapest and where dearest ("Buy cheap, sell dear"), and
##     the market days heard of;
##  2. the Realm says who home trades with ("Trades with ...") and when its market is;
##  3. beside another village's market stall, Do offers "Leave goods to sell"; its sheet lists what
##     you carry that keeps, and a tap leaves it with the keeper; Do then offers Collect.
##   xvfb-run -a godot-4.8 --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_mercantile130_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const News := preload("res://sim/systems/news.gd")
const Clock := preload("res://sim/core/clock.gd")
const Merc := preload("res://sim/systems/mercantile.gd")
const Consign := preload("res://sim/systems/consign.gd")
const PLAN_KEY := "structure:stone_bridge"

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


func _texts(node: Node) -> String:
	var bits := PackedStringArray()
	for c in node.find_children("*", "Label", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	for c in node.find_children("*", "RichTextLabel", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	return " | ".join(bits)


func _button(words: String) -> Button:
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and (b.text.begins_with(words) or _texts(b).begins_with(words)):
			return b
	return null


## 1.5: the − and + row that says `words`, in sight; and its +.
func _counter(words: String) -> Node:
	for h in m.sheet.find_children("*", "HBoxContainer", true, false):
		if h.is_visible_in_tree() and h.get_children().any(func(c): return c is Label and c.has_meta("count")) \
				and h.get_children().any(func(c): return c is Label and c.text.begins_with(words)):
			return h
	return null


func _counter_shown(words: String) -> bool:
	return _counter(words) != null


func _plus(words: String) -> Button:
	for c in _counter(words).get_children():
		if c is Button and c.text == "+":
			return c
	return null


func _hold(b: Button) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = b.get_global_rect().get_center()
		ev.global_position = ev.position
		root.push_input(ev)
		await _frames(50 if down else 6)


func _coin_chip(n: String) -> bool:
	var b := _button("Collect")
	return b != null and b.find_children("*", "Label", true, false).any(func(l): return l.text == n) and not b.find_children("*", "TextureRect", true, false).is_empty()


func _stall_in(w, defs, pid: String):
	var s = Buildings.market(w, defs, pid)
	if s != null:
		return s
	var area := Places.area(w, pid)
	for y in range(area.position.y + 1, area.end.y - 1):
		for x in range(area.position.x + 1, area.end.x - 2):
			var p := Vector2i(x, y)
			var q := Vector2i(x + 1, y)
			if w.map.walkable(p) and w.map.walkable(q) and w.structure_at(p) == null and w.structure_at(q) == null \
					and Places.free_beside(w, Rect2i(p, Vector2i(2, 1)), p).x >= 0:
				return w.add_structure(defs, "market_stall", p)
	return null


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
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	var home := Places.home_id(w, pc)
	var others: Array = Rounds.markets(w, defs).filter(func(x): return String(x.id) != home and not x.get("lone", false))
	check("0: two villages besides home", others.size() >= 2, str(others.size()))
	if others.size() < 2:
		_end()
		return
	var a := String(others[0].id)
	var b := String(others[1].id)
	# --- 1. the Prices tab ---
	pc.ai["news"] = (pc.ai.get("news", []) as Array).filter(func(it): return String(it.get("k", "")) != "prices")
	News.learn(w, pc, {"k": "prices", "p": a, "t": w.time, "w": {"iron": 20, "hide": 40}, "f": 10})
	News.learn(w, pc, {"k": "prices", "p": b, "t": w.time, "w": {"iron": 90, "hide": 42}, "f": 10})
	_stall_in(w, defs, a)
	News.learn(w, pc, Merc.market_news(w, defs, a))
	m._open_news("prices")
	await _frames(8)
	var t := _texts(m.sheet)
	print("  %s" % t.substr(0, 600))
	check("1: the gaps shown", t.contains("Buy cheap, sell dear"), t)
	check("1: iron's gap named", t.contains("Iron:"), t)
	check("1: the hide's too small to show", not t.contains("Hide: 0.5 coin at"), t)
	check("1: the market day heard of", t.contains("Market day at") or t.contains("holds a market"), t)
	await _shot("mercantile130_prices")
	m.sheet.close()
	# --- 2. the Realm ---
	for i in 5:
		Merc.dealt(w, defs, home, a)
	m._open_realm()
	await _frames(8)
	t = _texts(m.sheet)
	check("2: home's partners", t.contains("Trades with"), t.substr(0, 800))
	await _shot("mercantile130_realm")
	m.sheet.close()
	# --- 1.5 (own_stall_says_how), 1.6 (own_stall_sells): home's own stall sells for the player too, and Do says the difference ---
	var was: Vector2i = pc.pos
	var ha := Places.area(w, home)
	var own = _stall_in(w, defs, home)
	if own == null:
		own = w.add_structure(defs, "market_stall", Places.free_beside(w, ha, ha.get_center()))
	pc.pos = Vector2i(int(own.pos[0]), int(own.pos[1]) + 1)
	pc.action = null
	m._open_do()
	await _frames(8)
	t = _texts(m.sheet)
	check("own_stall_says_how", t.contains("all the coin is yours") and t.contains("offered to them as they go") and (_button("Leave goods to sell") != null or Consign.keeper(w, defs, home) == null), "%s: %s" % [Consign.stall_beside(w, defs, pc), t.substr(0, 800)])
	await _shot("mercantile130_own_stall")
	# --- 1.5 (no_bare_headings): a heading over nothing but greyed buttons goes with them; one with a row stays ---
	m.sheet.open("Test")
	m.sheet.heading("Emptied")
	m.sheet.action("Read it", "Too hard.", false, func(): pass)
	m.sheet.heading("Kept")
	m.sheet.action("Not this", "No.", false, func(): pass)
	m.sheet.action("But this", "", true, func(): pass)
	m.sheet.heading("Last")
	m.sheet.action("Nor that", "No.", false, func(): pass)
	m.sheet.fit()
	await _frames(4)
	t = _texts(m.sheet)
	check("no_bare_headings", not t.contains("Emptied") and not t.contains("Last") and t.contains("Kept") and _button("But this") != null, t.substr(0, 400))
	m.sheet.close()
	pc.pos = was
	# --- 3. leave goods to sell ---
	var s = _stall_in(w, defs, a)
	var spot: Vector2i = Places.free_beside(w, Rect2i(Vector2i(int(s.pos[0]), int(s.pos[1])), Vector2i(2, 1)), Vector2i(int(s.pos[0]), int(s.pos[1])))
	pc.pos = spot
	pc.action = null
	Inventory.add(pc.inventory, "wool_cloak", 3)
	w.ledger_change("wool_cloak", 3)
	check("3: beside the stall", Consign.stall_beside(w, defs, pc) == a, "%s at %s" % [a, spot])
	m._open_do()
	await _frames(8)
	t = _texts(m.sheet)
	check("3: Do offers to leave goods", _button("Leave goods to sell") != null, t.substr(0, 800))
	await _shot("mercantile130_do")
	# 1.5: leave_equipped, leave_by_the_piece, leave_writings, collect_coin
	Inventory.add(pc.inventory, "wool_tunic", 1)   # (worn: the body's)
	w.ledger_change("wool_tunic", 1)
	Inventory.add(pc.inventory, "written_plan", 2, 0.0, 0, Inventory.NO_EN, PLAN_KEY)
	w.ledger_change("written_plan", 2)
	Inventory.add(pc.inventory, "berries", 3)
	w.ledger_change("berries", 3)
	check("collect_coin: Collect is there, greyed, at 0 coin", _button("Collect") != null and _button("Collect").disabled and _coin_chip("0"), t.substr(0, 800))
	m._open_leave(a)
	await _frames(8)
	t = _texts(m.sheet)
	await _shot("leave150_open")
	var on: int = m._equipped(pc).size()
	check("leave_equipped: a fold of its own, closed", on > 0 and _button("Equipped (") != null, t.substr(0, 800))
	check("leave_equipped: the tunic you wear isn't in the list", not _counter_shown("Wool tunic"), t.substr(0, 800))
	check("leave_equipped: the cloaks you don't wear are", _counter_shown("Wool cloak"), t.substr(0, 800))
	check("leave_writings: the plan is offered by what it teaches", _counter_shown("Plan: "), t.substr(0, 1200))
	check("leave_writings: what they won't take, with why", _button("The keeper won't take") != null, t.substr(0, 1200))
	check("leave_by_the_piece: nothing picked, nothing to leave", _button("Leave with the keeper") != null and _button("Leave with the keeper").disabled, t.substr(0, 600))
	var spare := Inventory.count(pc.inventory, "wool_cloak") - 1   # (one is over your shoulders)
	_plus("Wool cloak").pressed.emit()
	await _frames(4)
	check("leave_by_the_piece: a tap picks one", m._leave_picked() == {"wool_cloak": 1}, str(m._leave_picked()))
	await _hold(_plus("Wool cloak"))
	check("leave_by_the_piece: held, all but the one worn", m._leave_picked() == {"wool_cloak": spare} and spare >= 2, "%s of %d" % [m._leave_picked(), spare])
	_plus("Plan: ").pressed.emit()
	await _frames(4)
	await _shot("leave150_picked")
	var worn0: int = m._equipped(pc).size()
	_button("Leave with the keeper").pressed.emit()
	await _frames(8)
	check("3: left with the keeper", Consign.left_of(w, a, pc.id) == {"wool_cloak": spare, "written_plan#" + PLAN_KEY: 1} and Inventory.count(pc.inventory, "written_plan") == 1, str(Consign.left_of(w, a, pc.id)))
	check("leave_equipped: still wearing what was worn", m._equipped(pc).size() == worn0, "%d of %d" % [m._equipped(pc).size(), worn0])
	w.entities[int(w.place_ids[a])].ai["owed"] = {str(pc.id): 14}
	m._open_do()
	await _frames(8)
	await _shot("leave150_collect")
	check("collect_coin: 14 coin on the button", _button("Collect") != null and not _button("Collect").disabled and _coin_chip("14"), _texts(m.sheet).substr(0, 800))
	var c0 := Inventory.count(pc.inventory, "coin")
	_button("Collect").pressed.emit()
	await _frames(8)
	check("collect_coin: the coin, and the goods stay on sale", Inventory.count(pc.inventory, "coin") == c0 + 14 and int(Consign.left_of(w, a, pc.id).get("wool_cloak", 0)) == spare, str(Consign.left_of(w, a, pc.id)))
	check("collect_coin: greyed again", _button("Collect") != null and _button("Collect").disabled, _texts(m.sheet).substr(0, 600))
	_button("Take back what hasn't sold").pressed.emit()
	await _frames(8)
	check("collect_coin: the goods back by their own button, the plan as it was written", Consign.left_of(w, a, pc.id).is_empty() and Inventory.count_plan(pc.inventory, "written_plan", PLAN_KEY) == 2, str(pc.inventory))
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
