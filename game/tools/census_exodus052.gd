extends SceneTree
## 0.52: a census of exodus (sim/systems/exodus.gd) to tune with. A fresh world skipped (the day
## step, as a century skip runs it), a line every `--every` years: the living by place, how many
## groups left and where for (the city, a village founded, a place standing empty), people gone
## to the city, the places on the map, and the time taken. `--off` runs it without exodus (the
## before), so the two can be set side by side on one seed.
##   godot --headless --path game --script res://tools/census_exodus052.gd -- [--seed 5] [--years 100] [--every 10] [--off]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Exodus := preload("res://sim/systems/exodus.gd")
const Args := preload("res://tools/args.gd")


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	if args.has("off"):
		defs.config.exodus = {}
	var p_seed := int(args.get("seed", "5"))
	var years := int(args.get("years", "100"))
	var every := int(args.get("every", "10"))
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	Skip.begin(w, defs)
	var yd := Clock.year_days(defs.config.calendar)
	var t0 := Time.get_ticks_msec()
	# (a lambda captures locals by value: what it must keep goes in `tally`)
	var tally := {"seen": 0, "city": 0, "found": 0, "empty": 0, "to_city": 0, "most": {}, "huts": 0, "failed": 0, "gave_up": 0, "hut_days": 0, "born": 0, "joined": 0, "ev_seen": 0}
	print("census_exodus052 seed %d, %d years%s" % [p_seed, years, " (exodus off)" if args.has("off") else ""])
	Chronicle.run_days(w, defs, years * yd, func(d):
		var j: int = w.events.size() - 1   # (the day's events, newest first: the log is purged now and then)
		while j >= 0 and int(w.events[j].t) > int(tally.ev_seen):
			var k := String(w.events[j].kind)
			if k == "born":
				tally.born += 1
			elif k == "joined" or (k == "settled" and bool(w.events[j].data.get("empty", false))):
				tally.joined += 1
			j -= 1
		tally.ev_seen = w.time
		for i in range(int(tally.seen), w.homestead_history.size()):
			var ev: Dictionary = w.homestead_history[i]
			if ev.kind == "founded_home":   # 0.53: a founding's first hut stood
				tally.huts += 1
				tally.hut_days += int(ev.data.get("days", 0))
				continue
			if ev.kind == "founding_failed":
				tally.failed += 1
				if String(ev.data.get("why", "")) == "gave_up":
					tally.gave_up += 1
				continue
			if ev.kind != "exodus":
				continue
			var to := String(ev.data.get("to", ""))
			if to == Exodus.CITY:
				tally.city += 1
				tally.to_city += (ev.data.get("names", []) as Array).size() + (ev.data.get("children", []) as Array).size()
			elif bool(ev.data.get("founded", false)):
				tally.found += 1
			else:
				tally.empty += 1
		tally.seen = w.homestead_history.size()
		var by := _by_place(w)
		for k in by:
			tally.most[k] = maxi(int(tally.most.get(k, 0)), int(by[k]))
		if (d + 1) % (every * yd) == 0:
			var alive := 0
			for k in by:
				alive += int(by[k])
			print("year %3d: %3d alive %s; groups out: city %d (%d people), founded %d (huts built %d, %.0f days on average; given up %d, of them %d gave up, the rest died out or left), settled empty %d; births %d, arrivals %d; %d places; %d s" % [
				(d + 1) / yd, alive, _names(w, by), tally.city, tally.to_city, tally.found, tally.huts, float(tally.hut_days) / maxf(1.0, float(tally.huts)),
				tally.failed, tally.gave_up, tally.empty, tally.born, tally.joined, w.map.places.size(), (Time.get_ticks_msec() - t0) / 1000]))
	print("most at once: %s" % _names(w, tally.most))
	quit(0)


func _by_place(w) -> Dictionary:
	var by := {}
	for e in w.living_people():
		if e.kind == "person" and e.alive and not e.ai.has("trader"):
			var h := Places.home_id(w, e)
			if h != "" and not Places.is_group_home(h):
				by[h] = int(by.get(h, 0)) + 1
			elif h != "":
				by["bands"] = int(by.get("bands", 0)) + 1
	return by


func _names(w, by: Dictionary) -> String:
	var bits := PackedStringArray()
	for k in by:
		bits.append("%s %d" % [Places.label(w, String(k)) if k != "bands" else "bands", int(by[k])])
	return "{" + ", ".join(bits) + "}"
