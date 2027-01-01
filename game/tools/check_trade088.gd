extends SceneTree
## 0.88: neighbours trade for what they lack (the designer: "no one from Lindenthorpe walked down the
## road and asked for anything of Ithevael or vice versa... tie it back to need and core mechanics").
## Villages' rounds (systems/rounds.gd) go for what a household lacks, not only at food's extremes: a
## mid-band village with a field bare and no seed trades for seed; the food band follows the season;
## rounds stay rare on a fresh world; the player's village asks first (yes: a round from the stores,
## and what it gets comes home; no: nothing moves); a hungry neighbour calls at the player's home
## without touching its stores; and a reload mid-round goes on the same.
## tests/test_trade088.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_trade088.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Rounds := preload("res://sim/systems/rounds.gd")
const Petitions := preload("res://sim/systems/petitions.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const EventText := preload("res://view/event_text.gd")

const FOOD := "barley"
const SEED := "barley_seed"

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
	for name in ["a_mid_band_village_trades_for_seed", "the_buy_follows_the_season", "rounds_stay_rare_on_a_fresh_world",
			"the_players_village_asks_first", "no_leaves_the_stores_alone", "a_hungry_neighbour_calls_at_the_players_home",
			"a_reload_mid_round_goes_on_the_same"]:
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
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true, {"map": "made", "founds": true})   # (0.97: written for the founded start: the player's own homestead)
	w.checks = true
	w._defs = defs
	var ms: Array = Rounds.markets(w, defs)
	a = ""
	b = ""
	var best := INF
	for x in ms:
		for y in ms:
			var d: float = (x.mid as Vector2).distance_to(y.mid)
			if x.id < y.id and d < best and d <= Rounds.REACH and not x.get("lone", false) and not y.get("lone", false):   # (1.2: a village of one is a market now, that sends but is never sent to)
				best = d
				a = String(x.id)
				b = String(y.id)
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


func _put(w: World, pid: String, item: String, n: int) -> void:
	var st = Places.store_for(w, defs, Raids.members(w, pid)[0], Places.area(w, pid), item)
	if st == null:
		st = Raids.store_in(w, Places.area(w, pid))
	Inventory.add(st.storage, item, n)
	w.ledger_change(item, n)


## Every stack out of a village's stores that `pred` picks, through the ledger.
func _strip(w: World, pid: String, pred: Callable) -> void:
	for st in Places.stores(w, defs, Places.area(w, pid)):
		for sk in st.storage.duplicate():
			if pred.call(String(sk.item)):
				w.ledger_change(sk.item, -int(sk.qty))
				st.storage.erase(sk)


func _is_food(item: String) -> bool:
	return float(defs.get_def("items", item).get("properties", {}).get("nutrition", 0.0)) > 0.0


func _is_seed(item: String) -> bool:
	return "seed" in defs.get_def("items", item).get("tags", []) or item.ends_with("_seed")


## Food at `pid` set to `days` a head of barley (all other food out).
func _food_days(w: World, pid: String, days: float) -> void:
	_strip(w, pid, _is_food)
	var n: int = Places.food_days(w, defs, pid, Raids.per_day_food(defs)).people
	var nut := float(defs.get_def("items", FOOD).properties.nutrition)
	var units := ceili(days * maxi(1, n) * Raids.per_day_food(defs) / nut)
	while units > 0:   # (a stack at a time: a store's slot holds so many)
		var k := mini(units, 200)
		_put(w, pid, FOOD, k)
		units -= k


func _count(w: World, pid: String, item: String) -> int:
	return Places.count_at(w, defs, Places.area(w, pid), item)


func _days(w: World, pid: String) -> float:
	return float(Places.food_days(w, defs, pid, Raids.per_day_food(defs)).days)


func _events(w: World, kind: String, since := 0) -> Array:
	return w.events.slice(since).filter(func(ev): return String(ev.kind) == kind)


func _stock(w: World, pid: String) -> Dictionary:
	var out := {}
	for st in Places.stores(w, defs, Places.area(w, pid)):
		for sk in st.storage:
			out[String(sk.item)] = int(out.get(String(sk.item), 0)) + int(sk.qty)
	return out


## What a household holds: its stores and its people's packs.
func _held(w: World, pid: String) -> Dictionary:
	var out := _stock(w, pid)
	for o in Raids.members(w, pid):
		for sk in o.inventory:
			out[String(sk.item)] = int(out.get(String(sk.item), 0)) + int(sk.qty)
	return out


func _market(w: World, pid: String) -> Dictionary:
	return Rounds._market(w, defs, pid, Raids.per_day_food(defs))


func _ok_world(w: World) -> String:
	var errs = Invariants.check(w, defs)
	return "" if errs.is_empty() else "invariants: " + str(Array(errs).slice(0, 3))


## The player's home made a market of two or more, with goods a neighbour would want and no food;
## `b` (a neighbour in reach of it) with plenty. Returns the home's id, or "" if the map has none.
func _home_short(w: World) -> String:
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	if Rounds.home_market(w, defs).is_empty():
		return ""
	b = ""
	var best := INF
	var hm: Dictionary = Rounds.home_market(w, defs)
	for x in Rounds.markets(w, defs):
		var d: float = (x.mid as Vector2).distance_to(hm.mid)
		if d <= Rounds.REACH and d < best and not x.get("lone", false):   # (1.2: never sent to a village of one)
			best = d
			b = String(x.id)
	if b == "":
		return ""
	for x in Rounds.markets(w, defs):
		if String(x.id) != b:
			_food_days(w, String(x.id), 0.0)   # (nobody else has food to spare)
	_food_days(w, home, 0.5)
	_put(w, home, "hide", 20)
	_put(w, home, "stone", 40)
	_put(w, home, "poles", 30)
	_food_days(w, b, 40.0)
	return home


# --- scenarios --------------------------------------------------------------------------------

## A village in the middle of the food band (neither short nor glutted) with a field lying bare in
## spring and no seed sends for seed, to the neighbour that has it spare, and the seed comes home.
func a_mid_band_village_trades_for_seed() -> String:
	var w := _world()
	if a == "":
		return "no two villages within reach"
	# (0.93: the pair is the nearest two, either way about, and on seed 5 one is now the map's
	# well-off village of five: its carrier goes in a wool cloak, with room for four hides and two
	# poles, a deal too small to be worth the walk. The smaller household goes for seed.)
	if Raids.members(w, a).size() > Raids.members(w, b).size():
		var t := a
		a = b
		b = t
	# (0.97: the start village sits where its kind suits, and seed 5's nearest pair now holds a
	# village with no field: the nearest pair in reach whose smaller household farms, and less than 2 purses)
	var best := INF
	var ms0: Array = Rounds.markets(w, defs)
	for x in ms0:
		for y in ms0:
			var d: float = (x.mid as Vector2).distance_to(y.mid)
			if x.id == y.id or d > Rounds.REACH or d >= best or Raids.members(w, String(x.id)).size() > Raids.members(w, String(y.id)).size():
				continue
			if Farming.fields_in(w, defs, Places.area(w, String(x.id))).is_empty() or int(x.coin) >= 2 * Rounds.PURSE:
				continue
			best = d
			a = String(x.id)
			b = String(y.id)
	print("   (%s goes to %s for seed)" % [a, b])
	_at(w, "spring", 2, Rounds.SET_HOUR)
	var fields: Array = Farming.fields_in(w, defs, Places.area(w, a))
	if fields.is_empty():
		return "%s has no field" % a
	for f in fields:
		f.erase("crop")
	_strip(w, a, _is_seed)
	_food_days(w, a, 12.0)
	_put(w, a, "hide", 20)
	_put(w, a, "poles", 30)
	_put(w, b, SEED, 40)
	for x in Rounds.markets(w, defs):
		if String(x.id) != b and String(x.id) != a:
			_strip(w, String(x.id), _is_seed)
	var ms: Array = Rounds.markets(w, defs)
	var m := {}
	for x in ms:
		if String(x.id) == a:
			m = x
	if Rounds.reason(m) != "":
		return "a mid-band village (%.1f days, target %.1f) has a plain reason already: %s" % [float(m.days), float(m.target), Rounds.reason(m)]
	var why: String = Rounds._why(w, defs, m)
	if why != "seed":
		return "a bare field and no seed isn't a want: %s (%s)" % [why, str(m.get("want", {}))]
	Rounds._spares(w, defs, ms, why, m.want)
	var to: String = Rounds.target(m, why, ms)
	if to != b:
		return "went for seed to %s, not %s (which has 40)" % [to, b]
	var c = Rounds.carrier(w, defs, a)
	if c == null or not Rounds._set_out(w, defs, c, a, b, why, {}, m.want):
		return "no round set out"
	var led: Dictionary = w.ledger.duplicate()
	var seed_a := _count(w, a, SEED)
	var seed_b := _count(w, b, SEED)
	Rounds._finish(w, defs, c)
	if _count(w, a, SEED) <= seed_a or _count(w, b, SEED) >= seed_b:
		return "no seed came home: %s %d -> %d, %s %d -> %d (%s)" % [a, seed_a, _count(w, a, SEED), b, seed_b, _count(w, b, SEED), str(_events(w, "round_dealt"))]
	if _count(w, b, SEED) < Rounds.SEED_KEEP:
		return "%s parted with seed it keeps: %d left" % [b, _count(w, b, SEED)]
	for item in [SEED, "hide", "poles", FOOD]:
		if int(w.ledger.get(item, 0)) != int(led.get(item, 0)):
			return "%s: ledger changed" % item
	var dealt := _events(w, "round_dealt")
	for item in dealt[0].data.get("bought", {}):
		if item != SEED:
			return "a round out for seed bought %s too" % item
	print("   %s sold %s for %s" % [a, str(dealt[0].data.get("sold", {})), str(dealt[0].data.get("bought", {}))])
	return _ok_world(w)


## The buy follows the season: 10 days a head is plenty in spring and short in autumn; a neighbour
## with 13 has food to spare in spring, not in autumn.
func the_buy_follows_the_season() -> String:
	var w := _world()
	if a == "":
		return "no two villages within reach"
	_food_days(w, a, 10.0)
	_food_days(w, b, 13.0)
	_at(w, "spring", 3, Rounds.SET_HOUR)
	var ma := _market(w, a)
	var mb := _market(w, b)
	if Rounds.reason(ma) == "buy":
		return "10 days a head buys in spring (target %.1f)" % float(ma.target)
	if Rounds.target(ma, "buy", [ma, mb]) != b:
		return "in spring %s with 13 days (keep %.1f) isn't a seller" % [b, float(mb.keep)]
	_at(w, "autumn", 2, Rounds.SET_HOUR)
	ma = _market(w, a)
	mb = _market(w, b)
	if float(ma.get("forage", 0.0)) >= Rounds.FORAGE_GOOD and Rounds.reason(ma) == "buy":
		return "10 days a head buys in autumn with the land giving %.2f: it should gather first (0.97)" % float(ma.forage)
	ma["forage"] = 0.0   # (0.97: the land worked out, nothing to gather: then it buys for the season)
	if Rounds.reason(ma) != "buy":
		return "10 days a head doesn't buy in autumn (target %.1f)" % float(ma.target)
	if Rounds.target(ma, "buy", [ma, mb]) != "":
		return "in autumn %s with 13 days (keep %.1f) still sells" % [b, float(mb.keep)]
	if float(ma.target) <= float(Rounds.SHORT_DAYS):
		return "autumn's target %.1f isn't above the old band (%.1f)" % [float(ma.target), Rounds.SHORT_DAYS]
	_at(w, "winter", 14, Rounds.SET_HOUR)
	if float(_market(w, a).target) >= float(ma.target):
		return "the target doesn't fall through winter"
	# The deal: b at 30 days in autumn sells down to its keep, not the far traders' 30.
	_at(w, "autumn", 2, Rounds.SET_HOUR)
	_food_days(w, a, 1.0)
	_food_days(w, b, 30.0)
	_put(w, a, "coin", 40)
	var c = Rounds.carrier(w, defs, a)
	if c == null or not Rounds._set_out(w, defs, c, a, b, "buy"):
		return "no buyer set out"
	var before := _days(w, a)
	Rounds._finish(w, defs, c)
	if _days(w, a) <= before:
		return "nothing bought from a village 13 days over its keep (%s)" % str(_events(w, "round_dealt"))
	if _days(w, b) < float(_market(w, b).keep) - 1.0:
		return "%s sold below its keep: %.1f days a head left (keep %.1f)" % [b, _days(w, b), float(_market(w, b).keep)]
	return _ok_world(w)


## A fresh world in the day step for 30 days: some rounds, and not a flood.
func rounds_stay_rare_on_a_fresh_world() -> String:
	var w := _world()
	w.checks = false
	w.pc_entity().action = null
	var n_markets: int = Rounds.markets(w, defs).size()
	Skip.begin(w, defs)
	var seen := w.events.size()
	for i in 30:
		Chronicle.day(w, defs)
	var by_why := {}
	var by_place := {}
	for ev in _events(w, "round_set", seen):
		by_why[String(ev.data.why)] = int(by_why.get(String(ev.data.why), 0)) + 1
		by_place[String(ev.data.from)] = int(by_place.get(String(ev.data.from), 0)) + 1
	var total := 0
	for k in by_why:
		total += int(by_why[k])
	print("   30 days, %d markets: %d rounds, by reason %s, by village %s, %d dealt" % [n_markets, total, str(by_why), str(by_place), _events(w, "round_dealt", seen).size()])
	for pid in by_place:
		if int(by_place[pid]) > ceili(30.0 / Rounds.REST_DAYS):
			return "%s sent %d rounds in 30 days (rest %d days)" % [pid, int(by_place[pid]), Rounds.REST_DAYS]
	if total > 3 * n_markets:
		return "%d rounds in 30 days from %d markets: a flood" % [total, n_markets]
	return ""


## The player's village is short of food and a neighbour has it: on a day it would send a round, a
## villager asks the player; until the answer, nothing leaves the stores; yes, and the goods named go
## from the stores and what is got comes home into them.
func the_players_village_asks_first() -> String:
	var w := _world()
	var home := _home_short(w)
	if home == "":
		return "the player's home isn't a market with a neighbour in reach"
	var got := _ask(w, home)
	if got != "":
		return got
	var p: Dictionary = Petitions.pending(w)
	if String(p.get("kind", "")) != Rounds.KIND or String(p.get("to", "")) != b:
		return "the petition isn't a round to %s: %s" % [b, str(p)]
	var words: String = Petitions.words(w, defs, p)
	if not "short of food" in words or not Places.mid(w, b) in words:
		return "the petition's words: %s" % words
	print("   \"%s\"" % words)
	var before := _stock(w, home)
	# Nothing moves while it waits, and no second ask comes.
	for i in 2:
		Rounds._day(w, defs, false)
		w.time += Clock.DAY
	if _stock(w, home) != before:
		return "the stores moved before the answer"
	for e in w.living_people():
		if e.ai.has("round") and String(e.ai.round.from) == home:
			return "a round left the player's home unasked"
	if String(Petitions.pending(w).get("kind", "")) != Rounds.KIND:
		return "the petition went"
	var why: String = Petitions.answer(w, defs, "send")
	if why != "":
		return "sending was refused: %s" % why
	var c = w.entities.get(int(p.from))
	if c == null or not c.ai.has("round") or int(c.ai.round.get("asked", 0)) != 1:
		return "the one who asked didn't set out"
	var after := _stock(w, home)
	var left := false
	for item in p.goods:
		if int(after.get(item, 0)) < int(before.get(item, 0)):
			left = true
		if int(before.get(item, 0)) - int(after.get(item, 0)) > int(p.goods[item]):
			return "more %s left than was named (%d of %d)" % [item, int(before.get(item, 0)) - int(after.get(item, 0)), int(p.goods[item])]
	if not left:
		return "none of the goods named left the stores"
	var food := _days(w, home)
	Rounds._finish(w, defs, c)
	if _events(w, "round_dealt").is_empty():
		return "nothing dealt at %s" % b
	if _days(w, home) <= food:
		return "no food came home to the stores: %.2f -> %.2f days" % [food, _days(w, home)]
	var back := _events(w, "round_back")
	if back.is_empty() or int(back[-1].data.get("asked", 0)) != 1:
		return "the homecoming isn't marked as the player's"
	print("   %s" % EventText.told(back[-1], w, defs))
	return _ok_world(w)


## Days on, from the day the world stands at, until the player's home asks (at most 40). "" or why not.
func _ask(w: World, home: String) -> String:
	for d in 40:
		_at(w, "winter", 2 + d % 12, Rounds.SET_HOUR)   # (1.6, ordinary_day_trade: in spring the land gives them more for a day's gathering than the neighbour does for their hides)
		w.time += (d / 12) * defs.config.calendar.season_days * 4 * Clock.DAY   # (another year, the same season)
		var pe = w.entities.get(int(w.place_ids[home]))
		pe.ai.erase("round_at")
		var ms: Array = Rounds.markets(w, defs)
		if Rounds.ask_home(w, defs, ms, Rounds.home_market(w, defs), Clock.day(w.time)):
			return ""
	return "the player's home never asked in 40 days (want %s)" % Rounds.reason(Rounds.home_market(w, defs))


## No (and leaving it): nothing leaves the stores, and the village rests before it asks again.
func no_leaves_the_stores_alone() -> String:
	var w := _world()
	var home := _home_short(w)
	if home == "":
		return "the player's home isn't a market with a neighbour in reach"
	var got := _ask(w, home)
	if got != "":
		return got
	var before := _stock(w, home)
	var why: String = Petitions.answer(w, defs, "no")
	if why != "":
		return "no was refused: %s" % why
	if _stock(w, home) != before:
		return "the stores moved on a no"
	for e in w.living_people():
		if e.ai.has("round"):
			return "%s set out on a no" % e.name
	var today := Clock.day(w.time)
	for d in Rounds.REST_DAYS - 1:
		w.time += Clock.DAY
		if Rounds.ask_home(w, defs, Rounds.markets(w, defs), Rounds.home_market(w, defs), Clock.day(w.time)):
			return "asked again %d days after a no" % (Clock.day(w.time) - today)
	# A lapse is a no too.
	var w2 := _world()
	home = _home_short(w2)
	got = _ask(w2, home)
	if got != "":
		return got
	before = _stock(w2, home)
	w2.time = int(Petitions.pending(w2).until) + 1
	Petitions.hour(w2, defs)
	if not Petitions.pending(w2).is_empty():
		return "the petition didn't lapse"
	if _stock(w2, home) != before:
		return "the stores moved on a lapse"
	return _ok_world(w)


## A neighbour short of food, with coin and goods, finds the player's home the only place with food
## to spare in reach: live, it calls there ("to buy food"), waits for the player, and goes home with
## the player's stores untouched.
func a_hungry_neighbour_calls_at_the_players_home() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var home := Places.home_id(w, pc)
	var hm: Dictionary = Rounds.home_market(w, defs)
	if hm.is_empty():
		return "the player's home isn't a market"
	var buyer := ""
	for x in Rounds.markets(w, defs):
		if (x.mid as Vector2).distance_to(hm.mid) <= Rounds.REACH:
			buyer = String(x.id)
			break
	if buyer == "":
		return "no village in reach of the player's home"
	for x in Rounds.markets(w, defs):
		_food_days(w, String(x.id), 0.0)
	_food_days(w, home, 40.0)
	_put(w, buyer, "coin", 20)
	_put(w, buyer, "hide", 10)
	var before := _held(w, home)   # (0.97: stores and packs: a housemate may take hides from the store for their own)
	var c = null
	for d in 40:
		_at(w, "summer", 1 + d % 15, Rounds.SET_HOUR)
		w.time += (d / 15) * defs.config.calendar.season_days * 4 * Clock.DAY
		var pe = w.entities.get(int(w.place_ids[buyer]))
		pe.ai.erase("round_at")
		Rounds._day(w, defs, false)
		for e in w.living_people():
			if e.ai.has("round") and String(e.ai.round.from) == buyer:
				c = e
		if c != null:
			break
		for e in w.living_people():   # (another village's round: home at once, out of the way)
			if e.ai.has("round"):
				Rounds._finish(w, defs, e)
	if c == null:
		return "%s never set out in 40 days (reason %s)" % [buyer, Rounds.reason(_market(w, buyer))]
	if String(c.ai.round.to) != home or String(c.ai.round.why) != "buy":
		return "%s's round went to %s for %s, not to the player's home to buy" % [buyer, String(c.ai.round.to), String(c.ai.round.why)]
	var hours := 0
	var called = null
	while c.ai.has("round") and hours < 96:
		Sim.run(w, defs, Clock.HOUR)
		hours += 1
		if called == null and not _events(w, "round_called").is_empty():
			called = _events(w, "round_called")[0]
	if called == null:
		return "never called at the player's home"
	var words: String = EventText.told(called, w, defs)
	if not "to buy food" in words:
		return "the toast: %s" % words
	print("   \"%s\"" % words)
	var after := _held(w, home)
	if int(after.get("coin", 0)) != int(before.get("coin", 0)):   # (the household eats its barley meanwhile: nothing comes or goes by trade)
		return "the player's stores were dealt with: coin %d -> %d" % [int(before.get("coin", 0)), int(after.get("coin", 0))]
	# (1.1: the household may use its own hides meanwhile, for a snare's or a cloak's making: no deal is the proof)
	for ev in _events(w, "round_dealt"):
		if String(ev.data.get("to", "")) == home:
			return "the player's stores were dealt with: %s" % [ev.data]
	for ev in _events(w, "round_dealt"):
		if String(ev.data.get("to", "")) == home:
			return "a round dealt with the player's stores: %s" % str(ev.data)
	if c.ai.has("round"):
		return "still out after %d hours" % hours
	return _ok_world(w)


## An asked round reloaded on the road goes on the same: there, dealt, home, the same stores as the
## world that never stopped.
func a_reload_mid_round_goes_on_the_same() -> String:
	var w := _world()
	var home := _home_short(w)
	if home == "":
		return "the player's home isn't a market with a neighbour in reach"
	var got := _ask(w, home)
	if got != "":
		return got
	var p: Dictionary = Petitions.pending(w)
	if Petitions.answer(w, defs, "send") != "":
		return "sending was refused"
	var c = w.entities.get(int(p.from))
	Sim.run(w, defs, Clock.HOUR)   # (0.93: an hour, not three: the home's nearest neighbour may now be 80 tiles off, there and back in three)
	if not c.ai.has("round"):
		return "home already after an hour"
	var w2 := _reload(w)
	if w2 == null:
		return "didn't reload"
	var c2 = w2.entities.get(int(c.id))
	if not c2.ai.has("round") or JSON.stringify(c2.ai.round) != JSON.stringify(c.ai.round):
		return "the round changed on reload: %s / %s" % [str(c.ai.get("round")), str(c2.ai.get("round"))]
	for i in 72:
		if not c.ai.has("round") and not c2.ai.has("round"):
			break
		Sim.run(w, defs, Clock.HOUR)
		Sim.run(w2, defs, Clock.HOUR)
	if c.ai.has("round") or c2.ai.has("round"):
		return "still out after three days"
	if _stock(w, home) != _stock(w2, home):
		return "the stores differ after a reload: %s / %s" % [str(_stock(w, home)), str(_stock(w2, home))]
	if _events(w2, "round_back").is_empty():
		return "the reloaded round never came home"
	return _ok_world(w2)
