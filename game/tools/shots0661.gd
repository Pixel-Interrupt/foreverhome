extends SceneTree
## 0.66.1: the Build tab's material chips, a plan's row with its × level, and Do opening on Craft
## where Here has nothing, for the player's look.
##   xvfb-run -a -s "-screen 0 411x888x24" godot --path game --rendering-driver opengl3 --resolution 411x888
##       --script res://tools/shots0661.gd -- --world-dir /abs/dir --shots /abs/out
const Args := preload("res://tools/args.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

var m
var n := 0
var started := false
var shots := ""


func _initialize() -> void:
	shots = String(Args.parse().get("shots", ""))
	DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _process(_d: float) -> bool:
	n += 1
	if n > 20000:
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
	await _frames(8)
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	await _frames(20)
	var w = m.world
	var pc = w.pc_entity()
	m._stop_time()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	# Build, Not enough materials open
	m._open_build_list()
	await _frames(2)
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text).begins_with("+ ") and String(b.text).contains("Not enough materials"):
			b.pressed.emit()
			await _frames(4)
			m.sheet._scroll.scroll_vertical = int(b.position.y + b.get_parent().position.y) - 8
	await _shot("build_short")
	m.sheet.close()
	# beside the forge at home: the Pack, the forge's store, Storage
	var forge = null
	for st in w.structures:
		if String(st.type) == "forge" and Places.home_area(w, pc).grow(4).has_point(Vector2i(int(st.pos[0]), int(st.pos[1]))):
			forge = st
	var start: Vector2i = pc.pos
	if forge != null:
		pc.pos = Places.beside(w, m.defs, forge, pc.pos)
		for tab in ["pack", "store", "kept"]:
			m._pack_tab = tab
			m._open_pack()
			await _shot("pack_" + tab)
			m.sheet.close()
	pc.pos = start
	# a palisade laid out beside the player, short of its materials
	var at := Vector2i(-1, -1)
	for r in range(2, 30):
		for dx in range(-r, r + 1):
			var p: Vector2i = pc.pos + Vector2i(dx, r)
			if at.x < 0 and m._apply({"type": "place_plan", "structure": "palisade", "x": p.x, "y": p.y}) == "":
				at = p
		if at.x >= 0:
			break
	print("palisade plan at ", at)
	if at.x >= 0:
		pc.pos = at + Vector2i(0, -1)
		m._do_last = ""
		m.hud.do_pressed.emit()
		await _shot("here_plan_row")
		m.sheet.close()
	quit(0)
