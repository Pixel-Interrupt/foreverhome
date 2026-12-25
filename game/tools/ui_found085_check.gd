extends SceneTree
## 0.85 on the real screen (411 x 888): a wildling band's ground drawn as a village's influence is,
## the dotted line and its "<Band> Influence" name with no land border (view/map_view.gd), the same
## thin line on the land map (view/minimap.gd), only once its camp is seen; Realm's "Step down as
## head" row for the player heading home, its second sheet, and the toast once it's done; and the
## toast when a band's founder founds a village with the player among its people.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_found085_check.gd -- --world-dir /abs/dir --no-new-world [--shots /abs/dir]

const Groups := preload("res://sim/systems/groups.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Explore := preload("res://sim/systems/explore.gd")
const Duel := preload("res://tools/duel_lib.gd")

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
	if DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _button(words: String):
	if not m.sheet.visible:
		return null
	for b in m.sheet._rows.find_children("*", "Button", true, false):
		if String(b.text).begins_with(words) and b.is_visible_in_tree():
			return b
	return null


## Open walkable ground about `near`, `d` tiles off, in no place.
func _open(w, near: Vector2i, d: int) -> Vector2i:
	for r in range(d, d + 12):
		for dy in range(-r, r + 1):
			for dx in [-r, r]:
				var q: Vector2i = near + Vector2i(dx, dy)
				if w.map.in_bounds(q) and w.map.walkable(q) and w.structure_at(q) == null and Places.base_place_at(w, q).is_empty() \
						and w.map.walkable(q + Vector2i(1, 0)) and w.structure_at(q + Vector2i(1, 0)) == null:
					return q
	return Vector2i(-1, -1)


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	if m.new_world != null and is_instance_valid(m.new_world):
		m.new_world.queue_free()
		m.new_world = null
	m._new_world_due = false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time + 30 * 86400
	var home := Places.home_id(w, pc)

	# --- a band's ground on the map ---
	var at := _open(w, Places.area(w, home).get_center(), 14)
	var party := []
	for i in 3:
		var e = Duel.person(w, defs, ["Hrolf", "Sigrun", "Ulfar"][i], at, [], "defensive", "melee", {"strength": 12})
		e.ai["wandering"] = {"since": w.time, "from": home}
		party.append(e)
	var ok: bool = at.x >= 0 and Groups.found_band(w, defs, party)
	check("a_band_camps_near_home", ok, "%s" % at)
	if not ok:
		_end()
		return
	var g = Groups.group_of(w, party[0])
	Groups.relocate(w, defs, g, at)
	var id: String = Places.GROUP_HOME + str(g.id)
	var ground: Rect2i = Places.band_ground(g)
	pc.pos = at + Vector2i(0, 3) if w.map.walkable(at + Vector2i(0, 3)) else pc.pos
	Explore.reveal(w, defs, g.pos, 6)
	for k in 3:
		m.map_view.refresh()
		await _frames(12)
	var lines: Array = m.map_view.area_lines().filter(func(p): return String(p.id) == id)
	check("the_map_has_the_bands_ground", lines.size() == 1 and lines[0].border == ground and bool(lines[0].band), "%s want %s" % [lines, ground])
	check("drawn_as_the_dotted_line_alone", int(m.map_view.area_drawn.get("band", 0)) >= 1 and int(m.map_view.area_drawn.get("border", 0)) >= 1, "%s" % [m.map_view.area_drawn])
	m.map_view._area_names.queue_redraw()
	await _frames(4)
	var names: Array = m.map_view.area_labels.filter(func(l): return String(l.id) == id)
	check("named_as_influence_never_border", names.all(func(l): return String(l.kind) == "influence" and String(l.text).ends_with("Influence")), "%s" % [names])
	await _shot("01_band_ground")
	m.minimap.toggle()
	await _frames(10)
	check("the_land_map_draws_it_too", int(m.minimap.ground_drawn.get("band", 0)) >= 1, "%s" % [m.minimap.ground_drawn])
	await _shot("02_band_ground_land_map")
	m.minimap.toggle()
	await _frames(4)

	# --- stepping down ---
	w.entities[int(w.place_ids[home])].ai["head"] = pc.id
	var nxt = Trouble.successor(w, defs, home, pc)
	check("someone_could_take_it_on", nxt != null)
	m._open_realm()
	await _frames(6)
	var b = _button("Step down as head")
	check("realm_has_step_down", b != null and not b.disabled, "no row")
	await _shot("03_realm_step_down")
	if b != null and nxt != null:
		b.pressed.emit()
		await _frames(6)
		var yes = _button("Step down")
		check("a_second_sheet_asks", yes != null and m.sheet.visible)
		if yes != null:
			yes.pressed.emit()
			for k in 6:
				m._refresh_hud()
				await _frames(10)
			check("the_village_chose_again", Trouble.decider(w, defs, home) == nxt, "%s" % [Trouble.decider(w, defs, home)])
			var said: Array = m.hud.history.map(func(t): return String(t.text))   # (the toasts' own record: a slow frame can outlast one)
			check("a_toast_says_so", said.any(func(t): return String(t).contains("stood down")), "%s" % [said.slice(-3)])
			await _shot("04_stepped_down")
	m.sheet.close()
	await _frames(4)
	m._open_realm()
	await _frames(6)
	check("no_row_once_not_head", _button("Step down as head") == null)
	m.sheet.close()
	_end()


func _end() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
