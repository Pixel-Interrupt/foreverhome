extends SceneTree
## Production (M3): gathering, cooking and drying, seasons and stations, fires and fuel,
## spoilage, storage, carrying, building from a plan, skills. tests/test_production.py
## runs it.
##   godot --headless --path game --script res://tools/check_production.gd -- --fixtures /abs/fixtures/saves
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Work := preload("res://sim/systems/work.gd")
const Building := preload("res://sim/systems/building.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Spoilage := preload("res://sim/systems/spoilage.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["forage_takes_time_and_yields", "picked_clean_then_regrows", "seasons_gate_processes",
			"cooking_needs_a_lit_fire", "fires_burn_out_and_take_fuel", "unlit_fire_gives_no_warmth",
			"food_spoils_faster_warm_and_damp", "cold_keeps_food", "store_and_take", "stacks_merge_freshness",
			"carrying_has_a_limit", "eating_from_the_store_beside_you", "dropping_makes_a_pile_and_plans_build_from_it", "pushing_at_a_wall_banks_no_time", "plan_placement_rules", "build_a_drying_rack", "cancel_returns_materials",
			"skill_grows_and_raises_yield", "weak_works_slower", "repeat_stops_when_it_cannot_go_on",
			"work_survives_a_save", "options_where_you_stand", "v3_world_gains_production"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", false)
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Runs time, keeping needs topped up so they don't interfere.
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	var step := Clock.HOUR
	while seconds > 0:
		var s := mini(step, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		seconds -= s


## A walkable tile next to (or on) terrain with a tag, nearest the spawn.
func _beside_tag(w: World, tag: String) -> Vector2i:
	for r in range(0, 120):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = w.map.spawn + Vector2i(dx, dy)
				if w.map.walkable(p) and w.structure_at(p) == null and w.map.has_tag(p + Vector2i(1, 0), tag):
					return p
	return Vector2i(-1, -1)


func _structure(w: World, type: String) -> Dictionary:
	return w.structures.filter(func(s): return s.type == type)[0]


## A tile next to a structure's footprint (its right-hand side).
func _beside(w: World, s: Dictionary) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Vector2i(s.pos[0] + fp[0], s.pos[1])


func _count(stacks: Array, item: String) -> int:
	return Inventory.count(stacks, item)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


# --- scenarios ------------------------------------------------------------------------

func forage_takes_time_and_yields() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.pos = _beside_tag(w, "berries")
	var before := _count(pc.inventory, "berries")
	var err := _go(w, {"type": "work", "process": "forage_berries"})
	if err != "":
		return err
	_run(w, 55 * 60)
	if _count(pc.inventory, "berries") != before:
		return "berries arrived before the hour's work was done"
	_run(w, 5 * 60)
	var got := _count(pc.inventory, "berries") - before
	# 0.60: 6 x the foraging curve at the player's level (skill 3: about 2.8, so 2 or 3), x the ground
	var lv: float = float(pc.skills.get("foraging", 0.0)) - defs.config.skills.xp_per_hour   # (the hour's own practice came after the yield)
	var x: float = 6.0 * Work.skill_mult(defs, defs.get_def("processes", "forage_berries"), lv)
	if got < int(floor(x * 0.8)) or got > int(ceil(x * 1.3)):
		return "foraged %d berries, expected about %.1f at skill %.1f" % [got, x, lv]
	return "" if pc.action == null else "a single round should end the work"


func picked_clean_then_regrows() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.pos = _beside_tag(w, "berries")
	# Pick every berry tile within reach clean.
	for i in 9:
		if _go(w, {"type": "work", "process": "forage_berries"}) != "":
			break
		_run(w, Clock.HOUR)
	var why: String = Work.check(w, defs, pc, "forage_berries").why
	if not why.begins_with("Picked clean"):
		return "expected the spot to be picked clean, got '%s'" % why
	_run(w, 10 * Clock.DAY + Clock.HOUR)
	return "" if Work.check(w, defs, pc, "forage_berries").why == "" else "berries didn't grow back after 10 days"


func seasons_gate_processes() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.pos = _beside_tag(w, "berries")
	w.time = 50 * Clock.DAY + 10 * Clock.HOUR  # winter
	var why := _go(w, {"type": "work", "process": "forage_berries"})
	return "" if why.begins_with("Only in spring, summer, and autumn") else "winter foraging should be refused: '%s'" % why


func cooking_needs_a_lit_fire() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Inventory.add(pc.inventory, "mushrooms", 3)
	Inventory.add(pc.inventory, "roots", 2)
	if not _go(w, {"type": "work", "process": "cook_mushroom_stew"}).contains("next to you"):
		return "cooking away from a fire should be refused"
	var fire := _structure(w, "campfire")
	pc.pos = _beside(w, fire)
	if _go(w, {"type": "work", "process": "cook_mushroom_stew"}) != "":
		return "couldn't cook beside the fire"
	_run(w, 45 * 60)
	if _count(pc.inventory, "mushroom_stew") < 1 or _count(pc.inventory, "mushrooms") != 0 or _count(pc.inventory, "roots") != 0:
		return "stew wasn't made from the inputs: %s" % pc.inventory
	return "" if _count(pc.inventory, "water") == 1 else "the stew should use one water"


func fires_burn_out_and_take_fuel() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var fire := _structure(w, "campfire")
	var start: float = defs.config.start.fire_fuel_hours
	if absf(fire.fuel - start) > 0.001:
		return "the campfire should start with %s fuel" % start
	_run(w, int(Fire.hours_left(defs, fire) * Clock.HOUR) + 60)
	if Fire.lit(fire):
		return "the fire should have burned out"
	if not w.events.any(func(e): return e.kind == "fire_out"):
		return "no 'fire_out' event"
	pc.pos = _beside(w, fire)
	Inventory.add(pc.inventory, "firewood", 3)
	if _go(w, {"type": "feed_fire", "qty": 2}) != "" or not Fire.lit(fire) or absf(Fire.hours_left(defs, fire) - 8.0) > 0.001:
		return "two firewood should relight it for eight hours, %.1f" % Fire.hours_left(defs, fire)
	return "" if _count(pc.inventory, "firewood") == 1 else "the firewood wasn't taken from the pack"


func unlit_fire_gives_no_warmth() -> String:
	var w := _world()
	var fire := _structure(w, "campfire")
	var p := _beside(w, fire)
	if Needs.fire_warmth(w, defs, p) <= 0.0:
		return "a lit fire should warm its neighbours"
	_run(w, int(Fire.hours_left(defs, fire) * Clock.HOUR) + Clock.HOUR)
	return "" if Needs.fire_warmth(w, defs, p) == 0.0 else "a dead fire still warms"


func food_spoils_faster_warm_and_damp() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hut := _structure(w, "hut")
	var t := 20 * Clock.DAY + 12 * Clock.HOUR  # summer
	w.time = t
	w.weather = {"day": Clock.day(t), "offset": 0.0}
	pc.inventory = [{"item": "berries", "qty": 5, "spoil": 0.0}]
	hut.storage = [{"item": "berries", "qty": 5, "spoil": 0.0}]
	pc.pos = _beside_tag(w, "berries")  # out in the open
	_run(w, 12 * Clock.HOUR)
	var out_spoil: float = pc.inventory[0].spoil
	var in_spoil: float = hut.storage[0].spoil
	if out_spoil <= in_spoil:
		return "food out in the open (%.1f) should spoil faster than in the hut (%.1f)" % [out_spoil, in_spoil]
	_run(w, 3 * Clock.DAY)
	if not pc.inventory.is_empty():
		return "summer berries in the open should be gone in 3.5 days: %s" % pc.inventory
	return "" if w.events.any(func(e): return e.kind == "rotted") else "no 'rotted' event"


func cold_keeps_food() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var t := 52 * Clock.DAY  # deep winter
	w.time = t
	w.weather = {"day": Clock.day(t), "offset": 0.0}
	pc.inventory = [{"item": "berries", "qty": 5, "spoil": 0.0}]
	_run(w, 2 * Clock.DAY)
	return "" if pc.inventory[0].spoil < 2.0 else "berries spoiled %.1f h in two winter days" % pc.inventory[0].spoil


func store_and_take() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hut := _structure(w, "hut")
	if _go(w, {"type": "store", "item": "berries", "qty": 2}) == "":
		return "storing away from the hut should be refused"
	pc.pos = _beside(w, hut)
	if _go(w, {"type": "store", "item": "berries", "qty": 4}) != "" or _count(hut.storage, "berries") != 4:
		return "couldn't store berries in the hut"
	# 0.70: the hut's store starts with the new crops' seed (Soil.populate), so what's asked is that no berries are left
	if _go(w, {"type": "take", "item": "berries", "qty": 10}) != "" or _count(pc.inventory, "berries") != 6 or _count(hut.storage, "berries") != 0:
		return "taking should bring back what's there (4)"
	return ""


func stacks_merge_freshness() -> String:
	var s := []
	Inventory.add(s, "berries", 2, 10.0)
	Inventory.add(s, "berries", 6, 2.0)
	if s.size() != 1 or s[0].qty != 8 or absf(s[0].spoil - 4.0) > 0.001:
		return "two stacks should merge with spoil averaged by quantity: %s" % s
	return ""


func carrying_has_a_limit() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var limit := Inventory.carry_limit(defs, pc)
	Inventory.add(pc.inventory, "poles", int(limit / 3.0))  # poles weigh 3
	pc.pos = _beside_tag(w, "forest")
	var why := _go(w, {"type": "work", "process": "cut_poles"})
	if why != "":   # 0.91.1: poles that won't fit are stacked where they are cut
		return "cutting poles on a full pack starts, piling what won't fit: '%s'" % why
	var d: Dictionary = defs.get_def("processes", "cut_poles")
	return "" if Work.pack_full(defs, pc, d) else "the pack should count as full: the poles go on a pile"


func plan_placement_rules() -> String:
	var w := _world()
	var hut := _structure(w, "hut")
	if Building.placement_problem(w, defs, "drying_rack", Vector2i(hut.pos[0], hut.pos[1])) == "":
		return "a plan on top of the hut should be refused"
	if Building.placement_problem(w, defs, "campfire", w.map.spawn).is_empty() == false:
		return "a campfire should be buildable on open ground"
	var water := _beside_tag(w, "water") + Vector2i(1, 0)
	if not w.map.walkable(water) and Building.placement_problem(w, defs, "campfire", water) == "":
		return "a plan in the stream should be refused"
	return ""


func build_a_drying_rack() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var site: Vector2i = w.map.spawn + Vector2i(0, 3)
	var racks: int = w.structures.filter(func(s): return s.type == "drying_rack").size()  # other places have their own
	if _go(w, {"type": "place_plan", "structure": "drying_rack", "x": site.x, "y": site.y}) != "":
		return "couldn't place the plan"
	pc.pos = site + Vector2i(0, -1)
	var why := _go(w, {"type": "build"})
	if not why.contains("4 poles and 2 thatch"):
		return "building without materials should list them, got '%s'" % why
	Inventory.add(pc.inventory, "poles", 4)
	Inventory.add(pc.inventory, "thatch", 2)
	if _go(w, {"type": "build"}) != "":
		return "couldn't start building with the materials"
	if _count(pc.inventory, "poles") != 0:
		return "materials weren't delivered"
	_run(w, 3 * Clock.HOUR)
	if not w.plans.size() == 1:
		return "finished too soon"
	_run(w, Clock.HOUR)
	if not w.plans.is_empty() or w.structures.filter(func(s): return s.type == "drying_rack").size() != racks + 1:
		return "the drying rack wasn't built after 4 labour-hours"
	if not w.events.any(func(e): return e.kind == "built"):
		return "building should be in the homestead's history"
	# And it works as a station.
	Inventory.add(pc.inventory, "mushrooms", 4)
	if not _go(w, {"type": "work", "process": "dry_mushrooms"}).contains("summer"):
		return "nothing dries in spring (0.35)"
	w.time += int(defs.config.calendar.season_days) * 86400   # summer: now it dries
	return _go(w, {"type": "work", "process": "dry_mushrooms"})


func cancel_returns_materials() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var site: Vector2i = w.map.spawn + Vector2i(0, 3)
	_go(w, {"type": "place_plan", "structure": "drying_rack", "x": site.x, "y": site.y})
	pc.pos = site + Vector2i(0, -1)
	Inventory.add(pc.inventory, "poles", 4)
	_go(w, {"type": "build"})
	_go(w, {"type": "cancel_plan", "plan": w.plans[0].id})
	return "" if w.plans.is_empty() and _count(pc.inventory, "poles") == 4 else "cancelling should return the poles"


func skill_grows_and_raises_yield() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var before: float = pc.skills.foraging
	pc.pos = _beside_tag(w, "meadow")
	_go(w, {"type": "work", "process": "dig_roots"})
	_run(w, 90 * 60)
	var gained: float = pc.skills.foraging - before
	var plain: float = 1.5 * defs.config.skills.xp_per_hour * Work.beginners_mult(defs, "foraging", before) * load("res://sim/systems/needs.gd").thriving_mult(defs, pc)   # 0.60: a beginner's first levels come quicker; 0.88 changed it: thriving learns faster
	if absf(gained - plain) > 0.001:
		return "90 min of digging should add %.3f foraging, added %.3f" % [plain, gained]
	# 0.60: a practised forager's yield, on the foraging curve: 6 x about 1.12 at 20, x 3.0 at 50.
	var d: Dictionary = defs.get_def("processes", "forage_berries")
	for lv in [20.0, 50.0]:
		pc.skills.foraging = lv
		var total := 0
		for i in 200:
			total += Work._yield(w, defs, pc, d, 6)
		var want: float = 6.0 * Work.skill_mult(defs, d, lv)
		if absf(total / 200.0 - want) >= 0.3:
			return "a forager of %d averaged %.2f berries, expected %.2f" % [int(lv), total / 200.0, want]
	return "" if 6.0 * Work.skill_mult(defs, d, 50.0) > 6.0 * Work.skill_mult(defs, d, 20.0) * 2.0 else "50 should be well over twice 20"


func weak_works_slower() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var full := Work.labour_seconds(defs, pc, "forage_berries")
	pc.needs["food"] = 45.0  # weak: capacity 0.7
	var weak := Work.labour_seconds(defs, pc, "forage_berries")
	return "" if full == 3600 and weak == roundi(3600 / 0.7) else "labour %d s fed, %d s weak" % [full, weak]


func repeat_stops_when_it_cannot_go_on() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var fire := _structure(w, "campfire")
	pc.pos = _beside(w, fire)
	Inventory.add(pc.inventory, "mushrooms", 6)
	Inventory.add(pc.inventory, "roots", 4)
	Inventory.add(pc.inventory, "water", 2)
	_go(w, {"type": "work", "process": "cook_mushroom_stew", "repeat": true})
	_run(w, 3 * Clock.HOUR)
	if pc.action != null:
		return "should stop when the ingredients run out"
	var stop: Array = w.events.filter(func(e): return e.kind == "work_stopped")
	return "" if not stop.is_empty() and stop[-1].data.done == 2 else "expected two rounds then a stop, got %s" % (stop[-1].data if not stop.is_empty() else "none")


func work_survives_a_save() -> String:
	var dir := ProjectSettings.globalize_path("user://check_production_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world()
	w.pc_entity().pos = _beside_tag(w, "forest")
	_go(w, {"type": "work", "process": "chop_firewood", "repeat": true})
	Sim.run(w, defs, 1500)
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	for x in [w, w2]:
		Sim.run(x, defs, 3 * Clock.HOUR)
	s.wipe()
	return "" if _form(w) == _form(w2) else "work went differently after a reload"


func options_where_you_stand() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.pos = _beside(w, _structure(w, "campfire"))
	var opts: Array = Work.options(w, defs, pc).map(func(o): return o[0])
	if not "cook_mushroom_stew" in opts:
		return "beside the fire, cooking should be offered: %s" % opts
	if "forage_berries" in opts and not w.map.has_tag(pc.pos, "berries"):
		return "berry foraging offered away from berries"
	return ""


func v3_world_gains_production() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v3_day2_needs.json"), defs)
	if r.world == null:
		return r.error
	var fire := _structure(r.world, "campfire")
	if not Fire.lit(fire) or not _structure(r.world, "hut").has("storage"):
		return "a v3 world should get lit fires and hut storage"
	for s in r.world.pc_entity().inventory:
		if not s.has("spoil"):
			return "stacks should gain freshness"
	Sim.run(r.world, defs, Clock.HOUR)
	return ""


## Standing by the hut's store, Eat takes from it directly (0.8.2: no need to take the
## food out first); the pack's own food still goes first when it's more perishable.
func eating_from_the_store_beside_you() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for s in pc.inventory.duplicate():
		if defs.get_def("items", s.item).get("properties", {}).get("nutrition", 0.0) > 0.0:
			w.ledger_change(s.item, -s.qty)
			pc.inventory.erase(s)
	var store = null
	for s in w.structures:
		if s.has("storage"):
			store = s
			break
	if store == null:
		return "no store on the map"
	pc.pos = Vector2i(store.pos[0], store.pos[1]) + Vector2i(1, 0)
	if Commands.store_near(w, defs, pc.pos) != store:
		return "the character should be beside the store"
	for st in store.storage:   # 0.70: the store starts with the new crops' seed: emptied through the ledger
		w.ledger_change(st.item, -int(st.qty))
	store.storage = []
	Inventory.add(store.storage, "roots", 5)
	w.ledger_change("roots", 5)
	pc.needs["food"] = 60.0
	var err := Commands.apply(w, defs, {"type": "satisfy", "need": "food"})
	if err != "":
		return err
	if Inventory.count(store.storage, "roots") >= 5 or pc.needs["food"] <= 60.0:
		return "eating beside the store should take from it: %s" % [store.storage]
	pc.pos += Vector2i(3, 0)
	pc.needs["food"] = 60.0
	err = Commands.apply(w, defs, {"type": "satisfy", "need": "food"})
	if not err.contains("nothing"):
		return "away from the store there's nothing to eat: '%s'" % err
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## 0.15: things can be put down (a pile where you stand, gone when emptied), and a plan takes
## its materials from the pack and from whatever is kept or dropped beside it: so a forge
## that needs more stone than one pack carries can be built in trips.
func dropping_makes_a_pile_and_plans_build_from_it() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.inventory.clear()
	w.ledger = {}
	for s in w.structures:
		if s.has("storage"):
			for st in s.storage:
				w.ledger_change(st.item, int(st.qty))
	Inventory.add(pc.inventory, "poles", 6)
	w.ledger_change("poles", 6)
	var err := Commands.apply(w, defs, {"type": "drop", "item": "poles", "qty": 4})
	if err != "":
		return err
	var pile = Commands.pile_at(w, defs, pc.pos)
	if pile == null or Inventory.count(pile.storage, "poles") != 4 or Inventory.count(pc.inventory, "poles") != 2:
		return "four poles should be in a pile underfoot, two kept"
	if Commands.apply(w, defs, {"type": "take", "item": "poles", "qty": 4}) != "" or Commands.pile_at(w, defs, pc.pos) != null:
		return "taking everything back should leave no pile"
	# A drying rack needs 4 poles and 2 thatch: poles dropped beside the plan, thatch in the pack.
	Inventory.add(pc.inventory, "thatch", 2)
	w.ledger_change("thatch", 2)
	Commands.apply(w, defs, {"type": "drop", "item": "poles", "qty": 6})
	var at: Vector2i = pc.pos + Vector2i(1, 0)
	err = Commands.apply(w, defs, {"type": "place_plan", "structure": "drying_rack", "x": at.x, "y": at.y})
	if err != "":
		return err
	var plan: Dictionary = w.plans[-1]
	err = Commands.apply(w, defs, {"type": "build", "plan": plan.id})
	if err != "":
		return err
	if not Building.missing(defs, plan).is_empty():
		return "the plan should have its poles from the pile and its thatch from the pack: still missing %s" % [Building.missing(defs, plan)]
	pile = Commands.pile_at(w, defs, pc.pos)
	if pile == null or Inventory.count(pile.storage, "poles") != 2:
		return "two poles should be left in the pile"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % p


## Holding the pad against something that won't give, then turning: one step at walking
## pace, not a dart (the blocked time used to be banked).
func pushing_at_a_wall_banks_no_time() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var wall := Vector2i(-1, -1)
	var stand := Vector2i(-1, -1)
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = pc.pos + Vector2i(dx, dy)
				if stand.x < 0 and w.map.in_bounds(p) and w.map.walkable(p) and w.map.in_bounds(p + Vector2i(1, 0)) and not w.map.walkable(p + Vector2i(1, 0)) \
						and w.map.walkable(p + Vector2i(-1, 0)) and w.map.walkable(p + Vector2i(-2, 0)) and w.map.walkable(p + Vector2i(-3, 0)):
					stand = p
					wall = p + Vector2i(1, 0)
	if stand.x < 0:
		return "no wall with open ground beside it near the start"
	pc.pos = stand
	var why := Commands.apply(w, defs, {"type": "walk_dir", "dx": 1, "dy": 0})
	if why == "":
		return "walking into the wall should be refused"
	Commands.apply(w, defs, {"type": "advance", "seconds": 600})  # ten minutes pushing
	if pc.pos != stand:
		return "pushing shouldn't move you"
	Commands.apply(w, defs, {"type": "walk_dir", "dx": -1, "dy": 0})
	Commands.apply(w, defs, {"type": "advance", "seconds": Sim.TICK})
	if pc.pos != stand:
		return "one tick after turning you should still be on the first step, not darting (at %s, started %s)" % [pc.pos, stand]
	return ""
