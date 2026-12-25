extends SceneTree
## 0.95, the forest release on the real screen:
##  1. Build → Paths lists the forest path ("Forest path here", "Lay a forest path as I walk"), with
##     its own picture, no materials; a tap starts laying it; the forest path is drawn unlike forest
##     floor, and forest floor unlike grass;
##  2. standing by a cairn, Do lists "Open the cairn" with the cairn's picture; a tap opens it in a
##     quarter hour and toasts what it held; the cairn is drawn opened after; Do then says why not;
##  3. a cairn that still holds something glows on the map at night (its PointLight2D) and
##     shimmers by day (map_fx); an opened one doesn't.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_forest095_check.gd -- --world-dir /abs/dir --no-new-world

const Paths := preload("res://sim/systems/paths.gd")
const Maps := preload("res://sim/systems/maps.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const TileArt := preload("res://view/tile_art.gd")
const Pictures := preload("res://view/pictures.gd")

var m
var n := 0
var failed := 0
var started := false


func _initialize() -> void:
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


func _buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion())


func _button(words: String) -> Button:
	for b in _buttons():
		if String(b.text).begins_with(words):
			return b
	return null


func _has_picture(b: Button) -> bool:
	if b == null:
		return false
	if b.icon != null:
		return true
	for t in b.find_children("*", "TextureRect", true, false):
		if t.texture != null:
			return true
	return false


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet._rows.find_children("*", "Label", true, false):
		bits.append(c.text)
	for b in _buttons():
		bits.append("[%s]" % b.text)
	return " | ".join(bits)


func _toasts() -> String:
	return " | ".join(m.hud.history.map(func(h): return String(h.text)))


func _feed(pc) -> void:
	for id in m.defs.ids("needs"):
		pc.needs[id] = 100.0


func _run() -> void:
	await _frames(30)
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(120)
	if m.season_card.visible:
		m.season_card.hide()
	m.sheet.close()
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	pc.action = null
	_feed(pc)
	pc.ai.erase("petition")
	pc.ai.erase("offer")
	m._announce_events()
	await _forest_path(w, defs, pc)
	await _cairn(w, defs, pc)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## Open grass near where the player stands, nothing on it, no path.
func _open_grass(w, from: Vector2i) -> Vector2i:
	for r in 40:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = from + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.terrain_at(p) == "grass" and w.structure_at(p) == null and Paths.at(w, p) == "" and w.map.place_at(p).is_empty():
					return p
	return Vector2i(-1, -1)


func _forest_path(w, defs, pc) -> void:
	var at := _open_grass(w, pc.pos)
	check("open grass near the player", at.x >= 0)
	if at.x < 0:
		return
	pc.pos = at
	m._refresh_hud()
	m._open_build_list()
	await _frames(4)
	var fold = _button("Paths")
	if fold != null and _button("Forest path here") == null:
		fold.pressed.emit()
		await _frames(4)
	var here := _button("Forest path here")
	check("Build lists the forest path here", here != null, _sheet_text())
	check("...with a picture", _has_picture(here))
	check("...and as you walk", _button("Lay a forest path as I walk") != null, _sheet_text())
	check("its picture is its own", Pictures.of(defs, "path:forest_path") != null and Pictures.of(defs, "path:forest_path") != Pictures.of(defs, "path:earth_path"))
	if here != null:
		check("...enabled on open grass", not here.disabled, _sheet_text())
		here.pressed.emit()
		await _frames(4)
		check("a tap starts laying it", pc.action != null and String(pc.action.get("type", "")) == "lay_path" and String(pc.action.get("path", "")) == "forest_path", "%s" % [pc.action])
		Sim.run(w, defs, 20 * 60)
		check("...and it is laid", Paths.at(w, at) == "forest_path", Paths.at(w, at))
	m.sheet.close()
	# drawn: a forest path tile unlike the forest floor, and the forest floor unlike grass
	var path_img: Image = TileArt.path_tile(defs, "forest_path", Vector2i(3, 3), 2 | 8).get_image()
	var floor_img: Image = TileArt.terrain_picture(defs, "forest_floor").get_image()
	var grass_img: Image = TileArt.terrain_picture(defs, "grass").get_image()
	check("the forest path is drawn unlike the forest floor", _differ(path_img, floor_img) >= 20, "%d px" % _differ(path_img, floor_img))
	check("the forest floor is drawn unlike grass", _differ(floor_img, grass_img) >= 60, "%d px" % _differ(floor_img, grass_img))


func _differ(a: Image, b: Image) -> int:
	var k := 0
	for y in mini(a.get_height(), b.get_height()):
		for x in mini(a.get_width(), b.get_width()):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				k += 1
	return k


func _cairn(w, defs, pc) -> void:
	var all: Array = Maps.caches(w, defs)
	check("cairns stand over the caches", not all.is_empty() and Maps.cairn_at(w, Vector2i(int(all[0][0]), int(all[0][1]))) != null)
	if all.is_empty():
		return
	var at := Vector2i(int(all[0][0]), int(all[0][1]))
	var beside := Vector2i(-1, -1)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		if w.map.ground_walkable(at + d) and w.structure_at(at + d) == null:
			beside = at + d
			break
	pc.pos = beside
	pc.action = null
	_feed(pc)
	# the glow by day: the shimmer
	w.time = Clock.day(w.time) * Clock.DAY + 12 * Clock.HOUR
	m._refresh_hud()
	m.map_view.refresh()
	await _frames(150)   # (the view follows the player there)
	check("by day a cairn that holds something shimmers", int(m.map_view._fx.cairn_shimmers_drawn) >= 1, "%d" % int(m.map_view._fx.cairn_shimmers_drawn))
	# at night: its light
	w.time = Clock.day(w.time) * Clock.DAY + 23 * Clock.HOUR
	m._refresh_hud()
	m.map_view.refresh()
	await _frames(20)
	var cg = m.map_view._cairn_glow.get(int(Maps.cairn_at(w, at).id))
	check("at night it glows", cg != null and cg.enabled and cg.energy > 0.05, "%s" % [cg.energy if cg != null else "no light"])
	w.time = Clock.day(w.time) * Clock.DAY + Clock.DAY + 10 * Clock.HOUR
	_feed(pc)
	m._open_do()
	await _frames(4)
	var b := _button("Open the cairn")
	check("Do lists Open the cairn", b != null, _sheet_text())
	check("...with the cairn's picture", _has_picture(b) and m._process_icon("open_cairn") == Pictures.of(defs, "structure:cairn"))
	if b == null:
		return
	check("...enabled beside it", not b.disabled, _sheet_text())
	var coin0: int = load("res://sim/systems/inventory.gd").count(pc.inventory, "coin")
	b.pressed.emit()
	await _frames(4)
	Sim.run(w, defs, 30 * 60)
	m._announce_events()
	await _frames(4)
	check("it opens", int(all[0][2]) != 0 and load("res://sim/systems/inventory.gd").count(pc.inventory, "coin") > coin0, "%s" % [all[0]])
	check("...and says what it held", _toasts().contains("You opened the cairn"), _toasts())
	m.sheet.close()
	w.time = Clock.day(w.time) * Clock.DAY + 23 * Clock.HOUR
	m._refresh_hud()
	m.map_view.refresh()
	await create_timer(1.3).timeout
	await _frames(10)
	check("an opened cairn glows no more", not m.map_view._cairn_glow.has(int(Maps.cairn_at(w, at).id)), "%s" % [m.map_view._cairn_glow.keys()])
	check("...and is drawn opened", Maps.cairn_at(w, at).has("opened"))
	m._open_do()
	await _frames(4)
	var b2 := _button("Open the cairn")
	check("Do then says it's opened already", b2 == null or b2.disabled or _sheet_text().contains("Opened already"), _sheet_text())
	m.sheet.close()
