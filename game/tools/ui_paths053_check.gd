extends SceneTree
## 0.53 paths on the real screen (view/map_view.gd `_draw_paths`, view/tile_art.gd `path_tile`,
## view/main.gd `_path_rows`): the Build tab lists each path kind to lay here and as you walk; the
## toggle turns paving on and off; the status line says so while walking; the paths are drawn
## near the player, joined up, in their season (snow over them in winter); the inspector names
## a path under a building.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_paths053_check.gd -- --world-dir /abs/dir
## With a display (xvfb-run -a -s "-screen 0 540x1200x24" godot --path game --resolution 540x1200
## --script res://tools/ui_paths053_check.gd -- --world-dir /abs/dir --no-new-world --no-title --shots /abs/out)
## it also saves screenshots: summer, winter, the Build tab, paving as you walk.
## Prints PASS/FAIL per check, then "ALL PASS" or "FAILED n". tests/test_paths053.py runs it.

const Paths := preload("res://sim/systems/paths.gd")
const TileArt := preload("res://view/tile_art.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

var m
var n := 0
var failed := 0
var shots := ""
var stage := 0
var wait := 0
var origin := Vector2i.ZERO
var _back := 0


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


## Paths round the player: an earth path east, a stone path south joining it, trodden earth west,
## standing stones on the stone path.
func _lay_out(w) -> void:
	var defs = m.defs
	var pc = w.pc_entity()
	origin = pc.pos
	for k in range(1, 7):
		var p: Vector2i = origin + Vector2i(k, 0)
		if Paths.ground_ok(w, p):
			Paths.set_kind(w, defs, p, "earth_path")
	for k in range(1, 6):
		var p: Vector2i = origin + Vector2i(6, k)
		if Paths.ground_ok(w, p):
			Paths.set_kind(w, defs, p, "stone_path")
	for k in range(1, 5):
		var p: Vector2i = origin + Vector2i(-k, 1)
		if Paths.ground_ok(w, p):
			Paths.set_kind(w, defs, p, "worn_path")
	var sp: Vector2i = origin + Vector2i(6, 3)
	if w.structure_at(sp) == null:
		w.add_structure(defs, "shrine", sp, 0.0)
	m.map_view.draw_built()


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
			_lay_out(w)
			wait = 20
		1:
			check("paths are drawn near the player", m.map_view._paths != null and not w.paths.is_empty())
			var tex_s = TileArt.path_tile(defs, "earth_path", origin + Vector2i(2, 0), 2 | 8, "summer")
			var tex_w = TileArt.path_tile(defs, "earth_path", origin + Vector2i(2, 0), 2 | 8, "winter")
			check("a path tile is cut", tex_s != null or not TileArt.has_sheets())
			if tex_s != null:
				check("in winter it lies under snow", tex_s.get_image().get_data() != tex_w.get_image().get_data())
				var mid := TileArt.path_tile(defs, "earth_path", origin + Vector2i(3, 0), 0, "summer").get_image()
				var edge := TileArt.path_tile(defs, "earth_path", origin + Vector2i(3, 0), 1 | 2 | 4 | 8, "summer").get_image()
				var clear := 0
				for y in 16:
					for x in 16:
						if edge.get_pixel(x, y).a == 0.0 and mid.get_pixel(x, y).a > 0.0:
							clear += 1
				check("a lone tile is rounded off, a run joins up", clear > 10, "%d" % clear)
				var worn := TileArt.path_tile(defs, "worn_path", origin, 0, "summer").get_image()
				check("trodden earth lets the ground show through", worn.get_pixel(8, 8).a < 0.9 and mid.get_pixel(8, 8).a > 0.99)
			check("the path mask joins the map's roads and other paths", m.map_view._path_mask(origin + Vector2i(3, 0), w.map.width, w.map.height) & (2 | 8) == 0,
					"%d" % m.map_view._path_mask(origin + Vector2i(3, 0), w.map.width, w.map.height))
			_shot("paths_summer")
			# winter: the same paths, snowed over (no season card over them: the season is seen)
			_back = w.time
			w.time = (3 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 11 * Clock.HOUR
			m._season_seen = "winter"
			m._season_due = ""
			m.map_view._paths_sig = ""
			m.map_view.refresh()
			wait = 20
		2:
			_shot("paths_winter")
			w.time = _back
			m._season_seen = Clock.season(w.time, defs.config.calendar)
			m._season_due = ""
			m.map_view._paths_sig = ""
			m.map_view.refresh()
			Inventory.add(pc.inventory, "stone", 6)
			w.ledger_change("stone", 6)
			m._open_build_list()
			wait = 10
		3:
			var text := _sheet_text()
			check("the Build tab has paths", text.to_lower().contains("paths"), text)
			check("an earth path here", _button("Earth path here") != null, text)
			check("a stone path here", _button("Stone path here") != null, text)
			var toggle = _button("Lay an earth path as I walk")
			check("the toggle to lay as you walk", toggle != null, text)
			_shot("build_tab")
			if toggle != null:
				toggle.pressed.emit()
			wait = 6
		4:
			check("the toggle turns paving on", String(pc.ai.get("pave", "")) == "earth_path", "%s" % [pc.ai.get("pave")])
			var on = _button("Laying an earth path as I walk: on")
			check("the row says it is on", on != null, _sheet_text())
			_shot("build_tab_paving")
			m.sheet.close()
			pc.ai.erase("offer")
			for id in w.entity_ids():   # (no offers to the player while walking: an offer stops the clock)
				w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
			# walk north a step onto grass: the step waits on the laying, and the status says so
			var dir := Vector2i(0, -1)
			for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0)]:
				var p: Vector2i = pc.pos + d
				if Paths.lay_refusal(w, defs, pc, "earth_path", p, false) == "" and w.map.walkable(p):
					dir = d
					break
			m._on_pad(dir)
			wait = 40
		5:
			m._on_pad_released()
			m._refresh_hud()
			var status: String = m.hud._status.text
			print("  status: " + status)
			check("the status line says a path is being laid", status.contains("aying an earth path"), status)
			check("walking lays a path as you go", pc.action != null and (pc.action.has("lay") or Paths.at(w, pc.pos) == "earth_path"), "%s %s" % [pc.pos, pc.action])
			_shot("paving_walk")
			wait = 400
		6:
			check("the step's path is laid once it is finished", Paths.at(w, pc.pos) == "earth_path", "%s at %s: %s" % [Paths.at(w, pc.pos), pc.pos, pc.action])
			m._command({"type": "pave", "path": ""})
			# the inspector on the stones names the stone path under them
			m._open_inspect(origin + Vector2i(6, 3))
			wait = 6
		7:
			var text := _sheet_text()
			check("the inspector names the path under the stones", text.contains("Stone path"), text)
			check("and the stones on it", text.contains("Standing stones") or text.contains("standing stones"), text)
			_shot("inspect_path")
			m.sheet.close()
			stage = 10
			return false
		10, 12, 14:   # 0.54.2: each kind meeting a road straight on, at a corner, alongside
			if stage > 10:   # the last kind's winter first
				_shot("road_%s_winter" % ["earth", "stone"][(stage - 12) / 2])
			var kind: String = ["earth_path", "stone_path", "worn_path"][(stage - 10) / 2]
			_road_scene(w, kind)
			w.time = (int(defs.config.calendar.season_days) + 2) * Clock.DAY + 11 * Clock.HOUR
			_season(w, Clock.season(w.time, defs.config.calendar))
			wait = 20
		11, 13, 15:
			var kind: String = ["earth_path", "stone_path", "worn_path"][(stage - 11) / 2]
			_check_road_joins(w, kind)
			_shot("road_%s_summer" % kind.trim_suffix("_path"))
			w.time = (3 * int(defs.config.calendar.season_days) + 2) * Clock.DAY + 11 * Clock.HOUR
			_season(w, "winter")
			wait = 20
		16:
			_shot("road_worn_winter")
			_finish()
			return false
	stage += 1
	return false


func _season(w, season: String) -> void:
	m._season_seen = season
	m._season_due = ""
	m.map_view._paths_sig = ""
	m.map_view.refresh()


## 0.54.2 (playtest: "the tiles don't 'line up' with the existing map roads"): a road of the map's
## own on open grass (row 0, dx -8..3) and paths of `kind` meeting it: straight on from the north
## at dx -4, turning south off its east end at dx 3 (a corner), and alongside it (row 1, dx -7..-1).
var road_at := Vector2i(36, 134)

func _road_scene(w, kind: String) -> void:
	var defs = m.defs
	for y in range(-7, 7):
		for x in range(-10, 9):
			var p := road_at + Vector2i(x, y)
			Paths.set_kind(w, defs, p, "")
			w.map.set_terrain(p, "grass")
	for x in range(-8, 4):
		w.map.set_terrain(road_at + Vector2i(x, 0), "path")
	var lay: Array = []
	for y in range(1, 6):
		lay.append(Vector2i(-4, -y))
	for y in range(1, 5):
		lay.append(Vector2i(3, y))
	for x in range(-7, 0):
		lay.append(Vector2i(x, 1))
	for d: Vector2i in lay:
		Paths.set_kind(w, defs, road_at + d, kind)
	w.pc_entity().pos = road_at + Vector2i(-2, 7)
	m.map_view.draw_terrain()


## A road tile beside a path draws no bank toward it: the edge it shares with the path is the
## road's own earth all along, as a run of road (or of path) is.
func _check_road_joins(w, kind: String) -> void:
	var mv = m.map_view
	if not mv.has_method("road_tile_at"):
		check("%s: roads beside it are drawn joined to it" % kind, false, "no road_tile_at")
		return
	if not TileArt.has_sheets():
		return
	var grass := TileArt._cut(TileArt.LAND, TileArt.G0)
	# [road tile, the side the path is on]: straight on (N), the corner (S of the road's end),
	# alongside (S), and a road tile with grass to the north and no path (keeps its bank)
	for c in [[Vector2i(-4, 0), "n"], [Vector2i(3, 0), "s"], [Vector2i(-6, 0), "s"], [Vector2i(-2, 0), "n"]]:
		var tex = mv.road_tile_at(road_at + c[0])
		var keeps: bool = c[0] == Vector2i(-2, 0)
		if tex == null:
			check("%s: the road at %s is drawn joined" % [kind, c[0]], keeps, "not drawn over")
			continue
		var img: Image = tex.get_image()
		var green := 0
		for i in range(4, 12):   # (the middle of the edge: an inside corner's grass is the blob's own shape)
			for r in 2:
				var at := Vector2i(i, r if c[1] == "n" else 15 - r)
				var px: Color = img.get_pixelv(at)
				var g: Color = grass.get_pixelv(at)
				if absf(px.r - g.r) + absf(px.g - g.g) + absf(px.b - g.b) < 0.06:
					green += 1
		if keeps:
			check("%s: a road with grass beside it keeps its bank" % kind, green > 0, "%d" % green)
		else:
			check("%s: the road at %s draws no bank toward the path" % [kind, c[0]], green == 0, "%d grass pixels" % green)


func _finish() -> void:
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
