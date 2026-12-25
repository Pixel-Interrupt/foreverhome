extends SceneTree
## 0.79: cheaper warmth (the designer, 2026-12-06), headless.
##  - Fires last longer: a hearth is given a few days' wood a top-up (AI.FIRE_TOP_UP, four times a
##    pack's worth), straight from the woodpile beside it; while the stores are short, an even share
##    among the fires, never less than before. A torch takes four logs, so it is seen to every few
##    nights. What a fire burns a day is unchanged, and the household's firewood counts what its
##    hearths hold (Priorities.held_in_hearths), so the woodpile's wants come to what they did.
##  - Villagers dress for the season once: as they wake, from the stores at home (Clothes.wake),
##    never as an option of the think (no `dress` goal); their outfit is kept on `ai.outfit`.
##  - The designer's condition: armour for a band at the door, a fight, a sally, a raid, a patrol or
##    a levy still goes on, dressing never undoes it, and once it is over and they are home, the
##    armour goes back and their seasonal outfit is on again (a piece put away meanwhile fetched).
##    Not the player; the player's band follows the rules.
##  - A fire going out or lit again re-lays only the warmth about it (World.rewarm), not the whole
##    structures index: the same index as index_structures, to the key (`--world FILE` times both on
##    a world file).
## tests/test_warm079.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_warm079.gd -- [--only name] [--world FILE]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Clothes := preload("res://sim/systems/clothes.gd")
const Fire := preload("res://sim/systems/fire.gd")
const AI := preload("res://sim/systems/ai.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Sleep := preload("res://sim/systems/sleep.gd")
const Sally := preload("res://sim/systems/sally.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-01T00:00:00Z"

var defs: Defs
var args := {}


func _initialize() -> void:
	args = Args.parse()
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["a_hearth_takes_a_few_days_wood", "a_short_woodpile_is_shared", "the_hearths_wood_counts_as_stock",
			"a_torch_takes_four_logs", "no_dressing_in_the_think", "dressed_as_they_wake",
			"armour_for_a_band_then_the_outfit", "armour_for_a_trip_then_the_outfit", "a_fire_rewarms_as_a_full_index"]
	if args.has("only"):
		names = [String(args.only)]
	var failed := 0
	for name in names:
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
	for id in w.entity_ids():
		if id != w.pc:
			w.entities[id].ai["offered_at"] = w.time
	return w


func _home(w: World) -> Rect2i:
	return Places.area(w, "homestead")


func _build(w: World, type: String) -> Dictionary:
	var home := _home(w)
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(home.position.y, home.end.y - int(fp[1])):
		for x in range(home.position.x, home.end.x - int(fp[0])):
			var ok := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null:
						ok = false
			if ok:
				return w.add_structure(defs, type, Vector2i(x, y))
	return {}


func _give(w: World, stacks: Array, item: String, n: int, q := 0) -> void:
	Inventory.add(stacks, item, n, 0.0, q)
	w.ledger_change(item, n)


func _clear(w: World, stacks: Array, pred: Callable) -> void:
	for st in stacks.duplicate():
		if pred.call(String(st.item)):
			var got := Inventory.take(stacks, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(got.qty))


func _villager(w: World, skip := -1):
	for e in Places.members(w, "homestead"):
		if e.id != w.pc and e.id != skip and e.alive and e.kind == "person":
			return e
	return null


func _slot_of(item: String) -> String:
	return String(defs.get_def("items", item).get("slot", ""))


func _is_fuel(item: String) -> bool:
	return float(defs.get_def("items", item).get("properties", {}).get("fuel", 0.0)) > 0.0


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


## The homestead's fires in use, each low (`hours` left), every store's wood taken out; the first
## fire with storage (a hut) given `logs` firewood. [fire, its store] or [].
func _hearth(w: World, hours: float, logs: int) -> Array:
	var home := _home(w)
	for s in Places.stores(w, defs, home):
		_clear(w, s.storage, func(i): return _is_fuel(i))
	var hut = null
	for f in Places.fires_in_use(w, defs, home):
		f.fuel = float(defs.get_def("structures", f.type).burns.fuel_per_hour) * hours
		if hut == null and f.has("storage"):
			hut = f
	if hut == null:
		return []
	_give(w, hut.storage, "firewood", logs)
	return [hut, hut]


## Puts `e` to bed, rested, and wakes them (Sleep.maybe_wake: a night, not a nap).
func _wake(w: World, e) -> void:
	e.action = {"type": "sleep", "since": w.time - 9 * Clock.HOUR, "forced": false}
	for id in defs.ids("needs"):
		if String(defs.get_def("needs", id).change.driver) == "awake":
			e.needs[id] = 100.0
	Sleep.maybe_wake(w, defs, e)


## A villager in peasant clothes and a wool cloak at home, cloaks and armour taken off them and out
## of every store; an armoury holding a hide cloak and a quilted jerkin.
func _dressed(w: World, e, armoury: Dictionary) -> void:
	_clear(w, e.inventory, func(i): return _slot_of(i) != "" or float(defs.get_def("items", i).get("armour", 0)) > 0.0)
	_give(w, e.inventory, "peasant_clothes", 1)
	_give(w, e.inventory, "wool_cloak", 1)
	for s in Places.stores(w, defs, _home(w)):
		_clear(w, s.storage, func(i): return _slot_of(i) != "" or float(defs.get_def("items", i).get("armour", 0)) > 0.0)
	_give(w, armoury.storage, "hide_cloak", 1)
	e.pos = Vector2i(_home(w).get_center())


func _cloak(e) -> String:
	return String(Needs.worn(defs, e).get("cloak", ""))


# --- 1. fires last longer -----------------------------------------------------------------------

func a_hearth_takes_a_few_days_wood() -> String:
	var w := _world()
	var e = _villager(w)
	var got := _hearth(w, 6.0, 60)
	if e == null or got.is_empty():
		return "a villager and a hut's hearth"
	var hut: Dictionary = got[0]
	var per: float = float(defs.get_def("structures", hut.type).burns.fuel_per_hour)
	_clear(w, e.inventory, func(i): return _is_fuel(i))
	e.pos = Places.beside(w, defs, hut, e.pos)
	if AI.fire_top_up(w, defs, _home(w)) != AI.FIRE_TOP_UP:
		return "plenty of wood: a full top-up (%d)" % AI.fire_top_up(w, defs, _home(w))
	var before: float = Fire.hours_left(defs, hut)
	for i in 4:   # its own fire, its woodpile beside it: straight on, the pack never loaded
		if Fire.hours_left(defs, hut) > before:
			break
		AI._tend_fire(w, defs, e)
	var added: float = Fire.hours_left(defs, hut) - before
	var want_h: float = AI.FIRE_TOP_UP * float(defs.get_def("items", "firewood").properties.fuel) / per
	if absf(added - want_h) > 0.01:
		return "the hearth given %.1f hours, want %.1f (%d logs)" % [added, want_h, AI.FIRE_TOP_UP]
	if Inventory.count(hut.storage, "firewood") != 60 - AI.FIRE_TOP_UP or Inventory.count(e.inventory, "firewood") != 0:
		return "from the woodpile beside it (%d left, %d carried)" % [Inventory.count(hut.storage, "firewood"), Inventory.count(e.inventory, "firewood")]
	if added < 4.0 * AI.FIRE_FEED / per - 0.01:
		return "four times what a top-up gave"
	# what it burns an hour is as it was (the data): a day's wood the same
	if absf(per - (0.1 if hut.type == "stone_house" else 0.15)) > 1e-6:
		return "a hearth burns as it did (%s)" % per
	# out soon in the cold is still pressing (the urgency's hours are as they were): a few hours
	# left, the think offers it at 0.65 or 0.4; topped up, not at all for days
	hut.fuel = per * 3.0
	var t := AI.think_of(e)
	while not AI.think_step(w, defs, t):
		pass
	var s := -1.0
	for o in t.options:
		if String(o.name) == "tend_fire":
			s = maxf(s, float(o.score))
	if s < 0.4:
		return "a hearth nearly out is pressing (%.2f)" % s
	hut.fuel = per * (AI.FIRE_LOW_HOURS + 1.0)
	t = AI.think_of(e)
	while not AI.think_step(w, defs, t):
		pass
	for o in t.options:
		if String(o.name) == "tend_fire":
			return "a hearth over its half day is not tended"
	return _problems(w)


func a_short_woodpile_is_shared() -> String:
	var w := _world()
	var got := _hearth(w, 6.0, 12)
	if got.is_empty():
		return "a hut's hearth"
	var fires: int = Places.fires_in_use(w, defs, _home(w)).size()
	var want: int = clampi(12 / maxi(1, fires), AI.FIRE_FEED, AI.FIRE_TOP_UP)
	if AI.fire_top_up(w, defs, _home(w)) != want:
		return "12 logs among %d fires: %d each, never under %d (%d)" % [fires, want, AI.FIRE_FEED, AI.fire_top_up(w, defs, _home(w))]
	_clear(w, got[0].storage, func(i): return _is_fuel(i))
	if AI.fire_top_up(w, defs, _home(w)) != AI.FIRE_FEED:
		return "no wood: a pack's worth as before"
	return _problems(w)


func the_hearths_wood_counts_as_stock() -> String:
	var w := _world()
	var got := _hearth(w, 6.0, 0)
	if got.is_empty():
		return "a hut's hearth"
	var hut: Dictionary = got[0]
	var per: float = float(defs.get_def("structures", hut.type).burns.fuel_per_hour)
	var base: float = Priorities.held_in_hearths(w, defs, _home(w))
	if base > 0.0:
		return "a low hearth holds nothing past its half day (%.1f)" % base
	hut.fuel = per * Priorities.HEARTH_KEEPS_HOURS + 32.0
	if absf(Priorities.held_in_hearths(w, defs, _home(w)) - 32.0) > 0.01:
		return "32 logs past its half day count (%.2f)" % Priorities.held_in_hearths(w, defs, _home(w))
	if absf(Priorities.HEARTH_KEEPS_HOURS - AI.FIRE_LOW_HOURS) > 1e-6:
		return "the half day is the villagers' own (AI.FIRE_LOW_HOURS)"
	return _problems(w)


func a_torch_takes_four_logs() -> String:
	var w := _world()
	var t := _build(w, "standing_torch")
	if t.is_empty():
		return "a torch"
	var per: float = float(defs.get_def("structures", "standing_torch").burns.fuel_per_hour)
	if Places.LAMP_NIGHT != 4:
		return "four logs at a time"
	if absf(per * 24.0 - 1.0) > 0.05:
		return "a torch burns about a log a day (%.2f)" % (per * 24.0)
	var night: float = Places.lamp_log_hours(defs, t) * Places.LAMP_NIGHT
	if night < 72.0:
		return "four logs keep it three nights and more (%.0f h)" % night
	t.fuel = float(Places.LAMP_NIGHT)
	if Places.lamp_wants(defs, t, 14.0):
		return "fed, it isn't wanted again that night"
	return _problems(w)


# --- 2. dressed once ------------------------------------------------------------------------------

func no_dressing_in_the_think() -> String:
	var w := _world()
	var armoury := _build(w, "armoury")
	var e = _villager(w)
	if e == null or armoury.is_empty():
		return "a villager"
	_dressed(w, e, armoury)
	_clear(w, e.inventory, func(i): return _slot_of(i) == "cloak")
	var store = Places.store(w, defs, e, _home(w))
	_give(w, store.storage, "lined_cloak", 1)
	e.needs["warmth"] = 5.0 if e.needs.has("warmth") else 0.0   # cold: once, the think weighed `dress` at 1.4
	var t := AI.think_of(e)
	while not AI.think_step(w, defs, t):
		pass
	for o in t.options:
		if String(o.name) == "dress":
			return "the think still weighs dressing"
	if String(t.best.name) == "dress":
		return "chose dress"
	return _problems(w)


func dressed_as_they_wake() -> String:
	var w := _world()
	var armoury := _build(w, "armoury")
	var e = _villager(w)
	if e == null or armoury.is_empty():
		return "a villager"
	_dressed(w, e, armoury)
	var store = Places.store(w, defs, e, _home(w))
	_give(w, store.storage, "lined_cloak", 1)
	if _cloak(e) != "wool_cloak":
		return "a wool cloak at first"
	_wake(w, e)
	if _cloak(e) != "lined_cloak":
		return "waking, the lined cloak in the store put on (%s)" % _cloak(e)
	if Inventory.count(store.storage, "wool_cloak") != 1:
		return "the wool cloak back in the store"
	var outfit: Array = e.ai.get(Clothes.OUTFIT, [])
	if not outfit.any(func(p): return String(p[0]) == "lined_cloak") or not outfit.any(func(p): return String(p[0]) == "peasant_clothes"):
		return "the outfit noted (%s)" % [outfit]
	# a nap is no dressing moment; the player is never dressed
	_give(w, store.storage, "wool_cape", 1)
	var pc = w.pc_entity()
	_clear(w, pc.inventory, func(i): return _slot_of(i) == "cloak")
	pc.pos = e.pos
	_give(w, store.storage, "hide_cloak", 1)
	_wake(w, pc)
	if _cloak(pc) != "":
		return "the player chooses their own (%s)" % _cloak(pc)
	return _problems(w)


# --- 3. the designer's condition: armour on, the outfit back -------------------------------------------

func _expect_band(w: World, on: bool) -> void:
	var pe = w.entities[int(w.place_ids["homestead"])]
	var story: Dictionary = pe.ai.get("story", {})
	story["on"] = [{"refused_by": "check", "stage": "raid"}] if on else []
	pe.ai["story"] = story


func armour_for_a_band_then_the_outfit() -> String:
	var w := _world()
	var armoury := _build(w, "armoury")
	var e = _villager(w)
	if e == null or armoury.is_empty():
		return "a villager and an armoury"
	_dressed(w, e, armoury)
	_wake(w, e)   # dressed for the season: the wool cloak over peasant clothes
	var store = Places.store(w, defs, e, _home(w))
	if _cloak(e) != "wool_cloak" or String(Needs.worn(defs, e).get("body", "")) != "peasant_clothes":
		return "the wool cloak their outfit (%s)" % Needs.worn(defs, e)
	# (a jerkin in the armoury at waking would be put on for its warmth, as dressing always did:
	# the armoury's jerkin comes after the season's dressing)
	_give(w, armoury.storage, "quilted_jerkin", 1)
	var outfit: Array = e.ai.get(Clothes.OUTFIT, []).duplicate(true)
	# a band comes: the armour on
	_expect_band(w, true)
	Clothes.armed_hour(w, defs)
	if _cloak(e) != "hide_cloak" or String(Needs.worn(defs, e).get("body", "")) != "quilted_jerkin":
		return "a band expected: the armoury's hide cloak and jerkin on (%s)" % Needs.worn(defs, e)
	# waking while it lasts never undoes it, even with something warmer in the store
	_give(w, store.storage, "lined_cloak", 1)
	_wake(w, e)
	if _cloak(e) != "hide_cloak" or Inventory.count(store.storage, "lined_cloak") != 1:
		return "waking while armed: the armour stays on (%s)" % Needs.worn(defs, e)
	_clear(w, store.storage, func(i): return i == "lined_cloak")
	# the wool cloak, not worn under the armour, put away meanwhile
	Inventory.move(e.inventory, store.storage, "wool_cloak", 1)
	if Inventory.count(e.inventory, "wool_cloak") != 0:
		return "the wool cloak put away"
	# the band gone: armour back, the outfit on again
	_expect_band(w, false)
	Clothes.armed_hour(w, defs)
	if e.ai.has(Needs.ARMED):
		return "stood down"
	if _cloak(e) != "wool_cloak" or String(Needs.worn(defs, e).get("body", "")) != "peasant_clothes":
		return "back in the seasonal outfit (%s, outfit %s)" % [Needs.worn(defs, e), outfit]
	if Inventory.count(armoury.storage, "hide_cloak") != 1 or Inventory.count(armoury.storage, "quilted_jerkin") != 1:
		return "the armour back in the armoury"
	if Inventory.count(store.storage, "wool_cloak") != 0:
		return "the wool cloak fetched from the store"
	return _problems(w)


func armour_for_a_trip_then_the_outfit() -> String:
	var w := _world()
	var armoury := _build(w, "armoury")
	var e = _villager(w)
	var pc = w.pc_entity()
	if e == null or armoury.is_empty():
		return "a villager and an armoury"
	_dressed(w, e, armoury)
	_wake(w, e)
	if _cloak(e) != "wool_cloak":
		return "the wool cloak their outfit"
	_clear(w, pc.inventory, func(i): return _slot_of(i) == "cloak")
	_give(w, pc.inventory, "wool_cloak", 1)
	pc.pos = e.pos
	# the player leads a patrol out, the villager with them
	var home := _home(w)
	var at := Vector2i(home.end.x + 40, home.end.y + 40)
	var err := Sally.start(w, defs, pc, {"k": "trip", "tk": "patrol", "g": -1, "x": at.x, "y": at.y, "nm": "a patrol", "p": "homestead"}, [e])
	if err != "":
		return "setting out: " + err
	if _cloak(e) != "hide_cloak" or not e.ai.has(Needs.ARMED):
		return "setting out on a patrol: the armour on (%s)" % Needs.worn(defs, e)
	if pc.ai.has(Needs.ARMED) or _cloak(pc) != "wool_cloak":
		return "the player chooses their own"
	# out on the patrol, an hour on, a night's sleep in the field: still armed
	e.pos = at
	Clothes.armed_hour(w, defs)
	_wake(w, e)
	if _cloak(e) != "hide_cloak":
		return "out with the band: the armour stays on (%s)" % Needs.worn(defs, e)
	# over: homeward, and on the road home still in it
	Sally.end(w, defs, pc, "recalled")
	Clothes.armed_hour(w, defs)
	if _cloak(e) != "hide_cloak":
		return "on the road home, still armed (%s)" % Needs.worn(defs, e)
	# home: the armour goes back and the outfit is on
	e.pos = Vector2i(home.get_center())
	e.ai.erase("homeward")
	Clothes.armed_hour(w, defs)
	if e.ai.has(Needs.ARMED) or _cloak(e) != "wool_cloak":
		return "home: back in the seasonal outfit (%s)" % Needs.worn(defs, e)
	if Inventory.count(armoury.storage, "hide_cloak") != 1:
		return "the hide cloak back in the armoury"
	# a caravan is no fight: nobody arms for it
	var err2 := Sally.start(w, defs, pc, {"k": "trip", "tk": "trade", "g": -1, "x": at.x, "y": at.y, "nm": "a caravan", "p": "homestead"}, [e])
	if err2 != "" or e.ai.has(Needs.ARMED) or _cloak(e) != "wool_cloak":
		return "a caravan: no armour (%s)" % Needs.worn(defs, e)
	return _problems(w)


# --- 4. a fire's warmth re-laid, not the whole index ---------------------------------------------

## What index_structures keeps that a fire's fuel could touch, as plain data: the warmth by tile
## (every key, the lamps' 0 too), and what stands where.
func _index_of(w: World) -> Array:
	var warm := {}
	for p in w._warmth_at:
		warm[p] = snappedf(float(w._warmth_at[p]), 0.000001)
	return [warm, w._structure_at.size(), w._dwelling_at.size(), w._bridge_at.size(), w.fires.map(func(s): return s.id)]


## Whether the world's index is what a full index_structures makes of it (which it then is).
func _as_full(w: World) -> String:
	var now := _index_of(w)
	w.index_structures(defs)
	var full := _index_of(w)
	if now[0].size() != full[0].size():
		return "%d warm tiles, the full index %d" % [now[0].size(), full[0].size()]
	for p in full[0]:
		if not now[0].has(p) or now[0][p] != full[0][p]:
			return "the warmth at %s: %s, the full index %s" % [p, now[0].get(p), full[0][p]]
	for i in range(1, now.size()):
		if now[i] != full[i]:
			return "the rest of the index (%s against %s)" % [now, full]
	return ""


## Fires (overlapping: torches round the hearths) put out and lit again at random, a few at a time,
## re-laid by World.rewarm: after every few, the index is what a full index_structures makes. Then
## the live paths (Fire.tick putting them out, feed_fire lighting one), and the cost of each on a
## world file with --world.
func a_fire_rewarms_as_a_full_index() -> String:
	var w := _world()
	for i in 4:
		if _build(w, "standing_torch").is_empty():
			return "torches round the homestead"
	var bs: Array = w.burners(defs)
	if bs.size() < 6:
		return "burners to test with (%d)" % bs.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 79
	for round in 400:
		var picked := []
		for k in rng.randi_range(1, 3):
			var s: Dictionary = bs[rng.randi_range(0, bs.size() - 1)]
			s.fuel = 0.0 if float(s.get("fuel", 0.0)) > 0.0 else rng.randf_range(0.5, 6.0)
			picked.append(s)
		var gen: int = w.structures_gen
		w.rewarm(defs, picked)
		if w.structures_gen != gen + 1:
			return "rewarm bumps structures_gen, as index_structures does"
		if round % 7 == 6:
			var why := _as_full(w)
			if why != "":
				return "round %d: %s" % [round, why]
	# the live paths: every fire low, run on (Fire.tick puts them out), then one fed (feed_fire)
	for s in bs:
		s.fuel = rng.randf_range(0.0, 2.0) * float(defs.get_def("structures", s.type).burns.fuel_per_hour)
	w.index_structures(defs)
	for h in 3:
		Fire.tick(w, defs, 3600)
		var why := _as_full(w)
		if why != "":
			return "hour %d of fires going out: %s" % [h, why]
	var e = _villager(w)
	var hearth = null
	for s in bs:
		if not Fire.lit(s) and not bool(defs.get_def("structures", s.type).get("lamp", false)):
			hearth = s
			break
	if hearth == null or e == null:
		return "a fire out to light again"
	_give(w, e.inventory, "firewood", 4)
	e.pos = Places.beside(w, defs, hearth, e.pos)
	var err := Commands.apply(w, defs, {"type": "feed_fire", "qty": 4, "fire": int(hearth.id), "who": e.id})
	if err != "" or not Fire.lit(hearth):
		return "lit again: %s" % err
	var why2 := _as_full(w)
	if why2 != "":
		return "lit again by feed_fire: " + why2
	_time_it(w if not args.has("world") else _load(String(args.world)))
	return _problems(w)


func _load(path: String):
	var r: Dictionary = preload("res://sim/save/store.gd").read_world_file(path, defs)
	if r.world == null:
		return null
	r.world._defs = defs
	return r.world


## The cost of a fire going out: index_structures whole against rewarm (each fire in turn put out
## and lit again), on `w`.
func _time_it(w) -> void:
	if w == null:
		return
	var fires: Array = w.burners(defs).filter(func(s): return Fire.lit(s))
	if fires.is_empty():
		return
	var n := mini(fires.size(), 40)
	var t0 := Time.get_ticks_usec()
	for i in n:
		w.index_structures(defs)
	var full := float(Time.get_ticks_usec() - t0) / n
	t0 = Time.get_ticks_usec()
	for i in n:
		var s: Dictionary = fires[i]
		var was: float = float(s.fuel)
		s.fuel = 0.0
		w.rewarm(defs, [s])
		s.fuel = was
		w.rewarm(defs, [s])
	var part := float(Time.get_ticks_usec() - t0) / (2 * n)
	print("  a fire out or lit: index_structures %.2f ms, rewarm %.3f ms (%d structures, %d lit burners)" % [full / 1000.0, part / 1000.0, w.structures.size(), fires.size()])
