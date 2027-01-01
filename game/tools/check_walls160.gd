extends SceneTree
## 1.6 (trench_palisade, walls_of_stone; systems/trench.gd, systems/buildings.gd _wall_of): run by
## tests/test_walls160.py. --only <name,...> for some.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Trench := preload("res://sim/systems/trench.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Layout := preload("res://sim/systems/layout.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	defs.load_dir("res://data")
	var only: Array = []
	var args := OS.get_cmdline_user_args()
	if args.has("--only"):
		only = args[args.find("--only") + 1].split(",")
	var failed := 0
	for name in ["a_trench_slows_and_a_route_goes_round", "a_save_keeps_it", "who_digs", "stone_where_there_is_stone",
			"it_counts_in_a_raid_behind_walls_only", "a_village_digs_its_own", "a_made_world_left_alone"]:
		if not only.is_empty() and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print("%s %s (%.1f s)%s" % ["PASS" if msg == "" else "FAIL", name, (Time.get_ticks_msec() - t0) / 1000.0, "" if msg == "" else ": " + msg])
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(1 if failed > 0 else 0)


func _world(sd := 5) -> World:
	var w := World.new()
	w.found(defs, sd, "2026-01-01T00:00:00Z", true, {"map": "made", "founds": true})
	w.checks = true
	Bent._memo = {}
	Bent._rev += 1
	return w


## A village not the player's with a road out and room for a wall across it: its id, or "".
func _village(w: World, wall := "palisade") -> String:
	for pl in w.map.places:
		var id := String(pl.id)
		var ms: Array = Places.members(w, id)
		if id == Places.home_id(w, w.pc_entity()) or ms.size() < 2:
			continue
		if Layout.wall_site(w, defs, Places.area(w, id), wall, ms).has("type") and Buildings.at_home(w, defs, Places.area(w, id), "defence").is_empty():
			return id
	return ""


func _wall(w: World, id: String, type := "palisade") -> Dictionary:
	var ws: Dictionary = Layout.wall_site(w, defs, Places.area(w, id), type, Places.members(w, id))
	return w.add_structure(defs, String(ws.type), ws.at)


func _ways(w: World, id: String, themes: Dictionary) -> void:
	Trouble.place_entity(w, id).ai[Bent.KEY] = themes
	Bent._memo = {}
	Bent._rev += 1


func _feed(w: World, id: String, item: String, n: int) -> void:
	var store = Places.fullest_store(w, defs, Places.area(w, id))
	Inventory.add(store.storage, item, n)
	w.ledger_change(item, n)


func a_trench_slows_and_a_route_goes_round() -> String:
	var w := _world()
	var at := Vector2i(-1, -1)
	var mid: Vector2i = w.pc_entity().pos
	for r in range(3, 60):
		for y in range(mid.y - r, mid.y + r):
			var p := Vector2i(mid.x + r, y)
			var ok := true
			for dy in range(-3, 4):
				for dx in range(-3, 6):
					var q := p + Vector2i(dx, dy)
					ok = ok and w.map.in_bounds(q) and w.map.walkable(q) and w.map.move_cost(q) == 1.0 and w.structure_at(q) == null
			if ok:
				at = p
				break
		if at.x >= 0:
			break
	if at.x < 0:
		return "open ground to dig in"
	var from := at + Vector2i(0, -1)
	var to := at + Vector2i(0, 1)
	var before: int = Movement.step_seconds(w, defs, from, at)
	if Pathing.find(w.map, from, to).size() != 2:
		return "two steps across before"
	var s: Dictionary = w.add_structure(defs, "trench", at)
	w.index_structures(defs)
	var after: int = Movement.step_seconds(w, defs, from, at)
	if after != before * 4:
		return "a step into it: %d s, was %d" % [after, before]
	if not w.map.walkable(at) or w.map.walled(at):
		return "it stops nobody"
	var way: Array = Pathing.find(w.map, from, to)
	if way.any(func(p): return w.map.slow_at(p) > 1.0):
		return "the way goes round it: %s" % [way]
	# a grid built afresh weighs it the same
	Pathing._grids = {}
	if Pathing.find(w.map, from, to) != way:
		return "a grid built afresh finds another way"
	w.structures.erase(s)
	w.index_structures(defs)
	if Movement.step_seconds(w, defs, from, at) != before or Pathing.find(w.map, from, to).size() != 2:
		return "filled in, the ground is as it was"
	print("  (a step into it takes %d s, was %d; the way round is %d steps)" % [after, before, way.size()])
	return ""


func a_save_keeps_it() -> String:
	var w := _world()
	var id := _village(w)
	if id == "":
		return "a village to wall"
	_wall(w, id)
	var site: Dictionary = Trench.site(w, defs, Places.area(w, id))
	if site.is_empty():
		return "a stretch to dig before a new wall"
	w.add_structure(defs, String(site.type), site.at)
	w.index_structures(defs)
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	var w2 = Codec.from_dict(JSON.parse_string(Codec.to_json(d)), defs).world
	var again: Dictionary = Codec.to_dict(w2, defs, "t")
	again["saved_at_utc"] = d.saved_at_utc
	if Codec.to_json(again) != Codec.to_json(d):
		return "the save comes back the same"
	return "" if w2.map.slow_at(site.at) == 4.0 else "reloaded, it slows nobody"


func who_digs() -> String:
	var w := _world()
	var id := _village(w)
	var home := Places.area(w, id)
	var ms: Array = Places.members(w, id)
	_feed(w, id, "cheese", 200)
	var pe = Trouble.place_entity(w, id)
	pe.ai.erase("raided_at")
	_ways(w, id, {"warlike": 1000})
	if not Trench.want(w, defs, id, home, ms, 0.4).is_empty():
		return "nobody digs with no wall to dig before"
	_wall(w, id)
	home = Places.area(w, id)   # (it grows over what is built)
	var got := {}
	for how in [["warlike", {"warlike": 1000}], ["mining", {"mining": 1000}], ["hunting", {"hunting": 1000}], ["farming", {"farming": 1000}]]:
		_ways(w, id, how[1])
		pe.ai.erase("raided_at")
		var calm: int = Trench.most_for(w, defs, id)
		pe.ai["raided_at"] = w.time
		got[how[0]] = [calm, Trench.most_for(w, defs, id)]
	if got != {"warlike": [6, 6], "mining": [6, 6], "hunting": [0, 0], "farming": [0, 2]}:
		return "stretches [at peace, robbed lately]: %s" % [got]
	_ways(w, id, {"warlike": 1000})
	if Trench.want(w, defs, id, home, ms, 0.4).get("type", "") != "trench":
		return "a warlike village digs before its wall"
	for st in Places.stores(w, defs, home):
		for x in st.storage:
			w.ledger_change(x.item, -int(x.qty))
		st.storage.clear()
	if not Trench.want(w, defs, id, home, ms, 0.4).is_empty():
		return "nobody digs hungry"
	print("  (stretches dug [at peace, robbed lately]: %s)" % [got])
	return ""


func stone_where_there_is_stone() -> String:
	var w := _world()
	var id := _village(w)
	var home := Places.area(w, id)
	var ms: Array = Places.members(w, id)
	for st in Places.stores(w, defs, home):
		for x in st.storage.duplicate():
			if x.item == "stone":
				st.storage.erase(x)
				w.ledger_change("stone", -int(x.qty))
	_ways(w, id, {"mining": 1000})
	var none: Dictionary = Buildings.want(w, defs, id, home, ms, true)
	_feed(w, id, "stone", 48)
	var some: Dictionary = Buildings.want(w, defs, id, home, ms, true)
	_ways(w, id, {"hunting": 1000})
	var woods: Dictionary = Buildings.want(w, defs, id, home, ms, true)
	_ways(w, id, {"farming": 1000})
	var farm: Dictionary = Buildings.want(w, defs, id, home, ms, true)
	if none.get("type", "") != "palisade" or some.get("type", "") != "stone_wall" or woods.get("type", "") != "palisade" or farm.get("type", "") != "palisade":
		return "no stone %s, stone for two stretches %s, the same in the woods %s, and on the farms %s" % [none, some, woods, farm]
	_ways(w, id, {"mining": 1000})
	var why := Priorities.plan(w, defs, w.entities[int(some.by)], "stone_wall")
	if why != "" or not String(w.plans[-1].type).begins_with("stone_wall"):
		return "laid: %s %s" % [why, w.plans.slice(-1)]
	return ""


func it_counts_in_a_raid_behind_walls_only() -> String:
	var w := _world()
	var id := _village(w)
	var home := Places.area(w, id)
	var bare := Trouble.walls(w, defs, id)
	var free := Vector2i(-1, -1)
	for y in range(home.position.y, home.end.y):
		for x in range(home.position.x, home.end.x):
			if free.x < 0 and Building.placement_problem(w, defs, "trench", Vector2i(x, y)) == "":
				free = Vector2i(x, y)
	var t: Dictionary = w.add_structure(defs, "trench", free)
	w.index_structures(defs)
	if Trouble.walls(w, defs, id) != bare:
		return "a ditch with no wall behind it counts for nothing"
	w.structures.erase(t)
	_wall(w, id)
	var walled := Trouble.walls(w, defs, id)
	var site: Dictionary = Trench.site(w, defs, Places.area(w, id))
	w.add_structure(defs, String(site.type), site.at)
	w.index_structures(defs)
	var both := Trouble.walls(w, defs, id)
	print("  (what stands before its fighters counts %.2f, a wall %.2f, a wall and a ditch %.2f)" % [bare, walled, both])
	return "" if both > walled and walled > bare else "a wall and a ditch count for more"


## Nothing handed but a wall and food: a warlike village digs before it within the season.
func a_village_digs_its_own() -> String:
	var w := _world()
	var id := _village(w)
	_ways(w, id, {"warlike": 1000})
	_wall(w, id)
	_feed(w, id, "cheese", 300)
	var home := Places.area(w, id)
	for d in 12:
		for h in 24:
			Sim.step(w, defs)
			while w.time % Clock.HOUR != 0:
				Sim.step(w, defs)
		if not Buildings.at_home(w, defs, home, "trench").is_empty():
			var s: Dictionary = Buildings.at_home(w, defs, home, "trench")[0]
			print("  (dug by day %d, at %s)" % [d + 1, s.pos])
			return ""
	return "not in 12 days: plans at home %s" % [w.plans.filter(func(p): return Building.of_home(w, p, home)).map(func(p): return [p.type, p.labour])]


## Nothing handed at all: a made world with a walled village given to arms (seed 5) lived a year, and it has dug; a
## village given to the hunt never has.
func a_made_world_left_alone() -> String:
	var w := _world(5)
	preload("res://sim/systems/skip.gd").skip_years(w, defs, 1)
	var by := {}
	var walled := 0
	for pl in w.map.places:
		var id := String(pl.id)
		var home := Places.area(w, id)
		walled += 1 if not Buildings.at_home(w, defs, home, "defence").is_empty() else 0
		var n: int = Buildings.at_home(w, defs, home, "trench").size()
		if n > 0:
			by[id] = [n, Bent.top(w, defs, id, 2)]
			if n > Trench.MOST:
				return "%s dug %d" % [id, n]
	print("  (a year on: %d villages with walls; trenches %s)" % [walled, by])
	return "" if not by.is_empty() else "nobody dug one"
