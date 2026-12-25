extends SceneTree
## 0.58: screenshots of Tend the land's motes (view/map_fx.gd `_tend_motes`): early on strained
## land (dull, a small ring), half way, nearly done (bright, wide), and the burst at its end; and
## the same early shot on land only faintly worn. A look, not a check: run it with a display
##   xvfb-run -a -s "-screen 0 540x1200x24" godot --path game --resolution 540x1200
##       --script res://tools/shots058.gd -- --no-title --world-dir /abs/dir --shots /abs/out

const Strain := preload("res://sim/systems/strain.gd")
const Magic := preload("res://sim/systems/magic.gd")

var m
var n := 0
var shots := ""
var plan := [["strained_early", 0.6, 0.08], ["strained_half", 0.6, 0.5], ["strained_late", 0.6, 0.95], ["worn_early", 0.0, 0.08]]
var step := 0
var wait := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[args.find("--shots") + 1] if args.find("--shots") >= 0 else ""
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		print("no display: %s not taken" % name)
		return
	var img := root.get_texture().get_image()
	img.save_png(shots.path_join(name + ".png"))
	var mid := Vector2i(img.get_width() / 2, img.get_height() / 2)
	var c := img.get_region(Rect2i(mid - Vector2i(80, 110), Vector2i(160, 160)))   # about the character, three times over
	c.resize(c.get_width() * 3, c.get_height() * 3, Image.INTERPOLATE_NEAREST)
	c.save_png(shots.path_join(name + "_x3.png"))
	print("shot " + shots.path_join(name + ".png"))


func _process(_delta: float) -> bool:
	n += 1
	if m.get_script() == null or m.world == null or m.hud == null or m._booting:
		return false
	var w = m.world
	var defs = m.defs
	var pc = w.pc_entity()
	if n < 20:
		return false
	if n == 20:
		m._stop_time()
		pc.skills["magic"] = 1.0
		for id in w.entity_ids():
			if id != w.pc:
				w.entities[id].ai["offered_at"] = w.time
		w.time = (w.time / 86400) * 86400 + 11 * 3600   # broad day
		for r in range(1, 12):   # out in the open: a walkable tile with nothing built for 2 tiles round
			var found := false
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var q: Vector2i = pc.pos + Vector2i(dx, dy)
					var clear: bool = w.map.walkable(q)
					for oy in range(-2, 3):
						for ox in range(-2, 3):
							if w.structure_at(q + Vector2i(ox, oy)) != null:
								clear = false
					if clear and not found:
						pc.pos = q
						found = true
			if found:
				break
		m.map_view.refresh()
	if step < plan.size():
		if wait == 0:
			var p: Array = plan[step]
			var place := Strain.place_of(w, defs, pc)
			var sev: float = float(p[1])
			var c: Dictionary = defs.config.balance
			var strain: float = float(c.felt_from) + sev * (float(c.full_at) - float(c.felt_from)) if sev > 0.0 else 0.5
			w.entities[int(w.place_ids[place])].ai["strain"] = int(round(strain * 1000.0))
			w.entities[int(w.place_ids[place])].ai.erase("tended")
			Magic.begin_channel(w, defs, pc, Strain.TEND)
			var length: int = int(pc.action.until) - w.time
			pc.action.since = w.time - int(float(p[2]) * length)
			pc.action.until = int(pc.action.since) + length
			m.map_view._fx._tend_sev.clear()
		wait += 1
		if wait == 40:
			_shot(String(plan[step][0]))
			pc.action = null
			step += 1
			wait = 0
		return false
	if step == plan.size():
		m.map_view.spell_burst(pc.id, Strain.TEND)
		step += 1
		wait = 0
		return false
	wait += 1
	if wait == 5:
		_shot("burst")
		quit(0)
	return false
