extends SceneTree
## The wider world (Slice 7, piece W): far settlements are founded once and by the seed
## (also for a world from before them); a far drought empties a store and sends migrants
## and rumour; gates with and without map.json's `gates`; a trader comes in by the gate,
## reaches the village, deals with its store, trades with the player, and leaves with the
## ledger exact throughout; a famine's trader pays dearly for food; a winter round is
## survived; the day step moves goods with no entity; a century of far days is cheap; and
## a saved world continues identically. tests/test_far.py runs it.
##   godot --headless --path game --script res://tools/check_far.gd -- --fixtures /abs/fixtures/saves

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Far := preload("res://sim/systems/far.gd")
const News := preload("res://sim/systems/news.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const AI := preload("res://sim/systems/ai.gd")
const Social := preload("res://sim/systems/social.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	fixtures = Args.parse().get("fixtures", "")
	var failed := 0
	for name in ["founded_once_and_by_the_seed", "an_old_world_gains_its_neighbours_once", "gates_with_and_without_the_map", "a_drought_empties_a_store_and_sends_migrants_and_word",
			"a_trader_comes_deals_trades_and_leaves", "a_famine_pays_dearly_for_food", "a_winter_round_is_survived",
			"the_day_step_moves_goods", "a_place_remembers_how_its_trader_was_met", "a_skip_takes_a_trader_off_the_road", "a_century_of_far_days_is_cheap", "a_saved_world_continues_identically",
			"a_starving_place_sends_a_band", "no_band_in_the_skip_or_from_a_fed_place"]:
		if OS.get_cmdline_user_args().has("--only") and not name in OS.get_cmdline_user_args():
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"founds": true})
	w.checks = true
	return w


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(e): return e.kind == kind)


func _stock(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


## Runs up to `hours`, an hour at a time (the player kept fed), until `done` says so.
## Returns the invariant problems seen, or ["never"] if `done` never came true.
func _until(w: World, hours: int, done: Callable) -> PackedStringArray:
	var out := PackedStringArray()
	for h in hours:
		Sim.run(w, defs, Clock.HOUR)
		var pc := w.pc_entity()
		for n in defs.ids("needs"):
			pc.needs[n] = 100.0
		out.append_array(Invariants.check(w, defs))
		if done.call():
			return out
	out.append("never")
	return out


## The first far place beyond a gate, made a comfortable place of one kind.
func _place(w: World, gate: String, kind: String) -> Dictionary:
	Far.ensure(w, defs)
	for p in w.far.places:
		if p.gate == gate:
			p.kind = kind
			p.cond = ""
			p.hungry = 0
			p.food = int(p.people) * 12 * Far.UNIT
			return p
	return {}


## Nothing but whole numbers, words, lists and tables: what a save carries exactly.
func _exact(v) -> bool:
	if v is Dictionary:
		for k in v:
			if not _exact(v[k]):
				return false
		return true
	if v is Array:
		return v.all(_exact)
	return v is int or v is String or v is bool


## The nearest open tile to a spot (walkable, nothing standing on it).
func _open_near(w: World, at: Vector2i) -> Vector2i:
	for r in 12:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := at + Vector2i(dx, dy)
				if w.map.walkable(q) and w.structure_at(q) == null:
					return q
	return w.map.spawn


func _count_everywhere(w: World, item: String) -> int:
	return int(Invariants.count_items(w).get(item, 0))


# --- founding --------------------------------------------------------------------------------

func founded_once_and_by_the_seed() -> String:
	var a := _world(7)
	var b := _world(7)
	var c := _world(8)
	for w in [a, b, c]:
		Sim.run(w, defs, Clock.HOUR)  # the first hour founds them
	if not a.far.has("places"):
		return "the first hour should found the far places"
	var cfg: Dictionary = defs.config.far
	var n: int = a.far.places.size()
	if n < int(cfg.count[0]) or n > int(cfg.count[1]):
		return "%d far places, outside %s" % [n, cfg.count]
	if JSON.stringify(a.far) != JSON.stringify(b.far):
		return "the same seed should found the same neighbours"
	if JSON.stringify(a.far.places) == JSON.stringify(c.far.places):
		return "another seed should found other neighbours"
	var names := {}
	var gates := {}
	for p in a.far.places:
		names[p.name] = true
		gates[p.gate] = true
		if not cfg.kinds.has(p.kind) or int(p.people) < int(cfg.people[0]) or int(p.days) < int(cfg.distance_days[0]) or int(p.days) > int(cfg.distance_days[1]):
			return "a far place is out of the data's ranges: %s" % [p]
	if names.size() != n:
		return "far places should have different names"
	for g in cfg.gates:
		if not gates.has(g):
			return "no far place lies beyond the %s gate" % g
	if not _exact(a.far):
		return "world.far should hold only whole numbers and words: %s" % [a.far]
	var before := JSON.stringify(a.far.places.map(func(p): return [p.id, p.name, p.kind, p.gate, p.size]))
	Far.ensure(a, defs)
	Sim.run(a, defs, 3 * Clock.HOUR)
	if JSON.stringify(a.far.places.map(func(p): return [p.id, p.name, p.kind, p.gate, p.size])) != before:
		return "the far places should be founded once"
	print("  seed 7: %s" % ", ".join(PackedStringArray(a.far.places.map(func(p): return "%s (%s, %s, %d days, %d people)" % [p.name, p.kind, p.gate, p.days, p.people]))))
	return ""


func an_old_world_gains_its_neighbours_once() -> String:
	if fixtures == "":
		return "run with -- --fixtures /abs/fixtures/saves"
	var path := fixtures.path_join("v11_conditions_owner.json")
	var worlds := []
	for i in 2:
		var r := Store.read_world_file(path, defs)
		if r.world == null:
			return "the v11 fixture should load: %s" % r.error
		var w: World = r.world
		if w.far.has("places"):
			return "a world from before the far places should load with none"
		Sim.run(w, defs, Clock.HOUR)
		if not w.far.has("places") or w.far.places.is_empty():
			return "an old world should gain its neighbours in its first hour"
		worlds.append(w)
	if JSON.stringify(worlds[0].far) != JSON.stringify(worlds[1].far):
		return "an old world should always gain the same neighbours"
	var w0: World = worlds[0]
	var names: String = JSON.stringify(w0.far.places.map(func(p): return p.name))
	Sim.run(w0, defs, 2 * Clock.HOUR)
	var d := Codec.to_dict(w0, defs, "t")
	var again: World = Codec.from_dict(JSON.parse_string(Codec.to_json(d)), defs).world
	Sim.run(again, defs, Clock.HOUR)
	if JSON.stringify(again.far.places.map(func(p): return p.name)) != names:
		return "saved and loaded, the neighbours should be the same ones"
	return ""


# --- gates -----------------------------------------------------------------------------------

func gates_with_and_without_the_map() -> String:
	var w := _world()
	var meta: Dictionary = defs.maps[w.map_id].meta
	var had: bool = meta.has("gates")
	var kept = meta.get("gates")
	meta.erase("gates")
	Far._gates.clear()
	var east := Far.gate_pos(w, defs, "east")
	var south := Far.gate_pos(w, defs, "south")
	print("  with no gates in the map: east %s, south %s" % [east, south])
	var msg := ""
	if east.x != w.map.width - 1 or south.y != w.map.height - 1:
		msg = "without gates, they should be on the east and south edges: %s %s" % [east, south]
	for g in [east, south]:
		if msg == "" and (not w.map.walkable(g) or Pathing.find(w.map, g, w.map.spawn).is_empty()):
			msg = "the gate at %s should be walkable and reach the homestead" % g
	# With gates in the map, those are the gates (one given: the other still falls back).
	var given := Vector2i(w.map.spawn.x + 4, w.map.spawn.y)
	meta["gates"] = [{"id": "east", "pos": [given.x, given.y]}]
	Far._gates.clear()
	if msg == "" and (not w.map.walkable(given) or Far.gate_pos(w, defs, "east") != given):
		msg = "a gate in map.json should be the gate (%s, got %s)" % [given, Far.gate_pos(w, defs, "east")]
	if msg == "" and Far.gate_pos(w, defs, "south") != south:
		msg = "a gate the map doesn't give should still be found on the edge"
	meta.erase("gates")
	if had:
		meta["gates"] = kept
		Far._gates.clear()
		for g in kept:
			var at := Vector2i(int(g.pos[0]), int(g.pos[1]))
			print("  the map's %s gate: %s" % [g.id, at])
			if msg == "" and w.map.walkable(at) and Far.gate_pos(w, defs, String(g.id)) != at:
				msg = "the map's own %s gate should be used" % g.id
			if msg == "" and Pathing.find(w.map, Far.gate_pos(w, defs, String(g.id)), w.map.spawn).is_empty():
				msg = "the map's %s gate should reach the homestead" % g.id
	Far._gates.clear()
	return msg


# --- hard seasons, migrants, rumour ------------------------------------------------------------

## Everyone who leaves comes down the road here (migrant_share 1): at the data's 0.25, whether
## one of the few who leave in 60 days came this way was the seed's luck, and any change to
## what draws on the world's RNG first (the peoples' draws) could make it miss.
func a_drought_empties_a_store_and_sends_migrants_and_word() -> String:
	var share = defs.config.far.migrant_share
	defs.config.far.migrant_share = 1.0
	var msg := _drought_scenario()
	defs.config.far.migrant_share = share
	return msg


func _drought_scenario() -> String:
	var w := _world()
	Far.ensure(w, defs)
	var cal: Dictionary = defs.config.calendar
	w.time = (int(cal.season_days) + 1) * Clock.DAY + 6 * Clock.HOUR  # summer
	var p: Dictionary = w.far.places[0]
	var other: Dictionary = w.far.places[1]
	var people_before: int = p.people
	p.food = int(p.people) * 2 * Far.UNIT
	for q in w.far.places:
		q["band_at"] = w.time + 1000 * Clock.DAY  # (this is about those who leave one by one: no band, 0.19)
	for place in ["homestead", "brackenford"]:  # room and food for one more
		_stock(w, Raids.store_in(w, Places.area(w, place)).storage, "dried_berries", 2000)
	var emptied := -1
	for d in 60:
		w.time += Clock.DAY
		p.season = Clock.day(w.time) / int(cal.season_days)  # the drought goes on (no new roll)
		p.cond = "drought"
		p.cond_at = 1
		if emptied >= 0:
			p.food = 0
		Far.day(w, defs, false)
		w.far.due = {}
		if emptied < 0 and int(p.food) == 0 and int(p.hungry) > 0:
			emptied = d
		if not _events(w, "joined").is_empty():
			break
	if emptied < 0 or emptied > 6:
		return "a drought should empty a store with two days in it (emptied on day %d)" % emptied
	if int(p.people) >= people_before:
		return "people should leave a hungry far place"
	var joined := _events(w, "joined")
	if joined.is_empty():
		return "someone leaving a hungry far place should come down the road"
	var ev: Dictionary = joined[0]
	var who = w.entities.get(int(ev.who[0]))
	if ev.data.get("from_name", "") != p.name or who == null or Places.home_id(w, who) != String(ev.data.place) or who.bed == null:
		return "the migrant should be taken in, with a bed, and say where from: %s" % [ev]
	if not Invariants.check(w, defs).is_empty():
		return "%s" % Invariants.check(w, defs)
	# Word (0.38, systems/news.gd): the migrant carries their far home's troubles and prices,
	# and their new housemates hear them of an evening.
	w._defs = defs
	w.entities[w.homestead].ai["news_seen"] = int(ev.t) - 60
	News.hour(w, defs)
	var carried: Array = who.ai.get("news", [])
	if not carried.any(func(it): return it.k == "far_empty" and it.p == "far:%d" % int(p.id)):
		return "the migrant should carry word of the empty store: %s" % [carried]
	if not carried.any(func(it): return it.k == "far_hard" and it.s == "drought"):
		return "and of the drought"
	if not carried.any(func(it): return it.k == "prices" and it.p == "far:%d" % int(p.id)):
		return "and what things cost there"
	if carried.any(func(it): return String(it.p) == "far:%d" % int(other.id)):
		return "nothing of a place nobody came from"
	return ""


# --- a trader on the map -----------------------------------------------------------------------

func a_trader_comes_deals_trades_and_leaves() -> String:
	var w := _world()
	Sim.run(w, defs, Clock.HOUR)
	var p := _place(w, "east", "ironworks")
	var pc := w.pc_entity()
	# The first call is the village nearest the gate: Eastmere since the land grew (0.16), Brackenford before.
	var first := "eastmere" if w.map.places.any(func(pl): return pl.id == "eastmere") else "brackenford"
	var store: Dictionary = Raids.store_in(w, Places.area(w, first))
	if Inventory.count(store.storage, "coin") < 20:
		_stock(w, store.storage, "coin", 20)  # something to buy iron with
	var iron_store: int = Places.count_at(w, defs, Places.area(w, first), "iron")   # 0.70: the place's stores (with the new crops' seed the first is full: the iron goes where there's room, as 0.58 has it)
	var coin_store: int = Places.count_at(w, defs, Places.area(w, first), "coin")
	var iron_world: int = _count_everywhere(w, "iron")
	w.far.due = {"from": int(p.id), "at": w.time}
	var bad := _until(w, 2, func(): return Far.trader(w) != null)
	if not bad.is_empty():
		return "a trader who is due should arrive: %s" % bad
	var t = Far.trader(w)
	var came := _events(w, "trader_came")
	if came.size() != 1 or came[0].data.home != p.name or int(came[0].who[0]) != t.id:
		return "trader_came should say who and where from: %s" % [came]
	# (An hour's travel is sixty tiles: they may already be at the village and have dealt.)
	var carried: int = Inventory.count(t.inventory, "iron")
	for ev in _events(w, "trader_dealt"):
		carried += int(ev.data.sold.get("iron", 0))
	if carried < 2 or Inventory.count(t.inventory, "coin") <= 0:
		return "an ironworks' trader should carry iron and coin: %s" % [t.inventory]
	if _count_everywhere(w, "iron") != iron_world + carried or int(w.ledger.get("iron", 0)) != iron_world + carried:
		return "a trader's goods should enter the ledger when they come onto the map"
	if t.tier != 2 or t.persistent:
		return "far from the player a trader travels in the settlement tier, and is ephemeral (tier %d)" % t.tier
	var coin_world: int = _count_everywhere(w, "coin")
	if _events(w, "trader_at").is_empty():
		bad = _until(w, 8, func(): return not _events(w, "trader_at").is_empty())
		if not bad.is_empty():
			return "the trader should reach the village: %s (at %s)" % [bad, t.pos]
	if _events(w, "trader_at")[0].data.place != first or not Places.area(w, first).grow(2).has_point(t.pos):
		return "the trader's first call should be %s, the village nearest the gate (at %s; called at %s)" % [first, t.pos, _events(w, "trader_at")[0].data.place]
	var dealt := _events(w, "trader_dealt")
	if dealt.size() != 1 or int(dealt[0].data.sold.get("iron", 0)) < 1:
		return "the trader should sell the village iron: %s" % [dealt]
	if Places.count_at(w, defs, Places.area(w, first), "iron") != iron_store + int(dealt[0].data.sold.iron) or Places.count_at(w, defs, Places.area(w, first), "coin") >= coin_store:
		return "the village's stores should gain the iron and pay coin for it"
	if _count_everywhere(w, "coin") != coin_world or _count_everywhere(w, "iron") != iron_world + carried - _iron_forged(w):   # (0.49: a far village's smith may forge the iron it bought the same day)
		return "a deal moves things; it makes and destroys nothing (coin %d, was %d; iron %d, was %d + %d carried, %d forged)" % [
				_count_everywhere(w, "coin"), coin_world, _count_everywhere(w, "iron"), iron_world, carried, _iron_forged(w)]
	print("  at the first village: sold %s, bought %s; the stores' coin %d -> %d" % [dealt[0].data.sold, dealt[0].data.bought, coin_store, Places.count_at(w, defs, Places.area(w, first), "coin")])
	# On to the player's home, where the dealing is the player's to do.
	bad = _until(w, 120, func(): return _events(w, "trader_at").any(func(e): return e.data.place == "homestead"))
	if not bad.is_empty():
		return "the trader should come on to the homestead: %s (at %s, %s)" % [bad, t.pos, t.ai.trader]
	if t.tier != 1:
		return "the trader should be at the homestead, in the bubble (tier %d at %s)" % [t.tier, t.pos]
	if _events(w, "trader_dealt").any(func(e): return e.data.get("place", "") == "homestead") or _events(w, "trader_dealt").size() > _events(w, "trader_at").size() - 1:
		return "a trader doesn't help themselves to the player's store"
	t.action = null
	pc.action = null
	pc.pos = Places.free_beside(w, Rect2i(t.pos, Vector2i.ONE), pc.pos)
	_stock(w, pc.inventory, "coin", 10)
	_stock(w, pc.inventory, "dried_meat", 4)
	if absf(Trade.value(w, defs, t, "iron") - Far.worth(defs, p, "iron")) > 1e-9 or Trade.value(w, defs, t, "iron") >= Trade.base_worth(defs, "iron"):
		return "a trader should value by their home: iron is cheap from an ironworks"
	if Trade.value(w, defs, t, "dried_meat") <= Trade.base_worth(defs, "dried_meat"):
		return "a trader's home wants dried meat: it should be worth more to them than its plain worth"
	var stocked := 0
	if Inventory.count(t.inventory, "iron") == 0:
		_stock(w, t.inventory, "iron", 1)  # two villages on the way may have bought it all (0.16: Eastmere, then Brackenford)
		stocked = 1  # 0.30: and then it is one more in the world than the trader brought (this run takes this branch now)
	var iron_left: int = Inventory.count(t.inventory, "iron")
	var err := Commands.apply(w, defs, {"type": "trade", "of": t.id, "give": {"coin": 1}, "take": {"iron": 1}})   # (0.50.3: a coin is worth 8, an iron 5)
	if err != "" or w.events[-1].kind != "reply" or w.events[-1].data.kind != "agreed":
		return "the trader should sell iron for coin through the Trade command: %s %s" % [err, w.events[-1]]
	if Inventory.count(pc.inventory, "iron") != 1 or Inventory.count(t.inventory, "iron") != iron_left - 1 or Inventory.count(pc.inventory, "coin") != 9:
		return "the trade should move the iron and the coin"
	var more: int = maxi(0, 3 - Inventory.count(t.inventory, "iron"))   # (1.7: that may have been their last, and a root is fair for one)
	if more > 0:
		_stock(w, t.inventory, "iron", more)
		stocked += more
	_stock(w, pc.inventory, "roots", 1)
	err = Commands.apply(w, defs, {"type": "trade", "of": t.id, "give": {"roots": 1}, "take": {"iron": 3}})   # (1.7, own_gear_not_for_sale: the cloak they wear isn't theirs to sell on a round)
	if err != "" or w.events[-1].data.kind != "declined":
		return "the trader shouldn't give iron away for a root: %s %s" % [err, w.events[-1]]
	bad = _until(w, 60, func(): return not _events(w, "trader_left").is_empty())
	if not bad.is_empty():
		return "the trader should stay a day and leave by the gate: %s (at %s, %s)" % [bad, t.pos, t.ai.trader]
	if w.entities.has(t.id) or not w.far.trader.is_empty() or Far.trader(w) != null:
		return "a trader who has left should be gone from the world"
	var iron_now: int = _count_everywhere(w, "iron")
	if int(w.ledger.get("iron", 0)) != iron_now or iron_now != iron_world + carried + stocked - (iron_left - 1 + more) - _iron_forged(w):
		return "what a trader carries away should leave the ledger (iron: %d in the world, %d in the ledger)" % [iron_now, int(w.ledger.get("iron", 0))]
	var hours: float = float(_events(w, "trader_left")[0].t - came[0].t) / Clock.HOUR
	print("  the round took %.0f hours; left with the ledger exact" % hours)
	if w.bonds.any(func(b): return b.a == t.id or b.b == t.id) or w.opinions.keys().any(func(k): return k.x == t.id or k.y == t.id):
		return "nothing should point at a trader who has gone"
	return ""


func a_famine_pays_dearly_for_food() -> String:
	var w := _world()
	var fed := _place(w, "east", "grainland")
	var hungry: Dictionary = fed.duplicate(true)
	hungry.food = 0
	hungry.hungry = 5
	var a := Far.worth(defs, fed, "dried_meat")
	var b := Far.worth(defs, hungry, "dried_meat")
	if b < a * 2.0:
		return "food should be worth far more to a hungry place (%.2f against %.2f)" % [b, a]
	if Far.worth(defs, hungry, "coin") != Far.worth(defs, fed, "coin"):
		return "coin is worth the same to everyone"
	var full := Far._pack(w, defs, fed)
	var bare := Far._pack(w, defs, hungry)
	if Inventory.count(full.stacks, "barley") <= 0 or Inventory.count(bare.stacks, "barley") != 0:
		return "grain country sells barley, but not in a famine"
	if Inventory.count(full.stacks, "handcart") != 1:
		return "a trader sets out with a handcart (0.36)"
	var limit: float = float(defs.config.person.carry_weight) * Inventory.carry_mult(defs, full.stacks)
	if Inventory.weight(defs, full.stacks) > limit * 0.8:
		return "a trader's pack should leave room to buy (%.1f kg of %.0f)" % [Inventory.weight(defs, full.stacks), limit]
	# The hungry place's trader buys the village's spare food; a fed one doesn't.
	var store: Dictionary = Raids.store_in(w, Places.area(w, "brackenford"))
	_stock(w, store.storage, "dried_meat", 300)
	_stock(w, bare.stacks, "coin", 40)
	for st in bare.stacks:
		w.ledger_change(st.item, int(st.qty))
	w.ledger_change("coin", -40)  # (stocked above: entered once)
	var food_before: float = AI.food_in(defs, store.storage)
	var res := Far._deal(w, defs, bare.stacks, bare.kit, limit, hungry, "brackenford")
	var bought_food := 0.0
	for item in res.get("bought", {}):
		bought_food += float(defs.get_def("items", item).get("properties", {}).get("nutrition", 0.0)) * int(res.bought[item])
	if bought_food <= 0.0 or AI.food_in(defs, store.storage) >= food_before:
		return "a famine's trader should buy the village's spare food: %s" % [res]
	var kept: float = Raids.members(w, "brackenford").size() * Raids.per_day_food(defs) * float(defs.config.far.trader.keep_food_days)
	if AI.food_in(defs, store.storage) < kept - 1e-6:
		return "a village shouldn't sell the food it needs itself"
	Far._carry_home(defs, hungry, bare.stacks, bare.kit)
	if int(hungry.food) <= 0:
		return "the food a trader takes home should fill the far store"
	return ""


func a_winter_round_is_survived() -> String:
	var w := _world()
	Sim.run(w, defs, Clock.HOUR)
	var cal: Dictionary = defs.config.calendar
	w.time = (3 * int(cal.season_days) + 2) * Clock.DAY + 7 * Clock.HOUR  # deep winter
	for place in ["homestead", "brackenford", "hermitage"]:  # the villages are not this check's business
		var s = Raids.store_in(w, Places.area(w, place))
		if s != null:
			_stock(w, s.storage, "dried_meat", 300)
			_stock(w, s.storage, "firewood", 300)
	# 0.50: the jump to deep winter burned every hearth out at once, which play never does:
	# the villages' fires are lit as their households would have kept them
	for s in w.structures:
		if defs.get_def("structures", s.type).has("burns") and not defs.get_def("structures", s.type).get("lamp", false):
			s["fuel"] = maxf(float(s.get("fuel", 0.0)), 24.0)
	w.index_structures(defs)
	var p := _place(w, "east", "hunters")
	var pc := w.pc_entity()
	pc.pos = _open_near(w, Places.area(w, "hermitage").get_center())  # out of everyone's way
	_stock(w, pc.inventory, "hide_cloak", 1)
	_stock(w, pc.inventory, "wool_cloak", 1)
	Sim.run(w, defs, Clock.HOUR)
	w.far.due = {"from": int(p.id), "at": w.time}
	var seen := {"t": null, "worst": 100.0}  # (a lambda keeps its own copy of a local: a table is shared)
	var bad := _until(w, 110, func():
		if seen.t == null:
			seen.t = Far.trader(w)
		if seen.t != null and w.entities.has(seen.t.id):
			seen.worst = minf(seen.worst, float(seen.t.needs.get("warmth", 100.0)))
		return not _events(w, "trader_left").is_empty() or (seen.t != null and not seen.t.alive))
	var t = seen.t
	if t == null or not t.alive:
		return "a trader should come through a winter round alive (%s)" % [t.cause if t != null else "never came"]
	if not bad.is_empty():
		return "%s (trader %s at %s)" % [bad, t.ai.get("trader"), t.pos]
	if t.tier != 2 and _events(w, "trader_at").size() < 2:
		return "this round should have been made away from the player"
	print("  a winter round, all of it away from the player: %d stops, warmth never below %.0f" % [_events(w, "trader_at").size(), seen.worst])
	return ""


# --- the day step ------------------------------------------------------------------------------

func the_day_step_moves_goods() -> String:
	var w := _world()
	Sim.run(w, defs, Clock.HOUR)
	var p := _place(w, "east", "ironworks")
	# 0.50.3: a coin is worth 8, so a trader's iron goes in lots of a whole coin's worth, and the
	# first village on the road may take it all: the villages' stores together gain the iron.
	# 0.58: iron has a place of its own (a forge keeps it), so the villages' goods are counted in
	# every store they have, not the home store alone.
	var areas: Array = [Places.area(w, "brackenford"), Places.area(w, "eastmere")]
	var home: Dictionary = Raids.store_in(w, Places.area(w, "homestead"))
	var iron: int = areas.reduce(func(a, r): return a + Places.count_at(w, defs, r, "iron"), 0)
	var coin: int = areas.reduce(func(a, r): return a + Places.count_at(w, defs, r, "coin"), 0)
	# 0.89: every trader brings a few remedies, worth double to a village with nobody to brew, so
	# the coin may go on those instead of the iron: either counts as goods moved.
	var doses := func(r): return Places.stock(w, defs, r).reduce(func(a, st): return a + (int(st.qty) if defs.get_def("items", st.item).has("remedy") else 0), 0)
	var remedies: int = areas.reduce(func(a, r): return a + doses.call(r), 0)
	var home_before := JSON.stringify(home.storage.filter(func(s): return s.item in ["iron", "coin", "axe", "knife"]))
	Skip.begin(w, defs)
	w.far.due = {"from": int(p.id), "at": w.time}
	Chronicle.day(w, defs)
	var came := _events(w, "trader_came")
	if came.is_empty() or not came[0].data.get("passed", false) or came[0].data.home != p.name:
		return "the day step should make the visit at once: %s" % [came]
	var iron_now: int = areas.reduce(func(a, r): return a + Places.count_at(w, defs, r, "iron"), 0)
	var coin_now: int = areas.reduce(func(a, r): return a + Places.count_at(w, defs, r, "coin"), 0)
	var remedies_now: int = areas.reduce(func(a, r): return a + doses.call(r), 0)
	if (iron_now <= iron and remedies_now <= remedies) or coin_now >= coin:
		return "the day step's visit should leave the villages iron or remedies and take coin (iron %d -> %d, remedies %d -> %d, coin %d -> %d)" % [iron, iron_now, remedies, remedies_now, coin, coin_now]
	if JSON.stringify(home.storage.filter(func(s): return s.item in ["iron", "coin", "axe", "knife"])) != home_before:
		return "the day step's trader shouldn't deal with the player's home"
	if Far.trader(w) != null or not w.far.due.is_empty() or w.entities.values().any(func(x): return x.ai.has("trader")):   # (0.49: not a count of entities: a feral kid or a migrant is no trader)
		return "the day step's visit needs no trader on the map (trader %s, due %s)" % [Far.trader(w) != null, w.far.due]
	var problems := Invariants.check(w, defs)
	if not problems.is_empty():
		return "%s" % problems
	# Two years of it: traders come and go, the ledger stays exact, the far state stays whole.
	var visits := 0
	Chronicle.run_days(w, defs, 2 * Clock.year_days(defs.config.calendar), func(d):
		if d % 10 == 0 and problems.is_empty():
			problems = Invariants.check(w, defs))
	visits = _events(w, "trader_came").size()
	if not problems.is_empty():
		return "%s" % problems
	if not _exact(w.far):
		return "world.far should stay whole numbers and words"
	print("  two years in the day step: %d visits in the last %d days; far people %s" % [visits, World.KEEP_DAYS, w.far.places.map(func(q): return int(q.people))])
	return ""


## 0.30: a far place remembers how its trader was met: the next one arrives thinking that
## of the player, and its traders come more often.
func a_place_remembers_how_its_trader_was_met() -> String:
	var w := _world()
	Sim.run(w, defs, Clock.HOUR)
	var p := _place(w, "east", "ironworks")
	var pc := w.pc_entity()
	if Far.standing(w, p) != 0:
		return "a place nobody has dealt with has no standing"
	w.far.due = {"from": int(p.id), "at": w.time}
	var bad := _until(w, 2, func(): return Far.trader(w) != null)
	if not bad.is_empty():
		return "a trader who is due should arrive: %s" % bad
	var t = Far.trader(w)
	if Social.opinion(w, t.id, pc.id) != 0.0:
		return "the first trader from a place is a stranger"
	Social.shift(w, t.id, pc.id, 33.0)   # chats, favours, fair dealing
	Far._depart(w, defs, t)
	if int(p.get("regard", 0)) != 33 or Far.standing(w, p) != 33:
		return "what the trader went home thinking is the place's regard: %s" % [p.get("regard")]
	var saved: Dictionary = Codec.to_dict(w, defs, "test")
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(saved, "", true, true)), defs).world
	if Far.standing(again, _place(again, "east", "ironworks")) != 33:
		return "the standing should be saved with the world"
	w.far.due = {"from": int(p.id), "at": w.time}
	bad = _until(w, 2, func(): return Far.trader(w) != null)
	if not bad.is_empty():
		return "the next trader should arrive: %s" % bad
	var t2 = Far.trader(w)
	if absf(Social.opinion(w, t2.id, pc.id) - 33.0) > 1.0:
		return "the next trader should arrive thinking what the last went home thinking, thinks %s" % Social.opinion(w, t2.id, pc.id)
	var came := _events(w, "trader_came")
	if int(came[-1].data.get("standing", 0)) != 33:
		return "trader_came should carry the standing"
	var problems := Invariants.check(w, defs)
	return "" if problems.is_empty() else "%s" % [problems]


func a_skip_takes_a_trader_off_the_road() -> String:
	var w := _world()
	Sim.run(w, defs, Clock.HOUR)
	var p := _place(w, "east", "weavers")
	w.far.due = {"from": int(p.id), "at": w.time}
	var bad := _until(w, 3, func(): return Far.trader(w) != null)
	if not bad.is_empty():
		return "%s" % bad
	var t = Far.trader(w)
	Skip.begin(w, defs)
	Chronicle.day(w, defs)
	if w.entities.has(t.id) or not w.far.trader.is_empty() or _events(w, "trader_left").is_empty():
		return "a skip should finish a trader's round and see them off"
	var problems := Invariants.check(w, defs)
	return "" if problems.is_empty() else "%s" % problems


func a_century_of_far_days_is_cheap() -> String:
	var w := _world(11)
	Far.ensure(w, defs)
	Skip.begin(w, defs)
	var cfg: Dictionary = defs.config.far
	var days: int = 100 * Clock.year_days(defs.config.calendar)
	var t0 := Time.get_ticks_usec()
	var hungry_days := 0
	var hard := 0
	var visits := 0
	var low := 1 << 30
	var high := 0
	var empty := 0
	for d in days:
		w.time += Clock.DAY
		var n: int = w.events.size()
		Far.day(w, defs, true)
		visits += w.events.size() - n
		for p in w.far.places:
			hungry_days += 1 if int(p.hungry) > 0 else 0
			hard += 1 if p.cond != "" else 0
			empty += 1 if int(p.people) <= 0 else 0
			low = mini(low, int(p.people))
			high = maxi(high, int(p.people))
	var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	var place_days: int = days * w.far.places.size()
	print("  100 years of far days in %.0f ms (%d places): hungry %.1f%% of place-days, a hard season %.1f%%, abandoned %.1f%%; people %d..%d; %d events (visits and migrants)" % [
			ms, w.far.places.size(), 100.0 * hungry_days / place_days, 100.0 * hard / place_days, 100.0 * empty / place_days, low, high, visits])
	if not _exact(w.far):
		return "world.far should stay whole numbers and words"
	var problems := Invariants.check(w, defs)
	if not problems.is_empty():
		return "%s" % problems
	if hungry_days == 0 or hungry_days * 4 > place_days:
		return "far places should go hungry sometimes, not never and not always (%d of %d place-days)" % [hungry_days, place_days]
	if visits < 100 or high > int(cfg.people[1]) * 2:
		return "a century should see traders, and no place grow without end (%d events, %d people)" % [visits, high]
	return "" if ms < 20000.0 else "a century of far days took %.0f ms" % ms


# --- saving --------------------------------------------------------------------------------------

func a_saved_world_continues_identically() -> String:
	var dir := ProjectSettings.globalize_path("user://check_far_tmp")
	var st := Store.new(dir)
	st.wipe()
	var w := _world(5)
	Sim.run(w, defs, Clock.HOUR)
	var p := _place(w, "east", "ironworks")
	var other: Dictionary = w.far.places[1]
	other.cond = "drought"
	other.cond_at = w.time
	other.traveller = w.time
	w.far.due = {"from": int(p.id), "at": w.time}
	Sim.run(w, defs, 2 * Clock.HOUR)
	if Far.trader(w) == null:
		return "the trader should be on the road at the save"
	st.save(w, defs, "t")
	var w2: World = st.load_world(defs).world
	w2.checks = true
	st.wipe()
	if JSON.stringify(w2.far) != JSON.stringify(w.far):
		return "world.far should come back as it was saved"
	var t2 = Far.trader(w2)
	if t2 == null or JSON.stringify(t2.ai.trader) != JSON.stringify(Far.trader(w).ai.trader):
		return "the trader's round should come back as it was saved"
	for x in [w, w2]:
		var bad := _until(x, 30, func(): return false)  # into the stay, across a day change
		if bad.size() != 1:  # ("never": it ran the whole stretch)
			return "%s" % bad
	if _events(w, "trader_dealt").is_empty():
		return "the stretch after the save should include the trader's dealings"
	var a := Codec.to_dict(w, defs, "t")
	var b := Codec.to_dict(w2, defs, "t")
	a.erase("saved_at_utc")
	b.erase("saved_at_utc")
	return "" if Codec.to_json(a) == Codec.to_json(b) else "a trader's round should replay the same from a save"


# --- trouble (0.19) --------------------------------------------------------------------------

## A far place beyond a gate, starving: no food, hungry a fortnight, in a drought that goes on.
func _starving(w: World, gate: String) -> Dictionary:
	Far.ensure(w, defs)
	for p in w.far.places:
		if p.gate == gate:
			p.people = 20
			p.size = 20
			p.food = 0
			p.hungry = 14
			return p
	return {}


func _far_days(w: World, p: Dictionary, days: int, done: Callable) -> void:
	var cal: Dictionary = defs.config.calendar
	for d in days:
		w.time += Clock.DAY
		for q in w.far.places:
			q.season = Clock.day(w.time) / int(cal.season_days)  # no new roll for the weather
		p.food = 0
		p.hungry = maxi(int(p.hungry), 14)
		Far.day(w, defs, false)
		w.far.due = {}
		if done.call():
			return


func a_starving_place_sends_a_band() -> String:
	var w := _world()
	var p := _starving(w, "south")
	if p.is_empty():
		return "no far place beyond the south gate"
	var people: int = int(p.people)
	var before: int = w.entity_ids().size()
	_far_days(w, p, 120, func(): return not _events(w, "far_band").is_empty())
	var ev := _events(w, "far_band")
	if ev.is_empty():
		return "a place starving for months should send a band"
	var n: int = int(ev[0].data.count)
	var b: Dictionary = defs.config.far.band
	if n < int(b.size[0]) or n > int(b.size[1]) or ev[0].who.size() != n:
		return "the band should be %s strong, was %d" % [b.size, n]
	if int(p.people) > people - n:
		return "those who came should have left the far place (%d -> %d, %d came)" % [people, int(p.people), n]
	var gate := Far.gate_pos(w, defs, "south")
	var bands := Far.far_bands(w)
	if bands.size() != 1:
		return "they should be one band on the map, tagged as from afar: %d" % bands.size()
	var g = bands[0]
	if g.pos == null or (Vector2(g.pos) - Vector2(gate)).length() > 90.0:
		return "they should camp within reach of their gate (camp %s, gate %s)" % [g.pos, gate]
	var hunger := Trade.need_for(defs, "nutrition")
	for id in ev[0].who:
		var e = w.entities[int(id)]
		if Groups.group_of(w, e) != g or e.ai.has("wandering"):
			return "%s should be of the band" % e.name
		if float(e.needs[hunger]) > float(b.arrive_food) + 0.01:
			return "%s should arrive hungry" % e.name
	if _events(w, "band_formed").is_empty():
		return "the band's forming should be in the record"
	var prob := Invariants.check(w, defs)
	if not prob.is_empty():
		return str(prob)
	if not _exact(w.far):
		return "the far table should stay whole numbers and words"
	# No second band while this one is on the map, however long the hunger lasts.
	for q in w.far.places:
		q.people = 20
	p["band_at"] = -1000000000
	_far_days(w, p, 60, func(): return _events(w, "far_band").size() > 1)
	if _events(w, "far_band").size() != 1:
		return "one far band on the map at a time"
	# And the world runs on with them in it.
	var probs := _until(w, 72, func(): return false)
	probs.remove_at(probs.size() - 1)
	return "" if probs.is_empty() else str(probs.slice(0, 3))


func no_band_in_the_skip_or_from_a_fed_place() -> String:
	var w := _world()
	var p := _starving(w, "east")
	if p.is_empty():
		return "no far place beyond the east gate"
	w.skipping = true
	_far_days(w, p, 120, func(): return not _events(w, "far_band").is_empty())
	if not _events(w, "far_band").is_empty():
		return "no far bands during a skip"
	w.skipping = false
	var w2 := _world()
	Far.ensure(w2, defs)
	var cal: Dictionary = defs.config.calendar
	for d in 200:
		w2.time += Clock.DAY
		for q in w2.far.places:
			q.season = Clock.day(w2.time) / int(cal.season_days)
			q.cond = ""
			q.hungry = 0
			q.food = int(q.people) * 12 * Far.UNIT
		Far.day(w2, defs, false)
		w2.far.due = {}
	return "" if _events(w2, "far_band").is_empty() else "a fed place sends no band"


## Iron the villages' smiths used up while the trader was about (0.30: less what skill saved).
func _iron_forged(w: World) -> int:
	var n := 0
	for ev in _events(w, "made"):
		for inp in defs.get_def("processes", String(ev.data.process)).get("inputs", []):
			if inp.item == "iron":
				n += int(inp.qty) - (1 if String(ev.data.get("saved", "")) == "iron" else 0)
	return n
