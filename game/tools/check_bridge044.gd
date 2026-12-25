extends SceneTree
## 0.44: bridges (systems/bridges.gd; data/structures/spans.json). tests/test_bridge044.py runs it:
##   godot --headless --path game --script res://tools/check_bridge044.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Bridges := preload("res://sim/systems/bridges.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Ruins := preload("res://sim/systems/ruins.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	fixtures = Args.parse().get("fixtures", "")
	var failed := 0
	for name in ["two_kinds_and_both_need_a_plan", "the_plans_are_found_exploring", "a_span_is_laid_bank_to_bank",
			"built_from_the_bank_out_and_crossed", "a_long_span_goes_out_a_section_at_a_time", "a_stone_bridge_is_quicker_underfoot", "the_save_keeps_it_and_the_way_across",
			"housemates_build_the_players_bridge", "a_household_lays_one_where_it_saves_the_walk", "journeys_away_use_it",
			"not_taken_down_from_under_anyone", "old_worlds_load", "a_bridge_far_from_home_is_the_players_own"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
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
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].alive:
			return w.entities[id]
	return null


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


func _feed(w: World, e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


func _run(w: World, seconds: int, fed := []) -> void:
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for e in fed:
			_feed(w, e)
		seconds -= s


## A crossing of the stream near `near`: a straight run of 2 water tiles, bank to bank, east to
## west, with no ford close (the walk round is more than `min_walk` tiles): {west, tiles, east}.
func _crossing(w: World, near: Vector2i, min_walk := 20) -> Dictionary:
	var best := {}
	var best_d := 1 << 30
	for y in range(near.y - 30, near.y + 30):
		for x in range(near.x - 30, near.x + 30):
			var a := Vector2i(x, y)
			if not (w.map.walkable(a) and Bridges.water(w, a + Vector2i(1, 0)) and Bridges.water(w, a + Vector2i(2, 0)) and w.map.walkable(a + Vector2i(3, 0))):
				continue
			if w.structure_at(a) != null or w.structure_at(a + Vector2i(3, 0)) != null:
				continue
			if Bridges.shallow(w, a) or Bridges.shallow(w, a + Vector2i(3, 0)):
				continue   # 0.91.1: dry banks (four ways, the walk round a ford's shallows passes 20 too, and a span carries on over shallows)
			var d := (a - near).length_squared()
			if d >= best_d:
				continue
			var round: Array = Pathing.find(w.map, a, a + Vector2i(3, 0))
			if round.size() > min_walk:
				best = {"west": a, "tiles": [a + Vector2i(1, 0), a + Vector2i(2, 0)], "east": a + Vector2i(3, 0)}
				best_d = d
	return best


func _learn(w: World, e, type: String, level := 10.0) -> void:
	e.skills["construction"] = maxf(float(e.skills.get("construction", 0.0)), level)
	Plans.learn(w, defs, e, type, "test")


func _site(w: World, type: String):
	for s in w.structures:
		if s.type == type:
			return s
	return null


func _beside_site(w: World, s: Dictionary) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	for y in range(int(s.pos[1]), int(s.pos[1]) + int(fp[1])):
		for x in range(int(s.pos[0]), int(s.pos[0]) + int(fp[0])):
			if w.map.walkable(Vector2i(x, y)):
				return Vector2i(x, y)
	return Places.free_beside(w, Rect2i(s.pos[0], s.pos[1], fp[0], fp[1]), Vector2i(s.pos[0], s.pos[1]))


func _bridge_plans(w: World) -> Array:
	return w.plans.filter(func(p): return Bridges.is_bridge(defs, String(p.type)))


## Builds a section with the player standing at `at`: materials from the pack, then the hours.
func _build_section(w: World, pc, at: Vector2i, plan: Dictionary) -> String:
	pc.pos = at
	for inp in defs.get_def("structures", plan.type).build.inputs:   # (0.97: whatever a section takes, read from the data)
		_give(w, pc.inventory, String(inp.item), int(inp.qty))
	var why := Commands.apply(w, defs, {"type": "build", "plan": int(plan.id)})
	if why != "":
		return why
	for i in 12:
		_run(w, Clock.HOUR, [pc])
		if Building.get_plan(w, int(plan.id)) == null:
			return ""
		if pc.action == null or pc.action.type != "build":
			Commands.apply(w, defs, {"type": "build", "plan": int(plan.id)})
	return "the section isn't built in twelve hours"


# --- the checks -------------------------------------------------------------------------

func two_kinds_and_both_need_a_plan() -> String:
	var kinds := Bridges.kinds(defs)
	if kinds.size() != 2 or kinds[0] != "stone_bridge" or kinds[1] != "timber_bridge":
		return "two bridges, the stone one the sturdier: %s" % [kinds]
	for k in kinds:
		if not Plans.needs_plan(defs, k) or defs.get_def("structures", k).footprint != [1, 1]:
			return "%s: a plan to learn, a tile a section" % k
	var t := Bridges.spec(defs, "timber_bridge")
	var s := Bridges.spec(defs, "stone_bridge")
	if not (float(s.move_cost) < float(t.move_cost) and int(s.max_span) > int(t.max_span)):
		return "stone is quicker underfoot and spans further: %s %s" % [t, s]
	if Buildings.purpose(defs, "timber_bridge") == "":
		return "the Build tab says what it's for"
	return ""


func the_plans_are_found_exploring() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	pc.skills["construction"] = 10.0
	var cross := _crossing(w, pc.pos)
	if cross.is_empty():
		return "(a crossing near home)"
	if Commands.apply(w, defs, {"type": "place_plan", "structure": "timber_bridge", "x": cross.tiles[0].x, "y": cross.tiles[0].y}).find("don't know") < 0:
		return "nobody can lay a bridge before its plan is found"
	if not _bridge_plans(w).is_empty():
		return "(nothing laid)"
	# The old mill holds the timber bridge (its other plans known, so its plan find is the bridge's).
	for pair in [["old_mill", "timber_bridge", ["granary", "workshop"]], ["masons_ruin", "stone_bridge", ["stone_storehouse", "stone_granary", "workshop", "stone_watchtower"]]]:
		var site = _site(w, String(pair[0]))
		if site == null:
			return "(the %s stands)" % pair[0]
		var held := false
		for f in defs.get_def("structures", String(pair[0])).finds:
			held = held or String(pair[1]) in f.get("plans", [])
		if not held:
			return "the %s holds the %s's plan" % pair.slice(0, 2)
		for other in pair[2]:
			Plans.learn(w, defs, pc, String(other), "test")
		pc.pos = _beside_site(w, site)
		if Ruins.refusal(w, defs, pc) != "":
			return "(searching the %s: %s)" % [pair[0], Ruins.refusal(w, defs, pc)]
		while not Ruins.picked_over(defs, site):
			Ruins.search(w, defs, pc)
		if not Plans.knows(pc, String(pair[1])):
			return "searched out, the %s gives the %s's plan" % pair.slice(0, 2)
	pc.pos = cross.west
	var why := Commands.apply(w, defs, {"type": "place_plan", "structure": "timber_bridge", "x": cross.tiles[0].x, "y": cross.tiles[0].y})
	if why != "" or _bridge_plans(w).size() != 2:
		return "once found, a bridge is laid: %s" % why
	# And it can be taught, as any plan.
	var w2 := _world(7, true)
	var hale = _who(w2, "Hale")
	var pc2 = w2.pc_entity()
	_learn(w2, hale, "timber_bridge")
	if not "timber_bridge" in Plans.teachable(hale, pc2):
		return "a known bridge plan can be taught"
	return _problems(w)


func a_span_is_laid_bank_to_bank() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	_learn(w, pc, "timber_bridge")
	var cross := _crossing(w, pc.pos)
	# Not on dry land, not across the mere.
	var dry: Vector2i = cross.west + Vector2i(-6, 0)
	while Bridges.water(w, dry) or not w.map.walkable(dry) or Bridges.any_near(w, defs, "timber_bridge", dry, 1):
		dry += Vector2i(-1, 0)
	if Building.placement_problem(w, defs, "timber_bridge", dry) == "":
		return "a bridge on dry land away from water"
	var mere := Vector2i(-1, -1)
	var area := Places.area(w, "eastmere")
	for y in range(area.position.y - 40, area.position.y + 40):
		for x in range(area.position.x, area.end.x + 30):
			var p := Vector2i(x, y)
			var all_water := true
			for dx in range(-6, 7):
				all_water = all_water and Bridges.water(w, p + Vector2i(dx, 0))
			for dy in range(-6, 7):
				all_water = all_water and Bridges.water(w, p + Vector2i(0, dy))
			if all_water:
				mere = p
				break
		if mere.x >= 0:
			break
	if mere.x < 0:
		return "(the mere's open water)"
	if Building.placement_problem(w, defs, "timber_bridge", mere).find("Too wide") < 0:
		return "the mere is too wide to bridge: %s" % Building.placement_problem(w, defs, "timber_bridge", mere)
	# From a bank tile or a water tile, the same span.
	var from_bank := Bridges.span(w, defs, "timber_bridge", cross.west)
	var from_water := Bridges.span(w, defs, "timber_bridge", cross.tiles[1])
	if from_bank.get("tiles", []) != cross.tiles or from_water.get("tiles", []) != cross.tiles or String(from_bank.get("axis", "")) != "x":
		return "the span is the run of water, bank to bank: %s %s want %s" % [from_bank, from_water, cross.tiles]
	pc.pos = cross.east   # laid from the east: its first section is by the east bank
	if Commands.apply(w, defs, {"type": "place_plan", "structure": "timber_bridge", "x": cross.tiles[0].x, "y": cross.tiles[0].y}) != "":
		return "laid"
	var pl := _bridge_plans(w)
	if pl.size() != 2 or Vector2i(pl[0].pos[0], pl[0].pos[1]) != cross.tiles[1] or String(pl[0].get("axis", "")) != "x" \
			or int(pl[0].span) != int(pl[0].id) or int(pl[1].span) != int(pl[0].id) or String(pl[0].get("home", "")) != "homestead":
		return "two sections, from the bank nearest who laid it, one span, for home: %s" % [pl]
	for p in pl:
		if w.map.walkable(Vector2i(p.pos[0], p.pos[1])):
			return "a plan over water is not walkable"
	if not Bridges.workable(w, defs, pl[0]) or Bridges.workable(w, defs, pl[1]) and Vector2i(pl[1].pos[0], pl[1].pos[1]).distance_to(cross.west) > 1.5:
		return "the first section is worked from the bank"
	if Pathing.find(w.map, cross.west, cross.east).size() <= 20:
		return "(the walk round is long before it's built)"
	if Building.placement_problem(w, defs, "timber_bridge", cross.tiles[0]) == "":
		return "nothing more on a laid span"
	# The pad can't step onto the plan.
	pc.pos = cross.west
	Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	_run(w, 5 * 60)
	if pc.pos != cross.west:
		return "the pad stepped onto a plan over water: %s" % pc.pos
	return _problems(w)


func built_from_the_bank_out_and_crossed() -> String:
	var w := _world(7, false)
	_season(w, 1, 2, 9)
	var pc = w.pc_entity()
	_learn(w, pc, "timber_bridge")
	var cross := _crossing(w, pc.pos)
	pc.pos = cross.west
	Commands.apply(w, defs, {"type": "place_plan", "structure": "timber_bridge", "x": cross.tiles[0].x, "y": cross.tiles[0].y})
	var pl := _bridge_plans(w)
	var first: Dictionary = pl[0]
	var second: Dictionary = pl[1]
	if not Bridges.workable(w, defs, second):
		return "on a stream two wide, each section touches a bank"
	var why := _build_section(w, pc, cross.west, first)
	if why != "":
		return "the first section: " + why
	if not w.map.walkable(cross.tiles[0]) or w.map.walkable(cross.tiles[1]):
		return "the built section is walkable, the planned one not"
	if not Bridges.workable(w, defs, second):
		return "the second section is worked from the first"
	why = _build_section(w, pc, cross.tiles[0], second)   # standing on the first section
	if why != "":
		return "the second section: " + why
	var way: Array = Pathing.find(w.map, cross.west, cross.east)
	if way.size() != 3 or not cross.tiles[0] in way or not cross.tiles[1] in way:
		return "the way across is over the bridge: %s" % [way]
	if absf(w.map.move_cost(cross.tiles[0]) - 1.0) > 0.001:
		return "a timber bridge is walked at a walking pace: %s" % w.map.move_cost(cross.tiles[0])
	var built := w.structures.filter(func(s): return String(s.type) == "timber_bridge")
	if built.size() != 2 or built.any(func(s): return String(s.get("axis", "")) != "x"):
		return "two sections standing, running east-west: %s" % [built]
	var told := w.events.filter(func(ev): return String(ev.kind) == "built" and String(ev.data.get("type", "")) == "timber_bridge")
	if told.size() != 2 or w.homestead_history.any(func(ev): return String(ev.kind) == "built"):
		return "each section is built, and the history (0.82: only the main points) tells of no building: %d, %s" % [told.size(), w.homestead_history.map(func(ev): return ev.kind)]
	# Walk across: the player, then a villager's route.
	pc.pos = cross.west
	if Commands.apply(w, defs, {"type": "walk_to", "x": cross.east.x, "y": cross.east.y}) != "":
		return "a walk across"
	var t0 := w.time
	_run(w, 10 * 60, [pc])
	if pc.pos != cross.east:
		return "the player walks across in minutes: at %s after %d s" % [pc.pos, w.time - t0]
	return _problems(w)


func a_long_span_goes_out_a_section_at_a_time() -> String:
	var w := _world(7, false)
	_season(w, 1, 2, 9)
	var pc = w.pc_entity()
	_learn(w, pc, "timber_bridge")
	var cross := _crossing(w, pc.pos)
	# Widen the stream here (a test's own ground): four tiles of water, bank to bank.
	for dy in range(-1, 2):
		for dx in [3, 4]:
			w.map.set_terrain(cross.west + Vector2i(dx, dy), "stream")
	var far: Vector2i = cross.west + Vector2i(5, 0)
	if not w.map.walkable(far):
		return "(the far bank)"
	pc.pos = cross.west
	if Commands.apply(w, defs, {"type": "place_plan", "structure": "timber_bridge", "x": cross.west.x + 1, "y": cross.west.y}) != "":
		return "laid four wide"
	var pl := _bridge_plans(w)
	if pl.size() != 4:
		return "four sections: %d" % pl.size()
	var third: Dictionary = pl[2]
	if Bridges.workable(w, defs, third) or not Bridges.workable(w, defs, pl[0]) or not Bridges.workable(w, defs, pl[3]):
		return "the middle waits; the ends are worked from their banks"
	# A villager's choice of plan skips one that can't be reached yet.
	if Priorities.home_plan(w, defs, Places.area(w, "homestead")) != null and not Bridges.workable(w, defs, Priorities.home_plan(w, defs, Places.area(w, "homestead"))):
		return "the household's plan is one that can be worked"
	var why := _build_section(w, pc, cross.west, pl[0])
	if why != "":
		return why
	why = _build_section(w, pc, cross.west + Vector2i(1, 0), pl[1])   # out on the first section
	if why != "":
		return why
	if not Bridges.workable(w, defs, third):
		return "with the second standing, the third can be worked from it"
	why = _build_section(w, pc, cross.west + Vector2i(2, 0), third)
	if why != "":
		return why
	why = _build_section(w, pc, cross.west + Vector2i(3, 0), pl[3])
	if why != "":
		return why
	if Pathing.find(w.map, cross.west, far).size() != 5:
		return "four sections and the bank: five steps across: %s" % [Pathing.find(w.map, cross.west, far)]
	return _problems(w)


func a_stone_bridge_is_quicker_underfoot() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	_learn(w, pc, "stone_bridge", 12.0)
	var cross := _crossing(w, pc.pos)
	pc.pos = cross.west
	if Commands.apply(w, defs, {"type": "place_plan", "structure": "stone_bridge", "x": cross.tiles[0].x, "y": cross.tiles[0].y}) != "":
		return "laid"
	for p in _bridge_plans(w):
		var why := _build_section(w, pc, Places.free_beside(w, Rect2i(p.pos[0], p.pos[1], 1, 1), pc.pos, true), p)
		if why != "":
			return why
	if w.map.move_cost(cross.tiles[0]) >= 1.0 or w.map.move_cost(cross.tiles[0]) > w.map.move_cost(cross.west):
		return "quicker than open ground: %s" % w.map.move_cost(cross.tiles[0])
	# A skill too low for stone says so.
	var w2 := _world(7, false)
	var pc2 = w2.pc_entity()
	Plans.learn(w2, defs, pc2, "stone_bridge", "test")
	pc2.skills["construction"] = 2.0
	if Plans.place_refusal(defs, pc2, "stone_bridge").find("construction") < 0:
		return "a stone bridge wants a mason's hand"
	return _problems(w)


func the_save_keeps_it_and_the_way_across() -> String:
	var w := _world(7, true)
	_season(w, 1, 2, 9)
	var pc = w.pc_entity()
	_learn(w, pc, "timber_bridge")
	var cross := _crossing(w, pc.pos)
	pc.pos = cross.west
	Commands.apply(w, defs, {"type": "place_plan", "structure": "timber_bridge", "x": cross.tiles[0].x, "y": cross.tiles[0].y})
	var pl := _bridge_plans(w)
	var why := _build_section(w, pc, cross.west, pl[0])
	if why != "":
		return why
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	var w2: World = r.world
	if w2 == null:
		return "the round trip: %s" % [r]
	w2.checks = true
	w2._defs = defs
	if _form(w) != _form(w2):
		var a := _form(w)
		var b := _form(w2)
		var i := 0
		while i < mini(a.length(), b.length()) and a[i] == b[i]:
			i += 1
		return "the save form round-trips: ...%s... vs ...%s..." % [a.substr(maxi(0, i - 120), 240), b.substr(maxi(0, i - 120), 240)]
	if not w2.map.walkable(cross.tiles[0]) or w2.map.walkable(cross.tiles[1]) or not w2.bridge_at(cross.tiles[0]):
		return "a loaded world has its section and not its plan to walk on"
	var left := _bridge_plans(w2)
	if left.size() != 1 or String(left[0].get("axis", "")) != "x" or String(left[0].get("home", "")) != "homestead" or int(left[0].span) != int(pl[0].id):
		return "the plan keeps its way, span and home: %s" % [left]
	_run(w, Clock.DAY)
	_run(w2, Clock.DAY)
	if _form(w) != _form(w2):
		return "a day on, the reloaded world is the same"
	# The far section built in the reloaded world: the way across is over it.
	var why2 := _build_section(w2, w2.pc_entity(), cross.tiles[0], _bridge_plans(w2)[0]) if not _bridge_plans(w2).is_empty() else ""
	if why2 != "":
		return why2
	if Pathing.find(w2.map, cross.west, cross.east).size() != 3:
		return "after loading, the bridge is the way across: %s" % [Pathing.find(w2.map, cross.west, cross.east)]
	return _problems(w2)


func housemates_build_the_players_bridge() -> String:
	var w := _world(7, true)
	_season(w, 1, 3, 8)
	var pc = w.pc_entity()
	_learn(w, pc, "timber_bridge")
	var home := Places.area(w, "homestead")
	var cross := _crossing(w, home.get_center())
	pc.pos = cross.west
	if Commands.apply(w, defs, {"type": "place_plan", "structure": "timber_bridge", "x": cross.tiles[0].x, "y": cross.tiles[0].y}) != "":
		return "laid"
	var pl := _bridge_plans(w)
	if pl.any(func(p): return not Building.of_home(w, p, home)):
		return "a bridge the player lays is a home plan: %s" % [pl]
	if Priorities.home_plan(w, defs, home) != pl[0]:
		return "the household's plan is its first section"
	# Plenty laid by, poles in the store: nothing more pressing than the bridge.
	var hut = Places.store(w, defs, pc, home)
	for it in [["dried_meat", 300], ["firewood", 200], ["water", 120], ["poles", 30]]:
		_give(w, hut.storage, String(it[0]), int(it[1]))
	pc.pos = home.get_center()
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY   # (no offers to the player just now)
	var helpers := {}
	for h in 72:
		_run(w, Clock.HOUR, [pc])
		for ev in w.events:
			if String(ev.kind) in ["built", "delivered"] and not ev.who.is_empty() and int(ev.who[0]) != pc.id:
				helpers[int(ev.who[0])] = true
		if _bridge_plans(w).is_empty():
			break
	if helpers.is_empty():
		return "the housemates bring poles to it and build it: plans left %s" % [_bridge_plans(w).map(func(p): return [p.pos, p.delivered, p.labour])]
	if not _bridge_plans(w).is_empty():
		return "in three days the housemates have the bridge up: %s" % [_bridge_plans(w).map(func(p): return [p.pos, p.delivered, p.labour])]
	if Pathing.find(w.map, cross.west, cross.east).size() != 3:
		return "and it's the way across"
	return _problems(w)


func a_household_lays_one_where_it_saves_the_walk() -> String:
	var w := _world(7, true)
	_season(w, 1, 3, 10)
	# The homestead has its ford: Hale, who knows the plan, sees no need.
	var hale = _who(w, "Hale")
	_learn(w, hale, "timber_bridge")
	var area := Places.area(w, "homestead")
	var bw := Buildings.want(w, defs, "homestead", area, Priorities.members(w, "homestead"), false)
	if Bridges.is_bridge(defs, String(bw.get("type", ""))):
		return "a home with a ford by it wants no bridge: %s" % [bw]
	# The hermitage has none: the stream between it and everything else is a long way round.
	var maud = _who(w, "Maud")
	if maud == null:
		return "(Maud)"
	_learn(w, maud, "timber_bridge", 5.0)
	var harea := Places.area(w, "hermitage")
	var members := Priorities.members(w, "hermitage")
	bw = Buildings.want(w, defs, "hermitage", harea, members, false)
	if String(bw.get("type", "")) != "timber_bridge":
		return "the hermitage wants a bridge once Maud knows how: %s" % [bw]
	var at := Bridges.site(w, defs, "timber_bridge", harea)
	var sp := Bridges.span(w, defs, "timber_bridge", at)
	var banks: Array = [sp.tiles[0] - (sp.tiles[1] - sp.tiles[0]) if sp.tiles.size() > 1 else sp.tiles[0], sp.tiles[-1] + (sp.tiles[-1] - sp.tiles[-2]) if sp.tiles.size() > 1 else sp.tiles[0]]
	var before := Pathing.find(w.map, banks[0], banks[1]).size()
	w.skipping = true   # the day step lays it and builds it
	var store = Places.store(w, defs, maud, harea)
	if store != null:
		for it in [["dried_meat", 200], ["firewood", 120], ["water", 60]]:
			_give(w, store.storage, String(it[0]), int(it[1]))
	var laid := false
	for d in 40:
		Chronicle.run_days(w, defs, 1)
		laid = laid or w.plans.any(func(p): return String(p.get("home", "")) == "hermitage")
		var standing := w.structures.filter(func(s): return String(s.type) == "timber_bridge")
		if standing.size() >= sp.tiles.size() and _bridge_plans(w).is_empty():
			break
	if not laid and not w.structures.any(func(s): return String(s.type) == "timber_bridge"):
		return "the hermitage lays a bridge"
	if not _bridge_plans(w).is_empty():
		return "over forty days the hermitage raises its bridge: %s" % [_bridge_plans(w).map(func(p): return [p.pos, p.delivered, p.labour])]
	var after := Pathing.find(w.map, banks[0], banks[1]).size()
	if after >= before - Bridges.GAIN_MIN:
		return "the bridge saves the walk round: %d -> %d" % [before, after]
	return _problems(w)


func journeys_away_use_it() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	_learn(w, pc, "timber_bridge")
	var cross := _crossing(w, pc.pos)
	var long := Pathing.find(w.map, cross.west, cross.east).size()
	for t in cross.tiles:
		var s: Dictionary = w.add_structure(defs, "timber_bridge", t, 0.0)
		s["axis"] = "x"
	# An hour's journey away from the player (a friend calling, a raid) steps over it.
	var got: Vector2i = Raids._toward(w, cross.west, cross.east, 3)
	if got != cross.east or long <= 3:
		return "three tiles on the road from bank to bank is across: %s (round %d)" % [got, long]
	return _problems(w)


func not_taken_down_from_under_anyone() -> String:
	var w := _world(7, false)
	var pc = w.pc_entity()
	var cross := _crossing(w, pc.pos)
	var s: Dictionary = w.add_structure(defs, "timber_bridge", cross.tiles[0], 0.0)
	s["axis"] = "x"
	pc.pos = cross.tiles[0]
	if Dismantle.refusal(w, defs, pc, s).find("standing on") < 0:
		return "a bridge isn't taken down from under the one on it: %s" % Dismantle.refusal(w, defs, pc, s)
	pc.pos = cross.west
	if Dismantle.dismantle(w, defs, pc, s) != "":
		return "taken down from the bank"
	if w.map.walkable(cross.tiles[0]):
		return "taken down, the water is water again"
	return _problems(w)


func old_worlds_load() -> String:
	if fixtures == "":
		return "run with -- --fixtures /abs/fixtures/saves"
	var names := DirAccess.get_files_at(fixtures)
	if names.is_empty():
		return "(no fixtures)"
	for n in names:
		if not n.ends_with(".json"):
			continue
		var r := Store.read_world_file(fixtures.path_join(n), defs)
		if r.world == null:
			return "%s: %s" % [n, r.error]
		var w: World = r.world
		w._defs = defs
		if w.map.bridge_sig != "" or w.structures.any(func(s): return Bridges.is_bridge(defs, String(s.type))):
			return "%s: an old world has no bridges" % n
		var p := Invariants.check(w, defs)
		if not p.is_empty():
			return "%s: %s" % [n, p]
	return ""


## 0.61 (playtest: a bridge laid across a river halfway across the map; "villagers from my
## homestead started teleporting to me... 'Can you help me build this bridge?' and then walked
## home"): a bridge laid far from home isn't the household's plan, so nobody at home fetches for
## it or builds it from afar; an old save's far plan tagged with the home is treated the same.
func a_bridge_far_from_home_is_the_players_own() -> String:
	var w := _world(7, true)
	_season(w, 1, 3, 8)
	var pc = w.pc_entity()
	_learn(w, pc, "timber_bridge")
	var home := Places.area(w, "homestead")
	var cross := {}
	for near in [Vector2i(344, 231), Vector2i(300, 120), Vector2i(250, 250), Vector2i(200, 60)]:
		cross = _crossing(w, near, 0)
		if not cross.is_empty() and not home.grow(Building.HOME_PLAN_REACH + 10).has_point(cross.west):
			break
		cross = {}
	if cross.is_empty():
		return "a river crossing far from home"
	pc.pos = cross.west
	if Commands.apply(w, defs, {"type": "place_plan", "structure": "timber_bridge", "x": cross.tiles[0].x, "y": cross.tiles[0].y}) != "":
		return "laid"
	var pl := _bridge_plans(w)
	if pl.is_empty():
		return "no plans"
	if pl.any(func(p): return p.has("home") or Building.of_home(w, p, home)):
		return "a bridge laid %s from home is the household's: %s" % [cross.west, pl]
	if Priorities.home_plan(w, defs, home) in pl:
		return "the household's plan is the far bridge"
	# An old save: the far plan tagged with the home, as 0.60 tagged it.
	for p in pl:
		p["home"] = "homestead"
	if pl.any(func(p): return Building.of_home(w, p, home)):
		return "an old save's far plan tagged with the home is still the household's"
	# A day on, with poles in the home store and the player beside the plan: nobody from home
	# brings anything or comes over.
	var hut = Places.store(w, defs, pc, home)
	_give(w, hut.storage, "poles", 30)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 10 * Clock.DAY
	var mates := []
	for o in w.living_people():
		if o.id != w.pc and Places.home_id(w, o) == "homestead":
			mates.append(o)
	_run(w, Clock.DAY)
	for p in _bridge_plans(w):
		if not p.get("delivered", {}).is_empty() or float(p.get("labour", 0.0)) > 0.0:
			return "the household worked on the far bridge: %s" % [p]
	for o in mates:
		if o.pos != null and maxi(absi(o.pos.x - cross.west.x), absi(o.pos.y - cross.west.y)) <= 12:
			return "%s came over to the far bridge" % o.name
	return _problems(w)
