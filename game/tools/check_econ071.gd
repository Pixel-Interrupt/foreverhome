extends SceneTree
## 0.71: pricing by need (sim/systems/pricing.gd; playtest: "ECONOMICS OVERHAUL: pricing by need").
## Food on the turn sells poorly and food past what a household could eat before it rots for
## next to nothing; a full larder pays less for each more (a lot priced unit by unit, and a deal
## with a carrier the same); the second copy of a plan is worth less, and less again to someone
## who knows it; a household pays more for stone for the house it wants, feed its herd is short
## of, and a food it hasn't had; one rule whoever trades (a villager's offer is weighed as the
## player's); the reasons in words. tests/test_econ071.py runs it. Prints PASS/FAIL per scenario,
## then "ALL PASS" or "FAILED n"; `-- --only <name>` runs one.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Pricing := preload("res://sim/systems/pricing.gd")
const Far := preload("res://sim/systems/far.gd")
const Calligraphy := preload("res://sim/systems/calligraphy.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Social := preload("res://sim/systems/social.gd")
const Help := preload("res://view/help.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var names := ["food_on_the_turn_sells_poorly", "food_they_cannot_eat_in_time_is_worth_little", "a_seller_parts_cheaply_with_its_glut",
			"a_full_larder_pays_less_for_each_more", "a_lot_is_priced_unit_by_unit", "a_deal_with_a_carrier_diminishes",
			"a_second_copy_of_a_plan_is_worth_less", "a_trader_buys_spare_copies_cheap",
			"stone_for_the_house_they_want", "feed_their_herd_is_short_of", "a_food_they_have_not_had",
			"a_villager_is_weighed_as_the_player", "the_reasons_in_words", "coin_is_coin"]
	var only := String(Args.parse().get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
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
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	Priorities._cache.clear()
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _beside(w: World, a, b) -> void:
	a.pos = b.pos + Vector2i(1, 0) if w.map.walkable(b.pos + Vector2i(1, 0)) else b.pos + Vector2i(-1, 0)
	a.action = null
	b.action = null
	a.tier = 1
	b.tier = 1


func _give(w: World, stacks: Array, item: String, qty: int, spoil := 0.0) -> void:
	Inventory.add(stacks, item, qty, spoil)
	w.ledger_change(item, qty)


## Empties a pack through the ledger.
func _empty(w: World, e) -> void:
	for st in e.inventory:
		w.ledger_change(st.item, -int(st.qty))
	e.inventory = []


func _home_stacks(w: World, e) -> Array:
	return Places.stores(w, defs, Places.area(w, Places.home_id(w, e))).map(func(s): return s.storage)


## Empties every store of a household of `pred`'s items (through the ledger).
func _drain(w: World, e, pred: Callable) -> void:
	for stacks in _home_stacks(w, e):
		for s in stacks.duplicate():
			if pred.call(String(s.item)):
				w.ledger_change(s.item, -int(s.qty))
				stacks.erase(s)


func _is_food(item: String) -> bool:
	return float(defs.get_def("items", item).get("properties", {}).get("nutrition", 0.0)) > 0.0


func _first_store(w: World, e) -> Array:
	return Places.store(w, defs, e, Places.area(w, Places.home_id(w, e))).storage


func _mean(a: Array, from: int, to: int) -> float:
	var s := 0.0
	for i in range(from, to):
		s += float(a[i])
	return s / maxf(1.0, float(to - from))


func _lot(w: World, e, key: String, n: int, receiving: bool, lists: Array) -> Dictionary:
	Priorities._cache.clear()
	return Pricing.lot(w, defs, e, key, n, receiving, lists)


# --- 1. food near spoiling --------------------------------------------------------------------

## What is left of food is what it is worth, unit by unit on the stacks that would move; on the
## turn says so.
func food_on_the_turn_sells_poorly() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	_beside(w, pc, orrin)
	var keeps := float(defs.get_def("items", "roots").spoilage.fresh_for_hours)
	_empty(w, pc)
	_give(w, pc.inventory, "roots", 3)
	var fresh: Dictionary = Trade.appraise(w, defs, pc, orrin, {"roots": 3}, {})
	_empty(w, pc)
	_give(w, pc.inventory, "roots", 3, keeps * 0.9)
	var turned: Dictionary = Trade.appraise(w, defs, pc, orrin, {"roots": 3}, {})
	if float(turned.give) > 0.35 * float(fresh.give):
		return "three roots nine-tenths of the way to rotting should fetch under 0.35 of fresh ones: %.2f against %.2f" % [turned.give, fresh.give]
	if String(turned.lines.get("roots", "")) != Pricing.WORDS.turn:
		return "the line should say it's on the turn: %s" % [turned.lines]
	if not String(turned.why).contains("on the turn"):
		return "the table's reason: %s" % turned.why
	return ""


## Food is worth the floor past what the household could eat before that stack turns: a sack of
## berries a few hours from rotting is mostly worth nothing to a household of two.
func food_they_cannot_eat_in_time_is_worth_little() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var orrin = _who(w, "Orrin")
	var keeps := float(defs.get_def("items", "berries").spoilage.fresh_for_hours)
	_empty(w, pc)   # (a kit's berries would merge with these, their age averaged)
	orrin.ai["ate"] = {"berries": Clock.day(w.time)}   # (no change of food for them: see a_food_they_have_not_had)
	_give(w, pc.inventory, "berries", 60, keeps - 6.0)   # six hours left
	var l := _lot(w, orrin, "berries", 60, true, [pc.inventory])
	var rot := float(defs.config.trade.rot_floor)
	var floored := 0
	for u in l.units:
		if float(u) <= float(l.units[0]) * rot + 1e-9:
			floored += 1
	var hh := Pricing._household(w, defs, orrin)
	var can := int(floor(Pricing.room(w, defs, hh, "berries", 6.0)))
	if floored != 60 - can or can >= 30:
		return "past the %d berries a household of %d could eat in six hours, 60 berries about to turn should be worth the floor: %d floored (%s)" % [can, hh[1], floored, l.units]
	if float(l.units[0]) <= float(l.units[-1]):
		return "the first berries (eaten in time) should be worth more than the last: %s" % [l.units]
	if String(l.why) != "rot":
		return "the reason: %s" % l.why
	# the same berries fresh: they'd eat more of them in time (berries keep three days)
	var pc2 := []
	Inventory.add(pc2, "berries", 60)
	var lf := _lot(w, orrin, "berries", 60, true, [pc2])
	if float(lf.sum) <= 2.0 * float(l.sum):
		return "fresh berries should be worth well over twice the turning ones: %.2f against %.2f" % [lf.sum, l.sum]
	return ""


## The seller's own glut (perishable food past what it could eat before it turns) goes first, cheap.
func a_seller_parts_cheaply_with_its_glut() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var store := _first_store(w, orrin)
	var lean := _lot(w, orrin, "berries", 5, false, [store])
	_give(w, store, "berries", 400)
	var glut := _lot(w, orrin, "berries", 5, false, [store])
	if float(glut.sum) >= 0.5 * float(lean.sum):
		return "five of 400 berries that would rot on the shelf should part for under half of what five cost from a lean store: %.2f against %.2f" % [glut.sum, lean.sum]
	return "" if String(glut.why) == "rot" else "the reason: %s" % glut.why


# --- 2. diminishing returns -------------------------------------------------------------------

## A larder past plenty wants each more less (Trade.scarcity's glut), and selling into it, each
## turnip is worth less than the one before; selling 40 into a full cellar pays much less per
## turnip than the first five.
func a_full_larder_pays_less_for_each_more() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var pc := w.pc_entity()
	_drain(w, orrin, func(i): return _is_food(i))
	var empty := Trade.value(w, defs, orrin, "dried_berries")
	_give(w, _first_store(w, orrin), "dried_berries", 3000)   # some ninety days a head
	var full := Trade.value(w, defs, orrin, "dried_berries")
	if full >= 0.5 * empty / (1.0 + float(defs.config.trade.scarcity)):
		return "a larder at three times plenty should want dried berries well under plenty's price: %.3f (empty %.3f)" % [full, empty]
	if Trade.scarcity(w, defs, orrin, "nutrition") >= 1.0:
		return "past plenty the scarcity factor falls below 1: %.3f" % Trade.scarcity(w, defs, orrin, "nutrition")
	# a cellar of turnips with room for ten more before they'd rot uneaten: forty sold into it
	w = _world()
	orrin = _who(w, "Orrin")
	pc = w.pc_entity()
	var keeps := float(defs.get_def("items", "turnip").spoilage.fresh_for_hours)
	var fill := int(floor(Pricing.room(w, defs, Pricing._household(w, defs, orrin), "turnip", keeps))) - 10
	if fill <= 0:
		return "Brackenford's cellar should have room for more than ten turnips at the start"
	_give(w, _first_store(w, orrin), "turnip", fill)
	_give(w, pc.inventory, "turnip", 40)
	var l := _lot(w, orrin, "turnip", 40, true, [pc.inventory])
	var first5 := _mean(l.units, 0, 5)
	var last := _mean(l.units, 35, 40)
	if last > 0.25 * first5:
		return "the last five of 40 turnips into a full cellar should be worth under a quarter of the first five: %.3f against %.3f (%s)" % [last, first5, l.units]
	for i in range(1, 40):
		if float(l.units[i]) > float(l.units[i - 1]) + 1e-9:
			return "each turnip should be worth no more than the one before: %s" % [l.units]
	if not String(l.why) in ["plenty", "rot"]:
		return "the reason: %s" % l.why
	return ""


## The lot's first unit is Trade.value; a lot of 40 is less than 40 of one, both ways, and a
## round trip (one given, one taken back) is even.
func a_lot_is_priced_unit_by_unit() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var pc := w.pc_entity()
	_empty(w, pc)
	orrin.ai["ate"] = {"roots": Clock.day(w.time)}   # (roots are no change for them: the first is Trade.value's)
	_give(w, pc.inventory, "roots", 40)
	var one := Trade.value(w, defs, orrin, "roots")
	var l := _lot(w, orrin, "roots", 40, true, [pc.inventory])
	if absf(float(l.units[0]) - one) > 1e-6:
		return "the first of a lot is what one is worth: %.4f against %.4f" % [l.units[0], one]
	if float(l.sum) >= 40.0 * one - 1e-6:
		return "forty roots should be worth less than forty times one: %.2f against %.2f" % [l.sum, 40.0 * one]
	# parting: each one more given up is dearer (their stock falls)
	var store := _first_store(w, orrin)
	var have := Inventory.count(store, "dried_berries")
	var p := _lot(w, orrin, "dried_berries", mini(have, 30), false, Trade.sources(w, defs, orrin))
	if float(p.units[-1]) < float(p.units[0]) - 1e-9:
		return "the last dried berries a village parts with should be no cheaper than the first: %s" % [p.units]
	# the table sums the lots
	var ap: Dictionary = Trade.appraise(w, defs, pc, orrin, {"roots": 40}, {})
	if absf(float(ap.give) - float(l.sum)) > 1e-6:
		return "appraise should price the table by the lot: %.3f against %.3f" % [ap.give, l.sum]
	var p2 := Invariants.check(w, defs)
	return "" if p2.is_empty() else "%s" % p2


## Villager to villager: a caravan's carrier selling turnips to a village sells fewer, or for less
## each, into a full cellar than into a lean one (Far._deal_at, the carrier's side a lot too).
func a_deal_with_a_carrier_diminishes() -> String:
	var res := []
	for full in [false, true]:
		var w := _world()
		var orrin = _who(w, "Orrin")
		var carrier = _who(w, "Hale")
		_drain(w, orrin, func(i): return _is_food(i))
		var store := _first_store(w, orrin)
		_give(w, store, "dried_berries", 100)
		_give(w, store, "coin", 200)
		if full:
			_give(w, store, "turnip", 400)
		_give(w, _first_store(w, carrier), "dried_berries", 2000)   # the carrier's household has plenty: turnips are cheap to them
		_empty(w, carrier)
		_give(w, carrier.inventory, "turnip", 60)
		var pack: Array = carrier.inventory
		Trade.memo = {}
		var d: Dictionary = Far._deal_at(w, defs, pack, {}, 1000.0, {}, Places.home_id(w, orrin), func(item): return Trade.value(w, defs, carrier, item), carrier)
		Trade.memo = null
		var sold := int(d.get("sold", {}).get("turnip", 0))
		var coin := Inventory.count(pack, "coin")
		res.append([sold, coin])
	if int(res[0][0]) <= 0:
		return "a lean village should buy turnips: %s" % [res]
	var lean_each: float = float(res[0][1]) / float(res[0][0])
	var full_each: float = float(res[1][1]) / maxf(1.0, float(res[1][0]))
	if int(res[1][0]) >= int(res[0][0]) and full_each >= lean_each:
		return "a full cellar should take fewer turnips or pay less each: lean %s, full %s" % [res[0], res[1]]
	return ""


# --- 3. plans ---------------------------------------------------------------------------------

func _unknown_plan(w: World, e) -> String:
	for key in Calligraphy.learnable(defs):
		if Calligraphy.valid_key(defs, String(key)) and not Calligraphy.knows(w, defs, e, String(key)) and Calligraphy.kind_of(String(key)) != Calligraphy.SPELL:
			return String(key)
	return ""


## The first copy to someone who doesn't know it is the thing itself; the second is one to sell
## on; to someone who knows it, less again, and halving with each spare held.
func a_second_copy_of_a_plan_is_worth_less() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var key := _unknown_plan(w, orrin)
	if key == "":
		return "no plan Orrin doesn't know"
	var k := Inventory.key(Calligraphy.item_for(key), 0, Inventory.NO_EN, key)
	var wv := Calligraphy.worth_in(w, defs, key)
	var l := _lot(w, orrin, k, 3, true, [])
	if absf(float(l.units[0]) - wv * Calligraphy.UNKNOWN_MULT) > 1e-6:
		return "the first copy: %.2f, want %.2f" % [l.units[0], wv * Calligraphy.UNKNOWN_MULT]
	if float(l.units[1]) >= 0.5 * float(l.units[0]) or float(l.units[2]) >= float(l.units[1]):
		return "the second copy should be worth under half the first, the third less again: %s" % [l.units]
	if String(l.why) != "copy":
		return "the reason: %s" % l.why
	# holding one already, the next is a spare
	_give(w, _first_store(w, orrin), Calligraphy.item_for(key), 1)
	_first_store(w, orrin)[-1]["plan"] = key
	if absf(Trade.value(w, defs, orrin, k) - float(l.units[1])) > 1e-6:
		return "with a copy in the store, one more is worth the second's: %.2f against %.2f" % [Trade.value(w, defs, orrin, k), l.units[1]]
	# known: the first is already a spare
	Calligraphy.learn(w, defs, orrin, key, "read")
	var lk := _lot(w, orrin, k, 2, true, [])
	if float(lk.units[0]) >= float(l.units[1]) or String(lk.why) != "known":
		return "to someone who knows it and holds a copy, one more is worth less again (%s): %s" % [lk.why, lk.units]
	return ""


## A trader buys a village's spare copies at the village's worth of each as it parts with them.
func a_trader_buys_spare_copies_cheap() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var key := ""
	for kk in Calligraphy.learnable(defs):
		if Calligraphy.kind_of(String(kk)) != Calligraphy.SPELL and Calligraphy.knows(w, defs, orrin, String(kk)):
			key = String(kk)
			break
	if key == "":
		key = _unknown_plan(w, orrin)
		Calligraphy.learn(w, defs, orrin, key, "read")
	var store := _first_store(w, orrin)
	for i in 3:
		Inventory.add(store, Calligraphy.ITEM, 1, 0.0, 0, Inventory.NO_EN, key)
		w.ledger_change(Calligraphy.ITEM, 1)
	var k := Inventory.key(Calligraphy.ITEM, 0, Inventory.NO_EN, key)
	var l := _lot(w, orrin, k, 2, false, [store])
	# parting with spares of three held: the first goes at a third of a spare's worth, the next at a half
	var spare := Calligraphy.worth_in(w, defs, key) * Calligraphy.KNOWN_MULT
	if absf(float(l.units[0]) - spare / 3.0) > 1e-6 or absf(float(l.units[1]) - spare / 2.0) > 1e-6:
		return "spares parted with: %s, want %.2f then %.2f" % [l.units, spare / 3.0, spare / 2.0]
	var pack := []
	Inventory.add(pack, "coin", 100)
	w.ledger_change("coin", 100)
	var pd: Dictionary = Calligraphy.trader_deal(w, defs, pack, Places.home_id(w, orrin), Places.store(w, defs, orrin, Places.area(w, Places.home_id(w, orrin))), orrin, "coin", float(defs.config.far.trader.margin), float(defs.config.trade.coin_value))
	if int(pd.bought.get(key, 0)) != 2:
		return "the trader should buy both spares: %s" % [pd]
	return ""


# --- 4. need ------------------------------------------------------------------------------------

## A household that wants a stone house pays more for stone, up to what it is short of; Orrin
## with a stone house laid out pays more still for the stone it lacks.
func stone_for_the_house_they_want() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var pc := w.pc_entity()
	_drain(w, hale, func(i): return i == "stone")
	var base := Trade.base_worth(defs, "stone")
	_empty(w, pc)
	_give(w, pc.inventory, "stone", 50)
	Priorities._cache.clear()
	if Priorities.of(w, defs, hale).has("plan"):
		return "the homestead shouldn't have a plan yet"
	var plain := _lot(w, hale, "stone", 1, true, [pc.inventory])
	if absf(float(plain.units[0]) - base) > 1e-6:
		return "with nothing to build, stone is plain stone: %.2f against %.2f" % [plain.units[0], base]
	hale.skills["construction"] = 12.0
	Calligraphy.learn(w, defs, hale, "structure:stone_house", "read")
	var why := Priorities.plan(w, defs, hale, "stone_house")
	if why != "":
		return "Hale couldn't lay out a stone house: %s" % why
	Priorities._cache.clear()
	var pr := Priorities.of(w, defs, hale)
	if not pr.has("plan") or not "stone" in pr.plan.items:
		return "the stone house should want stone: %s" % [pr]
	var short := 0
	for pl in w.plans:
		if int(pl.id) == int(pr.plan.plan):
			short = int(load("res://sim/systems/building.gd").missing(defs, pl).get("stone", 0))
	var l := _lot(w, hale, "stone", 50, true, [pc.inventory])
	if float(l.units[0]) < 1.5 * base:
		return "stone for the house should be worth well over plenty's %.2f: %.2f" % [base, l.units[0]]
	if short <= 0 or short >= 50 or absf(float(l.units[short]) - base) > 1e-6 or absf(float(l.units[short - 1]) - float(l.units[0])) > 1e-6:
		return "the %d stone the house lacks come dear, then plain stone again: %s" % [short, l.units]
	if l.why != "build" or String(l.words) != "they need stone":
		return "the reason: %s %s" % [l.why, l.words]
	# parting with stone they're short of comes dear
	_give(w, _first_store(w, hale), "stone", 10)
	var p := _lot(w, hale, "stone", 5, false, [_first_store(w, hale)])
	if float(p.units[0]) <= base * 1.2:
		return "stone they need should part dear: %s" % [p.units]
	return ""


## A herd short of feed for the stretch without grazing makes its feed dearer, up to the shortfall.
func feed_their_herd_is_short_of() -> String:
	var w := _world()
	var place := ""
	var feeder = null
	for pid in w.place_ids:
		var pools: Array = Livestock.feed_pools(w, defs, String(pid)).pools
		if not pools.is_empty():
			for e in Places.members(w, String(pid)):
				if e.id != w.pc:
					place = String(pid)
					feeder = e
					break
		if feeder != null:
			break
	if feeder == null:
		return "no village with a herd to feed"
	_drain(w, feeder, func(i): return Pricing._is_feed(defs, i))
	var pool: Dictionary = Livestock.feed_pools(w, defs, place).pools[0]
	var item := String(pool.items[0])
	if int(pool.short) <= 0:
		return "with no feed in store the %s pool should be short: %s" % [place, pool]
	var short_v := _lot(w, feeder, item, 1, true, [])
	_give(w, _first_store(w, feeder), item, int(pool.want) * 3 + 50)
	var stocked := _lot(w, feeder, item, 1, true, [])
	if float(short_v.units[0]) <= 1.3 * float(stocked.units[0]):
		return "%s should be dearer to %s while the herd is short: %.2f against %.2f" % [item, place, short_v.units[0], stocked.units[0]]
	return "" if short_v.why == "feed" else "the reason: %s" % short_v.why


## Comfort wanting variety: a food none of them holds and they haven't eaten lately is worth more,
## a taste each; once eaten, or held, it isn't.
func a_food_they_have_not_had() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var item := ""
	for cand in ["cheese", "dried_fish", "dried_meat", "cooked_fish"]:
		if defs.has("items", cand) and Places.count_at(w, defs, Places.area(w, Places.home_id(w, orrin)), cand) == 0:
			item = cand
			break
	if item == "":
		return "no food Brackenford lacks"
	orrin.ai["ate"] = {}
	var heads := Places.members(w, Places.home_id(w, orrin)).size()
	var pack := []
	Inventory.add(pack, item, heads + 1)
	var lacking := _lot(w, orrin, item, heads + 1, true, [pack])
	orrin.ai["ate"] = {item: Clock.day(w.time)}
	var had := _lot(w, orrin, item, heads + 1, true, [pack])
	if float(lacking.units[0]) <= 1.2 * float(had.units[0]):
		return "%s should be dearer to someone wanting a change: %.2f against %.2f" % [item, lacking.units[0], had.units[0]]
	if absf(float(lacking.units[heads]) - float(had.units[heads])) > 1e-6:
		return "a taste each, then plain: unit %d %.3f against %.3f" % [heads, lacking.units[heads], had.units[heads]]
	return "" if lacking.why == "variety" else "the reason: %s" % lacking.why


# --- parity, words ------------------------------------------------------------------------------

## A villager offering Orrin the same goods from the same pack, thought of as well, gets the very
## same appraisal and the same answer as the player.
func a_villager_is_weighed_as_the_player() -> String:
	var out := []
	for who in ["pc", "Hale"]:
		var w := _world()
		var orrin = _who(w, "Orrin")
		var asker = w.pc_entity() if who == "pc" else _who(w, who)
		_beside(w, asker, orrin)
		_empty(w, asker)
		_give(w, asker.inventory, "turnip", 30)
		_give(w, asker.inventory, "roots", 4, 200.0)
		w.opinions[Vector2i(orrin.id, asker.id)] = 10.0
		var ap: Dictionary = Trade.appraise(w, defs, asker, orrin, {"turnip": 30, "roots": 4}, {"dried_berries": 20})
		var err := Commands.apply(w, defs, {"type": "trade", "who": asker.id, "of": orrin.id, "give": {"turnip": 30, "roots": 4}, "take": {"dried_berries": 20}})
		var reply: Dictionary = w.events[-1].data if not w.events.is_empty() and w.events[-1].kind == "reply" else {}
		out.append([snappedf(float(ap.give), 1e-6), snappedf(float(ap.take), 1e-6), ap.verdict, ap.why, err, String(reply.get("kind", "")), String(reply.get("text", "")).replace(asker.name, "X")])
	if out[0] != out[1]:
		return "the player and a villager should be weighed alike: %s against %s" % [out[0], out[1]]
	return ""


## Every reason has its words; the sheet's line says the strongest; Help says how prices follow need.
func the_reasons_in_words() -> String:
	for r in Pricing.WORDS:
		if Pricing.words(defs, String(r), "stone") == "":
			return "no words for %s" % r
	if Pricing.words(defs, "build", "stone") != "they need stone":
		return "build: %s" % Pricing.words(defs, "build", "stone")
	var w := _world()
	var orrin = _who(w, "Orrin")
	var pc := w.pc_entity()
	_beside(w, pc, orrin)
	_give(w, _first_store(w, orrin), "turnip", 400)
	_give(w, pc.inventory, "turnip", 20)
	var ap: Dictionary = Trade.appraise(w, defs, pc, orrin, {"turnip": 20}, {})
	if not String(ap.why).begins_with("turnips: ") or String(ap.why).length() > 48:
		return "the table's reason should be short and name the line: %s" % ap.why
	var nu := Pricing.next_unit(w, defs, orrin, "turnip", 20, true, [pc.inventory])
	if String(nu.words) == "" or float(nu.worth) >= Trade.value(w, defs, orrin, "turnip"):
		return "the next turnip's worth and words: %s" % [nu]
	var page := Help.text("trade", defs)
	if not page.contains("they're short of"):
		return "Help's Trade page should say prices follow need: %s" % page.left(200)
	return ""


## Coin is the same to everyone, however much of it changes hands.
func coin_is_coin() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var l := _lot(w, orrin, "coin", 50, true, [])
	for u in l.units:
		if absf(float(u) - float(defs.config.trade.coin_value)) > 1e-9:
			return "every coin should be worth %s: %s" % [defs.config.trade.coin_value, l.units]
	return ""
