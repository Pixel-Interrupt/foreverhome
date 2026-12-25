extends SceneTree
## 0.54: a census of themed villages (sim/systems/bent.gd) to tune with. A fresh world skipped
## (the day step, as a century skip runs it), a line every `--every` years: each village's people,
## its two strongest themes (with their shares), its mean fit (how well its people share its ways),
## who heads it; and over the stretch: groups that left for not sharing a village's ways (and
## where to), casters driven out, stretches of woods grubbed out, the time taken. `--off` runs it
## without themes (the before) on the same seed.
##   godot --headless --path game --script res://tools/census_themes054.gd -- [--seed 7] [--years 100] [--every 10] [--off]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Args := preload("res://tools/args.gd")


func _initialize() -> void:
	var args := Args.parse()
	var defs := Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	if args.has("off"):
		defs.config.themes = {}
	var p_seed := int(args.get("seed", "7"))
	var years := int(args.get("years", "100"))
	var every := int(args.get("every", "10"))
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	Skip.begin(w, defs)
	var yd := Clock.year_days(defs.config.calendar)
	var t0 := Time.get_ticks_msec()
	var tally := {"ev_seen": 0, "view": 0, "view_join": 0, "view_found": 0, "view_empty": 0, "view_city": 0, "exodus": 0,
			"told": 0, "driven": 0, "moved_view": 0, "cleared": 0, "aims": {}, "distinct": 0, "said": {}, "eased": 0}
	print("census_themes054 seed %d, %d years%s" % [p_seed, years, " (themes off)" if args.has("off") else ""])
	Chronicle.run_days(w, defs, years * yd, func(d):
		var j: int = w.events.size() - 1
		while j >= 0 and int(w.events[j].t) > int(tally.ev_seen):
			var ev: Dictionary = w.events[j]
			match String(ev.kind):
				"exodus":
					tally.exodus += 1
					if String(ev.data.get("why", "")) == "view":
						tally.view += 1
						if bool(ev.data.get("joined", false)):
							tally.view_join += 1
						elif bool(ev.data.get("founded", false)):
							tally.view_found += 1
						elif bool(ev.data.get("empty", false)):
							tally.view_empty += 1
						else:
							tally.view_city += 1
				"told_to_leave":
					tally.told += 1
				"driven_out":
					tally.driven += 1
				"moved":
					if String(ev.data.get("why", "")) == "view":
						tally.moved_view += 1
				"grumble_eased":
					tally.eased += 1
				"goal_set":
					var g := String(ev.data.get("goal", ""))
					tally.aims[g] = int(tally.aims.get(g, 0)) + 1
			j -= 1
		tally.ev_seen = w.time
		if (d + 1) % (every * yd) == 0:
			var alive := 0
			var lines := PackedStringArray()
			var tops := {}
			for p in w.map.places:
				var pid := String(p.id)
				var people := Bent._people(w, pid)
				alive += people.size()
				if people.is_empty():
					continue
				var sh := Bent.shares(w, pid)
				var rows := []
				for th in sh:
					rows.append([float(sh[th]), th])
				rows.sort_custom(func(a, b): return a[0] > b[0])
				var fit := 0.0
				for e in people:
					fit += Bent.fit_home(e)
				fit /= float(people.size())
				var top := PackedStringArray()
				for r in rows.slice(0, 2):
					top.append("%s %.2f" % [r[1], r[0]])
				if not rows.is_empty() and float(rows[0][0]) * float(Bent.ids(defs).size()) - 1.0 >= 0.5:
					tops[rows[0][1]] = true
				var lfit := 0.0
				for e in people:
					lfit += Bent.land_fit(e)
				lfit /= float(people.size())
				var ms := Bent.main_sayings(w, pid)
				var said := ""
				if ms.has("g"):
					said += " grumble %d %s" % [int(ms.gn), Bent.said_words(defs, "g", String(ms.g), 1)]
				if ms.has("c"):
					said += " content %d %s" % [int(ms.cn), Bent.said_words(defs, "c", String(ms.c), 1)]
				for e in people:
					var s: Dictionary = e.ai.get(Bent.SAY, {})
					for kind in ["g", "c"]:
						if s.has(kind):
							var k: String = kind + ":" + String(s[kind])
							tally.said[k] = int(tally.said.get(k, 0)) + 1
				lines.append("%s %d [%s] fit %+.2f land %+.2f%s" % [Places.label(w, pid), people.size(), ", ".join(top), fit, lfit, said])
			print("year %3d: %3d alive; %d distinct leading themes; %s" % [(d + 1) / yd, alive, tops.size(), "; ".join(lines)])
			print("          groups out %d (for its ways %d: joined %d, founded %d, empty %d, city %d); moved for its ways %d; told to leave %d, driven out %d; woods grubbed out %d; %d s" % [
				tally.exodus, tally.view, tally.view_join, tally.view_found, tally.view_empty, tally.view_city, tally.moved_view, tally.told, tally.driven,
				_cleared(w, defs), (Time.get_ticks_msec() - t0) / 1000]))
	print("aims taken up: %s" % [tally.aims])
	var rows := []
	for k in tally.said:
		rows.append([int(tally.said[k]), String(k)])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	print("said, summed over the decade lines (person-decades): %s" % ", ".join(PackedStringArray(rows.slice(0, 16).map(func(r): return "%s %d" % [r[1], r[0]]))))
	quit(0)


func _cleared(w, defs) -> int:
	var hs = w.entities.get(w.homestead)
	var n := 0
	for s in hs.ai.get("worked", []) if hs != null else []:
		if String(s).ends_with(",grass"):
			n += 1
	return n
