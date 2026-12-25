extends SceneTree
## 0.46 (learning): how skills spread across a household over a skip. Every --every years it
## prints, per place, how many know each skill (have it at all / at USEFUL / at DEEP) and the
## best level, and how broad people are (skills at USEFUL each); at the end, how often each
## niche skill had a capable person (USEFUL or better) at a place, over every look.
##   godot --headless --path game --script res://tools/skill_census.gd -- --years 40 --seed 3 [--every 10]
##   ... -- --from /abs/export.json --years 10      (carry on from an exported world)

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Places := preload("res://sim/systems/places.gd")
const Args := preload("res://tools/args.gd")

const USEFUL := 5.0
const DEEP := 20.0
const NICHE := ["medicine", "smithing", "magic", "animal_handling", "crafting", "farming"]

var defs: Defs
var niche_seen := {}   # skill -> [looks with a capable person, looks]
var show_people := false   # --people: each person's skills, focus and aim


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("\n".join(defs.errors))
		quit(1)
		return
	var w := World.new()
	if args.has("from"):
		var r = load("res://sim/save/codec.gd").from_dict(JSON.parse_string(FileAccess.get_file_as_string(String(args.from))), defs)
		w = r.world
		w._defs = defs
	else:
		w.found(defs, int(args.get("seed", "3")), "2026-01-01T00:00:00Z")
	var years := int(args.get("years", "40"))
	show_people = args.has("people")
	var every := int(args.get("every", "10"))
	Skip.begin(w, defs)
	var per := Clock.year_days(defs.config.calendar)
	var t0 := Time.get_ticks_msec()
	if args.has("from"):
		_look(w, 0)
	for y in years:
		Chronicle.run_days(w, defs, per)
		if (y + 1) % every == 0 or y + 1 == years:
			_look(w, y + 1)
	print("NICHE (looks with someone at %d+ / looks, by place):" % int(USEFUL))
	for sk in NICHE:
		var s: Array = niche_seen.get(sk, [0, 0])
		print("  %-16s %d / %d" % [sk, s[0], s[1]])
	print("done in %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit(0)


func _look(w: World, year: int) -> void:
	var by_place := {}
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind != "person" or not e.alive or e.ai.has("trader"):
			continue
		var h := Places.home_id(w, e)
		if h == "":
			continue
		if not by_place.has(h):
			by_place[h] = []
		by_place[h].append(e)
	print("== year %d" % year)
	var places: Array = by_place.keys()
	places.sort()
	for h in places:
		var mem: Array = by_place[h]
		var parts := []
		for sk in defs.listed("skills"):
			var have := 0
			var useful := 0
			var deep := 0
			var best := 0.0
			for e in mem:
				if e.skills.has(sk):
					have += 1
					var lv := float(e.skills[sk])
					best = maxf(best, lv)
					if lv >= USEFUL:
						useful += 1
					if lv >= DEEP:
						deep += 1
			if have > 0:
				parts.append("%s %d/%d/%d^%d" % [sk.substr(0, 6), have, useful, deep, int(best)])
			if sk in NICHE:
				var s: Array = niche_seen.get(sk, [0, 0])
				niche_seen[sk] = [int(s[0]) + (1 if useful > 0 else 0), int(s[1]) + 1]
		var breadth := []
		for e in mem:
			var n := 0
			for sk in e.skills:
				if float(e.skills[sk]) >= USEFUL:
					n += 1
			breadth.append(n)
		breadth.sort()
		print("  %s (%d): breadth %s" % [h, mem.size(), breadth])
		print("    " + ", ".join(parts))
		if show_people:
			for e in mem:
				var sks := []
				for sk in defs.listed("skills"):
					if float(e.skills.get(sk, 0.0)) >= 1.0:
						sks.append("%s %d" % [sk.substr(0, 6), int(e.skills[sk])])
				print("      %s %s focus %s aim %s: %s" % [e.name, e.ai.get("traits", []), e.ai.get("focus", "-"), e.ai.get("aim", {}).get("skill", e.ai.get("aim", {}).get("id", "-")), ", ".join(sks)])
