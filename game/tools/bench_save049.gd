extends SceneTree
## 0.49 (the phone's save hitch): what an autosave's snapshot costs the main thread on
## the player's world (as bench_snap047 loads it) or a fresh one: the whole snapshot
## (Codec.to_dict, as 0.48 took it in one frame) and the sliced one (sim/save/snapshot.gd, as
## the screen takes it while time stands still): its slices at a budget, the worst slice and the
## unit that made it. Tools only.
##   godot --headless --path game --script res://tools/bench_save049.gd -- [--world playtest|fresh] [--reps 5] [--budget 3000]

const Defs := preload("res://sim/defs/defs.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Args := preload("res://tools/args.gd")
const Codec := preload("res://sim/save/codec.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var w = Walk.world(defs, String(args.get("world", "playtest")))
	if w == null:
		print("no world")
		quit(1)
		return
	var reps := int(args.get("reps", "5"))
	var budget := int(args.get("budget", "3000"))
	print("%d entities, %d structures, %d opinions, %d bonds, %d events" % [w.entities.size(), w.structures.size(), w.opinions.size(), w.bonds.size(), w.events.size()])
	var whole := 0
	for r in reps:
		var t := Time.get_ticks_usec()
		Codec.to_dict(w, defs, "x", true)
		whole += Time.get_ticks_usec() - t
	print("WHOLE snapshot (Codec.to_dict, one frame): %.1f ms" % (whole / 1000.0 / reps))
	if not ResourceLoader.exists("res://sim/save/snapshot.gd"):
		quit(0)
		return
	var Snapshot = load("res://sim/save/snapshot.gd")
	var tot := 0
	var worst := 0
	var worst_at := ""
	var n := 0
	for r in reps:
		var t := Time.get_ticks_usec()
		var sn = Snapshot.new(w, defs, "x")
		tot += Time.get_ticks_usec() - t
		n += 1
		var done := false
		while not done:
			var at := "stage %d, unit %d" % [sn.stage, sn.i]
			t = Time.get_ticks_usec()
			done = sn.step(budget)
			var dt := Time.get_ticks_usec() - t
			tot += dt
			n += 1
			if dt > worst:
				worst = dt
				worst_at = at
	print("SLICED at %d us: %.1f ms in all, %.1f slices, the worst %.1f ms (from %s)" % [budget, tot / 1000.0 / reps, float(n) / reps, worst / 1000.0, worst_at])
	quit(0)
