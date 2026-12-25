extends SceneTree
## A long headless run with invariants checked every game hour (M5, slice criterion 6).
## The player character makes the round trip to Brackenford every few days, so people
## keep moving between the bubble and the settlement tier; their needs are kept met (the
## soak is about the world, not about them starving).
##   godot --headless --path game --script res://tools/soak.gd -- --days 100 --seed 3 \
##       --out /abs/dir [--export /abs/export.json] [--nights]
## (--nights, 0.46: at home the player sleeps each night through, so the bubble closing in
## while they sleep is soaked too.)
## Exit 0 and "SOAK OK" if every check passed; on a failure the world is saved in --out
## and the run stops, so it can be reproduced from there.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Export := preload("res://sim/save/export.gd")
const Args := preload("res://tools/args.gd")

const HOME := Vector2i(52, 131)
const VILLAGE := Vector2i(203, 123)


func _initialize() -> void:
	var args := Args.parse()
	var days := int(args.get("days", "100"))
	var out_dir: String = args.get("out", ProjectSettings.globalize_path("user://soak"))
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	var w := World.new()
	w.found(defs, int(args.get("seed", "1")), "2026-01-01T00:00:00Z")
	w.checks = true
	var pc := w.pc_entity()
	var t0 := Time.get_ticks_msec()
	var promotions := 0
	var events_seen := 0
	var nights := 0
	for day in days:
		# Days 0-1 at home, day 2 to the village, day 3 there, day 4 back: repeat.
		match day % 5:
			2:
				Commands.apply(w, defs, {"type": "walk_to", "x": VILLAGE.x, "y": VILLAGE.y})
			4:
				Commands.apply(w, defs, {"type": "walk_to", "x": HOME.x, "y": HOME.y})
		for h in 24:
			# 0.46 (--nights): at home the player sleeps the night through at 22:00 (the bubble
			# closes in while they do: systems/tiers.gd closed_in), and the day goes on from waking.
			var slept := false
			if args.has("nights") and h == 22 and day % 5 in [0, 1, 3]:
				pc.needs["rest"] = 40.0
				var why := Commands.apply(w, defs, {"type": "sleep"})
				slept = why == ""
				nights += 1 if slept else 0
			else:
				Sim.run(w, defs, Clock.HOUR)
			for n in defs.ids("needs"):
				pc.needs[n] = 100.0
			pc.health = 100.0
			var problems := Invariants.check(w, defs)
			for i in range(events_seen, w.events.size()):
				if w.events[i].kind == "invariant_failed":
					problems.append_array(w.events[i].data.problems)
			events_seen = w.events.size()
			if not problems.is_empty():
				print("INVARIANT FAILED on day %d, hour %d:\n  %s" % [day + 1, h, "\n  ".join(problems)])
				Store.new(out_dir).save(w, defs, "soak")
				print("world saved in %s" % out_dir)
				quit(1)
				return
			if slept:
				break   # (the next day from waking)
		if (day + 1) % 10 == 0 or day + 1 == days:
			var alive := 0
			var t2 := 0
			for id in w.entity_ids():
				var e = w.entities[id]
				if e.kind == "person" and e.alive:
					alive += 1
					if e.tier == 2:
						t2 += 1
			print("day %d: %d alive (%d in settlement tier), %d events, %.1f s" % [day + 1, alive, t2, w.events.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	# 0.39: what the storyteller sent (sim/systems/story.gd): kind, day, what came of it.
	var story: Dictionary = w.entities[w.homestead].ai.get("story", {})
	for row in story.get("log", []):
		print("story: day %d %s -> %s" % [Clock.day(int(row.t)) + 1, row.k, row.o if String(row.o) != "" else "(under way)"])
	print("story: %d incidents, budget %.1f, %d trouble of the world's own" % [story.get("log", []).size(), float(story.get("b", 0)) / 100.0, int(story.get("trouble", 0))])
	var deaths: Array = w.events.filter(func(e): return e.kind == "died")
	for ev in deaths:   # 0.39: who, when and of what (the storyteller's or the world's own)
		var who = w.entities.get(int(ev.who[0])) if not ev.who.is_empty() else null
		print("died: day %d %s (%s)" % [Clock.day(int(ev.t)) + 1, who.name if who != null else "someone forgotten", String(ev.data.get("cause", ""))])
	if args.has("nights"):
		print("nights slept: %d" % nights)
	print("SOAK OK: %d days in %.1f s (%.2f s a day); %d deaths; %d items in the ledger" % [days, (Time.get_ticks_msec() - t0) / 1000.0,
			(Time.get_ticks_msec() - t0) / 1000.0 / days, deaths.size(), w.ledger.size()])
	if args.has("export"):
		var f := FileAccess.open(args.export, FileAccess.WRITE)
		f.store_string(Export.text(w, defs, "soak"))
		f.close()
	quit(0)
