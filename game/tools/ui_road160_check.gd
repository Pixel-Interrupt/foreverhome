extends SceneTree
## 1.6 (the road) on the real screen: `--what hire` the trading band's sheet has the mercenaries it could hire, and one
## is hired; `--what guard` a village asks the player to guard its load; `--what waylay` robbers ask for what they carry.
## The worlds are check_escort160's and check_waylay160's (`--save`).
##   godot --headless --path game --fixed-fps 60 --script res://tools/ui_road160_check.gd -- --world-dir DIR --no-new-world --what W [--shots DIR]

const Escort := preload("res://sim/systems/escort.gd")

var m
var n := 0
var failed := 0
var started := false
var shots := ""
var what := "hire"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--shots"):
		shots = args[args.find("--shots") + 1]
		DirAccess.make_dir_recursive_absolute(shots)
	what = args[args.find("--what") + 1] if args.has("--what") else "hire"
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func check(name: String, ok: bool, why := "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if ok else ": " + why))
	failed += 0 if ok else 1


func _process(_d: float) -> bool:
	n += 1
	if n > 20000:
		print("FAIL timed out")
		quit(1)
	if m.world == null or m._booting or n < 5 or started:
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


## What is cut short on the rows' own names ("Hand it …").
func _cut() -> Array:
	return m.sheet.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree() and l.has_meta("words") and l.size.x + 1.0 < l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x).map(func(l): return l.text)


func _run() -> void:
	await _frames(20)
	if what == "hire":
		if m.world.made_kinds.is_empty():   # (the atlas a real game keeps beside the save has them)
			for p in m.world.map.places:
				if String(p.id) == "hruzdakk":
					m.world.made_kinds["hruzdakk"] = Escort.KIND
		m._open_band()
		await _frames(10)
		var rows := Escort.for_hire(m.world, m.defs)
		check("somebody for hire", not rows.is_empty())
		check("on the sheet", _words().contains("Hire %s" % rows[0].m.name), _words())
		check("its names whole", _cut().is_empty(), str(_cut()))
		await _shot("hire")
		check("hired", m._command({"type": "hire_guard", "of": rows[0].m.id}))
		m._open_band()
		await _frames(10)
		check("...and of the band", _words().contains(rows[0].m.name) and not _words().contains("Hire %s" % rows[0].m.name), _words())
		await _shot("hired")
	else:
		m._open_petition()
		await _frames(10)
		check("the card", _words().contains("robbed on that road" if what == "guard" else "Leave the load"), _words())
		check("its names whole", _cut().is_empty(), str(_cut()))
		await _shot(what)
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)
