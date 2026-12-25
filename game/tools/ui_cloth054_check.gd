extends SceneTree
## 0.54: textiles on the real screen, headless: beside the player's own sheep in summer the Do
## sheet offers Shear the sheep; with wool and a drop spindle the Craft tab offers Spin wool; the
## sheep are drawn from their own picture (not the generated stand-in); the loom has its own.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_cloth054_check.gd -- --world-dir /abs/dir
## Prints PASS/FAIL per step, then "ALL PASS" or "FAILED n". tests/test_cloth054.py runs it.

const Livestock := preload("res://sim/systems/livestock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Clock := preload("res://sim/core/clock.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const TileArt := preload("res://view/tile_art.gd")

var m
var n := 0
var failed := 0
var flock := []


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	if not ok:
		failed += 1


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
			load("res://sim/systems/knowledge.gd").know_all(defs, pc)   # 0.68: the player knows the textile crafts (systems/knowledge.gd): this checks the rows
			for id in w.entity_ids():
				if id != w.pc:
					w.entities[id].ai["offered_at"] = w.time + 30 * 86400   # (no offers over the sheets)
			var cal: Dictionary = defs.config.calendar
			var yd := Clock.year_days(cal)
			w.time = ((Clock.day(w.time) / yd) * yd + int(cal.seasons.find("summer")) * int(cal.season_days) + 1) * Clock.DAY + 10 * Clock.HOUR
			for i in 3:
				flock.append(Livestock.keep(w, defs, "sheep", "homestead", Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos), 1))
			Tiers.update(w, defs)
			m._open_do()
		14:
			var t := _sheet_text()
			check("the Do sheet offers Shear the sheep beside your own sheep in summer", t.contains("Shear the sheep"), t.substr(0, 400))
			m.sheet.close()
			Inventory.add(pc.inventory, "wool", 2)
			w.ledger_change("wool", 2)
			Inventory.add(pc.inventory, "drop_spindle", 1)
			w.ledger_change("drop_spindle", 1)
			m._open_craft()
		20:
			var t := _sheet_text()
			check("the Craft tab offers Spin wool with wool and a spindle", t.contains("Spin wool"), t.substr(0, 400))
			m.sheet.close()
		24:
			var mv = m.map_view
			var spr = mv._people.get(flock[0].id) if mv != null else null
			check("a sheep has a sprite on the map", spr != null and spr.texture != null)
			if spr != null and spr.texture != null:
				var img: Image = spr.texture.get_image()
				var own: Image = TileArt.animal(defs.get_def("animals", "sheep").merged({"id": "sheep"}), Color("ece6d6")).get_image()
				check("the sheep is drawn from its own picture", img.get_size() == own.get_size() and img.get_data() == own.get_data() and TileArt.ANIMALS.has("sheep"))
				var k: int = maxi(1, img.get_width() / 16)   # (drawn at the screen's scale)
				var light := 0
				for x in 16:
					var c := img.get_pixel(x * k + k / 2, 8 * k + k / 2)
					if c.a > 0.0 and c.get_luminance() > 0.7:
						light += 1
				check("a fleece-white body", light >= 6, "%d light pixels across its middle" % light)
			check("the loom is drawn its own way (a table entry, its footprint)", TileArt.STRUCTURES.has("loom") and Array(TileArt.STRUCTURES.loom.size) == Array(defs.get_def("structures", "loom").footprint))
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
