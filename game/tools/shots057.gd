extends SceneTree
## 0.57: screenshots of the new marks on the map (view/map_fx.gd): a field that wants tending (the
## water drop), one past its time (the ember drop), a blighted crop at a little and a lot (rust
## spots), a young bush that wants a hand, and a quickening's motes over a field; near and far
## zoom; and a bridge running over the reeds. A look, not a check: run it with a display
##   xvfb-run -a -s "-screen 0 540x1200x24" godot --path game --resolution 540x1200
##       --script res://tools/shots057.gd -- --world-dir /abs/dir --shots /abs/out

const Clock := preload("res://sim/core/clock.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Bridges := preload("res://sim/systems/bridges.gd")
const Building := preload("res://sim/systems/building.gd")

var m
var n := 0
var shots := ""
var stage := 0
var wait := 0
var at := Vector2i(-1, -1)
var fields := []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[args.find("--shots") + 1] if args.find("--shots") >= 0 else ""
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	var img := root.get_texture().get_image()
	img.save_png(shots.path_join(name + ".png"))
	print("shot " + shots.path_join(name + ".png"))
	var c := img.get_region(Rect2i(70, 330, 360, 220))   # the fields, three times over (a look at the pixels)
	c.resize(c.get_width() * 3, c.get_height() * 3, Image.INTERPOLATE_NEAREST)
	c.save_png(shots.path_join(name + "_x3.png"))


func _open_ground(w, wide: int, high: int) -> Vector2i:
	var pc = w.pc_entity()
	for r in range(3, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				var ok := true
				for y in range(-1, high + 1):
					for x in range(-1, wide + 1):
						var q := p + Vector2i(x, y)
						if w.map.terrain_at(q) != "grass" or w.structure_at(q) != null or Building.plan_at(w, m.defs, q) != null:
							ok = false
				if ok:
					return p
	return Vector2i(-1, -1)


func _process(_d: float) -> bool:
	n += 1
	if n > 6000:
		print("FAIL timed out at stage %d" % stage)
		quit(1)
		return false
	if m.get_script() == null or m.world == null or m.hud == null or m._booting or n < 4:
		return false
	if wait > 0:
		wait -= 1
		return false
	var w = m.world
	var defs = m.defs
	match stage:
		0:
			m._stop_time()
			w.time = (0 * int(defs.config.calendar.season_days) + 4) * Clock.DAY + 11 * Clock.HOUR
			at = _open_ground(w, 8, 4)
			var pid := String(Farming.sow_processes(defs)[0])
			var crop_id := String(defs.get_def("processes", pid).plants)
			var every := float(defs.get_def("crops", crop_id).needs_tending_every_days)
			for i in 4:   # wants tending; past its time; a little blight; much blight (tended)
				var f: Dictionary = w.add_structure(defs, "field", at + Vector2i(i * 2, 0), 0.0)
				var ago: float = [every - 0.5, every + 2.0, 0.0, 0.0][i]
				f["crop"] = {"id": crop_id, "sown": w.time - 10 * Clock.DAY, "progress": 10.0, "tended": w.time - int(ago * Clock.DAY), "neglect": 0, "failed": ""}
				fields.append(f)
			fields[2].crop["blight"] = 90
			fields[3].crop["blight"] = 700
			var b: Dictionary = w.add_structure(defs, "young_bush", at + Vector2i(1, 3), 0.0)
			b["planted"] = w.time - 3 * Clock.DAY
			b["by"] = w.pc
			b["tended"] = w.time - 6 * Clock.DAY
			var t: Dictionary = w.add_structure(defs, "young_tree", at + Vector2i(4, 3), 0.0)
			t["planted"] = w.time - 3 * Clock.DAY
			t["by"] = w.pc
			t["tended"] = w.time - int(4.6 * Clock.DAY)
			w.pc_entity().pos = at + Vector2i(4, 5)
			m.map_view.refresh()
			wait = 30
		1:
			_shot("marks_near")
			w.record("quickened", [w.pc], {"spell": "quicken", "field": int(fields[2].id), "crop": String(fields[2].crop.id), "days": 2})
			wait = 6
		2:
			_shot("quicken_1")
			wait = 60
		3:
			_shot("quicken_2")
			m.map_view.cycle_zoom()
			m.map_view.refresh()
			wait = 30
		4:
			_shot("marks_far")
			m.map_view.cycle_zoom()
			m.map_view.refresh()
			print("DONE")
			quit(0)
			return false
	stage += 1
	return false
