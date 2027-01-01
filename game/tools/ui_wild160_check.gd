extends "res://tools/ui_land160_check.gd"
## 1.6 the land's second half on the real screen (land_shows_kind; systems/gone_wild.gd), in the player's summer noon:
## a square where woad has run wild flowers and the grass beside it doesn't; a field with a crop in has flowers along
## its edge; mushrooms glow on faintly magicked ground in spring; and a long press says there are fewer roots there.
##   as ui_land160_check.gd

const GoneWild := preload("res://sim/systems/gone_wild.gd")
const Strain := preload("res://sim/systems/strain.gd")
const Land := preload("res://sim/systems/land.gd")


func _ground_to(w, defs, r: Rect2i, to: String) -> void:
	var changes := []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			changes.append([Vector2i(x, y), to])
	load("res://sim/systems/wilding.gd")._change(w, defs, changes)
	for c in changes:
		m.map_view.repaint_tile(c[0])


## How many of `r`'s tiles are not as they were.
func _changed(a: Image, b: Image, r: Rect2i) -> int:
	var k := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if _unlike(_tile(a, Vector2i(x, y)), _tile(b, Vector2i(x, y))) > 0.02:
				k += 1
	return k


func _run() -> void:
	if is_instance_valid(m.title):
		m.title.queue_free()
	await _frames(30)
	var w = m.world
	var defs = m.defs
	var cal: Dictionary = defs.config.calendar
	var day: int = (w.time / Clock.DAY) * Clock.DAY
	while Clock.season(day, cal) != "summer":
		day += Clock.DAY
	w.time = day + 12 * Clock.HOUR
	if m.sheet != null and m.sheet.visible:
		m.sheet.close()
	var o := _clear_ground(w, defs)
	var c := Land.cell_of(w, defs, o + Vector2i(8, 8))
	var sq := Rect2i(Vector2i(c % Land.STRIDE, c / Land.STRIDE) * 16, Vector2i(16, 16))
	_ground_to(w, defs, sq, "meadow")
	w.pc_entity().pos = sq.position + Vector2i(8, 8)
	w.pc_entity().action = null
	var before := await _look("")
	w.entities[w.homestead].ai[GoneWild.KEY] = {"gather_woad": {str(c): [900, Clock.day(w.time)]}}
	m.map_view._paths_sig = ""
	var after := await _look("woad")
	var seen := sq.grow(-3)
	print("   tiles changed in the square: %d of %d" % [_changed(before, after, seen), seen.get_area()])
	check("woad flowers where it has run wild", _changed(before, after, seen) >= seen.get_area() / 6)
	m._open_inspect(sq.position + Vector2i(6, 6))
	await _frames(20)
	await _look("woad_words")
	check("a long press says so", _says("Woad has run wild here"))
	m.sheet.close()
	await _frames(20)
	# --- a field with a crop in ---
	w.entities[w.homestead].ai.erase(GoneWild.KEY)
	_ground_to(w, defs, sq, "grass")
	var at := sq.position + Vector2i(5, 9)
	var f: Dictionary = w.add_structure(defs, "field", at, 0.0, false)
	w.index_structures(defs)
	await _frames(20)
	m.map_view._paths_sig = ""
	var bare := await _look("")
	f["crop"] = {"id": "barley", "planted": w.time, "grown": 0.3}
	m.map_view._paths_sig = ""
	var grown := await _look("field_flowers")
	var fp: Array = defs.get_def("structures", "field").footprint
	var edge := Rect2i(at, Vector2i(int(fp[0]), int(fp[1])))
	check("flowers along the field", _changed(bare, grown, edge.grow(1)) - _changed(bare, grown, edge) >= 3)
	# --- mushrooms ---
	day = w.time
	while Clock.season(day, cal) != "spring":
		day += Clock.DAY
	w.time = day
	_ground_to(w, defs, Rect2i(sq.position, Vector2i(16, 8)), "forest_floor")
	var place: String = w.map.places[0].id
	w.pc_entity().pos = sq.position + Vector2i(8, 8)
	var dull := await _look("")
	var was: Rect2i = w.map.places[0].area
	w.map.places[0].area = sq
	Strain._add(w, place, float(Strain.cfg(defs).felt_from))
	m.map_view._paths_sig = ""
	var lit := await _look("mushrooms")
	w.map.places[0].area = was
	print("   tiles with mushrooms: %d" % _changed(dull, lit, Rect2i(sq.position, Vector2i(16, 8)).grow(-2)))
	check("mushrooms glow on ground with a little magic", _changed(dull, lit, Rect2i(sq.position, Vector2i(16, 8)).grow(-2)) >= 3)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
