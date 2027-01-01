extends "res://tools/check_saplings054.gd"
## 1.5 (fruit_trees; the designer: "Fruit trees: apples and plums, grafts, orchards"): grafts off the few wild
## trees in the woods, and off one's own; a young tree that takes, grows, and bears once a year; a late frost
## on the blossom; orchards in rows; the fruit eaten, stored, and dried; whose tree it is; and an orchard
## already standing at a new world's farming villages. tests/test_fruit150.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_fruit150.gd [-- <name> ...]

const Orchard := preload("res://sim/systems/orchard.gd")
const AI := preload("res://sim/systems/ai.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Bent := preload("res://sim/systems/bent.gd")
const CASES := ["wild_trees_are_few_and_always_the_same", "a_graft_grows_into_a_tree_that_bears", "one_tree_gives_grafts_for_more",
		"a_late_frost_takes_the_blossom", "orchards_stand_in_rows", "a_household_wants_fruit_as_it_wants_woods", "villagers_plant_and_pick",
		"a_villager_goes_to_the_tree", "another_villages_fruit_is_theirs", "plums_are_dried", "nothing_is_built_on_an_orchard",
		"a_new_world_has_orchards", "a_wild_tree_bears_too", "villagers_pick_the_wild_ones", "what_is_said_of_them", "how_they_look", "a_day_is_worth_the_fruit_there_is"]


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	defs.config["wildlife"]["plantings"]["per_day"] = 0.0
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in CASES:
		if only.size() > 0 and not name in only:
			continue
		var msg = call(name)
		msg = msg if msg is String else "did not finish"
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		failed += 0 if msg == "" else 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


## A grown tree at `p`, as one planted there and grown.
func _tree(w: World, p: Vector2i, into := "apple_tree") -> void:
	Work.work_out(w, defs, p, into)


## `n` spots of open grass about a home that take a fruit tree, a row's step apart.
func _spots(w: World, home: String, n: int) -> Array:
	var out := []
	var r: Rect2i = Places.area(w, home).grow(Saplings.REACH)
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var p := Vector2i(x, y)
			if out.size() < n and w.map.terrain_at(p) == "grass" and Saplings.orchard_ground(w, defs, home, "young_apple_tree", p) and Saplings.owner(w, {"pos": [x, y]}) == home:
				out.append(p)
	return out


func _again(w: World) -> World:
	return Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world


func wild_trees_are_few_and_always_the_same() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var woods := 0
	var wild := []
	var other := Vector2i(-1, -1)
	for y in range(2, w.map.height - 2):
		for x in range(2, w.map.width - 2):
			var p := Vector2i(x, y)
			if not w.map.has_tag(p, "forest"):
				continue
			woods += 1
			if Orchard.wild_at(defs, "take_wild_apple_graft", p):
				wild.append(p)
	var share := float(wild.size()) / woods
	print("  %d wild apples in %d tiles of woods" % [wild.size(), woods])
	if share < 0.006 or share > 0.014:
		return "about one tile in fifty: %.3f" % share
	for p in wild:
		if w.structure_at(p) == null and w.map.walkable(p):
			pc.pos = p
			break
	if Work.check(w, defs, pc, "take_wild_apple_graft").why != "":
		return "a graft off a wild apple underfoot: %s" % Work.check(w, defs, pc, "take_wild_apple_graft").why
	var why := _do(w, {"type": "work", "process": "take_wild_apple_graft", "repeat": false})
	if why != "" or Inventory.count(pc.inventory, "apple_graft") < 1:
		return "cutting it: %s %s" % [why, pc.inventory]
	for y in range(3, w.map.height - 3):
		for x in range(3, w.map.width - 3):
			var p := Vector2i(x, y)
			if other.x < 0 and w.map.terrain_at(p) == "forest" and w.structure_at(p) == null \
					and not Work.AROUND.any(func(off): return p + off in wild):
				other = p
	pc.pos = other
	var no: String = Work.check(w, defs, pc, "take_wild_apple_graft").why
	if no == "":
		return "and none where no wild one stands"
	print("  elsewhere in the woods: %s" % no)
	_season(w, 2, 3)
	pc.pos = wild[0]
	if Work.check(w, defs, pc, "take_wild_apple_graft").why == "":
		return "only in spring"
	return _problems(w)


func a_graft_grows_into_a_tree_that_bears() -> String:
	for kind: Array in [["young_apple_tree", "apple_graft", "apple_tree", "pick_apples", "apples", 2], ["young_plum_tree", "plum_graft", "plum_tree", "pick_plums", "plums", 1]]:
		var w := _world()
		var pc = w.pc_entity()
		var g := _grass(w, pc.pos, String(kind[0]))
		_give(w, pc.inventory, String(kind[1]), 1)
		var why := Commands.apply(w, defs, {"type": "place_plan", "structure": String(kind[0]), "x": g.x, "y": g.y})
		pc.pos = g
		if why == "":
			why = _do(w, {"type": "build"})
		var ps := _plantings(w, String(kind[0]))
		if why != "" or ps.size() != 1:
			return "planting a %s: %s, %d" % [kind[1], why, ps.size()]
		print("  %s" % Saplings.words(w, defs, ps[0]))
		ps[0]["planted"] = w.time - int(Saplings.grown_days(defs, ps[0]) * Clock.DAY) - Clock.HOUR
		ps[0]["tended"] = w.time
		Saplings.day(w, defs)
		if w.map.terrain_at(g) != String(kind[2]):
			return "grown it is %s" % w.map.terrain_at(g)
		pc.pos = g
		if Work.check(w, defs, pc, String(kind[3])).why == "":
			return "nothing to pick in spring"
		_season(w, int(kind[5]), 2)
		why = _do(w, {"type": "work", "process": String(kind[3]), "repeat": false})
		var n := Inventory.count(pc.inventory, String(kind[4]))
		if why != "" or n < 8:
			return "picked in its season: %s, %d" % [why, n]
		print("  a tree gave %d %s" % [n, kind[4]])
		if Work.check(w, defs, pc, String(kind[3])).why == "":
			return "one crop a year"
		if Work.check(w, defs, pc, "chop_firewood").source == g:
			return "nobody chops a fruit tree for the fire"
		var b := _again(w)
		if b.map.terrain_at(g) != String(kind[2]) or Orchard.trees(b, defs).get(String(kind[4]), []) != [g]:
			return "a save keeps it: %s %s" % [b.map.terrain_at(g), Orchard.trees(b, defs)]
		_season(w, int(kind[5]) + 4, 2)
		Work.purge_regrown(w)
		if Work.check(w, defs, pc, String(kind[3])).why != "":
			return "and again the next year: %s" % Work.check(w, defs, pc, String(kind[3])).why
		if _problems(w) != "":
			return _problems(w)
	return ""


func one_tree_gives_grafts_for_more() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g := _grass(w, pc.pos)
	_tree(w, g, "plum_tree")
	pc.pos = g
	var why := _do(w, {"type": "work", "process": "take_plum_graft", "repeat": false})
	if why != "" or Inventory.count(pc.inventory, "plum_graft") < 1:
		return "off a grown plum: %s %s" % [why, pc.inventory]
	if w.map.terrain_at(g) != "plum_tree":
		return "and the tree stands"
	why = _do(w, {"type": "work", "process": "fell_fruit_tree", "repeat": false})
	if why != "" or w.map.terrain_at(g) != "grass" or Inventory.count(pc.inventory, "firewood") < 1:
		return "felled, it is grass: %s, %s" % [why, w.map.terrain_at(g)]
	return _problems(w)


func a_late_frost_takes_the_blossom() -> String:
	var w := _world()
	var home := "brackenford"
	var spots := _spots(w, home, 20)
	for i in spots.size():
		_tree(w, spots[i], "apple_tree" if i % 2 == 0 else "plum_tree")
	_season(w, 0, 2)
	w.weather["offset"] = -9.0
	Orchard.day(w, defs)
	if w.depleted.has("pick_apples") or w.depleted.has("pick_plums"):
		return "before they flower a cold night does nothing"
	_season(w, 0, 12)
	w.weather["offset"] = 6.0
	Orchard.day(w, defs)
	if w.depleted.has("pick_apples") or w.depleted.has("pick_plums"):
		return "nor a mild one, %.1f degrees" % Farming.coldest_today(w, defs)
	w.weather["offset"] = -9.0
	var cold: float = Farming.coldest_today(w, defs)
	Orchard.day(w, defs)
	var lost: int = w.depleted.get("pick_apples", {}).size() + w.depleted.get("pick_plums", {}).size()
	print("  a night of %.1f degrees took the blossom of %d of %d trees" % [cold, lost, spots.size()])
	if lost <= spots.size() / 4:
		return "a hard late frost takes a good part of the crop"
	var p: Vector2i = w.depleted["pick_apples"].keys()[0]
	w.pc_entity().pos = p
	_season(w, 2, 3)
	Work.purge_regrown(w)
	if not Orchard.bare_at(w, defs, p):
		return "nothing on it that autumn"
	_season(w, 6, 3)
	Work.purge_regrown(w)
	if Orchard.bare_at(w, defs, p) or Work.check(w, defs, w.pc_entity(), "pick_apples").why != "":
		return "and it bears the year after"
	# how often: ten springs of this land's own weather
	var years := []
	for y in 10:
		var u := _world(20 + y)
		var s2 := _spots(u, home, 20)
		for q in s2:
			_tree(u, q, "apple_tree" if s2.find(q) % 2 == 0 else "plum_tree")
		_season(u, 0, 4)
		for d in 11:
			u.time += Clock.DAY
			Weather.update(u, defs)
			Orchard.day(u, defs)
		years.append(u.depleted.get("pick_apples", {}).size() + u.depleted.get("pick_plums", {}).size())
	print("  ten springs, trees of %d that lost their blossom: %s" % [spots.size(), years])
	return _problems(w)


func orchards_stand_in_rows() -> String:
	var w := _world()
	var set_out := []
	for i in 9:
		var kind := "apples" if i % 3 < 2 else "plums"
		w._plantings.clear()
		var at := Saplings._site(w, defs, "eastmere", kind, "young_apple_tree" if kind == "apples" else "young_plum_tree")
		if at.x < 0:
			return "a place for tree %d" % (i + 1)
		_tree(w, at, "apple_tree" if kind == "apples" else "plum_tree")
		set_out.append(at)
	print("  %s" % [set_out])
	for p: Vector2i in set_out:
		var near := set_out.filter(func(q): return q != p and maxi(absi(q.x - p.x), absi(q.y - p.y)) == 1)
		var row := set_out.filter(func(q): return q != p and maxi(absi(q.x - p.x), absi(q.y - p.y)) == 2)
		if not near.is_empty() or row.is_empty():
			return "%s stands a step from the next tree, with a tile between: %s, %s" % [p, near, row]
	return _problems(w)


func a_household_wants_fruit_as_it_wants_woods() -> String:
	var w := _world()
	for pid in ["brackenford", "eastmere"]:
		print("  %s: %d people, wants %d apples, %d plums; about it %s" % [pid, Places.members(w, pid).size(), Saplings.target(w, defs, pid, "apples"),
				Saplings.target(w, defs, pid, "plums"), Saplings.count_about(w, defs, pid)])
	var fx: Dictionary = {}
	for th in defs.config.themes.list:
		fx[String(th.id)] = th.get("effects", {})
	if float(fx.farming.get("fields", 0.0)) <= 0.0:
		return "farming's fields effect is what draws a village to orchards"
	var pe = w.entities[int(w.place_ids["eastmere"])]
	var was = pe.ai.get(Bent.KEY)
	var got := {}
	for th in ["farming", "mining"]:
		var b := {}
		for id in Bent.ids(defs):
			b[id] = 900 if String(id) == th else 10
		pe.ai[Bent.KEY] = b
		Bent._rev += 1
		Bent._memo.clear()
		got[th] = Saplings.target(w, defs, "eastmere", "apples")
	pe.ai[Bent.KEY] = was
	Bent._rev += 1
	Bent._memo.clear()
	print("  apple trees wanted, by its people's ways: %s" % got)
	if int(got.farming) <= int(got.mining):
		return "farmers want more fruit than miners: %s" % got
	return ""


func villagers_plant_and_pick() -> String:
	var w := _world(7)
	_season(w, 0, 0, 6)
	Skip.begin(w, defs)
	var stood := []
	var most := {"apples": 0, "plums": 0, "dried_plums": 0}
	for y in 5:
		for q in 12:
			Chronicle.run_days(w, defs, 5)
			for pid in w.place_ids:
				for item in most:
					most[item] = maxi(int(most[item]), Places.count_at(w, defs, Places.area(w, String(pid)), String(item)))
		var t: Dictionary = Orchard.trees(w, defs)
		stood.append([t.get("apples", []).size(), t.get("plums", []).size(), _plantings(w).filter(func(s): return "fruit" in defs.get_def("terrain", String(defs.get_def("structures", String(s.type)).grows.into)).get("tags", [])).size()])
	print("  each year's end, [apple trees, plum trees, young ones]: %s; the most in any village's stores: %s" % [stood, most])
	if int(stood[4][0]) == 0 or int(stood[4][1]) == 0:
		return "five years on, some of both stand"
	if int(most.apples) == 0:
		return "and their apples were picked and put by"
	return _problems(w)


func a_villager_goes_to_the_tree() -> String:
	var w := _world()
	var e = _villager(w, "brackenford")
	var at := Orchard.spot_near(w, defs, e.pos, "apples", "pick_apples", 30)
	if at.x >= 0:
		return "no tree yet: %s" % at
	AI._nearest_tag_spot(w, defs, e.pos, "apples", "pick_apples", e)   # (the search held as the session's first read has it)
	var g: Vector2i = _spots(w, "brackenford", 1)[0]
	_tree(w, g)
	_season(w, 2, 3)
	if AI._nearest_tag_spot(w, defs, e.pos, "apples", "pick_apples", e) != g:
		return "the tree grown since is found: %s, not %s" % [AI._nearest_tag_spot(w, defs, e.pos, "apples", "pick_apples", e), g]
	if not "pick_apples" in AI.food_processes(w, defs, e):
		return "picking apples is food work"
	print("  food work, best first: %s" % [AI.food_processes(w, defs, e).slice(0, 5)])
	return ""


func another_villages_fruit_is_theirs() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g: Vector2i = _spots(w, "brackenford", 1)[0]
	_tree(w, g)
	_season(w, 2, 3)
	var area: Rect2i = Places.area(w, "brackenford")
	var had := Places.count_at(w, defs, area, "apples")
	var mine: bool = Places.home_id(w, pc) == "brackenford"
	pc.pos = g
	var why := _do(w, {"type": "work", "process": "pick_apples", "repeat": false})
	if why != "":
		return why
	var got := Places.count_at(w, defs, area, "apples") - had
	print("  picked by someone from %s: %d in their pack, %d in Brackenford's store" % [Places.home_id(w, pc), Inventory.count(pc.inventory, "apples"), got])
	if mine and got != 0 or not mine and (got <= 0 or Inventory.count(pc.inventory, "apples") != 0):
		return "a neighbour's fruit goes to their store, one's own into the pack"
	return _problems(w)


func plums_are_dried() -> String:
	var r: Array = load("res://sim/systems/preserve.gd").recipes(defs).map(func(x): return String(x.pid))
	if not "dry_plums" in r:
		return "a household lays plums by: %s" % [r]
	var apple: Dictionary = defs.get_def("items", "apples")
	if float(apple.spoilage.fresh_for_hours) < 24 * 30:
		return "apples keep through the winter as they are"
	return ""


func nothing_is_built_on_an_orchard() -> String:
	var w := _world()
	var spots := _spots(w, "brackenford", 30)
	for p in spots:
		_tree(w, p)
	var why := Building.placement_problem(w, defs, "field", spots[0])
	if not why.contains("fruit tree"):
		return "a field on a fruit tree: '%s'" % why
	for type in ["field", "hut"]:
		var at: Vector2i = Priorities.site_for(w, defs, Places.area(w, "brackenford"), type)
		if at.x < 0:
			continue
		var fp: Array = defs.get_def("structures", type).footprint
		for p in spots:
			if Rect2i(at, Vector2i(int(fp[0]), int(fp[1]))).has_point(p):
				return "a village's %s goes on its orchard" % type
	if Paths.ground_ok(w, spots[0]) or not Paths.clearing(w, defs, spots[0]).is_empty():
		return "a path goes round a fruit tree, and never fells it"
	return _problems(w)


func a_new_world_has_orchards() -> String:
	var had := 0
	for sd in [3, 5, 8]:
		var w := World.new()
		var t0 := Time.get_ticks_msec()
		w.found(defs, sd, "2026-01-01T00:00:00Z", true, {"map": "made"})
		var by := {}
		for kind in Orchard.trees(w, defs):
			for p in Orchard.trees(w, defs)[kind]:
				var o: String = Saplings.owner(w, {"pos": [p.x, p.y]})
				by[o] = int(by.get(o, 0)) + 1
		var farm := {}
		for pl in w.map.places:
			if String(w.made_kinds.get(String(pl.id), "")) == "farmers":
				farm[String(pl.id)] = Places.members(w, String(pl.id)).size()
		print("  world %d: trees %s; farming villages %s (%d ms)" % [sd, by, farm, Time.get_ticks_msec() - t0])
		had += by.size()
		if by.keys().any(func(k): return not farm.has(k)):
			return "only where people farm: %s, %s" % [by, farm]
		if _problems(w) != "":
			return _problems(w)
	return "" if had > 0 else "none of three worlds has an orchard"


## 1.6 (wild_fruit_bears): the trees the grafts are cut from bear, half as much as a planted one, once a year,
## anybody's, while their woods stand.
func a_wild_tree_bears_too() -> String:
	for kind: Array in [["take_wild_plum_graft", "pick_wild_plums", "plums", 1, "pick_plums"], ["take_wild_apple_graft", "pick_wild_apples", "apples", 2, "pick_apples"]]:
		var w := _world()
		var pc = w.pc_entity()
		var pid := String(kind[1])
		var at := Vector2i(-1, -1)
		for y in range(3, w.map.height - 3):
			for x in range(3, w.map.width - 3):
				var p := Vector2i(x, y)
				if not w.map.has_tag(p, "forest"):
					continue
				if Orchard.wild_at(defs, String(kind[0]), p) != Orchard.wild_at(defs, pid, p):
					return "fruit hangs where the grafts come from: %s" % p
				if at.x < 0 and Orchard.wild_at(defs, pid, p) and w.map.walkable(p) and w.structure_at(p) == null:
					at = p
		pc.pos = at
		if Work.check(w, defs, pc, pid).why == "":
			return "nothing on it in spring"
		_season(w, int(kind[3]), 2)
		if not at in Orchard.wild_ripe(w, defs, pid, Rect2i(at, Vector2i.ONE).grow(3)):
			return "a tree in fruit is one of the ripe ones"
		var woods: int = Orchard.wild_ripe(w, defs, pid, Rect2i(0, 0, w.map.width, w.map.height)).size()
		var why := _do(w, {"type": "work", "process": pid, "repeat": false})
		var n := Inventory.count(pc.inventory, String(kind[2]))
		var full := int(defs.get_def("processes", String(kind[4])).outputs[0].qty)
		print("  a wild tree gave %d %s (a planted one's crop is %d); %d such trees on the map" % [n, kind[2], full, woods])
		if why != "" or n < 3 or n > full:
			return "picked in its season: %s, %d" % [why, n]
		if at in Orchard.wild_ripe(w, defs, pid, Rect2i(at, Vector2i.ONE).grow(3)):
			return "one crop a year"
		_season(w, int(kind[3]) + 4, 2)
		Work.purge_regrown(w)
		if not at in Orchard.wild_ripe(w, defs, pid, Rect2i(at, Vector2i.ONE).grow(3)):
			return "and again the next year"
		w.depleted["fell_timber"] = {at: w.time + 40 * Clock.DAY}
		if at in Orchard.wild_ripe(w, defs, pid, Rect2i(at, Vector2i.ONE).grow(3)) or Work.source_ok(w, defs.get_def("processes", pid).requires, at, pid):
			return "a tree cut down bears nothing"
		if _problems(w) != "":
			return _problems(w)
	return ""


func _place(w: World, id: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == id:
			return p
	return {}


## 1.6: a villager walks to a wild tree, not to the nearest wood; the day step's village has as much as hangs on
## the trees in its people's reach, for as many days as they stand in fruit; and left alone for a year, some do it.
func villagers_pick_the_wild_ones() -> String:
	var w := _world()
	var pid := "pick_wild_plums"
	if not Chronicle._supply_for(w, defs, _place(w, "brackenford")).get(pid, 0) == 0:
		return "nothing to pick in spring"
	_season(w, 1, 3)
	var tried := 0
	for id in w.place_ids:
		var e = _villager(w, String(id))
		if e == null:
			continue
		var reach: Rect2i = Work.Land.reach_rect(w, String(id))
		var ripe := Orchard.wild_ripe(w, defs, pid, reach)
		var spot: Vector2i = AI._nearest_tag_spot(w, defs, e.pos, "forest", pid, e)
		if ripe.is_empty() != (spot.x < 0):
			return "%s: %d in reach, sent to %s" % [id, ripe.size(), spot]
		var a_day: int = Chronicle._supply_for(w, defs, _place(w, String(id))).get(pid, 0)
		if a_day != ceili(ripe.size() * 7 / 15.0):
			return "%s: %d trees in reach, %d plums a day" % [id, ripe.size(), a_day]
		if spot.x < 0:
			continue
		tried += 1
		e.pos = spot
		var c := Work.check(w, defs, e, pid)
		if c.why != "" or not c.source in ripe:
			return "%s: sent where there is none: %s %s" % [id, c.why, c.source]
	print("  sent to a wild plum tree from %d villages" % tried)
	if tried == 0:
		return "a village with a wild tree in reach"
	w = _world(7)
	_season(w, 1, 0, 6)
	Skip.begin(w, defs)
	var picked := {}
	for q in 12:
		Chronicle.run_days(w, defs, 5)
		for pe in w.place_ids:
			for item in ["apples", "plums", "dried_plums"]:
				if Places.count_at(w, defs, Places.area(w, String(pe)), String(item)) > 0:
					picked[String(pe)] = true
	print("  a year left alone, no orchard grown: fruit in the stores of %s" % [picked.keys()])
	return "" if not picked.is_empty() else "some village picked wild fruit"


func what_is_said_of_them() -> String:
	var EventText = load("res://view/event_text.gd")
	var w := _world()
	var home := String(Places.home_id(w, w.pc_entity()))
	var at: Vector2i = _spots(w, home, 1)[0]
	var said := []
	for ev in [["planting_grew", {"type": "young_plum_tree", "into": "plum_tree", "x": at.x, "y": at.y, "by": 0}], ["blossom_lost", {"kind": "apples", "n": 1, "place": home, "c": -2}],
			["blossom_lost", {"kind": "plums", "n": 4, "place": home, "c": -2}], ["made", {"process": "pick_apples", "made": {"apples": 5}, "for": "brackenford"}]]:
		said.append(EventText.told({"kind": ev[0], "who": [w.pc], "t": w.time, "data": ev[1]}, w, defs))
	print("  " + "\n  ".join(PackedStringArray(said)))
	if not ("picked in summer" in said[0] and "one tree" in said[1] and "from it" in said[1] and "4 trees" in said[2] and "from them" in said[2] and "Brackenford" in said[3]):
		return str(said)
	_tree(w, at)
	var look := " ".join(PackedStringArray(Orchard.words(w, defs, at)))
	if not Places.label(w, home) in look:
		return "whose tree it is: '%s'" % look
	var help: String = load("res://view/help.gd")._plantings_words(defs)
	if not ("apples in autumn" in help and "plums in summer" in help):
		return "the help: " + help.right(700)
	w.add_structure(defs, "young_apple_tree", at + Vector2i(2, 0), 0.0)
	var out := []
	load("res://view/chores.gd")._plantings(w, defs, home, out)
	print("  chores: %s" % [out.map(func(r): return r[1])])
	return "" if out.any(func(r): return "1 young apple tree growing" in String(r[1])) else "the chores: %s" % [out]


## The drawn ground: in fruit, in leaf when it isn't, in blossom, and bare; and a tree picked, or one whose
## blossom the frost took, looks another way.
func how_they_look() -> String:
	var TileArt = load("res://view/tile_art.gd")
	if not TileArt.has_sheets():
		return ""
	var ids: Array = defs.ids("terrain")
	for t in ["apple_tree", "plum_tree"]:
		var pid := "pick_apples" if t == "apple_tree" else "pick_plums"
		var seen := {}
		for s in ["spring", "summer", "autumn", "winter"]:
			var ts = TileArt.tileset(defs)
			var fruit: bool = s in defs.get_def("processes", pid).requires.season
			TileArt.dress(ts, defs, [] if fruit else [pid], s, "")
			var img: Image = ts.get_meta("img")
			var tile := img.get_region(Rect2i(0, ids.find(t) * 16, 16, 16))
			seen[s] = hash(tile.get_data())
			for y in 16:
				for x in 16:
					if tile.get_pixel(x, y).a < 0.99 and s != "summer":
						return "%s in %s is see-through at %d, %d" % [t, s, x, y]
			var at := Vector2i.ZERO   # a tile of the first look
			while TileArt.variant(at.x, 0) != 0:
				at.x += 1
			var picked := hash((TileArt.bare(t, at, s).get_image() as Image).get_data())
			if picked == seen[s] and (s == "spring" or fruit):
				return "%s in %s looks the same picked, or its blossom lost" % [t, s]
		if seen.values().size() != 4 or seen.values().any(func(h): return seen.values().count(h) > 1):
			return "%s has the same look in two seasons: %s" % [t, seen]
	return ""


## What a pair of hands could gather at home (Selling.land_rate: whether to make goods instead, or walk to
## market) counts fruit only while there's fruit on their own trees: a village with none reckoned every
## summer's day as plum picking, and stayed home from market.
func a_day_is_worth_the_fruit_there_is() -> String:
	var w := _world()
	var at := _spots(w, "brackenford", 12)   # (in planting time)
	_season(w, 1, 0, 8)
	var e = Places.members(w, "brackenford")[0]
	var Selling = load("res://sim/systems/selling.gd")
	var foods: Array = AI.food_processes(w, defs, e).filter(func(p): return Chronicle._in_season(w, defs, p))
	var rest: Array = foods.filter(func(p): return p != "pick_plums")
	if rest.size() == foods.size():
		return "setup: plums in season, of %s" % [foods]
	var got := [Selling.land_rate(w, defs, e, "brackenford", foods)]
	var plain: float = Selling.land_rate(w, defs, e, "brackenford", rest)
	for n in [2, 12]:
		for i in range(0 if n == 2 else 2, mini(n, at.size())):
			_tree(w, at[i], "plum_tree")
		got.append(Selling.land_rate(w, defs, e, "brackenford", foods))
	print("  worth an hour at home: without plums %.1f; with no tree, two, and %d: %s" % [plain, at.size(), got])
	if not is_equal_approx(got[0], plain):
		return "no trees, no plums"
	return "" if got[0] < got[1] and got[1] < got[2] else "more trees, more to pick: %s" % [got]
