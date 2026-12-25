extends SceneTree
## 0.95: how long the Do sheet's tabs take to open, on a world (the designer's): each tab opened
## REPS times, the median printed, and every row's words written to --dump so a cache can be
## compared before and after.
##   godot --headless --path game --script res://tools/prof_do095.gd -- --world-dir /abs/dir --no-new-world [--dump /abs/file]

var m
var n := 0
var started := false
const REPS := 5


func _initialize() -> void:
	m = load("res://view/main.tscn").instantiate()
	root.add_child(m)


func _process(_d: float) -> bool:
	n += 1
	if n > 40000:
		print("timed out")
		quit(1)
	if m.world == null or m._booting or n < 5 or started:
		return false
	started = true
	_run()
	return false


func _rows() -> String:
	var out := []
	_walk(m.sheet, out)
	return "\n".join(out)


func _walk(node: Node, out: Array) -> void:
	if node is Button and node.visible:
		out.append("B " + node.text + " " + str(node.disabled))
	elif node is Label and node.visible:
		out.append("L " + node.text)
	for c in node.get_children():
		_walk(c, out)


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var dump := ""
	for i in args.size():
		if args[i] == "--dump" and i + 1 < args.size():
			dump = args[i + 1]
	var tabs := {"here": m._open_do, "craft": m._open_craft, "magic": m._open_magic, "build": m._open_build_list}
	var text := ""
	for t in ["here", "craft", "magic", "build"]:
		var times := []
		for r in REPS:
			var t0 := Time.get_ticks_usec()
			tabs[t].call()
			times.append((Time.get_ticks_usec() - t0) / 1000.0)
			await process_frame
		var rows := _rows()
		text += "== %s\n%s\n" % [t, rows]
		var first: float = times[0]
		times.sort()
		if "PT" in m: print("   parts ", m.PT); m.PT.clear()
		print("DO %s: first %.1f ms, median %.1f ms (%d lines)" % [t, first, times[REPS / 2], rows.count("\n") + 1])
		m.sheet.close() if m.sheet.has_method("close") else null
		await process_frame
	var Work = load("res://sim/systems/work.gd")
	var pc = m.world.pc_entity()
	var tp := {}
	var tc := {}
	for rep in 3:
		for pid in m.defs.listed("processes"):
			var a := Time.get_ticks_usec()
			var ok: bool = Work.placed(m.world, m.defs, pc, pid)
			var b := Time.get_ticks_usec()
			tp[pid] = int(tp.get(pid, 0)) + b - a
			if ok:
				Work.check(m.world, m.defs, pc, pid)
				tc[pid] = int(tc.get(pid, 0)) + Time.get_ticks_usec() - b
	var sp := tp.keys(); sp.sort_custom(func(x, y): return tp[x] > tp[y])
	var sc := tc.keys(); sc.sort_custom(func(x, y): return tc[x] > tc[y])
	var totp := 0; for k in tp: totp += tp[k]
	var totc := 0; for k in tc: totc += tc[k]
	print("placed total %.1f ms/rep: " % (totp / 3000.0), sp.slice(0, 8).map(func(k): return "%s %.2f" % [k, tp[k] / 3000.0]))
	print("check total %.1f ms/rep (%d): " % [totc / 3000.0, tc.size()], sc.slice(0, 10).map(func(k): return "%s %.2f" % [k, tc[k] / 3000.0]))
	if dump != "":
		var f := FileAccess.open(dump, FileAccess.WRITE)
		f.store_string(text)
	quit(0)
