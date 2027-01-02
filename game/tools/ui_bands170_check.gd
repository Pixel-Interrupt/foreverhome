extends SceneTree
## 1.7 on the real screen, each in a world of its own, made here by the check that covers it (`MAKERS`): `guards` nobody
## for hire says why on a band's sheet, and the household's row says you're on the road; `rustle` robbers ask for the cow
## on your rope; `cries` eight of one village and four of another meet by the player, and a few shout;
## `strike` a band with an oxcart, from the page that says what it takes to the village founded. Without `--what` it makes and runs each in turn.
##   godot --path game --fixed-fps 60 --script res://tools/ui_bands170_check.gd -- --world-dir DIR --no-new-world --no-title [--what W] [--shots DIR]

const Trip := preload("res://sim/systems/trip.gd")   # (Lazy, for what the old code hasn't got)
const MAKERS := {"guards": "check_guards170", "rustle": "check_rustle170", "cries": "check_cries170", "strike": "check_strike170"}

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var what := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--shots"):
		shots = args[args.find("--shots") + 1]
		DirAccess.make_dir_recursive_absolute(shots)
	if not args.has("--what"):
		_all(args[args.find("--world-dir") + 1])
		return
	what = args[args.find("--what") + 1]
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _all(dir: String) -> void:
	started = true
	var game := ProjectSettings.globalize_path("res://")
	for w in MAKERS:
		var to := dir.path_join(w)
		DirAccess.make_dir_recursive_absolute(to)
		var out := []
		OS.execute(OS.get_executable_path(), ["--headless", "--path", game, "--script", "res://tools/%s.gd" % MAKERS[w], "--", "--save", to.path_join("world.json")], out, true)
		var made := FileAccess.file_exists(to.path_join("world.json"))
		check(w + ": its world made", made and not "SCRIPT ERROR" in str(out[0]), str(out[0]).right(600))
		if not made:
			continue
		var say := ["--path", game, "--fixed-fps", "60", "--resolution", "411x888", "--script", "res://tools/ui_bands170_check.gd", "--", "--world-dir", to, "--no-new-world", "--no-title", "--what", w]
		if DisplayServer.get_name() == "headless":
			say.push_front("--headless")
		else:
			say.append_array(["--shots", shots] if shots != "" else [])
			say = ["--rendering-driver", "opengl3"] + say
		out = []
		var code := OS.execute(OS.get_executable_path(), say, out, true)
		print(String(out[0]).split("\n").size(), " lines from ", w)
		for l in String(out[0]).split("\n"):
			if l.begins_with("PASS") or l.begins_with("FAIL") or l.contains("SCRIPT ERROR"):
				print(l)
		check(w + ": through", code == 0 and not "SCRIPT ERROR" in String(out[0]), "code %d" % code)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	failed += 0 if ok else 1


func _process(_d: float) -> bool:
	n += 1
	if n > 20000:
		print("FAIL timed out")
		quit(1)
	if started or m == null or m.world == null or m._booting or n < 5:
		return false
	started = true
	_run()
	return false


func _frames(k: int) -> void:
	for i in k:
		await process_frame


func _shot(name: String) -> void:
	if shots != "":
		await _frames(3)
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _words() -> String:
	return " | ".join(m.sheet.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text))


func _run() -> void:
	await _frames(20)
	await call("_" + what)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _guards() -> void:
	m._open_band()
	await _frames(10)
	check("nobody for hire, and why", _words().contains("No guards for hire"), _words())
	await _shot("guards_none")
	var pc = m.world.pc_entity()
	pc.ai["way_home"] = m.world.time + 6 * 3600
	m._open_character()
	await _frames(10)
	check("the household's row", _words().contains("On the road"), _words())
	for l in m.sheet.find_children("*", "Label", true, false):
		if l.text == "On the road":
			var up = l.get_parent()
			while up != null and not up is ScrollContainer:
				up = up.get_parent()
			if up != null:
				up.scroll_vertical += int(l.global_position.y - up.global_position.y - 200)
	await _shot("way_home")


func _rustle() -> void:
	m._open_petition()
	await _frames(10)
	check("the card", _words().contains("Leave the load"), _words())
	await _shot("rustle")


func _cries() -> void:
	var w = m.world
	var a := []
	var b := []
	for e in w.living_people():
		if e.name.begins_with("Ash"):
			a.append(e)
		elif e.name.begins_with("Bram"):
			b.append(e)
	var Combat = load("res://sim/systems/combat.gd")
	for k in a.size():
		Combat.engage(w, m.defs, a[k], b[k % b.size()])
		if k < b.size():
			Combat.engage(w, m.defs, b[k], a[k])
	var seen := []
	for i in 900:
		await process_frame
		var now: Array = m.map_view.floated.filter(func(t): return String(t).begins_with("For "))
		if now.size() > seen.size():
			seen = now.duplicate()
			await _frames(6)
			await _shot("cry%d" % seen.size())
	check("one to three shouted", seen.size() >= 1 and seen.size() <= 3, str(seen))   # (two or three; on a slow machine one may be out of the fight before their turn)


func _strike() -> void:
	var w = m.world
	var pc = w.pc_entity()
	var land: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[OS.get_cmdline_user_args().find("--world-dir") + 1].path_join("land.json")))
	m._open_band()
	await _frames(10)
	check("the band's sheet, gathering", _words().contains("Striking out") and _words().contains("Una"), _words())
	await _shot("strike_gathering")
	var elin = w.living_people().filter(func(e): return e.name == "Elin")[0]
	elin.pos = load("res://sim/systems/places.gd").free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos)
	m._open_talk(elin)
	await _frames(10)
	check("the partner is asked", _words().contains("Join my band?"), _words())
	m._command({"type": "set_out"})
	m.sheet.close()
	m._open_band()
	await _frames(10)
	check("out, and home's ground won't do", _words().contains("Go home") and not _words().contains("Found a village"), _words())
	await _shot("strike_out_home")
	var cart = w.structures.filter(func(st): return String(st.type) == "oxcart")[0]
	var at := Vector2i(int(land[0]), int(land[1]))
	w.structures.erase(cart)
	cart.pos = [at.x + 2, at.y + 1]
	w.structures.append(cart)
	w.index_structures(m.defs)
	var on: Array = load("res://sim/systems/settlers.gd").party(w, pc)
	for i in on.size():
		on[i].pos = at + Vector2i(i % 3, -(i / 3))
		on[i].action = null
	load("res://sim/systems/tiers.gd").update(w, m.defs)
	m.sheet.close()
	m._open_band()
	await _frames(10)
	check("out on new land", _words().contains("Found a village here"), _words())
	await _shot("strike_land")
	m._camp_rows().open_found(true)
	await _frames(10)
	await _shot("strike_name")
	m._camp_rows().edit.text = "Newcombe"
	m._camp_rows()._found()
	await _frames(90)
	check("founded", load("res://sim/systems/places.gd").label(w, load("res://sim/systems/places.gd").home_id(w, pc)) == "Newcombe", "not")
	await _shot("strike_founded")
	m._open_band()
	await _frames(10)
	check("a row for it", _words().contains("Strike out"), _words())
	await _shot("strike_band")
	m._camp_rows().open_settle()
	await _frames(10)
	check("what it takes", _words().contains("An oxcart") and _words().contains("Gather a band"), _words())
	await _shot("strike_page")
