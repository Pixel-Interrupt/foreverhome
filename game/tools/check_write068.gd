extends SceneTree
## 0.68: calligraphy, hemp, paper and ink, written plans and the plan trade (CLAUDE.md "0.68
## Calligraphy and the plan trade"; systems/calligraphy.gd, systems/hemp.gd). Hemp sown, grown,
## cut, retted in water, beaten and formed into paper; ink from berries; rope two ways; a plan
## written (and spoiled at a low hand, the paper and ink gone); read and used up; plans of
## different things kept apart, traded and saved; villagers retting, making paper and writing in
## every tier; households reading what they hold; traders carrying a plan from where it was
## written to where someone learns from it; older worlds' writings made plans; the ledger and the
## invariants through all of it.
## tests/test_write068.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_write068.gd -- [--playtest /abs/world17.json] [--only name]

const Knowledge := preload("res://sim/systems/knowledge.gd")
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Far := preload("res://sim/systems/far.gd")
const Cal := preload("res://sim/systems/calligraphy.gd")
const Hemp := preload("res://sim/systems/hemp.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-30T00:00:00Z"
const BRIDGE := "structure:stone_bridge"

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["the_data", "the_chance_curve_and_worths", "hemp_is_sown_grown_and_cut", "hemp_rets_in_water_and_rots_if_left",
			"retted_hemp_to_pulp_to_paper", "ink_from_berries_and_rope_two_ways", "a_plan_is_written", "a_low_hand_spoils_plans",
			"a_plan_is_read_and_used_up", "plans_of_different_things_stay_apart", "plans_trade_with_the_player",
			"a_villager_writes_in_the_bubble", "the_hourly_tier_and_the_day_step_write", "hours_add_up_to_a_plan", "villagers_ret_hemp_and_make_paper",
			"a_household_reads_what_it_holds", "a_trader_carries_a_plan_to_where_it_is_learned", "scribes_come_once",
			"old_writings_become_plans", "a_ruin_turns_up_a_plan_in_ink", "the_playtest_world"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers -----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	return w


func _to_day(w: World, day: int, hour := 10) -> void:
	var yd := Clock.year_days(defs.config.calendar)
	var target: int = (Clock.day(w.time) / yd) * yd + day
	if target * Clock.DAY + hour * Clock.HOUR < w.time:
		target += yd
	w.time = target * Clock.DAY + hour * Clock.HOUR


func _season_day(season: String) -> int:
	return int(defs.config.calendar.seasons.find(season)) * int(defs.config.calendar.season_days)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, e, item: String, n: int, plan := "") -> void:
	Inventory.add(e.inventory, item, n, 0.0, 0, Inventory.NO_EN, plan)
	w.ledger_change(item, n)


func _stock(w: World, s, item: String, n: int, plan := "") -> void:
	Inventory.add(s.storage, item, n, 0.0, 0, Inventory.NO_EN, plan)
	w.ledger_change(item, n)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _work(w: World, e, pid: String) -> String:
	var c: Dictionary = Work.check(w, defs, e, pid)
	if c.why != "":
		return c.why
	Work._complete(w, defs, e, pid, c.source)
	return ""


## A walkable bank beside open water (nothing standing on either), nearest `from`.
func _bank(w: World, from: Vector2i) -> Vector2i:
	for r in range(1, 80):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if w.map.in_bounds(p) and w.map.walkable(p) and not w.map.has_tag(p, "water") and w.structure_at(p) == null and Hemp.water_beside(w, defs, p).x >= 0:
					return p
	return Vector2i(-1, -1)


## Who a key is known by, through the game's own answer.
func _knows(w: World, e, key: String) -> bool:
	return Cal.knows(w, defs, e, key)


## Teaches `e` the stone bridge (by the plans' own learning: a building plan).
func _teach_bridge(w: World, e) -> void:
	Cal.learn(w, defs, e, BRIDGE, "taught")


## Someone of a map place who doesn't know the stone bridge (not the player).
func _not_knowing(w: World, place: String, key := BRIDGE):
	for o in Priorities.members(w, place):
		if o.id != w.pc and not _knows(w, o, key) and not o.ai.has("trader"):
			return o
	return null


# --- scenarios ----------------------------------------------------------------------------------

func the_data() -> String:
	for kind_id in [["skills", "calligraphy"], ["crops", "hemp"], ["structures", "hemp_soak"], ["items", "written_plan"], ["items", "paper"], ["items", "ink"],
			["items", "paper_frame"], ["items", "hemp_seed"], ["items", "hemp_stalks"], ["items", "retted_hemp"], ["items", "hemp_pulp"], ["items", "hemp_fibre"], ["items", "rope"],
			["processes", "sow_hemp"], ["processes", "beat_hemp"], ["processes", "form_paper"], ["processes", "make_ink"], ["processes", "make_paper_frame"],
			["processes", "break_hemp"], ["processes", "twist_hemp_rope"], ["processes", "twist_reed_rope"]]:
		if not defs.has(kind_id[0], kind_id[1]):
			return "missing %s %s" % kind_id
	if defs.get_def("processes", "sow_hemp").requires.season != ["spring"]:
		return "hemp is sown in spring only"
	if int(defs.get_def("crops", "hemp").get("max_fields", 0)) != 1:
		return "hemp is kept to a field"
	if Cal.learnable(defs).is_empty() or not BRIDGE in Cal.learnable(defs):
		return "the stone bridge has to be learned: %s" % [Cal.learnable(defs)]
	if Commands.loose_kind(defs) != "pile":
		return "dropping still makes a pile, not a soak: %s" % Commands.loose_kind(defs)
	if Cal.label(defs, BRIDGE) != "Plan: stone bridge":
		return "the label: %s" % Cal.label(defs, BRIDGE)
	return ""


func the_chance_curve_and_worths() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var rows := []
	var last := -1.0
	for lv in [0.0, 5.0, 10.0, 20.0, 40.0, 100.0]:
		pc.skills["calligraphy"] = lv
		var p := Cal.chance(defs, pc, BRIDGE)
		rows.append("%d:%d%%" % [int(lv), roundi(p * 100.0)])
		if p < last - 1e-9 or p < Cal.LEAST - 1e-9 or p > Cal.MOST + 1e-9:
			return "the chance rises with the hand and stays within its bounds: %s" % [rows]
		last = p
	pc.skills["calligraphy"] = 0.0
	if Cal.chance(defs, pc, BRIDGE) > 0.5:
		return "a beginner spoils as many as they write: %s" % [rows]
	pc.skills["calligraphy"] = 40.0
	if Cal.chance(defs, pc, BRIDGE) < 0.8:
		return "a practised hand rarely does: %s" % [rows]
	if Cal.chance(defs, pc, "structure:stone_granary") >= Cal.chance(defs, pc, "structure:forge"):
		return "a harder thing is harder to write"
	print("  chance (stone bridge, by calligraphy): %s" % [rows])
	if Cal.worth(defs, "structure:stone_granary") <= Cal.worth(defs, "structure:forge"):
		return "a stone granary's plan is worth more than a forge's"
	var known = _who(w, "Orrin")
	var unknown = _not_knowing(w, "eastmere", "structure:stone_house")
	if unknown == null or not _knows(w, known, "structure:stone_house"):
		return "the map's people for the worth test"
	if Cal.value_to(w, defs, unknown, "structure:stone_house") <= Cal.value_to(w, defs, known, "structure:stone_house"):
		return "a plan is worth more to someone who doesn't know the thing"
	var key := Inventory.key("written_plan", 0, Inventory.NO_EN, "structure:stone_house")
	if absf(Trade.value(w, defs, unknown, key) - Cal.value_to(w, defs, unknown, "structure:stone_house")) > 1e-6:
		return "Trade values a plan by what it teaches"
	return ""


func hemp_is_sown_grown_and_cut() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_to_day(w, 2)
	var field = w.add_structure(defs, "field", Places.free_beside(w, Rect2i(pc.pos, Vector2i.ONE), pc.pos) + Vector2i(1, 0))
	pc.pos = Places.beside(w, defs, field, pc.pos)
	_give(w, pc, "hemp_seed", 4)
	var why := _work(w, pc, "sow_hemp")
	if why != "" or String(Farming.crop_of(field).get("id", "")) != "hemp":
		return "hemp is sown in spring: %s" % why
	pc.skills["farming"] = 4.0
	var day_ripe := -1
	for d in int(defs.get_def("crops", "hemp").grow_days) + 3:
		w.time += Clock.DAY
		Farming.day(w, defs)
		if Farming.tending_due(w, defs, Farming.crop_of(field)):
			_work(w, pc, "tend_field")
		if String(Farming.crop_of(field).get("failed", "")) != "":
			return "the hemp failed: %s" % Farming.crop_of(field).failed
		if Farming.is_ripe(defs, Farming.crop_of(field)):
			day_ripe = Clock.day(w.time) % Clock.year_days(defs.config.calendar)
			break
	if day_ripe < 0:
		return "the hemp should be ripe"
	if day_ripe < _season_day("summer") + 8:
		return "a spring sowing is cut at summer's end (ripe on day %d of the year)" % day_ripe
	why = _work(w, pc, "harvest")
	if why != "" or Inventory.count(pc.inventory, "hemp_stalks") < 14 or Inventory.count(pc.inventory, "hemp_seed") < 4:
		return "a harvest gives stalks and seed: %d stalks, %d seed (%s)" % [Inventory.count(pc.inventory, "hemp_stalks"), Inventory.count(pc.inventory, "hemp_seed"), why]
	# not in summer
	_to_day(w, _season_day("summer") + 2)
	_give(w, pc, "hemp_seed", 4)
	if _work(w, pc, "sow_hemp") == "":
		return "hemp isn't sown in summer"
	return _problems(w)


func hemp_rets_in_water_and_rots_if_left() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_to_day(w, _season_day("summer") + 3)
	if Commands.apply(w, defs, {"type": "ret", "qty": 6}) == "":
		return "no stalks, nothing to lay"
	var home_pos: Vector2i = pc.pos
	pc.pos = _bank(w, pc.pos)
	if pc.pos.x < 0:
		return "no water near the homestead"
	_give(w, pc, "hemp_stalks", 12)
	var why := Commands.apply(w, defs, {"type": "ret", "qty": 12})
	if why != "":
		return "laying hemp in the water: %s" % why
	var soaks := Hemp.soaks(w, defs)
	if soaks.size() != 1 or Inventory.count(pc.inventory, "hemp_stalks") != 0 or not w.map.has_tag(Vector2i(soaks[0].pos[0], soaks[0].pos[1]), "water"):
		return "the stalks lie in a soak on the water: %s" % [soaks]
	var s = soaks[0]
	if Commands.store_near(w, defs, pc.pos) == s:
		return "a soak is never the store you mean"
	var days: int = Hemp.RET_DAYS["summer"]
	for d in days - 1:
		w.time += Clock.DAY
		Hemp.day(w, defs)
	if Inventory.count(s.storage, "retted_hemp") > 0:
		return "retting takes %d days in summer" % days
	w.time += Clock.DAY
	Hemp.day(w, defs)
	if Inventory.count(s.storage, "retted_hemp") != 12:
		return "after %d days it is retted: %s" % [days, s.storage]
	if _problems(w) != "":
		return _problems(w)
	why = Commands.apply(w, defs, {"type": "lift_hemp", "structure": int(s.id)})
	if why != "" or Inventory.count(pc.inventory, "retted_hemp") != 12 or not Hemp.soaks(w, defs).is_empty():
		return "lifted: %s, %d in the pack" % [why, Inventory.count(pc.inventory, "retted_hemp")]
	# winter is slower; left long past it, it rots
	_to_day(w, _season_day("winter") + 1)
	_give(w, pc, "hemp_stalks", 5)
	Commands.apply(w, defs, {"type": "ret", "qty": 5})
	var s2 = Hemp.soaks(w, defs)[0]
	if Hemp.ready_at(w, defs, s2) - w.time != int(Hemp.RET_DAYS["winter"]) * Clock.DAY:
		return "cold water rets slower"
	for d in Hemp.RET_DAYS["winter"] + Hemp.ROT_DAYS + 1:
		w.time += Clock.DAY
		Hemp.day(w, defs)
	if not Hemp.soaks(w, defs).is_empty() or _events(w, "hemp_rotted").is_empty():
		return "hemp left too long rots away"
	pc.pos = home_pos
	_give(w, pc, "hemp_stalks", 3)
	if Hemp.water_beside(w, defs, pc.pos).x < 0 and Commands.apply(w, defs, {"type": "ret", "qty": 3}) == "":
		return "no laying away from water"
	return _problems(w)


func retted_hemp_to_pulp_to_paper() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "retted_hemp", 4)
	_give(w, pc, "poles", 1)
	_give(w, pc, "thatch", 1)
	pc.skills["crafting"] = 2.0
	Knowledge.learn(w, defs, pc, "process:make_paper_frame", "taught")   # 0.68: paper is a learned craft (knowledge.gd)
	Knowledge.learn(w, defs, pc, "process:form_paper", "taught")
	if _work(w, pc, "form_paper") == "":
		return "no paper without pulp and a frame"
	for pid in ["beat_hemp", "beat_hemp", "make_paper_frame"]:
		var why := _work(w, pc, pid)
		if why != "":
			return "%s: %s" % [pid, why]
	if Inventory.count(pc.inventory, "hemp_pulp") < 2 or Inventory.count(pc.inventory, "paper_frame") != 1:
		return "pulp and a frame: %s" % [pc.inventory]
	var before := Inventory.count(pc.inventory, "paper")
	var why2 := _work(w, pc, "form_paper")
	if why2 != "" or Inventory.count(pc.inventory, "paper") - before < 2:
		return "paper formed on the frame: %s (%d)" % [why2, Inventory.count(pc.inventory, "paper")]
	if Inventory.count(pc.inventory, "paper_frame") != 1:
		return "the frame is a tool: kept"
	return _problems(w)


func ink_from_berries_and_rope_two_ways() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "berries", 4)
	Knowledge.learn(w, defs, pc, "process:make_ink", "taught")   # 0.68: ink is a learned craft (knowledge.gd)
	var fire = null
	for s in w.structures:
		if "fire" in defs.get_def("structures", s.type).get("station_tags", []):
			fire = s
			break
	if fire == null:
		return "a fire at home"
	fire["fuel"] = 10.0
	pc.pos = Places.beside(w, defs, fire, pc.pos)
	var why := _work(w, pc, "make_ink")
	if why != "" or Inventory.count(pc.inventory, "ink") < 1:
		return "ink at a fire: %s" % why
	_give(w, pc, "thatch", 3)
	_give(w, pc, "hemp_fibre", 2)
	if _work(w, pc, "twist_reed_rope") != "" or _work(w, pc, "twist_hemp_rope") != "" or Inventory.count(pc.inventory, "rope") < 2:
		return "rope from reeds and from hemp: %d" % Inventory.count(pc.inventory, "rope")
	_give(w, pc, "retted_hemp", 1)
	if _work(w, pc, "break_hemp") != "" or Inventory.count(pc.inventory, "hemp_fibre") < 1:
		return "fibre from retted hemp"
	return _problems(w)


func a_plan_is_written() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills["calligraphy"] = 100.0
	if Commands.apply(w, defs, {"type": "write_plan", "plan": BRIDGE}).find("know") < 0:
		return "only what you know: %s" % Commands.apply(w, defs, {"type": "write_plan", "plan": BRIDGE})
	_teach_bridge(w, pc)
	if not BRIDGE in Cal.writable(w, defs, pc):
		return "the bridge is writable once known"
	var why := Commands.apply(w, defs, {"type": "write_plan", "plan": BRIDGE})
	if why.find("paper") < 0:
		return "paper and ink are wanted: %s" % why
	_give(w, pc, "paper", 2)
	_give(w, pc, "ink", 1)
	if Commands.apply(w, defs, {"type": "write_plan", "plan": "structure:hut"}) == "":
		return "a hut is known to everyone: nothing to write"
	why = Commands.apply(w, defs, {"type": "write_plan", "plan": BRIDGE})
	if why != "" or pc.action == null or pc.action.type != "write":
		return "the writing begins: %s" % why
	Sim.run(w, defs, int(Cal.WRITE_HOURS * Clock.HOUR) - Clock.HOUR)
	if Inventory.count(pc.inventory, "paper") != 2:
		return "nothing is used until the end"
	Sim.run(w, defs, Clock.HOUR + 120)
	if pc.action != null and pc.action.type == "write":
		return "the writing ends at its hours"
	var wrote := _events(w, "wrote_plan")
	if wrote.is_empty() or Inventory.count_plan(pc.inventory, "written_plan", BRIDGE) != 1:
		return "a plan of the stone bridge (%.0f%%): %s / %s" % [Cal.chance(defs, pc, BRIDGE) * 100.0, wrote, pc.inventory.filter(func(s): return s.item == "written_plan")]
	if Inventory.count(pc.inventory, "paper") != 1 or Inventory.count(pc.inventory, "ink") != 0:
		return "a sheet and a pot used"
	return _problems(w)


func a_low_hand_spoils_plans() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_teach_bridge(w, pc)
	var tries := 60
	var wrote := 0
	var spoiled := 0
	var expect := 0.0
	for i in tries:
		pc.skills["calligraphy"] = 0.0
		expect += Cal.chance(defs, pc, BRIDGE)
		_give(w, pc, "paper", 1)
		_give(w, pc, "ink", 1)
		var before := Inventory.count_plan(pc.inventory, "written_plan", BRIDGE)
		var r := Cal.finish(w, defs, pc, BRIDGE, [pc.inventory])
		if Inventory.count(pc.inventory, "paper") != 0 or Inventory.count(pc.inventory, "ink") != 0:
			return "the paper and ink go either way"
		if r == 1:
			wrote += 1
			if Inventory.count_plan(pc.inventory, "written_plan", BRIDGE) != before + 1:
				return "a written plan into the pack"
		elif r == 0:
			spoiled += 1
			if Inventory.count_plan(pc.inventory, "written_plan", BRIDGE) != before:
				return "a spoiled sheet is no plan: never a hidden flawed one"
	if spoiled == 0 or _events(w, "plan_ruined").size() != spoiled:
		return "a beginner spoils some, and knows each at once: %d spoiled, %d events" % [spoiled, _events(w, "plan_ruined").size()]
	if absf(float(wrote) - expect) > 4.0 * sqrt(expect * (1.0 - expect / tries)) + 1.0:
		return "written %d of %d, expected about %.0f" % [wrote, tries, expect]
	if float(pc.skills.get("calligraphy", 0.0)) <= 0.0:
		return "each writing is practice"
	print("  %d tries at calligraphy 0: %d written, %d spoiled (expected %.1f written)" % [tries, wrote, spoiled, expect])
	return _problems(w)


func a_plan_is_read_and_used_up() -> String:
	var w := _world()
	var pc = w.pc_entity()
	if _knows(w, pc, BRIDGE):
		return "the player shouldn't know the bridge yet"
	_give(w, pc, "written_plan", 2, BRIDGE)
	if Cal.readable(w, defs, pc) != [BRIDGE]:
		return "readable: %s" % [Cal.readable(w, defs, pc)]
	var why := Commands.apply(w, defs, {"type": "read", "item": "written_plan", "plan": BRIDGE})
	if why != "" or not _knows(w, pc, BRIDGE) or Inventory.count_plan(pc.inventory, "written_plan", BRIDGE) != 1:
		return "read, learned and one used up: %s, knows %s, %d left" % [why, _knows(w, pc, BRIDGE), Inventory.count_plan(pc.inventory, "written_plan", BRIDGE)]
	if Commands.apply(w, defs, {"type": "read", "item": "written_plan", "plan": BRIDGE}) == "":
		return "no reading what you know"
	if not Plans.place_refusal(defs, pc, "stone_bridge").find("don't know") < 0:
		return "the building is the player's to place now: %s" % Plans.place_refusal(defs, pc, "stone_bridge")
	# a villager reads it from a store they may use, and it is used up there
	var hale = _who(w, "Hale")
	if hale == null:
		return "Hale at home"
	var store = Places.store(w, defs, hale, Places.home_area(w, hale))
	Inventory.move(pc.inventory, store.storage, "written_plan", 1, Inventory.LOWEST, null, BRIDGE)
	hale.pos = Places.beside(w, defs, store, hale.pos)
	if Commands.apply(w, defs, {"type": "read", "item": "written_plan", "plan": BRIDGE, "who": hale.id, "ai": true}) != "" or not _knows(w, hale, BRIDGE) or Inventory.count_plan(store.storage, "written_plan", BRIDGE) != 0:
		return "a villager reads by the same rule, and uses it up"
	if Inventory.count(pc.inventory, "written_plan") + Inventory.count(store.storage, "written_plan") != 0 or int(w.ledger.get("written_plan", 0)) != 0:
		return "the ledger: %s" % w.ledger.get("written_plan")
	return _problems(w)


func plans_of_different_things_stay_apart() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "written_plan", 2, BRIDGE)
	_give(w, pc, "written_plan", 1, "structure:forge")
	_give(w, pc, "written_plan", 1, BRIDGE)
	var stacks: Array = pc.inventory.filter(func(s): return s.item == "written_plan")
	if stacks.size() != 2 or Inventory.count_plan(pc.inventory, "written_plan", BRIDGE) != 3:
		return "one stack a kind: %s" % [stacks]
	var store = Places.store(w, defs, pc, Places.home_area(w, pc))
	pc.pos = Places.beside(w, defs, store, pc.pos)
	var why := Commands.apply(w, defs, {"type": "store", "item": "written_plan", "qty": 1, "plan": "structure:forge"})
	if why != "" or Inventory.count_plan(store.storage, "written_plan", "structure:forge") != 1 or Inventory.count_plan(pc.inventory, "written_plan", BRIDGE) != 3:
		return "storing one kind: %s" % why
	var k := Inventory.key("written_plan", 0, Inventory.NO_EN, BRIDGE)
	if Inventory.key_item(k) != "written_plan" or Inventory.key_plan(k) != BRIDGE or Inventory.key_grade(k) != 0 or not Inventory.key_en(k).is_empty():
		return "the trade key round-trips: %s" % k
	# saved and loaded, plans keep what they teach (pack and store)
	var d1 := Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(d1, defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	var pc2 = w2.pc_entity()
	if Inventory.count_plan(pc2.inventory, "written_plan", BRIDGE) != 3:
		return "the pack's plans saved: %s" % [pc2.inventory]
	var st2 = null
	for s in w2.structures:
		if int(s.id) == int(store.id):
			st2 = s
	if Inventory.count_plan(st2.storage, "written_plan", "structure:forge") != 1:
		return "the store's plan saved"
	var d2 := Codec.to_dict(w2, defs, "t")
	d1.erase("saved_at_utc")
	d2.erase("saved_at_utc")
	if Codec.to_json(d1) != Codec.to_json(d2):
		return "a world with plans saves and loads the same"
	return _problems(w2)


func plans_trade_with_the_player() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var orrin = _who(w, "Orrin")
	orrin.skills["calligraphy"] = 20.0
	_give(w, orrin, "written_plan", 1, "structure:stone_house")
	_give(w, pc, "coin", 40)
	pc.pos = orrin.pos + Vector2i(1, 0)
	if not w.map.walkable(pc.pos):
		pc.pos = Places.free_beside(w, Rect2i(orrin.pos, Vector2i.ONE), orrin.pos)
	Tiers.update(w, defs)
	var k := Inventory.key("written_plan", 0, Inventory.NO_EN, "structure:stone_house")
	var offered := Trade.on_offer(w, defs, orrin).filter(func(o): return String(o.item) == k)
	if offered.is_empty():
		return "the plan is on offer by what it teaches: %s" % [Trade.on_offer(w, defs, orrin)]
	if Trade.key_words(defs, k, 1) != "plan: stone house":
		return "its words: %s" % Trade.key_words(defs, k, 1)
	var price := int(ceil(float(Trade.appraise(w, defs, pc, orrin, {}, {k: 1}).need) / float(defs.config.trade.coin_value))) + 1   # (0.71: his worth of the copy he'd part with, systems/pricing.gd)
	var why := Commands.apply(w, defs, {"type": "trade", "of": orrin.id, "give": {"coin": price}, "take": {k: 1}})
	if why != "" or Inventory.count_plan(pc.inventory, "written_plan", "structure:stone_house") != 1:
		return "bought for %d coin: %s / %s" % [price, why, _events(w, "reply").back()]
	if Commands.apply(w, defs, {"type": "trade", "of": orrin.id, "give": {"written_plan#structure:nothing_at_all": 1}, "take": {}}).find("trade:") < 0:
		return "a plan key of nothing is refused"
	return _problems(w)


## Orrin is Brackenford's scribe (the map's smith, knows the stone house and the well).
func _scribe_ready(w: World):
	var orrin = _who(w, "Orrin")
	var home: Rect2i = Places.home_area(w, orrin)
	var store = Places.store(w, defs, orrin, home)
	for s in Places.stores(w, defs, home):
		for it in ["written_plan"]:
			var n := Inventory.count(s.storage, it)
			if n > 0:
				Inventory.take(s.storage, it, n)
				w.ledger_change(it, -n)
	_stock(w, store, "paper", 3)
	_stock(w, store, "ink", 2)
	_stock(w, store, "dried_berries", 200)
	_stock(w, store, "firewood", 60)
	_stock(w, store, "water", 20)
	return orrin


## 1.6.2: in two worlds of up to three. Which of a day's chores comes first decides whether three hours are left
## before dark, and a hunter who no longer stands by dead game changes the order: of ten worlds, one in three took
## longer than the week, before and after.
func a_villager_writes_in_the_bubble() -> String:
	var good := 0
	var said := ""
	# 1.7: two worlds of up to six, not of three. Late in 12 of 36 worlds in 1.6.2 and 10 of 36 in 1.7 (seeds 7-22
	# and 101-120, measured side by side): three worlds failed one time in four by the draw alone, six one in fifty.
	for p_seed in [7, 8, 9, 10, 11, 12]:
		var why := _writes_within_the_week(p_seed)
		if why != "" and not why.begins_with("LATE "):
			return why
		if why == "":
			good += 1
		else:
			said = why.trim_prefix("LATE ")
		if good >= 2:
			return ""
	return said


func _writes_within_the_week(p_seed: int) -> String:
	var w := _world(p_seed)
	_to_day(w, 3, 8)
	var orrin = _scribe_ready(w)
	if not Cal.is_scribe(defs, orrin):
		return "Orrin should be a scribe (calligraphy %.1f)" % float(orrin.skills.get("calligraphy", 0.0))
	var pc = w.pc_entity()
	pc.pos = orrin.pos + Vector2i(3, 3)
	Tiers.update(w, defs)
	if orrin.tier != 1:
		return "Orrin in the bubble"
	var pri: Dictionary = Priorities.of(w, defs, orrin)
	if not pri.has("write") or Cal.job(w, defs, orrin, pri).is_empty():
		return "Brackenford wants a plan written by Orrin: %s" % [pri.get("write")]
	# 0.70: five days, not three: Brackenford has more to do now (fields for the new crops' seed, a
	# couple's household), and a 3-hour writing put off by a more pressing want starts again (Orrin
	# wrote at hour 73 of the check's world). 0.87: seven: in 0.87's run of this world Orrin, one of
	# Brackenford's best fighters, stands two nights' watch (one in 0.86's) and sleeps the mornings
	# after, and the stone house wants supplying and building; he takes up his writing on the second
	# evening and nightfall calls him off an hour short (a writing put down is taken up where it was
	# left, 0.84: it is the finishing that waits). He finishes on the fifth day or later.
	for h in 168:
		Sim.run(w, defs, Clock.HOUR)
		for o in Priorities.members(w, "brackenford"):
			for nd in ["food", "water"]:
				o.needs[nd] = maxf(float(o.needs[nd]), 60.0)
		# 0.70: Orrin's own writing (with the couples and the new crops' fields, another village's
		# scribe may now write first)
		if (_events(w, "wrote_plan") + _events(w, "plan_ruined")).any(func(ev): return int(ev.who[0]) == orrin.id):
			break
	var by := (_events(w, "wrote_plan") + _events(w, "plan_ruined")).filter(func(ev): return int(ev.who[0]) == orrin.id)
	if by.is_empty():
		return "LATE Orrin should write within seven days (goals %s)" % orrin.ai.get("goal", "")
	Sim.run(w, defs, 3 * Clock.HOUR)
	return _problems(w)


func hours_add_up_to_a_plan() -> String:
	var w := _world()
	_to_day(w, 3, 8)
	var orrin = _scribe_ready(w)
	Tiers.update(w, defs)
	var home: Rect2i = Places.home_area(w, orrin)
	var j := Cal.job(w, defs, orrin, Priorities.of(w, defs, orrin))
	var n := func() -> int: return (_events(w, "wrote_plan") + _events(w, "plan_ruined")).size()
	# an hour left of each day: 1.6's scribe, called to the firewood every day, never wrote a word
	for d in int(Cal.WRITE_HOURS) - 1:
		Cal.member_day(w, defs, orrin, home, 1.0)
	if n.call() != 0 or not is_equal_approx(Cal.hours_done(orrin, String(j.plan)), Cal.WRITE_HOURS - 1.0):
		return "after two days of an hour: %d written, %.1f hours in" % [n.call(), Cal.hours_done(orrin, String(j.plan))]
	Cal.act_away(w, defs, orrin, j)   # (the last of them in the hourly tier)
	if n.call() != 1 or Cal.hours_done(orrin, String(j.plan)) > 0.0:
		return "the third hour should finish it: %d written" % n.call()
	return ""


func the_hourly_tier_and_the_day_step_write() -> String:
	var w := _world()
	_to_day(w, 3, 8)
	var orrin = _scribe_ready(w)
	Tiers.update(w, defs)
	if orrin.tier < 2:
		return "Orrin away from the player"
	var home: Rect2i = Places.home_area(w, orrin)
	var j := Cal.job(w, defs, orrin, Priorities.of(w, defs, orrin))
	if j.is_empty():
		return "a job away"
	var paper0 := Inventory.count(Places.stock(w, defs, home), "paper")
	for h in int(Cal.WRITE_HOURS):
		Cal.act_away(w, defs, orrin, j)
	if (_events(w, "wrote_plan") + _events(w, "plan_ruined")).size() != 1 or Inventory.count(Places.stock(w, defs, home), "paper") != paper0 - 1:
		return "three hours away write one plan from the stores (%d events, paper %d -> %d)" % [(_events(w, "wrote_plan") + _events(w, "plan_ruined")).size(), paper0, Inventory.count(Places.stock(w, defs, home), "paper")]
	if Inventory.count(orrin.inventory, "written_plan") > 0:
		return "a plan written goes into the store"
	var made := Inventory.count(Places.stock(w, defs, home), "written_plan")
	# the day step: one a day, from the same stores
	Cal.member_day(w, defs, orrin, home, 8.0)
	if (_events(w, "wrote_plan") + _events(w, "plan_ruined")).size() != 2:
		return "the day step writes one a day"
	# they keep a few, of different things
	var stock: Array = Places.stock(w, defs, home)
	var keys := {}
	for st in stock:
		if st.item == "written_plan":
			keys[Inventory.plan_of(st)] = true
	if Inventory.count(stock, "written_plan") > 0 and keys.size() != Inventory.count(stock, "written_plan"):
		return "a copy of each, not two of one: %s" % [keys]
	print("  away: %d then %d plans in Brackenford's stores (%s)" % [made, Inventory.count(stock, "written_plan"), keys.keys()])
	return _problems(w)


func villagers_ret_hemp_and_make_paper() -> String:
	var w := _world()
	_to_day(w, _season_day("summer") + 2, 8)
	var orrin = _scribe_ready(w)
	var home: Rect2i = Places.home_area(w, orrin)
	var store = Places.store(w, defs, orrin, home)
	if Hemp.water_for(w, defs, home).is_empty():
		return "water near Brackenford"
	_stock(w, store, "hemp_stalks", 12)
	Tiers.update(w, defs)
	w.time += Clock.HOUR
	var pri: Dictionary = Priorities.of(w, defs, orrin)
	if not pri.has("hemp") or not pri.hemp.has("lay"):
		return "a household with stalks wants them in the water: %s" % [pri.get("hemp")]
	var someone = null
	for o in Priorities.members(w, "brackenford"):
		if o.id != w.pc:
			someone = o
			break
	if Hemp.do_away(w, defs, someone, Hemp.job(w, defs, someone, pri)) <= 0.0 or Hemp.soaks(w, defs).size() != 1 or Inventory.count(Places.stock(w, defs, home), "hemp_stalks") != 0:
		return "laid at once away from the player"
	for d in Hemp.RET_DAYS["summer"]:
		w.time += Clock.DAY
		Hemp.day(w, defs)
	w.time += Clock.HOUR
	pri = Priorities.of(w, defs, someone)
	if not pri.has("hemp") or not pri.hemp.has("lift"):
		return "retted, it is to be lifted: %s" % [pri.get("hemp")]
	Hemp.do_away(w, defs, someone, Hemp.job(w, defs, someone, pri))
	if Inventory.count(Places.stock(w, defs, home), "retted_hemp") != 12 or not Hemp.soaks(w, defs).is_empty():
		return "lifted home: %d" % Inventory.count(Places.stock(w, defs, home), "retted_hemp")
	# a scribe's household beats and forms paper (home crafts kept for calligraphy)
	for i in 6:
		w.time += Clock.HOUR
		var pri2: Dictionary = Priorities.of(w, defs, orrin)
		if not pri2.has("home_craft"):
			break
		for o in Priorities.members(w, "brackenford"):
			if o.id != w.pc:
				HomeCrafts.member_day(w, defs, o, home, 8.0)
	if Inventory.count(Places.stock(w, defs, home), "paper") <= 3:
		return "paper made at home from the retted hemp: %d paper, %d pulp" % [Inventory.count(Places.stock(w, defs, home), "paper"), Inventory.count(Places.stock(w, defs, home), "hemp_pulp")]
	# not in a household with no scribe: Eastmere's berries stay berries
	var wynn = _who(w, "Wynn")
	if float(wynn.skills.get("calligraphy", 0.0)) > 0.0:
		wynn.skills["calligraphy"] = 0.0
	var ehome := Places.area(w, "eastmere")
	var est = Places.store(w, defs, wynn, ehome)
	_stock(w, est, "berries", 40)
	w.time += Clock.HOUR
	if String(Priorities.of(w, defs, wynn).get("home_craft", {}).get("pid", "")) == "make_ink" and not Priorities.members(w, "eastmere").any(func(o): return float(o.skills.get("calligraphy", 0.0)) >= 1.0):
		return "ink is a scribe's household's craft"
	# in the bubble: a lay walked and done through the command
	var pc = w.pc_entity()
	pc.pos = orrin.pos + Vector2i(2, 2)
	_stock(w, store, "hemp_stalks", 8)
	Tiers.update(w, defs)
	for h in 36:
		Sim.run(w, defs, Clock.HOUR)
		for o in Priorities.members(w, "brackenford"):
			for nd in ["food", "water"]:
				o.needs[nd] = maxf(float(o.needs[nd]), 60.0)
		if not Hemp.soaks(w, defs).is_empty():
			break
	if Hemp.soaks(w, defs).is_empty():
		return "in the bubble someone walks the stalks to the water and lays them"
	return _problems(w)


func a_household_reads_what_it_holds() -> String:
	var w := _world()
	var reader = _not_knowing(w, "eastmere")
	if reader == null:
		return "someone at Eastmere who doesn't know the bridge"
	var est = Places.store(w, defs, reader, Places.home_area(w, reader))
	_stock(w, est, "written_plan", 1, BRIDGE)
	Cal.day(w, defs)
	if not Priorities.members(w, "eastmere").any(func(o): return _knows(w, o, BRIDGE)) or Inventory.count_plan(est.storage, "written_plan", BRIDGE) != 0:
		return "Eastmere reads the plan it holds"
	if _events(w, "read_plan").size() != 1:
		return "one reading"
	# a plan of something one of them knows is kept, for selling
	_stock(w, est, "written_plan", 1, BRIDGE)
	Cal.day(w, defs)
	if Inventory.count_plan(est.storage, "written_plan", BRIDGE) != 1:
		return "known at home: kept to sell"
	# never the player's household
	var pc = w.pc_entity()
	var hs = Places.store(w, defs, pc, Places.home_area(w, pc))
	_stock(w, hs, "written_plan", 1, "structure:forge")
	Cal.day(w, defs)
	if Inventory.count_plan(hs.storage, "written_plan", "structure:forge") != 1:
		return "the player's plans are the player's to read"
	return _problems(w)


func a_trader_carries_a_plan_to_where_it_is_learned() -> String:
	var w := _world()
	Sim.run(w, defs, Clock.HOUR)
	var orrin = _scribe_ready(w)
	var bhome := Places.area(w, "brackenford")
	var bstore = Places.store(w, defs, orrin, bhome)
	_stock(w, bstore, "written_plan", 2, "structure:stone_house")   # two copies: one stays
	_stock(w, bstore, "coin", 30)
	Far.ensure(w, defs)
	var p: Dictionary = w.far.places[0]
	p.cond = ""
	p.hungry = 0
	var pack := []
	Inventory.add(pack, "coin", 80)
	w.ledger_change("coin", 80)
	var res := Far._deal(w, defs, pack, {}, 500.0, p, "brackenford")
	var k := Inventory.key("written_plan", 0, Inventory.NO_EN, "structure:stone_house")
	if int(res.get("bought", {}).get(k, 0)) != 1 or Inventory.count_plan(pack, "written_plan", "structure:stone_house") != 1:
		return "the trader buys the spare copy: %s" % [res]
	if Inventory.count_plan(Places.stock(w, defs, bhome), "written_plan", "structure:stone_house") != 1:
		return "one copy stays where it was written"
	var reader = _not_knowing(w, "eastmere", "structure:stone_house")
	if reader == null:
		return "nobody at Eastmere should know the stone house"
	var ehome := Places.area(w, "eastmere")
	var est = Places.store(w, defs, reader, ehome)
	_stock(w, est, "coin", 30)
	var res2 := Far._deal(w, defs, pack, {}, 500.0, p, "eastmere")
	if int(res2.get("sold", {}).get(k, 0)) != 1 or Inventory.count_plan(Places.stock(w, defs, ehome), "written_plan", "structure:stone_house") != 1:
		return "sold where nobody knows it: %s" % [res2]
	# and not sold back where it's known
	_stock(w, bstore, "coin", 10)
	Inventory.add(pack, "written_plan", 1, 0.0, 0, Inventory.NO_EN, "structure:well")
	w.ledger_change("written_plan", 1)
	var res3 := Far._deal(w, defs, pack, {}, 500.0, p, "brackenford")
	if res3.get("sold", {}).has(Inventory.key("written_plan", 0, Inventory.NO_EN, "structure:well")):
		return "a plan isn't sold where it is known"
	Cal.day(w, defs)
	if not Priorities.members(w, "eastmere").any(func(o): return _knows(w, o, "structure:stone_house")):
		return "someone at Eastmere learns the stone house from it"
	var lines := EventText_line(w, {"t": w.time, "kind": "trader_dealt", "who": [], "data": {"place": "eastmere", "home": "x", "sold": res2.sold, "bought": {}}})
	if lines.find("plan: stone house") < 0:
		return "the dealing says what plan: %s" % lines
	for st in pack:
		w.ledger_change(String(st.item), -int(st.qty))
	return _problems(w)


func EventText_line(w: World, ev: Dictionary) -> String:
	return String(load("res://view/event_text.gd").sentence(ev, w, defs))


func scribes_come_once() -> String:
	var w := _world()
	var scribes := _events(w, "scribe_came")
	if scribes.is_empty() or scribes.size() > Cal.SCRIBE_VILLAGES:
		return "a new world has a few scribes: %d" % scribes.size()
	for ev in scribes:
		var e = w.entities[int(ev.who[0])]
		if e.id == w.pc or not Cal.is_scribe(defs, e) or Places.home_id(w, e) == Places.home_id(w, w.pc_entity()):
			return "a scribe is a villager elsewhere: %s" % e.name
		var st = Places.store(w, defs, e, Places.home_area(w, e))
		if Inventory.count(Places.stock(w, defs, Places.home_area(w, e)), "paper") < 6 or Inventory.count(Places.stock(w, defs, Places.home_area(w, e)), "hemp_seed") < 8:
			return "a scribe's store has paper and hemp seed"
	if _events(w, "scribe_came").any(func(ev): return Cal.writable(w, defs, w.entities[int(ev.who[0])]).is_empty()):
		return "a scribe knows something to write"
	var d := Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(d, defs)
	var w2: World = r.world
	if _events(w2, "scribe_came").size() != scribes.size():
		return "a reload adds none"
	# an older world gets them once, on load
	var hs = w.entities[w.homestead]
	hs.ai.erase(Cal.SCRIBES)
	for ev in scribes:
		w.entities[int(ev.who[0])].skills.erase("calligraphy")
	var r3 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var w3: World = r3.world
	if _events(w3, "scribe_came").size() != scribes.size() * 2 or not w3.entities[w3.homestead].ai.has(Cal.SCRIBES):
		return "an older world gains its scribes on load, stamped"
	return _problems(w3)


func old_writings_become_plans() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_give(w, pc, "written_plan_well", 2)
	var store = Places.store(w, defs, pc, Places.home_area(w, pc))
	_stock(w, store, "written_plan_loom", 1)
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var w2: World = r.world
	var pc2 = w2.pc_entity()
	if Inventory.count(pc2.inventory, "written_plan_well") != 0 or Inventory.count_plan(pc2.inventory, "written_plan", "structure:well") != 2:
		return "the old writings in the pack are plans: %s" % [pc2.inventory]
	var n := 0
	for s in w2.structures:
		if s.has("storage"):
			n += Inventory.count_plan(s.storage, "written_plan", "structure:loom")
	if n != 1:
		return "and in the store"
	if int(w2.ledger.get("written_plan_well", 0)) != 0 or int(w2.ledger.get("written_plan", 0)) < 3:
		return "the ledger follows: %s" % [w2.ledger.get("written_plan")]
	var why := Commands.apply(w2, defs, {"type": "read", "item": "written_plan", "plan": "structure:well"})
	if Plans.knows(pc2, "well") and why != "":
		pass
	elif why != "" or not Plans.knows(pc2, "well") or Inventory.count_plan(pc2.inventory, "written_plan", "structure:well") != 1:
		return "an old writing, read, is used up: %s" % why
	# a far trader's pack: the data's old writings come as plans
	Far.ensure(w2, defs)
	for p in w2.far.places:
		var pk := Far._pack(w2, defs, p)
		for st in pk.stacks:
			if String(defs.get_def("items", String(st.item)).get("teaches_plan", "")) != "":
				return "a trader carries plans, not old writings: %s" % st.item
	return _problems(w2)


func a_ruin_turns_up_a_plan_in_ink() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var item: String = Plans.find(w, defs, pc)
	if item != "written_plan" or Inventory.count(pc.inventory, "written_plan") != 1 or not Cal.valid_key(defs, Plans.found_key):
		return "a ruin's plan is one in ink: %s %s" % [item, Plans.found_key]
	return _problems(w)


func the_playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no playtest world given: skipped)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return "the playtest world doesn't load: %s" % r.error
	var w: World = r.world
	w._defs = defs
	var olds := 0
	var plans := 0
	for id in w.entity_ids():
		for st in w.entities[id].inventory:
			olds += int(st.qty) if String(defs.get_def("items", String(st.item)).get("teaches_plan", "")) != "" else 0
			plans += int(st.qty) if st.item == "written_plan" else 0
	for s in w.structures:
		for st in s.get("storage", []):
			olds += int(st.qty) if String(defs.get_def("items", String(st.item)).get("teaches_plan", "")) != "" else 0
			plans += int(st.qty) if st.item == "written_plan" else 0
	if olds != 0:
		return "no old writings left: %d" % olds
	var scribes := _events(w, "scribe_came")
	print("  world17: %d plans in ink (from the old writings), scribes %s" % [plans, scribes.map(func(ev): return "%s of %s" % [w.entities[int(ev.who[0])].name, ev.data.place])])
	if scribes.is_empty():
		return "the playtest world gains its scribes"
	var known := ["the workshop at [45, 120] holds quilted_jerkin, which it doesn't take", "the workshop at [45, 120] holds wool_tunic, which it doesn't take"]
	var p0: Array = Array(Invariants.check(w, defs)).filter(func(x): return not x in known)
	if not p0.is_empty():
		return "invariants on load: %s" % [p0]
	# a reading in the player's hands, if they hold one they don't know
	var pc = w.pc_entity()
	var rd := Cal.readable(w, defs, pc)
	if not rd.is_empty():
		var n0 := 0
		for st in pc.inventory:
			n0 += int(st.qty) if st.item == "written_plan" else 0
		var why := Commands.apply(w, defs, {"type": "read", "item": "written_plan", "plan": String(rd[0])})
		if why != "" or not Cal.knows(w, defs, pc, String(rd[0])):
			return "reading an old plan on the playtest world: %s" % why
	# a day goes on
	Sim.run(w, defs, 6 * Clock.HOUR)
	var p1: Array = Array(Invariants.check(w, defs)).filter(func(x): return not x in known)
	if not p1.is_empty():
		return "invariants after six hours: %s" % [p1]
	var d := Codec.to_dict(w, defs, "t")
	var r2 := Codec.from_dict(d, defs)
	if r2.world == null or _events(r2.world, "scribe_came").size() != scribes.size():
		return "it saves and loads, no scribes twice"
	return ""
