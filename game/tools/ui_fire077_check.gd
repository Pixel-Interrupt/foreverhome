extends SceneTree
## 0.77 Viking, on the real screen: walls, lanterns, burning and razing.
##  - a stone wall, a standing lantern and a glow-lantern drawn by the player's home, lit at night;
##  - a building alight: flames and smoke over it (map_fx), its sheet says how far gone and offers
##    Fight the fire;
##  - a building that would burn, with a torch carried: Set it alight, then a second sheet (Leave it
##    first, who is watching, the red Set it alight);
##  - a burned building's ruin offers Raise it again;
##  - in someone else's village with a torch, Do offers no one-tap raze (1.3: a raiding band's order);
##  - the toasts for a fire are the danger colour.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 --script res://tools/ui_fire077_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n".

const Inventory := preload("res://sim/systems/inventory.gd")
const Building := preload("res://sim/systems/building.gd")
const Places := preload("res://sim/systems/places.gd")
const Burning := preload("res://sim/systems/burning.gd")
const Wear := preload("res://sim/systems/wear.gd")
const Clock := preload("res://sim/core/clock.gd")
const Palette := preload("res://view/palette.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")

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


func _nodes() -> Array:
	var out := []
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if not nd.is_queued_for_deletion():
			out.append(nd)
		for c in nd.get_children():
			stack.append(c)
	return out


## A visible button on the sheet whose words begin so (or a label in it), else null.
func _button(words: String):
	for nd in _nodes():
		if nd is Button and nd.is_visible_in_tree() and String(nd.text).begins_with(words):
			return nd
	for nd in _nodes():
		if nd is Label and nd.is_visible_in_tree() and String(nd.text).begins_with(words):
			var p = nd.get_parent()
			while p != null and not (p is Button):
				p = p.get_parent()
			if p != null:
				return p
	return null


func _says(words: String) -> bool:
	for nd in _nodes():
		if (nd is Label or nd is RichTextLabel or nd is Button) and nd.is_visible_in_tree() and String(nd.text).find(words) >= 0:
			return true
	return false


## Open ground for `type` near `near`, or (-1, -1).
func _site(w, type: String, near: Vector2i, within := 10) -> Vector2i:
	var fp: Array = m.defs.get_def("structures", type).footprint
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(near.y - within, near.y + within):
		for x in range(near.x - within, near.x + within):
			var at := Vector2i(x, y)
			if Building.placement_problem(w, m.defs, type, at) != "":
				continue
			var clear := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := at + Vector2i(dx, dy)
					if w.structure_at(p) != null or not w.map.walkable(p):
						clear = false
			var d: int = (at - near).length_squared()
			if clear and d < best_d:
				best = at
				best_d = d
	return best


func _put(w, type: String, near: Vector2i, fuel := 0.0) -> Dictionary:
	var at := _site(w, type, near)
	if at.x < 0:
		return {}
	var s: Dictionary = w.add_structure(m.defs, type, at, fuel)
	return s


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	var w = m.world
	var defs = m.defs
	var mv = m.map_view
	var pc = w.pc_entity()
	pc.action = null
	# --- walls and lanterns by home, at night
	var near: Vector2i = pc.pos
	var wall := _put(w, "stone_wall", near + Vector2i(-2, 4))
	var wall_ns := _put(w, "stone_wall_ns", near + Vector2i(4, 2))
	var lantern := _put(w, "standing_lantern", near + Vector2i(-3, -1), 2.0)
	var glow := _put(w, "glow_lantern", near + Vector2i(3, -1), 6.0)
	check("there_is_ground_for_them", not wall.is_empty() and not wall_ns.is_empty() and not lantern.is_empty() and not glow.is_empty())
	w.index_structures(defs)
	m._refresh_hud()
	mv.refresh()
	await _frames(20)
	await _shot("walls_lanterns_day")
	var day_start: int = w.time - w.time % Clock.DAY
	w.time = day_start + Clock.DAY + 1 * Clock.HOUR   # the small hours
	m._refresh_hud()
	mv.refresh()
	await _frames(30)
	await _shot("walls_lanterns_night")
	w.time = day_start + Clock.DAY + 11 * Clock.HOUR
	m._refresh_hud()
	await _frames(10)
	# --- a building that would burn: Set it alight, the second sheet
	var shed := _put(w, "storehouse", near + Vector2i(0, -7))
	check("a_storehouse_to_burn", not shed.is_empty())
	if shed.is_empty():
		_end()
		return
	w.index_structures(defs)
	pc.pos = Places.beside(w, defs, shed, Vector2i(int(shed.pos[0]) - 2, int(shed.pos[1]) + 1))
	Inventory.add(pc.inventory, "torch", 2)
	w.ledger_change("torch", 2)
	m._open_building(shed)
	await _frames(5)
	var light = _button("Set it alight")
	check("its_sheet_offers_set_it_alight", light != null)
	await _shot("sheet_set_alight")
	if light != null:
		light.pressed.emit()
		await _frames(5)
		check("a_second_sheet_leave_it_first", _button("Leave it") != null and _button("Set it alight") != null)
		await _shot("sheet_set_alight_sure")
	var why: String = Burning.set_alight(w, defs, pc, int(shed.id))
	check("set_alight", why == "", why)
	# caught and burning hard, for the picture
	shed.fire.h = 0.85
	shed.fire.c = 1
	shed.fire.b = 0.3
	w.record("fire_caught", [], {"structure": int(shed.id), "type": String(shed.type), "pos": [int(shed.pos[0]), int(shed.pos[1])], "place": Wear.place_of(w, shed)})
	m.sheet.close()
	m._refresh_hud()
	await _frames(10)
	var toast_red := false
	for t in m.hud.find_children("*", "Label", true, false):
		if String(t.text).find("has caught") >= 0 and t.get_theme_color("font_color") == Palette.DANGER:
			toast_red = true
	if not toast_red:
		for t in m.hud.find_children("*", "RichTextLabel", true, false):
			if String(t.text).find("has caught") >= 0:
				toast_red = true
	check("the_fire_toast_is_said", toast_red)
	await _frames(20)
	await _shot("burning_day")
	w.time = day_start + 2 * Clock.DAY + 1 * Clock.HOUR
	m._refresh_hud()
	mv.refresh()
	await _frames(20)
	await _shot("burning_night")
	w.time = day_start + Clock.DAY + 11 * Clock.HOUR
	m._open_building(shed)
	await _frames(5)
	check("alight_its_sheet_says_how_far_gone", _says("Burning fiercely"))
	check("alight_fight_the_fire", _button("Fight the fire") != null)
	await _shot("sheet_on_fire")
	m.sheet.close()
	# --- burned down: Raise it again
	shed.fire.b = 0.999
	w.weather["sky"] = "fair"
	for i in 3:
		Burning.tick(w, defs, 60)
	check("burned_down", int(shed.get("burned", 0)) == 1, "%s" % [shed])
	m._refresh_hud()
	mv.refresh()
	await _frames(10)
	await _shot("burned_ruin")
	m._open_building(shed)
	await _frames(5)
	check("the_ruin_offers_raise_it_again", _button("Raise the storehouse again") != null)
	await _shot("sheet_ruin")
	m.sheet.close()
	# --- Raze, in a village someone else lives in
	var other := ""
	for p in w.map.places:
		if String(p.id) != Places.home_id(w, pc) and Newcomer.lives_there(w, String(p.id)) and not Burning.to_burn(w, defs, String(p.id)).is_empty():
			other = String(p.id)
			break
	check("another_village_to_raze", other != "", "%s" % [w.map.places.map(func(p): return p.id)])
	if other == "":
		_end()
		return
	var bk: Rect2i = Places.area(w, other)
	var at: Vector2i = bk.get_center()
	while not w.map.walkable(at) or w.structure_at(at) != null:
		at += Vector2i(1, 0)
	pc.pos = at
	pc.action = null
	m._refresh_hud()
	await _frames(20)
	m._open_do()
	await _frames(5)
	# 1.3 (band_raze): razing is a raiding band's order now (check_notes130 a_raiding_band_razes_on_order);
	# alone with a torch, Do offers no one-tap raze: buildings are set alight one at a time
	check("do_offers_no_raze_outside_a_raid", _button("Raze the village") == null, "at %s, near %s, lives %s, torch %s" % [pc.pos, Burning.place_near(w, pc.pos),
			Newcomer.lives_there(w, other), Burning.has_torch(w, defs, pc)])
	await _shot("do_raze")
	m.sheet.close()
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
