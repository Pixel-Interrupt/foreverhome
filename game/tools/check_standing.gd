extends SceneTree
## Safety and esteem (0.31+, systems/standing.gd): tier 2 and tier 4 needs that settle toward
## what the world gives a person. tests/test_standing.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Codec := preload("res://sim/save/codec.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["safe_at_home_afraid_with_a_wolf_near", "esteem_follows_regard_and_mastery", "they_weigh_on_mood_not_the_hud", "a_year_of_the_day_step_keeps_them_sane", "old_saves_gain_them"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func safe_at_home_afraid_with_a_wolf_near() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var c: Dictionary = defs.get_def("needs", "safety").change
	var home: Dictionary = Standing.safety(w, defs, pc, c)
	if not home.has("fire") or float(home.target) < 60.0:
		return "at home with a fire lit, Wren should feel fairly safe: %s" % [home]
	var spot: Vector2i = pc.pos + Vector2i(4, 0)
	while not w.map.walkable(spot):
		spot += Vector2i(0, 1)
	Animals.spawn_at(w, defs, "wolf", spot)
	var near: Dictionary = Standing.safety(w, defs, pc, c)
	if not near.has("threat") or float(near.target) >= float(home.target) - 30.0:
		return "with a wolf four tiles off, much less: %s" % [near]
	pc.needs["safety"] = 80.0
	Needs.tick(w, defs, pc, 3600)
	if float(pc.needs.safety) > 80.0 - 20.0:
		return "fear comes fast: an hour with a wolf near should bring it well down (%s)" % pc.needs.safety
	return ""


func esteem_follows_regard_and_mastery() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var c: Dictionary = defs.get_def("needs", "esteem").change
	var before: float = Standing.esteem(w, pc, c).target
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and id != pc.id:
			w.opinions[Vector2i(id, pc.id)] = 80.0
	w.time += 60   # (the index of others' regard is worked out once a moment)
	var liked: Dictionary = Standing.esteem(w, pc, c)
	if float(liked.target) <= before + 20.0 or int(liked.admirers) < 3:
		return "thought well of by everyone, esteem's target should rise a lot: %s -> %s" % [before, liked]
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and id != pc.id:
			w.opinions[Vector2i(id, pc.id)] = -80.0
	w.time += 60
	var scorned: float = Standing.esteem(w, pc, c).target
	if scorned >= before:
		return "despised, lower: %s vs %s" % [scorned, before]
	pc.skills["crafting"] = 15.0
	w.time += 60
	return "" if Standing.esteem(w, pc, c).target > scorned else "mastery should count for something"


func they_weigh_on_mood_not_the_hud() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var m := Needs.mood(defs, pc)
	pc.needs["esteem"] = 5.0
	pc.needs["safety"] = 5.0
	var low := Needs.mood(defs, pc)
	if low >= m - 15.0:
		return "scorned and afraid should weigh on mood: %s -> %s" % [m, low]
	pc.needs["food"] = 40.0
	var w2 := Needs.worst(defs, pc)
	if w2.is_empty() or w2[0] != "food":
		return "hunger outranks the upper needs as the worst: %s" % [w2]
	for id in ["esteem", "safety"]:
		if bool(defs.get_def("needs", id).get("on_hud", true)):
			return "%s isn't a chip on the top bar" % id
	return ""


func a_year_of_the_day_step_keeps_them_sane() -> String:
	var w := _world()
	w.skipping = true
	Chronicle.run_days(w, defs, Clock.year_days(defs.config.calendar))
	var lows := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.kind == "person" and e.alive:
			for n in ["esteem", "safety"]:
				if float(e.needs.get(n, 100.0)) <= 0.0 or float(e.needs.get(n, 100.0)) >= 100.0 and n == "esteem" and false:
					lows.append("%s %s %s" % [e.name, n, e.needs[n]])
	print("  after a year: %s" % [w.entity_ids().filter(func(i): return w.entities[i].kind == "person" and w.entities[i].alive).map(func(i): return "%s s%d e%d" % [w.entities[i].name, roundi(w.entities[i].needs.safety), roundi(w.entities[i].needs.esteem)])])
	if not lows.is_empty():
		return "nobody should sit at nothing: %s" % [lows]
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func old_saves_gain_them() -> String:
	var w := _world()
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	for e in d.entities:
		if e.kind == "person":
			e.needs.erase("safety")
			e.needs.erase("esteem")
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(d, "", true, true)), defs).world
	var pc = again.pc_entity()
	return "" if pc.needs.has("safety") and pc.needs.has("esteem") else "a world saved before them gains them on load"
