extends "res://tools/check_mercantile130.gd"
## 1.3.2 (market_day_draws; the designer: "its market day in ardbakk and I can't see anyone visiting"):
## a market on its day draws the villages in reach that have something to trade there, by what is in
## their stores and what their hands are needed for, with no roll and no word for poor or rich.
##  - the_rolls_are_even_and_apart: a village's roll of the day (ordinary rounds) is even, and one
##    day's says nothing of the next's, nor one purpose's of another's.
##  - what_is_in_the_stores_decides: the same two villages, their stores changed: nothing beyond their
##    own use, and they stay; goods the market values, and they come; the same goods with home short
##    of food, and the hands are kept at home; goods worth more than that, and they come all the same.
##  - a_lack_nobody_can_meet_keeps_nobody_home: short of fuel with none to be had in reach, a village
##    with goods still comes to market; one whose lack a neighbour can meet sees to that first.
##  - twenty_market_days: with goods to sell a village's two neighbours are there every time, one
##    carrier each; with their stores down to their own use, never.
##  - they_are_seen_at_the_players_stall: a neighbour with goods walks to the player's village on its
##    market day (from past the far radius too), stands by the stall, can be traded with, and goes home.
## tests/test_market132.py runs it.
##   godot-4.8 --headless --path game --script res://tools/check_market132.gd [-- <name> ...]

const Sim := preload("res://sim/sim.gd")

var packed := {}   # what each village's last round set out with

const GOODS := {"wool_cloak": 12}      # (more than one a head: what a village has none of is dear to it)
const MORE := {"handcart": 1, "wool_cloak": 14, "axe": 14, "knife": 14, "iron_spear": 14}


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["the_rolls_are_even_and_apart", "what_is_in_the_stores_decides", "a_lack_nobody_can_meet_keeps_nobody_home",
			"twenty_market_days", "they_are_seen_at_the_players_stall"]:
		if only.size() > 0 and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _process(_d: float) -> bool:
	return true


## The correlation of two equal lists.
func _r(x: Array, y: Array) -> float:
	var n := x.size()
	var mx: float = x.reduce(func(s, v): return s + v, 0.0) / n
	var my: float = y.reduce(func(s, v): return s + v, 0.0) / n
	var xy := 0.0
	var xx := 0.0
	var yy := 0.0
	for i in n:
		xy += (x[i] - mx) * (y[i] - my)
		xx += (x[i] - mx) * (x[i] - mx)
		yy += (y[i] - my) * (y[i] - my)
	return xy / sqrt(xx * yy)


func the_rolls_are_even_and_apart() -> String:
	var tenths := []
	tenths.resize(10)
	tenths.fill(0)
	var worst := 0.0
	var ids := ["homestead", "lirithen", "erivass", "nylvenn", "ashford", "oravenn"]
	for pid in ids:
		var one := []
		var next := []
		var two := []
		for d in 400:
			one.append(Rounds._roll(pid, d, 1))
			next.append(Rounds._roll(pid, d + 1, 1))
			two.append(Rounds._roll(pid, d, 2))
			tenths[int(one[-1] * 10.0)] += 1
		worst = maxf(worst, maxf(absf(_r(one, next)), absf(_r(one, two))))
	if worst > 0.2:
		return "a roll follows the day before's, or the other roll's (correlation %.2f)" % worst
	for n in tenths:
		if n < 180 or n > 300:   # (240 each of 2400)
			return "uneven: %s of 2400 by tenths" % [tenths]
	print("  2400 rolls by tenths %s; the strongest tie between days or purposes %.2f" % [tenths, worst])
	return ""


# --- the stores ---------------------------------------------------------------------------------

## `pid`'s stores down to `days` of food a head and nothing a caravan would take; `goods` then put in.
func _stores(w: World, pid: String, days: float, goods := {}) -> void:
	_strip(w, pid, func(item): return true)
	_food_days(w, pid, days)
	_put(w, pid, "firewood", 200)
	for item in goods:
		_put(w, pid, item, int(goods[item]))
	w.entities[int(w.place_ids[pid])].ai.erase("round_at")


## Every villager of the map free to carry: no round out, and nothing of one in their pack.
func _all_home(w: World) -> void:
	for e in w.living_people():
		if not e.ai.has("round"):
			continue
		var kit: Dictionary = e.ai.round.kit
		for sk in e.inventory.duplicate():
			var over: int = Inventory.count(e.inventory, String(sk.item)) - int(kit.get(String(sk.item), 0))
			if over > 0:
				w.ledger_change(String(sk.item), -int(Inventory.take(e.inventory, String(sk.item), over).qty))
		e.ai.erase("round")


## 07:00 on `pid`'s next market day (after today when `next`), late in winter (its target is nearly nothing).
func _market_morning(w: World, pid: String, next := false) -> void:
	if next:
		w.time += Clock.DAY
	_to_market(w, pid)
	w.time = Clock.day(w.time) * Clock.DAY + Rounds.SET_HOUR * Clock.HOUR


## Where each village sent someone in the day's rounds: {from: [to, why]}; more than one from a village is an error ("").
func _sent(w: World) -> Dictionary:
	var since := w.events.size()
	Rounds._day(w, defs, false)
	var out := {}
	for ev in _events(w, "round_set", since):
		packed[String(ev.data.from)] = ev.data["items"]
		out[String(ev.data.from)] = ["twice", ""] if out.has(String(ev.data.from)) else [String(ev.data.to), String(ev.data.why)]
	return out


func _weighed(w: World, from: String, to: String) -> Array:
	var ms: Array = Rounds.markets(w, defs)
	var m: Dictionary = ms.filter(func(x): return String(x.id) == from)[0]
	var o: Dictionary = ms.filter(func(x): return String(x.id) == to)[0]
	var who = Rounds.carrier(w, defs, from)
	var goods: Dictionary = Rounds.would_pack(w, defs, who, from)
	return [goods, Merc.market_worth(w, defs, m, who, goods, o), Merc.market_cost(w, defs, m, who, o)]


## Three villages on a summer's day, only b's a market, b with coin and food to spare.
func _three() -> World:
	var w := _world()
	if a == "":
		return null
	_at(w, "summer", 2, 7)
	_stall_in(w, b)
	return w


func what_is_in_the_stores_decides() -> String:
	var w := _three()
	if w == null:
		return "three villages"
	var said := []
	var got := []
	var cases := [["nothing beyond its own use", 12.0, {}], ["goods", 12.0, GOODS],
			["the same goods, home with half its food in", -0.5, GOODS],
			["more goods, home as short", -0.5, MORE]]
	for k in cases:
		_all_home(w)
		_market_morning(w, b, true)
		_stores(w, b, 7.0, {"coin": 60})   # (none to spare: a's food is its own affair)
		_stores(w, c, 12.0)
		var days: float = float(k[1]) if float(k[1]) > 0.0 else maxf(Rounds.SHORT_DAYS, Rounds.food_target(w, defs, a)) * -float(k[1])
		_stores(w, a, days, k[2])
		var x := _weighed(w, a, b)
		var sent := _sent(w)
		var went: bool = sent.has(a) and String(sent[a][0]) == b
		got.append(went)
		said.append("  %s: would take %s, worth %.0f there, the walk costs %.0f: %s" % [k[0], x[0], x[1], x[2], "came" if went else "stayed"])
		if went and packed[a] != x[0]:
			return "%s: reckoned %s, packed %s" % [k[0], x[0], packed[a]]
		if went != (float(x[1]) > float(x[2])) and String(sent.get(a, ["", ""])[1]) != "buy":
			return "%s: %s, but %s" % [k[0], said[-1], sent]
	print("\n".join(said))
	if got != [false, true, false, true]:
		return "came %s, not [false, true, false, true]" % [got]
	return ""


func a_lack_nobody_can_meet_keeps_nobody_home() -> String:
	var w := _three()
	if w == null:
		return "three villages"
	_at(w, "winter", 9, 7)
	_market_morning(w, b)
	var is_fuel := func(item): return float(defs.get_def("items", item).get("properties", {}).get("fuel", 0.0)) > 0.0
	for m in Rounds.markets(w, defs):
		_strip(w, String(m.id), is_fuel)
	_stores(w, b, 25.0, {"coin": 60})
	_stores(w, a, 14.0, GOODS)
	_strip(w, a, is_fuel)
	_strip(w, b, is_fuel)
	var m: Dictionary = Rounds.markets(w, defs).filter(func(x): return String(x.id) == a)[0]
	var why: String = Rounds._why(w, defs, m)
	if why != "fuel":
		return "meant to be short of fuel, not '%s'" % why
	var sent := _sent(w)
	if not sent.has(a) or String(sent[a][0]) != b or String(sent[a][1]) == "fuel":
		return "short of fuel nobody has, it sent %s" % [sent.get(a, "nobody")]
	# the market itself has fuel to spare: that is what they come for
	_all_home(w)
	_market_morning(w, b, true)
	_stores(w, a, 14.0, GOODS)
	_strip(w, a, is_fuel)
	_put(w, b, "firewood", 800)
	sent = _sent(w)
	if not sent.has(a) or sent[a] != [b, "fuel"]:
		return "short of fuel the market has, it sent %s" % [sent.get(a, "nobody")]
	print("  short of fuel nobody has: to market to trade; the market has fuel: to market for it")
	return ""


func twenty_market_days() -> String:
	var w := _three()
	if w == null:
		return "three villages"
	var came := {"goods": 0, "none": 0}
	var days := {"goods": 0, "none": 0}
	for k in ["goods", "none"]:
		for i in 20:
			_all_home(w)
			_market_morning(w, b, true)
			_stores(w, b, 25.0, {"coin": 60})
			for pid in [a, c]:
				_stores(w, pid, 14.0, GOODS if k == "goods" else {})
				if Clock.season(w.time, defs.config.calendar) == "autumn" or Clock.season(w.time, defs.config.calendar) == "summer":
					_food_days(w, pid, 19.0)
			var sent := _sent(w)
			var n := 0
			for pid in [a, c]:
				if sent.has(pid) and String(sent[pid][0]) == "twice":
					return "%s sent two at once" % pid
				if sent.has(pid) and String(sent[pid][0]) == b and not String(sent[pid][1]) in Rounds.WANTS:
					n += 1
			came[k] += n
			days[k] += 1 if n > 0 else 0
	print("  over 20 market days: with goods, visited on %d (%d visits of 40); with none, on %d (%d)" % [days.goods, came.goods, days.none, came.none])
	if days.goods < 16:
		return "with goods the market was visited on only %d of 20 days" % days.goods
	if came.none > 0:
		return "with nothing to take they came %d times" % came.none
	return ""


# --- the player's market --------------------------------------------------------------------------

func they_are_seen_at_the_players_stall() -> String:
	for far in [false, true]:
		var msg := _seen(far)
		if msg != "":
			return ("from past the far radius: " if far else "from near: ") + msg
	return ""


func _seen(far: bool) -> String:
	var w: World = null
	var from := ""
	var home := ""
	var hm := {}
	for sd in [5, 7, 11, 13, 17, 19, 23]:
		w = World.new()
		w.found(defs, sd, "2026-01-01T00:00:00Z", true, {"map": "made"})
		w._defs = defs
		w.checks = true
		hm = Rounds.home_market(w, defs)
		if hm.is_empty():
			continue
		home = String(hm.id)
		for m in Rounds.markets(w, defs):
			var d: float = (m.mid as Vector2).distance_to(hm.mid)
			if d < Rounds.REACH - 6.0 and (d > 145.0 if far else d < 130.0) and not m.get("lone", false):
				from = String(m.id)
				break
		if from != "" and not _stall_in(w, home).is_empty():
			break
		from = ""
	if from == "":
		return "no made map has such a village"
	_to_market(w, home)
	w.time = Clock.day(w.time) * Clock.DAY + (Rounds.SET_HOUR - 1) * Clock.HOUR + 30 * 60
	Sim.run(w, defs, 10 * 60)   # (the tiers settle)
	_stores(w, from, 19.0, GOODS)
	_put(w, home, "coin", 60)
	var since := w.events.size()
	var who = null
	var stood := 0
	var trades := 0
	var arrived := -1
	var left := -1
	for i in 60:
		for n in w.pc_entity().needs:
			w.pc_entity().needs[n] = 100.0
		w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}   # (no storm to sit out: they would stay on, and rightly)
		Sim.run(w, defs, Clock.HOUR / 2)
		if who == null:
			for ev in _events(w, "round_set", since):
				if String(ev.data.from) == from:
					if String(ev.data.to) != home:
						return "went to %s" % ev.data.to
					who = w.entities[int(ev.who[0])]
			if who == null and Clock.hour(w.time) >= Rounds.SET_HOUR + 1:
				return "nobody set out from %s" % from
		if who == null:
			continue
		if not who.ai.has("round"):
			break
		if String(who.ai.round.stage) == "staying":
			if arrived < 0:
				arrived = w.time
			var stall = Buildings.market(w, defs, home)
			if who.tier <= 2 and Vector2(who.pos).distance_to(Vector2(int(stall.pos[0]), int(stall.pos[1]))) <= 8.0:
				stood += 1
			if not Trade.on_offer(w, defs, who).is_empty():
				trades += 1
		elif arrived >= 0 and left < 0:
			left = w.time
	if arrived < 0:
		return "never arrived"
	if left < 0:
		return "never left"
	var hours: float = (left - arrived) / float(Clock.HOUR)
	print("  %s of %s (%.0f tiles): there at %02d:%02d, by the stall %.1f h of %.1f, goods to trade for %.1f h" % [who.name, from,
			(hm.mid as Vector2).distance_to(Vector2(Places.area(w, from).get_center())), Clock.hour(arrived), (arrived % Clock.HOUR) / 60, stood / 2.0, hours, trades / 2.0])
	if Clock.hour(arrived) > 14 or stood / 2.0 < Merc.MARKET_STAY_HOURS or trades / 2.0 < Merc.MARKET_STAY_HOURS:
		return "not there long enough to be met"
	return _invariants(w)
