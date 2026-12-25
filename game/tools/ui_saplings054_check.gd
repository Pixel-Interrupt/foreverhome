extends SceneTree
## 0.54 saplings and berry bushes on the real screen: Do offers Take a sapling in standing woods
## and Take berry cuttings at a thicket; the Build tab lists the young tree and the young berry
## bush with where and when they take; the plantings are drawn (their own sprites, not the
## generated fallback) and their sheet says how long they have; a sapling wilts in words.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_saplings054_check.gd -- --world-dir /abs/dir
## With a display (xvfb-run -a -s "-screen 0 540x1200x24" godot --path game --resolution 540x1200
## --script res://tools/ui_saplings054_check.gd -- --world-dir /abs/dir --shots /abs/out) it also
## saves screenshots: the plantings on the map, the Do sheet in the woods, the Build tab, a sheet.
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n". tests/test_saplings054.py runs it.

const TileArt := preload("res://view/tile_art.gd")
const EventText := preload("res://view/event_text.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Building := preload("res://sim/systems/building.gd")

var m
var n := 0
var failed := 0
var shots := ""
var stage := 0
var wait := 0
var origin := Vector2i.ZERO
var tree_s := {}
var held = null   # 0.82: the row held for its card


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[args.find("--shots") + 1] if args.find("--shots") >= 0 else ""
	if shots != "":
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
	var img: Image = root.get_texture().get_image()
	img.save_png(shots.path_join(name + ".png"))
	print("shot " + shots.path_join(name + ".png"))


func _sheet_buttons() -> Array:
	return m.sheet._rows.find_children("*", "Button", true, false)


func _button(text_start: String):
	for b in _sheet_buttons():
		if b.text.begins_with(text_start):
			return b
	return null


func _sheet_text() -> String:
	var bits := PackedStringArray()
	for c in m.sheet._rows.find_children("*", "Label", true, false):
		bits.append(c.text)
	for b in _sheet_buttons():
		bits.append(b.text)
	return "\n".join(bits)


## The nearest tile with `terrain` all round it, nothing built there.
func _among(w, terrain: String, near: Vector2i) -> Vector2i:
	for r in 90:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := near + Vector2i(dx, dy)
				var all := true
				for off in Work.AROUND:
					var q: Vector2i = p + off
					if not w.map.in_bounds(q) or w.map.terrain_at(q) != terrain or w.structure_at(q) != null:
						all = false
						break
				if all:
					return p
	return Vector2i(-1, -1)


## The Build tab's rows with their words shown under each (the Do tabs keep them in a hold card).
func _build_list_plain() -> void:
	m._stop_time()
	m.sheet.open("Plan a building")
	m.sheet.terse = false
	m._build_rows(false)
	m.sheet.fit()


func _process(_d: float) -> bool:
	n += 1
	if n > 6000:
		check("the screen came up and the checks ran in time", false, "stage %d" % stage)
		_finish()
		return false
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 4:
		return false
	if wait > 0:
		wait -= 1
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	match stage:
		0:
			m._stop_time()
			w.time = (int(defs.config.calendar.season_days) * 4 + 3) * Clock.DAY + 11 * Clock.HOUR   # year 2, spring day 4
			w.weather = {"day": Clock.day(w.time), "offset": 0.0}
			m._season_seen = "spring"
			m._season_due = ""
			for id in w.entity_ids():
				w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
			# plantings beside the player: a young tree and a young bush on the grass
			origin = pc.pos
			var put := 0
			for r in range(1, 6):
				for d in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(r, r), Vector2i(-r, r)]:
					var p: Vector2i = origin + d
					if put < 2 and w.map.terrain_at(p) in ["grass", "meadow"] and Building.placement_problem(w, defs, "young_tree", p) == "":
						var s: Dictionary = w.add_structure(defs, "young_tree" if put == 0 else "young_bush", p, 0.0)
						s["planted"] = w.time - 12 * Clock.DAY
						s["by"] = pc.id
						if put == 0:
							tree_s = s
						put += 1
			check("two plantings set down by the player", put == 2, "%d" % put)
			m.map_view.draw_built()
			wait = 20
		1:
			for t in ["young_tree", "young_bush"]:
				var d: Dictionary = defs.get_def("structures", t)
				check("the %s has its own look" % t, not TileArt._structure_look(d).is_empty() or not TileArt.has_sheets())
				var tex = TileArt.structure(d)
				check("the %s is drawn" % t, tex != null and tex.get_width() == TileArt.TILE)
				if tex != null:
					var img: Image = tex.get_image()
					var green := 0
					for y in img.get_height():
						for x in img.get_width():
							var c := img.get_pixel(x, y)
							if c.a > 0.5 and c.g > c.r and c.g > c.b:
								green += 1
					check("the %s is leafy" % t, green > 20, "%d green pixels" % green)
			for item in ["sapling", "berry_cutting"]:
				var icon := String(defs.get_def("items", item).get("icon", ""))
				check("the %s has an icon" % item, FileAccess.file_exists("res://art/icons/%s.png" % icon), icon)
			_shot("plantings_on_the_map")
			# the Do sheet in the woods
			var wood := _among(w, "forest", origin)
			check("woods near the start", wood.x >= 0)
			pc.pos = wood
			m.map_view.refresh()
			m._open_do()
			wait = 10
		2:
			var text := _sheet_text()
			check("Do offers Take a sapling in the woods", _button("Take a sapling") != null, text)
			_shot("do_in_the_woods")
			m.sheet.close()
			# at a thicket
			var bush := Vector2i(-1, -1)
			for r in 120:
				for dy in range(-r, r + 1):
					for dx in range(-r, r + 1):
						if bush.x < 0 and maxi(absi(dx), absi(dy)) == r:
							var p: Vector2i = origin + Vector2i(dx, dy)
							if w.map.in_bounds(p) and w.map.terrain_at(p) == "berry_thicket" and w.structure_at(p) == null:
								bush = p
			pc.pos = bush
			m.map_view.refresh()
			m._open_do()
			wait = 10
		3:
			var text := _sheet_text()
			check("Do offers Take berry cuttings at a thicket", _button("Take berry cuttings") != null, text)
			m.sheet.close()
			pc.pos = origin
			m.map_view.refresh()
			Inventory.add(pc.inventory, "sapling", 1)
			w.ledger_change("sapling", 1)
			_build_list_plain()
			wait = 10
		4:
			var text := _sheet_text()
			check("the Build tab lists the young tree", _button("Young tree") != null, text)
			check("and the young berry bush", _button("Young berry bush") != null, text)
			_shot("build_tab")
			# 0.82 (the designer: "Text and info go INSIDE the button"): a row keeps one short line;
			# where and when a planting takes is in the card a hold on it shows (as on the terse Build tab)
			held = _button("Young tree")
			if held != null:
				held.toggle_mode = true
				held.set_pressed_no_signal(true)
				held.button_down.emit()
			wait = 40
		5:
			var card: String = String(m.sheet._detail_body.text) if m.sheet._detail.visible else ""
			check("with where and when it takes", card.contains("grass, meadow, or forest floor") and card.contains("spring") and not card.contains("autumn"), card + " | " + _sheet_text())
			if is_instance_valid(held):
				held.set_pressed_no_signal(false)
				held.toggle_mode = false
			m.sheet.close()
			# summer: greyed, with why
			w.time += int(defs.config.calendar.season_days) * Clock.DAY
			_build_list_plain()
			wait = 10
		6:
			var b = _button("Young tree")
			check("in summer the young tree can't be laid out", b != null and b.disabled, "%s" % [b])
			check("and says why", _sheet_text().contains("summer-dry"), _sheet_text())
			m.sheet.close()
			w.time -= int(defs.config.calendar.season_days) * Clock.DAY
			m._open_building(tree_s)
			wait = 10
		7:
			var text := _sheet_text()
			check("the young tree's sheet says how long it has", text.contains("forest in about") and text.contains("lanted by you"), text)
			_shot("young_tree_sheet")
			m.sheet.close()
			var ev := {"kind": "rotted", "who": [pc.id], "data": {"item": "sapling", "qty": 1}, "t": w.time}
			check("a sapling wilts, it doesn't rot", EventText.sentence(ev, w, defs).contains("wilted"), EventText.sentence(ev, w, defs))
			var ev2 := {"kind": "planting_grew", "who": [pc.id], "data": {"type": "young_tree", "into": "forest", "x": origin.x, "y": origin.y, "by": pc.id}, "t": w.time}
			check("a grown tree is told", EventText.sentence(ev2, w, defs).contains("grown into woods"), EventText.sentence(ev2, w, defs))
			# (the place the plantings stand by: a fresh world's player starts at Brackenford, far from home)
			var home := String(load("res://sim/systems/strain.gd").place_at(w, defs, origin))
			var board: Array = load("res://view/chores.gd").rows(w, defs, home)
			var said := board.filter(func(r): return String(r[1]).contains("young tree growing"))
			check("the chore board says what is growing about home", not said.is_empty(), "%s" % [board])
			_finish()
			return false
	stage += 1
	return false


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
