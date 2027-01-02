extends SceneTree
## 0.53: paths (systems/paths.gd; data/paths/paths.json; playtest: "paths you build", "desire
## lines"). tests/test_paths053.py runs it:
##   godot --headless --path game --script res://tools/check_paths053.gd -- --fixtures /abs/fixtures/saves
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Snapshot := preload("res://sim/save/snapshot.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Imprint := preload("res://sim/systems/imprint.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Places := preload("res://sim/systems/places.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const AI := preload("res://sim/systems/ai.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	fixtures = Args.parse().get("fixtures", "")
	var only: String = Args.parse().get("only", "")   # 0.54.1: -- --only a,b runs just those
	var failed := 0
	for name in ["the_data", "both_kinds_are_laid", "they_are_quicker_underfoot", "the_route_grid_is_patched_in_place",
			"a_building_stands_on_a_path_and_a_path_runs_under_one", "taking_either_down_leaves_the_other", "a_trodden_path_is_dug_out",
			"an_old_road_is_taken_up", "a_path_laid_as_you_walk", "a_desire_line_forms_and_fades", "laid_paths_never_fade",
			"villagers_lay_paths_as_a_chore", "villagers_away_lay_them_too",
			"villagers_pave_the_way_to_stone_buildings", "outlying_buildings_are_joined", "saved_and_loaded", "the_autosave_has_them",
			"old_worlds_load_clean", "footfall_is_cheap", "the_ground_wears_overnight", "settled_villages_lay_a_bit_more"]:
		if only != "" and not name in only.split(","):
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	w.checks = true
	_season(w, 1, 2, 9)   # a summer morning
	return w


func _season(w: World, index: int, day_in := 0, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


## A run of `n` grass tiles going east from somewhere outside every place, with nothing built on
## or beside it, and open grass the row above and below (so a walk along it is a straight line).
func _grass_run(w: World, n: int, near := Vector2i(80, 140)) -> Array:
	for r in 60:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var a := near + Vector2i(dx, dy)
				var ok := true
				for k in n:
					for yy in [-1, 0, 1]:
						var p := a + Vector2i(k, yy)
						if not w.map.in_bounds(p) or w.map.terrain_at(p) != "grass" or w.structure_at(p) != null or not w.map.place_at(p).is_empty():
							ok = false
				if ok:
					var out := []
					for k in n:
						out.append(a + Vector2i(k, 0))
					return out
	return []


## The player walks to `to` a d-pad step at a time (the screen's way), feeding them; true there.
func _step_to(w: World, to: Vector2i, most_ticks := 20000) -> bool:
	var pc := w.pc_entity()
	for k in most_ticks:
		if pc.pos == to and (pc.action == null or not pc.action.has("lay")):
			pc.action = null
			return true
		var dir_walk: bool = pc.action != null and pc.action.type == "walk" and pc.action.has("dir")
		if pc.action == null or (dir_walk and pc.action.path.is_empty() and not pc.action.has("lay")):
			var d: Vector2i = to - pc.pos
			var step := Vector2i(signi(d.x), 0) if d.x != 0 else Vector2i(0, signi(d.y))
			var why := Commands.apply(w, defs, {"type": "walk_dir", "dx": step.x, "dy": step.y})
			if why != "":
				return false
		Sim.step(w, defs)
		if k % 120 == 0:
			_feed(pc)
	return false


## A villager of `home` (by id order), or null.
func _villager(w: World, home: String):
	for o in Places.members(w, home):
		if o.id != w.pc and o.alive:
			return o
	return null


# --- scenarios ----------------------------------------------------------------------------

func the_data() -> String:
	var c: Dictionary = Paths.cfg(defs)
	if c.laid != ["stone_path", "earth_path", "forest_path"]:   # (0.95: the forest path, an earth path's rank)
		return "laid kinds best first: %s" % [c.laid]
	if c.worn != "worn_path" or c.chore != "earth_path":
		return "worn %s, chore %s" % [c.worn, c.chore]
	var earth := float(defs.get_def("paths", "earth_path").move_cost)
	var stone := float(defs.get_def("paths", "stone_path").move_cost)
	var worn := float(defs.get_def("paths", "worn_path").move_cost)
	if not (stone < earth and earth < worn and worn < 1.0):
		return "stone %.2f < earth %.2f < worn %.2f < open ground" % [stone, earth, worn]
	if int(defs.get_def("paths", "earth_path").lay.labour_minutes) != 15:
		return "an earth path is a quarter hour a tile"
	if Paths.PATH_SCORE >= 0.2 or Paths.PATH_SCORE <= 0.05:
		return "the chore is below an aim (0.2) and above idling (0.05): %.2f" % Paths.PATH_SCORE
	return ""


func both_kinds_are_laid() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 3)
	if run.is_empty():
		return "no grass"
	pc.pos = run[0]
	var t0 := w.time
	var why := Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"})
	if why != "":
		return "earth refused: " + why
	Sim.run(w, defs, 20 * 60)
	if Paths.at(w, run[0]) != "earth_path":
		return "no earth path after 20 min (%s)" % [pc.action]
	if pc.action != null:
		return "still laying: %s" % [pc.action]
	if Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"}).find("already") < 0:
		return "an earth path laid over an earth path"
	if Commands.apply(w, defs, {"type": "lay_path", "path": "stone_path"}).find("stone") < 0:
		return "a stone path without stone"
	_give(w, pc.inventory, "stone", 1)   # (0.53.1: one stone a tile)
	var ledger0 := int(w.ledger.get("stone", 0))
	if Commands.apply(w, defs, {"type": "lay_path", "path": "stone_path"}) != "":
		return "stone over earth refused"
	Sim.run(w, defs, 25 * 60)
	if Paths.at(w, run[0]) != "stone_path":
		return "no stone path after 25 min"
	if Inventory.count(pc.inventory, "stone") != 0 or int(w.ledger.get("stone", 0)) != ledger0 - 1:
		return "one stone spent through the ledger: carried %d, ledger %d -> %d" % [Inventory.count(pc.inventory, "stone"), ledger0, int(w.ledger.get("stone", 0))]
	if Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"}).find("already") < 0:
		return "earth laid over stone"
	var water := Vector2i(-1, -1)
	for y in range(100, 160):
		for x in range(20, 120):
			if w.map.has_tag(Vector2i(x, y), "water") and w.map.walkable(Vector2i(x, y)):
				water = Vector2i(x, y)
	if water.x >= 0:
		pc.pos = water
		if Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"}).find("water") < 0:
			return "a path laid in the water at %s" % [water]
	pc.pos = run[1]
	if not pc.skills.has("construction") or float(pc.skills.construction) <= 0.0:
		return "laying grows construction"
	if w.events.filter(func(ev): return ev.kind == "laid_path").size() != 2:
		return "two laid_path events for the player"
	return _problems(w)


func they_are_quicker_underfoot() -> String:
	var w := _world()
	var run := _grass_run(w, 5)
	var a: Vector2i = run[0]
	var base := Movement.step_seconds(w, defs, a, run[1])
	Paths.set_kind(w, defs, run[1], "worn_path")
	Paths.set_kind(w, defs, run[2], "earth_path")
	Paths.set_kind(w, defs, run[3], "stone_path")
	var worn := Movement.step_seconds(w, defs, run[0], run[1])
	var earth := Movement.step_seconds(w, defs, run[1], run[2])
	var stone := Movement.step_seconds(w, defs, run[2], run[3])
	var tws: int = int(defs.config.clock.tile_walk_seconds)
	if base != tws or worn != roundi(tws * 0.9) or earth != roundi(tws * 0.8) or stone != roundi(tws * 0.65):
		return "a step: grass %d, worn %d, earth %d, stone %d (of %d)" % [base, worn, earth, stone, tws]
	# through the woods a path is worth more: the path's cost, not the forest's 1.5
	var wood := Vector2i(-1, -1)
	for y in range(150, 300):
		for x in range(40, 200):
			if w.map.terrain_at(Vector2i(x, y)) == "forest" and w.structure_at(Vector2i(x, y)) == null:
				wood = Vector2i(x, y)
				break
		if wood.x >= 0:
			break
	var before := Movement.step_seconds(w, defs, wood + Vector2i(-1, 0), wood)
	Paths.set_kind(w, defs, wood, "earth_path")
	var after := Movement.step_seconds(w, defs, wood + Vector2i(-1, 0), wood)
	if before != roundi(tws * 1.5) or after != roundi(tws * 0.8):
		return "into the forest: %d before, %d on an earth path" % [before, after]
	# and the walk itself: a pc walking the paved run takes less time
	var w2 := _world()
	var pc := w2.pc_entity()
	pc.pos = run[0]
	var t0 := w2.time
	if not _step_to(w2, run[4]):
		return "didn't walk the bare run"
	var bare := w2.time - t0
	for p in run:
		Paths.set_kind(w2, defs, p, "stone_path")
	pc.pos = run[0]
	t0 = w2.time
	if not _step_to(w2, run[4]):
		return "didn't walk the paved run"
	var paved := w2.time - t0
	if paved >= bare * 0.75:
		return "the paved run (%d s) should be about two-thirds of the bare one (%d s)" % [paved, bare]
	return _problems(w)


func the_route_grid_is_patched_in_place() -> String:
	var w := _world()
	var run := _grass_run(w, 4)
	var g0 := Pathing.grid(w.map)
	Paths.set_kind(w, defs, run[0], "earth_path")
	var g1 := Pathing.grid(w.map)
	if not is_same(g0, g1):
		return "the first path built a new grid"
	Paths.set_kind(w, defs, run[1], "stone_path")
	var g2 := Pathing.grid(w.map)
	if not is_same(g1, g2):
		return "the second path built a new grid"
	if absf(g2.get_point_weight_scale(run[0]) - 0.8) > 1e-6 or absf(g2.get_point_weight_scale(run[1]) - 0.65) > 1e-6:
		return "weights %.2f, %.2f" % [g2.get_point_weight_scale(run[0]), g2.get_point_weight_scale(run[1])]
	# another world on the same map keeps a plain grid of its own
	var w2 := _world(8)
	var g3 := Pathing.grid(w2.map)
	if is_same(g3, g2) or absf(g3.get_point_weight_scale(run[1]) - 1.0) > 1e-6:
		return "another world's grid has this one's paths"
	# taken up again: the cost is the ground's
	Paths.set_kind(w, defs, run[1], "")
	if absf(Pathing.grid(w.map).get_point_weight_scale(run[1]) - 1.0) > 1e-6:
		return "a path gone leaves its weight"
	# a route prefers the paved way: a stone path round a corner beats grass straight
	return _problems(w)


func a_building_stands_on_a_path_and_a_path_runs_under_one() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 4)
	Paths.set_kind(w, defs, run[1], "earth_path")
	if w.structure_at(run[1]) != null:
		return "a path is in the structures' index"
	var why := Building.placement_problem(w, defs, "shrine", run[1])
	if why != "":
		return "standing stones refused on a path: " + why
	var stones: Dictionary = w.add_structure(defs, "shrine", run[2], 0.0)
	pc.pos = run[2]   # on the stones (a structure doesn't stop feet)
	why = Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"})
	if why != "":
		return "a path refused under the stones: " + why
	Sim.run(w, defs, 20 * 60)
	if Paths.at(w, run[2]) != "earth_path" or w.structure_at(run[2]) != stones:
		return "the stones and the path under them: %s, %s" % [Paths.at(w, run[2]), w.structure_at(run[2])]
	# a hut (3 x 3) over three paths
	Paths.set_kind(w, defs, run[3] + Vector2i(0, -1), "earth_path")
	var spot := Vector2i(-1, -1)
	for y in range(run[0].y - 10, run[0].y + 10):
		for x in range(run[0].x - 10, run[0].x + 10):
			if spot.x < 0 and Building.placement_problem(w, defs, "hut", Vector2i(x, y)) == "":
				spot = Vector2i(x, y)
	if spot.x >= 0:
		for dx in 3:
			Paths.set_kind(w, defs, spot + Vector2i(dx, 1), "stone_path")
		if Building.placement_problem(w, defs, "hut", spot) != "":
			return "a hut refused over a stone path: " + Building.placement_problem(w, defs, "hut", spot)
	return _problems(w)


func taking_either_down_leaves_the_other() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 4)
	Paths.set_kind(w, defs, run[1], "stone_path")
	var stones: Dictionary = w.add_structure(defs, "shrine", run[1], 0.0)
	pc.pos = run[0]
	var why := Dismantle.dismantle(w, defs, pc, stones)
	if why != "":
		return "the stones not taken down: " + why
	if Paths.at(w, run[1]) != "stone_path":
		return "taking the stones down took the path"
	stones = w.add_structure(defs, "shrine", run[1], 0.0)
	pc.pos = run[1]
	var stone0 := Inventory.count(pc.inventory, "stone")
	var l0 := int(w.ledger.get("stone", 0))
	why = Commands.apply(w, defs, {"type": "take_up_path"})
	if why != "":
		return "the path not taken up: " + why
	if Paths.at(w, run[1]) != "" or w.structure_at(run[1]) != stones:
		return "taking the path up took the stones"
	if Inventory.count(pc.inventory, "stone") != stone0 + 1 or int(w.ledger.get("stone", 0)) != l0 + 1:
		return "half a stone path's stone back, through the ledger"
	Paths.set_kind(w, defs, run[2], "worn_path")
	pc.pos = run[2]
	# 1.7.1 (the designer: "partially worn ground counts as a path, but I can't remove it with the remove path button")
	w.footfall[Paths.index(w, run[2])] = 60
	w.trodden[Paths.index(w, run[2])] = 10
	why = Commands.apply(w, defs, {"type": "take_up_path"})
	if why != "" or Paths.at(w, run[2]) != "" or w.footfall.has(Paths.index(w, run[2])) or w.trodden.has(Paths.index(w, run[2])):
		return "a trodden path is taken up, and its steps with it: " + why
	Paths.settle(w, defs)
	if Paths.at(w, run[2]) != "":
		return "a trodden path taken up is back the next morning"
	if Commands.apply(w, defs, {"type": "take_up_path"}) == "":
		return "bare grass taken up as a path"
	return _problems(w)


## 1.7.1 (the designer: "dig out the ground doesn't work on paths"): a path feet wore is dug out like the ground it is;
## a laid one is taken up first, and says so; a village choosing its own ground keeps off both.
func a_trodden_path_is_dug_out() -> String:
	var Spoil = load("res://sim/systems/spoil.gd")
	var Work = load("res://sim/systems/work.gd")
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 4)
	pc.pos = run[1]
	Inventory.add(pc.inventory, "pickaxe", 1)
	w.ledger_change("pickaxe", 1)
	Paths.set_kind(w, defs, run[1], "stone_path")
	var c: Dictionary = Work.check(w, defs, pc, "dig_out_ground")
	if not String(c.why).begins_with("Take up the stone path first"):
		return "on a laid path it says to take that up: '%s'" % c.why
	Paths.set_kind(w, defs, run[1], "")
	Paths.set_kind(w, defs, run[1], "worn_path")
	w.footfall[Paths.index(w, run[1])] = 60
	if Spoil.refusal(w, defs, run[1]) == "":
		return "a village digs up the ways it walks"
	c = Work.check(w, defs, pc, "dig_out_ground")
	if String(c.why) != "" or c.source != run[1]:
		return "the trodden path underfoot is what's dug: '%s' at %s, not %s" % [c.why, c.source, run[1]]
	Work._complete(w, defs, pc, "dig_out_ground", run[1])
	if w.map.terrain_at(run[1]) != "spoil" or Paths.at(w, run[1]) != "" or w.footfall.has(Paths.index(w, run[1])):
		return "dug out, no path is left over the pit: %s, '%s'" % [w.map.terrain_at(run[1]), Paths.at(w, run[1])]
	return _problems(w)


## 1.3.2 (old_road): bare road of the land's own is taken up like a laid path, for nothing back; under a
## laid path it is the path that comes up first. It stays grass on a reload.
func an_old_road_is_taken_up() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 3)
	w.map.set_terrain(run[1], "path")
	Paths.set_kind(w, defs, run[1], "stone_path")
	pc.pos = run[1]
	var why := Commands.apply(w, defs, {"type": "take_up_path"})
	if why != "" or w.map.terrain_at(run[1]) != "path":
		return "the stone over the road not taken up first: %s, %s" % [why, w.map.terrain_at(run[1])]
	why = Commands.apply(w, defs, {"type": "take_up_path"})
	if why != "" or w.map.terrain_at(run[1]) != "grass":
		return "the bare road not taken up: %s, %s" % [why, w.map.terrain_at(run[1])]
	if Commands.apply(w, defs, {"type": "take_up_path"}) == "":
		return "grass taken up as a path"
	w.map.set_terrain(run[1], "path")
	load("res://sim/systems/work.gd").reapply_worked(w, defs)
	if w.map.terrain_at(run[1]) != "grass":
		return "the road is back on a reload"
	return _problems(w)


func a_path_laid_as_you_walk() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 6)
	pc.pos = run[0]
	if Commands.apply(w, defs, {"type": "pave", "path": "earth_path"}) != "":
		return "pave refused"
	var t0 := w.time
	if not _step_to(w, run[4]):
		return "the walk didn't get there: at %s, %s" % [pc.pos, pc.action]
	for k in range(1, 5):
		if Paths.at(w, run[k]) != "earth_path":
			return "tile %d not laid" % k
	if Paths.at(w, run[0]) != "" or Paths.at(w, run[5]) != "":
		return "laid where not stepped onto"
	var took := w.time - t0
	var tws: int = int(defs.config.clock.tile_walk_seconds)
	if took < 4 * (tws + 14 * 60):
		return "four steps laying took only %d s" % took
	# stone: two tiles' worth, then paving stops with why
	Commands.apply(w, defs, {"type": "pave", "path": ""})
	pc.pos = run[5] + Vector2i(0, 1)
	var run2 := [run[5] + Vector2i(0, 1), run[4] + Vector2i(0, 1), run[3] + Vector2i(0, 1), run[2] + Vector2i(0, 1)]
	_give(w, pc.inventory, "stone", 2)   # (0.53.1: a stone a tile)
	if Commands.apply(w, defs, {"type": "pave", "path": "stone_path"}) != "":
		return "stone paving refused with 2 stone"
	_step_to(w, run2[3])
	var laid := 0
	for p in run2:
		if Paths.at(w, p) == "stone_path":
			laid += 1
	if laid != 2:
		return "two stone lay two tiles: %d" % laid
	if pc.ai.has("pave") or w.events.filter(func(ev): return ev.kind == "paving_stopped").is_empty():
		return "paving goes on without stone"
	if Inventory.count(pc.inventory, "stone") != 0:
		return "no stone left: %d" % Inventory.count(pc.inventory, "stone")
	return _problems(w)


func a_desire_line_forms_and_fades() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 6)
	var c: Dictionary = Paths.cfg(defs)
	var need := int(ceil(float(c.at) / Paths.STEP))
	pc.pos = run[0]
	var passes := 0
	while Paths.at(w, run[2]) == "" and passes < need + 4:
		if not _step_to(w, run[5] if passes % 2 == 0 else run[0]):
			return "the walk stuck at %s" % [pc.pos]
		passes += 1
		var was := Paths.at(w, run[2])
		Paths.settle(w, defs)
		if was == "" and w.trodden.size() > 0 and int(w.trodden.get(Paths.index(w, run[2]), 0)) == 0:
			return "the ground about somebody up and walking waits for the next night"
		_asleep(w, true)
		Paths.settle(w, defs)
		_asleep(w, false)
	if Paths.at(w, run[2]) != "worn_path":
		return "no trodden path after %d passes (footfall %d)" % [passes, int(w.footfall.get(Paths.index(w, run[2]), 0))]
	if passes < need - 3:
		return "worn too soon: %d passes" % passes
	for k in range(1, 5):
		if Paths.at(w, run[k]) != "worn_path":
			return "tile %d not worn" % k
	var ahead: Vector2i = run[2] + Vector2i(0, 3)
	if Paths.at(w, ahead) != "":
		return "worn off the line"
	if Movement.step_seconds(w, defs, run[1], run[2]) >= int(defs.config.clock.tile_walk_seconds):
		return "a trodden path is quicker"
	# summer: left alone, the grass takes it back within the season; the count goes too
	var w2 := _form(w)
	_season(w, 1, 5, 12)
	for d in 30:
		Paths.day(w, defs)
	if Paths.at(w, run[2]) != "":
		return "still worn after 30 summer days untrodden"
	for d in 60:
		Paths.day(w, defs)
	if not w.footfall.is_empty():
		return "footfall kept below the floor: %d tiles" % w.footfall.size()
	# winter: under snow it holds far longer
	var r := Codec.from_dict(JSON.parse_string(w2), defs)
	var ww: World = r.world
	ww._defs = defs
	_season(ww, 3, 5, 12)
	for d in 30:
		Paths.day(ww, defs)
	if Paths.at(ww, run[2]) != "worn_path":
		return "faded in 30 winter days"
	# and a skip lets it fade too (the day step calls Paths.day)
	var w3: World = Codec.from_dict(JSON.parse_string(w2), defs).world
	w3._defs = defs
	_season(w3, 1, 5, 12)
	Skip.begin(w3, defs)
	Chronicle.run_days(w3, defs, 40)
	if Paths.at(w3, run[2]) != "":
		return "a skip of 40 summer days kept the trodden path"
	return _problems(w)


func _asleep(w: World, yes: bool) -> void:
	w.pc_entity().action = {"type": "sleep"} if yes else null


## 1.6.2 (wear_overnight; the designer: "it creates this weird bow-wave-looking thing where the player is creating
## dirt as they walk"): a loaded cart goes to and fro past bare grass all day and not a tile of it changes, the map
## isn't drawn again for it, a reload keeps the count, and the night's turn shows it all.
func the_ground_wears_overnight() -> String:
	var w := _world()
	var run := _grass_run(w, 6)
	var pc := w.pc_entity()
	pc.pos = run[0]
	var rev: int = w.paths_rev
	var was: Dictionary = w.footfall.duplicate()
	for k in 12:
		Imprint.tread(w, defs, run[0], run.slice(1), 5, 40)
		Imprint.tread(w, defs, run[5], [run[4], run[3], run[2], run[1], run[0]], 5, 40)
	if w.paths_rev != rev or w.footfall != was or Paths.at(w, run[2]) != "":
		return "the ground changed under them by day"
	w = Codec.from_dict(JSON.parse_string(_form(w)), defs).world
	w._defs = defs
	var sides := []
	for carried in ["sumpter_pack", "handcart"]:   # (and it is wheels that wear the verges, not a pack on the back)
		var w2: World = _world()
		var who = w2.pc_entity()
		for it in [[carried, 1], ["stone", 20]]:
			Inventory.add(who.inventory, it[0], it[1])
			w2.ledger_change(it[0], it[1])
		Imprint.hauled(w2, defs, who, run[1], run[2])
		sides.append(w2.trodden.size())
	if sides != [0, 3]:
		return "a loaded pack wears no more than its wearer's feet, a handcart the way and both verges: %s" % [sides]
	_asleep(w, true)
	Paths.day(w, defs)
	_asleep(w, false)
	var bare := 0
	for k in range(1, 5):
		bare += int(Paths.at(w, run[k]) == "worn_path")
	if bare < 4 or not w.trodden.is_empty():
		return "the night should show the day's wear: %d of 4, %d tiles still waiting" % [bare, w.trodden.size()]
	return ""


func laid_paths_never_fade() -> String:
	var w := _world()
	var run := _grass_run(w, 3)
	Paths.set_kind(w, defs, run[0], "earth_path")
	w.footfall[Paths.index(w, run[0])] = 5   # (as if walked once and nearly forgotten)
	for d in 200:
		Paths.day(w, defs)
	if Paths.at(w, run[0]) != "earth_path":
		return "an earth path faded"
	# walking on a laid path doesn't count footfall
	var pc := w.pc_entity()
	pc.pos = run[0]
	w.trodden.clear()
	_step_to(w, run[2])
	if w.trodden.has(Paths.index(w, run[0])):
		return "footfall on a laid path"
	if not w.trodden.has(Paths.index(w, run[1])):
		return "no footfall on the grass"
	return _problems(w)


## A building at the homestead's edge, out on grass: something for its paths to reach.
func _granary_out(w: World, home: String) -> Dictionary:
	var area: Rect2i = Places.area(w, home)
	for r in range(2, 9):
		for x in range(area.position.x - r, area.end.x + r):
			for y in [area.position.y - r, area.end.y + r - 1]:
				var p := Vector2i(x, y)
				if Building.placement_problem(w, defs, "drying_rack", p) == "" and w.map.terrain_at(p) == "grass":
					return w.add_structure(defs, "drying_rack", p, 0.0)
	return {}


func villagers_lay_paths_as_a_chore() -> String:
	var w := _world()
	var home: String = Places.home_id(w, w.pc_entity())
	var s := _granary_out(w, home)
	if s.is_empty():
		return "nowhere to put the rack"
	var net := Paths.network(w, defs, home)
	if net.size() < 3:
		return "a network of %d tiles to the rack at %s" % [net.size(), s.pos]
	for p in net:
		if w.structure_at(p) != null or not Paths.ground_ok(w, p):
			return "a network tile under a building or in water: %s" % [p]
	# a fresh household has real wants all day (a winter's food, water, a hut, arms): the chore
	# waits on them. Unprovided, a day goes by without it.
	var v = _villager(w, home)
	var w0 := _form(w)
	var short := 0
	var looks := 0
	for k in 10 * 6:
		Sim.run(w, defs, 600)
		for o in Places.members(w, home):
			if o.id != w.pc:
				looks += 1
				if String(o.ai.get("goal", "")) == "lay_paths":
					short += 1
	if short * 10 > looks:
		return "a household short of a winter's food laid paths %d of %d times looked" % [short, looks]
	# well provided (food, wood, arms), the low chore gets its turn by day
	w = Codec.from_dict(JSON.parse_string(w0), defs).world
	w._defs = defs
	w.checks = true
	var store = Places.store(w, defs, _villager(w, home), Places.area(w, home))
	_give(w, store.storage, "dried_berries", 500)
	_give(w, store.storage, "firewood", 300)
	_give(w, store.storage, "club", 2)
	# 0.91.1: and a hut's poles and thatch: with four-way walking a newcomer comes to stay on the
	# second day (who meets whom moved), and the hut wanted for them, gathered for from nothing,
	# took the rest of the three days (the chore is the lowest; a real want comes first)
	_give(w, store.storage, "poles", 20)
	_give(w, store.storage, "thatch", 30)
	var chose := 0
	var home_area: Rect2i = Places.area(w, home).grow(30)
	# 1.6: and a village whose first day's work turned it to stone clears its woods all day once it has an
	# axe, a chore above this one (Bent.clear_option), as the draws fell on 1.6 (1.5's hands made a sickle
	# first, and a hammer, and the village took to neither): not here
	var bent: Dictionary = load("res://sim/systems/bent.gd").cfg(defs)
	var clearing = bent.get("clearing")
	bent.erase("clearing")
	for k in 72 * 6:
		Sim.run(w, defs, 600)
		# 1.1: wild game loose at home is its own want (systems/hunt_chore.gd), and as the draws fall a
		# rabbit or two can take a hunter the three days (reach_border moved them so): none about here
		load("res://sim/systems/animals.gd").clear(w)
		# 0.95: a newcomer who comes to stay wants a hut, the household's real want, and raising one
		# took the whole three days whenever the draws brought one (the Oaksinging merge moved them
		# so): a hut whose materials are in is all but raised for them (the chore is the measure)
		# 1.2: and a field likewise. The seed in store is a real want for fields (Priorities._field_want),
		# and as the draws fell on 1.2 two more were dug in the three days (7, against rel100's 5),
		# 16 labour hours the chore never got (no 1.2 change digs fields: rel100 wanted 9 and dug 5)
		for pl in w.plans:
			if (int(defs.get_def("structures", String(pl.type)).get("capacity", 0)) > 0 or String(pl.type) == "field") and home_area.has_point(Vector2i(pl.pos[0], pl.pos[1])) \
					and not pl.has("on") and Building.labour_of(defs, pl) > 0.0:
				var all_in := true
				for inp in defs.get_def("structures", String(pl.type)).build.get("inputs", []):
					if int(pl.delivered.get(inp.item, 0)) < int(inp.qty):
						all_in = false
				if all_in:
					pl.labour = maxf(float(pl.labour), Building.labour_of(defs, pl) * Clock.HOUR - 600.0)
		for o in Places.members(w, home):
			if String(o.ai.get("goal", "")) == "lay_paths":
				chose += 1
	if clearing != null:
		bent["clearing"] = clearing
	var laid := 0
	var kinds := {}
	for p in net:
		var at := String(Paths.at(w, p))
		kinds[at] = int(kinds.get(at, 0)) + 1
		if at == String(Paths.chore_for(w, defs, home)):   # (0.95: a woods village lays forest paths)
			laid += 1
	if chose == 0 or laid < net.size() / 2:
		return "in three provided days home's paths weren't laid (chose %d, laid %d of %d: %s, the chore's kind %s)" % [chose, laid, net.size(), kinds, Paths.chore_for(w, defs, home)]
	for i in w.paths:
		var p := Vector2i(i % w.map.width, i / w.map.width)
		if w.structure_at(p) != null:
			return "a chore path under a building at %s: %s" % [p, w.structure_at(p)]
	v = _villager(w, home)
	var g := AI.choose(w, defs, v)
	if String(g.get("name", "")) == "lay_paths" and float(g.score) >= 0.2:
		return "the chore scored %.2f" % float(g.score)
	return _problems(w)


func villagers_away_lay_them_too() -> String:
	var w := _world()
	var home: String = Places.home_id(w, w.pc_entity())
	var s := _granary_out(w, home)
	var net := Paths.network(w, defs, home)
	if net.is_empty():
		return "no network"
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 20)
	var laid := 0
	for p in net:
		if Paths.at(w, p) == "earth_path":
			laid += 1
	if laid < mini(net.size(), 6):
		return "twenty skipped days laid %d of %d" % [laid, net.size()]
	return ""


## 0.53.1 (playtest: "villagers should lay stone paths if one of the points they're joining up is a
## stone building - well, forge, stone hut, etc. that way we won't get stone paths in the
## hunter-bent villages"): the way to a stone building is paved, with the household's stone;
## without the stone it waits (Brackenford's village earth is as quick as an earth path).
func villagers_pave_the_way_to_stone_buildings() -> String:
	for t in ["well", "forge", "stone_house", "shrine"]:
		if not Paths.stone_built(defs, t):
			return "a %s should count as built of stone" % t
	for t in ["hut", "drying_rack", "training_yard", "smokehouse", "field", "lean_to"]:
		if Paths.stone_built(defs, t):
			return "a %s isn't built of stone" % t
	var w := _world()
	var home := "brackenford"
	var net := Paths.network(w, defs, home)
	if net.is_empty():
		return "Brackenford's forge and well should have a way to pave"
	for p in net:
		if Paths.want_kind(w, defs, home, p) != "stone_path":
			return "on village earth only the way to stone is worth laying: %s wants %s" % [p, Paths.want_kind(w, defs, home, p)]
	var store = null
	for st in Places._store_list(w, defs, Places.area(w, home)):
		if Places.general(defs, st):   # 0.58: the forge is a store now, and keeps no stone
			store = st
		var n := Inventory.count(st.storage, "stone")
		if n > 0:
			Inventory.take(st.storage, "stone", n)
			w.ledger_change("stone", -n)
	if store == null:
		return "Brackenford has no store"
	if Paths.next_tile(w, defs, home).x >= 0:
		return "with no stone at home there's nothing to lay on village earth"
	var v = null
	for o in Places.members(w, home):
		if o.alive and o.id != w.pc:
			v = o
	_give(w, store.storage, "stone", 10)
	var p0 := Paths.next_tile(w, defs, home)
	if p0.x < 0 or Paths.todo_kind(w, defs, home, p0) != "stone_path":
		return "with stone at home the way is paved: %s %s" % [p0, Paths.todo_kind(w, defs, home, p0) if p0.x >= 0 else ""]
	var l0 := int(w.ledger.get("stone", 0))
	var done := Paths._lay_some(w, defs, v, 3)
	if done != 3 or Paths.at(w, p0) != "stone_path":
		return "three tiles paved away from the map: %d, %s" % [done, Paths.at(w, p0)]
	if Inventory.count(store.storage, "stone") != 7 or int(w.ledger.get("stone", 0)) != l0 - 3:
		return "a stone a tile from home's store, through the ledger: store %d, ledger %d -> %d" % [Inventory.count(store.storage, "stone"), l0, int(w.ledger.get("stone", 0))]
	# in the bubble: the chore carries the kind, and laying it takes home's stone
	var g := Paths.chore(w, defs, v)
	if g.is_empty() or String(g.get("kind", "")) != "stone_path":
		return "the chore should be a stone tile: %s" % [g]
	var at := Vector2i(int(g.at[0]), int(g.at[1]))
	v.pos = at
	if Paths.lay_refusal(w, defs, v, "stone_path", at) != "":
		return "a villager should lay the household's stone: " + Paths.lay_refusal(w, defs, v, "stone_path", at)
	return _problems(w)


## 0.53.1 (playtest: "villagers can join up their fields and outlying buildings"): a building past
## the outskirts but within the network's reach, in no other place, is on the network too.
func outlying_buildings_are_joined() -> String:
	var w := _world()
	var home: String = Places.home_id(w, w.pc_entity())
	var area: Rect2i = Places.area(w, home)
	var out := {}
	for y in range(area.position.y, area.end.y):
		for x in [area.position.x - 11, area.end.x + 10]:
			var p := Vector2i(x, y)
			if out.is_empty() and Building.placement_problem(w, defs, "drying_rack", p) == "" and w.map.terrain_at(p) == "grass" and w.map.place_at(p).is_empty():
				out = w.add_structure(defs, "drying_rack", p, 0.0)
	if out.is_empty():
		return "nowhere 11 tiles out for a rack"
	if Places.on_outskirts(w, area, Vector2i(out.pos[0], out.pos[1])):
		return "the rack should be past the outskirts"
	if not Paths._joined(w, area).has(out):
		return "a building 11 tiles out isn't joined"
	var net := Paths.network(w, defs, home)
	var rect := Rect2i(Vector2i(out.pos[0], out.pos[1]), Vector2i(2, 1)).grow(1)
	for p in net:
		if rect.has_point(p):
			return ""
	return "no network tile reaches the outlying rack at %s (%d tiles)" % [out.pos, net.size()]


func saved_and_loaded() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var run := _grass_run(w, 6)
	Paths.set_kind(w, defs, run[0], "earth_path")
	Paths.set_kind(w, defs, run[1], "stone_path")
	Paths.set_kind(w, defs, run[2], "worn_path")
	w.footfall[Paths.index(w, run[2])] = 437
	w.footfall[Paths.index(w, run[3])] = 123
	pc.pos = run[4]
	Commands.apply(w, defs, {"type": "pave", "path": "earth_path"})
	var d := Codec.to_dict(w, defs, "t")
	if not d.has("paths"):
		return "no paths in the save"
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(d, "", true, true)), defs)
	if r.world == null:
		return "didn't load: %s" % r.error
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	if w2.paths != w.paths or w2.footfall != w.footfall:
		return "paths %s / %s, footfall %s / %s" % [w2.paths, w.paths, w2.footfall, w.footfall]
	if absf(w2.map.move_cost(run[1]) - 0.65) > 1e-6 or absf(Pathing.grid(w2.map).get_point_weight_scale(run[1]) - 0.65) > 1e-6:
		return "the reloaded map and grid don't know the stone path"
	if String(w2.pc_entity().ai.get("pave", "")) != "earth_path":
		return "paving as you walk not kept"
	# both go on the same: a day of the household's life, with the player walking a line
	for ww in [w, w2]:
		var p2: Variant = ww.pc_entity()
		p2.pos = run[4]
	for ww in [w, w2]:
		_step_to(ww, run[5] + Vector2i(0, 0))
		Sim.run(ww, defs, 6 * Clock.HOUR)
	if _form(w) != _form(w2):
		return "the reloaded world went another way"
	if Paths.at(w2, run[5]) != "earth_path":
		return "paved as walked after the reload"
	return _problems(w2)


func the_autosave_has_them() -> String:
	var w := _world()
	var run := _grass_run(w, 3)
	Paths.set_kind(w, defs, run[0], "stone_path")
	w.footfall[Paths.index(w, run[1])] = 77
	var snap := Snapshot.new(w, defs, "t")
	snap.step(-1)
	var a: Dictionary = snap.out
	var b := Codec.to_dict(w, defs, "t", true)
	if not a.has("paths") or JSON.stringify(a.paths) != JSON.stringify(b.paths):
		return "the sliced snapshot's paths: %s against %s" % [a.get("paths"), b.get("paths")]
	# through the store (the file, its migration) and back
	var st := Store.new(ProjectSettings.globalize_path("user://check_paths053_tmp"))
	st.wipe()
	st.save(w, defs, "t")
	var r: Dictionary = st.load_world(defs)
	st.wipe()
	if r.world == null:
		return "the store's world didn't load: %s" % r.error
	if r.world.paths != w.paths or r.world.footfall != w.footfall:
		return "the store lost paths: %s / %s" % [r.world.paths, w.paths]
	return ""


func old_worlds_load_clean() -> String:
	var fresh := _world()
	if Codec.to_dict(fresh, defs, "t").has("paths"):
		return "a world with no paths saves an empty paths entry"
	if fixtures == "":
		return "run with -- --fixtures /abs/fixtures/saves"
	var names := DirAccess.get_files_at(fixtures)
	if names.is_empty():
		return "(no fixtures)"
	for n in names:
		if not n.ends_with(".json") or int(n.trim_prefix("v").get_slice("_", 0)) >= 15:
			continue   # (0.56: a world saved since paths came may have some)
		var r := Store.read_world_file(fixtures.path_join(n), defs)
		if r.world == null:
			return "%s: %s" % [n, r.error]
		var w: World = r.world
		w._defs = defs
		if not w.paths.is_empty() or not w.footfall.is_empty() or w.map.path_sig != "":
			return "%s: an old world has paths" % n
		var p := Invariants.check(w, defs)
		if not p.is_empty():
			return "%s: %s" % [n, p]
		Sim.run(w, defs, Clock.HOUR)   # and runs on
		if not Invariants.check(w, defs).is_empty():
			return "%s after an hour: %s" % [n, Invariants.check(w, defs)]
	return ""


func footfall_is_cheap() -> String:
	var w := _world()
	var run := _grass_run(w, 6)
	var t0 := Time.get_ticks_usec()
	for k in 20000:
		Paths.footstep(w, defs, run[k % 6])
	var us := float(Time.get_ticks_usec() - t0) / 20000.0
	print("  a footstep: %.1f us; %d tiles trodden" % [us, w.trodden.size()])
	if us > 60.0:
		return "a footstep took %.1f us" % us
	# a day's fading visits only the tiles with footfall
	for x in 2000:
		w.footfall[x] = 500
	t0 = Time.get_ticks_usec()
	Paths.day(w, defs)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("  a day's fading over %d tiles: %.2f ms" % [w.footfall.size(), ms])
	if ms > 40.0:
		return "the day's fading took %.1f ms" % ms
	return ""


## 0.54.1 (playtest: "villagers lay paths a bit more ... so a settled village joins itself up within
## a season or two of play"): the chore scores 0.18 (still below an aim and every household want),
## and a settled, well-provided household lays up to two tiles more a day in the day step and tier 3.
func settled_villages_lay_a_bit_more() -> String:
	if Paths.PATH_SCORE < 0.17 or Paths.PATH_SCORE >= 0.2:
		return "the chore scores %.2f" % Paths.PATH_SCORE
	var counts := {}
	for provided in [false, true]:
		var w := _world()
		var home: String = Places.home_id(w, w.pc_entity())
		var area: Rect2i = Places.area(w, home)
		for k in 3:   # (three racks out past home's edge: a network with tiles to lay)
			if _granary_out(w, home).is_empty():
				break
		var net := Paths.network(w, defs, home)
		if net.size() < 8:
			return "a network of %d tiles" % net.size()
		var v = _villager(w, home)
		if provided:
			var store = Places.store(w, defs, v, area)
			_give(w, store.storage, "dried_berries", 500)
			_give(w, store.storage, "firewood", 300)
			_give(w, store.storage, "club", 3)
			_give(w, store.storage, "water", 60)
		var st: float = Paths.settled(w, defs, v)
		var used: float = Paths.member_day(w, defs, v, 4.0)
		var laid := 0
		for p in net:
			if Paths.at(w, p) != "":
				laid += 1
		counts[provided] = [st, laid, used]
		if provided:
			if st < 0.75:
				return "a provided household is only %.2f settled (%s)" % [st, load("res://sim/systems/priorities.gd").of(w, defs, v).keys()]
			if laid <= Paths.DAY_TILES:
				return "a settled member laid %d tiles in a day with four hours to spare" % laid
			# the bubble: the chore when it's chosen scores the new score
			var g := Paths.chore(w, defs, v)
			if g.is_empty() or float(g.score) < 0.17 or float(g.score) >= 0.2:
				return "the chore offered: %s" % [g]
	print("  a day's spare four hours: unprovided %.2f settled, %d tiles; provided %.2f settled, %d tiles" % [counts[false][0], counts[false][1], counts[true][0], counts[true][1]])
	if counts[true][1] <= counts[false][1] and counts[false][0] < 0.75:
		return "the provided household laid no more: %s" % [counts]
	return ""

