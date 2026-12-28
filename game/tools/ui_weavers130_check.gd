extends SceneTree
## 1.3 the weavers and the tower's maps on the real screen (411 x 888; asks dyes, hangings,
## tower_maps, cartographer):
##  1. beside a home of theirs with a wall hanging in the pack, Do → Here offers "Hang it on the wall";
##     a tap hangs it and the home's comfort part shows it;
##  2. beside the village's watchtower with a map, Do → Here offers "Post your map"; a tap posts it;
##     "Read the maps here" puts the land on the player's map, and is greyed after: nothing new;
##  3. a blue tunic worn changes the player's figure (and its dress key), taken off it is as it was;
##  4. Help says how dyes, hangings, and the tower's maps work.
##   xvfb-run -a godot-4.8 --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_weavers130_check.gd -- --world-dir /abs/dir --no-new-world [--shots DIR]

const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Dyes := preload("res://sim/systems/dyes.gd")
const Cartography := preload("res://sim/systems/cartography.gd")
const Maps := preload("res://sim/systems/maps.gd")
const Building := preload("res://sim/systems/building.gd")
const Comfort := preload("res://sim/systems/comfort.gd")
const Pictures := preload("res://view/pictures.gd")
const Dress := preload("res://view/dress.gd")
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
	return " | ".join(bits)


func _button(words: String) -> Button:
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and (b.text.begins_with(words) or _texts(b).begins_with(words)):
			return b
	return null


func _any_button(words: String) -> Button:
	for b in m.sheet.find_children("*", "Button", true, false):
		if b.text.begins_with(words) or _all_texts(b).begins_with(words):
			return b
	return null


func _all_texts(node: Node) -> String:
	var bits := PackedStringArray()
	for c in node.find_children("*", "Label", true, false):
		bits.append(c.text)
	return " | ".join(bits)


func _tap(b: Button) -> void:
	for i in 600:
		if not b.is_blocking_signals():
			break
		await process_frame
	b.pressed.emit()
	await _frames(8)


func _site(w, defs, type: String, near: Vector2i) -> Vector2i:
	for r in range(2, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := near + Vector2i(dx, dy)
				if Building.placement_problem(w, defs, type, p) == "":
					return p
	return Vector2i(-1, -1)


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
	var home: Rect2i = Places.home_area(w, pc)
	# --- 1. a hanging ---
	var hut = null
	for s in Places.in_area(w, home):
		if Places.dwelling(defs, s):
			hut = s
			break
	check("1: a home of theirs", hut != null, str(home))
	if hut == null:
		_end()
		return
	pc.pos = Places.beside(w, defs, hut, pc.pos)
	Inventory.add(pc.inventory, Dyes.HANGING, 1)
	w.ledger_change(Dyes.HANGING, 1)
	m._open_do()
	await _frames(8)
	var t := _texts(m.sheet)
	var hang := _button("Hang it on the wall")
	check("1: Do offers to hang it", hang != null, t.left(600))
	await _shot("weavers130_hang")
	if hang != null:
		await _tap(hang)
	check("1: hung", Dyes.hung(hut) == 1 and Inventory.count(pc.inventory, Dyes.HANGING) == 0, "hung %d" % Dyes.hung(hut))
	m.sheet.close()
	await _frames(4)
	# --- 2. the tower ---
	var at := _site(w, defs, "watchtower", home.get_center())
	var tower: Dictionary = w.add_structure(defs, "watchtower", at)
	var sw := Maps.sq_w(w.map)
	var b := Maps.blank(sw * Maps.sq_h(w.map))
	for y in range(2, 5):
		for x in range(2, 5):
			Maps.set_bit(b, y * sw + x)
	var key := "%s:w:Test:%dx%d:%s" % [Maps.KIND, sw, Maps.sq_h(w.map), b.hex_encode()]
	Inventory.add(pc.inventory, Maps.ITEM, 1, 0.0, 0, Inventory.NO_EN, key)
	w.ledger_change(Maps.ITEM, 1)
	pc.pos = Places.beside(w, defs, tower, pc.pos)
	m._open_do()
	await _frames(8)
	t = _texts(m.sheet)
	var post := _button("Post your map")
	check("2: Do offers to post the map", post != null and t.contains("Watchtower"), t.left(600))
	await _shot("weavers130_tower")
	if post != null:
		await _tap(post)
	check("2: posted", Cartography.posted(tower) != "" and Inventory.count(pc.inventory, Maps.ITEM) == 0, Cartography.posted(tower).left(40))
	m.sheet.close()
	await _frames(4)
	m._open_do()
	await _frames(8)
	t = _texts(m.sheet)
	var read := _button("Read the maps here")
	check("2: Read is offered (the map posted was never read)", read != null and not read.disabled, t.left(600))
	if read != null:
		await _tap(read)
	check("2: read: the land is on the player's map", Maps.adds_nothing(w, defs, pc, Cartography.posted(tower)), "")
	m.sheet.close()
	await _frames(4)
	m._open_do()
	await _frames(8)
	read = _any_button("Read the maps here")   # (a row that can't be done waits at the end of its group: `_held_back`)
	check("2: Read again is greyed: nothing new", read != null and read.disabled and Cartography.read_refusal(w, defs, pc, tower).begins_with("You know everything"), _texts(m.sheet).left(600))
	m.sheet.close()
	await _frames(4)
	# 1.3 (tower_maps_warning; the designer: "Just a warning"): taking the tower down warns that its maps go
	m._open_dismantle(int(tower.id))
	await _frames(8)
	t = _texts(m.sheet)
	check("2: tower_maps_warning: taking it down warns the maps go with it", t.contains("The maps posted on it go with it"), t.left(600))
	await _shot("weavers130_tower_down")
	m.sheet.close()
	await _frames(4)
	var bare: Dictionary = w.add_structure(defs, "watchtower", _site(w, defs, "watchtower", home.get_center()))
	m._open_dismantle(int(bare.id))
	await _frames(8)
	check("2: a tower with no maps says nothing of them", not _texts(m.sheet).contains("maps posted"), "")
	m.sheet.close()
	await _frames(4)
	# --- 3. colours worn ---
	var before: Texture2D = Pictures.figure(w, defs, pc)
	var k0: String = String(Dress.of(w, defs, pc).key)
	Inventory.add(pc.inventory, "blue_wool_tunic", 1)
	w.ledger_change("blue_wool_tunic", 1)
	pc.ai["wear"] = {"body": ["blue_wool_tunic", 0]}
	var blue: Texture2D = Pictures.figure(w, defs, pc)
	var k1: String = String(Dress.of(w, defs, pc).key)
	check("3: the blue tunic shows", blue != before and Dyes.tunic_hex(defs, pc) != "", Dyes.tunic_hex(defs, pc))
	check("3: the dress key moves with it", k1 != k0, "%s / %s" % [k0, k1])
	await _frames(30)
	await _shot("weavers130_blue")
	Inventory.take(pc.inventory, "blue_wool_tunic", 1)
	w.ledger_change("blue_wool_tunic", -1)
	pc.ai.erase("wear")
	check("3: taken off, as before", Pictures.figure(w, defs, pc) == before, "")
	# --- 4. help ---
	var clothes: String = Help.text("clothes", defs)
	var exploring: String = Help.text("exploring", defs)
	check("4: help on dyes and hangings", clothes.contains("[b]Dyes[/b]") and clothes.contains("[b]Wall hangings[/b]"), clothes.right(400))
	check("4: help on the tower's maps", exploring.contains("[b]Maps on the watchtower[/b]") and exploring.contains("cartographer"), "")
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
