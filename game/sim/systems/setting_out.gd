extends RefCounted
## 1.6 (ordinary_day_trade; the designer, 2026-12-28, of ordinary days: "yep, log the real decision for 1.6"): a village
## sends somebody to trade when the trip is worth it, and only then. It was a roll each day; market days have weighed
## it since 1.3.2 (Rounds._to_market), and every other day now does too.
##
## **A look** (`look`). Every LOOK_DAYS, once its last round is REST_DAYS behind it, a village weighs what a trip would do for it:
##  - what it lacks (Rounds._why), at whoever in reach has most of that to spare. A lack met has a price (`_met`): all
##    that what they'd bring home is worth to them, short of it as they are, and not only the bargain on it, since the
##    fire, the field, or the bellies wait for it; no more than their goods and coin would pay for.
##  - what it has too much of (Rounds.glut, a full larder), at the likeliest buyer, by what the dealing would
##    gain (Mercantile.market_worth).
##  - something cheap at one village and dear at another (Mercantile.carry_plan), or a beast to spare (Droving.plan).
## Against each: the work lost at home while they walk (Mercantile.market_cost: next to nothing for a home with its
## food in, a great deal for a short one with a good patch to gather), and robbers heard of on the road. The best
## for the way there wins; with nothing worth the walk, everyone stays at home.
##
## **The desperate** (`pressed`: short of food, and no living to be had off the land) look every day, and nothing they
## have to do at home is worth more. Nobody asks whether a village is rich or poor: one with nothing to spare
## packs nothing, gains nothing, and stays.
##
## **When.** As played, each village has an hour of its own to weigh it in (`hour`), keeps the answer (`ai.trip`), and
## whoever goes sets out at Rounds.SET_HOUR. In skipped days the look is taken as the day's rounds are (Rounds._day).
## The player's village weighs its lacks the same way before one of its people asks for leave to go (Rounds.ask_home),
## and the player's village is weighed as a place to go like any other.
##
## Driven by: the want of goods, food first; and what a carrier's hands are worth at home.
## Over-optimised: food sold that home will want, and a road with loads on it every few days has robbers beside it.
## Ties and cost: Rounds, Mercantile, Droving, Pricing, Waylay. One market weighed a look, or three by the desperate, a look every few days
## a village; as played, one village an hour. State: the place's `ai.trip` {d: the day looked, to, why, net, road}, whole
## numbers and words. Nothing drawn.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const ROUNDS := "res://sim/systems/rounds.gd"
const MERC := "res://sim/systems/mercantile.gd"
const DROVE := "res://sim/systems/droving.gd"
const WAYLAY := "res://sim/systems/waylay.gd"

const KEY := "trip"
const BEAST := "beast"    # `why` for a trip made for an animal to sell
const FOODS := 6          # kinds of food looked at in the stores of whoever has some to spare
const LOOK_DAYS := 2      # days between one look and the next with nothing found worth it
const LATE := 3           # as played, villages short of food that may weigh it in the morning itself
const TRIED := 3          # villages the desperate weigh a look
const NONE := {}


## Short of the food its season asks for (as Rounds.reason has it: with SELL_DAYS in, it sells), and the land gives no living.
static func pressed(m: Dictionary) -> bool:
	var R = Lazy.l(ROUNDS)
	return float(m.days) < maxf(R.SHORT_DAYS, float(m.get("target", 0.0))) and float(m.days) <= R.SELL_DAYS and not R.foraging(m)


## Whether `m` takes a look today.
static func due(pe, m: Dictionary, today: int) -> bool:
	if pressed(m):
		return true
	var rest: int = Lazy.l(ROUNDS).REST_DAYS
	return today - int(pe.ai.get("round_at", -rest)) >= rest and today - int(pe.ai.get(KEY, NONE).get("d", -LOOK_DAYS)) >= LOOK_DAYS


## As played, once an hour: the village whose hour it is weighs the trip it would set out on next.
static func hour(world, defs) -> void:
	var R = Lazy.l(ROUNDS)
	var h := Clock.hour(world.time)
	var places: Array = world.map.places
	for i in places.size():
		var pid := String(places[i].id)
		if (R.SET_HOUR + 1 + i % 23) % 24 != h or not world.place_ids.has(pid):   # (never the hour they set out in)
			continue
		var pe = world.entities.get(int(world.place_ids[pid]))
		var hm: Dictionary = R.home_market(world, defs)
		var mine: bool = pid == String(hm.get("id", ""))
		var m: Dictionary = hm if mine else R._market(world, defs, pid, Lazy.l("res://sim/systems/raids.gd").per_day_food(defs))
		var day: int = Clock.day(world.time) + int(h > R.SET_HOUR)   # the morning they'd go
		if pe == null or m.is_empty() or (not mine and not due(pe, m, day)) or (mine and day - int(pe.ai.get("round_at", -R.REST_DAYS)) < R.REST_DAYS):   # (the player isn't asked every day, however hungry)
			continue
		keep(pe, look(world, defs, m, R.markets(world, defs), hm, day), day)


static func keep(pe, trip: Dictionary, day: int) -> void:
	pe.ai[KEY] = {"d": day, "to": String(trip.get("to", "")), "why": String(trip.get("why", "")), "net": roundi(float(trip.get("net", 0.0)))}
	if trip.has("road"):
		pe.ai[KEY]["road"] = 1


## What `m` goes for this morning, {} for nothing: what it weighed for today, or, when it hasn't (skipped days; or it ran short
## since its hour, and must know at once), weighed now, by as many as `late` ([how many more may be]) allows.
static func this_morning(world, defs, pe, m: Dictionary, ms: Array, hm: Dictionary, today: int, late: Array) -> Dictionary:
	if int(pe.ai.get(KEY, NONE).get("d", -1)) != today:
		if int(late[0]) <= 0 or not due(pe, m, today) or (int(late[0]) <= LATE and not pressed(m) and not m.get("pc", false)):
			return NONE   # (as played, the rest wait for their hour)
		late[0] = int(late[0]) - 1
		keep(pe, look(world, defs, m, ms, hm, today), today)
	var t: Dictionary = pe.ai[KEY]
	return t if String(t.to) != "" else NONE


## The trip most worth making from `m` on `day`: {to, why, net, score}, or {}. `ms`: the markets (Rounds.markets);
## `hm`: the player's village, {} in skipped days.
static func look(world, defs, m: Dictionary, ms: Array, hm: Dictionary, day: int) -> Dictionary:
	var R = Lazy.l(ROUNDS)
	var pid := String(m.id)
	var c = R.carrier(world, defs, pid)
	if c == null:
		return NONE
	var goods: Dictionary = R.would_pack(world, defs, c, pid)
	var cands: Array = ms if hm.is_empty() or m.get("pc", false) or not R._calls_home(world, m) else ms + [hm]
	R._pulls(world, defs, m, cands)
	var found := []
	var why: String = R._why(world, defs, m)
	if why in R.WANTS and not goods.is_empty():
		var left := cands
		for i in (TRIED if pressed(m) else 1):   # (the desperate ask further: the likeliest may want nothing they have)
			var to: String = R._to_meet(world, defs, m, why, left)
			if to == "":
				break
			_weigh(world, defs, m, c, _by_id(cands, to), why, _met(world, defs, m, c, goods, _by_id(cands, to), why), found)
			left = left.filter(func(o): return String(o.id) != to)
		R._pulls(world, defs, m, cands)   # (the ways to all of them again: asking the fewer left only theirs)
	if not m.get("pc", false):   # (the player's village trades for its own profit when the player says so)
		var near := _market_on(world, defs, m, cands, day)
		if not near.soon and not near.today:   # (a market in a day or two is worth waiting for, and one today is weighed as it opens: Rounds._to_market)
			_for_gain(world, defs, m, c, goods, cands, ms, found)
	var best := NONE
	for f in found:
		if float(f.net) > 0.0 and (best.is_empty() or float(f.score) > float(best.score)):
			best = f
	if not best.is_empty() and String(best.to) == String(hm.get("id", "")) and found.any(func(f): return float(f.net) > float(best.net)):
		best["road"] = 1   # (it is the good road that brings them to the player, not the better bargain: 1.5, travel_time_trade)
	return best


static func _by_id(ms: Array, pid: String) -> Dictionary:
	for o in ms:
		if String(o.id) == pid:
			return o
	return NONE


## A trip to `o` that would do `worth`: what is left of it once its cost is paid, and `score`, that by the length of the way. A road
## people are robbed on makes a trip worth less; but never one for food, where it only says which seller to go to first.
static func _weigh(world, defs, m: Dictionary, c, o: Dictionary, why: String, worth: float, found: Array) -> void:
	if worth <= 0.0:
		return
	var Merc = Lazy.l(MERC)
	var W = Lazy.l(WAYLAY)
	var shy: float = 1.0 - W.SHY * W.danger(world, String(m.id), String(o.id))
	var food: bool = why == "buy"
	if not food:
		worth *= shy
	var village_least: float = Merc.carry_least(world, defs, String(m.id))
	var least: float = Lazy.l("res://sim/systems/riches.gd").least(defs, c, village_least)
	var lack: bool = why in Lazy.l(ROUNDS).WANTS
	if not lack and worth <= least:
		return   # (what the walk costs at home is the dear part to know, and this isn't worth it whatever that is)
	var net: float = worth - float(Merc.market_cost(world, defs, m, c, o)) + village_least - (0.0 if lack else least)   # (the least a bargain must make to be worth anybody's while: nobody asks it of a lack)
	found.append({"to": String(o.id), "why": why, "net": net, "score": net * (shy if food else 1.0) / (1.0 + float(m.away.get(String(o.id), 0.0)) / Lazy.l(ROUNDS).REACH)})


## The trips for gain: a buyer for its food or its goods, a carry, and a beast to sell.
static func _for_gain(world, defs, m: Dictionary, c, goods: Dictionary, cands: Array, ms: Array, found: Array) -> void:
	var R = Lazy.l(ROUNDS)
	var sells: bool = R.trade_reason(m) == "sell"
	if not goods.is_empty():
		if not sells:
			R.glut(world, defs, m, cands)
		var to: String = R.target(m, "sell" if sells else "goods", cands)
		m.erase("glut")
		if to != "":
			_weigh(world, defs, m, c, _by_id(cands, to), "sell" if sells else "goods", float(Lazy.l(MERC).market_worth(world, defs, m, c, goods, _by_id(cands, to))), found)
	var carry: Dictionary = R._carry(world, defs, m, ms, 1.0)
	if not carry.is_empty():
		_weigh(world, defs, m, c, _by_id(ms, String(carry.from)), Lazy.l(MERC).CARRY, float(carry.gain), found)
	var drive: Dictionary = Lazy.l(DROVE).plan(world, defs, m, cands)
	if not drive.is_empty():
		_weigh(world, defs, m, c, _by_id(cands, String(drive.to)), BEAST, float(drive.gain), found)


## Whether a market in reach of `m` falls on `day`, or within the days worth waiting for one after it.
static func _market_on(world, defs, m: Dictionary, cands: Array, day: int) -> Dictionary:
	var Merc = Lazy.l(MERC)
	var out := {"today": false, "soon": false}
	var on: int = day - Clock.day(world.time)
	for o in cands:
		if String(o.id) == String(m.id) or float(m.away.get(String(o.id), INF)) > Lazy.l(ROUNDS).REACH:
			continue
		var dd: int = Merc.days_to_market(world, defs, String(o.id))
		if dd < 0:
			continue
		dd = posmod(dd - on, Merc.MARKET_EVERY)
		out.today = out.today or dd == 0
		out.soon = out.soon or (dd > 0 and dd <= Merc.MARKET_WAIT)
	return out


## A lack's price: what the carrier would bring home from `o` of what `m` lacks (`why`), at all it is worth to them.
static func _met(world, defs, m: Dictionary, c, goods: Dictionary, o: Dictionary, why: String) -> float:
	var R = Lazy.l(ROUNDS)
	var there: Rect2i = Places.area(world, String(o.id))
	var only := {}   # item -> the most of it to be had
	if why == "buy":
		var per: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
		var left: float = maxf(0.0, float(o.days) - float(o.get("keep", 0.0))) * float(o.n) * per
		left = minf(left, maxf(1.0, maxf(R.SHORT_DAYS, float(m.get("target", 0.0))) - float(m.days)) * float(m.n) * per)
		var foods := []
		for st in Places.stock(world, defs, there):
			var nut := float(defs.get_def("items", String(st.item)).get("properties", NONE).get("nutrition", 0.0))
			if nut > 0.0:
				foods.append([nut * int(st.qty), String(st.item), nut, int(st.qty)])
		foods.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
		for f in foods.slice(0, FOODS):
			var n := mini(int(f[3]), int(left / float(f[2])))
			if n > 0 and not only.has(f[1]):
				only[f[1]] = n
				left -= n * float(f[2])
		return float(Lazy.l(MERC).market_worth(world, defs, m, c, goods, o, only))
	var want: Dictionary = m.get("want", NONE)
	var most: int = mini(maxi(1, int(want.get("n", 1))), int(R.spare_of(world, defs, String(o.id), want)))
	for st in Places.stock(world, defs, there):
		if most > 0 and not only.has(String(st.item)) and R.wants_item(defs, want, String(st.item)):
			only[String(st.item)] = mini(most, int(st.qty))
			most -= int(only[String(st.item)])
	if only.is_empty():
		return 0.0
	var had: Variant = c.ai.get("round")
	c.ai["round"] = {"want": want, "stage": "out"}   # (valued as they will value it when they are sent for it: Pricing's "round")
	var w: float = Lazy.l(MERC).market_worth(world, defs, m, c, goods, o, only)
	if had == null:
		c.ai.erase("round")
	else:
		c.ai["round"] = had
	return w
