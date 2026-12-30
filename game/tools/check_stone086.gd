extends SceneTree
## 0.86: villagers fetch stone themselves (the stone chain). The designer's save: the player quarried
## 657 of their village's 726 stone. The causes (the lead's trace) and what is checked here:
##  - gathering: live villagers knew only the first gatherer of an item (quarry_stone), so rubble was
##    never picked, and quarried rock is rubble for good;
##  - dead goals: supply_plan was offered with no rock within reach, and they stood idle;
##  - stuck plans: an unsuppliable plan stood first and nothing else at home was worked;
##  - deciding: a stone building planned with no stone to be had (the timber kind instead);
##  - buying: a village whose plan waits on stone it can't get sends its trader for some;
##  - giving up: a plan unsupplied for GIVE_UP_DAYS is dropped.
## `the_four_setups` is the before-and-after measure: Brackenford's household with a root cellar
## plan short of only its stone, the rock and rubble about it cleared and then, in turn, rock at 20
## tiles, rock at 40, only rubble near, nothing; three days in the bubble and three away. It prints
## rounds quarried, stone delivered and idle thinks for each (run on 0.85 for the before: its
## assertions are the after's).
## tests/test_stone086.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_stone086.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Places := preload("res://sim/systems/places.gd")
const Building := preload("res://sim/systems/building.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Plans := preload("res://sim/systems/plans.gd")
const UTC := "2026-12-12T00:00:00Z"
const HOME := "brackenford"
const STONE_GATHERS := ["quarry_stone", "pick_rubble"]

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["the_four_setups", "an_unsuppliable_plan_waits_and_the_next_is_worked", "no_stone_to_hand_the_timber_kind",
			"a_plan_unsupplied_for_days_is_dropped", "the_day_step_drops_it_too", "a_village_short_of_stone_sends_a_buyer"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------------

## The map's caches are shared by every world on a map (keyed by its id): this check changes the
## ground of one map id world by world, so they're let go between worlds.
func _fresh_caches() -> void:
	AI._candidates.clear()
	Chronicle._supply.clear()
	var Land = load("res://sim/systems/land.gd")
	Land._tiles.clear()
	Land._zones.clear()
	Land._memo.clear()
	Priorities._cache.clear()


func _world() -> World:
	_fresh_caches()
	var w := World.new()
	w.found(defs, 7, UTC, true, {"founds": true})
	w._defs = defs
	w.checks = true
	w.passer = {"place": HOME, "settled": true}
	w.time = 3 * Clock.DAY + 10 * Clock.HOUR
	w.far = {}
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _home(w: World) -> Rect2i:
	return Places.area(w, HOME)


func _members(w: World) -> Array:
	return Places.members(w, HOME).filter(func(o): return o.kind == "person" and o.alive)


## Every rock, ore outcrop and rubble tile within `r` of `c` made grass (the ground before anything
## reads it: a fresh world's masks are made from the ground as it stands at the first search).
func _clear_stone(w: World, c: Vector2i, r: int) -> void:
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			var p := Vector2i(x, y)
			if not w.map.in_bounds(p):
				continue
			if w.map.has_tag(p, "rock") or w.map.has_tag(p, "rubble"):
				w.map.set_terrain(p, "grass")


## A 3x3 block of `terrain` at `d` tiles (the farther side, Chebyshev) from `c`: open, walkable ground
## a villager at home can walk beside. Its top-left corner, or (-1, -1).
func _block_at(w: World, c: Vector2i, d: int, terrain: String, n := 3) -> Vector2i:
	var from := Places.free_beside(w, Rect2i(c, Vector2i.ONE), c, false)
	var tries: Array = []
	for k in range(-d, d + 1):
		tries.append(Vector2i(d, k))
		tries.append(Vector2i(-d - 2, k))
		tries.append(Vector2i(k, d))
		tries.append(Vector2i(k, -d - 2))
	tries.sort_custom(func(a, b): return absi(a.y) + absi(a.x) < absi(b.y) + absi(b.x))
	for off in tries:
		var p: Vector2i = c + off
		var ok := true
		for dy in range(-1, n + 1):
			for dx in range(-1, n + 1):
				var q := p + Vector2i(dx, dy)
				if not w.map.in_bounds(q) or not w.map.walkable(q) or w.structure_at(q) != null or w.map.has_tag(q, "water") \
						or Building.plan_at(w, defs, q) != null or _home(w).grow(2).has_point(q):
					ok = false
		if not ok or Pathing.find(w.map, from, p + Vector2i(-1, 1)).is_empty():
			continue
		for dy in n:
			for dx in n:
				w.map.set_terrain(p + Vector2i(dx, dy), terrain)
		return p
	return Vector2i(-1, -1)


## Takes every `item` out of the home's stores and its people's packs (through the ledger).
func _take_all(w: World, item: String) -> void:
	for s in Places.stores(w, defs, _home(w)):
		var n := Inventory.count(s.storage, item)
		if n > 0:
			Inventory.take(s.storage, item, n)
			w.ledger_change(item, -n)
	for o in _members(w):
		var n := Inventory.count(o.inventory, item)
		if n > 0:
			Inventory.take(o.inventory, item, n)
			w.ledger_change(item, -n)


## Every plan of the home let go (none of them begun: a fresh world).
func _no_plans(w: World) -> void:
	for pl in w.plans.duplicate():
		if Building.of_home(w, pl, _home(w)):
			for item in pl.delivered:
				w.ledger_change(String(item), -int(pl.delivered[item]))
			w.plans.erase(pl)


## A `type` plan laid at home with everything but its stone delivered. The plan.
func _plan(w: World, type: String, all_but := "stone") -> Dictionary:
	var at: Vector2i = Priorities.site_for(w, defs, _home(w), type)
	if at.x < 0:
		return {}
	var by = _members(w)[0]
	if Building.place(w, defs, type, at, by.id) != "":
		return {}
	var pl: Dictionary = w.plans[-1]
	var need := Building.missing(defs, pl)
	for item in need:
		if String(item) == all_but:
			continue
		pl.delivered[item] = int(pl.delivered.get(item, 0)) + int(need[item])
		w.ledger_change(String(item), int(need[item]))
	return pl


func _pc_near(w: World, near: bool) -> void:
	var pc = w.pc_entity()
	pc.action = null
	if near:
		pc.pos = Places.free_beside(w, _home(w), _home(w).get_center() + Vector2i(0, 8), false)
	preload("res://sim/systems/tiers.gd").update(w, defs)


func _stone_of(pl: Dictionary) -> int:
	return int(pl.delivered.get("stone", 0))


## One setup: "rock20", "rock40", "rubble", "none"; `near`: the player beside the village (the
## bubble) or at their own home (away). {rounds, made, delivered, idle, supply, tier, drop}.
func _setup(kind: String, near: bool, days := 3) -> Dictionary:
	var w := _world()
	var c := _home(w).get_center()
	_clear_stone(w, c, 75)
	var at := Vector2i(-1, -1)
	match kind:
		"rock20":
			at = _block_at(w, c, 20, "rock")
		"rock40":
			at = _block_at(w, c, 40, "rock")
		"rubble":   # as near as the village's edge allows (a big place's yard reaches past 12)
			for dd in range(12, 21):
				at = _block_at(w, c, dd, "rubble", 4)   # (0.99: 4 x 4: a round yields one stone or two by the roll, and 9 tiles needed 1.67 a round for the cellar's 15, a coin toss)
				if at.x >= 0:
					break
	if kind != "none" and at.x < 0:
		return {"error": "no room for the %s block" % kind}
	_no_plans(w)
	_take_all(w, "stone")
	var pl := _plan(w, "root_cellar")
	if pl.is_empty():
		return {"error": "no root cellar plan"}
	var pid := int(pl.id)
	_pc_near(w, near)
	var start := w.events.size()
	var ids := _members(w).map(func(o): return o.id)
	var idle := 0
	var supply := 0
	var step := 10 * Clock.MINUTE if near else Clock.HOUR
	var last := {}
	for o in _members(w):
		last[o.id] = Inventory.count(o.inventory, "stone")
	var last_d := 0
	var was_other := false   # (the hour a torch goes up, its fetcher's goal is still the fetching)
	var tier := 0
	for i in int(days * Clock.DAY / step):
		Sim.run(w, defs, step)
		var pc = w.pc_entity()
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		var cur = Building.get_plan(w, pid)
		var d := _stone_of(cur) if cur != null else 15
		for o in _members(w):
			if i == 0:   # (where the household starts: one fetching from 40 tiles may leave the bubble after)
				tier = maxi(tier, int(o.tier))
			var held := Inventory.count(o.inventory, "stone")
			# (1.5: not one with stone to bring after all, off a trader or a ruin, nor one supplying another plan, such as a torch's poles)
			var other: bool = held > 0 or d > last_d or Inventory.count(Places.stock(w, defs, _home(w)), "stone") > 0 \
					or w.plans.any(func(q): return int(q.id) != pid and Building.of_home(w, q, _home(w)))
			if String(o.ai.get("goal", "")) == "supply_plan" and not ((other or was_other) and kind in ["rock40", "none"]):
				supply += 1
				# idle: at the goal and nothing doing (the bubble: no action; away: an hour that moved no stone)
				if (near and o.action == null) or (not near and held == int(last.get(o.id, 0)) and d == last_d):
					idle += 1
			last[o.id] = held
		last_d = d
		was_other = w.plans.any(func(q): return int(q.id) != pid and Building.of_home(w, q, _home(w)))
	var rounds := 0
	var made := 0
	var dropped := false
	for k in range(start, w.events.size()):
		var ev: Dictionary = w.events[k]
		if ev.kind == "made" and String(ev.data.get("process", "")) in STONE_GATHERS and not ev.who.is_empty() and ev.who[0] in ids:
			rounds += 1
			made += int(ev.data.get("made", {}).get("stone", 0))
		if ev.kind == "plan_dropped":
			dropped = true
	var cur = Building.get_plan(w, pid)
	var p := _problems(w)
	return {"rounds": rounds, "made": made, "delivered": _stone_of(cur) if cur != null else 15, "idle": idle, "supply": supply,
			"tier": tier, "dropped": dropped, "problems": p}


# --- scenarios ------------------------------------------------------------------------------------

## The measure: four setups, in the bubble and away. The after: villagers bring stone from rock in
## reach and from rubble; with none in reach they don't stand at the goal.
func the_four_setups() -> String:
	var out := {}
	print("  setup    where   rounds  stone made  delivered  supply samples  idle samples (bubble: 10 min, away: hours)")
	for kind in ["rock20", "rock40", "rubble", "none"]:
		for near in [true, false]:
			var r := _setup(kind, near)
			if r.has("error"):
				return "%s: %s" % [kind, r.error]
			if String(r.problems) != "":
				return "%s %s: %s" % [kind, "bubble" if near else "away", r.problems]
			if (near and int(r.tier) != 1) or (not near and int(r.tier) < 2):
				return "%s: the household was in tier %d, not %s" % [kind, int(r.tier), "the bubble" if near else "away"]
			out["%s|%s" % [kind, near]] = r
			print("  %-8s %-7s %6d  %10d  %9d  %14d  %12d" % [kind, "bubble" if near else "away", int(r.rounds), int(r.made), int(r.delivered), int(r.supply), int(r.idle)])
	for near in [true, false]:
		var tag := "bubble" if near else "away"
		var r20: Dictionary = out["rock20|%s" % near]
		if int(r20.delivered) < 15:
			return "%s: rock at 20 tiles: the cellar's stone (15) is brought (%d)" % [tag, int(r20.delivered)]
		var rb: Dictionary = out["rubble|%s" % near]
		if int(rb.rounds) == 0 or int(rb.delivered) < 15:
			return "%s: only rubble near: it is picked over and brought (%d rounds, %d delivered)" % [tag, int(rb.rounds), int(rb.delivered)]
		for kind in ["rock40", "none"]:
			var r: Dictionary = out["%s|%s" % [kind, near]]
			if int(r.idle) > 0 or int(r.supply) > 0:
				return "%s: %s: nobody stands at a supply goal with nothing in reach (%d samples, %d idle)" % [tag, kind, int(r.supply), int(r.idle)]
	return ""


## A plan that can't be supplied waits; the next plan at home is the household's (live, as the day step).
func an_unsuppliable_plan_waits_and_the_next_is_worked() -> String:
	var w := _world()
	_clear_stone(w, _home(w).get_center(), 75)
	_no_plans(w)
	_take_all(w, "stone")
	var cellar := _plan(w, "root_cellar")
	var house := _plan(w, "storehouse", "poles")   # (its poles short: a store at home has them)
	if cellar.is_empty() or house.is_empty():
		return "no plans laid"
	var st = Places.stores(w, defs, _home(w))[0]
	Inventory.add(st.storage, "poles", 30)
	w.ledger_change("poles", 30)
	var o = _members(w)[0]
	Priorities._cache.clear()
	var pri := Priorities.of(w, defs, o)
	if not pri.has("plan") or int(pri.plan.plan) != int(house.id):
		return "the household's plan is the storehouse (%d), not the cellar waiting on stone (%s)" % [int(house.id), pri.get("plan", {})]
	if Priorities.plan(w, defs, o, "granary") == "":
		return "no new plan while plans stand"
	return _problems(w)


## With no stone in a store at home and none in reach, a store wanted is the timber kind; with
## stone to hand, the stone kind (for one who knows both).
func no_stone_to_hand_the_timber_kind() -> String:
	var B = load("res://sim/systems/buildings.gd")
	for has_stone in [false, true]:
		var w := _world()
		_clear_stone(w, _home(w).get_center(), 75)
		_no_plans(w)
		_take_all(w, "stone")
		var people := _members(w)
		var by = people[0]
		by.skills["construction"] = 20.0
		for t in ["storehouse", "stone_storehouse"]:
			Plans.learn(w, defs, by, t, "taught")
		var stores := Places.stores(w, defs, _home(w))
		var filler := 0
		for s in stores:   # (every general store full: a storehouse wanted)
			if not Places.general(defs, s):
				continue
			var slots := int(defs.get_def("structures", s.type).storage.slots)
			for id in defs.listed("items"):
				if s.storage.size() >= slots:
					break
				if Inventory.count(s.storage, id) == 0 and not "food" in defs.get_def("items", id).get("tags", []) and id != "stone" and id != "coin":
					Inventory.add(s.storage, id, 1)
					w.ledger_change(id, 1)
					filler += 1
		if has_stone:
			Inventory.add(stores[0].storage, "stone", 60)
			w.ledger_change("stone", 60)
		var want: Dictionary = B.want(w, defs, HOME, _home(w), people, false)
		var expect := "stone_storehouse" if has_stone else "storehouse"
		if String(want.get("type", "")) != expect:
			return "stone %s: wanted %s, not %s (filled %d slots)" % ["to hand" if has_stone else "nowhere", want.get("type", "nothing"), expect, filler]
	return ""


## A plan whose materials can't be had for GIVE_UP_DAYS is dropped: what was brought for it goes
## into the stores at home, an event in the history.
func a_plan_unsupplied_for_days_is_dropped() -> String:
	var w := _world()
	_clear_stone(w, _home(w).get_center(), 75)
	_no_plans(w)
	_take_all(w, "stone")
	var pl := _plan(w, "root_cellar")
	var pid := int(pl.id)
	var poles_before := Places.count_at(w, defs, _home(w), "poles")
	_pc_near(w, true)
	var dropped_day := -1
	var pe = w.entities[int(w.place_ids[HOME])]
	var brought := 0   # (0.98: the poles on the plan, and in the stores, the hour before it went: villagers use a pole now and then over twelve days)
	var in_stores := 0
	for d in 12:
		pe.ai["round_at"] = Clock.day(w.time)   # (0.97: no round out for the stone meanwhile, paid in the poles this counts: a_village_short_of_stone_sends_a_buyer has that)
		for h in 24:
			var p = Building.get_plan(w, pid)
			if p != null:
				brought = int(p.delivered.get("poles", 0))
				in_stores = Places.count_at(w, defs, _home(w), "poles")
			Sim.run(w, defs, Clock.HOUR)
			if Building.get_plan(w, pid) == null:
				break   # (1.1: counted the hour it goes, not at the day's end: the rest of the day used a pole or two, a snare's or a trap's)
		if Building.get_plan(w, pid) == null:
			dropped_day = d + 1
			break
	if dropped_day < 0:
		return "the cellar waiting on stone with none to be had still stands after 12 days"
	if dropped_day < 9:
		return "dropped on day %d: too soon" % dropped_day
	var ev := {}
	for e in w.events:
		if e.kind == "plan_dropped":
			ev = e
	if ev.is_empty():
		return "no plan_dropped event"
	if brought < 8 or Places.count_at(w, defs, _home(w), "poles") < in_stores + brought - 4:   # (1.1: up to a few used in that hour: a snare, a fish trap, a torch)
		return "the poles brought for it (%d) are back in the stores (%d the hour before -> %d)" % [brought, in_stores, Places.count_at(w, defs, _home(w), "poles")]
	print("  dropped on day %d" % dropped_day)
	return _problems(w)


## The day step's rule is the same: the waiting plan dropped after GIVE_UP_DAYS.
func the_day_step_drops_it_too() -> String:
	var w := _world()
	_clear_stone(w, _home(w).get_center(), 75)
	_no_plans(w)
	_take_all(w, "stone")
	var pl := _plan(w, "root_cellar")
	var pid := int(pl.id)
	for d in 14:
		Chronicle.day(w, defs)
		if Building.get_plan(w, pid) == null:
			print("  dropped in the day step on day %d" % (d + 1))
			w.pc_entity().tier = 1   # (the day step run alone takes everyone, the player too; a skip puts them back)
			preload("res://sim/systems/tiers.gd").update(w, defs)
			return _problems(w)
	return "the day step kept the waiting cellar 14 days"


## A village whose plan waits on stone, none in store or in reach, sends its trader to the nearest
## village with stone in store (Rounds' reason "stone").
func a_village_short_of_stone_sends_a_buyer() -> String:
	var Rounds = load("res://sim/systems/rounds.gd")
	var w := _world()
	_clear_stone(w, _home(w).get_center(), 75)
	_no_plans(w)
	_take_all(w, "stone")
	_plan(w, "root_cellar")
	load("res://sim/systems/supply.gd").day(w, defs)   # (the day's turn marks it waiting)
	var ms: Array = Rounds.markets(w, defs)
	var m := {}
	for x in ms:
		if String(x.id) == HOME:
			m = x
	if m.is_empty():
		return "%s isn't a market (%s)" % [HOME, ms.map(func(x): return x.id)]
	# another market with stone in store
	var other := ""
	for x in ms:
		if String(x.id) != HOME and not x.get("lone", false):   # (1.2: a village of one is a market that sends but is never sent to)
			other = String(x.id)
			var st = load("res://sim/systems/raids.gd").store_in(w, Places.area(w, other))
			Inventory.add(st.storage, "stone", 40)
			w.ledger_change("stone", 40)
			break
	if other == "":
		return "no other market on the map"
	ms = Rounds.markets(w, defs)
	for x in ms:
		if String(x.id) == HOME:
			m = x
	m.days = 10.0   # (neither short of food nor glutted: stone is the reason)
	var why: String = Rounds.reason(m)
	if why != "stone":
		return "the reason is %s, not stone (market %s)" % [why, m]
	var to: String = Rounds.target(m, why, ms)
	if to != other:
		return "the buyer goes to %s, not %s (which has stone)" % [to, other]
	return _problems(w)
