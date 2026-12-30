extends SceneTree
## 0.54.2: tools in tiers (CLAUDE.md "0.54.2: tool tiers"; sim/systems/tools.gd). No pickaxe, no
## ore; a stone one at half the pace, an iron one at full; the same for the axes and felling; a
## hoe and a sickle make field work quicker; stone tools from nothing iron; one tool held at a
## time, taken up by the work; villagers fetch their household's tools from the store (the
## abstract tiers and the bubble's walk); a household makes the tool its work wants (the chore
## board's want), a smith forges an iron one for the stone; the day step and the hourly tier
## keep mining with tools; saves; older worlds' smiths get a stone pickaxe once.
## tests/test_tools0542.py runs it (with --fixtures). Prints PASS/FAIL per scenario, then
## "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_tools0542.gd -- --fixtures /abs/fixtures/saves [--only name]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Work := preload("res://sim/systems/work.gd")
const Tools := preload("res://sim/systems/tools.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-11-23T00:00:00Z"

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	var args := Args.parse()
	fixtures = String(args.get("fixtures", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["the_data_and_the_rule", "no_pickaxe_no_ore", "the_pickaxes_paces", "the_axes_paces",
			"stone_tools_from_nothing_iron", "one_tool_held_at_a_time", "a_tool_nowhere_takes_stays_in_the_pack", "the_slot_saves",
			"villagers_fetch_from_the_store", "the_bubble_walks_for_a_tool", "a_household_makes_a_stone_pickaxe",
			"a_smith_forges_iron_for_stone", "the_hourly_tier_makes_and_fetches", "the_bubble_makes_its_tools",
			"the_day_step_keeps_mining", "old_saves_get_a_stone_pickaxe_once"]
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


# --- helpers ----------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, UTC)
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _drop(w: World, stacks: Array, item: String) -> void:
	var n := Inventory.count(stacks, item)
	Inventory.take(stacks, item, n)
	w.ledger_change(item, -n)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _made(w: World, who, pid: String) -> bool:
	return w.events.any(func(ev): return ev.kind == "made" and (who == null or who.id in ev.who) and String(ev.data.get("process", "")) == pid)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


## The player character works a process to the end of one round (time runs; needs kept full).
func _craft(w: World, e, pid: String) -> String:
	var err := Commands.apply(w, defs, {"type": "work", "process": pid, "repeat": false})
	if err != "":
		return "%s: %s" % [pid, err]
	var left := Work.labour_seconds(defs, e, pid, w) + Clock.MINUTE
	while left > 0:
		var s := mini(Clock.HOUR, left)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			e.needs[id] = 100.0
		left -= s
	return ""


## The nearest free walkable tile to `from` that bears `tag` (`on`) or is beside it; (-1, -1) none.
func _tile_by(w: World, from: Vector2i, tag: String, on: bool, radius := 200) -> Vector2i:
	for r in range(0, radius):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := from + Vector2i(dx, dy)
				if not w.map.walkable(p) or w.structure_at(p) != null:
					continue
				if on:
					if w.map.has_tag(p, tag):
						return p
				elif Work.AROUND.slice(1).any(func(o): return w.map.has_tag(p + o, tag)):
					return p
	return Vector2i(-1, -1)


func _held_in_household(w: World, home_id: String, items: Array) -> int:
	var n := 0
	for it in items:
		n += Inventory.count(Places.stock(w, defs, Places.area(w, home_id)), String(it))
		for o in Priorities.members(w, home_id):
			n += Inventory.count(o.inventory, String(it))
	return n


func _labour(e, pid: String, w: World) -> int:
	return Work.labour_seconds(defs, e, pid, w)


# --- the scenarios ------------------------------------------------------------------------------

func the_data_and_the_rule() -> String:
	var fams: Array = Tools.families(defs).map(func(f): return [String(f.id), f.order, bool(f.needed)])
	if fams != [["steel_pickaxe", ["steel_pickaxe", "pickaxe", "stone_pickaxe"], true], ["steel_axe", ["steel_axe", "axe", "stone_axe", "handaxe"], true], ["steel_hoe", ["steel_hoe", "hoe", "stone_hoe"], false], ["steel_sickle", ["steel_sickle", "sickle", "stone_sickle"], false], ["iron_rod", ["iron_rod", "net", "stone_rod"], false], ["steel_hammer", ["steel_hammer", "hammer", "stone_hammer"], false]]:   # (1.3: the handaxe last among the axes, by a round's time over what it brings; 1.2: steel heads each family it was forged for, a step past iron; 1.1: a fishing net among the rods, between iron and stone by a catch's time; 0.64: the fishing rods; 0.72.1: breaking a ford takes a maul too; 0.85: hammers, for building; 0.91: the snare, for small game; 0.96: gone again, small game wants a sling or a bow, snares are set on the map)
		return "the families, needed first: %s" % [fams]
	var mine: Dictionary = defs.get_def("processes", "mine_ore")
	if Tools.needed(defs, mine) != {"steel_pickaxe": 0.85, "pickaxe": 1.0, "stone_pickaxe": 2.0}:   # (1.2: steel quicker than iron)
		return "mining needs a pickaxe, stone at half the pace: %s" % [Tools.needed(defs, mine)]
	if Tools.needed(defs, defs.get_def("processes", "fell_timber")) != {"steel_axe": 0.85, "axe": 1.0, "stone_axe": 1.4, "handaxe": 2.0}:   # (1.3: the handaxe, slowest)
		return "felling needs an axe"
	if Tools.needs_tool(defs, defs.get_def("processes", "quarry_stone")) or float(Tools.helping(defs, defs.get_def("processes", "quarry_stone")).get("pickaxe", 1.0)) != 0.75:
		return "quarrying is by hand, a pickaxe a quarter quicker"
	if Tools.needed(defs, defs.get_def("processes", "spin_wool")) != {"drop_spindle": 1.0}:
		return "the old form, requires.tool, is the same rule at 1.0"
	for pid in ["make_stone_axe", "make_stone_pickaxe", "make_stone_hoe", "make_stone_sickle"]:
		var d: Dictionary = defs.get_def("processes", pid)
		if d.get("requires", {}).has("station") or d.inputs.any(func(i): return String(i.item) in ["iron", "iron_ore"]):
			return "%s: by hand, nothing iron" % pid
		for i in d.inputs:
			if Smithing.gather_for(defs, String(i.item)) == "":
				return "%s: %s comes from the land with no tool" % [pid, i.item]
	for pid in ["forge_pickaxe", "forge_hoe", "forge_sickle"]:
		if defs.get_def("processes", pid).get("requires", {}) != {"station": "forge", "taught": true}:
			return "%s at the forge, taught" % pid
	var mv: Dictionary = defs.config.trade.material_value
	for it in ["stone_axe", "stone_pickaxe", "pickaxe", "stone_hoe", "hoe", "stone_sickle", "sickle"]:
		if not mv.has(it) or not Tools.takes_slot(defs, it):
			return "%s: a worth and a tool" % it
		if not ResourceLoader.exists("res://art/icons/%s.png" % String(defs.get_def("items", it).icon)):
			return "%s: an icon" % it
	var iron_town: Array = defs.config.far.kinds.ironworks.makes.map(func(m): return String(m.item))
	if not "pickaxe" in iron_town:
		return "a forge town's traders carry a pickaxe"
	var w := _world()
	var orrin = _who(w, "Orrin")
	if Inventory.count(orrin.inventory, "pickaxe") != 1 or Tools.held(defs, orrin) != "pickaxe":
		return "Orrin, Brackenford's smith, starts with a pickaxe held: %s" % [orrin.inventory]
	if not Tools.takes_slot(defs, "knife") or not Tools.takes_slot(defs, "axe") or Tools.takes_slot(defs, "iron_spear"):
		return "the knife and the axe go in the slot; a spear doesn't"
	return _problems(w)


func no_pickaxe_no_ore() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var ore := _tile_by(w, pc.pos, "ore", true)
	if ore.x < 0:
		return "no outcrop"
	pc.pos = ore
	var why: String = Work.check(w, defs, pc, "mine_ore").why
	if why != "Needs a steel pickaxe, an iron pickaxe, or a stone pickaxe.":   # (1.2: steel, the best first)
		return "mining with no pickaxe: \"%s\"" % why
	if Commands.apply(w, defs, {"type": "work", "process": "mine_ore", "repeat": false}) == "":
		return "the command is refused too"
	if not Work.options(w, defs, pc).any(func(o): return o[0] == "mine_ore" and String(o[1]).contains("pickaxe")):
		return "the Do sheet offers it with the reason"
	var rock := _tile_by(w, pc.pos, "rock", false)
	pc.pos = rock
	if Work.check(w, defs, pc, "quarry_stone").why != "":
		return "stone is quarried by hand: %s" % Work.check(w, defs, pc, "quarry_stone").why
	return _problems(w)


func the_pickaxes_paces() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.pos = _tile_by(w, pc.pos, "ore", true)
	_give(w, pc.inventory, "stone_pickaxe", 1)
	var stone := _labour(pc, "mine_ore", w)
	var err := _craft(w, pc, "mine_ore")
	if err != "":
		return err
	if Inventory.count(pc.inventory, "iron_ore") < 1:
		return "a stone pickaxe digs ore: %s" % [pc.inventory]
	if Tools.held(defs, pc) != "stone_pickaxe":
		return "the work took up the stone pickaxe: %s" % Tools.held(defs, pc)
	_give(w, pc.inventory, "pickaxe", 1)
	var iron := _labour(pc, "mine_ore", w)
	if absf(float(stone) / float(iron) - 2.0) > 0.01:
		return "stone %d s, iron %d s: half the pace" % [stone, iron]
	pc.action = null
	if Commands.apply(w, defs, {"type": "work", "process": "mine_ore", "repeat": false}) != "" or Tools.held(defs, pc) != "pickaxe":
		return "with both, the iron one is taken up: %s" % Tools.held(defs, pc)
	pc.action = null
	# the same pace for a villager (parity)
	var orrin = _who(w, "Orrin")
	var o_iron := _labour(orrin, "mine_ore", w)
	_drop(w, orrin.inventory, "pickaxe")
	_give(w, orrin.inventory, "stone_pickaxe", 1)
	if absf(float(_labour(orrin, "mine_ore", w)) / float(o_iron) - 2.0) > 0.01:
		return "Orrin's stone pickaxe is half his iron one's pace too"
	# quarrying: a quarter quicker with an iron pickaxe, a tenth with a stone one; never needed
	var q_none := _labour(_who(w, "Bree"), "quarry_stone", w)
	var bree = _who(w, "Bree")
	_give(w, bree.inventory, "pickaxe", 1)
	if absf(float(_labour(bree, "quarry_stone", w)) / float(q_none) - 0.75) > 0.01:
		return "quarrying with a pickaxe: %d against %d" % [_labour(bree, "quarry_stone", w), q_none]
	return _problems(w)


func the_axes_paces() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.pos = _tile_by(w, pc.pos, "forest", false)
	var why: String = Work.check(w, defs, pc, "fell_timber").why
	if why != "Needs a steel axe, an iron axe, a stone axe, or a handaxe.":
		return "felling with no axe: \"%s\"" % why
	_give(w, pc.inventory, "stone_axe", 1)
	var stone := _labour(pc, "fell_timber", w)
	var err := _craft(w, pc, "fell_timber")
	if err != "":
		return err
	if Inventory.count(pc.inventory, "poles") < 1:
		return "a stone axe fells: %s" % [pc.inventory]
	_give(w, pc.inventory, "axe", 1)
	var iron := _labour(pc, "fell_timber", w)
	if absf(float(stone) / float(iron) - 1.4) > 0.01:
		return "stone %d s, iron %d s" % [stone, iron]
	# A stone axe still beats the work by hand: three poles and four logs
	var by_hand: float = 1.5 * float(defs.get_def("processes", "cut_poles").labour_minutes) + float(defs.get_def("processes", "chop_firewood").labour_minutes)
	if float(defs.get_def("processes", "fell_timber").labour_minutes) * 1.4 >= by_hand:
		return "a stone axe's round (%.0f min) should beat the same by hand (%.0f)" % [float(defs.get_def("processes", "fell_timber").labour_minutes) * 1.4, by_hand]
	return _problems(w)


## The iron chain from nothing: stone quarried by hand, a pole cut, a stone pickaxe made with no
## station, then ore dug with it.
func stone_tools_from_nothing_iron() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for st in pc.inventory.duplicate():
		_drop(w, pc.inventory, String(st.item))
	pc.pos = _tile_by(w, pc.pos, "rock", false)
	for i in 2:
		var err := _craft(w, pc, "quarry_stone")
		if err != "":
			return err
		if Inventory.count(pc.inventory, "stone") >= 2:
			break
		pc.pos = _tile_by(w, pc.pos + Vector2i(2, 0), "rock", false)
	pc.pos = _tile_by(w, pc.pos, "forest", false)
	var err2 := _craft(w, pc, "cut_poles")
	if err2 != "":
		return err2
	if Inventory.count(pc.inventory, "stone") < 2 or Inventory.count(pc.inventory, "poles") < 1:
		return "stone and a pole by hand: %s" % [pc.inventory]
	err2 = _craft(w, pc, "make_stone_pickaxe")
	if err2 != "":
		return err2
	if Inventory.count(pc.inventory, "stone_pickaxe") != 1:
		return "a stone pickaxe made anywhere: %s" % [pc.inventory]
	pc.pos = _tile_by(w, pc.pos, "ore", true)
	err2 = _craft(w, pc, "mine_ore")
	if err2 != "":
		return err2
	if Inventory.count(pc.inventory, "iron_ore") < 1:
		return "and ore dug with it"
	return _problems(w)


func one_tool_held_at_a_time() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for it in ["hoe", "stone_sickle", "axe"]:
		_give(w, pc.inventory, it, 1)
	if Tools.held(defs, pc) != "hoe":
		return "never chosen: the first tool carried is held (%s)" % Tools.held(defs, pc)
	if Commands.apply(w, defs, {"type": "equip_tool", "item": "stone_sickle"}) != "" or Tools.held(defs, pc) != "stone_sickle":
		return "holding the sickle"
	if Commands.apply(w, defs, {"type": "equip_tool", "item": "axe"}) != "" or Tools.held(defs, pc) != "axe":
		return "holding the axe: one at a time"
	if Commands.apply(w, defs, {"type": "equip_tool", "item": ""}) != "" or Tools.held(defs, pc) != "":
		return "put away: nothing held"
	if Commands.apply(w, defs, {"type": "equip_tool", "item": "berries"}) == "" or Commands.apply(w, defs, {"type": "equip_tool", "item": "pickaxe"}) == "":
		return "only a tool, and only one carried"
	# Work takes up the best tool for it: the reeds with a stone sickle, then a knife (better), then an iron sickle
	var reeds := _tile_by(w, pc.pos, "reeds", false)
	if reeds.x < 0:
		return "no reeds"
	pc.pos = reeds
	if Commands.apply(w, defs, {"type": "work", "process": "cut_thatch", "repeat": false}) != "":
		return "cutting thatch: %s" % Work.check(w, defs, pc, "cut_thatch").why
	if Tools.held(defs, pc) != "stone_sickle":
		return "starting the work took up the stone sickle (%s)" % Tools.held(defs, pc)
	if absf(Work.aided(defs, pc, defs.get_def("processes", "cut_thatch"), "labour_mult") - 0.75) > 1e-6:
		return "a stone sickle: three quarters of the time"
	_give(w, pc.inventory, "knife", 1)
	if Tools.used(defs, pc, defs.get_def("processes", "cut_thatch")) != "knife":
		return "a knife (0.67) beats a stone sickle (0.75) at the reeds"
	_give(w, pc.inventory, "sickle", 1)
	if Tools.used(defs, pc, defs.get_def("processes", "cut_thatch")) != "sickle" or absf(Work.aided(defs, pc, defs.get_def("processes", "cut_thatch"), "labour_mult") - 0.5) > 1e-6:
		return "an iron sickle (0.5) beats both"
	# A hoe at the field: x0.6; nothing for it: x1
	var tend: Dictionary = defs.get_def("processes", "tend_field")
	if absf(Work.aided(defs, pc, tend, "labour_mult") - 0.6) > 1e-6:
		return "a hoe tends a field in 60% of the time"
	_drop(w, pc.inventory, "hoe")
	if Work.aided(defs, pc, tend, "labour_mult") != 1.0:
		return "no hoe, no help"
	pc.action = null
	return _problems(w)


## 1.5: a hoe taken up out of the granary, every other store at home full: the hammer held till then
## stays in the pack (it went into the granary, which takes field tools only); with room, it is put by.
func a_tool_nowhere_takes_stays_in_the_pack() -> String:
	for full in [true, false]:
		var w := _world()
		var e = _who(w, "Orrin")
		var home := Places.home_area(w, e)
		var others: Array = Places.stores(w, defs, home).duplicate()
		var granary: Dictionary = w.add_structure(defs, "granary", home.position + Vector2i(1, 1))
		_give(w, granary.storage, "stone_hoe", 1)
		for s in others:
			_drop(w, s.storage, "stone_hammer")
			if full:
				for item in defs.ids("items"):
					if s.storage.size() < int(defs.get_def("structures", s.type).storage.slots) and item != "stone_hammer" and Places.accepts(defs, s, item):
						_give(w, s.storage, item, 1)
		_give(w, e.inventory, "stone_hammer", 1)
		e.ai[Tools.SLOT] = "stone_hammer"
		Tools._swap(w, defs, e, granary, "stone_hoe")
		if Inventory.count(e.inventory, "stone_hoe") != 1 or Tools.held(defs, e) != "stone_hoe":
			return "the hoe is taken up"
		if Inventory.count(granary.storage, "stone_hammer") != 0:
			return "a granary takes no hammer"
		if Inventory.count(e.inventory, "stone_hammer") != (1 if full else 0):
			return "the hammer %s" % ("stays in the pack" if full else "goes into a store with room")
	return ""


func the_slot_saves() -> String:
	var w := _world()
	var pc := w.pc_entity()
	for it in ["hoe", "stone_pickaxe"]:
		_give(w, pc.inventory, it, 1)
	Commands.apply(w, defs, {"type": "equip_tool", "item": "stone_pickaxe"})
	var d1 := Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(d1, defs)
	if r.world == null:
		return str(r.error)
	var w2: World = r.world
	var d2 := Codec.to_dict(w2, defs, "t")
	d1.erase("saved_at_utc")
	d2.erase("saved_at_utc")
	if Codec.to_json(d1) != Codec.to_json(d2):
		return "saves and loads the same"
	if Tools.held(defs, w2.pc_entity()) != "stone_pickaxe":
		return "the tool held comes back"
	if _events(w2, "tools_came").size() != 0 or Inventory.count(Places.stock(w2, defs, Places.area(w2, "brackenford")), "stone_pickaxe") != 0:
		return "a new world's smith isn't handed a second pickaxe on load"
	return _problems(w2)


## The abstract tiers' fetch: the best free tool from a store at home, the one held put back; a
## tool someone holds isn't free.
func villagers_fetch_from_the_store() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	var home := Places.area(w, "brackenford")
	var store = Places.store(w, defs, bree, home)
	var tend: Dictionary = defs.get_def("processes", "tend_field")
	_give(w, store.storage, "stone_hoe", 1)
	if not Tools.fetch(w, defs, bree, tend) or Inventory.count(bree.inventory, "stone_hoe") != 1 or Tools.held(defs, bree) != "stone_hoe":
		return "Bree takes the stone hoe for the field: %s" % [bree.inventory]
	if Inventory.count(Places.stock(w, defs, home), "stone_hoe") != 0:
		return "it left the store"
	_give(w, store.storage, "hoe", 1)
	if not Tools.fetch(w, defs, bree, tend) or Tools.held(defs, bree) != "hoe" or Inventory.count(bree.inventory, "stone_hoe") != 0:
		return "an iron hoe in the store: she takes it and puts the stone one back: %s" % [bree.inventory]
	if Inventory.count(Places.stock(w, defs, home), "stone_hoe") != 1:
		return "the stone one is back in a store at home"
	if Tools.fetch(w, defs, bree, tend):
		return "nothing better is free: no fetch"
	if not Tools.fetch(w, defs, orrin, tend) or Tools.held(defs, orrin) != "stone_hoe":
		return "Orrin takes the free stone hoe (Bree holds the iron one): %s" % [orrin.inventory]
	if Inventory.count(orrin.inventory, "pickaxe") != 0 or Inventory.count(Places.stock(w, defs, home), "pickaxe") != 1:
		return "Orrin's pickaxe went back to the store when he took up the hoe"
	if Tools.fetch(w, defs, orrin, tend):
		return "the household's hoes are all held now"
	# an axe used as a weapon stays in hand
	_give(w, orrin.inventory, "axe", 1)
	orrin.stance = {"intent": "aggressive", "method": "melee"}
	Commands.apply(w, defs, {"type": "equip_tool", "item": "axe", "who": orrin.id})
	_give(w, store.storage, "sickle", 1)
	Tools.fetch(w, defs, orrin, defs.get_def("processes", "harvest"))
	if Inventory.count(orrin.inventory, "axe") != 1:
		return "the axe in his hand isn't put in the store for a sickle"
	if Tools.fetch(w, defs, w.pc_entity(), tend):
		return "the player isn't moved about by it"
	return _problems(w)


## The bubble: a villager about to work walks to the store for a tool that speeds it, takes it
## there, and works with it.
func the_bubble_walks_for_a_tool() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	var home := Places.area(w, "brackenford")
	var store = Places.store(w, defs, bree, home)
	_give(w, store.storage, "stone_sickle", 1)
	var reeds := _tile_by(w, Vector2i(store.pos[0], store.pos[1]), "reeds", false)
	if reeds.x < 0 or (Vector2(reeds) - Vector2(store.pos[0], store.pos[1])).length() > Tools.FETCH_REACH:
		return "reeds near Brackenford's store: %s" % reeds
	bree.pos = reeds
	bree.action = null
	AI._do(w, defs, bree, {"type": "work", "process": "cut_thatch", "repeat": false})
	if bree.action == null or String(bree.action.type) != "walk" or not bree.ai.has("tool_fetch"):
		return "she sets off for the store first: %s" % [bree.action]
	bree.pos = Places.beside(w, defs, store, bree.pos)
	bree.action = null
	if Tools.fetch_step(w, defs, bree, "cut_thatch"):
		return "beside the store she takes it at once and goes on"
	if Tools.held(defs, bree) != "stone_sickle" or Inventory.count(store.storage, "stone_sickle") != 0:
		return "she holds the stone sickle: %s" % [bree.inventory]
	bree.pos = reeds
	AI._do(w, defs, bree, {"type": "work", "process": "cut_thatch", "repeat": false})
	if bree.action == null or String(bree.action.type) != "work":
		return "with it, she works: %s" % [bree.action]
	# a needed tool from any distance: the axe for felling, from the store, before the woods
	_give(w, store.storage, "stone_axe", 1)
	var woods := _tile_by(w, Vector2i(store.pos[0], store.pos[1]) + Vector2i(30, 0), "forest", false)
	bree.pos = woods
	bree.action = null
	if not Tools.fetch_step(w, defs, bree, "fell_timber"):
		return "a needed tool is fetched from further"
	return _problems(w)


## A household whose smith has no pickaxe (and no iron to forge one) makes a stone one; its want
## is on the chore board meanwhile.
func a_household_makes_a_stone_pickaxe() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var home := Places.area(w, "brackenford")
	var store = Places.store(w, defs, orrin, home)
	_drop(w, orrin.inventory, "pickaxe")
	_drop(w, store.storage, "iron")
	var pri: Dictionary = Priorities.of(w, defs, orrin)
	# (1.2: a missing want names the family by its head, steel since steel came; any pickaxe meets it)
	if not pri.has("tools") or String(Tools.family_of(defs, String(pri.tools.tool)).get("id", "")) != String(Tools.family_of(defs, "pickaxe").id) or String(pri.tools.kind) != "missing":
		return "Brackenford wants a pickaxe: %s" % [pri.get("tools")]
	var board: Array = ChoreList.wants(w, defs, "brackenford")
	var row: Array = board.filter(func(c): return String(c.id) == "want:tools")
	if row.is_empty() or not String(row[0].text).contains("pickaxe") or not String(row[0].text).contains("stone"):
		return "the chore board says so: %s" % [board.map(func(c): return c.text)]
	if Tools.job(w, defs, orrin, home, store, "need") != "make_stone_pickaxe":
		return "no iron: Orrin makes a stone one (%s)" % Tools.job(w, defs, orrin, home, store, "need")
	if ChoreList._can_want(w, defs, orrin, "tools") != "":
		return "Orrin could see to it: %s" % ChoreList._can_want(w, defs, orrin, "tools")
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 3)
	if _held_in_household(w, "brackenford", ["stone_pickaxe", "pickaxe"]) < 1:
		return "after three days the household has a pickaxe: %s" % [_events(w, "made").map(func(ev): return ev.data.get("process"))]
	if not _made(w, null, "make_stone_pickaxe"):
		return "made in the day step"
	if _held_in_household(w, "brackenford", ["stone_pickaxe"]) != 1:
		return "one, not one a day"
	return _problems(w)


## A household with only a stone pickaxe, a forge, iron and a smith: the iron one is forged
## (above the household's iron gear), and the stone one goes back to the store.
func a_smith_forges_iron_for_stone() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var home := Places.area(w, "brackenford")
	var store = Places.store(w, defs, orrin, home)
	_drop(w, orrin.inventory, "pickaxe")
	_give(w, orrin.inventory, "stone_pickaxe", 1)
	_give(w, orrin.inventory, "axe", 1)   # (the household's axe made already)
	_give(w, store.storage, "dried_berries", 200)   # (1.2, food first: under six days of food a head the day step forges only a tool the work can't be done without, and an iron pickaxe for a stone one waits; Brackenford starts on four or five)
	if Tools.job(w, defs, orrin, home, store, "upgrade") != "forge_pickaxe":
		return "with iron and the forge: an iron pickaxe for the stone (%s)" % Tools.job(w, defs, orrin, home, store, "upgrade")
	if Tools.job(w, defs, _who(w, "Bree"), home, store, "upgrade") != "":
		return "Bree, untaught, can't forge it"
	Skip.begin(w, defs)
	for day in 6:
		Chronicle.run_days(w, defs, 1)
		if _made(w, orrin, "forge_pickaxe"):
			break
	if not _made(w, orrin, "forge_pickaxe"):
		return "Orrin forges the pickaxe within six days: %s" % [_events(w, "made").filter(func(ev): return orrin.id in ev.who).map(func(ev): return ev.data.get("process"))]
	if _held_in_household(w, "brackenford", ["pickaxe"]) < 1:   # (a forge town's trader may sell them another)
		return "the household holds the iron pickaxe: %d (made %s; ledger %d)" % [_held_in_household(w, "brackenford", ["pickaxe"]), _events(w, "made").filter(func(ev): return String(ev.data.get("process", "")).begins_with("forge") or String(ev.data.get("process", "")).begins_with("make_")).map(func(ev): return [ev.who, ev.data.process]), int(w.ledger.get("pickaxe", 0))]
	if Tools.job(w, defs, orrin, home, store, "upgrade") == "forge_pickaxe":
		return "one is enough"
	return _problems(w)


## The hourly tier: a household's stone tool made an hour at a time and put in the store; a
## miner fetches the pickaxe from the store for an hour at the outcrop.
func the_hourly_tier_makes_and_fetches() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	var orrin = _who(w, "Orrin")
	var home := Places.area(w, "brackenford")
	var store = Places.store(w, defs, bree, home)
	_give(w, store.storage, "stone", 4)
	_give(w, store.storage, "poles", 4)
	bree.pos = Places.beside(w, defs, store, Vector2i(store.pos[0], store.pos[1]))
	var before := _held_in_household(w, "brackenford", ["stone_hoe", "stone_sickle", "stone_axe"])
	for h in 4:
		Tiers._smith_hour(w, defs, bree, home, true)
	var after := _held_in_household(w, "brackenford", ["stone_hoe", "stone_sickle", "stone_axe"])
	if after <= before:
		return "Bree makes the household's stone tools an hour at a time: %s" % [_events(w, "made").filter(func(ev): return bree.id in ev.who).map(func(ev): return ev.data.get("process"))]
	if Tools.spares(defs, bree).size() > 0:
		return "what she made went into the store: %s" % [bree.inventory]
	# Orrin's pickaxe in the store: an hour's mining fetches it
	Inventory.move(orrin.inventory, store.storage, "pickaxe", 1)
	var ore := _tile_by(w, Vector2i(store.pos[0], store.pos[1]), "ore", false, 300)
	Tiers._work_hour(w, defs, orrin, "mine_ore", ore)
	Tiers._work_hour(w, defs, orrin, "mine_ore", ore)
	if Inventory.count(orrin.inventory, "pickaxe") != 1 or Tools.held(defs, orrin) != "pickaxe":
		return "he took the pickaxe from the store: %s" % [orrin.inventory]
	if Inventory.count(orrin.inventory, "iron_ore") < 1:
		return "and mined: %s" % [orrin.inventory]
	return _problems(w)


## The bubble: with the player at Brackenford, its household sees to its tool wants (a stone hoe,
## a stone sickle) within two days, and they end up in the store.
func the_bubble_makes_its_tools() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var bree = _who(w, "Bree")
	var home := Places.area(w, "brackenford")
	var store = Places.store(w, defs, bree, home)
	pc.pos = Places.free_beside(w, Rect2i(Vector2i(205, 122), Vector2i.ONE), Vector2i(207, 121))
	_give(w, store.storage, "stone", 6)
	_give(w, store.storage, "poles", 6)
	var made := false
	for h in 48:
		Sim.run(w, defs, Clock.HOUR)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		if w.events.any(func(ev): return ev.kind == "made" and String(ev.data.get("process", "")) in ["make_stone_hoe", "make_stone_sickle", "make_stone_axe"]):
			made = true
		if made and _held_in_household(w, "brackenford", ["stone_hoe", "stone_sickle"]) >= 1:
			break
	if not made:
		return "a stone tool made in the bubble within two days (goals %s)" % [Priorities.members(w, "brackenford").map(func(o): return String(o.ai.get("goal", "")))]
	return _problems(w)


## The day step and its tools: Orrin practises smithing by mining while he has a pickaxe; an iron
## one brings twice the ore of a stone one in the same hours.
func the_day_step_keeps_mining() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var supply := {"mine_ore": 1000}
	var into := []
	Chronicle._work(w, defs, orrin, "mine_ore", 8.0, into, 99, supply, {})
	var iron_ore := Inventory.count(into, "iron_ore")
	_drop(w, orrin.inventory, "pickaxe")
	_give(w, orrin.inventory, "stone_pickaxe", 1)
	var into2 := []
	Chronicle._work(w, defs, orrin, "mine_ore", 8.0, into2, 99, supply, {})
	var stone_ore := Inventory.count(into2, "iron_ore")
	if iron_ore < 4 or float(iron_ore) < 1.6 * float(stone_ore):
		return "eight hours: %d ore with iron, %d with stone" % [iron_ore, stone_ore]
	_drop(w, orrin.inventory, "stone_pickaxe")
	var into3 := []
	if Chronicle._work(w, defs, orrin, "mine_ore", 8.0, into3, 99, supply, {}) > 0.0 or not into3.is_empty():
		return "no pickaxe anywhere: no mining"
	for st in into:
		w.ledger_change(String(st.item), -int(st.qty))
	for st in into2:
		w.ledger_change(String(st.item), -int(st.qty))
	# A skipped week: his practice (smithing) mines with the pickaxe
	_give(w, orrin.inventory, "pickaxe", 1)
	orrin.ai["focus"] = "smithing"
	orrin.ai.erase("aim")
	Skip.begin(w, defs)
	Chronicle.run_days(w, defs, 7)
	if not _made(w, orrin, "mine_ore") and not w.events.any(func(ev): return ev.kind == "made" and orrin.id in ev.who):
		return "a week skipped: Orrin mined"
	return _problems(w)


func old_saves_get_a_stone_pickaxe_once() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var files: Array = []
	for f in DirAccess.get_files_at(fixtures):
		if f.ends_with(".json"):
			files.append(f)
	files.sort()
	var given := 0
	for f in files:
		var r := Store.read_world_file(fixtures.path_join(f), defs)
		if r.world == null:
			return "%s: %s" % [f, r.error]
		var w: World = r.world
		var p := _problems(w)
		if p != "":
			return "%s: %s" % [f, p]
		for pl in w.map.places:
			var hid := String(pl.id)
			var people: Array = Priorities.members(w, hid)
			if people.is_empty():
				continue
			var smithy: bool = Smithing.forge_at(w, defs, Places.area(w, hid)) != null or people.any(func(o): return o.id != w.pc and Work.knows_skill(defs, o, "smithing"))
			if smithy and _held_in_household(w, hid, ["stone_pickaxe", "pickaxe"]) < 1:
				return "%s: %s's smith has a pickaxe after loading" % [f, hid]
		var n := int(w.ledger.get("stone_pickaxe", 0))
		given += 1 if not _events(w, "tools_came").is_empty() else 0
		var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
		if r2.world == null:
			return "%s reloaded: %s" % [f, r2.error]
		var w2: World = r2.world
		if int(w2.ledger.get("stone_pickaxe", 0)) != n:
			return "%s: given once (%d then %d)" % [f, n, int(w2.ledger.get("stone_pickaxe", 0))]
		Sim.run(w2, defs, Clock.HOUR)
		p = _problems(w2)
		if p != "":
			return "%s, an hour on: %s" % [f, p]
	if given == 0:
		return "no fixture had a smith to give a pickaxe to"
	return ""
