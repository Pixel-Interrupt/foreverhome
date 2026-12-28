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
	m._open_leave(a)
	await _frames(8)
	t = _texts(m.sheet)
	var leave := _button("Leave 3 wool cloaks")
	check("3: the cloaks listed", leave != null, t.substr(0, 600))
	if leave != null:
		leave.pressed.emit()
		await _frames(8)
	check("3: left with the keeper", int(Consign.left_of(w, a, pc.id).get("wool_cloak", 0)) == 3 and Inventory.count(pc.inventory, "wool_cloak") == 0, str(Consign.left_of(w, a, pc.id)))
	m._open_do()
	await _frames(8)
	check("3: Collect offered", _button("Collect") != null, _texts(m.sheet).substr(0, 800))
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
