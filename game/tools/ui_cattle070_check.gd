extends SceneTree
## 0.70: cows and pigs on the real screen. Beside a pen of the player's own with two cows and a
## pig, the Do sheet offers Milk the cows and nothing to muck out, feed or care for (0.79); the pen's
## sheet has no heap; the cow and the pig are drawn from their own pictures; the
## almanac's cow page and Help's Livestock page speak of them. With --shots it saves the map and
## the Do sheet.
##   xvfb-run -a godot --path game --rendering-driver opengl3 --resolution 411x888 --fixed-fps 60 \
##       --script res://tools/ui_cattle070_check.gd -- --world-dir /abs/dir --no-new-world --no-title --shots /abs/build/logs/cattle070
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_cattle070.py runs it.

const Livestock := preload("res://sim/systems/livestock.gd")
const Places := preload("res://sim/systems/places.gd")
const Clock := preload("res://sim/core/clock.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const TileArt := preload("res://view/tile_art.gd")
const Help := preload("res://view/help.gd")

var m
var n := 0
var failed := 0
var herd := []
var pen = null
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


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _process(_delta: float) -> bool:
	n += 1
	if n > 4000:
		check("the check finished in time", false, "frame %d" % n)
		_finish()
		return false
	if m.get_script() == null or m.world == null or m.hud == null or m._booting:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	match n:
		8:
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time + 30 * 86400   # (no offers over the sheets)
			var cal: Dictionary = defs.config.calendar
			var yd := Clock.year_days(cal)
			w.time = ((Clock.day(w.time) / yd) * yd + int(cal.seasons.find("summer")) * int(cal.season_days) + 1) * Clock.DAY + 10 * Clock.HOUR
			var at := Vector2i(pc.pos.x + 1, pc.pos.y - 4)
			for y in range(at.y - 1, at.y + 4):
				for x in range(at.x - 1, at.x + 4):
					if w.structure_at(Vector2i(x, y)) != null:
						at = Vector2i(pc.pos.x - 5, pc.pos.y + 2)
			pen = w.add_structure(defs, "pen", at)
			var area := Rect2i(at, Vector2i(3, 3))
			for k in ["cow", "cow", "pig"]:
				herd.append(Livestock.keep(w, defs, k, "homestead", Livestock.pen_tile(w, defs, pen, area.get_center()), 1))
			pc.pos = Places.beside(w, defs, pen, pc.pos)
			Tiers.update(w, defs)
			m._open_do()
		16:
			if m.season_card.visible:
				m.season_card.hide()
			var t := _sheet_text()
			check("beside the pen the Do sheet offers Milk the cows", t.contains("Milk the cows"), t.substr(0, 500))
			check("and no mucking out, feeding or care (0.79)", not t.contains("Muck out") and not t.contains("Feed a ") and not t.contains("Care for"), t.substr(0, 500))
			_shot("do_sheet")
			m.sheet.close()
		22:
			if m.season_card.visible:
				m.season_card.hide()
		26:
			_shot("pen_map")
			var mv = m.map_view
			for k in ["cow", "pig"]:
				var a = herd[0] if k == "cow" else herd[2]
				var spr = mv._people.get(a.id) if mv != null else null
				check("a %s has a sprite on the map" % k, spr != null and spr.texture != null)
				if spr != null and spr.texture != null:
					var img: Image = spr.texture.get_image()
					var d: Dictionary = defs.get_def("animals", k)
					var own: Image = TileArt.animal(d.merged({"id": k}), Color(String(d.colour))).get_image()
					check("the %s is drawn from its own picture" % k, TileArt.ANIMALS.has(k) and img.get_size() == own.get_size() and img.get_data() == own.get_data())
			var pw: String = load("res://sim/systems/pens.gd").words(w, defs, pen)
			check("the pen's words have no manure in them", not pw.contains("anure"), pw)
			var page: String = m._almanac_words("animal:cow")
			check("the almanac's cow page: milk and the cull, no manure", page.contains("milk") and not page.contains("manure") and page.contains("breed from"), page)
			var pig: String = m._almanac_words("animal:pig")
			check("the almanac's pig page: woods, scraps, litters", pig.contains("woods") and pig.contains("goes off") and pig.contains("litters"), pig)
			var help: String = Help.text("livestock", defs)
			check("Help's Livestock page speaks of cows and pigs, and no manure", help.contains("Cows") and help.contains("Pigs") and not help.contains("anure"), help.substr(0, 200))
			_finish()
	return false


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _sheet_text() -> String:
	var out := PackedStringArray()
	var stack: Array = [m.sheet]
	while not stack.is_empty():
		var nd = stack.pop_back()
		if nd is CanvasItem and not nd.visible:
			continue
		if nd.is_queued_for_deletion():
			continue
		if nd is Label or nd is Button or nd is RichTextLabel:
			out.append(nd.text)
		for c in nd.get_children():
			stack.append(c)
	return " ".join(out)
