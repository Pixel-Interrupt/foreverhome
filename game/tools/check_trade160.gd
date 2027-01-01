extends "res://tools/check_wishes160.gd"
## 1.6 (ordinary_day_trade, long_to_be_rich, own_stall_sells, walls_when_unsafe): systems/setting_out.gd,
## systems/riches.gd, systems/wary.gd: when a village sends somebody to trade, what those who long to be rich do about
## it, and what is built by people who don't feel safe; in the bubble, by the hour, and in the day step.
## Each on a new made world (helpers from tools/check_longing160.gd and tools/check_wishes160.gd). tests/test_trade160.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_trade160.gd [-- --only <name>]

const Riches := preload("res://sim/systems/riches.gd")
const Consign := preload("res://sim/systems/consign.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Merc := preload("res://sim/systems/mercantile.gd")
const Wary := preload("res://sim/systems/wary.gd")
const WaylayRoads := preload("res://sim/systems/waylay.gd")
const Layout := preload("res://sim/systems/layout.gd")
const News := preload("res://sim/systems/news.gd")
const Trade := preload("res://sim/systems/trade.gd")

const TRADED := [
	"they_go_when_it_is_worth_it", "the_desperate_go_at_once", "danger_never_keeps_them_from_food", "a_short_village_with_a_good_patch_stays", "as_played_they_weigh_it_at_their_hour",
	"nothing_is_rolled_for",
	"who_longs_to_be_rich_makes_to_sell", "they_put_up_a_stall", "their_goods_sell_at_their_own_stall", "in_the_bubble_they_take_them_over",
	"they_go_on_the_rounds_first", "a_carriers_own_goal_makes_smaller_bargains_do",
	"trouble_is_remembered", "the_uneasy_wall_the_roads", "walls_count_for_safety_by_the_ring", "they_put_up_lights_and_a_tower", "the_safe_and_the_warned_leave_it",
	"riches_wait_for_food", "walls_wait_for_food", "the_player_is_sent_by_none_of_it", "riches_go_on_the_same_after_a_reload", "a_made_world_trades_by_itself",
]


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := String(Args.parse().get("only", ""))
	var failed := 0
	for name in TRADED:
		if only != "" and name != only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		failed += int(msg != "")
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------

func _clear(w: World, pid: String) -> void:
	for st in Places.stores(w, defs, Places.area(w, pid)):
		for sk in st.storage.duplicate():
			w.ledger_change(sk.item, -int(sk.qty))
			st.storage.erase(sk)
	Priorities.forget(w)


## Everyone's stores the same: `days` of food, and nothing else; so that only what a check puts there is traded.
func _plain(w: World, days: float) -> void:
	for p in w.map.places:
		if not Places.members(w, String(p.id)).is_empty() and Raids.store_in(w, Places.area(w, String(p.id))) != null:
			_clear(w, String(p.id))
			_feed(w, String(p.id), days)


func _look_of(w: World, pid: String) -> Dictionary:
	Longing.forget(w)
	Priorities.forget(w)
	var ms: Array = Rounds.markets(w, defs)
	for m in ms:
		if String(m.id) == pid:
			return SettingOut.look(w, defs, m, ms, {}, Clock.day(w.time))
	return {"no": pid}


func _market_of(w: World, pid: String) -> Dictionary:
	for m in Rounds.markets(w, defs):
		if String(m.id) == pid:
			return m
	return {}


func _sent(w: World, pid: String, from := 0) -> Dictionary:
	for ev in w.events.slice(from):
		if String(ev.kind) == "round_set" and String(ev.data.get("from", "")) == pid:
			return ev.data
	return {}


## `r` (`_smiths`) with far more food than it needs, and its neighbour with little of it and coin to pay.
func _larder_to_sell(w: World, r: Array) -> void:
	_feed(w, r[1], 60.0)
	_feed(w, r[3], 2.0)
	_put(w, r[3], "coin", 60)


## A thing that keeps and that `them` would give well over the asking for, as a visitor at a stall; "" for none.
func _wanted(w: World, them) -> String:
	for id in defs.ids("items"):
		var d: Dictionary = defs.get_def("items", id)
		if d.has("spoilage") or "coin" in d.get("tags", []) or float(d.get("weight", 1.0)) > 3.0 or Trade.base_worth(defs, id) < 8.0 or String(id).begins_with("written") or Trade.is_kept_thing(defs, id):
			continue
		var vu: Array = load("res://sim/systems/pricing.gd").lot(w, defs, them, id, 3, true, [[]]).units
		if float(vu[2]) > Trade.base_worth(defs, id) * 1.6:
			return id
	return ""


func _stall_at(w: World, pid: String):
	var area := Places.area(w, pid)
	for y in range(area.position.y, area.end.y - 1):
		for x in range(area.position.x, area.end.x - 2):
			if Building.placement_problem(w, defs, Riches.STALL, Vector2i(x, y)) == "":
				return w.add_structure(defs, Riches.STALL, Vector2i(x, y))
	return null


# --- ordinary_day_trade -------------------------------------------------------------------------

## Alike in everything, nobody goes. With something over that a neighbour goes without, they do; and the day step sends them.
func they_go_when_it_is_worth_it() -> String:
	var r := _smiths()
	var w: World = r[0]
	_plain(w, 15.0)
	var none := _look_of(w, r[1])
	if not none.is_empty():
		return "with nothing to spare they would go: %s" % none
	_larder_to_sell(w, r)
	var trip := _look_of(w, r[1])
	print("    a full larder, and a neighbour in want: %s" % trip)
	if trip.is_empty() or float(trip.net) <= 0.0:
		return "with a full larder and a neighbour going short: %s" % trip
	var n: int = w.events.size()
	Rounds._day(w, defs, true)
	var sent := _sent(w, r[1], n)
	return "" if String(sent.get("to", "")) == String(trip.to) else "the day step sent %s, not to %s" % [sent, trip.to]


## No food, no living off the land, and a full larder within reach: somebody is gone the same day, the day after a look
## that found nothing, and however many days since their last round.
func the_desperate_go_at_once() -> String:
	var r := _smiths()
	var w: World = r[0]
	_winter(w)
	_plain(w, 15.0)
	_feed(w, r[1], 1.0)
	_feed(w, r[3], 200.0)
	_put(w, r[1], "coin", 40)
	var pe = w.entities[int(w.place_ids[r[1]])]
	var today: int = Clock.day(w.time)
	pe.ai["round_at"] = today - 1
	pe.ai["trip"] = {"d": today - 1, "to": "", "why": "", "net": 0}
	var m := _market_of(w, r[1])
	print("    %.1f days of food, the land gives %s: pressed %s" % [m.days, m.get("forage"), SettingOut.pressed(m)])
	if not SettingOut.pressed(m) or not SettingOut.due(pe, m, today):
		return "a village with a day's food in winter waits"
	var n: int = w.events.size()
	Rounds._day(w, defs, true)
	var sent := _sent(w, r[1], n)
	print("    sent: %s" % sent)
	return "" if String(sent.get("why", "")) == "buy" else "nobody went to buy food: %s" % sent


## A road people are robbed on makes a bargain worth less; a trip for food is worth what it was, and danger says only which
## seller they'd go to first.
func danger_never_keeps_them_from_food() -> String:
	var r := _smiths()
	var w: World = r[0]
	_winter(w)
	_plain(w, 15.0)
	_feed(w, r[1], 1.0)
	var ms: Array = Rounds.markets(w, defs)
	var m: Dictionary = SettingOut._by_id(ms, r[1])
	var o: Dictionary = SettingOut._by_id(ms, r[3])
	var c = Rounds.carrier(w, defs, r[1])
	Rounds.aways(w, m, ms)
	var found := []
	for why in ["buy", "goods"]:
		SettingOut._weigh(w, defs, m, c, o, why, 200.0, found)
	var on: Vector2i = (Places.area(w, r[1]).get_center() + Places.area(w, r[3]).get_center()) / 2
	w.entities[int(w.place_ids[r[1]])].ai[WaylayRoads.ILL] = [[on.x, on.y, Clock.day(w.time)]]
	for why in ["buy", "goods"]:
		SettingOut._weigh(w, defs, m, c, o, why, 200.0, found)
	var d: float = WaylayRoads.danger(w, r[1], r[3])
	print("    danger %.2f: food worth %.1f then %.1f, goods %.1f then %.1f" % [d, found[0].net, found[2].net, found[1].net, found[3].net])
	if d <= 0.0 or float(found[3].net) >= float(found[1].net):
		return "a dangerous road is worth as much for goods"
	if not is_equal_approx(float(found[2].net), float(found[0].net)):
		return "danger makes food worth less"
	return "" if float(found[2].score) < float(found[0].score) else "danger doesn't decide between sellers"


## The work lost at home counts: what would send a village with its food in doesn't send one short of it that has a good
## patch to gather.
func a_short_village_with_a_good_patch_stays() -> String:
	var r := _smiths()
	var w: World = r[0]
	var m := {}
	for d in 60:   # (a day the land gives a living)
		_plain(w, 15.0)
		_feed(w, r[1], 8.0)
		m = _market_of(w, r[1])
		if float(m.get("forage", 0.0)) >= 2.0 * Rounds.FORAGE_GOOD and float(m.target) > 9.0:
			break
		w.time += Clock.DAY
	var ms: Array = Rounds.markets(w, defs)
	var c = Rounds.carrier(w, defs, r[1])
	var o: Dictionary = SettingOut._by_id(ms, r[3])
	Rounds.aways(w, m, ms)
	var many: float = Merc.market_cost(w, defs, m, c, o)
	for x in Places.members(w, r[1]):   # (the rest of them laid up: nobody to gather in the carrier's place)
		if x.id != c.id:
			x.in_break = true
	var short: float = Merc.market_cost(w, defs, m, c, o)
	var full: float = Merc.market_cost(w, defs, m.merged({"days": 60.0}, true), c, o)
	print("    the walk costs them %.1f short of food, %.1f with it in, and %.1f with others there to gather" % [short, full, many])
	if many > short:
		return "with others to gather it costs more"
	if short <= full:
		return "a short village's hands are worth no more at home: %.1f, %.1f" % [short, full]
	var worth := (short + full) / 2.0
	var found := []
	SettingOut._weigh(w, defs, m, c, o, "goods", worth / 0.5, [])
	SettingOut._weigh(w, defs, m, c, o, "goods", worth, found)
	SettingOut._weigh(w, defs, m.merged({"days": 60.0}, true), c, o, "goods", worth, found)
	return "" if found.size() == 2 and float(found[0].net) < 0.0 and float(found[1].net) > 0.0 else "the same bargain: %s" % [found]


## As played: weighed once, at the village's own hour, kept, and gone in the morning. The same after a reload in between.
func as_played_they_weigh_it_at_their_hour() -> String:
	var r := _smiths()
	var w: World = r[0]
	_plain(w, 15.0)
	_larder_to_sell(w, r)
	Skip.begin(w, defs)
	Skip.finish(w, defs, 1, Places.home_id(w, w.pc_entity()))
	var pe = w.entities[int(w.place_ids[r[1]])]
	pe.ai.erase("round_at")
	pe.ai.erase("trip")
	for e in w.living_people():
		e.ai.erase("round")
	w.time += Clock.DAY - w.time % Clock.DAY + (Rounds.SET_HOUR + 1) * Clock.HOUR
	var hour := -1
	var w2: World = null
	for h in 24:
		SettingOut.hour(w, defs)
		if pe.ai.has("trip"):
			hour = Clock.hour(w.time)
			w2 = _load(w)
			break
		w.time += Clock.HOUR
	if hour < 0:
		return "a day went by and they never weighed it"
	var trip: Dictionary = pe.ai.trip
	print("    weighed at %d: %s" % [hour, trip])
	if String(trip.to) == "":
		return "a full larder, and nowhere worth taking any of it"
	for x in [w, w2]:
		x.time += (int(trip.d) - Clock.day(x.time)) * Clock.DAY + (Rounds.SET_HOUR - Clock.hour(x.time)) * Clock.HOUR
		var n: int = x.events.size()
		Rounds.hour(x, defs)
		var sent := _sent(x, r[1], n)
		if String(sent.get("to", "")) != String(trip.to):
			return "in the morning they sent %s" % sent
	return "" if _saved(w) == _saved(w2) else "a reload between the weighing and the morning changed it: %s" % _diff(JSON.parse_string(_saved(w)), JSON.parse_string(_saved(w2)), "")


## Two worlds that differ only in their dice send the same people the same day.
func nothing_is_rolled_for() -> String:
	var got := []
	for k in 2:
		var r := _smiths()
		var w: World = r[0]
		w.rng.seed = 100 + k
		var s0: int = w.rng.state
		var n: int = w.events.size()
		Rounds._day(w, defs, true)
		if w.rng.state != s0:
			return "the day's rounds drew from the world's dice"
		got.append(w.events.slice(n).filter(func(ev): return String(ev.kind) == "round_set").map(func(ev): return [ev.data.from, ev.data.to, ev.data.why]))
	return "" if got[0] == got[1] else "%s, and %s" % got


# --- long_to_be_rich, own_stall_sells -------------------------------------------------------------

func who_longs_to_be_rich_makes_to_sell() -> String:
	var r := _wanting("purpose", _goal("wealth"))
	var w: World = r[0]
	var e = r[2]
	e.skills["smithing"] = 12.0
	var way := _live(w, e, "to_sell")
	print("    %s" % [way])
	if String(way.get("src", "")) != "to_sell" or String(way.get("name", "")) != "longing":
		if String(way.get("src", "")) != "own_stall":
			return "longing to be rich, they go after %s" % way
	var c := _way(w, e, "to_sell")
	if c.is_empty():
		return "nothing worth making"
	var d = _day_of(w, e, r[3], Longing._home_supply(w, defs, r[1]))
	c.merge({"src": "to_sell", "need": "purpose"})
	var had := Places.count_at(w, defs, r[3], String(defs.get_def("processes", String(c.p)).outputs[0].item))
	var used: float = Longing._make_day(w, defs, d, c, 10.0)
	var got: int = Places.count_at(w, defs, r[3], String(defs.get_def("processes", String(c.p)).outputs[0].item)) - had
	print("    %.1f hours: %d made, %s" % [used, got, e.ai.get("wares")])
	if used <= 0.0 or got <= 0 or int(e.ai.get("wares", {}).values().reduce(func(a, b): return a + b, 0)) != got:
		return "%.1f hours at it made %d, and they call %s theirs" % [used, got, e.ai.get("wares")]
	if int(e.ai.get("longing", {}).get("p", 0)) <= 0 or int(e.ai.longing.p) < int(e.ai.longing.get("e", 0)):   # (all of the making; the gathering for it isn't)
		return "a day's work to sell gave their purpose %s" % [e.ai.get("longing")]
	e.ai.erase("aim")
	return _ledger(w) if _way(w, e, "to_sell").is_empty() else "somebody without the goal is sent to it"


## No stall in the village: they plan one, and raise it.
func they_put_up_a_stall() -> String:
	var r := _wanting("purpose", _goal("wealth"))
	var w: World = r[0]
	var e = r[2]
	w.plans.clear()
	_put(w, r[1], "poles", 20)
	_put(w, r[1], "thatch", 20)
	if Buildings.market(w, defs, r[1]) != null:
		return "there is a stall there already"
	var way := _live(w, e, "own_stall")
	if String(way.get("name", "")) != "plan_build" or String(way.get("type", "")) != Riches.STALL:
		return "without a stall: %s" % way
	for i in 4:
		way = _way(w, e, "own_stall")
		if way.is_empty() or Buildings.market(w, defs, r[1]) != null:
			break
		Riches._stall_day(w, defs, _day_of(w, e, r[3], Longing._home_supply(w, defs, r[1])), way, 12.0)
	return _ledger(w) if Buildings.market(w, defs, r[1]) != null else "four days, and no stall"


## [world, place, e, area, item]: a seeker with six of a thing they made, on the shelf, and a stall at home.
func _with_wares() -> Array:
	var r := _wanting("purpose", _goal("wealth"))
	var w: World = r[0]
	if _stall_at(w, r[1]) == null:
		print("    (no room for a stall)")
	var item := _wanted(w, Places.members(w, _other(w, r[1]))[0])
	_put(w, r[1], item, 6 - Places.count_at(w, defs, r[3], item))
	Riches.made(r[2], item, 6)
	Longing.forget(w)
	return [w, r[1], r[2], r[3], item]


func their_goods_sell_at_their_own_stall() -> String:
	var r := _with_wares()
	var w: World = r[0]
	var e = r[2]
	var way := _way(w, e, "own_stall")
	if String(way.get("goal", "")) != Riches.GOAL:
		return "with goods to sell and a stall at home: %s" % way
	Riches._stall_day(w, defs, _day_of(w, e, r[3]), way, 4.0)
	var there: Dictionary = Consign.left_of(w, r[1], e.id)
	if int(there.get(r[4], 0)) != 6 or e.ai.has("wares"):
		return "at the stall: %s; still theirs to take: %s" % [there, e.ai.get("wares")]
	var c = Places.members(w, _other(w, r[1]))[0]
	Inventory.add(c.inventory, "coin", 300)
	w.ledger_change("coin", 300)
	c.ai["round"] = {"from": Places.home_id(w, c), "to": r[1], "x": r[3].get_center().x, "y": r[3].get_center().y, "stage": "out", "kit": {}, "why": "sell", "until": w.time + 5 * Clock.DAY, "since": w.time}
	Rounds._reach(w, defs, c)
	var owed := Consign.owed_to(w, r[1], e.id)
	print("    a visitor bought %d; %d coin waits" % [6 - int(Consign.left_of(w, r[1], e.id).get(r[4], 0)), owed])
	if owed <= 0:
		return "a visitor with a full purse bought none of it"
	var had := Purpose.coin_of(w, defs, e)
	if Riches._stall_day(w, defs, _day_of(w, e, r[3]), _way(w, e, "own_stall"), 4.0) <= 0.0 or Inventory.count(e.inventory, "coin") < owed:
		return "their coin wasn't fetched"
	if Purpose.coin_of(w, defs, e) <= had:
		return "and it counts for nothing toward the goal"
	# the share: smaller the better they think of the seller
	var k = Consign.keeper(w, defs, r[1])
	w.opinions[Vector2i(k.id, e.id)] = 0.0
	var plain := Consign.share(w, defs, r[1], e.id)
	w.opinions[Vector2i(k.id, e.id)] = 60.0
	if Consign.share(w, defs, r[1], e.id) >= plain:
		return "a friend's share is no smaller"
	return _ledger(w)


func _other(w: World, pid: String) -> String:
	for m in Rounds.markets(w, defs):
		if String(m.id) != pid and not m.get("lone", false):
			return String(m.id)
	return ""


## With the player come to live there: fetched, carried over, and left with the keeper, a think at a time.
func in_the_bubble_they_take_them_over() -> String:
	var r := _with_wares()
	var w: World = r[0]
	var e = r[2]
	Skip.begin(w, defs)
	Skip.finish(w, defs, 0, r[1])
	Riches.made(e, r[4], 0 if e.ai.has("wares") else 6)
	var pc = w.pc_entity()
	pc.pos = e.pos
	var took := _played(w, e, func(): return _way(w, e, "own_stall"), func(): return not Consign.left_of(w, r[1], e.id).is_empty())
	print("    tier %d: at the stall after %.1f hours: %s" % [e.tier, took, Consign.left_of(w, r[1], e.id)])
	return _ledger(w) if took >= 0.0 else "never taken over (%s)" % e.ai.get("goal", "")


func they_go_on_the_rounds_first() -> String:
	var r := _smiths()
	var w: World = r[0]
	var first = Rounds.carrier(w, defs, r[1])
	for e in Places.members(w, r[1]):
		if e.id != w.pc and e != first and Rounds.able(w, defs, e) and e != load(Rounds.PACTS).head_of(w, defs, r[1]):
			e.ai["aim"] = {"id": _goal("wealth"), "skill": "", "since": w.time}
			var now = Rounds.carrier(w, defs, r[1])
			var p0 := int(e.ai.get("longing", {}).get("p", 0))
			Longing.gave(defs, e, "social", 1.0)
			return "" if now == e and int(e.ai.longing.p) - p0 == 100 else "the carrier is %d, not %d; an hour's dealing gave %s" % [now.id, e.id, e.ai.longing]
	return "nobody else there to go"


func a_carriers_own_goal_makes_smaller_bargains_do() -> String:
	var r := _wanting("purpose", _goal("wealth"))
	var e = r[2]
	var last := -1.0
	for lv in [0.0, 30.0, 60.0, 100.0]:
		e.needs["purpose"] = lv
		var l := Riches.least(defs, e, 10.0)
		if l < last or l > 10.0:
			return "at %d purpose the least is %.1f, after %.1f" % [lv, l, last]
		last = l
	e.needs["purpose"] = 0.0
	return "" if Riches.least(defs, e, 10.0) < 6.0 and last == 10.0 else "from %.1f to %.1f" % [Riches.least(defs, e, 10.0), last]


# --- walls_when_unsafe --------------------------------------------------------------------------

## [world, place, e, area]: everyone content at home; `days` ago, `e` was robbed on the road.
func _robbed(days: float, food := 60.0) -> Array:
	var r := _smiths(food)
	var w: World = r[0]
	var e = r[2]
	w.time += 30 * Clock.DAY   # (a past to have been robbed in)
	Priorities.forget(w)
	e.skills["smithing"] = 0.0
	e.ai.erase("aim")
	w.plans.clear()
	e.skills["construction"] = 8.0
	for item in ["poles", "thatch", "stone", "timber", "planks"]:
		if defs.has("items", item):
			_put(w, r[1], item, 60)
	for o in Places.members(w, r[1]):
		o.ai.erase("news")
		o.ai.erase("threat_until")
	if days >= 0.0:
		_tell(w, e, days)
	return [w, r[1], e, Places.area(w, r[1])]


func _tell(w: World, e, days: float) -> void:
	e.ai["news"] = [{"k": "waylaid", "p": "", "t": w.time - int(days * Clock.DAY), "a": e.id, "nm": e.name, "s": "", "o": "", "n": 1, "x": 3, "y": 3, "c": 2, "got": w.time, "by": -1, "h": 0}]
	Wary._troubles.clear()


func _safety(w: World, e) -> Dictionary:
	Standing._facts_at = [-1, -1]
	return Standing.safety(w, defs, e, defs.get_def("needs", "safety").change)


## It fades evenly over the data's days, for everyone at home, and the word of it kept shorter still counts apart.
func trouble_is_remembered() -> String:
	var r := _robbed(-1.0)
	var w: World = r[0]
	var o = Places.members(w, r[1])[-1]
	var calm := float(_safety(w, o).target)
	var last := -1.0
	for d in [5.0, 10.0, 15.0, 19.0, 21.0]:
		_tell(w, r[2], d)
		var now := float(_safety(w, o).target)
		if now < last:
			return "%.0f days on it weighs more than before: %.1f, then %.1f" % [d, last, now]
		last = now
	_tell(w, r[2], 5.0)
	var fresh := float(_safety(w, o).target)
	print("    Safety settles at %.0f; five days after a robbery at %.0f" % [calm, fresh])
	return "" if fresh < calm and last == calm else "from %.1f to %.1f, and back to %.1f" % [calm, fresh, last]


func the_uneasy_wall_the_roads() -> String:
	var r := _robbed(5.0)
	var w: World = r[0]
	var e = r[2]
	e.needs["safety"] = float(_safety(w, e).target)
	var way := _way(w, e, "walls")
	print("    %s" % way)
	if String(way.get("goal", "")) != "plan_build" or Buildings.effect(defs, String(way.type), "defence") <= 0.0:
		return "uneasy, with poles and stone in store: %s" % way
	var o := Longing.option(w, defs, e, true, func(_s): return false)
	if String(o.get("need", "")) != "safety" or not String(o.get("src", "")) in ["walls", "tower", "lights"]:
		return "what they go after is %s" % o
	var n: int = Buildings.at_home(w, defs, r[3], "defence").size()
	for i in 12:
		way = _way(w, e, "walls")
		if way.is_empty() or Buildings.at_home(w, defs, r[3], "defence").size() > n:
			break
		if Wary._day(w, defs, _day_of(w, e, r[3], Longing._home_supply(w, defs, r[1])), way, 12.0) <= 0.0:
			return "the day step did nothing of %s" % way
	return _ledger(w) if Buildings.at_home(w, defs, r[3], "defence").size() > n else "twelve days, and no wall stands"


## More of the way in walled, more Safety: evenly, and no further than the ring asks for.
func walls_count_for_safety_by_the_ring() -> String:
	var r := _robbed(0.0)
	var w: World = r[0]
	var wanted: int = Layout.walls_wanted(w, r[3])
	var last := float(_safety(w, r[2]).target)
	for i in wanted:
		var ws: Dictionary = Layout.wall_site(w, defs, r[3], "palisade", Places.members(w, r[1]))
		if not ws.has("type"):
			print("    (room for %d of %d)" % [i, wanted])
			return "" if i > 0 else "no room for a wall"
		w.add_structure(defs, String(ws.type), ws.at)
		var now := float(_safety(w, r[2]).target)
		if absf(now - last - 10.0 / wanted) > 0.01:
			return "stretch %d of %d: from %.1f to %.1f" % [i + 1, wanted, last, now]
		last = now
	return "" if _way(w, r[2], "walls").is_empty() else "the ring is whole, and they would wall on"


func they_put_up_lights_and_a_tower() -> String:
	var r := _robbed(5.0)
	var w: World = r[0]
	var e = r[2]
	var way := _way(w, e, "lights")
	if String(way.get("goal", "")) != "plan_build" or not bool(defs.get_def("structures", String(way.type)).get("lamp", false)):
		return "no light: %s" % way
	if Wary._day(w, defs, _day_of(w, e, r[3], Longing._home_supply(w, defs, r[1])), way, 12.0) <= 0.0:
		return "the day step did nothing of %s" % way
	if not _way(w, e, "tower").is_empty():
		return "somebody who knows no tower would raise one"
	w.plans.clear()
	var t := String(Buildings.types_with(defs, "watch")[0])
	load("res://sim/systems/plans.gd").learn(w, defs, e, t, "taught")
	e.skills["construction"] = 20.0
	way = _way(w, e, "tower")
	print("    %s" % way)
	return "" if String(way.get("goal", "")) == "plan_build" and String(way.type) == t else "knowing how, they raise no tower: %s" % way


## Nobody troubled and nothing wanting, nobody walls; and once word of a band comes, it is the household's want, not this.
func the_safe_and_the_warned_leave_it() -> String:
	var r := _robbed(-1.0)
	var w: World = r[0]
	var e = r[2]
	w.add_structure(defs, "watchtower", r[3].position)
	if float(_safety(w, e).target) < 100.0:
		return "with a watchtower and no trouble, Safety settles at %s" % _safety(w, e)
	for src in ["walls", "tower", "lights"]:
		if not _way(w, e, src).is_empty():
			return "safe, and still: %s" % _way(w, e, src)
	r = _robbed(5.0)
	r[2].ai["threat_until"] = r[0].time + Clock.DAY
	return "" if _way(r[0], r[2], "walls").is_empty() else "warned of a band, they go after walls for themselves too"


func walls_wait_for_food() -> String:
	var r := _robbed(5.0, 0.0)
	var w: World = r[0]
	r[2].needs["safety"] = 20.0
	var o := Longing.option(w, defs, r[2], true, func(_s): return false)
	return "" if o.is_empty() or float(o.score) <= Longing.LOW + 0.001 else "with no food at home: %s" % o


func riches_wait_for_food() -> String:
	var r := _wanting("purpose", _goal("wealth"), 0.0)
	var w: World = r[0]
	var o := Longing.option(w, defs, r[2], true, func(_s): return false)
	if not o.is_empty() and float(o.score) > Longing.LOW + 0.001:
		return "with no food at home: %s" % o
	return ""


func the_player_is_sent_by_none_of_it() -> String:
	var r := _with_wares()
	var w: World = r[0]
	var pc = w.pc_entity()
	pc.ai["aim"] = {"id": _goal("wealth"), "skill": "", "since": w.time}
	pc.needs["purpose"] = 0.0
	pc.needs["safety"] = 0.0
	return "" if Longing.option(w, defs, pc, true, func(_s): return false).is_empty() and Consign.keeper(w, defs, r[1]) != pc else "the player's character is moved"


func riches_go_on_the_same_after_a_reload() -> String:
	var w := World.new()   # (the map in the data: as the_same_after_a_reload)
	w.found(defs, 7, UTC, true, {"founds": true})
	w._defs = defs
	w.time += 9 * Clock.HOUR - w.time % Clock.DAY + (0 if w.time % Clock.DAY <= 9 * Clock.HOUR else Clock.DAY)
	var pid := Places.home_id(w, w.pc_entity())
	for p in w.map.places:
		if Places.members(w, pid).size() < 4 and Places.members(w, String(p.id)).size() >= 4:
			pid = String(p.id)
	_feed(w, pid, 60.0)
	_stall_at(w, pid)
	_put(w, pid, "torch", 12)
	_put(w, pid, "poles", 20)
	w.pc_entity().pos = Places.members(w, pid).filter(func(e): return e.id != w.pc)[0].pos
	for e in Places.members(w, pid):
		if e.id != w.pc:
			_content(e)
			e.needs["purpose"] = 20.0
			e.ai["aim"] = {"id": _goal("wealth"), "skill": "", "since": w.time}
			Riches.made(e, "torch", 2)
	Tiers.update(w, defs)
	_leave_chores(w, pid)
	Sim.run(w, defs, Clock.HOUR / 4)
	var w2: World = _load(w)
	w2._defs = defs
	var did := {}
	for h in 5:
		for x in [w, w2]:
			_leave_chores(x, pid)
			Sim.run(x, defs, Clock.HOUR)
		for e in Places.members(w, pid):
			did[String(e.ai.get("goal", ""))] = true
	print("    %s went after %s; at the stall: %s" % [pid, did.keys(), w.entities[int(w.place_ids[pid])].ai.get("consign")])
	if not w.entities[int(w.place_ids[pid])].ai.has("consign") and not did.has("own_stall"):
		return "nobody went to the stall"
	return _diff(JSON.parse_string(_saved(w)), JSON.parse_string(_saved(w2)), "")


## A made world left alone: rounds go out, goods are left at their own villages' stalls, and sold there.
func a_made_world_trades_by_itself() -> String:
	var w := World.new()
	w.found(defs, 5, UTC, true, {"map": "made"})
	w._defs = defs
	Skip.begin(w, defs)
	var n := {}
	for d in 80:
		var last: int = w.events_purged + w.events.size()
		Chronicle.day(w, defs)
		for ev in w.events.slice(maxi(0, last - w.events_purged)):
			var k := String(ev.kind)
			if k in ["round_set", "left_to_sell", "left_sold", "sales_collected", "laid_for_safety"]:
				if k in ["left_to_sell", "left_sold"] and not ev.who.is_empty():
					var e = w.entities.get(int(ev.who[0]))
					k += " (own)" if e != null and Places.home_id(w, e) == String(ev.data.place) else " (away)"
				n[k] = int(n.get(k, 0)) + 1
	print("    in 80 days: %s" % n)
	return "" if int(n.get("round_set", 0)) > 10 and int(n.get("left_to_sell (own)", 0)) > 0 else "hardly any of it: %s" % n
