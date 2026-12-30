extends "res://tools/check_fruit150.gd"
## 1.5 (plant_style; the designer: "Planting style by village kind (rows, clusters, outside the border)"): where
## a village lays out new fields (systems/layout.gd `fields_about`, `field_cost`), by its strongest way of life.
## tests/test_planting150.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_planting150.gd [-- <name> ...]

const Layout := preload("res://sim/systems/layout.gd")
const STYLES := ["farmers_plough_in_rows", "fighters_miners_and_herders_go_outside", "the_rest_dig_plots_together", "both_searches_agree", "ways_that_change_change_only_new_fields"]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in STYLES:
		if only.size() > 0 and not name in only and only != PackedStringArray(["watch"]):
			continue
		var msg = call(name)
		msg = msg if msg is String else "did not finish"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A made world's village whose way is all `th`, its fields cleared; [world, place id].
func _village(sd: int, th: String) -> Array:
	var w := World.new()
	w.found(defs, sd, "2026-01-01T00:00:00Z", true, {"map": "made"})
	var id := ""
	for pl in w.map.places:
		if String(w.made_kinds.get(String(pl.id), "")) == "farmers" and Places.members(w, String(pl.id)).size() > 0 and id == "":
			id = String(pl.id)
	w.structures = w.structures.filter(func(s): return String(s.type) != "field")
	w.index_structures(defs)
	_lean(w, id, th)
	return [w, id]


func _lean(w: World, id: String, th: String) -> void:
	var b := {}
	for t in Bent.ids(defs):
		b[t] = 20
	b[th] = 1000
	w.entities[int(w.place_ids[id])].ai["bent"] = b
	Bent._rev += 1
	Bent._memo.clear()


## `n` fields laid out one after another as the village would: their corners.
func _dig(w: World, id: String, n: int) -> Array:
	var out := []
	for k in n:
		var at: Vector2i = Priorities.site_for(w, defs, Places.area(w, id), "field")
		if at.x < 0:
			break
		w.add_structure(defs, "field", at)
		out.append(at)
	return out


func _in_line(at: Array) -> int:
	return at.filter(func(p): return at.any(func(q): return q != p and (q.y == p.y and absi(q.x - p.x) == 3 or q.x == p.x and absi(q.y - p.y) == 3))).size()


func _picture(w: World, id: String, at: Array, what: String) -> void:
	var r: Rect2i = Places.area(w, id).grow(6)
	print("  %s:" % what)
	for y in range(r.position.y, r.end.y):
		var line := ""
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			var s = w.structure_at(p)
			line += "F" if at.any(func(q): return Rect2i(q, Vector2i(2, 2)).has_point(p)) else ("#" if s != null else ("+" if not w.map.walkable(p) else ("t" if w.map.has_tag(p, "forest") else ("-" if Places.base_area(w, id).has_point(p) else "."))))
		print("   " + line)


func farmers_plough_in_rows() -> String:
	var lined := 0
	var all := 0
	for sd in [3, 5, 8]:
		var v := _village(sd, "farming")
		var at := _dig(v[0], v[1], 8)
		if sd == 3:
			_picture(v[0], v[1], at, "farmers")
		lined += _in_line(at)
		all += at.size()
		var plots := _village(sd, "hearth")
		var other := _dig(plots[0], plots[1], 8)
		print("  world %d: in line %d of %d; plots %d of %d" % [sd, _in_line(at), at.size(), _in_line(other), other.size()])
	return "" if all >= 18 and lined >= all * 0.85 else "%d of %d fields in line with another" % [lined, all]


func fighters_miners_and_herders_go_outside() -> String:
	for th in ["warlike", "mining", "herding"]:
		var v := _village(5, th)
		var keep: Rect2i = Places.base_area(v[0], v[1])
		var at := _dig(v[0], v[1], 6)
		if th == "warlike":
			_picture(v[0], v[1], at, "fighters")
		var within := at.filter(func(p): return keep.intersects(Rect2i(p, Vector2i(2, 2)))).size()
		print("  %s: %d fields, %d on the village's first ground" % [th, at.size(), within])
		if at.size() < 4:
			return "%s: only %d fields found room" % [th, at.size()]
		if within > 0 and within == at.size():
			return "%s: none outside" % th
		if at.size() > 0 and keep.intersects(Rect2i(at[0], Vector2i(2, 2))):
			return "%s: the first field is on the village's own ground" % th
	return ""


func the_rest_dig_plots_together() -> String:
	var v := _village(5, "hearth")
	if String(Layout.fields_about(v[0], defs, Places.area(v[0], v[1])).lie) != "plots":
		return "a homely village: %s" % [Layout.fields_about(v[0], defs, Places.area(v[0], v[1]))]
	var at := _dig(v[0], v[1], 6)
	_picture(v[0], v[1], at, "plots")
	var near := at.filter(func(p): return at.any(func(q): return q != p and absi(q.x - p.x) <= 3 and absi(q.y - p.y) <= 3)).size()
	return "" if near >= at.size() - 1 else "%d of %d beside another" % [near, at.size()]


func both_searches_agree() -> String:
	for th in ["farming", "warlike", "hearth"]:
		var v := _village(8, th)
		for k in 4:
			var home := Places.area(v[0], v[1])
			var fast: Vector2i = Priorities.site_for(v[0], defs, home, "field")
			var slow: Vector2i = Priorities._site_for_slow(v[0], defs, home, "field")
			if fast != slow:
				return "%s, field %d: %s and %s" % [th, k + 1, fast, slow]
			if fast.x >= 0:
				v[0].add_structure(defs, "field", fast)
	return ""


func ways_that_change_change_only_new_fields() -> String:
	var v := _village(3, "hearth")
	var before := _dig(v[0], v[1], 3)
	_lean(v[0], v[1], "warlike")
	var after := _dig(v[0], v[1], 2)
	var stand: Array = v[0].structures.filter(func(s): return String(s.type) == "field").map(func(s): return Vector2i(int(s.pos[0]), int(s.pos[1])))
	if before.any(func(p): return not p in stand):
		return "a field was moved"
	var keep: Rect2i = Places.base_area(v[0], v[1])
	return "" if not keep.intersects(Rect2i(after[0], Vector2i(2, 2))) else "a village that takes up arms still digs inside, at %s" % [after[0]]
