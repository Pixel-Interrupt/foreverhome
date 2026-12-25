extends SceneTree
## 0.50: what the day's sickness, mice and blight cost (systems/contagion.gd, vermin.gd,
## blight.gd), on the player's day-6132 world (63 alive) or a fresh one: each day's part timed over
## --days days, the world's clock moved a day between (nothing else run), with --sick people
## given a cough first so contagion has cases to work through.
##   godot --headless --path game --script res://tools/bench_plague050.gd -- [--world playtest|fresh] [--days 20] [--sick 6]

const Defs := preload("res://sim/defs/defs.gd")
const Clock := preload("res://sim/core/clock.gd")
const Walk := preload("res://tools/snap047_walk.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Args := preload("res://tools/args.gd")


func _initialize() -> void:
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var w = Walk.world(defs, String(args.get("world", "playtest")), 5)
	if w == null:
		print("no world (the export is missing?)")
		quit(1)
		return
	var days := int(args.get("days", "20"))
	var people: Array = w.living_people().filter(func(e): return e.kind == "person" and e.alive)
	var has_cough: bool = defs.has("diseases", "cough")
	for i in mini(int(args.get("sick", "6")), people.size()):
		if has_cough:
			Disease.fall_ill(w, defs, people[i * 7 % people.size()], "cough")
	var parts := {"Disease.day": func(): Disease.day(w, defs)}
	if ResourceLoader.exists("res://sim/systems/vermin.gd"):
		var Vermin = load("res://sim/systems/vermin.gd")
		parts["Vermin.day"] = func(): Vermin.day(w, defs)
		var Blight = load("res://sim/systems/blight.gd")
		parts["Blight.day"] = func(): Blight.day(w, defs)
		var Contagion = load("res://sim/systems/contagion.gd")
		parts["  of it, Contagion.day"] = func(): Contagion.day(w, defs, w.living_people().filter(func(e): return e.kind == "person" and e.alive))
		parts["    its context"] = func(): Contagion.context(w, defs, w.living_people().filter(func(e): return e.kind == "person" and e.alive))
		parts["    its choices"] = func(): Contagion._choices(w, defs, w.living_people().filter(func(e): return e.kind == "person" and e.alive), Contagion.context(w, defs, w.living_people().filter(func(e): return e.kind == "person" and e.alive)))
		parts["    a cough's exposure"] = func():
			var ppl: Array = w.living_people().filter(func(e): return e.kind == "person" and e.alive)
			Contagion.exposure(w, defs, ppl, "cough", Contagion.context(w, defs, ppl))
		parts["    a cough's chances"] = func():
			var ppl: Array = w.living_people().filter(func(e): return e.kind == "person" and e.alive)
			var ctx: Dictionary = Contagion.context(w, defs, ppl)
			for e in ppl:
				Contagion.chances(w, defs, e, "cough", ctx, {})
	if args.has("deep"):
		var C = load("res://sim/systems/contagion.gd")
		var ppl: Array = w.living_people().filter(func(e): return e.kind == "person" and e.alive)
		var P = load("res://sim/systems/places.gd")
		var L = load("res://sim/systems/livestock.gd")
		parts["deep members x people"] = func():
			for e in ppl:
				P.members(w, P.home_id(w, e))
		parts["deep shunning x people"] = func():
			for e in ppl:
				C.shunning(w, defs, e)
		parts["deep frailty x people"] = func():
			for e in ppl:
				C.frailty(w, defs, e)
		parts["deep hungry+cold x people"] = func():
			for e in ppl:
				Disease.is_hungry(defs, e)
				Disease.is_cold(w, defs, e)
		parts["deep owned x 4"] = func():
			for h in ["homestead", "brackenford", "eastmere", "hermitage"]:
				L.owned(w, h)
		parts["deep meetings"] = func(): C._meetings(w, defs)
	var tot := {}
	var worst := {}
	for d in days:
		w.time += Clock.DAY
		for k in parts:
			var t0 := Time.get_ticks_usec()
			parts[k].call()
			var dt := Time.get_ticks_usec() - t0
			tot[k] = int(tot.get(k, 0)) + dt
			worst[k] = maxi(int(worst.get(k, 0)), dt)
	print("world %s, %d alive, %d days" % [args.get("world", "playtest"), people.size(), days])
	for k in parts:
		print("BENCH %-24s mean %.2f ms, worst %.2f ms" % [k, int(tot[k]) / 1000.0 / days, int(worst[k]) / 1000.0])
	quit(0)
