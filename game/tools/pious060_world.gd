extends SceneTree
## 0.60: a world file's villages and their bents, and what faith would do there: each village's
## bent as saved, then after `--days` days of bents worked out afresh (with the pious theme), its
## people's lean to faith, how many would come to a day of prayer, whether it would raise a shrine (0.87: was a chapel);
## and the cost of the day of prayer (`Worship.minute` through every place's window, live).
##   godot --headless --path game --script res://tools/pious060_world.gd -- --world /abs/world9.json [--days 30]

const Defs := preload("res://sim/defs/defs.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Worship := preload("res://sim/systems/worship.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var w = Store.read_world_file(String(args.world), defs).world
	w._defs = defs
	print("%s: day %d, %d themes" % [String(args.world).get_file(), Clock.day(w.time), Bent.ids(defs).size()])
	for p in w.map.places:
		var pid := String(p.id)
		var people: Array = Bent._people(w, pid)
		if people.is_empty():
			continue
		print("  %-12s %2d  as saved: %s" % [Places.label(w, pid), people.size(), _mix(Bent.shares(w, pid))])
	var days := int(args.get("days", "30"))
	for d in days:
		w.time += Clock.DAY
		Bent.day(w, defs)
	print("after %d days of bents worked afresh (views, heads, drift):" % days)
	for p in w.map.places:
		var pid := String(p.id)
		var people: Array = Bent._people(w, pid)
		if people.is_empty():
			continue
		var lean := 0.0
		var come := 0.0
		var devout := 0
		for e in people:
			lean += Worship.lean(defs, e)
			come += Worship.chance(w, defs, e, pid)
			if "devout" in e.ai.get("traits", []):
				devout += 1
		var want := Bent.building_want(w, defs, pid, people, {}, {})
		print("  %-12s %2d  %s; faith %.3f (strength %.2f); %d devout; lean %.2f a head; %.1f of %d would come a week%s" % [Places.label(w, pid), people.size(),
				_mix(Bent.shares(w, pid)), float(Bent.shares(w, pid).get("pious", 0.0)), Bent.strength(w, defs, pid, "pious"), devout,
				lean / float(people.size()), come, people.size(), (" (wants a %s)" % String(want.type)) if not want.is_empty() else ""])
	# the cost: every place's window on its day, live
	var worst := 0
	var total := 0
	var n := 0
	for p in w.map.places:
		var pid := String(p.id)
		var t0: int = w.time
		while not Worship.is_day(w, defs, pid):
			w.time += Clock.DAY
		w.time = Clock.day(w.time) * Clock.DAY + int(Worship.cfg(defs).from_hour) * 3600
		for m in int(Worship.cfg(defs).spread_minutes) + int(Worship.cfg(defs).minutes) + 2:
			var u := Time.get_ticks_usec()
			Worship.minute(w, defs)
			var dt := Time.get_ticks_usec() - u
			worst = maxi(worst, dt)
			total += dt
			n += 1
			w.time += 60
		w.time = t0
	print("Worship.minute through every place's window: mean %.0f us, worst %.2f ms (%d minutes); %d gatherings kept" % [float(total) / maxf(1.0, n), worst / 1000.0, n,
			w.events.filter(func(ev): return String(ev.kind) == "worshipped").size()])
	quit(0)


func _mix(sh: Dictionary) -> String:
	var rows := []
	for th in sh:
		rows.append([float(sh[th]), th])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	return ", ".join(PackedStringArray(rows.slice(0, 3).map(func(r): return "%s %.2f" % [r[1], r[0]])))
