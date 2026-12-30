extends SceneTree
## 0.72.1: fords broken up for bridges (sim/systems/fords.gd; playtest: "I want to be able to
## build bridges over the river fords, just force me to break up the rocks first").
## No bridge is planned over a ford's stones, and the refusal says so; breaking a ford tile is a
## work beside it (heavy, quicker with a pickaxe) that yields stone and leaves the
## stream's open water; nobody is left standing in it and a walk planned over it stops at its
## edge; then the bridge is planned, built from the bank out and walked; the water is kept by a
## save; routes and the spot lists learn the ford is gone; a village bridges its own ford only
## with the span's materials at home and a way round, laying the bridge the moment the stones
## are up, and is never cut off; the player's household never does it for them.
## tests/test_ford0721.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n";
## `-- --only <name>`.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Bridges := preload("res://sim/systems/bridges.gd")
const Fords := preload("res://sim/systems/fords.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Roads := preload("res://sim/systems/roads.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Places := preload("res://sim/systems/places.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Work := preload("res://sim/systems/work.gd")
const AI := preload("res://sim/systems/ai.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["the_work_in_the_data", "no_bridge_over_a_ford", "breaking_gives_stone_and_leaves_the_stream",
			"tools_make_it_quicker", "nobody_is_left_in_the_water", "then_it_is_bridged_built_and_walked",
			"the_save_keeps_the_water", "routes_and_spots_learn_it", "a_village_waits_for_its_materials",
			"a_village_bridges_its_ford_and_is_never_cut_off", "in_sight_they_do_it_by_hand", "a_pile_on_a_stone_strands_nothing", "the_players_household_leaves_its_fords", "help_says_so"]
	var only := String(Args.parse().get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	w.checks = true
	w.time = int(defs.config.calendar.season_days) * Clock.DAY + 3 * Clock.DAY + 9 * Clock.HOUR   # summer, morning
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	return w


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


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].alive:
			return w.entities[id]
	return null


## The ford crossing nearest `near`: {tiles (along step), ends [low, high], step}, or {}.
func _crossing(w: World, near: Vector2i) -> Dictionary:
	var best := {}
	var best_d := 1 << 30
	for y in range(near.y - 60, near.y + 60):
		for x in range(near.x - 60, near.x + 60):
			var p := Vector2i(x, y)
			if not Fords.is_ford(w, p) or (p - near).length_squared() >= best_d:
				continue
			for d in Bridges.AXES:
				var r: Array = Fords._run(w, p, d, 6)
				if not r.is_empty():
					best = {"tiles": r[0], "ends": r[1], "step": d}
					best_d = (p - near).length_squared()
					break
	return best


## Breaks every ford tile of a crossing as the player would: from the low bank, the furthest
## tile first, standing on the one before it. "" or why not.
func _break_all(w: World, pc, c: Dictionary) -> String:
	var tiles: Array = c.tiles
	for i in range(tiles.size() - 1, -1, -1):
		if not Fords.is_ford(w, tiles[i]):
			continue
		pc.pos = tiles[i - 1] if i > 0 else c.ends[0]
		pc.ai[Fords.AT] = [tiles[i].x, tiles[i].y]   # (the player's own tap would name it; the nearest otherwise)
		var st := Inventory.count(pc.inventory, "stone")
		if st > 0:   # (the stone carried off between rounds)
			Inventory.take(pc.inventory, "stone", st)
			w.ledger_change("stone", -st)
		var why := Commands.apply(w, defs, {"type": "work", "process": "break_ford", "repeat": false})
		if why != "":
			return "breaking %s from %s: %s" % [tiles[i], pc.pos, why]
		for h in 12:
			Sim.run(w, defs, Clock.HOUR)
			_feed(pc)
			if not Fords.is_ford(w, tiles[i]):
				break
		if Fords.is_ford(w, tiles[i]):
			return "the stones at %s are still down after twelve hours" % [tiles[i]]
	pc.ai.erase(Fords.AT)
	return ""


func _bridge_plans(w: World) -> Array:
	return w.plans.filter(func(p): return Bridges.is_bridge(defs, String(p.type)))


## Builds a span's sections from the low bank out, the player standing on what's built.
func _build_span(w: World, pc, c: Dictionary) -> String:
	var at: Vector2i = c.ends[0]
	for t in c.tiles:
		var pl = Building.plan_at(w, defs, t)
		if pl == null:
			return "no section planned at %s" % [t]
		pc.pos = at
		for inp in defs.get_def("structures", "timber_bridge").build.inputs:   # (0.97: a section's inputs from the data: poles and thatch)
			_give(w, pc.inventory, String(inp.item), int(inp.qty))
		_give(w, pc.inventory, "stone", 10)
		var why := Commands.apply(w, defs, {"type": "build", "plan": int(pl.id)})
		if why != "":
			return "building %s from %s: %s" % [t, at, why]
		for h in 14:
			Sim.run(w, defs, Clock.HOUR)
			_feed(pc)
			if Building.get_plan(w, int(pl.id)) == null:
				break
			if pc.action == null or pc.action.type != "build":
				Commands.apply(w, defs, {"type": "build", "plan": int(pl.id)})
		if Building.get_plan(w, int(pl.id)) != null:
			return "the section at %s isn't built in fourteen hours" % [t]
		at = t
	return ""


# --- the checks -------------------------------------------------------------------------------

func the_work_in_the_data() -> String:
	var pid := Fords.process(defs)
	if pid != "break_ford":
		return "a work that breaks fords: %s" % pid
	var d: Dictionary = defs.get_def("processes", pid)
	if String(d.kind) != "clear" or String(d.clears_to) != "stream" or String(d.requires.terrain_tag) != "ford":
		return "beside a ford, to the stream: %s" % [d]
	if defs.get_def("terrain", "stream").walkable or not ("water" in defs.get_def("terrain", "stream").tags):
		return "the stream is the river's open water"
	if not d.outputs.any(func(o): return String(o.item) == "stone"):
		return "it yields stone"
	if Tools.needs_tool(defs, d) or Tools.helping(defs, d).is_empty() or Tools.helping(defs, d).has("maul") or not Tools.helping(defs, d).has("pickaxe"):   # (1.5: the maul is only a weapon)
		return "no tool needed; a pickaxe helps: %s" % [Tools.helping(defs, d)]
	if float(d.labour_minutes) < float(defs.get_def("processes", "quarry_stone").labour_minutes) * 3.0:
		return "heavy work: %s minutes" % d.labour_minutes
	# a ford's own words in the data, and the bridges'
	if not ("ford" in defs.get_def("terrain", "ford").tags):
		return "the ford's stones are a tag of their own"
	return ""


func no_bridge_over_a_ford() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	pc.skills["construction"] = 10.0
	Plans.learn(w, defs, pc, "timber_bridge", "test")
	var c := _crossing(w, pc.pos)
	if c.is_empty():
		return "(a ford near home)"
	for t in c.tiles:
		if not Fords.is_ford(w, t):
			continue
		var why := Building.placement_problem(w, defs, "timber_bridge", t)
		if why != Bridges.FORD_WHY:
			return "a span over the ford's stones at %s is refused with why: %s" % [t, why]
		var said := Commands.apply(w, defs, {"type": "place_plan", "structure": "timber_bridge", "x": t.x, "y": t.y})
		if said.find("break them up first") < 0:
			return "the command says the stones come up first: %s" % said
	if not _bridge_plans(w).is_empty():
		return "nothing was planned"
	# Half the crossing broken: the open water left is no bank to bank span while a ford stands at its end.
	var tiles: Array = c.tiles
	if tiles.size() >= 2:
		w.map.set_terrain(tiles[0], "stream")
		var half := Building.placement_problem(w, defs, "timber_bridge", tiles[0])
		if half != Bridges.FORD_WHY:
			return "a span ending on a ford is refused with why: %s" % half
	return ""


func breaking_gives_stone_and_leaves_the_stream() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var c := _crossing(w, pc.pos)
	var first: Vector2i = c.tiles[0]
	pc.pos = c.ends[0]
	_feed(pc)
	var chk := Work.check(w, defs, pc, "break_ford")
	if chk.why != "" or chk.source != first:
		return "beside the ford, its nearest stone: %s" % [chk]
	if not Work.placed(w, defs, pc, "break_ford"):
		return "the Do sheet offers it beside a ford"
	var stone_before := Inventory.count(pc.inventory, "stone")
	var why := Commands.apply(w, defs, {"type": "work", "process": "break_ford", "repeat": false})
	if why != "":
		return why
	var hours := 0
	while Fords.is_ford(w, first) and hours < 12:
		Sim.run(w, defs, Clock.HOUR)
		_feed(pc)
		hours += 1
	if Fords.is_ford(w, first):
		return "the stones still down after twelve hours"
	if hours < 5:
		return "heavy work: done in %d hours by hand" % hours
	if w.map.terrain_at(first) != "stream" or w.map.walkable(first):
		return "the tile is the stream now: %s" % w.map.terrain_at(first)
	if Inventory.count(pc.inventory, "stone") - stone_before <= 0:
		return "it gave up some stone"
	var worked: Array = w.entities[w.homestead].ai.get("worked", [])
	if not ("%d,%d,stream" % [first.x, first.y]) in worked:
		return "kept in the world's worked ground: %s" % [worked]
	if not w.map.walkable(pc.pos):
		return "the worker stands on ground"
	if not w.events.any(func(ev): return String(ev.kind) == "made" and pc.id in ev.who):
		return "a made event for it"
	return _problems(w)


func tools_make_it_quicker() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var d: Dictionary = defs.get_def("processes", "break_ford")
	var bare := Tools.mult(defs, pc, d)
	_give(w, pc.inventory, "maul", 1)
	var maul := Tools.mult(defs, pc, d)
	_give(w, pc.inventory, "pickaxe", 1)
	var pick := Tools.mult(defs, pc, d)
	if not (bare == 1.0 and maul == 1.0 and pick < maul):   # (1.5: the maul is no tool)
		return "by hand, a maul, an iron pickaxe: %s %s %s" % [bare, maul, pick]
	# and the pickaxe still quarries as it did, the axes as they were (the family keeps its best)
	if Tools.family_of(defs, "pickaxe").get("id", "") != "steel_pickaxe":   # (1.2: steel heads it now; the maul never does)
		return "the pickaxes' family keeps its best, the steel pickaxe, first: %s" % [Tools.family_of(defs, "pickaxe")]
	if absf(float(Tools.helping(defs, defs.get_def("processes", "quarry_stone")).get("pickaxe", 0.0)) - 0.75) > 1e-6:
		return "quarrying unchanged"
	return ""


func nobody_is_left_in_the_water() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var c := _crossing(w, pc.pos)
	var tiles: Array = c.tiles
	if tiles.size() < 2:
		return "(a crossing of two tiles or more)"
	# The player on the ford, the stone underfoot the last of it: they step off onto the bank.
	for i in range(tiles.size() - 1, 0, -1):
		w.map.set_terrain(tiles[i], "stream")
		w.map._rkey = ""
	Pathing.patch_tiles(w.map, tiles, "")
	pc.pos = tiles[0]
	_feed(pc)
	var chk := Work.check(w, defs, pc, "break_ford")
	if chk.why != "" or chk.source != tiles[0]:
		return "the stone underfoot, when it is the only one: %s" % [chk]
	# a housemate standing there too
	var hale = _who(w, "Hale")
	hale.pos = tiles[0]
	hale.action = null
	Commands.apply(w, defs, {"type": "work", "process": "break_ford", "repeat": false})
	for h in 12:
		Sim.run(w, defs, Clock.HOUR)
		_feed(pc)
		_feed(hale)
		if not Fords.is_ford(w, tiles[0]):
			break
	if Fords.is_ford(w, tiles[0]):
		return "(the last stone broken)"
	if pc.pos == tiles[0] or not w.map.walkable(pc.pos) or hale.pos == tiles[0] or not w.map.walkable(hale.pos):
		return "both stepped off onto ground: %s %s" % [pc.pos, hale.pos]
	# A walk planned over a ford that goes before it is walked stops at the water's edge.
	var w2 := _world(7, false)
	var pc2 = w2.pc_entity()
	var c2 := _crossing(w2, pc2.pos)
	var far: Vector2i = c2.ends[1] + c2.step * 2
	pc2.pos = c2.ends[0] - c2.step * 2
	_feed(pc2)
	if Commands.apply(w2, defs, {"type": "walk_to", "x": far.x, "y": far.y}) != "":
		return "(a walk across)"
	var route: Array = pc2.action.path.map(func(q): return Vector2i(q[0], q[1]))
	if not route.has(c2.tiles[0]):
		return "(the walk goes over the ford: %s)" % [route]
	for t in c2.tiles:
		w2.map.set_terrain(t, "stream")
	Pathing.patch_tiles(w2.map, c2.tiles, "")
	Sim.run(w2, defs, Clock.HOUR * 2)
	if not w2.map.walkable(pc2.pos) or c2.tiles.has(pc2.pos):
		return "the walk stopped at the edge: %s" % [pc2.pos]
	return _problems(w)


func then_it_is_bridged_built_and_walked() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	pc.skills["construction"] = 12.0
	Plans.learn(w, defs, pc, "timber_bridge", "test")
	Plans.learn(w, defs, pc, "stone_bridge", "test")
	var c := _crossing(w, pc.pos)
	var tiles: Array = c.tiles
	var before: Array = Pathing.find(w.map, c.ends[0], c.ends[1])
	if before.size() != tiles.size() + 1:
		return "(the ford is the way across: %d)" % before.size()
	var why := _break_all(w, pc, c)
	if why != "":
		return why
	var round: Array = Pathing.find(w.map, c.ends[0], c.ends[1])
	if not round.is_empty() and round.any(func(q): return tiles.has(q)):
		return "with the stones up, no way over: %s" % [round]
	var type := "timber_bridge" if tiles.size() <= int(Bridges.spec(defs, "timber_bridge").max_span) else "stone_bridge"
	pc.pos = c.ends[0]
	if Building.placement_problem(w, defs, type, tiles[0]) != "":
		return "the open water is bridged as any: %s" % Building.placement_problem(w, defs, type, tiles[0])
	var said := Commands.apply(w, defs, {"type": "place_plan", "structure": type, "x": tiles[0].x, "y": tiles[0].y})
	if said != "":
		return "planned: %s" % said
	var sections: Array = _bridge_plans(w)
	if sections.size() < tiles.size() or not tiles.all(func(t): return Building.plan_at(w, defs, t) != null):
		return "a section over each broken stone: %s" % [sections.map(func(p): return p.pos)]
	why = _build_span(w, pc, c)
	if why != "":
		return why
	var across: Array = Pathing.find(w.map, c.ends[0], c.ends[1])
	if across.size() != tiles.size() + 1 or not tiles.all(func(t): return w.bridge_at(t)):
		return "the bridge is the way across: %d (%s)" % [across.size(), across]
	# and it is walked: the player crosses it
	pc.pos = c.ends[0]
	Commands.apply(w, defs, {"type": "walk_to", "x": c.ends[1].x, "y": c.ends[1].y})
	Sim.run(w, defs, Clock.HOUR * 3)
	if pc.pos != c.ends[1]:
		return "walked over: %s" % [pc.pos]
	return _problems(w)


func the_save_keeps_the_water() -> String:
	var w := _world(7, true)
	var pc = w.pc_entity()
	var c := _crossing(w, pc.pos)
	var why := _break_all(w, pc, c)
	if why != "":
		return why
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	var w2: World = r.world
	if w2 == null:
		return "the round trip: %s" % [r]
	w2.checks = true
	w2._defs = defs
	for t in c.tiles:
		if w2.map.terrain_at(t) != "stream" or w2.map.walkable(t):
			return "a loaded world has the stream at %s: %s" % [t, w2.map.terrain_at(t)]
	if _form(w) != _form(w2):
		return "the save form round-trips"
	var way: Array = Pathing.find(w2.map, c.ends[0], c.ends[1])
	if way.any(func(q): return c.tiles.has(q)):
		return "a loaded world's routes don't wade where the ford was"
	Sim.run(w, defs, Clock.DAY)
	Sim.run(w2, defs, Clock.DAY)
	if _form(w) != _form(w2):
		return "a day on, the reloaded world is the same"
	return _problems(w2)


func routes_and_spots_learn_it() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var c := _crossing(w, pc.pos)
	var tiles: Array = c.tiles
	AI._drink_spots.clear()   # (the spot lists are kept by map id: another check's world may have broken this ford)
	AI._drink_cells.clear()
	AI._drink_warm.clear()
	AI._candidates.clear()
	# Every cache warmed with the ford in it first: the route grid, the lie of the land, the drink
	# and fishing spots (the spot lists are the ground as first held).
	var a: Vector2i = c.ends[0] - c.step * 3
	var b: Vector2i = c.ends[1] + c.step * 3
	if not w.map.walkable(a) or not w.map.walkable(b):
		a = c.ends[0]
		b = c.ends[1]
	Pathing.find(w.map, a, b)
	Roads.stage(w.map, a, b)
	var fords: Array = tiles.filter(func(t): return Fords.is_ford(w, t))
	var f0: Vector2i = fords[0]
	var near_spot := AI.nearest_drink_spot(w, defs, f0)
	if near_spot != f0:
		return "(the ford itself is the nearest drink spot from it: %s)" % [near_spot]
	var fish := AI._nearest_tag_spot(w, defs, f0, "water", "catch_fish")
	var why := _break_all(w, pc, c)
	if why != "":
		return why
	var way: Array = Pathing.find(w.map, a, b)
	if way.any(func(q): return tiles.has(q)):
		return "the route grid knows the ford is gone"
	var staged: Array = Roads.stage(w.map, a, b)
	if staged.any(func(q): return tiles.has(q)):
		return "the lie of the land knows it too"
	if not Roads.reachable(w.map, a, b) and not way.is_empty():
		return "reachable agrees with the route"
	var drink := AI.nearest_drink_spot(w, defs, f0)
	if drink.x < 0 or not w.map.walkable(drink) or tiles.has(drink):
		return "the nearest drink spot is ground: %s" % [drink]
	var fish2 := AI._nearest_tag_spot(w, defs, f0, "water", "catch_fish")
	if fish2.x >= 0 and (not w.map.walkable(fish2) or tiles.has(fish2)):
		return "a fishing spot is ground: %s (was %s)" % [fish2, fish]
	return ""


## Eastmere's road crosses the river east of it by a ford with a way round: a village that knows a
## bridge's plan bridges it, but only with the span's materials at home.
func _eastmere(w: World) -> Dictionary:
	var area := Places.area(w, "eastmere")
	# Open water by home with no crossing near is bridged first (the household's wants, Bridges.want):
	# the fixture takes it out of the reckoning (rock where it was: no crossing, no water to bridge).
	for k in 6:
		var at := Bridges.site(w, defs, "timber_bridge", area)
		if at.x < 0:
			break
		if k == 0:
			var e0 = Places.members(w, "eastmere")[0]
			e0.skills["construction"] = 12.0
			Plans.learn(w, defs, e0, "timber_bridge", "test")
			if not Fords.job(w, defs, e0).is_empty() or Fords.sites(w, defs, area).is_empty():
				return {"why": "open water by home to bridge comes before a ford"}
		var sp := Bridges.span(w, defs, "timber_bridge", at)
		for t in sp.tiles:
			w.map.set_terrain(t, "rock")
		Pathing.patch_tiles(w.map, sp.tiles, "")
	var sites := Fords.sites(w, defs, area)
	if sites.is_empty():
		return {}
	var members: Array = Places.members(w, "eastmere")
	if members.is_empty():
		return {}
	var e = members[0]
	e.skills["construction"] = 12.0
	Plans.learn(w, defs, e, "timber_bridge", "test")
	return {"area": area, "site": sites[0], "e": e, "members": members}


func a_village_waits_for_its_materials() -> String:
	var w := _world(7, true)
	var em := _eastmere(w)
	if em.is_empty() or em.has("why"):
		return String(em.get("why", "(Eastmere's ford)"))
	for s in Fords.sites(w, defs, em.area):
		var closed: Array = s[1]
		if Pathing.find_avoiding(w.map, s[2][0], s[2][1], closed).is_empty():
			return "a site listed with no way round: %s" % [s]
		if int(s[0]) < Bridges.GAIN_MIN:
			return "a site listed under the bridge rule's gain: %s" % [s]
	var e = em.e
	if not Fords.job(w, defs, e).is_empty():
		return "no materials at home, no stones broken: %s" % [Fords.job(w, defs, e)]
	var other = em.members[1] if em.members.size() > 1 else null
	if other != null and not Fords.job(w, defs, other).is_empty():
		return "nobody who can't lay a bridge breaks a ford"
	# Run the day step a week: nothing broken.
	var fords_before: Array = em.site[1].filter(func(t): return Fords.is_ford(w, t))
	w.skipping = true
	Chronicle.run_days(w, defs, 7)
	if not fords_before.all(func(t): return Fords.is_ford(w, t)):
		return "nothing broken without the materials"
	return ""


func a_village_bridges_its_ford_and_is_never_cut_off() -> String:
	var w := _world(7, true)
	var em := _eastmere(w)
	if em.is_empty() or em.has("why"):
		return String(em.get("why", "(Eastmere's ford)"))
	var e = em.e
	var tiles: Array = em.site[1]
	var ends: Array = em.site[2]
	var store = Places.store(w, defs, e, em.area)
	if store == null:
		return "(Eastmere's store)"
	# 1.2: the span's poles and thatch and some over. With only 4 over, the household's other builds
	# took a few poles before the one who knows the plan had a spare day, the span was no longer all
	# at home, and the ford waited until an axe felled more. On rel100 a passing trader sold Eastmere
	# an axe (worth 2 then) and it bridged on day 29; on 1.2 the draws moved, no axe came, and the
	# poles never came back. The bridge is the measure here, not who sells an axe.
	_give(w, store.storage, "poles", 12 * tiles.size() + 40)
	_give(w, store.storage, "thatch", 6 * tiles.size() + 20)   # (0.97: a timber section is 12 poles and 6 thatch)
	for it in [["dried_meat", 200], ["firewood", 120], ["water", 60]]:
		_give(w, store.storage, String(it[0]), int(it[1]))
	var j := Fords.job(w, defs, e)
	if j.is_empty() or String(j.get("pid", "")) != "break_ford":
		return "with the span's poles at home, the one who knows the plan breaks the ford: %s" % [j]
	if not tiles.has(Vector2i(j.target)) or not w.map.walkable(Vector2i(j.stand)):
		return "a stone of the crossing, from ground: %s" % [j]
	# The bubble offers it as an option by day.
	var opt := Fords.option(w, defs, e)
	if String(opt.get("name", "")) != "ford":
		return "an option for the AI: %s" % [opt]
	# The day step (and tier 3) does it: a way across every day, the bridge laid once the stones are up.
	w.skipping = true
	var laid := false
	var cut := -1
	var stone_before := Places.count_at(w, defs, em.area, "stone")
	for d in 40:
		Chronicle.run_days(w, defs, 1)
		if Pathing.find(w.map, ends[0], ends[1]).is_empty():
			cut = d
			break
		laid = laid or _bridge_plans(w).any(func(p): return String(p.get("home", "")) == "eastmere")
		if tiles.all(func(t): return w.bridge_at(t)) and _bridge_plans(w).is_empty():
			break
	if cut >= 0:
		return "the banks cut apart on day %d" % cut
	if tiles.any(func(t): return Fords.is_ford(w, t)):
		return "the stones broken up: %s" % [tiles.map(func(t): return w.map.terrain_at(t))]
	if not laid and not tiles.all(func(t): return w.bridge_at(t)):
		return "the bridge laid the moment the stones were up"
	if not tiles.all(func(t): return w.bridge_at(t)):
		return "over forty days Eastmere raises its bridge: %s" % [_bridge_plans(w).map(func(p): return [p.pos, p.delivered, p.labour])]
	if Pathing.find(w.map, ends[0], ends[1]).size() != tiles.size() + 1:
		return "the bridge is the way across"
	if w.entities[int(w.place_ids["eastmere"])].ai.has(Fords.KEY):
		return "the crossing under way is done with"
	if Places.count_at(w, defs, em.area, "stone") <= stone_before and not w.events.any(func(ev): return String(ev.kind) == "made" and String(ev.data.get("process", "")) == "break_ford"):
		return "the stone came home"
	return _problems(w)


## The bubble: the player at Eastmere's crossing, the crossing begun (a chore until then: Eastmere's
## builds and herds come first by day), the villager who knows the plan walks to the stones, breaks
## them a tile a round from the far end back to the home bank, and lays the bridge.
## 1.1: a breaker whose pack is full sets the stone down on the ford where they stand; that pile
## barred the next stone, so the one underfoot was broken instead and the last was left in open
## water, out of reach, and the span was never laid. A pile is no bar now: it goes onto the
## step-off ground as its stone comes up. A stone barred by a building or a plan is waited on,
## not swapped for the one underfoot.
func a_pile_on_a_stone_strands_nothing() -> String:
	var w := _world(7, true)
	var em := _eastmere(w)
	if em.is_empty() or em.has("why"):
		return String(em.get("why", "(Eastmere's ford)"))
	var e = em.e
	var tiles: Array = em.site[1]
	if tiles.size() < 2:
		return "(a crossing of two stones or more)"
	var t0: Vector2i = tiles[0]
	var t1: Vector2i = tiles[1]
	e.pos = t0
	e.ai[Fords.AT] = [t1.x, t1.y]
	# a stone barred by a building: waited on, not swapped for the one underfoot
	var torch: Dictionary = w.add_structure(defs, "standing_torch", t1)
	w.index_structures(defs)
	var barred: Dictionary = Fords.source(w, defs, e)
	if barred.get("source") != null:
		return "a barred stone is waited on, not another broken from underfoot (%s)" % [barred]
	w.structures.erase(torch)
	w.index_structures(defs)
	# a pile is no bar, and goes onto the step-off ground with its stone
	var pile: Dictionary = w.add_structure(defs, Commands.loose_kind(defs), t1)
	pile.storage.append({"item": "stone", "qty": 1, "spoil": 0.0})
	w.ledger_change("stone", 1)
	w.index_structures(defs)
	var src: Dictionary = Fords.source(w, defs, e)
	if src.get("source") != t1:
		return "the stone with a pile on it is the one broken, not the one underfoot (%s)" % [src]
	Work.work_out(w, defs, t1, String(defs.get_def("processes", Fords.process(defs)).get("clears_to", "")))
	if Fords.is_ford(w, t1):
		return "the stone should be up"
	if Commands.pile_at(w, defs, t1) != null:
		return "no pile left on open water"
	var landed := false
	for s in w.structures:
		if Commands.is_loose(defs, s) and Inventory.count(s.storage, "stone") >= 1 and w.map.walkable(Vector2i(int(s.pos[0]), int(s.pos[1]))):
			landed = true
	if not landed:
		return "the pile should be on the step-off ground"
	return _problems(w)


func in_sight_they_do_it_by_hand() -> String:
	var w := _world(7, true)
	var em := _eastmere(w)
	if em.is_empty() or em.has("why"):
		return String(em.get("why", "(Eastmere's ford)"))
	var e = em.e
	var tiles: Array = em.site[1]
	var ends: Array = em.site[2]
	var store = Places.store(w, defs, e, em.area)
	_give(w, store.storage, "poles", 12 * tiles.size() + 4)
	_give(w, store.storage, "thatch", 6 * tiles.size() + 4)   # (0.97: a timber section is 12 poles and 6 thatch)
	for it in [["dried_meat", 200], ["firewood", 120], ["water", 60]]:
		_give(w, store.storage, String(it[0]), int(it[1]))
	_give(w, e.inventory, "pickaxe", 1)
	var j0 := Fords.job(w, defs, e)
	if j0.is_empty():
		return "(a job at the crossing)"
	Fords._begin(w, e, j0)
	if float(Fords.option(w, defs, e).get("score", 0.0)) < 0.36:
		return "begun, it comes before the chores: %s" % [Fords.option(w, defs, e)]
	var pc = w.pc_entity()
	pc.pos = ends[1] + (ends[1] - ends[0]).sign() * 3
	if not w.map.walkable(pc.pos):
		pc.pos = ends[1]
	var broken := 0
	var cut := false
	var laid := false
	for h in 24 * 5:
		Sim.run(w, defs, Clock.HOUR)
		_feed(pc)
		for m in em.members:
			_feed(m)
		if e.tier != 1:
			return "(%s in the bubble: tier %d)" % [e.name, e.tier]
		broken = tiles.filter(func(t): return not Fords.is_ford(w, t)).size()
		if Pathing.find(w.map, ends[0], ends[1]).is_empty():
			cut = true
			break
		laid = laid or not _bridge_plans(w).is_empty()
		if laid:
			break
	if cut:
		return "the banks cut apart"
	if broken < tiles.size() or not laid:
		return "in five days, %d of %d stones broken, bridge laid %s; %s's goal %s at %s" % [broken, tiles.size(), laid, e.name, e.ai.get("goal", ""), e.pos]
	if not tiles.all(func(t): return Building.plan_at(w, defs, t) != null):
		return "the span laid over the crossing: %s" % [_bridge_plans(w).map(func(p): return p.pos)]
	return _problems(w)


func the_players_household_leaves_its_fords() -> String:
	var w := _world(7, true)
	var area := Places.area(w, "homestead")
	var hale = _who(w, "Hale")
	hale.skills["construction"] = 12.0
	Plans.learn(w, defs, hale, "timber_bridge", "test")
	var store = Places.store(w, defs, hale, area)
	_give(w, store.storage, "poles", 120)
	_give(w, store.storage, "thatch", 60)
	if not Fords.job(w, defs, hale).is_empty():
		return "the player's household never breaks a ford: %s" % [Fords.job(w, defs, hale)]
	var c := _crossing(w, w.pc_entity().pos)
	w.skipping = true
	Chronicle.run_days(w, defs, 5)
	if not c.tiles.any(func(t): return Fords.is_ford(w, t)):
		return "the homestead's ford is still there"
	return ""


func help_says_so() -> String:
	var b := Help.text("building", defs)
	if not b.contains("Break up the ford") or not b.contains("%d hours" % roundi(float(defs.get_def("processes", "break_ford").labour_minutes) / 60.0)):
		return "Help's bridges say how a ford is broken up first"
	var notes := String(defs.get_def("structures", "timber_bridge").get("notes", ""))
	if notes.find("ford") < 0:
		return "the bridge's notes say so"
	return ""
