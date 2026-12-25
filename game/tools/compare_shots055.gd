extends SceneTree
## 0.55: compares two folders of tools/shots055.gd's pictures, file by file: how many pixels
## differ. Prints SAME or DIFF per file, then "ALL SAME" or "DIFFER n".
##   godot --headless --path game --script res://tools/compare_shots055.gd -- --a /abs/dir --b /abs/dir

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var a := args[args.find("--a") + 1]
	var b := args[args.find("--b") + 1]
	var files := DirAccess.get_files_at(a)
	var bad := 0
	var n := 0
	for f in files:
		if not f.ends_with(".png"):
			continue
		n += 1
		var ia := Image.load_from_file(a.path_join(f))
		var ib := Image.load_from_file(b.path_join(f)) if FileAccess.file_exists(b.path_join(f)) else null
		if ib == null or ia.get_size() != ib.get_size():
			print("DIFF %s: missing or another size" % f)
			bad += 1
			continue
		var da := ia.get_data()
		var db := ib.get_data()
		if da == db:
			print("SAME " + f)
			continue
		var px := 0
		var step := 4 if ia.get_format() == Image.FORMAT_RGBA8 else 3
		for i in range(0, da.size(), step):
			if da[i] != db[i] or da[i + 1] != db[i + 1] or da[i + 2] != db[i + 2]:
				px += 1
		print("DIFF %s: %d pixels" % [f, px])
		bad += 1
	print(("ALL SAME (%d)" % n) if bad == 0 else "DIFFER %d of %d" % [bad, n])
	quit(0 if bad == 0 else 1)
