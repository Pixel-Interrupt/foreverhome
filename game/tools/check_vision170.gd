extends SceneTree
## 1.7 (the designer's notes on the opening Visions, 2026-12-31): a village burning some three seconds into
## the first (npe_vision_fire_soon), the shield wall a caravan's, its camp behind it and its hurt seen to
## once the bandits are beaten (npe_vision_caravan), the explorer out in the snow, dressed for it
## (npe_vision_winter), Stonebarrow's smelter aglow (npe_vision_smelter), and the drystone walls of Oxlea
## ending in their posts (npe_vision_wall_ends). sim/systems/vision.gd. The scenes are run as the screen
## runs them: a frame at a time, sixty to the second, at Vision.rate_of's pace.
##   godot --headless --path game --script res://tools/check_vision170.gd [-- --only name]

const Defs := preload("res://sim/defs/defs.gd")
const Sim := preload("res://sim/sim.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Vision := preload("res://sim/systems/vision.gd")
const Arena := preload("res://sim/systems/arena.gd")
const Charring := preload("res://sim/systems/charring.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-31T00:00:00Z"
const FRAME := 1.0 / 60.0
const SEEDS := [7, 21]      # worlds the fight is looked at in: each world's bout is its own

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in ["the_village_burns_in_three_seconds", "the_wall_is_a_caravans_and_its_hurt_are_seen_to",
			"the_explorer_is_out_in_the_snow_dressed_for_it", "stonebarrows_smelter_glows", "oxleas_walls_end_in_posts"]:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func real(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC, true, {"pc": {"name": "Ashlin", "colour": "#3a6ea5", "hair": "2:1", "skin": 3}})
	w._defs = defs
	return w


func _of_type(w: World, type: String) -> Array:
	return w.structures.filter(func(s): return String(s.type) == type)


func _person(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## The scene run to its end as the screen runs it, `each` called with the seconds gone after every frame
## that moved the clock; until it says true. The seconds it took.
func _run(sc: Dictionary, each: Callable) -> float:
	var w: World = sc.world
	var t0: int = w.time
	var acc := 0.0
	var secs := 0.0
	while w.time < Vision.end_of(sc, t0) and secs < 300.0:
		secs += FRAME
		acc += FRAME * Vision.rate_of(sc, w.time, t0)
		var n := mini(int(acc / Sim.TICK), Vision.TICKS_A_FRAME)
		if n > 0:
			acc -= n * Sim.TICK
			Vision.advance(defs, sc, mini(n * Sim.TICK, Vision.end_of(sc, t0) - w.time))
			if each.call(secs):
				break
	return secs


func the_village_burns_in_three_seconds() -> String:
	var sc := Vision.build(defs, real(), "longships", UTC)
	var w: World = sc.world
	var already := w.structures.filter(func(s): return s.has("fire") and int(s.fire.c) == 1).size()
	if already > 0:
		return "a house is well alight before the scene opens"
	var first := [-1.0]
	var landed := [-1.0]
	var most := [0]
	var took := _run(sc, func(secs: float) -> bool:
		var n := w.structures.filter(func(s): return s.has("fire") and int(s.fire.c) == 1).size()
		most[0] = maxi(most[0], n)
		if n > 0 and first[0] < 0.0:
			first[0] = secs
		if landed[0] < 0.0 and not w.entity_ids().any(func(id): return w.entities[id].ai.has("raft")) \
				and _of_type(w, "longship").size() == 2 and _of_type(w, "longship").all(func(s): return int(s.pos[1]) > w.map.height / 2 - 4) and secs > 1.0:
			landed[0] = secs
		return false)
	print("  the first house catches at %.1f s, both longships over at %.1f s, %d houses alight at once, the scene %.0f s" % [first[0], landed[0], most[0], took])
	if first[0] < 2.0 or first[0] > 4.0:
		return "the first house catches at %.1f s, not about 3" % first[0]
	if landed[0] < 0.0 or landed[0] > 12.0:
		return "the longships aren't both across in the first 12 s (%.1f)" % landed[0]
	if most[0] < 2:
		return "only %d houses burn" % most[0]
	for s in w.structures:
		if s.has("fire") and not w.entities.has(int(s.fire.by)):
			return "a fire nobody set"
	return ""


func the_wall_is_a_caravans_and_its_hurt_are_seen_to() -> String:
	for sd in SEEDS:
		var sc := Vision.build(defs, real(sd), "shieldwall", UTC)
		var w: World = sc.world
		if _of_type(w, "tent").size() < 2:
			return "%d tents" % _of_type(w, "tent").size()
		var carts := _of_type(w, "oxcart")
		if carts.is_empty() or not carts.any(func(c): return w.entities.has(int(c.get("ox", -1)))):
			return "no oxcart with a cow in its shafts"
		var fires := _of_type(w, "campfire")
		if fires.is_empty() or float(fires[0].get("fuel", 0.0)) <= 0.0:
			return "no campfire burning"
		if String(w.arena.foe) != "band":
			return "they fight %s" % w.arena.foe
		var hurt_at_end := {}
		var over_secs := [-1.0]
		var seen_to := {}      # who was seen to after the fight -> [by, seconds after it]
		var secs := _run(sc, func(s: float) -> bool:
			if not sc.has("over_at"):
				return false
			if over_secs[0] < 0.0:
				over_secs[0] = s
				for id in w.arena.sides.you:
					var e = w.entities.get(int(id))
					if e != null and e.alive and (int(e.hp) < int(e.hp_max) or not e.injuries.is_empty()):
						hurt_at_end[int(id)] = "%d of %d HP, %d injuries" % [e.hp, e.hp_max, e.injuries.size()]
			for ev in w.events:
				if int(ev.t) < int(sc.over_at):
					continue
				if String(ev.kind) == "mended" and int(ev.data.hp) > 0 and not seen_to.has(int(ev.who[1])):
					seen_to[int(ev.who[1])] = [int(ev.who[0]), s - over_secs[0]]
				elif String(ev.kind) in ["treated", "dosed"] and ev.who.size() > 1 and not seen_to.has(int(ev.who[0])):
					seen_to[int(ev.who[0])] = [int(ev.who[1]), s - over_secs[0]]
			return false)
		print("  world %d: the fight %s in %.1f s, %d of the side hurt %s, %d seen to %s; %.0f s in all" % [sd, Arena.over(w, defs), over_secs[0],
				hurt_at_end.size(), hurt_at_end.values(), seen_to.size(), seen_to.values(), secs])
		if over_secs[0] < 0.0:
			return "world %d: the fight is never over" % sd
		if not Arena.over(w, defs) in ["won", "they_yielded", "quiet"]:
			return "world %d: the caravan %s" % [sd, Arena.over(w, defs)]
		if hurt_at_end.is_empty():
			return "world %d: nobody was hurt, so nobody is seen to" % sd
		if seen_to.is_empty():
			return "world %d: the hurt are left as they are" % sd
		for id in hurt_at_end:
			if not seen_to.has(id):
				return "world %d: %s is left hurt (%s)" % [sd, w.entities[id].name, hurt_at_end[id]]
	return ""


func the_explorer_is_out_in_the_snow_dressed_for_it() -> String:
	var sc := Vision.build(defs, real(), "explorer", UTC)
	var w: World = sc.world
	if Clock.season(w.time, defs.config.calendar) != "winter":
		return "it is %s" % Clock.season(w.time, defs.config.calendar)
	var e = _person(w, "Fenna")
	var dry := [0]
	_run(sc, func(_s: float) -> bool:
		if String(w.weather.get("sky", "")) != "snow":
			dry[0] += 1
		return false)
	if dry[0] > 0:
		return "it isn't snowing the whole while"
	var slots := {}
	for st in e.inventory:
		var slot := String(defs.get_def("items", String(st.item)).get("slot", ""))
		if slot != "":
			slots[slot] = String(st.item)
	for slot in ["cloak", "body", "head", "hands", "feet"]:
		if not slots.has(slot):
			return "nothing for the %s" % slot
	for id in defs.ids("needs"):
		if not Needs.stage(defs.get_def("needs", id), e.needs[id]).is_empty() and String(id) in ["warmth"]:
			return "%s is cold (%.0f)" % [e.name, e.needs[id]]
	var did := w.events.filter(func(ev): return ev.who.has(e.id)).map(func(ev): return String(ev.kind))
	if not "made" in did:
		return "the meat isn't cooked (%s)" % [did]
	return ""


func stonebarrows_smelter_glows() -> String:
	var sc := Vision.build(defs, real(), "smiths", UTC)
	var w: World = sc.world
	var all := _of_type(w, "smelter")
	if all.is_empty():
		return "no smelter"
	var s: Dictionary = all[0]
	var lit := [-1.0]
	var out := [0]
	_run(sc, func(secs: float) -> bool:
		if Charring.charring(s) and float(s.get("fuel", 0.0)) > 0.0:
			if lit[0] < 0.0:
				lit[0] = secs
		elif lit[0] >= 0.0:
			out[0] += 1
		return false)
	print("  the smelter glows from %.1f s" % lit[0])
	if lit[0] < 0.0 or lit[0] > 2.0:
		return "it doesn't glow as the scene opens (%.1f s)" % lit[0]
	return "" if out[0] == 0 else "it goes out"


func oxleas_walls_end_in_posts() -> String:
	var w: World = Vision.build(defs, real(), "herders", UTC).world
	var tiles := {}
	for s in _of_type(w, "stone_wall"):
		for x in 3:
			tiles[Vector2i(int(s.pos[0]) + x, int(s.pos[1]))] = true
	if tiles.is_empty():
		return "no drystone wall"
	var posts := {}
	for s in _of_type(w, "stone_turret"):
		posts[Vector2i(int(s.pos[0]), int(s.pos[1]))] = true
	for p in tiles:
		var end: bool = not tiles.has(p + Vector2i(1, 0)) or not tiles.has(p + Vector2i(-1, 0))
		if end and not posts.has(p):
			return "the wall ends bare at %s" % p
		if not end and posts.has(p):
			return "a post in the middle of the run at %s" % p
	return ""
