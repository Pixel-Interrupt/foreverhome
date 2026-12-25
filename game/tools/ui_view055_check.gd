extends SceneTree
## 0.55 (E) on the real screen: the terrain painted in chunks near the view and the structures'
## sprites only near it (view/map_view.gd `paint_more`, `draw_built`). Walking (the d-pad) and
## carried far and fast across chunk edges, in summer and winter and at both zooms: every tile on
## screen is painted with the plan's own tile, nothing is painted far from the view, what is drawn
## of the structures covers the screen; each lit fire's light is dimmed exactly as over every fire
## on the map; a tile the world changes is repainted where it is painted and comes out changed
## where it is painted later.
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_view055_check.gd -- --world-dir /abs/dir
## With a display (xvfb-run -a -s "-screen 0 540x1200x24" godot --path game --resolution 540x1200
## --script res://tools/ui_view055_check.gd -- --world-dir /abs/dir --no-new-world --no-title --shots /abs/out)
## it also saves a picture at each chunk edge crossed. Prints PASS/FAIL per check, then "ALL PASS"
## or "FAILED n". tests/test_view055.py runs it.

const Clock := preload("res://sim/core/clock.gd")
const Work := preload("res://sim/systems/work.gd")
const TileArt := preload("res://view/tile_art.gd")

var m
var n := 0
var failed := 0
var shots := ""
var stage := 0
var wait := 0
var walked := 0
var start := Vector2i.ZERO
var leg := 0
var holes := 0
var stray := 0
var looked := 0
var shot_n := 0
var rock := Vector2i(-1, -1)
var far_rock := Vector2i(-1, -1)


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
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


## Every tile on screen painted, with the plan's tile; no chunk kept far from the view; the
## structures drawn for all of the screen. Counts the faults found.
func _look() -> void:
	var v = m.map_view
	var w = m.world
	var view: Rect2i = v._view_tiles()
	var plan: PackedInt32Array = v._paint_plan.coords
	looked += 1
	for y in range(maxi(0, view.position.y), mini(w.map.height, view.end.y)):
		for x in range(maxi(0, view.position.x), mini(w.map.width, view.end.x)):
			var lay = v._chunks.get(Vector2i(x / v.CHUNK, y / v.CHUNK))
			var c: int = plan[y * w.map.width + x]
			if lay == null or lay.get_cell_atlas_coords(Vector2i(x, y)) != Vector2i(c & 0xffff, c >> 16):
				holes += 1
	var keep: Rect2i = v._chunk_span(view.grow(v.KEEP_AROUND))
	for k in v._chunks:
		if not keep.has_point(k):
			stray += 1
	if not v._built_rect.encloses(view.grow(v.BUILT_SLACK - 1)):
		stray += 1


## The overlap share of every drawn light, worked out over every fire on the map (as 0.46 did).
func _shares_whole() -> String:
	var v = m.map_view
	var w = m.world
	var all := []
	for s in w.structures:
		var d: Dictionary = m.defs.get_def("structures", s.type)
		if d.has("burns"):
			var lp: Array = v._light_place(s, d)
			all.append([s, lp[0], lp[1]])
	var shown := 0
	for i in v._lights.size():
		var s: Dictionary = v._lights[i][0]
		var me: Array = []
		for a in all:
			if a[0] == s:
				me = a
		var share := 1.0
		for a in all:
			if a[0] == s or a[0].get("fuel", 0.0) <= 0.0:
				continue
			var reach: float = 48.0 * float(me[2]) + 48.0 * float(a[2])
			var d: float = Vector2(me[1]).distance_to(a[1])
			if d < reach:
				share += v.OVERLAP_DIM * (1.0 - d / reach)
		if s.get("fuel", 0.0) > 0.0:
			shown += 1
			if v._shares[i] != share:
				return "light of %s: %s drawn, %s over every fire" % [s.type, v._shares[i], share]
	if shown < 2:
		return "only %d lit fires drawn" % shown
	return ""


func _season(w, season_index: int, hour: int) -> void:
	w.time = (season_index * int(m.defs.config.calendar.season_days) + 2) * Clock.DAY + hour * Clock.HOUR
	m._season_seen = Clock.season(w.time, m.defs.config.calendar)
	m._season_due = ""
	m.map_view.refresh()


func _put(w, p: Vector2i) -> void:
	var pc = w.pc_entity()
	pc.action = null
	pc.pos = p
	m.map_view.refresh()


func _nearest(w, terrain: String, at: Vector2i, from_r: int) -> Vector2i:
	for r in range(from_r, 200):
		for y in range(at.y - r, at.y + r + 1):
			for x in range(at.x - r, at.x + r + 1):
				var p := Vector2i(x, y)
				if maxi(absi(x - at.x), absi(y - at.y)) == r and w.map.in_bounds(p) and w.map.terrain_at(p) == terrain and w.structure_at(p) == null:
					return p
	return Vector2i(-1, -1)


func _process(_d: float) -> bool:
	n += 1
	if n > 30000:
		print("FAIL timed out at stage %d" % stage)
		quit(1)
		return false
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 4:
		return false
	var w = m.world
	var v = m.map_view
	if wait > 0:
		wait -= 1
		if stage == 2 or stage == 4:
			_look()
		return false
	match stage:
		0:
			m._stop_time()
			_season(w, 1, 12)
			start = w.pc_entity().pos
			wait = 10
		1:
			_look()
			var p: Vector2i = v.painted()
			var all: int = w.map.width * w.map.height
			check("only the ground near the view is painted", p.x * 3 < all and p.x > 0, "%d of %d cells in %d chunks" % [p.x, all, p.y])
			# the d-pad held east: walking across chunk edges, each frame looked at
			m._on_pad(Vector2i(1, 0))
			walked = 0
			wait = 400
		2:
			m._on_pad_released()
			var moved: int = w.pc_entity().pos.x - start.x
			check("walking with the pad, the screen is painted (%d tiles, %d frames looked at)" % [moved, looked], holes == 0 and stray == 0 and moved >= 3,
					"%d tiles unpainted or wrong, %d chunks or buildings astray, walked %d" % [holes, stray, moved])
			m._stop_time()
			holes = 0
			stray = 0
			looked = 0
			leg = 0
		3:
			# carried fast across the map (3 tiles a frame, the camera gliding after), summer then winter
			var legs := [Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0), Vector2i(0, -3), Vector2i(3, 3)]
			var pc = w.pc_entity()
			var to: Vector2i = pc.pos + legs[leg % legs.size()]
			if not w.map.in_bounds(to) or walked >= 40:
				leg += 1
				walked = 0
				if leg == 5:
					_season(w, 3, 12)
				if leg == 3:
					v.cycle_zoom()
				if leg >= 10:
					v.cycle_zoom()
					check("carried across the map, near and far, summer and winter, the screen is painted (%d frames)" % looked, holes == 0 and stray == 0,
							"%d tiles unpainted or wrong, %d chunks or buildings astray" % [holes, stray])
					stage = 5
					return false
				return false
			pc.action = null
			pc.pos = to
			walked += 1
			v.refresh()
			_look()
			if walked % 13 == 0 and shot_n < 12:
				_shot("cross_%02d" % shot_n)
				shot_n += 1
			return false
		5:
			# night by a village: every drawn light dimmed as over every fire on the map
			var home: Rect2i = m.world.map.places[0].area
			for pl in w.map.places:
				if String(pl.id) == "brackenford":
					home = pl.area
			_put(w, home.get_center())
			v.centre()
			_season(w, 1, 22)
			for s in w.structures:
				if m.defs.get_def("structures", s.type).has("burns"):
					s["fuel"] = maxf(float(s.get("fuel", 0.0)), 5.0)
			wait = 12
		6:
			v.refresh()
			check("each drawn light's overlaps are those over every fire", _shares_whole() == "", _shares_whole())
			_shot("night_lights")
			# a rock quarried on screen, and one far away (its chunk not painted)
			rock = _nearest(w, "rock", w.pc_entity().pos, 1)
			far_rock = _nearest(w, "rock", w.pc_entity().pos, 140)
			check("rocks to quarry", rock.x >= 0 and far_rock.x >= 0 and not v._chunks.has(Vector2i(far_rock.x / v.CHUNK, far_rock.y / v.CHUNK)), "%s %s" % [rock, far_rock])
			_put(w, rock + Vector2i(0, 1))
			v.centre()
			wait = 6
		7:
			Work.work_out(w, m.defs, rock)
			Work.work_out(w, m.defs, far_rock)
			v.repaint_tile(rock)
			v.repaint_tile(far_rock)
			var t: int = w.map.cells[rock.y * w.map.width + rock.x]
			var lay = v._chunks.get(Vector2i(rock.x / v.CHUNK, rock.y / v.CHUNK))
			var want := Vector2i(TileArt.variant(rock.x, rock.y) & (TileArt.VARIANTS - 1), t)
			var ok: bool = lay != null and lay.get_cell_atlas_coords(rock) == want
			if TileArt.has_banks(m.defs, w.map.terrain_at(rock)):
				ok = true   # (banked ground is never repainted a tile at a time)
			check("a rock quarried on screen is repainted as rubble", ok, "%s" % [lay.get_cell_atlas_coords(rock) if lay != null else null])
			_put(w, far_rock + Vector2i(0, 1))
			v.centre()
			wait = 30
		8:
			var t: int = w.map.cells[far_rock.y * w.map.width + far_rock.x]
			var lay = v._chunks.get(Vector2i(far_rock.x / v.CHUNK, far_rock.y / v.CHUNK))
			var want := Vector2i(TileArt.variant(far_rock.x, far_rock.y) & (TileArt.VARIANTS - 1), t)
			var ok: bool = lay != null and lay.get_cell_atlas_coords(far_rock) == want
			if TileArt.has_banks(m.defs, w.map.terrain_at(far_rock)):
				ok = true
			check("a rock quarried far off is rubble when its ground is painted", ok, "%s" % [lay.get_cell_atlas_coords(far_rock) if lay != null else null])
			print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
			quit(0 if failed == 0 else 1)
			return false
	stage += 1
	return false
