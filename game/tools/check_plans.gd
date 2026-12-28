extends SceneTree
## Building plans (0.35, systems/plans.gd) and skills to 100 (Work.effective_level).
## tests/test_plans.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Work := preload("res://sim/systems/work.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Mercantile := preload("res://sim/systems/mercantile.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["every_plan_has_a_sure_source", "a_ruin_can_be_worked_out_by_a_master",
			"new_buildings_need_their_plan", "orrin_teaches_a_plan", "study_a_standing_well", "read_a_written_plan",
			"a_ruin_can_hold_a_plan", "a_well_is_water_at_home", "an_old_world_gains_plans_skills_and_the_well_once",
			"plans_are_saved", "skills_go_to_100_with_less_each_level", "quarried_rock_is_rubble", "a_handcart_is_for_anyone"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _well(w: World):
	for s in w.structures:
		if s.type == "well":
			return s
	return null


func _beside(w: World, s) -> Vector2i:
	for off in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, 1)]:
		var p: Vector2i = Vector2i(s.pos[0], s.pos[1]) + off
		if w.map.walkable(p) and w.structure_at(p) == null:
			return p
	return Vector2i(-1, -1)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func new_buildings_need_their_plan() -> String:
	var w := _world()
	var pc := w.pc_entity()
	if not Plans.needs_plan(defs, "stone_house") or not Plans.needs_plan(defs, "well") or Plans.needs_plan(defs, "hut"):
		return "the stone house and the well have plans; the hut never did"
	pc.skills["construction"] = 20.0
	var spot := w.map.spawn + Vector2i(6, 6)
	var err := Commands.apply(w, defs, {"type": "place_plan", "structure": "well", "x": spot.x, "y": spot.y})
	if not err.contains("Learn its plan"):
		return "without the plan, no well: '%s'" % err
	Plans.learn(w, defs, pc, "well", "test")
	pc.skills["construction"] = 2.0
	err = Commands.apply(w, defs, {"type": "place_plan", "structure": "well", "x": spot.x, "y": spot.y})
	if not err.contains("construction"):
		return "knowing it but unskilled, still no well: '%s'" % err
	pc.skills["construction"] = 8.0
	for r in 12:
		var p := w.map.spawn + Vector2i(4 + r, 7)
		if Commands.apply(w, defs, {"type": "place_plan", "structure": "well", "x": p.x, "y": p.y}) == "":
			return ""
	return "knowing the plan, at the level, a well can be planned"


func orrin_teaches_a_plan() -> String:
	var w := _world(11)
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	if not Plans.knows(orrin, "stone_house") or not Plans.knows(orrin, "well"):
		return "Orrin knows the map's plans: %s" % [Plans.known(orrin)]
	if Plans.knows(pc, "well"):
		return "the player starts without them"
	if Plans.teachable(orrin, pc) != ["armoury", "forge", "quarry", "smelter", "stone_house", "training_yard", "well"]:   # 0.46: and the forge (a learned plan now); 0.52: the training yard; 0.54: the quarry works; 0.58: the armoury; 1.2: the smelter
		return "what he could teach: %s" % [Plans.teachable(orrin, pc)]
	var learned := false
	for i in 20:
		if Plans.lesson_tick(w, defs, orrin, pc, "well", 0.5):
			learned = true
			break
	if not learned or not Plans.knows(pc, "well"):
		return "four hours of lessons teach the well"
	var ev = w.events.filter(func(e): return e.kind == "learned_recipe")
	if ev.is_empty() or String(ev[-1].data.how) != "taught" or ev[-1].who != [pc.id, orrin.id]:
		return "the lesson is recorded: %s" % [ev]
	return ""


func study_a_standing_well() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var well = _well(w)
	if well == null:
		return "Brackenford has a well"
	pc.pos = _beside(w, well)
	pc.action = null
	pc.skills["construction"] = 3.0
	var need := int(defs.get_def("structures", "well").build.study_level)   # (0.54.2: 22, was 8)
	if not Plans.study_refusal(w, defs, pc, well).contains("construction %d" % need):
		return "studying wants construction %d: '%s'" % [need, Plans.study_refusal(w, defs, pc, well)]
	pc.skills["construction"] = float(need) + 1.0
	if Commands.apply(w, defs, {"type": "study", "structure": int(well.id)}) != "":
		return "beside it, at the level, a study starts: %s" % Plans.study_refusal(w, defs, pc, well)
	if pc.action == null or pc.action.type != "study":
		return "a study is an action"
	Sim.run(w, defs, 2 * Clock.HOUR)
	if Plans.knows(pc, "well"):
		return "three hours, not two"
	Sim.run(w, defs, 90 * 60)
	if not Plans.knows(pc, "well") or pc.action != null:
		return "after three hours the plan is known and the study done: %s %s" % [Plans.known(pc), pc.action]
	if float(pc.skills.construction) <= float(need) + 1.0:
		return "studying counts as practice"
	return _problems(w)


func read_a_written_plan() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Inventory.add(pc.inventory, "written_plan_stone_house", 1)
	w.ledger_change("written_plan_stone_house", 1)
	if Plans.readable(w, defs, pc) != ["written_plan_stone_house"]:
		return "a carried written plan can be read: %s" % [Plans.readable(w, defs, pc)]
	if Commands.apply(w, defs, {"type": "read", "item": "written_plan_stone_house"}) != "":
		return "reading works"
	if not Plans.knows(pc, "stone_house") or Inventory.count(pc.inventory, "written_plan_stone_house") != 0:
		return "read, the plan is known and the writing used up (1.2)"
	if not Plans.readable(w, defs, pc).is_empty():
		return "nothing more to read in it"
	return _problems(w)


func a_ruin_can_hold_a_plan() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var item := Plans.find(w, defs, pc)
	if item != "written_plan" or Inventory.count(pc.inventory, item) != 1 or not (Plans.found_key.begins_with("structure:") or Plans.found_key.begins_with("process:")):   # 0.68: a plan in ink, of a building (0.99, ruin_recipes: or a craft recipe)
		return "a find gives a written plan: %s %s" % [item, Plans.found_key]
	var weights := 0.0
	for f in defs.get_def("structures", "ruin").finds:
		if String(f.what) == "plan":
			weights += float(f.weight)
	if weights <= 0.0:
		return "ruins list plans among their finds"
	return _problems(w)


func a_well_is_water_at_home() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var well = _well(w)
	pc.pos = _beside(w, well)
	pc.inventory = pc.inventory.filter(func(st): return float(defs.get_def("items", st.item).get("properties", {}).get("hydration", 0.0)) <= 0.0)
	pc.needs["water"] = 40.0
	if Commands.apply(w, defs, {"type": "satisfy", "need": "water"}) != "" or float(pc.needs.water) < 99.0:
		return "beside a well, a drink: water %s" % pc.needs.water
	if Work.check(w, defs, pc, "draw_water_well").why != "":
		return "and water can be drawn there: %s" % Work.check(w, defs, pc, "draw_water_well").why
	return ""


func an_old_world_gains_plans_skills_and_the_well_once() -> String:
	var w := _world()
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	d.structures = d.structures.filter(func(s): return String(s.type) != "well")
	for e in d.entities if d.entities is Array else d.entities.values():
		if String(e.get("name", "")) == "Orrin":
			e.ai.erase("plans")
			e.skills.erase("smithing")
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(d, "", true, true)), defs).world
	var orrin = _who(again, "Orrin")
	if not Plans.knows(orrin, "well") or float(orrin.skills.get("smithing", 0.0)) != 4.0:
		return "an older world's Orrin knows the plans and his smithing on load: %s %s" % [Plans.known(orrin), orrin.skills]
	if _well(again) == null:
		return "Brackenford gains its well"
	var twice = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(again, defs, "t"), "", true, true)), defs).world
	return "" if twice.structures.filter(func(s): return s.type == "well").size() == 1 else "and only one"


func plans_are_saved() -> String:
	var w := _world()
	var pc := w.pc_entity()
	Plans.learn(w, defs, pc, "stone_house", "test")
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world
	return "" if Plans.knows(again.pc_entity(), "stone_house") else "known plans survive a save"


func skills_go_to_100_with_less_each_level() -> String:
	if int(defs.config.skills.max_level) != 100:
		return "the top is 100"
	for lv in [0.0, 5.0, 20.0]:
		if absf(Work.effective_level(defs, lv) - lv) > 1e-9:
			return "up to 20 a level is itself"
	var e30 := Work.effective_level(defs, 30.0)
	var e100 := Work.effective_level(defs, 100.0)
	if not (e30 > 20.0 and e30 < 30.0 and e100 > e30 and e100 < 35.0):
		return "past 20 each level counts for less: 30 -> %.2f, 100 -> %.2f" % [e30, e100]
	if absf(Work.level_for_effective(defs, e30) - 30.0) > 1e-6:
		return "the inverse finds the level again"
	if Work.level_for_effective(defs, 40.0) != INF:
		return "no level is worth 40"
	return ""


## 0.35 (playtest: "stone picked clean should be difficult terrain, not impossible").
func quarried_rock_is_rubble() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var rock := Vector2i(-1, -1)
	var stand := Vector2i(-1, -1)
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := w.map.spawn + Vector2i(dx, dy)
				if rock.x < 0 and w.map.in_bounds(p) and w.map.terrain_at(p) == "rock":
					for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						if w.map.walkable(p + off) and w.structure_at(p + off) == null:
							rock = p
							stand = p + off
							break
	if rock.x < 0:
		return "a rock near the homestead"
	pc.pos = stand
	Work._complete(w, defs, pc, "quarry_stone", rock)
	if w.map.terrain_at(rock) != "rubble" or not w.map.walkable(rock) or w.map.move_cost(rock) < 2.5:
		return "a quarried rock is slow rubble: %s walkable %s" % [w.map.terrain_at(rock), w.map.walkable(rock)]
	var Pathing = load("res://sim/systems/pathing.gd")
	if Pathing.find(w.map, stand, rock).is_empty():
		return "and a route can cross it"
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world
	if again.map.terrain_at(rock) != "rubble":
		return "it stays rubble after a load"
	var fresh := _world()
	if fresh.map.terrain_at(rock) != "rock" or not Pathing.find(fresh.map, stand, rock).is_empty():
		return "another world's rock is untouched, its routes too"
	# 0.55 (playtest: "I'm currently quarrying stone that looks like rubble"): rubble isn't quarried
	# as rock; its stone is picked over, half a quarry's yield.
	w.depleted.clear()
	pc.pos = rock
	for off in Work.AROUND:
		if off != Vector2i.ZERO and w.map.in_bounds(rock + off) and w.map.has_tag(rock + off, "rock"):
			w.map.set_terrain(rock + off, "grass")   # (only the rubble about them, for this)
	if Work.check(w, defs, pc, "quarry_stone").why == "":
		return "rubble shouldn't be quarried as rock"
	if Work.check(w, defs, pc, "pick_rubble").why != "":
		return "stone can be picked from the rubble: %s" % Work.check(w, defs, pc, "pick_rubble").why
	var q := 0
	var r := 0
	for o in defs.get_def("processes", "quarry_stone").outputs:
		q += int(o.qty)
	for o in defs.get_def("processes", "pick_rubble").outputs:
		r += int(o.qty)
	if r * 2 != q:
		return "rubble gives half a quarry's stone: %d against %d" % [r, q]
	return _problems(w)


## 0.35 (playtest: "there shouldn't be anything that exists in the game that NPCs have or can do
## that PCs can't"): a trader's extra carrying is the handcart in their kit; anyone can make one.
func a_handcart_is_for_anyone() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var base := Inventory.carry_limit(defs, pc)
	pc.ai["recipes"] = ["make_handcart"]   # 0.68: known (systems/knowledge.gd): the skill is what this asks
	pc.skills["crafting"] = 3.0
	for it in [["poles", 10], ["hide", 2], ["iron", 1]]:
		Inventory.add(pc.inventory, it[0], it[1])
		w.ledger_change(it[0], it[1])
	if not Work.check(w, defs, pc, "make_handcart").why.contains("crafting 8"):
		return "making a handcart wants crafting 8: %s" % Work.check(w, defs, pc, "make_handcart").why
	pc.skills["crafting"] = 8.0
	if Work.check(w, defs, pc, "make_handcart").why != "":
		return "at crafting 8, with the makings, a handcart can be made: %s" % Work.check(w, defs, pc, "make_handcart").why
	Work._complete(w, defs, pc, "make_handcart", null)
	if Inventory.count(pc.inventory, "handcart") != 1:
		return "the handcart is made"
	if absf(Inventory.carry_limit(defs, pc) - base * 4.0) > 1e-6:
		return "with it, four times the carrying: %s vs %s" % [Inventory.carry_limit(defs, pc), base]
	var Far = load("res://sim/systems/far.gd")
	var kit: Array = defs.config.far.trader.kit
	if not kit.any(func(s): return String(s.item) == "handcart"):
		return "a trader's road kit has a handcart"
	return _problems(w)


## 0.54.2 (playtest: "I went to the fallen watchtower ruin but didn't find the plans... is there a
## way to get it now?"): every plan-gated building can be had without luck: someone of the map
## teaches it, or a far trader sells it written (the ruins that hold a plan can also be worked
## out at construction 50: a_ruin_can_be_worked_out_by_a_master).
func every_plan_has_a_sure_source() -> String:
	var written := {}
	for id in defs.ids("items"):
		var t := String(defs.get_def("items", id).get("teaches_plan", ""))
		if t != "":
			written[t] = id
	var far_txt := JSON.stringify(defs.config.get("far", {}))
	var w := _world()
	var taught := {}
	for e in w.living_people():
		for p in e.ai.get("plans", []):
			taught[String(p)] = true
	var missing := []
	for id in defs.ids("structures"):
		if not Plans.needs_plan(defs, id):
			continue
		var sold: bool = written.has(id) and far_txt.contains('"%s"' % String(written[id]))
		# (1.3, warehouse_upgrade: the warehouse's plan is the traders' own, taught to a traders'
		# village's best builder once a world by Mercantile.populate; this world has no traders'
		# village, and check_mercantile130 proves the teaching)
		var traders_own: bool = id == Mercantile.WAREHOUSE
		if not sold and not taught.has(id) and not traders_own:
			missing.append(id)
	return "" if missing.is_empty() else "plans only to be found by luck: %s" % [missing]


func a_ruin_can_be_worked_out_by_a_master() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var site = null
	for st in w.structures:
		if String(st.type) == "fallen_watchtower":
			site = st
	if site == null:
		return "no fallen watchtower on the map"
	if not "watchtower" in Plans.site_plans(defs, "fallen_watchtower"):
		return "the fallen watchtower should hold the watchtower's plan"
	# beside it
	var spot := Vector2i(int(site.pos[0]), int(site.pos[1]) + int(defs.get_def("structures", "fallen_watchtower").footprint[1]))
	pc.pos = spot
	if not Plans.study_options_beside(w, defs, pc).any(func(o): return String(o[1]) == "watchtower"):
		return "beside the ruin, working out the watchtower is offered: %s" % [Plans.study_options_beside(w, defs, pc).map(func(o): return o[1])]
	pc.skills["construction"] = 30.0
	var why := Plans.study_refusal(w, defs, pc, site, "watchtower")
	if not why.contains("50"):
		return "at construction 30 it wants 50: '%s'" % why
	if Commands.apply(w, defs, {"type": "study", "structure": int(site.id), "plan": "watchtower"}) == "":
		return "the command should refuse below 50"
	pc.skills["construction"] = 50.0
	var err := Commands.apply(w, defs, {"type": "study", "structure": int(site.id), "plan": "watchtower"})
	if err != "":
		return "at 50 the study begins: " + err
	for i in 8:
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		Sim.run(w, defs, Clock.HOUR)
	if not Plans.knows(pc, "watchtower"):
		return "after the hours the watchtower's plan is known (action %s)" % [pc.action]
	if Plans.study_refusal(w, defs, pc, site, "granary").find("no telling") < 0:
		return "a plan the ruin doesn't hold can't be worked out from it"
	return ""
