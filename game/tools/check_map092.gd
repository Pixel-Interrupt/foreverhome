extends SceneTree
## 0.92 (map092): every made map has its core teachers (a skill only a teacher opens, and the
## plan of the building its work wants: Mapgen.core_needs) and one village reasonably well off
## of five or six people that lives through its first year; wolf packs move as a pack.
## tests/test_map092.py.
##   godot --headless --path game --script res://tools/check_map092.gd -- [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Mapgen := preload("res://sim/systems/mapgen.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Places := preload("res://sim/systems/places.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Args := preload("res://tools/args.gd")

const SEEDS := [1, 2, 3, 5, 8, 13]
const PER_DAY := 12.5   # a head's nutrition a day (Priorities._per_day)

var defs: Defs


func _initialize() -> void:
	var args := Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := String(args.get("only", ""))
	for name in ["the_core_is_worked_out_from_the_data", "every_made_map_has_its_teachers", "a_far_land_has_its_teachers_too",
			"the_hand_made_maps_have_them_already", "every_made_map_has_a_village_well_off",
			"the_village_well_off_lives_through_its_first_year", "wolves_keep_together_as_a_pack",
			"a_pack_still_hunts"]:
		if only != "" and name != only:
			continue
		var t := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + "  (%.1f s)" % ((Time.get_ticks_msec() - t) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## What a map's people (its meta) can teach of the core.
func _taught(meta: Dictionary) -> Dictionary:
	var had := {}
	for p in meta.people:
		for s in p.get("skills", {}):
			if int(p.skills[s]) >= Mapgen.Gen.CORE_LEVEL:
				had["skill:" + String(s)] = String(p.name)
		for pn in p.get("plans", []):
			had["plan:" + String(pn)] = String(p.name)
	return had


func _missing(meta: Dictionary) -> Array:
	var had := _taught(meta)
	var miss := []
	for key in Mapgen.core_needs(defs):
		if not had.has(key):
			miss.append(key)
	return miss


func the_core_is_worked_out_from_the_data() -> String:
	var core: Array = Mapgen.core_needs(defs)
	for want in ["skill:smithing", "skill:medicine", "skill:magic", "plan:forge"]:
		if not core.has(want):
			return "the core should hold %s (%s)" % [want, core]
	if core.has("plan:infirmary") or core.has("plan:stone_house"):
		return "a station a campfire gives isn't a core plan (%s)" % [core]
	print("  core: %s" % [core])
	return ""


func every_made_map_has_its_teachers() -> String:
	for sd in SEEDS:
		Mapgen._made = {}
		var src: Dictionary = Mapgen.make(defs, sd)
		var miss := _missing(src.meta)
		if not miss.is_empty():
			return "seed %d: nobody teaches %s" % [sd, miss]
		var smiths := 0
		for k in src.get("kinds", {}).values():
			if String(k) == "smiths":
				smiths += 1
		print("  seed %d: kinds %s" % [sd, src.get("kinds", {}).values()])
	return ""


## A far land (Atlas.build's way: the summary's villages as wishes), none of them smiths.
func a_far_land_has_its_teachers_too() -> String:
	var wishes := []
	for i in 10:
		wishes.append({"name": "Wishton %d" % i, "kind": "fishers", "folk": 2, "food": 1.0})
	for sd in [21, 34]:
		Mapgen._made = {}
		var src: Dictionary = Mapgen.make(defs, sd, wishes)
		var miss := _missing(src.meta)
		if not miss.is_empty():
			return "far land %d: nobody teaches %s" % [sd, miss]
		var labels := []
		for pl in src.meta.places:
			labels.append(String(pl.label))
		for i in 10:
			if not labels.has("Wishton %d" % i):
				return "far land %d: a promised village went missing (%s)" % [sd, labels]
		if not src.kinds.values().has("smiths"):
			return "far land %d: no village turned to smithing" % sd
	return ""


func the_hand_made_maps_have_them_already() -> String:
	for m in ["slice_region", "grown_region"]:
		var meta: Dictionary = defs.maps[m].meta
		var miss := _missing(meta)
		if not miss.is_empty():
			return "%s: nobody teaches %s" % [m, miss]
	return ""


## The places of a world with their people and how well off they are.
func _villages(w: World) -> Array:
	var res := []
	for pl in w.map.places:
		var pr: Dictionary = Prosperity.of(w, defs, String(pl.id))
		res.append({"id": String(pl.id), "people": int(pr.people), "band": int(pr.band), "per_head": float(pr.per_head),
				"food": snappedf(float(Places.food_days(w, defs, String(pl.id), PER_DAY).days), 0.1)})
	return res


func _well_off(w: World) -> Dictionary:
	for v in _villages(w):
		if int(v.people) >= 5 and int(v.people) <= 6 and int(v.band) >= 2:
			return v
	return {}


func every_made_map_has_a_village_well_off() -> String:
	for sd in [3, 7, 11]:
		Mapgen._made = {}
		var w := World.new()
		w.found(defs, sd, "2026-12-16T00:00:00Z", true, {"map": "made"})
		var v := _well_off(w)
		print("  seed %d: %s" % [sd, _villages(w)])
		if v.is_empty():
			return "seed %d: no village of 5-6 people comfortable or better" % sd
		var p := Invariants.check(w, defs)
		if not p.is_empty():
			return "seed %d founded: %s" % [sd, p]
	return ""


func the_village_well_off_lives_through_its_first_year() -> String:
	for sd in [3, 7]:
		Mapgen._made = {}
		var w := World.new()
		w.found(defs, sd, "2026-12-16T00:00:00Z", true, {"map": "made"})
		var v := _well_off(w)
		if v.is_empty():
			return "seed %d: none to follow" % sd
		var folk: Array = Places.members(w, String(v.id))
		Skip.begin(w, defs)
		Skip.run(w, defs, Clock.year_days(defs.config.calendar))
		var after: Dictionary = Prosperity.of(w, defs, String(v.id))
		var food: float = float(Places.food_days(w, defs, String(v.id), PER_DAY).days)
		print("  seed %d: %s %d people, band %d at the start; a year on %d people, band %d, %.0f days of food a head" % [
				sd, v.id, v.people, v.band, after.people, after.band, food])
		if int(after.people) < 4:
			return "seed %d: %s fell to %d people in its first year" % [sd, v.id, after.people]
		var starved := 0
		for e in folk:
			if not e.alive and String(e.cause) == "food":
				starved += 1
		if starved > 0:
			return "seed %d: %d of %s starved in its first year" % [sd, starved, v.id]
		if food < 1.0:
			return "seed %d: %s has nothing laid by after its first year (%.1f days a head)" % [sd, v.id, food]
	return ""


## ---- wolves ----

## A world at 20:00 in autumn (wolves about and awake), and a straight open run of `n` tiles
## going east, out of every place, for a pack to cross.
func _wolf_world(sd: int) -> World:
	var w := World.new()
	w.found(defs, sd, "2026-12-16T00:00:00Z", true)
	w.time = w.time - posmod(w.time, Clock.DAY) + 30 * Clock.DAY + 20 * Clock.HOUR
	return w


func _open_run(w: World, n: int) -> Vector2i:
	for y in range(20, w.map.height - 20, 3):
		var run := 0
		for x in range(10, w.map.width - 10):
			var ok := true
			for dy in range(-3, 4):
				var p := Vector2i(x, y + dy)
				if not w.map.walkable(p) or w.structure_at(p) != null or not w.map.place_at(p).is_empty():
					ok = false
					break
			run = run + 1 if ok else 0
			if run >= n:
				return Vector2i(x - n + 1, y)
	return Vector2i(-1, -1)


func _make_pack(w: World, at: Vector2i, n: int, food: float) -> Array:
	var made := []
	for i in n:
		var a = Animals.spawn_at(w, defs, "wolf", at + Vector2i(-(i % 2), i / 2))
		a.needs["food"] = food
		made.append(a)
	var ids := []
	for a in made:
		ids.append(int(a.id))
	for a in made:
		a.ai["mates"] = ids.duplicate()
	return made


func wolves_keep_together_as_a_pack() -> String:
	var w := _wolf_world(7)
	var start := _open_run(w, 70)
	if start.x < 0:
		return "no open ground for the pack"
	var pc = w.pc_entity()
	pc.pos = start + Vector2i(0, -25)
	pc.action = null
	var pack := _make_pack(w, start + Vector2i(2, 0), 4, 100.0)
	var lead = pack[0]
	var spread := 0
	var behind := 0
	var looked := 0
	for minute in 30:
		# the leader goes east two tiles a minute (as if after something); the rest are the pack's
		var was: Vector2i = lead.pos
		lead.pos = was + Vector2i(2, 0)
		lead.ai["step_from"] = [was.x, was.y]
		pc.pos = lead.pos + Vector2i(0, -25)
		Sim.run(w, defs, Clock.MINUTE)
		var tiles := {}
		for a in pack:
			if not a.alive or a.pos == null:
				return "a wolf was lost at minute %d" % minute
			if tiles.has(a.pos):
				return "two wolves on one tile %s at minute %d" % [a.pos, minute]
			tiles[a.pos] = true
			spread = maxi(spread, Combat.dist(a.pos, lead.pos))
		if minute >= 5:
			for a in pack:
				if a != lead:
					looked += 1
					if a.pos.x < lead.pos.x:
						behind += 1
	print("  furthest from the leader %d tiles; behind it %d of %d looks" % [spread, behind, looked])
	if spread > 5:
		return "the pack straggled (%d tiles from its leader)" % spread
	if behind < looked * 3 / 4:
		return "the pack didn't follow on behind its leader (%d of %d)" % [behind, looked]
	# the leader's own wandering: the pack still keeps with it and never stacks
	for minute in 60:
		Sim.run(w, defs, Clock.MINUTE)
		var tiles := {}
		for a in pack:
			if tiles.has(a.pos):
				return "two wolves on one tile while wandering"
			tiles[a.pos] = true
			if Combat.dist(a.pos, lead.pos) > 5:
				return "a wolf drifted from its pack (%d tiles)" % Combat.dist(a.pos, lead.pos)
	# a pack made the game's way carries its list
	var w2 := _wolf_world(7)
	for i in 30:
		var made: Array = Animals.spawn_pack(w2, defs, "wolf")
		if made.size() >= 2:
			for a in made:
				if (a.ai.get("mates", []) as Array).size() != made.size():
					return "spawn_pack's wolves should know their pack"
			return ""
		for a in made:
			Animals.remove(w2, a)
	return "spawn_pack never made a pack of two"


func a_pack_still_hunts() -> String:
	var hunted := 0
	var joined := 0
	for sd in [7, 9, 11]:
		var w := _wolf_world(sd)
		var start := _open_run(w, 30)
		var pc = w.pc_entity()
		pc.pos = start + Vector2i(12, 0)
		pc.action = null
		var pack := _make_pack(w, start, 3, 100.0)
		pack[0].needs["food"] = 5.0   # only the leader hungry: the rest come with it
		for minute in 40:
			Sim.run(w, defs, Clock.MINUTE)
			if not pc.alive:
				break
		var at_pc := 0
		for a in pack:
			if a.alive and (a.combat.get("target", -1) == pc.id or int(a.combat.get("target", -1)) == pc.id):
				at_pc += 1
		var bitten := 0
		for ev in w.events:
			if String(ev.kind) == "attacked" and ev.who.size() >= 2 and int(ev.who[1]) == int(pc.id):
				bitten += 1
		var fights := {}
		for ev in w.events:
			if String(ev.kind) == "attacked" and ev.who.size() >= 2 and int(ev.who[1]) == int(pc.id):
				fights[int(ev.who[0])] = true
		print("  seed %d: %d wolves set on the player, %d bites" % [sd, fights.size(), bitten])
		if bitten > 0:
			hunted += 1
		if fights.size() >= 2:
			joined += 1
	if hunted == 0:
		return "the hungry wolf never hunted"
	if joined == 0:
		return "the pack never hunted together"
	return ""
