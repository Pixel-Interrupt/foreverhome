extends SceneTree
## 1.3 Mercantile, the traders' half (docs/MERCANTILE_130_PLAN.md pieces 1 to 5; docs/ASKS.md
## market_day, carrying_trade, trading_partners, warehouse, leave_to_sell): systems/mercantile.gd and
## systems/consign.gd, through rounds, far traders, trade, and news.
##  - market_day: a village with a market stall (the player's too) holds a market every fifth day;
##    rounds and far traders aim for it; on the day anyone there trades with anyone, a little cheaper;
##    news tells of it.
##  - carrying_trade: a round goes to buy where a thing is cheap and sell where it is dear, from what
##    its people know of prices, likelier with a trade bent; the Prices tab shows the gap.
##  - trading_partners: deals make partners; better terms, first call, all news told; neglect fades it,
##    a raid ends it.
##  - warehouse: the storehouse is it; a traders' village with one puts more by at harvest and sells
##    it on late in winter.
##  - leave_to_sell: goods left with a stall keeper are sold to visitors, the keeper keeps a share
##    (smaller the better they think of the owner), the owner collects; villagers by the same calls.
## tests/test_mercantile130.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_mercantile130.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Commands := preload("res://sim/core/commands.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Far := preload("res://sim/systems/far.gd")
const Trade := preload("res://sim/systems/trade.gd")
const News := preload("res://sim/systems/news.gd")
const Social := preload("res://sim/systems/social.gd")
const Bent := preload("res://sim/systems/bent.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Merc := preload("res://sim/systems/mercantile.gd")
const Consign := preload("res://sim/systems/consign.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const Knowledge := preload("res://sim/systems/knowledge.gd")
const NewsText := preload("res://view/news_text.gd")
const EventText := preload("res://view/event_text.gd")

const FOOD := "barley"
const WARE := "iron"
const CLOAK := "wool_cloak"

var defs: Defs
var a := ""   # a village
var b := ""   # a neighbour of a's within a round's reach
var c := ""   # a third village, in reach of both


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["market_day_every_fifth_day", "rounds_aim_for_market_day", "far_traders_aim_for_market_day",
			"market_day_trades_with_anyone_and_fairer", "market_day_is_news", "carry_plan_finds_the_gap",
			"a_carry_buys_cheap_and_sells_dear", "a_food_carry_takes_a_glut_to_the_hungry", "a_carry_is_chosen_by_margin_and_bent", "prices_tab_shows_the_gap",
			"deals_make_partners", "partners_fade_and_a_raid_ends_it", "partners_go_first_and_tell_all",
			"the_warehouse_is_the_stone_storehouse_raised", "leave_to_sell_the_keeper_sells_and_keeps_a_share",
			"your_own_stall_sells_too", "their_own_gear_is_not_for_sale", "writings_and_fine_things_sell_too", "coin_and_goods_are_collected_apart",
			"a_carrier_leaves_and_collects_the_same_way", "a_reload_keeps_it_all", "off_switches_it_all_off"]:
		if only.size() > 0 and not name in only:
			continue
		Merc.off = false
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	Merc.off = false
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

## A made world with three villages of two or more each within a round's reach of the others (a, b, c).
func _world() -> World:
	for sd in [3, 1, 2, 5]:   # (the first seed whose made map has three such villages)
		var w := _world_of(sd)
		if a != "":
			return w
	return _world_of(3)


func _world_of(p_seed: int) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"map": "made", "founds": true})
	w.checks = true
	w._defs = defs
	Far.ensure(w, defs)
	var ms: Array = Rounds.markets(w, defs).filter(func(m): return not m.get("lone", false))
	a = ""
	b = ""
	c = ""
	var best := INF
	for x in ms:
		for y in ms:
			for z in ms:
				if not (String(x.id) < String(y.id) and String(y.id) < String(z.id)):
					continue
				var dxy: float = (x.mid as Vector2).distance_to(y.mid)
				var dyz: float = (y.mid as Vector2).distance_to(z.mid)
				var dxz: float = (x.mid as Vector2).distance_to(z.mid)
				var worst := maxf(dxy, maxf(dyz, dxz))
				if worst <= Rounds.REACH and dxy + dyz + dxz < best:
					best = dxy + dyz + dxz
					a = String(x.id)
					b = String(y.id)
					c = String(z.id)
	return w


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(Codec.to_json(Codec.to_dict(w, defs, "t"))), defs)
	if r.world == null:
		return null
	var w2: World = r.world
	w2._defs = defs
	w2.checks = true
	return w2


## Season (1-based day) at `hour`.
func _at(w: World, season: String, day: int, hour := 10) -> void:
	var i: int = defs.config.calendar.seasons.find(season)
	w.time = (i * int(defs.config.calendar.season_days) + day - 1) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


## The time moved on to the next of `pid`'s market days (at 10:00), or the day before it (`off_by`).
func _to_market(w: World, pid: String, off_by := 0) -> void:
	var today := Clock.day(w.time)
	for d in range(today, today + 2 * Merc.MARKET_EVERY):
		if d % Merc.MARKET_EVERY == Merc.market_offset(pid) and d - off_by >= today:
			w.time = (d - off_by) * Clock.DAY + 10 * Clock.HOUR
			w.weather = {"day": Clock.day(w.time), "offset": 0.0}
			return


func _put(w: World, pid: String, item: String, n: int) -> void:
	var st = Places.store_for(w, defs, Raids.members(w, pid)[0], Places.area(w, pid), item)
	if st == null:
		st = Raids.store_in(w, Places.area(w, pid))
	Inventory.add(st.storage, item, n)
	w.ledger_change(item, n)


func _strip(w: World, pid: String, pred: Callable) -> void:
	for st in Places.stores(w, defs, Places.area(w, pid)):
		for sk in st.storage.duplicate():
			if pred.call(String(sk.item)):
				w.ledger_change(sk.item, -int(sk.qty))
				st.storage.erase(sk)


func _is_food(item: String) -> bool:
	return float(defs.get_def("items", item).get("properties", {}).get("nutrition", 0.0)) > 0.0


func _food_days(w: World, pid: String, days: float) -> void:
	_strip(w, pid, _is_food)
	var n: int = Places.food_days(w, defs, pid, Raids.per_day_food(defs)).people
	var nut := float(defs.get_def("items", FOOD).properties.nutrition)
	var units := ceili(days * maxi(1, n) * Raids.per_day_food(defs) / nut)
	while units > 0:
		var k := mini(units, 200)
		_put(w, pid, FOOD, k)
		units -= k


func _count(w: World, pid: String, item: String) -> int:
	return Places.count_at(w, defs, Places.area(w, pid), item)


func _stall_in(w: World, pid: String) -> Dictionary:
	var s = Buildings.market(w, defs, pid)
	if s != null:
		return s
	var area := Places.area(w, pid)
	for y in range(area.position.y + 1, area.end.y - 1):
		for x in range(area.position.x + 1, area.end.x - 2):
			var p := Vector2i(x, y)
			var q := Vector2i(x + 1, y)
			if w.map.walkable(p) and w.map.walkable(q) and w.structure_at(p) == null and w.structure_at(q) == null \
					and Places.free_beside(w, Rect2i(p, Vector2i(2, 1)), p).x >= 0:
				return w.add_structure(defs, "market_stall", p)
	return {}


## A tile beside `s` (a structure) someone can stand on.
func _beside(w: World, s: Dictionary) -> Vector2i:
	return Places.free_beside(w, Rect2i(Vector2i(int(s.pos[0]), int(s.pos[1])), Vector2i(2, 1)), Vector2i(int(s.pos[0]), int(s.pos[1])))


## A price piece for `pid` as heard, with worths (in coin's worth units) for `items`.
func _heard(w: World, of: String, by_pid: String, worths: Dictionary) -> void:
	var wt := {}
	for item in worths:
		wt[item] = roundi(float(worths[item]) * 10.0)
	var it := {"k": "prices", "p": of, "t": w.time, "w": wt, "f": 10}
	for o in Places.members(w, by_pid):
		o.ai["news"] = (o.ai.get("news", []) as Array).filter(func(x): return not (String(x.get("k", "")) == "prices" and String(x.get("p", "")) == of))
	News.learn(w, Places.members(w, by_pid)[0], it)


func _events(w: World, kind: String, since: int) -> Array:
	var out := []
	for i in range(since, w.events.size()):
		if String(w.events[i].kind) == kind:
			out.append(w.events[i])
	return out


func _invariants(w: World) -> String:
	var errs: PackedStringArray = Invariants.check(w, defs)
	return "" if errs.is_empty() else "invariants: " + "; ".join(errs.slice(0, 3))


# --- market day -------------------------------------------------------------------------------

func market_day_every_fifth_day() -> String:
	var w := _world()
	if a == "":
		return "three villages in reach of each other"
	if Merc.holds_market(w, defs, a) and Buildings.market(w, defs, a) == null:
		return "no stall, no market"
	_stall_in(w, a)
	if not Merc.holds_market(w, defs, a):
		return "a village with a stall holds markets"
	var season_days := int(defs.config.calendar.season_days)
	var n := 0
	for d in season_days:
		if Merc.is_market_day(w, defs, a, d):
			n += 1
	if n != 3:
		return "three markets a season, not %d" % n
	var dd := Merc.days_to_market(w, defs, a)
	if dd < 0 or dd >= Merc.MARKET_EVERY or not Merc.is_market_day(w, defs, a, Clock.day(w.time) + dd):
		return "the next market in %d days" % dd
	var home := Places.home_id(w, w.pc_entity())
	_stall_in(w, home)
	if not Merc.holds_market(w, defs, home):
		return "the player's village holds markets once it has a stall"
	print("  %s's market day is the %dth of five; the next in %d days; three a season" % [a, Merc.market_offset(a) + 1, dd])
	return ""


func rounds_aim_for_market_day() -> String:
	var w := _world()
	if a == "":
		return "three villages"
	_stall_in(w, b)
	_to_market(w, b)
	var ms: Array = Rounds.markets(w, defs)
	var m: Dictionary = ms.filter(func(x): return String(x.id) == a)[0]
	var cands: Array = ms.filter(func(x): return String(x.id) in [b, c])
	for o in cands:   # (both as eager to deal, so only the market tells them apart)
		o["days"] = 20.0
		o["keep"] = 8.0
	Rounds._pulls(w, defs, m, cands)
	var bpull := float(cands.filter(func(x): return String(x.id) == b)[0].get("pull", 1.0))
	if bpull < Merc.MARKET_PULL - 1e-6:
		return "a market on its day pulls x%.2f" % bpull
	var near: Dictionary = Rounds._markets_near(w, defs, m, ms)
	if not bool(near.today):
		return "a market in reach today is seen"
	_to_market(w, b, 1)
	near = Rounds._markets_near(w, defs, m, ms)
	if bool(near.today) or not bool(near.soon):
		return "a market tomorrow is soon, not today: %s" % near
	print("  %s pulls %s's rounds x%.1f on its day; the day before, a round waits for it" % [b, a, bpull])
	return ""


func far_traders_aim_for_market_day() -> String:
	var w := _world()
	var places: Array = w.far.get("places", [])
	if places.is_empty():
		return "far places"
	var p: Dictionary = places[0]
	var gate := w.map.gate_pos(String(p.gate))
	var stops: Array = Far._stops(w, defs, gate)
	var near: Array = []
	for pid in Far._by_distance(w, gate):
		if Raids.members(w, pid).size() >= 2 and near.size() < Far.MARKET_STOPS:
			near.append(pid)
	if near.size() < 2:
		return "villages by the gate"
	var mk: String = near[-1]   # the furthest of the near ones: not a stop by distance alone
	_stall_in(w, mk)
	_to_market(w, mk, 1)
	var wait := Far._market_wait(w, defs, p)
	if wait != 1:
		return "a trader due waits a day for the market: %d" % wait
	_to_market(w, mk)
	var with_p: Array = Far._stops(w, defs, gate, p)
	var seen_plain := false
	for pid in with_p:
		var on_day := Merc.is_market_day(w, defs, String(pid))
		if on_day and seen_plain and String(pid) != Places.home_id(w, w.pc_entity()):
			return "markets on their day are called at first: %s" % [with_p]
		seen_plain = seen_plain or not on_day
	if not mk in with_p:
		return "the market on its day is called at: %s (by distance %s)" % [with_p, stops]
	print("  a trader by the %s gate waits a day for %s's market, then calls there first: %s" % [p.gate, mk, with_p])
	return ""


func market_day_trades_with_anyone_and_fairer() -> String:
	var w := _world()
	var pc = w.pc_entity()
	_stall_in(w, a)
	var t = Places.members(w, a)[0]
	t.pos = Places.area(w, a).get_center()
	if w.map.place_at(t.pos).get("id", "") != a:
		return "someone standing in %s" % a
	Social.shift(w, t.id, pc.id, -60.0 - Social.opinion(w, t.id, pc.id))
	_to_market(w, a, 1)
	if Trade.refusal(w, defs, pc, t) == "":
		return "the day before market, a dislike refuses"
	var base: float = float(defs.config.far.trader.margin)
	var m0 := Merc.margin(w, defs, a, base)
	_to_market(w, a)
	if Trade.refusal(w, defs, pc, t) != "":
		return "on market day anyone trades: %s" % Trade.refusal(w, defs, pc, t)
	var m1 := Merc.margin(w, defs, a, base)
	if not (m1 < m0 and m1 > 1.0):
		return "market day narrows the dealer's margin: %.3f -> %.3f" % [m0, m1]
	var ask := Merc.ask_mult(w, defs, pc, t)
	if ask >= 1.0:
		return "market day asks the player a little less: %.3f" % ask
	print("  margin %.3f on an ordinary day, %.3f on market day; the player asked x%.2f; a grudge put by" % [m0, m1, ask])
	return ""


func market_day_is_news() -> String:
	var w := _world()
	_stall_in(w, a)
	_to_market(w, a, 2)
	News.day(w, defs)
	var heard := []
	for o in Places.members(w, a):
		for it in o.ai.get("news", []):
			if String(it.get("k", "")) == "market":
				heard.append(it)
	if heard.is_empty():
		return "a market village's people know its market day"
	var words := NewsText.market_words(w, heard[0])
	if not words.contains("in two days"):
		return "said: %s" % words
	_to_market(w, a)
	var today := NewsText.market_words(w, Merc.market_news(w, defs, a))
	if not today.contains("today"):
		return "said on the day: %s" % today
	if News.matters(w, defs, w.pc_entity(), heard[0]):
		return "a market day is told quietly"
	print("  \"%s\" / \"%s\"" % [words, today])
	return ""


# --- the carrying trade -------------------------------------------------------------------------

func carry_plan_finds_the_gap() -> String:
	var w := _world()
	_at(w, "summer", 3)
	_put(w, c, "coin", 40)
	_heard(w, a, c, {WARE: 3.0})
	_heard(w, b, c, {WARE: 14.0})
	_strip(w, a, func(it): return it == WARE)
	_put(w, a, WARE, 30)
	var ms: Array = Rounds.markets(w, defs)
	var m: Dictionary = ms.filter(func(x): return String(x.id) == c)[0]
	var known := Merc.known_prices(w, defs, c)
	if not known.has(a) or not known.has(b):
		return "the household knows what its people heard: %s" % known.keys()
	var plan := Merc.carry_plan(w, defs, m, ms)
	if plan.is_empty() or String(plan.item) != WARE or String(plan.from) != a or String(plan.to) != b:
		return "iron from %s to %s: %s" % [a, b, plan]
	_heard(w, b, c, {WARE: 3.2})
	var flat := Merc.carry_plan(w, defs, m, ms)
	if not flat.is_empty() and String(flat.item) == WARE:
		return "no gap, no carry: %s" % flat
	print("  heard iron 3 at %s, 14 at %s: carry %d for a gain of %.1f; with no gap, none" % [a, b, int(plan.n), float(plan.gain)])
	return ""


func a_carry_buys_cheap_and_sells_dear() -> String:
	var w := _world()
	_at(w, "summer", 3)
	_put(w, c, "coin", 40)
	_food_days(w, c, 5.0)
	_food_days(w, b, 40.0)
	_strip(w, a, func(it): return it == WARE)
	_strip(w, b, func(it): return it == WARE)
	_put(w, a, WARE, 30)
	_heard(w, a, c, {WARE: 2.0})
	_heard(w, b, c, {WARE: 14.0})
	var ms: Array = Rounds.markets(w, defs)
	var m: Dictionary = ms.filter(func(x): return String(x.id) == c)[0]
	var plan := Merc.carry_plan(w, defs, m, ms)
	if plan.is_empty():
		return "a carry planned"
	var carrier = Rounds.carrier(w, defs, c)
	if carrier == null:
		return "a carrier"
	var since := w.events.size()
	var food0 := float(Places.food_at(w, defs, Places.area(w, c)))
	if not Rounds._set_out(w, defs, carrier, c, String(plan.from), Merc.CARRY, {}, {"k": Merc.CARRY, "item": WARE, "n": int(plan.n)}):
		return "the carrier sets out"
	carrier.ai.round["then"] = String(plan.to)
	carrier.ai.round["buy"] = roundi(float(plan.buy) * 10.0)
	carrier.ai.round["sell"] = roundi(float(plan.sell) * 10.0)
	Rounds._finish(w, defs, carrier)
	var deals := _events(w, "round_dealt", since)
	var leg1 := deals.filter(func(e): return String(e.data.get("to", "")) == a and int(e.data.get("leg", 0)) == 1)
	var leg2 := deals.filter(func(e): return String(e.data.get("to", "")) == b and int(e.data.get("leg", 0)) == 2)
	if leg1.is_empty() or int(leg1[0].data.bought.get(WARE, 0)) <= 0:
		return "bought iron at %s: %s" % [a, deals.map(func(e): return e.data)]
	if leg2.is_empty() or int(leg2[0].data.sold.get(WARE, 0)) <= 0:
		return "sold iron at %s: %s" % [b, deals.map(func(e): return e.data)]
	var food1 := float(Places.food_at(w, defs, Places.area(w, c)))
	if food1 <= food0:
		return "food came home: %.0f -> %.0f" % [food0, food1]
	if not Merc.partners(w, c, a) and Merc.tie(w, c, a) <= 0:
		return "the deal counts toward a tie"
	var why := _invariants(w)
	if why != "":
		return why
	print("  bought %d iron at %s, sold %d at %s, food at home %.0f -> %.0f" % [int(leg1[0].data.bought[WARE]), a, int(leg2[0].data.sold[WARE]), b, food0, food1])
	return ""


func a_food_carry_takes_a_glut_to_the_hungry() -> String:
	var w := _world()
	_at(w, "summer", 3)
	_put(w, c, "coin", 60)
	_food_days(w, c, 12.0)
	_food_days(w, a, 60.0)
	_food_days(w, b, 2.0)
	_put(w, b, "coin", 6)
	_put(w, b, "wool_cloak", 4)   # (a hungry village pays in coin, then in goods)
	_heard(w, a, c, {"dried_meat": 2.0})
	_heard(w, b, c, {"dried_meat": 9.0})
	var ms: Array = Rounds.markets(w, defs)
	var m: Dictionary = ms.filter(func(x): return String(x.id) == c)[0]
	var plan := Merc.carry_plan(w, defs, m, ms)
	if plan.is_empty() or String(plan.item) != Merc.FOOD or String(plan.from) != a or String(plan.to) != b:
		return "any food from %s's glut to %s: %s" % [a, b, plan]
	var carrier = Rounds.carrier(w, defs, c)
	var since := w.events.size()
	var b0 := float(Places.food_at(w, defs, Places.area(w, b)))
	if not Rounds._set_out(w, defs, carrier, c, a, Merc.CARRY, {}, {"k": Merc.CARRY, "item": Merc.FOOD, "n": int(plan.n)}):
		return "the carrier sets out"
	carrier.ai.round["then"] = b
	carrier.ai.round["buy"] = roundi(float(plan.buy) * 10.0)
	carrier.ai.round["sell"] = roundi(float(plan.sell) * 10.0)
	carrier.ai.round["nut"] = roundi(float(plan.nut) * 100.0)
	Rounds._finish(w, defs, carrier)
	var deals := _events(w, "round_dealt", since)
	var leg1 := deals.filter(func(e): return String(e.data.get("to", "")) == a and int(e.data.get("leg", 0)) == 1)
	var leg2 := deals.filter(func(e): return String(e.data.get("to", "")) == b and int(e.data.get("leg", 0)) == 2)
	if leg1.is_empty() or leg2.is_empty():
		return "both legs dealt: %s" % [deals.map(func(e): return e.data)]
	var b1 := float(Places.food_at(w, defs, Places.area(w, b)))
	if not b1 > b0:
		return "the hungry end got food: %.0f -> %.0f" % [b0, b1]
	var why := _invariants(w)
	if why != "":
		return why
	var said := EventText.sentence(_events(w, "round_set", since)[0], w, defs)
	if not said.contains("food"):
		return "said: %s" % said
	print("  food at %s %.0f -> %.0f; bought %s, sold %s; \"%s\"" % [b, b0, b1, leg1[0].data.bought, leg2[0].data.sold, said])
	return ""


func a_carry_is_chosen_by_margin_and_bent() -> String:
	var w := _world()
	var least0 := Merc.CARRY_LEAST / (1.0 + Merc.CARRY_BENT * 0.0)
	var least2 := Merc.CARRY_LEAST / (1.0 + Merc.CARRY_BENT * 2.0)
	if not (least2 < least0):
		return "a trade bent lowers the gain a carry needs"
	if absf(Merc.carry_least(w, defs, c) - Merc.CARRY_LEAST / (1.0 + Merc.CARRY_BENT * float(Bent.strength(w, defs, c, "mercantile")))) > 1e-6:
		return "carry_least reads the bent"
	# a village with nothing pressing and a gap it knows of sends a carry within a fortnight
	_at(w, "summer", 1)
	_put(w, c, "coin", 40)
	var sent := false
	var whys := []
	for d in 14:
		_at(w, "summer", 1 + d)
		_food_days(w, c, clampf(Rounds.food_target(w, defs, c) + 3.0, Rounds.SHORT_DAYS + 1.0, Rounds.SELL_DAYS - 1.0))   # (nothing pressing: neither short nor glutted)
		for k in 4:   # (nor any other lack: what it wants put in its stores)
			var wm: Dictionary = Rounds._market(w, defs, c, Raids.per_day_food(defs))
			var wy := Rounds._why(w, defs, wm)
			var wi := String(wm.get("want", {}).get("item", ""))
			if not wy in Rounds.WANTS or wy == "buy" or wi == "" or not defs.has("items", wi):
				break
			_put(w, c, wi, maxi(4, int(wm.want.get("n", 1)) + 2))
		_strip(w, a, func(it): return it == WARE)
		_put(w, a, WARE, 30)
		_heard(w, a, c, {WARE: 2.0})
		_heard(w, b, c, {WARE: 16.0})
		var since := w.events.size()
		Rounds._day(w, defs, true)
		for e in _events(w, "round_set", since):
			if String(e.data.get("from", "")) == c:
				whys.append(String(e.data.get("why", "")))
			if String(e.data.get("from", "")) == c and String(e.data.get("why", "")) == Merc.CARRY:
				sent = true
		if sent:
			print("  %s sent a carry on summer day %d (needs a gain of %.1f; %.1f with a strong bent)" % [c, d + 1, Merc.carry_least(w, defs, c), least2])
			break
	if not sent:
		var m: Dictionary = Rounds._market(w, defs, c, Raids.per_day_food(defs))
		return "a carry sent from %s in a fortnight (rounds %s; why now %s; plan %s)" % [c, whys, Rounds._why(w, defs, m), Merc.carry_plan(w, defs, m, Rounds.markets(w, defs))]
	var ev := _events(w, "round_set", 0).filter(func(e): return String(e.data.get("why", "")) == Merc.CARRY)
	var said := EventText.sentence(ev[-1], w, defs)
	if not said.contains("iron"):
		return "the round says what it's for: %s" % said
	return ""


func prices_tab_shows_the_gap() -> String:
	var w := _world()
	var books := [{"k": "prices", "p": a, "t": w.time, "w": {WARE: 20, CLOAK: 90}}, {"k": "prices", "p": b, "t": w.time, "w": {WARE: 80, CLOAK: 95}}]
	var rows: Array = NewsText.gaps(w, defs, books)
	if rows.size() != 1 or String(rows[0][6]) != WARE:
		return "iron's gap shown, the cloak's too small: %s" % [rows]
	if String(rows[0][1]).to_lower().find(a.substr(0, 3)) < 0 and String(rows[0][3]).to_lower().find(b.substr(0, 3)) < 0:
		return "cheap and dear places named: %s" % [rows[0]]
	print("  %s: %.1f coin at %s, %.1f at %s" % [rows[0][0], float(rows[0][2]), rows[0][1], float(rows[0][4]), rows[0][3]])
	return ""


# --- trading partners ---------------------------------------------------------------------------

func deals_make_partners() -> String:
	var w := _world()
	var since := w.events.size()
	var base: float = float(defs.config.far.trader.margin)
	var m0 := Merc.margin(w, defs, a, base, b)
	var n := 0
	while not Merc.partners(w, a, b) and n < 10:
		Merc.dealt(w, defs, a, b)
		n += 1
	if n != Merc.PARTNER_AT / Merc.TIE_DEAL:
		return "partners after %d deals" % n
	if not Merc.partners(w, b, a) or not b in Merc.partners_of(w, a) or not a in Merc.partners_of(w, b):
		return "both sides know it"
	if _events(w, "partners_made", since).is_empty():
		return "partners_made recorded"
	var m1 := Merc.margin(w, defs, a, base, b)
	if not m1 < m0:
		return "partners deal on better terms: %.3f -> %.3f" % [m0, m1]
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var t = Places.members(w, a)[0]
	t.pos = Places.area(w, a).get_center()
	var ask0 := Merc.ask_mult(w, defs, pc, t)
	for i in 4:
		Merc.dealt(w, defs, home, a)
	var ask1 := Merc.ask_mult(w, defs, pc, t)
	if not ask1 < ask0:
		return "a partner village asks the player less: %.3f -> %.3f" % [ask0, ask1]
	var said := EventText.sentence(_events(w, "partners_made", since)[0], w, defs)
	if not said.contains("trading partners"):
		return "said: %s" % said
	var far_p: Dictionary = w.far.get("places", [{}])[0]
	if not far_p.is_empty():
		for i in 4:
			Merc.dealt(w, defs, c, "far:%d" % int(far_p.id))
		if not Merc.partners(w, c, "far:%d" % int(far_p.id)):
			return "a far place partners a village"
	print("  partners after %d deals; margin %.3f -> %.3f; the player asked x%.2f -> x%.2f; \"%s\"" % [n, m0, m1, ask0, ask1, said])
	return ""


func partners_fade_and_a_raid_ends_it() -> String:
	var w := _world()
	for i in 6:
		Merc.dealt(w, defs, a, b)
	var t0 := Merc.tie(w, a, b)
	w.time += 30 * Clock.DAY
	var t1 := Merc.tie(w, a, b)
	w.time += 90 * Clock.DAY
	t1 = Merc.tie(w, a, b)
	if t1 != maxi(0, t0 - 120 / Merc.TIE_FADE_DAYS * Merc.TIE_FADE) or Merc.partners(w, a, b):
		return "four months' neglect fade it: %d -> %d" % [t0, t1]
	for i in 6:
		Merc.dealt(w, defs, a, b)
	if not Merc.partners(w, a, b):
		return "partners again"
	var since := w.events.size()
	w.record("raided", [], {"place": a, "from": b}, false)
	if Merc.tie(w, a, b) != 0 or Merc.tie(w, b, a) != 0:
		return "a raid ends it"
	if _events(w, "partners_broken", since).is_empty():
		return "partners_broken recorded"
	for i in 6:
		Merc.dealt(w, defs, a, c)
	var thief = Places.members(w, a)[0]
	w.record("theft", [thief.id], {"place": c}, false)
	if Merc.tie(w, a, c) != 0:
		return "a theft ends it"
	print("  tie %d faded to %d in four months; a raid and a theft each ended one" % [t0, t1])
	return ""


func partners_go_first_and_tell_all() -> String:
	var w := _world()
	var ms: Array = Rounds.markets(w, defs)
	var m: Dictionary = ms.filter(func(x): return String(x.id) == a)[0]
	var cands: Array = ms.filter(func(x): return String(x.id) in [b, c])
	for i in 5:
		Merc.dealt(w, defs, a, c)
	Rounds._pulls(w, defs, m, cands)
	var cp := float(cands.filter(func(x): return String(x.id) == c)[0].get("pull", 1.0))
	var bp := float(cands.filter(func(x): return String(x.id) == b)[0].get("pull", 1.0))
	if not cp > bp:
		return "a partner pulls a round first: %.2f against %.2f" % [cp, bp]
	# their people tell each other everything when they meet
	var x = Places.members(w, a)[0]
	var y = Places.members(w, c)[0]
	var z = Places.members(w, b)[0]
	x.ai["news"] = []
	y.ai["news"] = []
	z.ai["news"] = []
	for i in 8:
		News.learn(w, x, {"k": "died", "p": a, "a": 9000 + i, "t": w.time, "nm": "Someone %d" % i, "s": "hunger"})
	News.chatted(w, defs, x, y)
	News.chatted(w, defs, x, z)
	var told_y := (y.ai.get("news", []) as Array).filter(func(it): return String(it.k) == "died").size()
	var told_z := (z.ai.get("news", []) as Array).filter(func(it): return String(it.k) == "died").size()
	if not told_y > told_z:
		return "a partner's people hear all of it: %d against %d" % [told_y, told_z]
	print("  a partner draws x%.1f; told %d of 8 by a partner's people, %d by others" % [cp / bp, told_y, told_z])
	return ""


# --- the warehouse ------------------------------------------------------------------------------

## 1.3 (warehouse_upgrade; the designer: "Existing storehouse is fine, make it an upgrade"): the warehouse
## is the stone storehouse built up; its plan is the traders' own; only a warehouse makes a traders'
## village buy in at harvest, not a storehouse.
func the_warehouse_is_the_stone_storehouse_raised() -> String:
	var w := _world()
	if Upgrades.target(defs, "storehouse") != "stone_storehouse" or Upgrades.target(defs, "stone_storehouse") != Merc.WAREHOUSE:
		return "storehouse -> stone storehouse -> warehouse: %s, %s" % [Upgrades.target(defs, "storehouse"), Upgrades.target(defs, "stone_storehouse")]
	var st: Dictionary = defs.get_def("structures", "stone_storehouse").storage
	var wh: Dictionary = defs.get_def("structures", Merc.WAREHOUSE).storage
	if int(wh.slots) <= int(st.slots) or float(wh.spoilage_mult) >= float(st.spoilage_mult):
		return "the warehouse holds more and keeps food longer than the stone storehouse"
	if not "storehouse" in Bent.theme(defs, "mercantile").get("buildings", []):
		return "traders raise storehouses"
	var pid := ""
	for m in Rounds.markets(w, defs):
		if float(Bent.strength(w, defs, String(m.id), "mercantile")) > 0.0 and String(m.id) != Places.home_id(w, w.pc_entity()):
			pid = String(m.id)
	if pid == "":   # (a fresh world's bents are young: lean one village to trade)
		pid = a
		var pe = w.entities.get(int(w.place_ids[pid]))
		var sh_d := {}
		for th in Bent.ids(defs):
			sh_d[th] = 0
		sh_d["mercantile"] = 1000
		pe.ai[Bent.KEY] = sh_d
		Bent._rev += 1
	if float(Bent.strength(w, defs, pid, "mercantile")) <= 0.0:
		return "a traders' village (%s: %s)" % [pid, Bent.strengths(w, defs, pid)]
	# the plan: the traders' best builder is given it, once a world (founding ran it; run it again here)
	var hs = w.entities.get(w.homestead)
	hs.ai.erase(Merc.WAREHOUSE_STAMP)
	var given: Array = Merc.populate(w, defs)
	if not pid in given or not Places.members(w, pid).any(func(o): return Knowledge.knows(w, defs, o, Knowledge.structure_key(Merc.WAREHOUSE))):
		return "a traders' village is given the warehouse's plan: %s" % [given]
	var pc_home := Places.home_id(w, w.pc_entity())
	if pc_home in given:
		return "never the player's village"
	if not Merc.populate(w, defs).is_empty():
		return "once a world"
	# a storehouse doesn't make it hoard; a warehouse does
	_at(w, "autumn", 3)
	var area := Places.area(w, pid)
	if Merc.has_warehouse(w, defs, pid):
		return "a fresh world has no warehouse yet"
	var spot := Places.free_beside(w, Rect2i(area.get_center(), Vector2i.ONE), area.get_center())
	var house: Dictionary = w.add_structure(defs, "storehouse", spot)
	if Merc.has_warehouse(w, defs, pid) or Merc.hoard_mult(w, defs, pid) != 1.0:
		return "a storehouse alone is no warehouse"
	house.type = Merc.WAREHOUSE   # (as Upgrades.finish leaves it: the same structure, its better kind)
	w.index_structures(defs)
	if not Merc.has_warehouse(w, defs, pid):
		return "a warehouse counts"
	var hm := Merc.hoard_mult(w, defs, pid)
	if hm <= 1.0:
		return "a traders' village with a warehouse hoards: x%.2f" % hm
	var tgt := Rounds.food_target(w, defs, pid)
	Merc.off = true
	var tgt0 := Rounds.food_target(w, defs, pid)
	Merc.off = false
	if not tgt > tgt0:
		return "it puts more by at harvest: %.1f against %.1f" % [tgt, tgt0]
	_at(w, "winter", 10)
	_food_days(w, pid, 25.0)
	var m := Rounds._market(w, defs, pid, Raids.per_day_food(defs))
	if not bool(m.get("hoard", false)) or Rounds.reason(m) != "sell":
		return "late in winter it sells what it put by: %s, %s" % [m.get("hoard", false), Rounds.reason(m)]
	print("  %s: given the plan %s; autumn target %.0f days against %.0f; in winter %s" % [pid, given, tgt, tgt0, Rounds.reason(m)])
	return ""


# --- leave to sell ------------------------------------------------------------------------------

func leave_to_sell_the_keeper_sells_and_keeps_a_share() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var s := _stall_in(w, a)
	if s.is_empty():
		return "room for a stall at %s" % a
	pc.pos = _beside(w, s)
	if Consign.stall_beside(w, defs, pc) != a:
		return "the player stands beside %s's stall" % a
	Inventory.add(pc.inventory, CLOAK, 4)
	w.ledger_change(CLOAK, 4)
	if Commands.apply(w, defs, {"type": "leave_to_sell", "item": FOOD, "qty": 1}) == "" and defs.get_def("items", FOOD).has("spoilage"):
		return "food that spoils isn't taken"
	var why := Commands.apply(w, defs, {"type": "leave_to_sell", "item": CLOAK, "qty": 4})
	if why != "":
		return "left: %s" % why
	if Inventory.count(pc.inventory, CLOAK) != 0 or int(Consign.left_of(w, a, pc.id).get(CLOAK, 0)) != 4:
		return "the cloaks are with the keeper"
	why = _invariants(w)
	if why != "":
		return why
	# a far trader calls with coin; the keeper sells to them
	var p: Dictionary = w.far.get("places", [{}])[0]
	var pack: Array = Places.members(w, b)[0].inventory   # (a stand-in for a far trader's pack: in the world, so the ledger holds)
	Inventory.add(pack, "coin", 200)
	w.ledger_change("coin", 200)
	var coin_before := _count(w, a, "coin")
	var res: Dictionary = Far._deal_at(w, defs, pack, {}, 300.0, p, a)
	var sold := 4 - int(Consign.left_of(w, a, pc.id).get(CLOAK, 0))
	var owed := Consign.owed_to(w, a, pc.id)
	if sold <= 0 or Inventory.count(pack, CLOAK) < sold:
		return "a visitor bought the cloaks: %s" % res
	if owed <= 0:
		return "coin is owed to the owner"
	var kept := _count(w, a, "coin") - coin_before
	why = _invariants(w)
	if why != "":
		return why
	# the keeper's share: smaller the better they think of the owner
	var k = Consign.keeper(w, defs, a)
	var s0 := Consign.share(w, defs, a, pc.id)
	Social.shift(w, k.id, pc.id, 80.0)
	var s1 := Consign.share(w, defs, a, pc.id)
	if not s1 < s0:
		return "a fond keeper takes less: %.2f -> %.2f" % [s0, s1]
	# the owner comes back for the coin
	var c0 := Inventory.count(pc.inventory, "coin")
	why = Commands.apply(w, defs, {"type": "collect_sales"})
	if why != "" or Inventory.count(pc.inventory, "coin") != c0 + owed or Consign.owed_to(w, a, pc.id) != 0:
		return "collected: %s (%d coin)" % [why, Inventory.count(pc.inventory, "coin") - c0]
	why = _invariants(w)
	if why != "":
		return why
	print("  %d cloaks sold for the player: %d coin owed, the village kept the rest of its takings (its coin %+d); share %.2f, %.2f from a friend" % [sold, owed, kept, s0, s1])
	return ""


## 1.6 (own_stall_sells): goods left at the player's own village's stall are sold to a carrier and to a far trader as
## they turn to go, never while they wait for the player; the keeper has their share, into the stores at home.
func your_own_stall_sells_too() -> String:
	for far in [false, true]:
		var w := _world()
		var pc = w.pc_entity()
		var home := Places.home_id(w, pc)
		var s := _stall_in(w, home)
		if s.is_empty():
			return "room for a stall at home"
		pc.pos = _beside(w, s)
		var what := CLOAK
		if not far:   # (a carrier buys what they value above the asking: the first such thing that keeps)
			var them = Places.members(w, a)[0]
			what = ""
			for id in defs.ids("items"):
				var d: Dictionary = defs.get_def("items", id)
				if d.has("spoilage") or "coin" in d.get("tags", []) or float(d.get("weight", 1.0)) > 3.0 or Trade.base_worth(defs, id) < 8.0 or String(id).begins_with("written"):
					continue
				var vu: Array = load("res://sim/systems/pricing.gd").lot(w, defs, them, id, 3, true, [[]]).units
				if float(vu[2]) > Trade.base_worth(defs, id) * 1.6:
					what = id
					break
			if what == "":
				return "a carrier who wants nothing"
		Inventory.add(pc.inventory, what, 3)
		w.ledger_change(what, 3)
		var why := Commands.apply(w, defs, {"type": "leave_to_sell", "item": what, "qty": 3})
		if Consign.keeper(w, defs, home) == null:
			return "nobody but the player at home"
		if why != "":
			return "left at home: %s" % why
		var e
		if far:
			var ps: Array = w.far.places.filter(func(x): return CLOAK in defs.config.far.kinds[x.kind].wants and int(x.people) > 0)
			if ps.is_empty():
				print("  (no far place wants cloaks here)")
				continue
			w.far.trader = {}
			Far._arrive(w, defs, ps[0])
			e = Far.trader(w)
			if e == null or not home in e.ai.trader.stops:
				return "a far trader calls at home: %s" % [e.ai.trader.stops if e != null else null]
			e.ai.trader.at = (e.ai.trader.stops as Array).find(home)
			e.ai.trader.stage = "going"
			Far._reach(w, defs, e)
		else:
			e = Places.members(w, a)[0]
			e.ai["round"] = {"from": a, "to": home, "x": pc.pos.x, "y": pc.pos.y, "stage": "out", "kit": {}, "why": "sell", "until": w.time + 5 * Clock.DAY, "since": w.time}
			Rounds._reach(w, defs, e)
		Inventory.add(e.inventory, "coin", 200)
		w.ledger_change("coin", 200)
		if Consign.owed_to(w, home, pc.id) != 0 or int(Consign.left_of(w, home, pc.id).get(what, 0)) != 3:
			return "bought at the stall before the player had their say"
		if not Consign.sold_of(w, home).is_empty():   # 1.7 (stall_overview)
			return "nothing has sold yet, and the tally says %s" % [Consign.sold_of(w, home)]
		var purse := _count(w, home, "coin")
		if far:
			w.time = int(e.ai.trader.until)
			Far._move_on(w, defs, e)
		else:
			if String(e.ai.round.stage) != "staying":
				return "a carrier waits at home: %s" % [e.ai.round]
			w.time = int(e.ai.round.leave)
			Rounds._done_staying(w, defs, e)
		var sold := 3 - int(Consign.left_of(w, home, pc.id).get(what, 0))
		var owed := Consign.owed_to(w, home, pc.id)
		if sold <= 0 or owed <= 0:
			return "%s bought nothing: %s" % ["a far trader" if far else "a carrier", w.events.slice(-3)]
		if Consign.sold_of(w, home) != {what: sold}:   # 1.7 (stall_overview): the tally the stall at home shows
			return "%d %s sold, and the tally says %s" % [sold, what, Consign.sold_of(w, home)]
		var took := _count(w, home, "coin") - purse
		if took < 0 or took > owed:
			return "the keeper's share is %d of %d" % [took, took + owed]
		var why2 := _invariants(w)
		if why2 != "":
			return why2
		var c0 := Inventory.count(pc.inventory, "coin")
		why = Commands.apply(w, defs, {"type": "collect_sales", "what": "coin"})
		if why != "" or Inventory.count(pc.inventory, "coin") != c0 + owed:
			return "collected at home: %s" % why
		if not Consign.sold_of(w, home).is_empty():
			return "the coin is collected, and the tally starts again: %s" % [Consign.sold_of(w, home)]
		print("  %s bought %d %s at home's stall: %d coin to the player, %d to the stores" % ["a far trader" if far else "a carrier", sold, what, owed, took])
	return ""


## 1.7 (own_gear_not_for_sale): somebody on a round offers their goods, and never what they set out with for themselves,
## the finest of it least of all; asked for it, they can't be had to sell it. And two clubs in a village isn't "short of it".
func their_own_gear_is_not_for_sale() -> String:
	var w := _world()
	var e = Places.members(w, a)[0]
	e.inventory.clear()
	for it in [["sling", 1, 0], ["sling", 3, 2], ["shield", 1, 0], ["dried_berries", 40, 0], ["coin", 6, 0], ["club", 2, 0]]:
		Inventory.add(e.inventory, it[0], it[1], 0.0, it[2])
	e.ai["round"] = {"from": a, "to": Places.home_id(w, w.pc_entity()), "stage": "staying", "kit": {"sling": 1, "shield": 1, "dried_berries": 30, "coin": 2}, "why": "sell",
			"x": 0, "y": 0, "until": w.time + Clock.DAY, "since": w.time}
	e.pos = w.pc_entity().pos + Vector2i(1, 0)
	var got := {}
	for o in Trade.on_offer(w, defs, e):
		got[String(o.item)] = int(o.qty)
	if got != {"club": 2, "coin": 6, "dried_berries": 10, "sling": 1, "sling+2": 2}:
		return "their goods, without the kit: %s" % [got]
	if Trade.count_on_offer(w, defs, e, "shield") != 0 or Trade.count_on_offer(w, defs, e, "sling+2") != 2:
		return "what can be asked for is what is shown"
	var club: Dictionary = load("res://sim/systems/pricing.gd").next_unit(w, defs, e, "club", 0, false, Trade.sources(w, defs, e))
	if String(club.why) == "short":
		return "two clubs among %d people isn't short of them" % Places.members(w, a).size()
	return ""


## 1.5 (leave_writings): a plan, a map, and a fine cloak left with a keeper, bought by a villager's carrier who
## hasn't read them and by a far trader.
func writings_and_fine_things_sell_too() -> String:
	var Calligraphy = load("res://sim/systems/calligraphy.gd")
	for far in [false, true]:
		var w := _world()
		var pc = w.pc_entity()
		var s := _stall_in(w, a)
		pc.pos = _beside(w, s)
		var buyer = Places.members(w, b)[0]
		var plan := ""
		for k in Calligraphy.learnable(defs):
			if String(k).begins_with("structure:") and Calligraphy.knowers(w, defs, k) == 0:
				plan = String(k)
				break
		var mp: String = Calligraphy.resolve(w, defs, pc, "map:here")
		var bits := mp.split(":")
		bits[4] = "f".repeat(bits[4].length())   # (all the land: a map of next to nothing isn't worth a coin)
		mp = ":".join(bits)
		if not Calligraphy.valid_key(defs, mp):
			return "a map: %s" % mp.left(60)
		var lots := {Inventory.key("written_plan", 0, Inventory.NO_EN, plan): plan, Inventory.key("written_map", 0, Inventory.NO_EN, mp): mp}
		for key in lots:
			Inventory.add(pc.inventory, Inventory.key_item(key), 1, 0.0, 0, Inventory.NO_EN, lots[key])
			w.ledger_change(Inventory.key_item(key), 1)
		Inventory.add(pc.inventory, CLOAK, 1, 0.0, 2)
		w.ledger_change(CLOAK, 1)
		lots[CLOAK + "+2"] = ""
		for key in lots:
			var why := Commands.apply(w, defs, {"type": "leave_to_sell", "item": key, "qty": 1})
			if why != "":
				return "%s left: %s" % [key.left(40), why]
		if Consign.left_of(w, a, pc.id).size() != 3 or Inventory.count(pc.inventory, "written_plan") != 0:
			return "all three with the keeper: %s" % Consign.left_of(w, a, pc.id)
		var pack: Array = buyer.inventory
		Inventory.add(pack, "coin", 300)
		w.ledger_change("coin", 300)
		var p: Dictionary = w.far.places.filter(func(x): return CLOAK in defs.config.far.kinds[x.kind].wants)[0] if w.far.places.any(func(x): return CLOAK in defs.config.far.kinds[x.kind].wants) else w.far.places[0]
		var res: Dictionary = Far._deal_at(w, defs, pack, {}, 300.0, p, a) if far else Far._deal_at(w, defs, pack, {}, 300.0, {}, a, func(it): return Trade.value(w, defs, buyer, it), buyer)
		for key in lots:
			if String(lots[key]) != "" and Inventory.count_plan(pack, Inventory.key_item(key), lots[key]) != 1:
				return "%s bought %s with its writing: %s" % ["a far trader" if far else "a carrier", key.left(40), res]
		if far and CLOAK in defs.config.far.kinds[p.kind].wants and Consign.left_of(w, a, w.pc).has(CLOAK + "+2"):
			return "a far trader who wants cloaks buys a fine one"
		var why2 := _invariants(w)
		if why2 != "":
			return why2
		print("  %s bought %s; %d coin owed" % ["a far trader" if far else "a carrier", (res.bought.keys() as Array).map(func(k): return String(k).left(34)), Consign.owed_to(w, a, w.pc)])
	return ""


## 1.5 (collect_coin): the coin without the goods, and the goods without the coin.
func coin_and_goods_are_collected_apart() -> String:
	var w := _world()
	var pc = w.pc_entity()
	pc.pos = _beside(w, _stall_in(w, a))
	Inventory.add(pc.inventory, CLOAK, 2)
	w.ledger_change(CLOAK, 2)
	var why := Commands.apply(w, defs, {"type": "leave_to_sell", "item": CLOAK, "qty": 2})
	if why != "":
		return why
	var pe = w.entities.get(int(w.place_ids[a]))
	if Commands.apply(w, defs, {"type": "collect_sales", "what": "coin"}) == "":
		return "no coin, nothing collected"
	pe.ai["owed"] = {str(pc.id): 5}
	var c0 := Inventory.count(pc.inventory, "coin")
	why = Commands.apply(w, defs, {"type": "collect_sales", "what": "coin"})
	if why != "" or Inventory.count(pc.inventory, "coin") != c0 + 5 or int(Consign.left_of(w, a, pc.id).get(CLOAK, 0)) != 2:
		return "the coin alone: %s %s" % [why, Consign.left_of(w, a, pc.id)]
	pe.ai["owed"] = {str(pc.id): 5}
	why = Commands.apply(w, defs, {"type": "collect_sales", "what": "goods"})
	if why != "" or Consign.owed_to(w, a, pc.id) != 5 or not Consign.left_of(w, a, pc.id).is_empty():
		return "the goods alone: %s" % why
	return _invariants(w)


func a_carrier_leaves_and_collects_the_same_way() -> String:
	var w := _world()
	var s := _stall_in(w, b)
	if s.is_empty():
		return "a stall at %s" % b
	var carrier = Rounds.carrier(w, defs, a)
	if carrier == null:
		return "a carrier from %s" % a
	carrier.ai["round"] = {"from": a, "to": b, "x": 0, "y": 0, "stage": "out", "kit": {}, "why": "sell", "until": w.time + Clock.DAY, "set": w.time}
	Inventory.add(carrier.inventory, CLOAK, 3)
	w.ledger_change(CLOAK, 3)
	Consign.at_market(w, defs, carrier, b, {})
	if int(Consign.left_of(w, b, carrier.id).get(CLOAK, 0)) != 3:
		return "the carrier left what it couldn't sell: %s" % Consign.left_of(w, b, carrier.id)
	# sold while they are away; a housemate's next round collects the coin
	var p: Dictionary = w.far.get("places", [{}])[0]
	var pack: Array = Places.members(w, c)[0].inventory
	Inventory.add(pack, "coin", 200)
	w.ledger_change("coin", 200)
	Far._deal_at(w, defs, pack, {}, 300.0, p, b)
	var owed := Consign.owed_to(w, b, carrier.id)
	if owed <= 0:
		return "sold for the carrier"
	var mate = null
	for o in Places.members(w, a):
		if o.id != carrier.id:
			mate = o
	if mate == null:
		return "a housemate"
	var c0 := Inventory.count(mate.inventory, "coin")
	Consign.at_market(w, defs, mate, b, {}, false)
	if Inventory.count(mate.inventory, "coin") - c0 != owed or Consign.owed_to(w, b, carrier.id) != 0:
		return "the household's coin collected"
	var why := _invariants(w)
	if why != "":
		return why
	print("  %s's carrier left 3 cloaks at %s; %d coin collected by a housemate" % [a, b, owed])
	return ""


func a_reload_keeps_it_all() -> String:
	var w := _world()
	var pc = w.pc_entity()
	for i in 5:
		Merc.dealt(w, defs, a, b)
	var s := _stall_in(w, a)
	pc.pos = _beside(w, s)
	Inventory.add(pc.inventory, CLOAK, 2)
	w.ledger_change(CLOAK, 2)
	var why := Commands.apply(w, defs, {"type": "leave_to_sell", "item": CLOAK, "qty": 2})
	if why != "":
		return why
	var pe = w.entities.get(int(w.place_ids[a]))
	pe.ai["owed"] = {str(pc.id): 3}
	w.ledger_change("coin", -0)
	var w2 := _reload(w)
	if w2 == null:
		return "reload"
	if Merc.tie(w2, a, b) != Merc.tie(w, a, b) or not Merc.partners(w2, a, b):
		return "ties kept"
	if Consign.left_of(w2, a, pc.id) != Consign.left_of(w, a, pc.id) or Consign.owed_to(w2, a, pc.id) != 3:
		return "goods left and coin owed kept"
	if Merc.market_offset(a) != Merc.market_offset(a):
		return "market day the same"
	return ""


func off_switches_it_all_off() -> String:
	var w := _world()
	_stall_in(w, a)
	for i in 5:
		Merc.dealt(w, defs, a, b)
	Merc.off = true
	var base: float = float(defs.config.far.trader.margin)
	var bad := ""
	if Merc.holds_market(w, defs, a):
		bad = "no markets"
	elif Merc.partners(w, a, b) or Merc.tie(w, a, b) != 0:
		bad = "no partners"
	elif absf(Merc.margin(w, defs, a, base, b) - base) > 1e-9:
		bad = "the plain margin"
	elif Merc.hoard_mult(w, defs, a) != 1.0:
		bad = "no hoarding"
	Merc.off = false
	return bad
