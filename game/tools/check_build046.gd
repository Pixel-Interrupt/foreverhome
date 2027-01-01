extends SceneTree
## 0.46 "building": raising a building to its better kind where it stands (systems/upgrades.gd),
## and the forge's plan learned rather than known from birth (systems/plans.gd LATER_GATED).
## tests/test_build046.py runs it.
##   godot --headless --path game --script res://tools/check_build046.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const Gods := preload("res://sim/systems/gods.gd")
const GODS_OFF := ["villagers_raise_their_own_when_they_do_well", "a_villager_lays_it_out_live"]
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Building := preload("res://sim/systems/building.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Prosperity := preload("res://sim/systems/prosperity.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Graves := preload("res://sim/systems/graves.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Smithing := preload("res://sim/systems/smithing.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")

const EXPORT_6132 := "user://playtest/ex046/foreverhome-2026-11-19-day6132.json"
const HUT_AT := Vector2i(46, 124)

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in [
			# 1. raising a building to its better kind
			"the_pairs_are_in_the_data", "an_upgrade_costs_the_new_less_what_the_old_gives",
			"a_hut_is_raised_to_a_stone_house_where_it_stands", "the_old_one_works_while_it_is_raised",
			"everything_on_it_carries_over", "it_wants_the_plan_and_the_skill", "not_someone_elses",
			"a_lean_to_grows_into_a_hut", "a_marker_becomes_a_headstone", "nothing_takes_it_away_mid_raise",
			"giving_it_up_gives_back_the_materials", "a_raise_survives_a_reload",
			"villagers_raise_their_own_when_they_do_well", "a_villager_lays_it_out_live", "not_when_short_or_lately", "not_at_the_players_home",
			"the_day_step_raises_too", "a_building_has_its_iron_before_axes", "playtest_world_raises_nothing_at_once",
			# 2. the forge is learned
			"no_forge_at_birth", "which_buildings_are_known_at_the_start", "the_smith_knows_and_teaches_it",
			"a_written_forge_plan", "studying_brackenfords_forge", "old_worlds_keep_their_forge",
			"playtest_world_keeps_its_forge_people"]:
		var args := OS.get_cmdline_user_args()
		if args.has("--only") and not name in args:
			continue
		# 0.81: a household that follows a god raises its shrine before its hut (one building at a time:
		# Priorities' building want), so the raises lived out here are measured with the gods off
		Gods.off = name in GODS_OFF
		var msg: String = call(name)
		Gods.off = false
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

func _world(day := 3, hour := 10) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}
	w.time = day * Clock.DAY + hour * Clock.HOUR
	w.far = {}
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _at(w: World, type: String, at: Vector2i) -> Dictionary:
	for s in w.structures:
		if String(s.type) == type and int(s.pos[0]) == at.x and int(s.pos[1]) == at.y:
			return s
	return {}


func _by_id(w: World, id: int):
	return Upgrades.structure(w, id)


## The player able to raise a hut: the stone house's plan, the construction for it.
func _mason(w: World):
	var pc = w.pc_entity()
	pc.skills["construction"] = 12.0
	Plans.learn(w, defs, pc, "stone_house", "taught")
	return pc


## Materials into the pack, through the ledger.
func _give(w: World, e, need: Dictionary) -> void:
	for item in need:
		Inventory.add(e.inventory, String(item), int(need[item]))
		w.ledger_change(String(item), int(need[item]))


## Delivers and works a plan through to the end (as the player would beside it).
func _finish(w: World, e, pl: Dictionary) -> bool:
	_give(w, e, Building.missing(defs, pl))
	Building.deliver(w, defs, e, pl)
	if not Building.missing(defs, pl).is_empty():
		return false
	return Building.add_labour(w, defs, e, pl, int(Building.hours_left(defs, pl) * Clock.HOUR / maxf(0.05, preload("res://sim/systems/needs.gd").capacity(defs, e))) + 60)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _save_text(w: World) -> String:
	var d := Codec.to_dict(w, defs, "0.46.0")
	d.erase("saved_at_utc")
	return JSON.stringify(d)


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "0.46.0"))), defs)
	var nw = r.world
	nw._defs = defs
	return nw


func _export() -> World:
	if not FileAccess.file_exists(EXPORT_6132):
		return null
	var r := Store.read_world_file(EXPORT_6132, defs)
	var w = r.world
	if w != null:
		w._defs = defs
	return w


## Open ground near the homestead's east edge for a `type` with a clear tile round it.
func _open_spot(w: World, type: String) -> Vector2i:
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(118, 140):
		for x in range(62, 80):
			var ok := true
			for dy in range(-1, int(fp[1]) + 2):
				for dx in range(-1, int(fp[0]) + 2):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null or Building.plan_at(w, defs, p) != null:
						ok = false
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## Brackenford made prosperous (coin in its store until its band is `band`) and well fed.
func _prosper(w: World, band := 3) -> void:
	var area := Places.area(w, "brackenford")
	var store = Places.store(w, defs, _who(w, "Orrin"), area)
	var Livestock = load("res://sim/systems/livestock.gd")
	var nest: String = Livestock.nest_wanted(w, defs, "brackenford", area)
	if nest != "":   # (its hens' nest: a want that comes before raising anything)
		var at: Vector2i = Livestock.nest_site(w, defs, area, nest)
		if at.x >= 0:
			w.add_structure(defs, nest, at, 0.0)
	Inventory.add(store.storage, "dried_berries", 400)
	w.ledger_change("dried_berries", 400)
	for i in 60:
		if int(Prosperity.of(w, defs, "brackenford").band) >= band:
			return
		Inventory.add(store.storage, "coin", 100)
		w.ledger_change("coin", 100)
		w.time += Clock.HOUR   # (Prosperity is weighed once an hour)


# --- 1. raising a building to its better kind ----------------------------------------------------

func the_pairs_are_in_the_data() -> String:
	var want := {"hut": "stone_house", "lean_to": "hut", "storehouse": "stone_storehouse", "granary": "stone_granary", "grave_marker": "headstone",
			"timber_bridge": "stone_bridge",   # (0.57: a bridge raised to stone, span and all)
			"watchtower": "stone_watchtower",   # (0.72: the timber watchtower raised to stone where it stands)
			"palisade": "stone_wall", "palisade_ns": "stone_wall_ns",   # (0.77: a palisade raised to a stone wall, each way it runs)
			"palisade_post": "stone_turret",   # (1.5, wall_end_caps: a lookout raised to a turret, as its wall is)
			"god_sticks": "god_shrine", "god_shrine": "god_temple",   # (0.81: a god's sticks raised to a shrine, then a temple)
			"wooden_gate": "stone_gate",   # (1.6, villagers_do_more: a plank gate raised to stone, as the wall about it)
			"stone_storehouse": "warehouse"}   # (1.3, warehouse_upgrade: the stone storehouse built up into the traders' warehouse)
	for k in want:
		if Upgrades.target(defs, k) != want[k]:
			return "%s should be raised to a %s (got %s)" % [k, want[k], Upgrades.target(defs, k)]
	for id in Upgrades.raisable(defs):
		if not want.has(id):
			return "an unexpected pair: %s -> %s" % [id, Upgrades.target(defs, id)]
	return ""


func an_upgrade_costs_the_new_less_what_the_old_gives() -> String:
	var hut := Upgrades.inputs(defs, "hut", "stone_house")
	if hut != {"stone": 30, "poles": 2}:
		return "a hut to a stone house: 30 stone and 2 poles (the hut's 10 poles and 15 thatch go in), got %s" % hut
	if absf(Upgrades.labour_hours(defs, "hut", "stone_house") - 60.0) > 0.01:
		return "a hut to a stone house: 90 h less half the hut's 60 = 60 h, got %.1f" % Upgrades.labour_hours(defs, "hut", "stone_house")
	var lean := Upgrades.inputs(defs, "lean_to", "hut")
	if lean != {"poles": 17, "thatch": 25}:
		return "a lean-to to a hut: 17 poles and 25 thatch, got %s" % lean
	if Upgrades.inputs(defs, "storehouse", "stone_storehouse") != {"stone": 40}:
		return "a storehouse to stone: the stone alone, got %s" % Upgrades.inputs(defs, "storehouse", "stone_storehouse")
	if Upgrades.inputs(defs, "grave_marker", "headstone") != {"stone": 2}:
		return "a marker to a headstone: 2 stone, got %s" % Upgrades.inputs(defs, "grave_marker", "headstone")
	for from in Upgrades.raisable(defs):
		var to := Upgrades.target(defs, from)
		var new_total := 0
		for inp in defs.get_def("structures", to).build.inputs:
			new_total += int(inp.qty)
		var up_total := 0
		var up := Upgrades.inputs(defs, from, to)
		for k in up:
			up_total += int(up[k])
		if up_total > new_total or Upgrades.labour_hours(defs, from, to) > float(defs.get_def("structures", to).build.labour_hours) + 0.01:
			return "raising a %s is never more than building a %s fresh" % [from, to]
		if Upgrades.labour_hours(defs, from, to) < float(defs.get_def("structures", to).build.labour_hours) * Upgrades.MIN_SHARE - 0.01:
			return "nor less than a quarter of its work"
	return ""


func a_hut_is_raised_to_a_stone_house_where_it_stands() -> String:
	var w := _world()
	var pc = _mason(w)
	var hut = _at(w, "hut", HUT_AT)
	var hid := int(hut.id)
	var n_structures := w.structures.size()
	var why := Commands.apply(w, defs, {"type": "upgrade", "structure": hid})
	if why != "":
		return "the upgrade should be laid: %s" % why
	var pl = Upgrades.plan_on(w, hid)
	if pl == null or String(pl.type) != "stone_house" or String(pl.from) != "hut" or Vector2i(pl.pos[0], pl.pos[1]) != HUT_AT:
		return "a stone house plan on the hut's own tile, from a hut: %s" % [pl]
	if Building.missing(defs, pl) != {"stone": 30, "poles": 2} or absf(Building.hours_left(defs, pl) - 60.0) > 0.01:
		return "it wants 30 stone, 2 poles, 60 h: %s, %.1f h" % [Building.missing(defs, pl), Building.hours_left(defs, pl)]
	if Commands.apply(w, defs, {"type": "upgrade", "structure": hid}) == "":
		return "a second raise over the same hut should be refused"
	if not _finish(w, pc, pl):
		return "the work should finish it"
	var s = _by_id(w, hid)
	if s == null or String(s.type) != "stone_house" or Vector2i(s.pos[0], s.pos[1]) != HUT_AT:
		return "the hut (same id) should be a stone house where it stood: %s" % [s]
	if w.structures.size() != n_structures or not _at(w, "hut", HUT_AT).is_empty():
		return "no second building: the hut became the stone house"
	if not w.plans.is_empty():
		return "the plan should be gone"
	var built: Array = w.events.filter(func(ev): return ev.kind == "built" and String(ev.data.get("from", "")) == "hut")
	if built.size() != 1 or not w.events.any(func(ev): return ev.kind == "built"):
		return "one 'built' from a hut, in the history"
	return _problems(w)


func the_old_one_works_while_it_is_raised() -> String:
	var w := _world()
	var pc = _mason(w)
	var hut = _at(w, "hut", HUT_AT)
	var area := Places.area(w, "homestead")
	if Commands.apply(w, defs, {"type": "upgrade", "structure": int(hut.id)}) != "":
		return "laid"
	if _at(w, "hut", HUT_AT).is_empty():
		return "the hut should stand while the stone house is raised"
	if not Places.stores(w, defs, area).has(hut):
		return "its store should still be a home store"
	var bed := Places.free_bed(w, defs, area)
	if bed.x >= 0 and not Rect2i(HUT_AT, Vector2i(3, 3)).has_point(bed):
		return "its beds should still be beds (a free one at %s)" % bed
	if not Places.fires_in_use(w, defs, area).has(hut) and not Places.fires_in_use(w, defs, area).is_empty():
		return "its hearth should still be a home fire"
	# A day of village life with the plan standing: no harm comes of it.
	for h in 24:
		Sim.run(w, defs, Clock.HOUR)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
	if _at(w, "hut", HUT_AT).is_empty() and _by_id(w, int(hut.id)) == null:
		return "the hut went"
	return _problems(w)


func everything_on_it_carries_over() -> String:
	var w := _world()
	var pc = _mason(w)
	var hut = _at(w, "hut", HUT_AT)
	var hid := int(hut.id)
	Inventory.add(hut.storage, "stone", 3)
	w.ledger_change("stone", 3)
	hut["fuel"] = 7.5
	hut["guests"] = 1
	hut["keep_until"] = w.time + Clock.DAY
	var sleepers := {}
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.bed != null and Rect2i(HUT_AT, Vector2i(3, 3)).has_point(o.bed):
			sleepers[o.id] = o.bed
	if sleepers.is_empty():
		return "someone should sleep in the hut"
	var stacks: Array = hut.storage.duplicate(true)
	if Commands.apply(w, defs, {"type": "upgrade", "structure": hid}) != "" or not _finish(w, pc, Upgrades.plan_on(w, hid)):
		return "raised"
	var s = _by_id(w, hid)
	for st in stacks:
		if Inventory.count(s.storage, String(st.item)) != int(st.qty):
			return "the store should carry over (%s)" % st.item
	if absf(float(s.fuel) - 7.5) > 0.001:
		return "the hearth's fuel should carry over (%.2f)" % float(s.fuel)
	if int(s.get("guests", 0)) != 1 or int(s.get("keep_until", 0)) == 0:
		return "its settings and Keep's spell should carry over: %s" % [s]
	for id in sleepers:
		if w.entities[id].bed != sleepers[id] or w.structure_at(sleepers[id]) != s:
			return "%s should still sleep in it" % w.entities[id].name
	if int(s.get("raised", -1)) != w.time:
		return "when it was raised is noted"
	var free := Places.free_bed(w, defs, Places.area(w, "homestead"))
	if not Rect2i(HUT_AT, Vector2i(3, 3)).has_point(free):
		return "a stone house sleeps six: it should have a bed free now (%s)" % free
	return _problems(w)


func it_wants_the_plan_and_the_skill() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hut = _at(w, "hut", HUT_AT)
	var why := Upgrades.refusal(w, defs, pc, hut)
	if not why.contains("don't know"):
		return "without the stone house's plan: refused, saying so (got '%s')" % why
	Plans.learn(w, defs, pc, "stone_house", "taught")
	pc.skills["construction"] = 3.0
	why = Upgrades.refusal(w, defs, pc, hut)
	if not why.contains("construction"):
		return "without the skill: refused, saying so (got '%s')" % why
	pc.skills["construction"] = 10.0
	if Upgrades.refusal(w, defs, pc, hut) != "":
		return "with both it can be raised: %s" % Upgrades.refusal(w, defs, pc, hut)
	var fire = null
	for s in w.structures:
		if String(s.type) == "campfire":
			fire = s
	if fire != null and Upgrades.refusal(w, defs, pc, fire) == "":
		return "a campfire has nothing better to be"
	return ""


func not_someone_elses() -> String:
	var w := _world()
	var pc = _mason(w)
	var theirs = _at(w, "hut", Vector2i(197, 116))
	var why := Upgrades.refusal(w, defs, pc, theirs)
	if why == "" or not why.contains("Brackenford"):
		return "a Brackenford hut isn't the player's to rebuild (got '%s')" % why
	# A lean-to someone of another home sleeps in.
	var at := _open_spot(w, "lean_to")
	var lt: Dictionary = w.add_structure(defs, "lean_to", at, 2.0)
	var bree = _who(w, "Bree")
	bree.bed = at
	why = Upgrades.refusal(w, defs, pc, lt)
	if not why.contains("Bree"):
		return "where Bree sleeps is hers to rebuild (got '%s')" % why
	return ""


func a_lean_to_grows_into_a_hut() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.skills["construction"] = 4.0
	var at := _open_spot(w, "hut")
	var lt: Dictionary = w.add_structure(defs, "lean_to", at, 3.0)
	var lid := int(lt.id)
	pc.bed = at   # the player sleeps in it
	# Something standing on the ground a hut would want: refused.
	var post: Dictionary = w.add_structure(defs, "standing_torch", at + Vector2i(2, 2), 0.0)
	var why := Upgrades.refusal(w, defs, pc, lt)
	if not why.contains("ground"):
		return "a hut wants a 3x3: with a torch on it, refused (got '%s')" % why
	w.structures.erase(post)
	w.index_structures(defs)
	# A pile on the new ground goes into the hut's store.
	var pile: Dictionary = w.add_structure(defs, "pile", at + Vector2i(2, 1), 0.0)
	Inventory.add(pile.storage, "thatch", 4)
	w.ledger_change("thatch", 4)
	if Commands.apply(w, defs, {"type": "upgrade", "structure": lid}) != "":
		return "laid: %s" % Upgrades.refusal(w, defs, pc, lt)
	var pl = Upgrades.plan_on(w, lid)
	if Building.missing(defs, pl) != {"poles": 17, "thatch": 25}:
		return "17 poles and 25 thatch: %s" % Building.missing(defs, pl)
	if Building.placement_problem(w, defs, "campfire", at + Vector2i(2, 0)) == "":
		return "the hut's new ground is the plan's: nothing else can be planned there"
	if not _finish(w, pc, pl):
		return "finished"
	var s = _by_id(w, lid)
	if s == null or String(s.type) != "hut" or not s.has("storage") or absf(float(s.fuel) - 3.0) > 0.001:
		return "a hut now, with a store and the fire's fuel: %s" % [s]
	if Inventory.count(s.storage, "thatch") != 4 or w.structures.has(pile):
		return "the pile's thatch should be in the hut's store, and the pile gone"
	for dy in 3:
		for dx in 3:
			if w.structure_at(at + Vector2i(dx, dy)) != s:
				return "the hut stands on its whole 3x3"
	if pc.bed != at or w.structure_at(pc.bed) != s:
		return "the player still sleeps there"
	return _problems(w)


func a_marker_becomes_a_headstone() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open_spot(w, "grave_marker")
	var m: Dictionary = w.add_structure(defs, "grave_marker", at, 0.0)
	var hale = _who(w, "Hale")
	m["of"] = int(hale.id)
	pc.pos = at + Vector2i(1, 0)
	if Commands.apply(w, defs, {"type": "upgrade", "structure": int(m.id)}) != "":
		return "a marker can be raised by anyone (a headstone has no plan)"
	if Graves.pick_up_refusal(w, defs, pc, m) == "":
		return "a marker being raised can't be carried off"
	if not _finish(w, pc, Upgrades.plan_on(w, int(m.id))):
		return "finished"
	var s = _by_id(w, int(m.id))
	if s == null or String(s.type) != "headstone" or int(s.get("of", -1)) != int(hale.id):
		return "a headstone over the same grave (of %d): %s" % [int(hale.id), s]
	if w.homestead_history.any(func(ev): return ev.kind == "built" and String(ev.data.get("type", "")) == "headstone"):
		return "a stone isn't the history's (the burial was)"
	return _problems(w)


func nothing_takes_it_away_mid_raise() -> String:
	var w := _world()
	var pc = _mason(w)
	var at := _open_spot(w, "storehouse")
	Plans.learn(w, defs, pc, "stone_storehouse", "taught")
	var sh: Dictionary = w.add_structure(defs, "storehouse", at, 0.0)
	pc.pos = at + Vector2i(-1, 0)
	if Commands.apply(w, defs, {"type": "upgrade", "structure": int(sh.id)}) != "":
		return "a storehouse can be raised: %s" % Upgrades.refusal(w, defs, pc, sh)
	var why := Dismantle.refusal(w, defs, pc, sh)
	if why == "":
		return "it can't be taken down while it is being raised"
	return ""


func giving_it_up_gives_back_the_materials() -> String:
	var w := _world()
	var pc = _mason(w)
	var hut = _at(w, "hut", HUT_AT)
	Commands.apply(w, defs, {"type": "upgrade", "structure": int(hut.id)})
	var pl = Upgrades.plan_on(w, int(hut.id))
	_give(w, pc, {"stone": 10})
	Building.deliver(w, defs, pc, pl)
	var why := Building.cancel(w, defs, pc, int(pl.id))
	if why != "" or Inventory.count(pc.inventory, "stone") != 10:
		return "given up, the 10 stone come back (%s)" % why
	if _at(w, "hut", HUT_AT).is_empty():
		return "and the hut stands as it was"
	return _problems(w)


func a_raise_survives_a_reload() -> String:
	var w := _world()
	var pc = _mason(w)
	var hut = _at(w, "hut", HUT_AT)
	var hid := int(hut.id)
	Commands.apply(w, defs, {"type": "upgrade", "structure": hid})
	var pl = Upgrades.plan_on(w, hid)
	_give(w, pc, {"stone": 12})
	Building.deliver(w, defs, pc, pl)
	Building.add_labour(w, defs, pc, pl, 5 * Clock.HOUR)
	var w2 := _reload(w)
	var pl2 = Upgrades.plan_on(w2, hid)
	if pl2 == null or String(pl2.get("from", "")) != "hut" or Building.missing(defs, pl2) != Building.missing(defs, pl) or absf(Building.hours_left(defs, pl2) - Building.hours_left(defs, pl)) > 0.001:
		return "the plan reloads as it was: %s vs %s" % [pl2, pl]
	if _save_text(w2) != _save_text(w):
		return "a reload mid-raise saves the same"
	if not _finish(w2, w2.pc_entity(), pl2):
		return "finished after the reload"
	var w3 := _reload(w2)
	if _save_text(w3) != _save_text(w2):
		return "a raised building reloads the same (its keys in the codec's order)"
	if String(_by_id(w3, hid).type) != "stone_house" or int(_by_id(w3, hid).get("raised", -1)) < 0:
		return "and is a stone house, raised"
	return _problems(w3)


func villagers_raise_their_own_when_they_do_well() -> String:
	var w := _world(5, 9)
	var orrin = _who(w, "Orrin")
	orrin.skills["construction"] = 12.0
	_prosper(w)
	var band := int(Prosperity.of(w, defs, "brackenford").band)
	if band < Upgrades.BAND:
		return "Brackenford should be prosperous for the test (band %d)" % band
	var pri: Dictionary = Priorities.of(w, defs, orrin)
	if not pri.has("building") or not pri.building.has("on"):
		return "a prosperous Brackenford, Orrin knowing the stone house: a hut to raise is wanted (%s)" % [pri.keys()]
	var s = Upgrades.structure(w, int(pri.building.on))
	if s == null or String(s.type) != "hut" or String(pri.building.type) != "stone_house":
		return "a hut to a stone house: %s" % [pri.building]
	var words: Array = ChoreList.wants(w, defs, "brackenford").filter(func(c): return String(c.k) == "building")
	if words.is_empty() or not String(words[0].text).contains("hut raised to a stone house"):
		return "the chore board says so: %s" % [words]
	# The AI lays it out (the goal's own arm)...
	var why := Priorities.plan(w, defs, orrin, String(pri.building.type), int(pri.building.on))
	if why != "":
		return "Orrin lays the raise: %s" % why
	var pl = Upgrades.plan_on(w, int(s.id))
	if pl == null:
		return "a plan on the hut"
	# ...and with it standing it's the household's plan to supply and build, as any.
	Priorities._cache.clear()
	var pri2: Dictionary = Priorities.of(w, defs, orrin)
	if not pri2.has("plan") or int(pri2.plan.plan) != int(pl.id):
		return "the household supplies it (%s)" % [pri2.keys()]
	return _problems(w)


## Live (the bubble, and away in the hourly tier): someone who knows how lays the raise out
## through the AI's own `plan_build` goal.
func a_villager_lays_it_out_live() -> String:
	# 0.54: how a raise is laid out, not a village's ways (a hunting village builds no stone house):
	# the themes are off for it (as census_themes054 --off), and back after.
	var themes0 = defs.config.get("themes", {})
	defs.config.themes = {}
	var why := _a_villager_lays_it_out_live()
	defs.config.themes = themes0
	return why


func _a_villager_lays_it_out_live() -> String:
	for near in [true, false]:
		var w := _world(5, 8)
		for n in ["Orrin", "Bree", "Corwen"]:
			var o = _who(w, n)
			if o != null:
				o.skills["construction"] = 12.0
				# 0.54: a fighting aim drawn at the first think (0.54's draws moved: Orrin drew melee) wants
				# a training yard first (Buildings.want is before a raise); an aim that wants no building
				o.ai["aim"] = {"id": "master_craft", "skill": "construction", "since": w.time}
		_prosper(w)
		var pc = w.pc_entity()
		if near:
			pc.pos = Places.area(w, "brackenford").get_center() + Vector2i(0, 6)
		var laid := -1
		for h in 10:
			Sim.run(w, defs, Clock.HOUR)
			for id in defs.ids("needs"):
				pc.needs[id] = 100.0
			for pl in w.plans:
				if pl.has("from") and Places.area(w, "brackenford").has_point(Vector2i(pl.pos[0], pl.pos[1])):
					laid = h
			if laid >= 0:
				break
		if laid < 0:
			var orrin = _who(w, "Orrin")
			Priorities._cache.clear()
			print("  Orrin: goal %s, wants %s, building %s" % [orrin.ai.get("goal", ""), Priorities.of(w, defs, orrin).keys(), Priorities.of(w, defs, orrin).get("building", {})])
			return "%s: in ten hours of a prosperous day someone lays the raise (plans: %s)" % ["near" if near else "away", w.plans]
		print("  %s: the raise laid in hour %d" % ["in the bubble" if near else "away", laid + 1])
		var p := _problems(w)
		if p != "":
			return p
	return ""


func not_when_short_or_lately() -> String:
	var w := _world(5, 9)
	var orrin = _who(w, "Orrin")
	orrin.skills["construction"] = 12.0
	var home := Places.area(w, "brackenford")
	var people := Priorities.members(w, "brackenford")
	if int(Prosperity.of(w, defs, "brackenford").band) < Upgrades.BAND and not Upgrades.want(w, defs, "brackenford", home, people).is_empty():
		return "getting by, with a hut's roof all they expect: nothing to raise"
	_prosper(w)
	people = Priorities.members(w, "brackenford")
	if Upgrades.want(w, defs, "brackenford", home, people).is_empty():
		return "prosperous: a hut to raise"
	orrin.skills["construction"] = 4.0
	for o in people:
		o.skills["construction"] = minf(float(o.skills.get("construction", 0.0)), 4.0)
	if not Upgrades.want(w, defs, "brackenford", home, people).is_empty():
		return "nobody with the skill for a stone house: nothing to raise"
	orrin.skills["construction"] = 12.0
	_at(w, "hut", Vector2i(206, 113))["raised"] = w.time - Clock.DAY
	if not Upgrades.want(w, defs, "brackenford", home, people).is_empty():
		return "one raised yesterday: a while before the next"
	_at(w, "hut", Vector2i(206, 113))["raised"] = w.time - (Upgrades.REST_DAYS + 1) * Clock.DAY
	if Upgrades.want(w, defs, "brackenford", home, people).is_empty():
		return "and wanted again after REST_DAYS"
	# Short of food: no.
	for st in Places.stores(w, defs, home):
		for stack in st.storage.duplicate():
			if float(defs.get_def("items", stack.item).get("properties", {}).get("nutrition", 0.0)) > 0.0:
				w.ledger_change(String(stack.item), -int(stack.qty))
				st.storage.erase(stack)
	if not Upgrades.want(w, defs, "brackenford", home, people).is_empty():
		return "with the stores bare: nothing to raise"
	return ""


func not_at_the_players_home() -> String:
	var w := _world(5, 9)
	var hale = _who(w, "Hale")
	hale.skills["construction"] = 12.0
	Plans.learn(w, defs, hale, "stone_house", "taught")
	var store = Places.store(w, defs, hale, Places.area(w, "homestead"))
	for i in 40:
		Inventory.add(store.storage, "coin", 100)
		w.ledger_change("coin", 100)
	Inventory.add(store.storage, "dried_berries", 300)
	w.ledger_change("dried_berries", 300)
	w.time += Clock.HOUR
	var uw := Upgrades.want(w, defs, "homestead", Places.area(w, "homestead"), Priorities.members(w, "homestead"))
	if not uw.is_empty():
		return "the player's home is the player's to raise: %s" % [uw]
	return ""


func the_day_step_raises_too() -> String:
	# 0.54: how a raise is laid out, not a village's ways (a hunting village builds no stone house):
	# the themes are off for it (as census_themes054 --off), and back after.
	var themes0 = defs.config.get("themes", {})
	defs.config.themes = {}
	var why := _the_day_step_raises_too()
	defs.config.themes = themes0
	return why


## A prosperous village has other wants too (a smelter, a cellar), so about half raise a hut within 60 days
## (9 of 16 worlds, in 1.3.1 and 1.3.2 alike): a few worlds are tried, from different days of the year.
func _the_day_step_raises_too() -> String:
	var said := []
	for from: int in [5, 2, 10, 15, 16, 8]:
		var w := _world(from, 9)
		for n in ["Orrin", "Bree", "Corwen"]:
			var o = _who(w, n)
			if o != null:
				o.skills["construction"] = 12.0
		_prosper(w)
		Skip.begin(w, defs)
		for d in 60:
			Chronicle.day(w, defs)
			if w.structures.any(func(s): return String(s.type) == "stone_house" and s.has("raised")):   # (1.3.2: any village's)
				print("  a hut raised to a stone house on day %d of the skip (from day %d)" % [d + 1, from])
				return _problems(w)
		var why := _problems(w)
		if why != "":
			return why
		said.append(w.plans.map(func(p): return p.type))
	return "in 60 days a prosperous village raises a hut, in one world of six (plans: %s)" % [said]


## 1.5 (smelter_iron): a smelter at Brackenford waits for its two iron, and a bit of iron comes in every
## other day. Its smith leaves it for the building (they forged an axe of every bit, and the smelter stood
## unbuilt); hungry, or without a tool the work can't be done without, they don't.
func a_building_has_its_iron_before_axes() -> String:
	var w := _world(5, 9)
	_prosper(w)
	var area := Places.area(w, "brackenford")
	var orrin = _who(w, "Orrin")
	for st in Places.stock(w, defs, area) + orrin.inventory:
		if String(st.item) == "iron":
			w.ledger_change("iron", -int(st.qty))
			st.qty = 0
	for s in w.structures:
		if s.has("storage"):
			s.storage = s.storage.filter(func(st): return int(st.qty) > 0)
	orrin.inventory = orrin.inventory.filter(func(st): return int(st.qty) > 0)
	var at: Vector2i = Priorities.site_for(w, defs, area, "smelter")
	var why := Building.place(w, defs, "smelter", at, orrin.id)
	if why != "":
		return "the smelter wasn't laid out: " + why
	var pl: Dictionary = w.plans.back()
	for inp in defs.get_def("structures", "smelter").build.inputs:
		if String(inp.item) != "iron":
			pl.delivered[String(inp.item)] = int(inp.qty)
			w.ledger_change(String(inp.item), int(inp.qty))
	if int(Smithing.kept_for_plans(w, defs, area).get("iron", 0)) != 2:
		return "the smelter's iron isn't kept: %s" % [Smithing.kept_for_plans(w, defs, area)]
	var forge = Smithing.forge_at(w, defs, area)
	Skip.begin(w, defs)
	for d in 20:
		if d % 2 == 0:
			Inventory.add(forge.storage, "iron", 1)
			w.ledger_change("iron", 1)
		Chronicle.day(w, defs)
		if w.structures.any(func(s): return String(s.type) == "smelter"):
			print("  the smelter stood on day %d, with %d iron sent" % [d + 1, d / 2 + 1])
			return _problems(w) if d / 2 + 1 <= 2 else "a smelter of two iron stood after %d" % (d / 2 + 1)
	var made := w.events.filter(func(ev): return ev.kind == "made" and String(ev.data.get("process", "")).begins_with("forge")).map(func(ev): return ev.data.process)
	return "20 days, 10 iron, and no smelter (forged: %s; still wants %s)" % [made, w.plans.filter(func(p): return p.type == "smelter").map(func(p): return Building.missing(defs, p))]


func playtest_world_raises_nothing_at_once() -> String:
	var w := _export()
	if w == null:
		print("  (no export at %s: skipped)" % EXPORT_6132)
		return ""
	if not w.plans.is_empty():
		return "the export had no plans; loading makes none"
	var said := PackedStringArray()
	for p in w.map.places:
		var people := Priorities.members(w, String(p.id))
		if people.is_empty():
			continue
		var uw := Upgrades.want(w, defs, String(p.id), Places.area(w, String(p.id)), people)
		said.append("%s band %d: %s" % [p.id, int(Prosperity.of(w, defs, String(p.id)).band), "raise the %s" % Upgrades.structure(w, int(uw.on)).type if not uw.is_empty() else "nothing"])
	print("  the player's day 6132: " + "; ".join(said))
	return _problems(w)


# --- 2. the forge is learned ---------------------------------------------------------------------

func no_forge_at_birth() -> String:
	var w := _world()
	var pc = w.pc_entity()
	if Plans.knows(pc, "forge"):
		return "a new character doesn't know the forge"
	var at := _open_spot(w, "forge")
	var why := Commands.apply(w, defs, {"type": "place_plan", "structure": "forge", "x": at.x, "y": at.y})
	if why == "" or not why.contains("forge"):
		return "planning a forge without its plan is refused (got '%s')" % why
	Plans.learn(w, defs, pc, "forge", "taught")
	why = Commands.apply(w, defs, {"type": "place_plan", "structure": "forge", "x": at.x, "y": at.y})
	if why != "":
		return "with the plan (and construction %d) it can be: %s" % [int(pc.skills.get("construction", 0)), why]
	# A newcomer after a death starts without it too.
	var nc = preload("res://sim/systems/newcomer.gd").arrive(w, defs)
	if nc != null and Plans.knows(nc, "forge"):
		return "a newcomer doesn't know it"
	return ""


func which_buildings_are_known_at_the_start() -> String:
	var free := PackedStringArray()
	for id in defs.listed("structures"):
		var d: Dictionary = defs.get_def("structures", id)
		if d.has("build") and not Plans.needs_plan(defs, id):
			free.append(id)
	print("  known from the start: " + ", ".join(free))
	if "forge" in free:
		return "the forge is a learned plan now"
	for t in ["smokehouse", "workshop", "stone_house", "well", "storehouse"]:
		if t in free:
			return "%s should be a learned plan (as since 0.40)" % t
	return ""


func the_smith_knows_and_teaches_it() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	if not Plans.knows(orrin, "forge"):
		return "Orrin, Brackenford's smith, knows the forge (map plans)"
	var pc = w.pc_entity()
	if not "forge" in Plans.teachable(orrin, pc):
		return "and can teach it"
	if not Plans.lesson_tick(w, defs, orrin, pc, "forge", Plans.LESSON_HOURS):
		return "a lesson's hours teach it"
	if not Plans.knows(pc, "forge"):
		return "the player knows it after the lesson"
	return ""


func a_written_forge_plan() -> String:
	var w := _world()
	var pc = w.pc_entity()
	Inventory.add(pc.inventory, "written_plan_forge", 1)
	w.ledger_change("written_plan_forge", 1)
	var why := Commands.apply(w, defs, {"type": "read", "item": "written_plan_forge"})
	if why != "" or not Plans.knows(pc, "forge"):
		return "reading it teaches the forge: %s" % why
	var far: Dictionary = defs.config.far
	var carried := false
	for k in far.get("kinds", {}):
		for m in far.kinds[k].get("makes", []):
			if String(m.item) == "written_plan_forge":
				carried = true
	if not carried:
		return "a far place's traders carry one (the ironworks)"
	return _problems(w)


func studying_brackenfords_forge() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var forge = null
	for s in w.structures:
		if String(s.type) == "forge":
			forge = s
	if forge == null:
		return "Brackenford has a forge"
	pc.pos = Vector2i(int(forge.pos[0]) - 1, int(forge.pos[1]))
	pc.skills["construction"] = 1.0
	if Plans.study_refusal(w, defs, pc, forge) == "":
		return "too little construction to work it out by looking"
	pc.skills["construction"] = float(defs.get_def("structures", "forge").build.study_level)
	var why := Plans.begin_study(w, defs, pc, int(forge.id))
	if why != "":
		return "studied: %s" % why
	w.time = int(pc.ai.study.until)
	Plans.study_tick(w, defs, pc)
	if not Plans.knows(pc, "forge"):
		return "the study teaches it"
	return ""


func old_worlds_keep_their_forge() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hale = _who(w, "Hale")
	var bree = _who(w, "Bree")
	var corwen = _who(w, "Orrin")
	# As a world from before 0.46: no mark, nobody's plan.
	w.entities[w.homestead].ai.erase("plans_gated")
	for o in [pc, hale, corwen]:
		o.ai["plans"] = Plans.known(o).filter(func(t): return t != "forge")
	var at := _open_spot(w, "forge")
	w.add_structure(defs, "forge", at, 0.0)   # a forge stands at the homestead
	bree.skills["smithing"] = 2.0   # Bree was taught smithing
	var w2 := _reload(w)
	for n in ["Wren", "Hale", "Tamsin"]:
		var o = _who(w2, n)
		if o != null and not Plans.knows(o, "forge"):
			return "%s has a forge at home: keeps its plan" % n
	if not Plans.knows(_who(w2, "Bree"), "forge"):
		return "Bree knows smithing: keeps it"
	if not Plans.knows(_who(w2, "Orrin"), "forge"):
		return "Orrin has his forge at home (and the map's plan)"
	if not "forge" in w2.entities[w2.homestead].ai.get("plans_gated", []):
		return "done once: marked"
	# A second load changes nothing; someone taught smithing after doesn't get it for nothing.
	_who(w2, "Hale").ai["plans"] = []
	var w3 := _reload(w2)
	if Plans.knows(_who(w3, "Hale"), "forge"):
		return "only once: a later load gives nobody the plan"
	if _save_text(_reload(w3)) != _save_text(w3):
		return "reloads the same"
	return ""


func playtest_world_keeps_its_forge_people() -> String:
	var w := _export()
	if w == null:
		print("  (no export at %s: skipped)" % EXPORT_6132)
		return ""
	var pc = w.pc_entity()
	var knowers := 0
	var home_forge_people := 0
	var area := Places.area(w, "homestead")
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and Plans.knows(o, "forge"):
			knowers += 1
			if Places.home_area(w, o) == area:
				home_forge_people += 1
	var forges := w.structures.filter(func(s): return String(s.type) == "forge" and int(s.pos[0]) < 384 and int(s.pos[1]) < 320)   # (0.56: the old map's; the grown land has a smiths' village)
	print("  the player's world: %d forge(s) standing, %d people know the forge (%d of the homestead, where it stands); %s %s" % [forges.size(), knowers, home_forge_people, pc.name, "knows it" if Plans.knows(pc, "forge") else "must learn it"])
	if forges.size() != 1:
		return "the one forge stands, and Brackenford's long-gone one isn't put back (%d)" % forges.size()
	if home_forge_people == 0:
		return "the homestead's people, with the forge at home, keep its plan"
	if Plans.knows(pc, "forge"):
		return "Garrick (no home, no smithing) learns it like anyone now"
	var teachers := 0
	for id in w.entity_ids():
		var o = w.entities[id]
		if o.kind == "person" and o.alive and o.id != pc.id and "forge" in Plans.teachable(o, pc):
			teachers += 1
	if teachers == 0:
		return "someone can teach Garrick"
	return _problems(w)
