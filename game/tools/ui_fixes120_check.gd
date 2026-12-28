extends SceneTree
## 1.2's smaller fixes on the real screen (411 x 888):
##  1. family_tree_colours: in the family tree the character you play is green, one you played before gold,
##     anyone else their map colour;
##  2. trading_search: News' Traders filter is Trading (1.3: a tab of News), with a box to find goods: typing "linen" lists the
##     village you have word of that holds some, with its price, and the box stays as the rows change;
##  3. crossing_map_terrain: the crossing's world map draws the lands been to in their ground (the land
##     left is a picture, not an empty cell).
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_fixes120_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Palette := preload("res://view/palette.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Places := preload("res://sim/systems/places.gd")
const Known := preload("res://sim/systems/known.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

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


func _find(node: Node, meta: String) -> Array:
	var out := []
	var stack: Array = [node]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd.has_meta(meta) and not nd.is_queued_for_deletion():
			out.append(nd)
		stack.append_array(nd.get_children())
	return out


func _tree():
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd.get_script() != null and String(nd.get_script().resource_path).ends_with("family_tree.gd") and nd.is_visible_in_tree():
			return nd
		stack.append_array(nd.get_children())
	return null


func _card(tree, id: int) -> Dictionary:
	for c in tree.cards:
		if int(c.entry.get("id", -1)) == id:
			return c
	return {}


func _texts(node: Node) -> String:
	var bits := PackedStringArray()
	for c in node.find_children("*", "Label", true, false):
		if c.is_visible_in_tree():
			bits.append(c.text)
	return " | ".join(bits)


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
	# --- 1. the family tree's colours ---
	var folk: Array = w.living_people().filter(func(e): return e.id != w.pc)
	var ma = folk[0]
	var pa = folk[1]
	for b in w.bonds.duplicate():
		if String(b.type) in ["parent", "partner"] and (int(b.a) in [pc.id, ma.id, pa.id] or int(b.b) in [pc.id, ma.id, pa.id]):
			Social.end(w, b, "a check")
	Social.form(w, "parent", ma.id, pc.id, {}, true)
	Social.form(w, "parent", pa.id, pc.id, {}, true)
	pa.alive = false
	pa.died = w.time
	w.lineage.insert(0, {"id": pa.id, "from": w.time - 1000, "until": w.time - 10})   # (played before: the line's earlier character)
	m._open_family(pc.id)
	await _frames(6)
	var tree = _tree()
	check("1: the family sheet shows a tree", tree != null, "")
	if tree != null:
		var cme := _card(tree, pc.id)
		var cpa := _card(tree, pa.id)
		var cma := _card(tree, ma.id)
		check("1: you in green", not cme.is_empty() and cme.entry.colour == Palette.ON_MAP_PC, str(cme.get("entry", {}).get("colour")))
		check("1: the one you played before in gold", not cpa.is_empty() and cpa.entry.colour == Palette.ON_MAP_PAST, str(cpa.get("entry", {}).get("colour")))
		check("1: anyone else their map colour", not cma.is_empty() and cma.entry.colour == m.map_view.name_colour(ma), str(cma.get("entry", {}).get("colour")))
		check("1: gold and green differ", Palette.ON_MAP_PAST != Palette.ON_MAP_PC, "")
	await _shot("fixes120_tree")
	m.sheet.close()
	w.lineage.remove_at(0)
	# --- 2. Trading: finding goods ---
	var home := Places.home_id(w, pc)
	var other := ""
	for p in w.map.places:
		var pid := String(p.id)
		if pid != home and w.place_ids.has(pid) and not Places.members(w, pid).is_empty() and not Places.stores(w, defs, Places.area(w, pid)).is_empty():
			other = pid
			break
	check("2: a village to find goods in", other != "", "")
	if other != "":
		var e = Known._entry(w, other)
		e["t"] = w.time   # (word of it reached the household)
		var st: Dictionary = Places.stores(w, defs, Places.area(w, other))[0]
		Inventory.add(st.storage, "linen", 5, 0.0)
		w.ledger_change("linen", 5)
		m._news_find = ""
		m._open_news("news")
		await _frames(4)
		# 1.3 (do_tab_icons): Trading is a tab of News, in the bar at the sheet's foot
		var finds := _find(m.sheet, "news_tab").filter(func(b): return String(b.get_meta("news_tab")) == "trading")
		check("2: News has a Trading tab", finds.size() == 1 and String(finds[0].text).contains("Trading") and not String(finds[0].text).contains("Traders"), str(finds.map(func(b): return b.text)))
		if finds.size() == 1:
			finds[0].pressed.emit()
			await _frames(4)
		var boxes := _find(m.sheet, "trade_search")
		check("2: with a box to find goods", boxes.size() == 1 and boxes[0] is LineEdit, str(boxes.size()))
		if boxes.size() == 1:
			var box: LineEdit = boxes[0]
			box.text = "linen"
			box.text_changed.emit("linen")
			await _frames(4)
			var goods := _find(m.sheet, "good")
			var label := Places.label(w, other)
			check("2: linen found where it is", goods.any(func(g): return String(g.get_meta("good").item) == "linen" and String(g.get_meta("good").place) == label), str(goods.map(func(g): return g.get_meta("good"))))
			check("2: its price in coin, and how many", _texts(m.sheet).contains("coin each") and _texts(m.sheet).contains("5 in their stores"), _texts(m.sheet).right(400))
			check("2: the box stays as the rows change (the keyboard stays up)", is_instance_valid(box) and not box.is_queued_for_deletion() and _find(m.sheet, "trade_search")[0] == box, "")
			await _shot("fixes120_trading")
			box.text = "zzzz"
			box.text_changed.emit("zzzz")
			await _frames(4)
			check("2: nothing by a name nothing has", _find(m.sheet, "good").is_empty() and _texts(m.sheet).contains("Nothing goes by that name"), _texts(m.sheet).right(300))
			box.text = ""
			box.text_changed.emit("")
		m._news_find = ""
		m.sheet.close()
	# --- 3. the crossing's map draws the lands been to ---
	check("3: on a world of lands", Atlas.on(w), str(w.cell))
	if Atlas.on(w):
		var start := String(w.cell)
		var at := Vector2i(w.map.width - 1, w.map.height / 3)
		for i in 400:
			var p: Vector2i = at + Vector2i(0, i)
			if p.y < w.map.height and w.map.walkable(p) and w.structure_at(p) == null:
				pc.pos = p
				pc.action = null
				break
		m._start_cross(Atlas.EAST)
		await _frames(3)
		var grid = m.crossing_screen.grid
		check("3: the crossing's map has the definitions", grid.defs != null, "")
		check("3: the land left is drawn in its ground", grid.pictures_drawn.has(start), str(grid.pictures_drawn))
		await _shot("fixes120_crossing")
		for i in 30000:
			await process_frame
			if m._cross.is_empty():
				break
		await _frames(10)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
