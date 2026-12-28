extends SceneTree
## 0.77 Viking, boats on the real screen (sim/systems/rafts.gd): Do → Board the longship; Take …
## aboard; Set a heading… (the compass); the status line while it sails, the crew drawn aboard with
## the helm; the toast when it stops at a fork, saying why; the Pack's hold aboard.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_sea077_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Rafts := preload("res://sim/systems/rafts.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Building := preload("res://sim/systems/building.gd")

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
	if n > 60000:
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


func _all_text(node: Node) -> String:
	var out := PackedStringArray()
	var stack: Array = [node]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return "\n".join(out)


func _feed(e) -> void:
	for id in m.defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _dry(w, p: Vector2i) -> bool:
	return w.map.in_bounds(p) and w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null \
			and not w.bridge_at(p) and Building.plan_at(w, m.defs, p) == null and w.map.place_at(p).is_empty()


func _block(w, near: Vector2i, size: Vector2i) -> Vector2i:
	for r in range(0, 160, 3):
		for dy in range(-r, r + 1, 3):
			for dx in range(-r, r + 1, 3):
				if maxi(absi(dx), absi(dy)) != r and r > 0:
					continue
				var o := near + Vector2i(dx, dy)
				var ok := true
				for y in range(o.y - 2, o.y + size.y + 2):
					for x in range(o.x - 2, o.x + size.x + 2):
						if not _dry(w, Vector2i(x, y)):
							ok = false
							break
					if not ok:
						break
				if ok:
					return o
	return Vector2i(-1, -1)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	# a channel east, a bend north, east again to a fork (as tools/check_sea077.gd's waterway)
	var o := _block(w, pc.pos + Vector2i(8, 0), Vector2i(20, 14))
	check("dry_ground_for_a_channel", o.x >= 0)
	if o.x < 0:
		_end()
		return
	o += Vector2i(2, 10)
	var t := []
	for i in 9:
		t.append(o + Vector2i(i, 0))
	for i in 3:
		t.append(o + Vector2i(8, -1 - i))
	for i in 7:
		t.append(o + Vector2i(8 + i, -3))
	for i in 3:
		t.append(o + Vector2i(14, -4 - i))
		t.append(o + Vector2i(14, -2 + i))
	for p: Vector2i in t:
		w.map.set_terrain(p, "stream")
	m.map_view.repaint_tile(o)
	for p: Vector2i in t:
		m.map_view.repaint_tile(p)
	var bank := o + Vector2i(-1, 0)
	w.add_structure(defs, "longship", bank)
	pc.pos = bank + Vector2i(-1, 0)
	pc.action = null
	var mate = null
	var home := Places.home_id(w, pc)
	for e in w.living_people():
		if e.id != pc.id and e.kind == "person" and Places.home_id(w, e) == home and home != "":
			mate = e
			break
	if mate != null:
		mate.pos = bank + Vector2i(0, 1) if w.map.walkable(bank + Vector2i(0, 1)) else bank + Vector2i(-1, 1)
		mate.action = null
		mate.tier = 1
		Social.shift(w, mate.id, pc.id, 40.0 - Social.opinion(w, mate.id, pc.id))
	_feed(pc)
	m.map_view.refresh()
	m._refresh_hud()
	await _frames(20)
	# Do → Board the longship
	m._open_do()
	await _frames(10)
	var txt := _all_text(m.sheet)
	check("do_offers_to_board_the_longship", txt.contains("Board the longship"), txt.left(400))
	await _shot("sea_board")
	var why: String = m._apply({"type": "board"})
	check("aboard", why == "" and Rafts.at_helm(pc), why)
	if mate != null:
		mate.pos = bank + Vector2i(0, 1) if w.map.walkable(bank + Vector2i(0, 1)) else bank + Vector2i(-1, 1)
		mate.action = null
	m._open_do()
	await _frames(10)
	txt = _all_text(m.sheet)
	check("travel_rows_aboard", txt.contains("Set a heading") and txt.contains("Step off the longship"), txt.left(400))
	if mate != null:
		check("take_a_housemate_aboard_offered", txt.contains("Take %s aboard" % mate.name), txt.left(400))
	await _shot("sea_aboard_rows")
	if mate != null:
		why = m._apply({"type": "take_aboard", "of": mate.id})
		check("the_housemate_aboard", why == "" and Rafts.aboard(mate), why)
	m.sheet.close()
	await _frames(5)
	# the hold
	Inventory.add(pc.inventory, "dried_berries", 5)
	w.ledger_change("dried_berries", 5)
	m._apply({"type": "store", "item": "dried_berries", "qty": 3})
	m._open_pack()
	await _frames(10)
	txt = _all_text(m.sheet)
	check("the_pack_offers_the_hold", txt.contains("Storage"), txt.left(300))   # 1.3 (store_tab_storage): the tab says Storage, whatever holds it
	m._pack_tab = "store"
	m._open_pack()
	await _frames(10)
	txt = _all_text(m.sheet)
	check("the_pack_shows_the_hold", txt.contains("The longship's hold") and txt.contains("Dried berries ×3"), txt.left(300))
	await _shot("sea_hold")
	m.sheet.close()
	await _frames(5)
	# the compass
	m._open_heading()
	await _frames(10)
	txt = _all_text(m.sheet)
	check("the_compass", txt.contains("North") and txt.contains("Hold") and txt.contains("East") and not txt.contains("North-east"), txt.left(300))   # 0.84 (boats): square headings only
	await _shot("sea_heading")
	why = m._apply({"type": "set_heading", "dx": 1, "dy": 0})
	check("set_east", why == "", why)
	m.sheet.close()
	m._begin()
	var sailing_said := ""
	var button_said := ""
	var stopped := false
	var shot_sailing := false
	for i in 4000:
		await process_frame
		_feed(pc)
		if mate != null:
			_feed(mate)
		if pc.action != null and pc.action.has("sail"):
			sailing_said = m.hud._status.text
			button_said = m.hud.hold_button.text
			if not shot_sailing and pc.pos.x >= o.x + 4:
				shot_sailing = true
				await _shot("sea_sailing")
		elif i > 10:
			stopped = true
			break
	await _frames(10)
	check("the_status_says_sailing", sailing_said.contains("Sailing east"), sailing_said)
	check("the_button_says_pause_and_the_line_sailing", button_said == "Tap to pause" and sailing_said.to_lower().contains("sail"), "%s / %s" % [button_said, sailing_said])   # 0.99 (wait_button_words): running, the button says Pause
	check("it_stopped_at_the_fork", stopped and pc.pos == o + Vector2i(14, -3), "%s" % pc.pos)
	var toast: String = m.hud._toast.text
	check("the_toast_says_why", toast.contains("forks"), toast)
	if mate != null:
		check("the_crew_came_too", mate.pos == pc.pos and Rafts.aboard(mate), "%s" % mate.pos)
	var raft_node = m.map_view.hull_sprite(pc.id)   # 0.82: a longship is drawn three tiles long in the hulls' layer, its centre under the helm
	check("the_longship_drawn_under_the_helm", raft_node != null and raft_node.visible and raft_node.position.distance_to(m.map_view._pc.position) < 0.6, "")
	await _shot("sea_stopped")
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
