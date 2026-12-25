extends SceneTree
## 0.54 (playtest: "the inverse [of grubbing stumps] - 'graft a sapling' or something. Get a tiny
## tree from a live tree that you can plant on grass and then grows into a big tree. Cultivating
## berry bushes would be cool too"): taking a sapling (standing woods only) and berry cuttings (a
## bush not picked bare); they wilt; planting only on grass or meadow, only in spring (0.94; it was spring or autumn);
## a young tree is woods in two years, a young bush a thicket in one that bears from the next
## summer; a first winter's frost kills some; the ground kept through a save; villagers plant
## (the bubble, away, the day step); old worlds load. 0.54.1: young plantings want tending, and
## wither untended (the longer, and in a dry hot spell, the likelier); anyone tends anyone's (another
## household's for its regard); villagers tend theirs in every tier; what a household wants is
## driven by its eating, its hearths and its ways, and varies by place. tests/test_saplings054.py runs it.
##   godot --headless --path game --script res://tools/check_saplings054.gd -- --fixtures /abs/fixtures/saves
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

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
const Work := preload("res://sim/systems/work.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Spoilage := preload("res://sim/systems/spoilage.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Places := preload("res://sim/systems/places.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Saplings := preload("res://sim/systems/saplings.gd")
const Social := preload("res://sim/systems/social.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true   # 0.99 (nature_jitter): these count exact days
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	defs.config["wildlife"]["plantings"]["per_day"] = 0.0   # 0.57: what the rabbits and deer take is check_herd057's; this measures the plantings themselves
	fixtures = Args.parse().get("fixtures", "")
	var only: String = Args.parse().get("only", "")   # 0.54.1: -- --only a,b runs just those
	var failed := 0
	for name in ["the_data", "a_sapling_is_taken_from_standing_woods", "cuttings_from_a_bush_not_picked_bare",
			"they_wilt_unplanted", "planted_only_on_grass_or_meadow_in_season", "the_player_plants_one",
			"a_young_tree_is_woods_in_two_years", "a_young_bush_is_a_thicket_bearing_from_summer",
			"a_first_winter_frost_kills_some", "the_ground_is_kept_through_a_save",
			"households_want_what_is_short", "villagers_plant_berry_bushes", "villagers_replant_felled_woods",
			"the_day_step_keeps_up", "far_villages_plant_live", "old_worlds_load_clean",
			"a_village_s_ways_weigh_the_planting",
			# 0.54.1 (playtest: "all. frost, drought, tending, chores"; "planting targets driven by need"; "vary it a bit")
			"young_plantings_want_tending", "untended_plantings_wither", "a_dry_hot_spell_withers_the_untended",
			"the_player_tends_another_household_s", "villagers_tend_what_they_planted", "tending_away_and_in_the_day_step",
			"what_a_household_wants_follows_its_needs", "each_place_wants_its_own",
			"a_building_goes_up_over_a_planting"]:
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
	_season(w, 0, 2, 9)   # a spring morning
	return w


## Season `index` (0 spring), day `day_in` of it, at `hour`.
func _season(w: World, index: int, day_in := 0, hour := 10) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


## The day's turn as the day step has it for the plantings: the weather, regrowth, the plantings.
## 0.54.1: every planting tended the day before (as a household that keeps up would), unless `tend` is false.
func _day(w: World, tend := true) -> void:
	if tend:
		for s in _plantings(w):
			s["tended"] = w.time
	w.time += Clock.DAY
	Weather.update(w, defs)
	Work.purge_regrown(w)
	Saplings.day(w, defs)


## A walkable tile with `terrain` all round it, nearest `near`, nothing built there.
func _among(w: World, terrain: String, near: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(maxi(1, near.y - 90), mini(w.map.height - 1, near.y + 90)):
		for x in range(maxi(1, near.x - 90), mini(w.map.width - 1, near.x + 90)):
			var p := Vector2i(x, y)
			var all := true
			for off in Work.AROUND:
				if w.map.terrain_at(p + off) != terrain or w.structure_at(p + off) != null:
					all = false
					break
			var d: int = absi(x - near.x) + absi(y - near.y)
			if all and d < best_d:
				best = p
				best_d = d
	return best


## Open grass outside every place, nothing built near, where a young tree could go now.
func _grass(w: World, near: Vector2i, type := "young_tree") -> Vector2i:
	for r in 80:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := near + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.terrain_at(p) == "grass" and w.map.place_at(p).is_empty() \
						and Building.placement_problem(w, defs, type, p) == "":
					return p
	return Vector2i(-1, -1)


func _do(w: World, cmd: Dictionary) -> String:
	var pc = w.pc_entity()
	var err := Commands.apply(w, defs, cmd)
	if err != "":
		return err
	for i in 40:
		_feed(pc)
		Sim.run(w, defs, 600)
		if pc.action == null:
			break
	return ""


## 0.54.1: a day's turn with the sky set: `sky` ("fair", "rain") and `dry` fair days in a row.
func _day_as(w: World, sky: String, dry: int) -> void:
	w.time += Clock.DAY
	Weather.update(w, defs)
	w.weather["sky"] = sky
	w.weather["dry"] = dry
	Work.purge_regrown(w)
	Saplings.day(w, defs)


## `n` grass tiles spread over the map, every other one, nothing built there.
func _spread(w: World, n: int, from := 20) -> Array:
	var out := []
	for y in range(from, w.map.height - 20, 2):
		for x in range(from, w.map.width - 20, 2):
			var p := Vector2i(x, y)
			if out.size() < n and w.map.terrain_at(p) == "grass" and w.structure_at(p) == null:
				out.append(p)
	return out


## A grass tile about `home` (within REACH of its area, outside the village) a bush could go on now.
func _about(w: World, home: String) -> Vector2i:
	var p := Saplings.site(w, defs, home, "berries")
	if p.x >= 0:
		return p
	var area: Rect2i = Places.area(w, home)
	for r in range(2, Saplings.REACH):
		for x in range(area.position.x - r, area.end.x + r):
			for y in [area.position.y - r, area.end.y + r - 1]:
				var q := Vector2i(x, y)
				if w.map.in_bounds(q) and w.map.place_at(q).is_empty() and Building.placement_problem(w, defs, "young_bush", q) == "":
					return q
	return Vector2i(-1, -1)


func _plantings(w: World, type := "") -> Array:
	return w.structures.filter(func(s): return defs.get_def("structures", String(s.type)).has("grows") and (type == "" or String(s.type) == type))


func _plant_at(w: World, type: String, p: Vector2i, when: int) -> Dictionary:
	var s: Dictionary = w.add_structure(defs, type, p, 0.0)
	s["planted"] = when
	return s


func _villager(w: World, home: String):
	for o in Places.members(w, home):
		if o.id != w.pc and o.alive:
			return o
	return null


func _provide(w: World, home: String) -> void:
	var store = Places.store(w, defs, _villager(w, home), Places.area(w, home))
	_give(w, store.storage, "dried_berries", 500)
	_give(w, store.storage, "firewood", 300)
	_give(w, store.storage, "club", 3)
	_give(w, store.storage, "water", 60)


## Thickets about `home` grubbed to grass (as if picked over and cleared long ago), so the
## household is short of berries; the thickets further out stay to take cuttings from.
func _clear_thickets(w: World, home: String) -> int:
	var box: Rect2i = Places.area(w, home).grow(Saplings.REACH)
	var n := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var p := Vector2i(x, y)
			if w.map.in_bounds(p) and w.map.terrain_at(p) == "berry_thicket":
				Work.work_out(w, defs, p, "grass")
				n += 1
	return n


# --- scenarios ----------------------------------------------------------------------------

func the_data() -> String:
	var c: Dictionary = Saplings.cfg(defs)
	if not c.kinds.has("berries") or not c.kinds.has("woods"):
		return "both kinds of planting: %s" % [c]
	if c.kinds.berries.type != "young_bush" or c.kinds.berries.item != "berry_cutting" or c.kinds.berries.take != "take_cuttings":
		return "berries: %s" % [c.kinds.berries]
	if c.kinds.woods.type != "young_tree" or c.kinds.woods.item != "sapling" or c.kinds.woods.take != "take_sapling":
		return "woods: %s" % [c.kinds.woods]
	for item in ["sapling", "berry_cutting"]:
		var hrs: float = float(defs.get_def("items", item).get("spoilage", {}).get("fresh_for_hours", 0))
		if hrs < 100 or hrs > 250:
			return "%s should wilt in about a week (%s h)" % [item, hrs]
	var AI = load("res://sim/systems/ai.gd")
	for item in ["sapling", "berry_cutting"]:
		if AI.gather_for(defs, item) != "":
			return "%s is sought as a gathering (%s)" % [item, AI.gather_for(defs, item)]
	var tree: Dictionary = defs.get_def("structures", "young_tree").grows
	var bush: Dictionary = defs.get_def("structures", "young_bush").grows
	var year := Clock.year_days(defs.config.calendar)
	if int(tree.days) != 2 * year or int(bush.days) != year:
		return "a tree in two years (%s), a bush in one (%s) of %d days" % [tree.days, bush.days, year]
	return ""


func a_sapling_is_taken_from_standing_woods() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _among(w, "forest", pc.pos)
	if at.x < 0:
		return "no woods"
	pc.pos = at
	if not Work.placed(w, defs, pc, "take_sapling"):
		return "taking a sapling isn't offered in the woods"
	var why := _do(w, {"type": "work", "process": "take_sapling", "repeat": false})
	if why != "":
		return "taking: " + why
	if Inventory.count(pc.inventory, "sapling") < 1:
		return "no sapling taken: %s" % [pc.inventory]
	# felled ground all round: refused, and says why
	var w2 := _world()
	var pc2 = w2.pc_entity()
	pc2.pos = at
	w2.depleted["fell_timber"] = {}
	for off in Work.AROUND:
		w2.depleted["fell_timber"][at + off] = w2.time + 30 * Clock.DAY
	var c := Work.check(w2, defs, pc2, "take_sapling")
	if c.why == "" or not c.why.contains("standing"):
		return "taken from felled ground: '%s'" % c.why
	if not Work.placed(w2, defs, pc2, "take_sapling"):
		return "the row should still be offered (with why not) on felled ground"
	# poles cut or wood chopped there likewise
	w2.depleted.erase("fell_timber")
	w2.depleted["cut_poles"] = {}
	for off in Work.AROUND:
		w2.depleted["cut_poles"][at + off] = w2.time + 30 * Clock.DAY
	if Work.check(w2, defs, pc2, "take_sapling").why == "":
		return "taken from ground cut over for poles"
	return _problems(w)


func cuttings_from_a_bush_not_picked_bare() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := Vector2i(-1, -1)
	for y in range(1, w.map.height - 1):
		for x in range(1, w.map.width - 1):
			if at.x < 0 and w.map.terrain_at(Vector2i(x, y)) == "berry_thicket" and w.map.walkable(Vector2i(x, y)) and w.structure_at(Vector2i(x, y)) == null:
				at = Vector2i(x, y)
	if at.x < 0:
		return "no thicket"
	pc.pos = at
	var why := _do(w, {"type": "work", "process": "take_cuttings", "repeat": false})
	if why != "":
		return "taking: " + why
	if Inventory.count(pc.inventory, "berry_cutting") < 1:
		return "cuttings (two a round, by skill): %s" % [pc.inventory]
	var w2 := _world()
	var pc2 = w2.pc_entity()
	pc2.pos = at
	w2.depleted["forage_berries"] = {}
	for off in Work.AROUND:
		w2.depleted["forage_berries"][at + off] = w2.time + 5 * Clock.DAY
	if Work.check(w2, defs, pc2, "take_cuttings").why == "":
		return "cuttings from a bush picked bare"
	return _problems(w)


func they_wilt_unplanted() -> String:
	var w := _world()
	_season(w, 1, 3, 12)   # summer: warm
	var pc = w.pc_entity()
	_give(w, pc.inventory, "sapling", 1)
	_give(w, pc.inventory, "berry_cutting", 2)
	Spoilage.tick(w, defs, 2 * Clock.DAY)
	if Inventory.count(pc.inventory, "sapling") != 1 or Inventory.count(pc.inventory, "berry_cutting") != 2:
		return "wilted within two days"
	Spoilage.tick(w, defs, 10 * Clock.DAY)
	if Inventory.count(pc.inventory, "sapling") != 0 or Inventory.count(pc.inventory, "berry_cutting") != 0:
		return "still fresh after twelve days: %s" % [pc.inventory]
	return _problems(w)


func planted_only_on_grass_or_meadow_in_season() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g := _grass(w, pc.pos)
	if g.x < 0:
		return "no grass"
	if Building.placement_problem(w, defs, "young_tree", g) != "":
		return "grass in spring: %s" % Building.placement_problem(w, defs, "young_tree", g)
	var meadow := Vector2i(-1, -1)
	for y in range(1, w.map.height - 1):
		for x in range(1, w.map.width - 1):
			var p := Vector2i(x, y)
			if meadow.x < 0 and w.map.terrain_at(p) == "meadow" and w.map.place_at(p).is_empty() and Building.placement_problem(w, defs, "young_bush", p) == "":
				meadow = p
	if meadow.x < 0:
		return "a bush should go on meadow"
	var wood := _among(w, "forest", pc.pos)
	var why := Building.placement_problem(w, defs, "young_tree", wood)
	if not why.contains("grass, meadow, or forest floor"):   # (0.95: forest floor takes a planting too)
		return "on forest: '%s'" % why
	for t in ["path", "village_ground", "berry_thicket"]:
		for y in range(1, w.map.height - 1):
			for x in range(1, w.map.width - 1):
				var p := Vector2i(x, y)
				if w.map.terrain_at(p) == t and w.structure_at(p) == null and w.map.walkable(p):
					if Building.placement_problem(w, defs, "young_bush", p) == "":
						return "a bush planted on %s" % t
					break
	Paths.set_kind(w, defs, g, "earth_path")
	if Building.placement_problem(w, defs, "young_tree", g) == "":
		return "planted on a path"
	Paths.set_kind(w, defs, g, "")
	_season(w, 1, 4)
	why = Building.placement_problem(w, defs, "young_tree", g)
	if not why.contains("summer-dry"):
		return "summer: '%s'" % why
	_season(w, 3, 4)
	why = Building.placement_problem(w, defs, "young_bush", g)
	if not why.contains("frozen"):
		return "winter: '%s'" % why
	_season(w, 2, 4)   # 0.94 (the designer): planting is spring-only, autumn too is refused
	why = Building.placement_problem(w, defs, "young_tree", g)
	if not (why.contains("autumn") and why.contains("plant in spring")):
		return "autumn: '%s'" % why
	# a plan laid in spring and left waits out the winter: no work on it till spring
	_season(w, 0, 4)
	_give(w, pc.inventory, "sapling", 1)
	if Commands.apply(w, defs, {"type": "place_plan", "structure": "young_tree", "x": g.x, "y": g.y}) != "":
		return "couldn't lay the plan in spring"
	_season(w, 3, 2)
	pc.pos = g
	why = Commands.apply(w, defs, {"type": "build"})
	if not why.contains("frozen"):
		return "worked on in winter: '%s'" % why
	return ""


func the_player_plants_one() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g := _grass(w, pc.pos)
	_give(w, pc.inventory, "berry_cutting", 1)
	var why := Commands.apply(w, defs, {"type": "place_plan", "structure": "young_bush", "x": g.x, "y": g.y})
	if why != "":
		return "laying it out: " + why
	pc.pos = g
	why = _do(w, {"type": "build"})
	if why != "":
		return "planting: " + why
	var ps := _plantings(w, "young_bush")
	if ps.size() != 1:
		return "%d young bushes" % ps.size()
	if not ps[0].has("planted") or int(ps[0].get("by", -1)) != pc.id:
		return "planted and by: %s" % [ps[0]]
	if Inventory.count(pc.inventory, "berry_cutting") != 0:
		return "the cutting is still carried"
	if Saplings.days_left(w, defs, ps[0]) < 59:
		return "days left %d" % Saplings.days_left(w, defs, ps[0])
	return _problems(w)


## Frost off for this one (it is the next scenario's), the days skipped one by one.
func a_young_tree_is_woods_in_two_years() -> String:
	var w := _world()
	var g := _grass(w, w.pc_entity().pos)
	var cost0: float = w.map.move_cost(g)
	var frost: Dictionary = defs.get_def("structures", "young_tree").grows.frost
	var was: float = frost.per_degree
	frost.per_degree = 0.0
	var s := _plant_at(w, "young_tree", g, w.time)
	for d in 119:
		_day(w)
	if _plantings(w, "young_tree").is_empty() or w.map.terrain_at(g) != "grass":
		frost.per_degree = was
		return "grown before two years (day %d): %s" % [Clock.day(w.time), w.map.terrain_at(g)]
	_day(w)
	frost.per_degree = was
	if not _plantings(w, "young_tree").is_empty():
		return "still a young tree after two years"
	if w.map.terrain_at(g) != "forest":
		return "the ground is %s, not woods" % w.map.terrain_at(g)
	if w.map.move_cost(g) <= cost0:
		return "woods should be slower underfoot than grass"
	var grew := w.events.filter(func(ev): return ev.kind == "planting_grew")
	if grew.is_empty():
		return "no planting_grew event"
	# the woods it became give what woods give
	var pc = w.pc_entity()
	pc.pos = g
	if not Work.placed(w, defs, pc, "chop_firewood"):
		return "no firewood to be had from the new woods"
	return _problems(w)


func a_young_bush_is_a_thicket_bearing_from_summer() -> String:
	var w := _world()
	var g := _grass(w, w.pc_entity().pos, "young_bush")
	var frost: Dictionary = defs.get_def("structures", "young_bush").grows.frost
	var was: float = frost.per_degree
	frost.per_degree = 0.0
	_plant_at(w, "young_bush", g, w.time)   # spring, year 1
	for d in 60:
		_day(w)
	frost.per_degree = was
	if w.map.terrain_at(g) != "berry_thicket":
		return "after a year the ground is %s" % w.map.terrain_at(g)
	if Clock.season(w.time, defs.config.calendar) != "spring":
		return "expected the second spring, it's %s" % Clock.season(w.time, defs.config.calendar)
	if not Work.depleted(w, g, "forage_berries"):
		return "a new thicket bears at once in spring"
	while Clock.season(w.time, defs.config.calendar) == "spring":
		_day(w)
	if Work.depleted(w, g, "forage_berries"):
		return "summer, and it still doesn't bear"
	var pc = w.pc_entity()
	pc.pos = g
	if Work.check(w, defs, pc, "forage_berries").why != "":
		return "can't forage the new thicket in summer: %s" % Work.check(w, defs, pc, "forage_berries").why
	return _problems(w)


func a_first_winter_frost_kills_some() -> String:
	var g: Dictionary = defs.get_def("structures", "young_tree").grows
	if Saplings.frost_chance(g, -5.0) != 0.0:
		return "a mild night kills"
	if not (Saplings.frost_chance(g, -20.0) > Saplings.frost_chance(g, -14.0) and Saplings.frost_chance(g, -14.0) > 0.0):
		return "harder frost should kill more: %.3f %.3f" % [Saplings.frost_chance(g, -20.0), Saplings.frost_chance(g, -14.0)]
	var w := _world(3, false)
	_season(w, 2, 14, 9)   # the last day of autumn
	var tiles := []
	for y in range(20, w.map.height - 20, 2):
		for x in range(20, w.map.width - 20, 2):
			var p := Vector2i(x, y)
			if tiles.size() < 300 and w.map.terrain_at(p) == "grass" and w.structure_at(p) == null:
				tiles.append(p)
	for p in tiles:
		_plant_at(w, "young_tree", p, w.time)
	var old := []   # planted a year and more ago: past their first winter
	for y in range(21, w.map.height - 20, 2):
		for x in range(21, w.map.width - 20, 2):
			var p := Vector2i(x, y)
			if old.size() < 100 and w.map.terrain_at(p) == "grass" and w.structure_at(p) == null:
				old.append(_plant_at(w, "young_tree", p, w.time - 70 * Clock.DAY))
	for d in 15:
		_day(w)
	var young_left := 0
	for s in _plantings(w, "young_tree"):
		if int(s.planted) > w.time - 30 * Clock.DAY:
			young_left += 1
	var died: int = tiles.size() - young_left
	var share := float(died) / float(tiles.size())
	print("  first winter: %d of %d young trees died (%.0f%%)" % [died, tiles.size(), share * 100.0])
	if share < 0.03 or share > 0.8:
		return "%.0f%% died in their first winter" % (share * 100.0)
	for s in old:
		if not s in w.structures:
			return "a tree past its first winter died of frost"
	if w.events.filter(func(ev): return ev.kind == "planting_died").size() != died:
		return "one planting_died event each"
	return _problems(w)


func the_ground_is_kept_through_a_save() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var g := _grass(w, pc.pos)
	var frost: Dictionary = defs.get_def("structures", "young_tree").grows.frost
	var was: float = frost.per_degree
	frost.per_degree = 0.0
	var s := _plant_at(w, "young_tree", g, w.time)
	s["by"] = pc.id
	var g2 := _grass(w, pc.pos + Vector2i(6, 6))
	_plant_at(w, "young_tree", g2, w.time - 100 * Clock.DAY)
	# young, saved: comes back young, with when and by whom
	var r = Codec.from_dict(Codec.to_dict(w, defs, "0.54.0"), defs)
	if r.world == null:
		frost.per_degree = was
		return "didn't load: %s" % [r]
	var w2: World = r.world
	w2._defs = defs
	var back := _plantings(w2, "young_tree").filter(func(x): return Vector2i(int(x.pos[0]), int(x.pos[1])) == g)
	if back.size() != 1 or int(back[0].planted) != int(s.planted) or int(back[0].get("by", -1)) != pc.id:
		frost.per_degree = was
		return "the young tree came back as %s" % [back]
	for d in 25:
		_day(w2)
	frost.per_degree = was
	if w2.map.terrain_at(g2) != "forest":
		return "the older one should have grown: %s" % w2.map.terrain_at(g2)
	var r2 = Codec.from_dict(Codec.to_dict(w2, defs, "0.54.0"), defs)
	var w3: World = r2.world
	if w3.map.terrain_at(g2) != "forest":
		return "after a reload the grown tree is %s" % w3.map.terrain_at(g2)
	if w3.map.terrain_at(g) != "grass" or _plantings(w3, "young_tree").size() != 1:
		return "the young one after a second reload: %s, %d" % [w3.map.terrain_at(g), _plantings(w3, "young_tree").size()]
	return _problems(w3)


func households_want_what_is_short() -> String:
	var w := _world()
	var home: String = Places.home_id(w, w.pc_entity())
	var hw := Saplings.want(w, defs, home)
	var c := Saplings.count_about(w, defs, home)
	print("  %s: %s, want %s" % [home, c, hw])
	if String(hw.get("kind", "")) == "berries":
		return "the homestead has %d thickets about it: no bushes wanted" % int(c.berries)
	var em := Saplings.want(w, defs, "eastmere")
	print("  eastmere: %s, want %s" % [Saplings.count_about(w, defs, "eastmere"), em])
	if String(em.get("kind", "")) != "berries":
		return "Eastmere, with no thickets about it, should want bushes: %s" % [em]
	if Saplings.site(w, defs, "eastmere", "berries").x < 0:
		return "nowhere at Eastmere to plant a bush"
	# out of season: nothing
	_season(w, 1, 3)
	if not Saplings.decide(w, defs, _villager(w, "eastmere")).is_empty():
		return "planting in summer"
	if Saplings.bent_mult(w, defs, "eastmere", "berries") != 1.0:
		return "the themes' hook is 1 until themes054 weights it"
	return ""


## The bubble: the homestead's thickets gone, a provided household plants a bush within a few days.
func villagers_plant_berry_bushes() -> String:
	var w := _world()
	var home: String = Places.home_id(w, w.pc_entity())
	var cleared := _clear_thickets(w, home)
	_provide(w, home)
	var wt := Saplings.want(w, defs, home)
	if String(wt.get("kind", "")) != "berries":
		return "%d thickets cleared, and no bushes wanted: %s %s" % [cleared, wt, Saplings.count_about(w, defs, home)]
	var site := Saplings.site(w, defs, home, "berries")
	if site.x < 0:
		return "no site"
	var area: Rect2i = Places.area(w, home)
	if area.has_point(site) or site.x < area.position.x - Saplings.REACH or site.x >= area.end.x + Saplings.REACH:
		return "a site %s out of the way of home %s" % [site, area]
	for id in w.entity_ids():   # (no offers to the player: they stop nobody, but keep the run plain)
		w.entities[id].ai["offered_at"] = w.time + 30 * Clock.DAY
	var chose := 0
	for k in 8 * 24 * 6:   # (0.99: eight days: a newcomer may move in first, and a hut for them comes before bushes)
		Sim.run(w, defs, 600)
		for o in Places.members(w, home):
			if String(o.ai.get("goal", "")) == "plant":
				chose += 1
		if not _plantings(w, "young_bush").is_empty():
			break
	var built := _plantings(w, "young_bush")
	print("  chose plant %d times; %d young bushes; day %d" % [chose, built.size(), Clock.day(w.time)])
	if built.is_empty():
		var v = _villager(w, home)
		return "no bush planted in eight days (chose it %d times; %s: %s, carrying %s)" % [chose, v.name, v.ai.get("goal", ""), v.inventory]
	if int(built[0].get("by", -1)) == w.pc:
		return "the player planted it?"
	return _problems(w)


func villagers_replant_felled_woods() -> String:
	var w := _world()
	var home: String = Places.home_id(w, w.pc_entity())
	var box: Rect2i = Places.area(w, home).grow(Saplings.REACH)
	w.depleted["fell_timber"] = {}
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var p := Vector2i(x, y)
			if w.map.in_bounds(p) and w.map.has_tag(p, "forest"):
				w.depleted["fell_timber"][p] = w.time + 80 * Clock.DAY
	var wt := Saplings.want(w, defs, home)
	if String(wt.get("kind", "")) != "woods":
		return "the woods about home felled, and no replanting wanted: %s %s" % [wt, Saplings.count_about(w, defs, home)]
	var site := Saplings.site(w, defs, home, "woods")
	if site.x < 0:
		return "no site for a tree"
	var edge := false
	for off in Work.AROUND:
		edge = edge or w.map.has_tag(site + off, "forest")
	if not edge:
		return "a tree planted away from the woods' edge at %s" % [site]
	# untouched woods want nothing
	var w2 := _world()
	if String(Saplings.want(w2, defs, home).get("kind", "")) == "woods":
		return "replanting woods nobody has felled"
	# away (the hourly tier): an hour or two plants it
	var v = _villager(w, home)
	v.tier = 2
	for h in 3:
		Saplings.hour_away(w, defs, v)
	if _plantings(w, "young_tree").is_empty():
		return "three hours away planted no tree (%s)" % [Saplings.decide(w, defs, v)]
	if Inventory.count(v.inventory, "sapling") != 0:
		return "a sapling left over in the pack"
	return _problems(w)


## The day step: Eastmere, with no thickets, plants bushes through a skipped spring; a year on
## they are thickets, and it stops once it has what it wants.
func the_day_step_keeps_up() -> String:
	var w := _world(7)
	_season(w, 0, 0, 6)
	var c0 := Saplings.count_about(w, defs, "eastmere")
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 15)
	var young := _plantings(w).filter(func(s): return Places.area(w, "eastmere").grow(Saplings.REACH).has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))))
	print("  a skipped spring: %d plantings about Eastmere; %d in all" % [young.size(), _plantings(w).size()])
	if young.is_empty():
		return "a skipped spring planted nothing at Eastmere"
	# 0.65: what it wants is taken while it plants as well as at the end: a villager who dies or
	# leaves in the year and a half lowers the end's want below what was rightly planted for three
	var wants := Saplings.target(w, defs, "eastmere", "berries")
	Chronicle.run_days(w, defs, 75)
	var c1 := Saplings.count_about(w, defs, "eastmere")
	wants = maxi(wants, Saplings.target(w, defs, "eastmere", "berries"))
	print("  a year and a half on: Eastmere %s -> %s; wants %d berries, %d of the place" % [c0, c1,
			wants, load("res://sim/systems/priorities.gd").members(w, "eastmere").size()])
	if int(c1.berries) <= int(c0.berries):
		return "no thickets grew at Eastmere: %s -> %s" % [c0, c1]
	if int(c1.berries) + int(c1.young_berries) > wants + 1:
		return "planted past what it wants: %s" % [c1]
	return _problems(w)


## Live, the world away from the player (tiers 2 and 3) plants in spring too.
func far_villages_plant_live() -> String:
	var w := _world(7)
	_season(w, 0, 1, 6)
	var t0 := w.time
	# 0.80.1: the villages' ways held out of it (every theme's `plant` effect 0 for the run, put
	# back after): what a village's ways do to its planting is a_village_s_ways_weigh_the_planting's.
	# The ways come from the founding's draws (the heads' life aims lead them), and since 0.79's
	# merge (simpler livestock with cheaper warmth) this seed's Brackenford and Eastmere are founded
	# given to stone and iron (strength 2.0 and 1.1: x0 planting, by design), so nobody away wanted
	# to plant at all (on either branch alone, Eastmere came out given to magic, or to hunting and
	# farming, and planted on day 8.7).
	var plant_fx := {}
	for th in defs.config.themes.list:
		if th.get("effects", {}).has("plant"):
			plant_fx[String(th.id)] = th.effects.plant
			th.effects.plant = 0.0
	var msg := _far_villages_plant_live(w, t0)
	for th in defs.config.themes.list:
		if plant_fx.has(String(th.id)):
			th.effects.plant = plant_fx[String(th.id)]
	return msg


func _far_villages_plant_live(w: World, t0: int) -> String:
	# 0.54.2: six days, not three (the households now see to their tools first: a stone hoe and
	# sickle, the forge's axe; on this seed Brackenford's one planting by day 3 was the margin
	# before, and Eastmere's first come on days 5 and 6)
	# 0.69: up to twelve, stopping at the first (planting is the lowest chore, 0.15: whether one
	# household's spare hour comes on day 5 or day 8 turns on every draw before it, and 0.69's
	# finds moved them; on 0.68.1 this seed's one planting, the hermitage's, came on day 3)
	for k in 12 * 24 * 6:
		Sim.run(w, defs, 600)
		if k % 36 == 35 and k >= 6 * 24 * 6 - 1 and not _plantings(w).is_empty():
			break
	var by_place := {}
	for s in _plantings(w):
		var p: Dictionary = w.map.place_at(Vector2i(int(s.pos[0]), int(s.pos[1])))
		var by = w.entities.get(int(s.get("by", -1)))
		var home: String = Places.home_id(w, by) if by != null else "?"
		by_place[home] = int(by_place.get(home, 0)) + 1
	print("  live spring days (%.1f): plantings by home %s" % [(w.time - t0) / float(Clock.DAY), by_place])
	if by_place.is_empty():
		return "nobody away planted anything in twelve spring days"
	return _problems(w)


func old_worlds_load_clean() -> String:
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
		if not _plantings(w).is_empty():
			return "%s: an old world has plantings" % n
		var p := Invariants.check(w, defs)
		if not p.is_empty():
			return "%s: %s" % [n, p]
		Sim.run(w, defs, Clock.HOUR)
		if not Invariants.check(w, defs).is_empty():
			return "%s after an hour: %s" % [n, Invariants.check(w, defs)]
	return ""


## 0.54 (the lead, at the merge with themes): a village given to stone and iron never replants the
## woods; one given to the woods or the hearth replants and plants bushes more readily. 0.54.1
## (playtest: "hearth- and hunting/woods-bent villages plant more, mining/construction villages next
## to none"): the themes' `plant` effect, the same for both kinds, continuous, and in the target.
func a_village_s_ways_weigh_the_planting() -> String:
	var Bent = load("res://sim/systems/bent.gd")
	var w := _world()
	var pid := "eastmere"
	var pe = w.entities[int(w.place_ids[pid])]
	var mix := func(m: Dictionary):
		var out := {}
		var rest := 1.0
		for th in m:
			rest -= float(m[th])
		var others: Array = Bent.ids(defs).filter(func(t): return not m.has(t))
		for th in Bent.ids(defs):
			out[th] = float(m[th]) if m.has(th) else rest / float(maxi(1, others.size()))
		pe.ai[Bent.KEY] = Bent._thousandths(out)
		Bent._rev += 1
	mix.call({})
	var plain := Saplings.target(w, defs, pid, "berries")
	var plain_w := Saplings.target(w, defs, pid, "woods")
	mix.call({"mining": 0.6})
	for k in ["woods", "berries"]:
		if Saplings.bent_mult(w, defs, pid, k) != 0.0:
			return "a village of stone and iron still plants %s: x%.2f" % [k, Saplings.bent_mult(w, defs, pid, k)]
	if Saplings.target(w, defs, pid, "berries") != 0 or not Saplings.want(w, defs, pid).is_empty():
		return "a village of stone and iron wants %d thickets: %s" % [Saplings.target(w, defs, pid, "berries"), Saplings.want(w, defs, pid)]
	# A share for a strength (Bent.strengths: share x themes - 1): 0.60's ninth theme (the pious)
	# made an even share 1/9, so a fixed 0.2 became strength 0.8 and planted none (x0.00): the
	# leaning is asked for by its strength, not a share that meant it with eight themes.
	var n_th := float(Bent.ids(defs).size())
	mix.call({"mining": 1.6 / n_th})   # (strength 0.6: a leaning, not a calling)
	var some := Saplings.bent_mult(w, defs, pid, "berries")
	if some <= 0.0 or some > 0.15:
		return "a village leaning to stone and iron should plant next to none, not none at all: x%.2f" % some
	for th in ["hunting", "hearth"]:
		mix.call({th: 2.0 / n_th})   # (strength 1: twice an even share)
		for k in ["woods", "berries"]:
			if Saplings.bent_mult(w, defs, pid, k) < 1.8:
				return "a village of %s should plant clearly more %s: x%.2f" % [th, k, Saplings.bent_mult(w, defs, pid, k)]
		if Saplings.target(w, defs, pid, "berries") < plain * 3 / 2 or Saplings.target(w, defs, pid, "woods") < plain_w * 3 / 2:
			return "%s: wants %d thickets and %d woods, against %d and %d" % [th, Saplings.target(w, defs, pid, "berries"), Saplings.target(w, defs, pid, "woods"), plain, plain_w]
	# continuous: a little more of the woods, a little more planting
	mix.call({"hunting": 0.15})
	var a := Saplings.bent_mult(w, defs, pid, "woods")
	mix.call({"hunting": 0.18})
	var b := Saplings.bent_mult(w, defs, pid, "woods")
	if not (b > a and a > 1.0):
		return "not continuous: x%.2f at 0.15, x%.2f at 0.18" % [a, b]
	# the chore stays below an aim however keen
	mix.call({"hunting": 0.6})
	var v = _villager(w, pid)
	_clear_thickets(w, pid)
	var ch := Saplings.chore(w, defs, v)
	if not ch.is_empty() and float(ch.score) >= 0.2:
		return "the planting chore scored %.3f" % float(ch.score)
	return ""


# --- 0.54.1: tending, withering, what a household wants ---------------------------------------

## A planting wants a hand every few days, as a field: due a day before; rain waters it; a summer
## drought wants it sooner; nothing under the snow; overdue it counts neglect and grows slower.
func young_plantings_want_tending() -> String:
	var wi: Dictionary = defs.get_def("structures", "young_bush").grows.tending.wither
	var was: float = wi.per_day
	wi.per_day = 0.0   # (no withering in this one: the next scenario's)
	var msg := _tending_clock()
	wi.per_day = was
	return msg


func _tending_clock() -> String:
	var w := _world()
	var g := _grass(w, w.pc_entity().pos, "young_bush")
	var s := _plant_at(w, "young_bush", g, w.time)
	s["tended"] = w.time
	var every := int(defs.get_def("structures", "young_bush").grows.tending.every_days)
	if Saplings.tending_due(w, defs, s):
		return "wants tending the moment it is planted"
	for d in every - 2:
		_day_as(w, "fair", 0)
	if Saplings.tending_due(w, defs, s):
		return "due %d days on, with %d to go" % [every - 2, every]
	_day_as(w, "fair", 0)
	if not Saplings.tending_due(w, defs, s) or Saplings.overdue_days(w, defs, s) > 0.0:
		return "a day before its time it should want tending, not be overdue (%.1f)" % Saplings.overdue_days(w, defs, s)
	var left0 := Saplings.days_left(w, defs, s)
	for d in 3:
		_day_as(w, "fair", 0)
	if int(s.get("neglect", 0)) < 2 or Saplings.overdue_days(w, defs, s) <= 0.0:
		return "three days past due and neglect %d, overdue %.1f" % [int(s.get("neglect", 0)), Saplings.overdue_days(w, defs, s)]
	if Saplings.days_left(w, defs, s) <= left0 - 3:
		return "a neglected planting grows at full pace: %d days left, %d three days before" % [Saplings.days_left(w, defs, s), left0]
	if Saplings.tending_words(w, defs, s).find("untended") < 0:
		return "its words don't say it's untended: " + Saplings.tending_words(w, defs, s)
	# rain waters it
	s["tended"] = w.time
	var dry_due := Saplings.due_at(w, defs, s)
	_day_as(w, "rain", 0)
	if Saplings.due_at(w, defs, s) <= dry_due - Clock.DAY or not s.has("watered"):
		return "rain didn't water it"
	# a summer drought wants it sooner
	var w2 := _world()
	_season(w2, 1, 8, 9)
	var s2 := _plant_at(w2, "young_bush", g, w2.time - 2 * Clock.DAY)
	s2["tended"] = w2.time - Clock.DAY
	w2.weather["dry"] = 0
	var normal := Saplings.due_at(w2, defs, s2)
	w2.weather["dry"] = int(defs.config.climate.weather.drought_days)
	var drought := Saplings.due_at(w2, defs, s2)
	if drought >= normal:
		return "a drought doesn't hurry the tending: %d vs %d" % [drought, normal]
	# nothing under the snow, and the clock starts again in spring
	var w3 := _world()
	_season(w3, 3, 0, 9)
	var s3 := _plant_at(w3, "young_bush", g, w3.time - 20 * Clock.DAY)
	s3["tended"] = w3.time - 20 * Clock.DAY
	var fr: Dictionary = defs.get_def("structures", "young_bush").grows.frost
	var fw: float = fr.per_degree
	fr.per_degree = 0.0
	for d in 15:
		_day(w3, false)
	fr.per_degree = fw
	if not s3 in w3.structures or int(s3.get("neglect", 0)) > 0 or Saplings.overdue_days(w3, defs, s3) > 0.0:
		return "a winter untended counted neglect %d" % int(s3.get("neglect", 0))
	if Saplings.tending_due(w3, defs, s3):
		return "it wants tending the first day of spring, straight from the snow"
	# one planted before tending (an older world's): its clock starts at the next day's turn
	var s4 := _plant_at(w, "young_bush", _grass(w, g + Vector2i(5, 5), "young_bush"), w.time - 30 * Clock.DAY)
	_day_as(w, "fair", 0)
	if not s4.has("tended") or int(s4.get("neglect", 0)) > 0:
		return "an older world's planting counted neglect at once: %s" % [s4]
	return _problems(w)


## Untended, young plantings wither: none before their time, more the longer they go; tended, none.
func untended_plantings_wither() -> String:
	var w := _world(3, false)
	_season(w, 0, 0, 9)   # the first of spring: a cool fortnight
	var left := []
	var kept := []
	for p in _spread(w, 400):
		var s := _plant_at(w, "young_bush", p, w.time)
		s["tended"] = w.time
		(left if left.size() <= kept.size() else kept).append(s)
	var every := int(defs.get_def("structures", "young_bush").grows.tending.every_days)
	var died_by := []
	for d in 14:
		for s in kept:
			s["tended"] = w.time
		_day_as(w, "fair", 0)
		died_by.append(left.filter(func(s): return not s in w.structures).size())
	var kept_died := kept.filter(func(s): return not s in w.structures).size()
	print("  untended, dead by day: %s of %d; tended: %d dead" % [died_by, left.size(), kept_died])
	if died_by[every - 1] > 0:
		return "%d withered before they were due" % died_by[every - 1]
	if kept_died > 0:
		return "%d tended plantings withered" % kept_died
	var share := float(died_by[-1]) / float(left.size())
	if share < 0.15 or share > 0.8:
		return "%.0f%% withered in nine days overdue" % (share * 100.0)
	if died_by[-1] - died_by[-4] <= died_by[every + 3] - died_by[every]:   # (three days late on against the first three overdue)
		return "the dying should quicken the longer they go: %s" % [died_by]
	var evs := w.events.filter(func(ev): return ev.kind == "planting_died")
	if evs.size() != died_by[-1] or evs.any(func(ev): return String(ev.data.get("why", "")) != "neglect"):
		return "one planting_died (neglect) each: %d events for %d" % [evs.size(), died_by[-1]]
	var sentence: String = load("res://view/event_text.gd").sentence(evs[0], w, defs)
	if sentence.find("untended") < 0:
		return "the words: " + sentence
	return _problems(w)


## A dry hot spell in summer kills the untended faster; wet weather spares them; tended, none die.
func a_dry_hot_spell_withers_the_untended() -> String:
	var s0 := {"type": "young_bush", "pos": [0, 0], "planted": 0, "tended": 0}
	var wc := World.new()
	wc.time = 30 * Clock.DAY
	wc.weather = {"day": 30, "dry": 0}
	var cool := Saplings.wither_chance(wc, defs, s0, 12.0)
	wc.weather["dry"] = 8
	var hot := Saplings.wither_chance(wc, defs, s0, 26.0)
	var hotter := Saplings.wither_chance(wc, defs, s0, 28.0)
	if not (hotter > hot and hot > cool and cool > 0.0):
		return "heat and drought should kill the overdue more: cool %.3f, hot %.3f, hotter %.3f" % [cool, hot, hotter]
	var out := {}
	for run in ["dry", "wet", "tended"]:
		var w := _world(3, false)
		_season(w, 1, 1, 9)   # summer
		var all := []
		for p in _spread(w, 200):
			var s := _plant_at(w, "young_bush", p, w.time - 3 * Clock.DAY)
			s["tended"] = w.time - 3 * Clock.DAY
			all.append(s)
		for d in 10:
			w.weather["offset"] = 3.0
			if run == "tended":
				for s in all:
					s["tended"] = w.time
			_day_as(w, "rain" if run == "wet" else "fair", 0 if run == "wet" else 6 + d)
			w.weather["offset"] = 3.0   # (a hot spell: the day's swing up)
		out[run] = all.filter(func(s): return not s in w.structures).size()
		if run == "dry":
			var evs := w.events.filter(func(ev): return ev.kind == "planting_died")
			if evs.is_empty() or evs.any(func(ev): return String(ev.data.get("why", "")) != "dry"):
				return "the drought's dead should say so: %s" % [evs.slice(0, 2)]
	print("  ten summer days, 200 young bushes three days from their tending: dead in a hot drought %d, in the wet %d, tended %d" % [out.dry, out.wet, out.tended])
	if out.dry < 100:
		return "a hot drought killed only %d of 200 untended" % out.dry
	if out.wet > out.dry / 4:
		return "wet weather spares them: %d against %d" % [out.wet, out.dry]
	if out.tended != 0:
		return "%d tended through the drought died" % out.tended
	return ""


## PC parity: the player tends anyone's (Do, beside it); another household's earns its regard, as a
## hand at their field; one past needing it isn't offered.
func the_player_tends_another_household_s() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var mine: String = Places.home_id(w, pc)
	var g := _about(w, "eastmere")
	if g.x < 0:
		return "nowhere about Eastmere to plant"
	var s := _plant_at(w, "young_bush", g, w.time - 6 * Clock.DAY)
	s["tended"] = w.time - 6 * Clock.DAY
	if Saplings.owner(w, s) != "eastmere":
		return "a bush by Eastmere is %s's" % Saplings.owner(w, s)
	pc.pos = Places.beside(w, defs, s, g + Vector2i(1, 0))
	var pid: String = Saplings.cfg(defs).tend
	if pid == "" or not Work.placed(w, defs, pc, pid) or Work.check(w, defs, pc, pid).why != "":
		return "tending isn't offered beside it: %s" % (Work.check(w, defs, pc, pid).why if pid != "" else "no process")
	var m = _villager(w, "eastmere")
	var before := Social.opinion(w, m.id, pc.id)
	var why := _do(w, {"type": "work", "process": pid, "repeat": false})
	if why != "":
		return "tending: " + why
	if world_time_since(w, s) > Clock.HOUR:
		return "not tended: %s" % [s]
	if Social.opinion(w, m.id, pc.id) <= before:
		return "%s thinks no better of whoever tended their bush (%.1f -> %.1f)" % [m.name, before, Social.opinion(w, m.id, pc.id)]
	if w.events.filter(func(ev): return ev.kind == "lent_a_hand" and ev.who.has(pc.id)).is_empty():
		return "no lent_a_hand"
	if w.events.filter(func(ev): return ev.kind == "tended_planting" and ev.who.has(pc.id)).is_empty():
		return "no tended_planting for the toast"
	# one of their own home: no thanks asked for
	var g2 := _about(w, mine)
	var s2 := _plant_at(w, "young_bush", g2, w.time - 6 * Clock.DAY)
	s2["tended"] = w.time - 6 * Clock.DAY
	pc.pos = Places.beside(w, defs, s2, g2 + Vector2i(1, 0))
	var hands := w.events.filter(func(ev): return ev.kind == "lent_a_hand").size()
	why = _do(w, {"type": "work", "process": pid, "repeat": false})
	if why != "" or world_time_since(w, s2) > Clock.HOUR:
		return "tending at home: %s" % why
	if w.events.filter(func(ev): return ev.kind == "lent_a_hand").size() != hands:
		return "tending your own counted as a hand lent"
	# past its first year: nothing to tend
	var s3 := _plant_at(w, "young_tree", _grass(w, g2 + Vector2i(4, 4)), w.time - 80 * Clock.DAY)
	pc.pos = Places.beside(w, defs, s3, Vector2i(int(s3.pos[0]) + 1, int(s3.pos[1])))
	var near_young := false
	for x in _plantings(w):
		near_young = near_young or (x != s3 and Places.touches(defs, x, pc.pos))
	if not near_young and Work.placed(w, defs, pc, pid):
		return "tending offered beside a tree past needing it"
	return _problems(w)


func world_time_since(w: World, s: Dictionary) -> int:
	return w.time - int(s.get("tended", 0))


## Villagers tend their own as a chore (the bubble, the chore board): a household with young bushes
## due sees to them within a day and none wither.
func villagers_tend_what_they_planted() -> String:
	var w := _world()
	var home: String = Places.home_id(w, w.pc_entity())
	_provide(w, home)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time + 30 * Clock.DAY
	var ours := []
	var at := _about(w, home)
	for k in 3:
		var p := _grass(w, at + Vector2i(k * 3, 0), "young_bush")
		if p.x < 0 or Saplings.owner(w, {"pos": [p.x, p.y]}) != home:
			continue
		var s := _plant_at(w, "young_bush", p, w.time - 5 * Clock.DAY)
		s["tended"] = w.time - 5 * Clock.DAY + Clock.HOUR
		ours.append(s)
	if ours.size() < 2:
		return "only %d plantings about home" % ours.size()
	var board: Array = load("res://sim/systems/chore_list.gd").now(w, defs, home)
	if board.filter(func(c): return String(c.id) == "tend_plantings").is_empty():
		return "the chore board doesn't list the plantings' tending: %s" % [board.map(func(c): return c.id)]
	var v = _villager(w, home)
	var g: Dictionary = load("res://sim/systems/ai.gd").choose(w, defs, v)
	print("  %s chooses %s (%.2f)" % [v.name, g.get("name", ""), float(g.get("score", 0.0))])
	var t0 := w.time
	var chose := 0
	for k in 30 * 6:
		Sim.run(w, defs, 600)
		for o in Places.members(w, home):
			if String(o.ai.get("goal", "")) == "tend_planting":
				chose += 1
		if ours.all(func(s): return int(s.get("tended", 0)) > t0):
			break
	var done := ours.filter(func(s): return int(s.get("tended", 0)) > t0).size()
	print("  tend_planting chosen %d times; %d of %d tended by %s" % [chose, done, ours.size(), Clock.day(w.time)])
	if done < ours.size():
		return "%d of %d tended in thirty hours (chose it %d times; %s doing %s)" % [done, ours.size(), chose, v.name, v.ai.get("goal", "")]
	if not ours.all(func(s): return s in w.structures):
		return "one withered while they saw to it"
	if w.events.filter(func(ev): return ev.kind == "lent_a_hand").size() > 0:
		return "their own tending counted as a hand lent"
	return _problems(w)


## Away: the hourly tier tends; the day step and tier 3 keep their plantings alive through a skipped
## spring and summer that would kill the untended.
func tending_away_and_in_the_day_step() -> String:
	var w := _world(7)
	_season(w, 0, 0, 6)
	var v = _villager(w, "eastmere")
	var p := _about(w, "eastmere")
	var s := _plant_at(w, "young_bush", p, w.time - 6 * Clock.DAY)
	s["tended"] = w.time - 6 * Clock.DAY
	v.tier = 2
	Saplings.tend_hour(w, defs, v)
	if int(s.tended) != w.time:
		return "an hour away tended nothing (%s)" % [Saplings.most_due(w, defs, "eastmere")]
	# the day step: Eastmere's bushes, kept; lone bushes nobody's (far from every place), not.
	# A few plantings a run, so one or two withering by weather is noise: pooled over several worlds.
	var planted_n := 0
	var theirs_w := 0
	var lone_n := 0
	var lone_dead := 0
	for sd in DAY_STEP_SEEDS:
		var r := _day_step_trial(sd)
		if r.is_empty():
			return "seed %d: no grass far from every place for the lone bushes" % sd
		planted_n += int(r.planted)
		theirs_w += int(r.withered)
		lone_n += int(r.lone)
		lone_dead += int(r.lone_dead)
		if String(r.problems) != "":
			return "seed %d: %s" % [sd, r.problems]
	print("  pooled over %d worlds: Eastmere %d of %d withered; %d of %d lone bushes died untended" % [DAY_STEP_SEEDS.size(), theirs_w, planted_n, lone_dead, lone_n])
	if planted_n < 12:
		return "only %d plantings at Eastmere over %d worlds: too few to judge" % [planted_n, DAY_STEP_SEEDS.size()]
	if lone_n < 10 * DAY_STEP_SEEDS.size() or lone_dead * 2 < lone_n:
		return "untended in the same weather only %d of %d died" % [lone_dead, lone_n]
	var kept := float(theirs_w) / float(planted_n)
	var left := float(lone_dead) / float(lone_n)
	if kept > 0.3 or kept * 3.0 > left:
		return "%d of Eastmere's %d withered in the day step, against %d of %d untended" % [theirs_w, planted_n, lone_dead, lone_n]
	return _problems(w)


const DAY_STEP_SEEDS := [7, 3, 5, 11, 13, 17]


## One world: Eastmere's plantings through 28 skipped days of spring, and 30 lone bushes nobody tends
## in the same weather. {planted, withered, lone, lone_dead, problems}; {} when no lone ground.
func _day_step_trial(sd: int) -> Dictionary:
	var w := _world(sd)
	_season(w, 0, 0, 6)
	var lone_p := Vector2i(-1, -1)
	for q in _spread(w, 4000, 30):
		if Saplings.owner(w, {"pos": [q.x, q.y]}) == "" and Building.placement_problem(w, defs, "young_bush", q) == "":
			lone_p = q
			break
	if lone_p.x < 0:
		return {}
	var lone := []
	for k in 30:
		var q := _grass(w, lone_p + Vector2i((k % 6) * 2, (k / 6) * 2), "young_bush")
		if q.x >= 0 and Saplings.owner(w, {"pos": [q.x, q.y]}) == "":
			var ls := _plant_at(w, "young_bush", q, w.time)
			ls["tended"] = w.time
			lone.append(ls)
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 28)
	var theirs := Saplings.of_home(w, defs, "eastmere")
	var withered := w.events.filter(func(ev): return ev.kind == "planting_died" and String(ev.data.get("why", "")) in ["neglect", "dry"])
	var theirs_withered := withered.filter(func(ev): return Saplings.owner(w, {"pos": [int(ev.data.x), int(ev.data.y)]}) == "eastmere")
	var dead := lone.filter(func(x): return not x in w.structures).size()
	print("  seed %d, 28 skipped days: Eastmere has %d plantings, %d withered; %d of %d lone bushes died untended" % [sd, theirs.size(), theirs_withered.size(), dead, lone.size()])
	return {"planted": theirs.size() + theirs_withered.size(), "withered": theirs_withered.size(),
			"lone": lone.size(), "lone_dead": dead, "problems": _problems(w)}


## 0.54.1 (playtest: "planting targets driven by need, like building new fields"): bushes for a share
## of what the household eats, woods for its hearths' firewood and a few tiles a mouth; so the
## lone hermitage and Brackenford's two, with 8 and 10 thickets, want none (they wanted a dozen),
## Eastmere's three with none want about a dozen, and the woods a home wants grow with its hearths.
func what_a_household_wants_follows_its_needs() -> String:
	var Pri = load("res://sim/systems/priorities.gd")
	var w := _world()
	var c: Dictionary = Saplings.cfg(defs)
	var bush: Dictionary = defs.get_def("structures", "young_bush").grows.want
	var tree: Dictionary = defs.get_def("structures", "young_tree").grows.want
	var year := float(Clock.year_days(defs.config.calendar))
	if absf(float(c.kinds.berries.food) - 6.0 * 1.5 * 45.0 / 10.0) > 0.01 or absf(float(c.kinds.woods.fuel) - 4.0 * 60.0 / 40.0) > 0.01:
		return "a thicket's year %.1f, a tile of woods' firewood %.1f" % [float(c.kinds.berries.food), float(c.kinds.woods.fuel)]
	for pid in ["homestead", "brackenford", "hermitage", "eastmere"]:
		var n: int = Pri.members(w, pid).size()
		var heads := float(n)   # (a fresh world's are all grown)
		var b: float = float(bush.share) * heads * Pri._per_day(defs, "nutrition") * year / float(c.kinds.berries.food) * Saplings.vary(w, pid)
		var burn: float = Pri.burn_per_day(w, defs, Places.area(w, pid))
		var t: float = (float(tree.fuel) * burn * year / float(c.kinds.woods.fuel) + float(tree.a_head) * heads) * Saplings.vary(w, pid)
		print("  %s: %d people, burns %.1f a day: wants %d thickets (%.1f), %d woods (%.1f); has %s; want %s" % [pid, n, burn,
				Saplings.target(w, defs, pid, "berries"), b, Saplings.target(w, defs, pid, "woods"), t, Saplings.count_about(w, defs, pid), Saplings.want(w, defs, pid)])
		if Saplings.target(w, defs, pid, "berries") != roundi(b) or Saplings.target(w, defs, pid, "woods") != roundi(t):
			return "%s's targets %d and %d, not %d and %d" % [pid, Saplings.target(w, defs, pid, "berries"), Saplings.target(w, defs, pid, "woods"), roundi(b), roundi(t)]
	for pid in ["hermitage", "brackenford"]:
		if String(Saplings.want(w, defs, pid).get("kind", "")) == "berries":
			return "%s, with %d thickets for %d, wants bushes" % [pid, int(Saplings.count_about(w, defs, pid).berries), Pri.members(w, pid).size()]
	if Saplings.target(w, defs, "eastmere", "berries") < 8 or String(Saplings.want(w, defs, "eastmere").get("kind", "")) != "berries":
		return "Eastmere's three, no thickets: want %s" % [Saplings.want(w, defs, "eastmere")]
	# more mouths, more wanted; nobody home, nothing
	var e_before := Saplings.target(w, defs, "eastmere", "berries")
	var mover = _villager(w, "hermitage")
	var from_n: int = Pri.members(w, "hermitage").size()
	load("res://sim/systems/moving.gd").move(w, defs, mover, "eastmere", "check")
	if Pri.members(w, "eastmere").size() <= 3:
		return "the move didn't take (%s)" % Places.home_id(w, mover)
	if Saplings.target(w, defs, "eastmere", "berries") <= e_before:
		return "a fourth mouth at Eastmere wants no more thickets: %d" % Saplings.target(w, defs, "eastmere", "berries")
	if from_n == 1 and Saplings.target(w, defs, "hermitage", "berries") != 0:
		return "an empty hermitage wants %d thickets" % Saplings.target(w, defs, "hermitage", "berries")
	return ""


## 0.54.1 (playtest: "vary it a bit"): each place wants its own, by a hash (not a draw): +-25%,
## the same in the same world (and a reloaded one), another world's another.
func each_place_wants_its_own() -> String:
	var w := _world(7)
	var seen := {}
	var lo := 9.0
	var hi := 0.0
	for pid in ["homestead", "brackenford", "hermitage", "eastmere"]:
		var v := Saplings.vary(w, pid)
		if v < 1.0 - Saplings.VARY - 1e-6 or v > 1.0 + Saplings.VARY + 1e-6:
			return "%s varies by %.3f" % [pid, v]
		lo = minf(lo, v)
		hi = maxf(hi, v)
		seen[snappedf(v, 0.001)] = true
	if seen.size() < 3 or hi - lo < 0.1:
		return "the places hardly differ: %.3f..%.3f" % [lo, hi]
	var rng0 := w.rng.state
	var t0 := Saplings.target(w, defs, "eastmere", "berries")
	if w.rng.state != rng0:
		return "working out the target drew on world.rng"
	var r = Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if Saplings.vary(r.world, "eastmere") != Saplings.vary(w, "eastmere") or Saplings.target(r.world, defs, "eastmere", "berries") != t0:
		return "a reloaded world wants otherwise"
	var other := _world(8)
	var differ := false
	for pid in ["homestead", "brackenford", "hermitage", "eastmere"]:
		differ = differ or absf(Saplings.vary(other, pid) - Saplings.vary(w, pid)) > 0.01
	if not differ:
		return "another world's places want just the same"
	return ""


## 0.99 (playtest: "I can't build buildings on top of tree saplings and new bushes, I don't think that's
## intended"): a building may be laid over a young planting; the planting gives way as it stands.
func a_building_goes_up_over_a_planting() -> String:
	var w := _world()
	_season(w, 0)
	var pc = w.pc_entity()
	var g := _grass(w, pc.pos)
	if g.x < 0:
		return "no grass"
	var tree := _plant_at(w, "young_tree", g, w.time)
	tree["by"] = pc.id
	var bush := _plant_at(w, "young_bush", g + Vector2i(1, 0), w.time)
	bush["wild"] = 1
	w.index_structures(defs)
	var hut := "campfire"
	for t in ["hut", "drying_rack", "campfire"]:
		var fp: Array = defs.get_def("structures", t).get("footprint", [1, 1])
		if int(fp[0]) >= 2:
			hut = t
			break
	var why := Building.placement_problem(w, defs, hut, g)
	if why != "":
		return "a %s over a young tree and a young bush: %s" % [hut, why]
	if Building.placement_problem(w, defs, "young_tree", g) == "":
		return "a planting still can't go on a planting"
	if Building.place(w, defs, hut, g, pc.id) != "":
		return "placed"
	var plan: Dictionary = w.plans[-1]
	for inp in defs.get_def("structures", hut).build.get("inputs", []):
		plan.delivered[String(inp.item)] = int(inp.qty)
		w.ledger_change(String(inp.item), int(inp.qty))
	plan.labour = Building.labour_of(defs, plan) * Clock.HOUR - 1.0
	Building.add_labour(w, defs, pc, plan, 60)
	if w.plans.has(plan):
		return "built"
	if not _plantings(w).filter(func(x): return x == tree or x == bush).is_empty():
		return "the plantings under it are gone"
	var lost := w.events.filter(func(ev): return ev.kind == "planting_died" and String(ev.data.get("why", "")) == "built_over")
	if lost.size() != 1:
		return "the planted one is recorded as built over (the wild one unremarked): %d" % lost.size()
	return _problems(w)
