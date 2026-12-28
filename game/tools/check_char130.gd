extends SceneTree
## 1.3 (charcoal_unattended; the designer: "auto charcoal - I hate making charcoal, it's boring as
## shit"; the shape: a loaded smelter chars its firewood by itself, villagers too, and a Make charcoal
## chore to ask of a housemate; and "stop allowing it as fuel... Firewood is fuel, charcoal is for
## smelting (and charcoal drafts etc)"; lanterns keep burning charcoal).
## - a smelter loaded with firewood and set going (command `char`) chars it by itself, a round at a
##   time, storing the charcoal in itself, until the firewood runs out; live and the day step alike
## - while it chars nothing is smelted at it; a forge and a hut can't be set charring
## - charcoal is no fuel for a hearth, a campfire, or a forge; a standing lantern still burns it
## - a villager household wanting charcoal with wood to spare past its hearths loads its smelter
##   (every tier); one short of its hearths' wood doesn't
## - the player asks a housemate to make charcoal (the chore board) and they load the smelter
## - an old save with charcoal stored by a hearth loads with its ledger whole, and none of it burns
## Small built scenarios on a fresh world and the v17 fixture. tests/test_char130.py runs it.
##   godot --headless --path game --script res://tools/check_char130.gd -- --fixtures <abs path> [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Work := preload("res://sim/systems/work.gd")
const Building := preload("res://sim/systems/building.gd")
const Charring := preload("res://sim/systems/charring.gd")
const HomeCrafts := preload("res://sim/systems/home_crafts.gd")
const Textiles := preload("res://sim/systems/textiles.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Social := preload("res://sim/systems/social.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")
const Codec := preload("res://sim/save/codec.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-01T00:00:00Z"
const HOME := "homestead"
const AWAY := Vector2i(2, 2)

const SCENARIOS := [
	"a_loaded_smelter_chars_until_the_wood_runs_out", "a_charring_smelter_refuses_to_smelt",
	"a_forge_and_a_hut_cant_be_set_to_char", "charcoal_is_no_fire_fuel_but_a_lantern_burns_it",
	"a_villager_household_with_spare_wood_loads_its_smelter", "a_household_short_of_hearth_wood_doesnt",
	"the_player_asks_a_housemate_and_they_do_it", "an_old_save_with_charcoal_by_a_hearth_balances",
]

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	var only := String(args.get("only", ""))
	fixtures = String(args.get("fixtures", ""))
	var failed := 0
	for name in SCENARIOS:
		if only != "" and name != only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w._defs = defs
	w.checks = true
	w.time = 10 * Clock.HOUR   # (a spring morning)
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = 1 << 40   # (no offers)
	return w


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _take(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	if n > 0:
		var got := Inventory.take(stacks, item, n)
		w.ledger_change(item, -int(got.qty))


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


## A building of `type` put up in or about `home` (as a plan would stand), or {}.
func _build(w: World, home: Rect2i, type: String, fuel := 0.0) -> Dictionary:
	var r := home.grow(6)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if Building.placement_problem(w, defs, type, Vector2i(x, y)) == "":
				var s: Dictionary = w.add_structure(defs, type, Vector2i(x, y), fuel)
				w.index_structures(defs)
				return s
	return {}


func _beside(w: World, s) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	for y in range(int(s.pos[1]) - 1, int(s.pos[1]) + int(fp[1]) + 1):
		for x in range(int(s.pos[0]) - 1, int(s.pos[0]) + int(fp[0]) + 1):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and w.structure_at(p) == null and Places.touches(defs, s, p):
				return p
	return Vector2i(-1, -1)


func _run(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.filter(func(ev): return String(ev.kind) == kind and int(ev.t) >= since)


## The game clock run on by whole minutes as Fire.tick sees it (the minute's phase), `hours` long.
func _minutes(w: World, hours: float) -> void:
	for i in int(hours * 60.0):
		w.time += 60
		Fire.tick(w, defs, 60)


## Brackenford with its smith, ore at home, the household fed, and `logs` firewood in a store; every
## fuel, charcoal, iron, and ore taken out first; a smelter put up when `smelter`. {w, home, smith, folk, sm}.
func _brackenford(logs: int, smelter := true) -> Dictionary:
	var w := _world()
	var home := Places.area(w, "brackenford")
	var folk: Array = Places.members(w, "brackenford")
	var smith = _who(w, "Orrin")
	for s in Places.stores(w, defs, home):
		for it in ["firewood", "charcoal", "iron", "iron_ore"]:
			_take(w, s.storage, it)
	for o in folk:
		for it in ["firewood", "charcoal", "iron", "iron_ore"]:
			_take(w, o.inventory, it)
	var store = Places.store(w, defs, smith, home)
	_give(w, store.storage, "iron_ore", 8)
	_give(w, store.storage, "dried_berries", 400)
	_give(w, store.storage, "water", 20)
	if logs > 0:
		_give(w, store.storage, "firewood", logs)
	var sm := _build(w, home, "smelter") if smelter else {}
	return {"w": w, "home": home, "smith": smith, "folk": folk, "sm": sm, "store": store}


## Logs that cover the hearths' want at Brackenford and `more` beyond.
func _plenty(w: World, home: Rect2i, more: int) -> int:
	return int(ceil(Priorities.hearths_want(w, defs, home))) + more


# --- scenarios --------------------------------------------------------------------------------

## The player loads a smelter at home with ten logs and sets it going: a round every three hours,
## two charcoal for four logs, into the smelter's own store; it stops by itself with two logs left
## (less than a round), and the day step's day does the very same.
func a_loaded_smelter_chars_until_the_wood_runs_out() -> String:
	var w := _world()
	var home := Places.area(w, HOME)
	var sm := _build(w, home, "smelter")
	if sm.is_empty():
		return "no room for a smelter at the homestead"
	var pc = w.pc_entity()
	pc.pos = _beside(w, sm)
	_take(w, pc.inventory, "firewood")
	_give(w, sm.storage, "firewood", 6)
	_give(w, pc.inventory, "firewood", 4)
	var why := _run(w, {"type": "char", "structure": int(sm.id), "load": 4})
	if why != "":
		return "set going: %s" % why
	if Inventory.count(pc.inventory, "firewood") != 0 or Inventory.count(sm.storage, "firewood") != 10 or not Charring.charring(sm):
		return "the four carried logs go in and it chars (pack %d, smelter %d)" % [Inventory.count(pc.inventory, "firewood"), Inventory.count(sm.storage, "firewood")]
	var t0 := w.time
	pc.pos = AWAY   # (nobody stands over it)
	_minutes(w, 3.5)
	if Inventory.count(sm.storage, "charcoal") != 2 or Inventory.count(sm.storage, "firewood") != 6 or not Charring.charring(sm):
		return "after 3.5 hours: one round (charcoal %d, firewood %d, charring %s)" % [Inventory.count(sm.storage, "charcoal"), Inventory.count(sm.storage, "firewood"), Charring.charring(sm)]
	_minutes(w, 4.0)
	if Inventory.count(sm.storage, "charcoal") != 4 or Inventory.count(sm.storage, "firewood") != 2:
		return "after 7.5 hours: two rounds (charcoal %d, firewood %d)" % [Inventory.count(sm.storage, "charcoal"), Inventory.count(sm.storage, "firewood")]
	if Charring.charring(sm):
		return "two logs left, less than a round: it should have stopped"
	var done := _events(w, "charred", t0)
	if done.size() != 1 or int(done[0].data.n) != 4 or String(done[0].data.why) != "done":
		return "one `charred` event, four made, done (%s)" % [done]
	print("   ten logs: 4 charcoal in the smelter after two rounds, 2 logs left, stopped by itself")
	# The day step: a day's charring at once comes to the same.
	_give(w, sm.storage, "firewood", 10)   # (12 in it: three rounds)
	pc.pos = _beside(w, sm)
	why = _run(w, {"type": "char", "structure": int(sm.id)})
	if why != "":
		return "set going again: %s" % why
	Charring.step(w, defs, sm, Clock.DAY)
	if Charring.charring(sm) or Inventory.count(sm.storage, "charcoal") != 10 or Inventory.count(sm.storage, "firewood") != 0:
		return "a day's step: three rounds (charcoal %d, firewood %d, charring %s)" % [Inventory.count(sm.storage, "charcoal"), Inventory.count(sm.storage, "firewood"), Charring.charring(sm)]
	# Stopped early, nothing half-made is lost, and a reload goes on the same.
	_give(w, sm.storage, "firewood", 8)
	_run(w, {"type": "char", "structure": int(sm.id)})
	_minutes(w, 1.0)
	var back := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"))), defs)
	var w2: World = back.world
	var sm2 = Charring._structure(w2, int(sm.id))
	if sm2 == null or not Charring.charring(sm2) or int(sm2.char.t) != int(sm.char.t):
		return "a reload keeps the charring and its round (%s against %s)" % [sm2.get("char") if sm2 != null else null, sm.char]
	why = _run(w, {"type": "char", "structure": int(sm.id), "stop": true})
	if why != "" or Charring.charring(sm) or Inventory.count(sm.storage, "firewood") != 8:
		return "stopped an hour in: the eight logs still in it (%s, %d)" % [why, Inventory.count(sm.storage, "firewood")]
	return _problems(w)


## A charring smelter smelts nothing (the player's work, and a villager household's craft), and
## stopped it smelts again.
func a_charring_smelter_refuses_to_smelt() -> String:
	var w := _world()
	var home := Places.area(w, HOME)
	var sm := _build(w, home, "smelter", 6.0)
	if sm.is_empty():
		return "no room for a smelter"
	var pc = w.pc_entity()
	pc.pos = _beside(w, sm)
	pc.skills["smithing"] = 10.0
	_give(w, pc.inventory, "iron_ore", 4)
	_give(w, pc.inventory, "charcoal", 4)
	if String(Work.check(w, defs, pc, "smelt_blooms").why) != "":
		return "setup: the player can smelt at the lit smelter (%s)" % Work.check(w, defs, pc, "smelt_blooms").why
	_give(w, sm.storage, "firewood", 8)
	var why := _run(w, {"type": "char", "structure": int(sm.id)})
	if why != "":
		return "set going: %s" % why
	var no := String(Work.check(w, defs, pc, "smelt_blooms").why)
	if not no.contains("charring"):
		return "smelting at a charring smelter should be refused for it: '%s'" % no
	if String(Work.check(w, defs, pc, "make_charcoal").why) == "" and Fire.lit_near(w, defs, pc.pos) == sm:
		return "nor charcoal by hand at it"
	if Textiles.can_do(w, defs, pc, "smelt_blooms", home):
		return "a household's smelt at a charring smelter (Textiles.can_do)"
	print("   refused: '%s'" % no)
	_run(w, {"type": "char", "structure": int(sm.id), "stop": true})
	if String(Work.check(w, defs, pc, "smelt_blooms").why) != "":
		return "stopped, it smelts again: %s" % Work.check(w, defs, pc, "smelt_blooms").why
	return _problems(w)


## Only a building that chars (the smelter) can be set going: not a forge, not a hut.
func a_forge_and_a_hut_cant_be_set_to_char() -> String:
	var w := _world()
	var home := Places.area(w, HOME)
	var pc = w.pc_entity()
	for type in ["forge", "hut"]:
		var s := _build(w, home, type, 4.0)
		if s.is_empty():
			return "no room for a %s" % type
		_give(w, s.storage, "firewood", 8)
		pc.pos = _beside(w, s)
		var why := _run(w, {"type": "char", "structure": int(s.id)})
		if why == "" or Charring.charring(s):
			return "a %s was set charring" % type
		if Charring.process_of(defs, type) != "":
			return "a %s chars by its data" % type
		print("   %s: '%s'" % [type, why])
		_minutes(w, 4.0)
		if Inventory.count(s.storage, "charcoal") > 0:
			return "a %s made charcoal by itself" % type
	return _problems(w)


## Charcoal goes on no fire: a hut's hearth, a campfire, and a forge refuse it (carried or from the
## store), feeding with any fuel passes it over, and the household's fuel counts none; a standing
## lantern still burns it, from the pack and from a store that holds only charcoal.
func charcoal_is_no_fire_fuel_but_a_lantern_burns_it() -> String:
	var w := _world()
	var home := Places.area(w, HOME)
	var pc = w.pc_entity()
	_take(w, pc.inventory, "firewood")
	_give(w, pc.inventory, "charcoal", 3)
	var hut = null
	for s in Places.stores(w, defs, home):
		if String(s.type) == "hut":
			hut = s
			break
	var forge := _build(w, home, "forge", 1.0)
	var camp := _build(w, home, "campfire", 1.0)
	if hut == null or forge.is_empty() or camp.is_empty():
		return "setup: a hut, a forge, and a campfire at home"
	for f in [hut, forge, camp]:
		pc.pos = _beside(w, f)
		var before := float(f.get("fuel", 0.0))
		var why := _run(w, {"type": "feed_fire", "qty": 1, "fire": int(f.id), "item": "charcoal"})
		if why == "" or float(f.get("fuel", 0.0)) != before or Inventory.count(pc.inventory, "charcoal") != 3:
			return "charcoal fed to the %s ('%s')" % [f.type, why]
		_run(w, {"type": "feed_fire", "qty": 1, "fire": int(f.id)})
		if float(f.get("fuel", 0.0)) != before or Inventory.count(pc.inventory, "charcoal") != 3:
			return "a feed with any fuel burned the charcoal on the %s" % f.type
		if Fire.next_fuel(defs, pc, f) != "":
			return "the screen offers charcoal for the %s" % f.type
		print("   %s: '%s'" % [f.type, why])
	pc.pos = _beside(w, hut)
	_give(w, hut.storage, "charcoal", 4)
	_run(w, {"type": "feed_fire", "qty": 1, "fire": int(hut.id), "item": "charcoal", "from": int(hut.id)})
	if Inventory.count(hut.storage, "charcoal") != 4:
		return "the hut's own store of charcoal went on its hearth"
	if Priorities.fuel_in(defs, Places.stock(w, defs, home)) != Inventory.count(Places.stock(w, defs, home), "firewood"):
		return "the household counts charcoal as fuel"
	# A standing lantern burns it, from the pack.
	var lamp := _build(w, home, "standing_lantern", 0.0)
	if lamp.is_empty():
		return "no room for a standing lantern"
	pc.pos = _beside(w, lamp)
	var why := _run(w, {"type": "feed_fire", "qty": 1, "fire": int(lamp.id), "item": "charcoal"})
	var per := float(defs.get_def("items", "charcoal").properties.lamp_fuel)
	if why != "" or absf(float(lamp.fuel) - per) > 1e-6 or Inventory.count(pc.inventory, "charcoal") != 2:
		return "the lantern burns charcoal ('%s', fuel %s)" % [why, lamp.get("fuel")]
	if Places.lamp_log_hours(defs, lamp) <= 0.0:
		return "a lantern's lump lasts no hours"
	# ...and from a store of home holding charcoal and no firewood (the household's own keeping).
	for s in Places.stores(w, defs, home):
		_take(w, s.storage, "firewood")
	var ls = Places.lamp_store(w, defs, pc, home, lamp)
	if ls == null or Inventory.count(ls.storage, "charcoal") <= 0:
		return "the lantern's charcoal isn't found in a store with no firewood"
	return _problems(w)


## Brackenford with a smelter, ore, and wood past its hearths' want: the household's charcoal want
## is met by loading the smelter (the day step, and the hourly tier), not by standing over a fire,
## and nobody chars by hand beside it while it works.
func a_villager_household_with_spare_wood_loads_its_smelter() -> String:
	for way in ["day", "hour", "live"]:
		var v := _brackenford(0)
		var w: World = v.w
		if v.sm.is_empty():
			return "no room for a smelter at Brackenford"
		_give(w, v.store.storage, "firewood", _plenty(w, v.home, 24))
		var pri := Priorities.of(w, defs, v.smith)
		if String(pri.get("home_craft", {}).get("pid", "")) != "make_charcoal":
			return "setup: Brackenford wants charcoal for its smelt (%s)" % [pri.get("home_craft")]
		var j := HomeCrafts.job(w, defs, v.smith, pri)
		if int(j.get("oven", -1)) != int(v.sm.id) or int(j.get("load", 0)) < 4:
			return "the smith's job is the smelter loaded (%s)" % [j]
		var t0 := w.time
		match way:
			"day":
				HomeCrafts.member_day(w, defs, v.smith, v.home, 8.0)
			"hour":
				HomeCrafts.act_away(w, defs, v.smith, j)
			"live":   # the player stands at Brackenford: the bubble's own walking, fetching, and the command
				var pc = w.pc_entity()
				pc.pos = Places.beside(w, defs, v.sm, pc.pos)
				Tiers.update(w, defs)
				var end := w.time + 6 * Clock.HOUR
				while w.time < end and not Charring.charring(v.sm):
					Sim.skip_idle(w, w.time + Sim.TICK)
					Sim.step_some(w, defs, Sim.step_begin(w, defs))
		if not Charring.charring(v.sm) or Inventory.count(v.sm.storage, "firewood") < 4:
			return "%s: the smelter loaded and charring (firewood in it %d, charring %s, %s's goal %s)" % [way, Inventory.count(v.sm.storage, "firewood"), Charring.charring(v.sm), v.smith.name, v.smith.ai.get("goal", "")]
		var begun := _events(w, "char_begun", t0)
		if begun.is_empty() or not Places.members(w, "brackenford").any(func(o): return int(o.id) == int(begun[0].who[0])):
			return "%s: set going by one of Brackenford (%s)" % [way, begun]
		if _events(w, "made", t0).any(func(ev): return String(ev.data.get("process", "")) == "make_charcoal"):
			return "%s: charcoal made by hand beside the loaded smelter" % way
		var j2 := HomeCrafts.job(w, defs, v.smith, Priorities.of(w, defs, v.smith))
		if String(j2.get("pid", "")) == "make_charcoal":
			return "%s: with the smelter charring, the household still wants charcoal by hand (%s)" % [way, j2]
		print("   %s: %s loaded %d firewood and set it charring" % [way, w.entities[int(begun[0].who[0])].name, Inventory.count(v.sm.storage, "firewood")])
		var p := _problems(w)
		if p != "":
			return way + ": " + p
	return ""


## The same household with only a little wood (its hearths' want not covered): no charcoal is wanted,
## the smelter isn't loaded, and its wood stays in its stores.
func a_household_short_of_hearth_wood_doesnt() -> String:
	var v := _brackenford(0)
	var w: World = v.w
	if v.sm.is_empty():
		return "no room for a smelter"
	var logs: int = maxi(4, int(Priorities.hearths_want(w, defs, v.home)) - 4)
	_give(w, v.store.storage, "firewood", logs)
	var pri := Priorities.of(w, defs, v.smith)
	if String(pri.get("home_craft", {}).get("pid", "")) == "make_charcoal":
		return "with %d firewood and the hearths wanting %.1f, charcoal is wanted" % [logs, Priorities.hearths_want(w, defs, v.home)]
	HomeCrafts.member_day(w, defs, v.smith, v.home, 8.0)
	if Charring.charring(v.sm) or Inventory.count(v.sm.storage, "firewood") > 0:
		return "the smelter loaded from the hearths' wood"
	if Charring.spare(w, defs, v.smith, v.home, "firewood") >= 4:
		return "spare wood reckoned past the hearths' (%d)" % Charring.spare(w, defs, v.smith, v.home, "firewood")
	print("   %d firewood, the hearths wanting %.1f: nothing loaded" % [logs, Priorities.hearths_want(w, defs, v.home)])
	return _problems(w)


## The player's household with a smelter and wood to spare: "Make charcoal" is on the chore board; a
## housemate asked to see to it fetches the wood, loads the smelter, and sets it going, and the
## chore is done (their word kept).
func the_player_asks_a_housemate_and_they_do_it() -> String:
	var w := _world()
	var home := Places.area(w, HOME)
	var sm := _build(w, home, "smelter")
	if sm.is_empty():
		return "no room for a smelter"
	var pc = w.pc_entity()
	var mate = null
	for o in Places.members(w, HOME):
		if o.id != w.pc and o.alive:
			mate = o
			break
	if mate == null:
		return "setup: a housemate"
	var store = Places.store(w, defs, mate, home)
	_give(w, store.storage, "firewood", int(ceil(Priorities.hearths_want(w, defs, home))) + 20)
	_give(w, store.storage, "dried_berries", 200)
	_give(w, store.storage, "water", 20)
	var chore := {}
	for c in ChoreList.now(w, defs, HOME):
		if String(c.id) == "char":
			chore = c
	if chore.is_empty():
		return "no Make charcoal chore on the board (%s)" % [ChoreList.now(w, defs, HOME).map(func(c): return c.id)]
	print("   the board: \"%s\"" % chore.text)
	if not ChoreList.now(w, defs, "brackenford").filter(func(c): return String(c.id) == "char").is_empty():
		return "a village not the player's lists the chore (its own want chars for it)"
	Social.shift(w, mate.id, pc.id, 100.0)
	pc.pos = Places.beside(w, defs, sm, pc.pos)
	mate.pos = Places.beside(w, defs, sm, mate.pos)
	Tiers.update(w, defs)
	var said := ""
	for i in 6:
		said = ChoreList.ask(w, defs, pc, mate, "char")
		if mate.ai.has("asked"):
			break
	if not mate.ai.has("asked"):
		return "%s never agreed: %s" % [mate.name, said]
	print("   asked: %s" % said)
	var t0 := w.time
	var end := w.time + 4 * Clock.HOUR
	while w.time < end and not Charring.charring(sm):
		Sim.skip_idle(w, w.time + Sim.TICK)
		Sim.step_some(w, defs, Sim.step_begin(w, defs))
	if not Charring.charring(sm):
		return "four hours on, the smelter isn't charring (%s's goal %s, firewood in it %d)" % [mate.name, mate.ai.get("goal", ""), Inventory.count(sm.storage, "firewood")]
	var begun := _events(w, "char_begun", t0)
	if begun.is_empty() or int(begun[0].who[0]) != int(mate.id):
		return "set going by %s (%s)" % [mate.name, begun]
	print("   %s loaded %d firewood after %d minutes" % [mate.name, Inventory.count(sm.storage, "firewood"), (w.time - t0) / 60])
	end = w.time + Clock.HOUR
	while w.time < end and mate.ai.has("asked"):
		Sim.skip_idle(w, w.time + Sim.TICK)
		Sim.step_some(w, defs, Sim.step_begin(w, defs))
	if mate.ai.has("asked") or _events(w, "kept_word", t0).is_empty():
		return "the chore done: %s's word kept" % mate.name
	return _problems(w)


## The v17 fixture (charcoal stored in two hut stores, beside their hearths, as the old rule let it
## burn): it loads with the ledger whole; a day on, the hearths are fed from the firewood alone and
## every lump of charcoal is still there (the hours of fuel already in a hearth just burn down).
func an_old_save_with_charcoal_by_a_hearth_balances() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var path := fixtures.path_join("v17_cylinder.json")
	var r := Store.read_world_file(path, defs)
	if r.world == null:
		return str(r.error)
	var w: World = r.world
	w._defs = defs
	w.checks = true
	var p := _ledger(w)
	if p != "":
		return "loaded: " + p
	var by_hearth := 0
	for s in w.structures:
		if s.has("storage") and defs.get_def("structures", s.type).has("burns"):
			by_hearth += Inventory.count(s.storage, "charcoal")
	if by_hearth <= 0:
		return "setup: the fixture keeps charcoal in a store with a hearth"
	var had := int(w.ledger.get("charcoal", 0))
	var t0 := w.time
	var end := w.time + Clock.DAY
	while w.time < end:
		Sim.skip_idle(w, w.time + Sim.TICK)
		Sim.step_some(w, defs, Sim.step_begin(w, defs))
	if int(w.ledger.get("charcoal", 0)) < had:
		return "charcoal burned in a day (%d -> %d)" % [had, int(w.ledger.get("charcoal", 0))]
	print("   %d charcoal by the hearths, %d in the world: none burned in a day" % [by_hearth, had])
	return _ledger(w)


func _ledger(w: World) -> String:
	var bad := Array(Invariants.check(w, defs)).filter(func(q): return "ledger" in String(q))
	return "" if bad.is_empty() else "ledger: %s" % [bad]
