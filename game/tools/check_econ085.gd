extends SceneTree
## 0.85: the world's economy (the designer: "now traders come from other villages that are real, as
## opposed to imaginary, make sure the world economy kind of works"). Villages' own traders
## (systems/rounds.gd): a village with plenty sells to one short that can pay; one short with coin
## buys from one with plenty; the goods and coin are the two villages' own (nothing made, nothing
## lost: the ledger and the coin hold); the carrier's own things stay theirs; they walk there and
## back on the map, live; past their time or in the day step the round happens at once; the
## player's home neither sends nor is dealt with; a far place's coin is its purse's (never made at
## the gate); and a short run of the day step trades.
## tests/test_econ085.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_econ085.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Far := preload("res://sim/systems/far.gd")
const Tier3 := preload("res://sim/systems/tier3.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Invariants := preload("res://sim/systems/invariants.gd")

const FOOD := "barley"

var defs: Defs
var a := ""   # a village
var b := ""   # its nearest neighbour within a round's reach


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["plenty_sells_to_the_short", "the_short_buy_with_coin", "goods_for_goods_without_coin", "nothing_made_or_lost", "the_carriers_own_stays_theirs",
			"they_walk_there_and_back", "late_or_skipped_at_once", "the_players_home_is_theirs", "a_trader_calls_at_the_players_home", "who_goes_and_why",
			"far_coin_is_its_purses", "far_traders_carry_their_villages_goods", "a_short_run_trades"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

## A made world with two villages of two or more within a round's reach of each other (a, b).
func _world(p_seed := 5) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"map": "made"})
	w.checks = true
	w._defs = defs
	var ms: Array = Rounds.markets(w, defs)
	a = ""
	b = ""
	var best := INF
	for x in ms:
		for y in ms:
			var d: float = (x.mid as Vector2).distance_to(y.mid)
			if x.id < y.id and d < best and d <= Rounds.REACH:
				best = d
				a = String(x.id)
				b = String(y.id)
	return w


func _store(w: World, pid: String):
	return Raids.store_in(w, Places.area(w, pid))


func _put(w: World, pid: String, item: String, n: int) -> void:
	var st = Places.store_for(w, defs, Raids.members(w, pid)[0], Places.area(w, pid), item)
	if st == null:
		st = _store(w, pid)
	Inventory.add(st.storage, item, n)
	w.ledger_change(item, n)


## Plenty of barley for a village: ~38 days a head (600 for the two or three most villages have;
## 0.93: the nearest pair may now be the map's well-off village of five or six, for whom 600 is
## under the 20 days a head a seller keeps).
func _plenty(w: World, pid: String) -> int:
	return 240 * maxi(2, Raids.members(w, pid).size())


## Every stack of food (and coin, when `coin`) out of a village's stores, through the ledger.
func _empty(w: World, pid: String, coin := false) -> void:
	for st in Places.stores(w, defs, Places.area(w, pid)):
		for sk in st.storage.duplicate():
			var nut: float = float(defs.get_def("items", sk.item).get("properties", {}).get("nutrition", 0.0))
			if nut > 0.0 or (coin and sk.item == "coin"):
				w.ledger_change(sk.item, -int(sk.qty))
				st.storage.erase(sk)


func _count(w: World, pid: String, item: String) -> int:
	return Places.count_at(w, defs, Places.area(w, pid), item)


func _days(w: World, pid: String) -> float:
	return float(Places.food_days(w, defs, pid, Raids.per_day_food(defs)).days)


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.slice(since).filter(func(ev): return String(ev.kind) == kind)


## a with plenty of barley and no coin; b with none and coin.
func _a_sells(w: World) -> void:
	_empty(w, a, true)
	_empty(w, b, true)
	_put(w, a, FOOD, _plenty(w, a))
	_put(w, b, "coin", 30)
	_put(w, b, "roots", 4)


func _round_from(w: World, pid: String, to: String, why: String):
	var c = Rounds.carrier(w, defs, pid)
	if c == null:
		return null
	if not Rounds._set_out(w, defs, c, pid, to, why):
		return null
	return c


func _ok_world(w: World) -> String:
	var errs = Invariants.check(w, defs)
	return "" if errs.is_empty() else "invariants: " + str(Array(errs).slice(0, 3))


# --- scenarios --------------------------------------------------------------------------------

func plenty_sells_to_the_short() -> String:
	var w := _world()
	if a == "":
		return "no two villages within reach"
	_a_sells(w)
	var food_a := _count(w, a, FOOD)
	var food_b := _count(w, b, FOOD)
	var c = _round_from(w, a, b, "sell")
	if c == null:
		return "no round set out from %s" % a
	Rounds._finish(w, defs, c)
	var dealt := _events(w, "round_dealt")
	if dealt.is_empty():
		return "nothing dealt (%s -> %s)" % [a, b]
	if _count(w, b, FOOD) <= food_b or _count(w, a, FOOD) >= food_a:
		return "barley didn't go from %s (%d -> %d) to %s (%d -> %d)" % [a, food_a, _count(w, a, FOOD), b, food_b, _count(w, b, FOOD)]
	if _count(w, a, "coin") <= 0 or _count(w, b, "coin") >= 30:
		return "no coin came back: %s %d, %s %d" % [a, _count(w, a, "coin"), b, _count(w, b, "coin")]
	if c.ai.has("round") or _events(w, "round_back").is_empty():
		return "the round didn't end at home"
	return _ok_world(w)


func the_short_buy_with_coin() -> String:
	var w := _world()
	_empty(w, a, true)
	_empty(w, b, true)
	_put(w, a, "coin", 30)
	_put(w, a, "roots", 3)
	_put(w, b, FOOD, 600)
	var m := {}
	for x in Rounds.markets(w, defs):
		m[x.id] = x
	if Rounds.reason(m[a]) != "buy":
		return "a short village with coin has no reason to buy: %s" % Rounds.reason(m[a])
	if Rounds.target(m[a], "buy", Rounds.markets(w, defs)) == "":
		return "nowhere to buy from"
	var before := _days(w, a)
	var c = _round_from(w, a, b, "buy")
	if c == null:
		return "no round set out"
	Rounds._finish(w, defs, c)
	if _days(w, a) <= before:
		return "no food came home: %.1f -> %.1f days a head" % [before, _days(w, a)]
	if _count(w, a, "coin") >= 30 or _count(w, b, "coin") <= 0:
		return "the coin didn't go to the seller: %d / %d" % [_count(w, a, "coin"), _count(w, b, "coin")]
	return _ok_world(w)


func goods_for_goods_without_coin() -> String:
	var w := _world()
	_empty(w, a, true)
	_empty(w, b, true)
	_put(w, a, FOOD, _plenty(w, a))
	_put(w, b, "hide", 12)
	_put(w, b, "stone", 40)
	var food_b := _count(w, b, FOOD)
	var c = _round_from(w, a, b, "sell")
	if c == null:
		return "no round"
	var led: Dictionary = w.ledger.duplicate()
	Rounds._finish(w, defs, c)
	if _count(w, b, FOOD) <= food_b:
		return "no food went to %s without coin (bartered: %s)" % [b, str(_events(w, "round_dealt"))]
	var dealt := _events(w, "round_dealt")
	if dealt.is_empty() or (dealt[0].data.get("bought", {}) as Dictionary).is_empty():
		return "%s gave nothing for it" % b
	for item in dealt[0].data.bought:
		if not Inventory.count(c.inventory, item) >= 0 or _count(w, a, item) <= 0:
			return "%s's %s didn't reach %s's stores" % [b, item, a]
	if _count(w, a, "coin") != 0 or _count(w, b, "coin") != 0:
		return "coin appeared"
	for item in [FOOD, "hide", "stone"]:
		if int(w.ledger.get(item, 0)) != int(led.get(item, 0)):
			return "%s: ledger changed" % item
	return _ok_world(w)


func nothing_made_or_lost() -> String:
	var w := _world()
	_a_sells(w)
	var led: Dictionary = w.ledger.duplicate()
	var c = _round_from(w, a, b, "sell")
	if c == null:
		return "no round"
	Rounds._finish(w, defs, c)
	for item in [FOOD, "coin", "roots"]:
		if int(w.ledger.get(item, 0)) != int(led.get(item, 0)):
			return "%s: ledger %d -> %d" % [item, int(led.get(item, 0)), int(w.ledger.get(item, 0))]
	if _count(w, a, "coin") + _count(w, b, "coin") != 30:
		return "coin between them %d, not 30" % (_count(w, a, "coin") + _count(w, b, "coin"))
	return _ok_world(w)


func the_carriers_own_stays_theirs() -> String:
	var w := _world()
	_a_sells(w)
	var c = Rounds.carrier(w, defs, a)
	if c == null:
		return "no carrier"
	Inventory.add(c.inventory, "knife", 1)
	w.ledger_change("knife", 1)
	var knives_b := _count(w, b, "knife")
	var knives_a := _count(w, a, "knife")
	if not Rounds._set_out(w, defs, c, a, b, "sell"):
		return "no round"
	Rounds._finish(w, defs, c)
	if Inventory.count(c.inventory, "knife") != 1:
		return "the carrier's own knife went (%d carried, %s %d -> %d, %s %d -> %d)" % [Inventory.count(c.inventory, "knife"),
				a, knives_a, _count(w, a, "knife"), b, knives_b, _count(w, b, "knife")]
	return _ok_world(w)


func they_walk_there_and_back() -> String:
	var w := _world()
	_a_sells(w)
	var c = _round_from(w, a, b, "sell")
	if c == null:
		return "no round"
	if Tier3.held(w, c) != "round":
		return "a carrier on the road isn't held out of tier 3: %s" % Tier3.held(w, c)
	var start: Vector2i = c.pos
	var far_b: Rect2i = Places.area(w, b).grow(4)
	var reached := false
	var hours := 0
	while c.ai.has("round") and hours < 60:
		Sim.run(w, defs, Clock.HOUR)
		hours += 1
		if c.pos != null and far_b.has_point(c.pos):
			reached = true
	if c.ai.has("round"):
		return "still on the road after %d hours (stage %s, at %s)" % [hours, c.ai.round.stage, str(c.pos)]
	if not reached:
		return "never came within sight of %s (from %s, back at %s)" % [b, str(start), str(c.pos)]
	var back: Array = _events(w, "round_back")
	if back.is_empty() or _events(w, "round_dealt").is_empty():
		return "no deal or no homecoming"
	if int(w.time) > int(_events(w, "round_set")[0].t) + Rounds.DEADLINE:
		return "it ran past its time"
	if not Places.area(w, a).grow(Rounds.ARRIVE_NEAR + 2).has_point(c.pos):
		return "not home at the end: %s" % str(c.pos)
	return _ok_world(w)


func late_or_skipped_at_once() -> String:
	var w := _world()
	_a_sells(w)
	var c = _round_from(w, a, b, "sell")
	if c == null:
		return "no round"
	c.ai.round.until = w.time - 1
	Rounds.hour(w, defs)
	if c.ai.has("round") or _events(w, "round_back").is_empty():
		return "a round past its time wasn't settled"
	# The day step: a village with plenty sends one, whole, within some days.
	var w2 := _world()
	_a_sells(w2)
	w2.pc_entity().action = null
	Skip.begin(w2, defs)
	for i in 30:
		Chronicle.day(w2, defs)
		if not _events(w2, "round_back").is_empty():
			break
	if _events(w2, "round_back").is_empty():
		return "no round in 30 days of the day step from a village with %d days a head" % int(_days(w2, a))
	for e in w2.living_people():
		if e.ai.has("round"):
			return "%s left on the road in the day step" % e.name
	return _ok_world(w2)


func the_players_home_is_theirs() -> String:
	var w := _world()
	var home := Places.home_id(w, w.pc_entity())
	for m in Rounds.markets(w, defs):
		if m.id == home:
			return "the player's home is a market"
	_put(w, home, FOOD, 600)
	Skip.begin(w, defs)
	for i in 20:
		Chronicle.day(w, defs)
	for ev in _events(w, "round_set") + _events(w, "round_dealt"):
		if String(ev.data.get("from", "")) == home or String(ev.data.get("to", "")) == home:
			return "a round to or from the player's home: %s" % str(ev.data)
	return ""


func a_trader_calls_at_the_players_home() -> String:
	var w := _world()
	_a_sells(w)
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var before := {}
	for st in Places.stores(w, defs, Places.area(w, home)):
		for sk in st.storage:
			before[sk.item] = int(before.get(sk.item, 0)) + int(sk.qty)
	var c = _round_from(w, a, home, "sell")
	if c == null:
		return "no round to the player's home"
	var called := -1
	var hours := 0
	while c.ai.has("round") and hours < 72:
		Sim.run(w, defs, Clock.HOUR)
		hours += 1
		if called < 0 and not _events(w, "round_called").is_empty():
			called = hours
	if called < 0:
		return "never called at the player's home (%s)" % (str(c.ai.get("round", {})) if c.ai.has("round") else "home again")
	if c.ai.has("round"):
		return "still out after %d hours" % hours
	var after := {}
	for st in Places.stores(w, defs, Places.area(w, home)):
		for sk in st.storage:
			after[sk.item] = int(after.get(sk.item, 0)) + int(sk.qty)
	# 0.92: a neighbour's parcel of food asked for (Asks: the homestead short, a village well off
	# beside it since 0.92's made maps) is a gift the household then eats from, not a round dealing
	# with the player's stores: then it is the deal itself that must not be at home
	var parcel := false
	for ev in w.events:
		if String(ev.kind) == "sent_food" and String(ev.data.get("to", "")) == home:
			parcel = true
		if String(ev.kind) == "round_dealt" and home in [String(ev.data.get("to", "")), String(ev.data.get("from", ""))]:
			return "a round dealt at the player's home: %s" % JSON.stringify(ev.data)
	if parcel:
		before.erase(FOOD)
		after.erase(FOOD)
	for item in [FOOD, "coin"]:
		if int(after.get(item, 0)) != int(before.get(item, 0)):
			return "the player's stores were dealt with: %s %d -> %d" % [item, int(before.get(item, 0)), int(after.get(item, 0))]
	if hours - called < Rounds.STAY_HOURS:
		return "went home %d hours after calling (waits %d)" % [hours - called, Rounds.STAY_HOURS]
	return _ok_world(w)


func who_goes_and_why() -> String:
	if Rounds.reason({"days": 30.0, "coin": 0}) != "sell":
		return "plenty doesn't sell"
	if Rounds.reason({"days": 2.0, "coin": 10}) != "buy":
		return "short with coin doesn't buy"
	if Rounds.reason({"days": 2.0, "coin": 0}) != "buy":
		return "short and penniless doesn't go to barter"
	if Rounds.reason({"days": 10.0, "coin": 9}) != "goods":
		return "coin to spend doesn't go"
	var ms := [{"id": "x", "mid": Vector2(0, 0), "days": 40.0, "coin": 0}, {"id": "near_rich", "mid": Vector2(30, 0), "days": 40.0, "coin": 0},
			{"id": "near_short", "mid": Vector2(40, 0), "days": 1.0, "coin": 10}, {"id": "far_short", "mid": Vector2(500, 0), "days": 0.0, "coin": 30}]
	if Rounds.target(ms[0], "sell", ms) != "near_short":
		return "sold to %s, not the short neighbour who can pay" % Rounds.target(ms[0], "sell", ms)
	var buyer := {"id": "y", "mid": Vector2(35, 0), "days": 1.0, "coin": 10}
	if Rounds.target(buyer, "buy", ms + [buyer]) not in ["x", "near_rich"]:
		return "bought from %s" % Rounds.target(buyer, "buy", ms + [buyer])
	var w := _world()
	var c = Rounds.carrier(w, defs, a)
	if c == null or c.id == w.pc or c.ai.has("trader"):
		return "carrier %s" % str(c)
	var head = load("res://sim/systems/pacts.gd").head_of(w, defs, a)
	if c == head and Places.members(w, a).filter(func(m): return m != head and load("res://sim/systems/trouble.gd")._grown(w, defs, m)).size() > 0:
		return "the head carries while another could"
	return ""


func far_coin_is_its_purses() -> String:
	var w := _world()
	Far.ensure(w, defs)
	var total := func() -> int:
		var n := int(w.ledger.get("coin", 0))
		for p in w.far.places:
			n += Far.purse(defs, p)
		return n
	var before: int = total.call()
	Skip.begin(w, defs)
	var visits := 0
	for i in 200:
		var seen := w.events.size()
		Far.day(w, defs, true)
		visits += _events(w, "trader_came", seen).size()
		w.time += Clock.DAY
	if visits == 0:
		return "no far trader in 200 days"
	var after: int = total.call()
	var capped := false
	for p in w.far.places:
		capped = capped or Far.purse(defs, p) >= Far.PURSE_MOST
	if after != before and not capped:
		return "coin on the map and in the far purses %d -> %d over %d visits" % [before, after, visits]
	return ""


func far_traders_carry_their_villages_goods() -> String:
	var w := _world()
	Far.ensure(w, defs)
	# What a frozen village's summary says it has to spare (Atlas.spare_goods): its own goods.
	# (0.93: the nearest pair may now be the map's well-off village, its stores full of goods
	# worth more than hides: emptied of everything, so its goods are just what is put here.)
	for st in Places.stores(w, defs, Places.area(w, a)):
		for sk in st.storage.duplicate():
			w.ledger_change(sk.item, -int(sk.qty))
			st.storage.erase(sk)
	_put(w, a, FOOD, _plenty(w, a))
	_put(w, a, "hide", 10)
	var sg: Dictionary = load("res://sim/systems/atlas.gd").spare_goods(w, defs, a, Places.members(w, a).size())
	if int(sg.get(FOOD, 0)) <= 0 or int(sg.get("hide", 0)) != 5:
		return "spare goods %s (%d barley, 10 hides)" % [str(sg), _plenty(w, a)]
	# A far place standing for it carries those, not its kind's list, and takes back what comes home.
	var p: Dictionary = w.far.places[0]
	p["goods"] = {"iron": 20, "wool": 30}
	p["hungry"] = 0
	var makes := {}
	for g in defs.config.far.kinds[p.kind].makes:
		makes[String(g.item)] = true
	var pk: Dictionary = Far._pack(w, defs, p)
	var carried := {}
	var brought := {}   # (0.89 changed it: every trader also brings a few remedies to sell, far.trader.remedies)
	for r in defs.config.far.trader.get("remedies", []):
		brought[String(r.item)] = true
	for st in pk.stacks:
		if not pk.kit.has(st.item) and st.item != "coin" and not brought.has(st.item):
			carried[st.item] = int(st.qty)
	for item in carried:
		if not item in ["iron", "wool"]:
			return "carried %s, not the village's own (%s)" % [item, str(carried)]
	if carried.is_empty():
		return "carried nothing of its goods"
	if int(p.goods.get("iron", 0)) + int(carried.get("iron", 0)) != 20:
		return "what went on the road didn't come off its goods: %s" % str(p.goods)
	Far._carry_home(defs, p, pk.stacks, pk.kit)
	if int(p.goods.get("iron", 0)) != 20 or int(p.goods.get("wool", 0)) != 30:
		return "unsold goods didn't come home: %s" % str(p.goods)
	return ""


func a_short_run_trades() -> String:
	var w := _world()
	w.checks = false
	w.pc_entity().action = null
	Skip.begin(w, defs)
	var seen := w.events.size()
	for i in 60:
		Chronicle.day(w, defs)
	var dealt := _events(w, "round_dealt", seen).size()
	var set := _events(w, "round_set", seen).size()
	var back := _events(w, "round_back", seen).size()
	print("   60 days: %d rounds set out, %d dealt, %d home" % [set, dealt, back])
	if set == 0 or dealt == 0:
		return "no village traded in 60 days (%d set out, %d dealt)" % [set, dealt]
	if back != set:
		return "%d set out, %d home" % [set, back]
	return ""
