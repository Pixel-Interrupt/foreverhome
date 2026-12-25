extends SceneTree
## 0.59: what a world's people are known for (sim/systems/repute.gd), read from a world file, and
## then day by day: the player's names and where they're known, the strongest names of anyone,
## hearsay regard set, and what reputation costs a day.
##   godot --headless --path game --script res://tools/repute059_days.gd -- --world /abs/world8.json [--days 3] [--off]
## --off: the same days with reputation switched off (the cost compare).

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Store := preload("res://sim/save/store.gd")
const Places := preload("res://sim/systems/places.gd")
const Repute := preload("res://sim/systems/repute.gd")
const ReputeText := preload("res://view/repute_text.gd")
const News := preload("res://sim/systems/news.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Args := preload("res://tools/args.gd")
const Prof := preload("res://sim/core/prof.gd")

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	var path := String(args.get("world", ""))
	var days := int(args.get("days", 2))
	var off := Array(OS.get_cmdline_user_args()).has("--off")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Lazy.warm()
	if off:
		defs.config.erase("repute")
	var t0 := Time.get_ticks_usec()
	var r := Store.read_world_file(path, defs)
	var w: World = r.world
	if w == null:
		print("can't read ", path)
		quit(1)
		return
	w._defs = defs
	print("loaded in %d ms (the log read for names: %s)" % [(Time.get_ticks_usec() - t0) / 1000, "off" if off else "on"])
	_report(w)
	Prof.on = Array(OS.get_cmdline_user_args()).has("--prof")
	for d in days:
		var pc = w.pc_entity()
		var t := Time.get_ticks_usec()
		var hours_us := []
		for h in 24:
			for n in ["food", "water", "warmth", "rest"]:
				pc.needs[n] = 100.0
			var th := Time.get_ticks_usec()
			Sim.run(w, defs, Clock.HOUR)
			hours_us.append(Time.get_ticks_usec() - th)
		print("day %d: %d ms for 24 h (worst hour %d ms)" % [Clock.day(w.time), (Time.get_ticks_usec() - t) / 1000, hours_us.max() / 1000])
		if Prof.on:
			for k in Prof.acc.keys():
				if String(k).begins_with("repute"):
					print("  P %-24s %8.1f ms %7d calls %7.1f us" % [k, int(Prof.acc[k]) / 1000.0, int(Prof.calls[k]), float(Prof.acc[k]) / maxi(1, int(Prof.calls[k]))])
			Prof.acc.clear()
			Prof.calls.clear()
		_report(w)
	quit(0)


func _report(w: World) -> void:
	if Repute.cfg(defs).is_empty():
		return
	var pc = w.pc_entity()
	print("  %s's names:" % pc.name)
	for k in Repute.kinds(defs):
		var n := Repute.strength(w, defs, pc, k)
		if n > 0.0:
			print("    %s %.1f" % [k, n])
	for line in ReputeText.known_lines(w, defs, pc):
		print("    · %s" % line[0])
	var named := 0
	var pieces := 0
	var hs := 0
	var tops := []
	for e in w.living_people():
		if e.ai.has(Repute.DEEDS):
			named += 1
			for k in e.ai[Repute.DEEDS]:
				var n := Repute.strength(w, defs, e, k)
				if n >= 20.0 and e.id != w.pc:
					tops.append("%s %s %d" % [e.name, k, roundi(n)])
		hs += e.ai.get(Repute.HS, {}).size()
		for it in e.ai.get("news", []):
			if String(it.k) == "repute":
				pieces += 1
	print("  people with a name %d, names carried %d, known by hearsay %d" % [named, pieces, hs])
	tops.sort()
	print("  others known (20+): %s" % ", ".join(PackedStringArray(tops.slice(0, 14))))
	for p in w.map.places:
		var pid := String(p.id)
		if not w.place_ids.has(pid) or pid == Places.home_id(w, pc):
			continue
		var lines := ReputeText.place_lines(w, defs, pid, pc)
		if lines.is_empty():
			continue
		var ms := Places.members(w, pid)
		var avg := 0.0
		for o in ms:
			avg += Lazy.l("res://sim/systems/social.gd").opinion(w, o.id, pc.id)
		print("  %s (%d people, mean regard of %s %.1f): %s" % [pid, ms.size(), pc.name, avg / maxf(1, ms.size()), " ".join(PackedStringArray(lines.map(func(x): return String(x[0]))))])
