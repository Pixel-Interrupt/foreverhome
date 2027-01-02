extends RefCounted
## 1.5 (drive_to_market, cart_cows; the designer: "Driving animals to market - I like that one", and "other
## villages will want cows just to pull carts, so they will have more value than just milk and meat").
##
## A village with more grown animals of a kind than the pair it breeds from sends its trader out with one
## on a rope, to the village in reach that would give the most for it, after the walk. Nothing says who
## buys: a village `wants` a kind when it has a pen with room for it and fewer than two of them (it can
## milk or shear one, and breed a pair), or, a cow, when it has more to haul than a handcart holds, a way
## a cart can go, and nothing to pull it (`Haulage.wants_cow`). What it gives is the middle of what the
## animal is worth to each (Trade.animal_worth: its milk or wool, its meat, its keep, a cow's pulling),
## in coin first and then in goods the herder can use. It has to be able to pay, or the animal goes home.
##
## It is an ordinary round (systems/rounds.gd) with `drove` on it, the animal's id. The animal carries
## `ai.driven`, the drover's id, from when they have it on the rope until it is sold or home: it walks
## behind them near the player, goes where they go away from them, and eats what grass there is on the way,
## so nobody drives in winter. A drover brings no oxcart. One whose drover dies stands where it was left,
## and may stray, as any animal away from its home does.
##
## Driven by hunger (food and coin for a herd grown past its use) and by whoever lacks milk, wool, or a cow
## for the cart. Over-optimised: a kind sold on to every village is worth less at each (Trade.held_mult),
## and a herd bred to sell eats its own pasture down (systems/pens.gd).

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Haul := preload("res://sim/systems/haulage.gd")
const LIVESTOCK := "res://sim/systems/livestock.gd"
const ROUNDS := "res://sim/systems/rounds.gd"
const TRADE := "res://sim/systems/trade.gd"
const PENS := "res://sim/systems/pens.gd"
const RAIDS := "res://sim/systems/raids.gd"
const AI := "res://sim/systems/ai.gd"

const PAIR := 2                 # a village keeps this many grown of a kind to breed from, and wants as many
const GAIN_LEAST := 1.15        # driven only where it is worth this much more than at home
const PAYS_LEAST := 0.85        # a sale stands when what they can give comes to this share of the price
const ROPE_BY := 4 * Clock.HOUR # the animal on its rope by then, or the round goes without it
const TROT := 10                # tiles a minute it keeps up at, on the rope
const WAIT_AT := 5              # tiles behind at which the drover waits for it
const PULLS := 80.0             # what a cow is worth to a village with a cart's load and nothing to pull it


# --- who wants one ---------------------------------------------------------------------------------

## The kinds `pid` would buy one of, sorted.
static func wants(world, defs, pid: String) -> Array:
	var out := []
	if Places.members(world, pid).is_empty():
		return out
	var L = Lazy.l(LIVESTOCK)
	var Pens = Lazy.l(PENS)
	var held := {}
	for a in L.owned(world, pid):
		held[String(a.animal)] = int(held.get(String(a.animal), 0)) + 1
	var pens: bool = L.nearest_pen(world, defs, Places.area(world, pid), Places.area(world, pid).get_center()) != null
	for kind in defs.ids("animals"):
		var b: Dictionary = defs.get_def("animals", kind).get("livestock", {})
		if b.is_empty() or bool(b.get("unpenned", false)):
			continue
		if pens and b.has("product") and int(held.get(kind, 0)) < PAIR and float(Pens.room_left(world, defs, pid, kind)) >= float(Pens.room_of(defs, kind)):
			out.append(kind)
		elif kind == Haul.draws(defs) and Haul.wants_cow(world, defs, pid):
			out.append(kind)
	return out


## The one of `pid`'s it would part with of each kind {kind: animal}: grown, well, beyond the pair.
static func spare(world, defs, pid: String) -> Dictionary:
	var L = Lazy.l(LIVESTOCK)
	var n := {}
	var out := {}
	for a in L.owned(world, pid):
		var kind := String(a.animal)
		if a.pos == null or not L._sellable(world, a) or a.ai.has("driven") or a.ai.has("led_by") or not a.combat.is_empty() \
				or not L.grazing(world, defs, L.block(defs, a)) or bool(L.block(defs, a).get("unpenned", false)):
			continue
		n[kind] = int(n.get(kind, 0)) + 1
		out[kind] = a   # (the last: the youngest grown one, as ids run)
	for kind in n:
		if int(n[kind]) <= PAIR:
			out.erase(kind)
	return out


## The best drive for `m` among the markets `ms`: {to, kind, animal, gain}, or {}. `gain` is the worth it
## makes over the walk.
static func plan(world, defs, m: Dictionary, ms: Array) -> Dictionary:
	var pid := String(m.id)
	var have := spare(world, defs, pid)
	if have.is_empty():
		return {}
	var R = Lazy.l(ROUNDS)
	var us = Places.members(world, pid)[0]
	var kinds := have.keys()
	kinds.sort()
	var best := {}
	for o in ms:
		var to := String(o.id)
		if to == pid or not world.place_ids.has(to):
			continue
		var d: float = m.away[to] if m.get("away", {}).has(to) else (o.mid as Vector2).distance_to(m.mid)
		if d > R.REACH:
			continue
		var they = Places.members(world, to)
		if they.is_empty():
			continue
		var wanted: Array = wants(world, defs, to)
		for kind in kinds:
			if not kind in wanted:
				continue
			var ours: float = worth(world, defs, us, kind)
			var theirs: float = worth(world, defs, they[0], kind)
			if theirs < ours * GAIN_LEAST:
				continue
			var gain: float = (theirs - ours) / (1.0 + d / R.REACH) * minf(1.0, means(world, defs, to) / maxf(1.0, (ours + theirs) / 2.0))
			if gain > float(best.get("gain", 0.0)) + 1e-9:
				best = {"to": to, "kind": kind, "animal": have[kind], "gain": gain}
	return best


static func worth(world, defs, e, kind: String) -> float:
	return Lazy.l(TRADE).animal_worth(world, defs, e, kind)


## About what `pid` could give for something: its coin, and half its goods that aren't food, fuel, or seed.
static func means(world, defs, pid: String) -> float:
	var Trade = Lazy.l(TRADE)
	var sum := 0.0
	for st in Places.stock(world, defs, Places.area(world, pid)):
		var item := String(st.item)
		if item == String(Lazy.l(ROUNDS)._coin(defs)):
			sum += int(st.qty) * float(Trade.coin_worth(world, defs))
		elif _payable(defs, item):
			sum += int(st.qty) / 2 * float(Trade.base_worth(defs, item))
	return sum


static func _payable(defs, item: String) -> bool:
	var d: Dictionary = defs.get_def("items", item)
	var props: Dictionary = d.get("properties", {})
	return float(props.get("nutrition", 0.0)) <= 0.0 and float(props.get("fuel", 0.0)) <= 0.0 and not "seed" in d.get("tags", []) \
			and not item.ends_with("_seed") and float(d.get("carry_mult", 1.0)) <= 1.0


# --- the drive -------------------------------------------------------------------------------------

## The animal `e` is out with, or null.
static func animal_of(world, e):
	if e == null or not e.ai.has("round") or not e.ai.round.has("drove"):
		return null
	var a = world.entities.get(int(e.ai.round.drove))
	return a if a != null and a.alive and a.pos != null and int(a.owner) == int(world.place_ids.get(String(e.ai.round.from), -2)) else null


## Who has `a` on a drive, or null (and the mark is taken off it).
static func drover(world, a):
	if not a.ai.has("driven"):
		return null
	var e = world.entities.get(int(a.ai.driven))
	if e == null or not e.alive or e.pos == null or animal_of(world, e) != a:
		a.ai.erase("driven")
		return null
	return e


## Livestock's day and placement, for one on a drive: it is where its drover is. False: it isn't on one.
static func keep(world, a) -> bool:
	var e = drover(world, a)
	if e == null:
		return false
	if a.tier != 1 or e.tier != 1:
		a.pos = beside(world, e.pos)
	return true


static func beside(world, at: Vector2i) -> Vector2i:
	var p := Places.free_beside(world, Rect2i(at, Vector2i.ONE), at)
	return p if p.x >= 0 else at


## Livestock.ai_tick near the player: it walks behind them. False: it isn't on a drive.
static func tick(world, _defs, a) -> bool:
	var e = drover(world, a)
	if e == null:
		return false
	if e.tier == 1:
		Lazy.l(LIVESTOCK)._toward(world, a, e.pos, TROT, 1)
	return true


## Rounds.act: the drover fetches it first, and waits for it on the way. True when that took the turn.
static func foot(world, defs, e) -> bool:
	var a = animal_of(world, e)
	if a == null:
		return false
	var far: int = maxi(absi(a.pos.x - e.pos.x), absi(a.pos.y - e.pos.y))
	if a.ai.has("driven"):
		if a.tier == 1 and far > WAIT_AT:
			e.ai["next_think"] = world.time + 60
			return true
		return false
	if String(e.ai.round.stage) != "out" or world.time - int(e.ai.round.get("set", 0)) > ROPE_BY:
		e.ai.round.erase("drove")
		return false
	if Lazy.l(LIVESTOCK)._within_reach(world, defs, e, a) or a.tier != 1:
		rope(world, e, a)
		return true
	e.ai["next_think"] = world.time + 60
	var by: Vector2i = Lazy.l(LIVESTOCK).beside_animal(world, defs, a, e.pos)
	var kept: bool = by.x >= 0 and Lazy.l(AI).kept_from(world, defs, by)   # (asked first: the walk refused forgets it)
	if by.x < 0 or (by != e.pos and not Lazy.l(AI)._walk(world, defs, e, by) and not kept):
		e.ai.round.erase("drove")
		return false
	return true


static func rope(world, e, a) -> void:
	for k in ["led_by", "led_from", "led", "crowd"]:
		a.ai.erase(k)
	a.ai["driven"] = int(e.id)
	Lazy.l(PENS).forget(world, String(e.ai.round.from))
	world.record("led_animal", [e.id, a.id], {"animal": String(a.animal), "n": 1})


## Rounds.hour_away, before the hour's walk (`after` false) and after it: on the rope, and along with them.
static func hour(world, e) -> void:
	var a = animal_of(world, e)
	if a == null:
		return
	if not a.ai.has("driven") and String(e.ai.round.stage) == "out":
		rope(world, e, a)
	if a.ai.has("driven"):
		a.pos = beside(world, e.pos)


# --- sold ------------------------------------------------------------------------------------------

## Rounds, dealing at `to`: sold to the household there, if they still want it and can pay.
static func sell(world, defs, e, to: String) -> void:
	var a = animal_of(world, e)
	if a == null:
		return
	var kind := String(a.animal)
	var folk: Array = Lazy.l(RAIDS).members(world, to)
	if folk.is_empty() or not kind in wants(world, defs, to):
		return
	var rep = folk[0]
	var ours: float = worth(world, defs, e, kind)
	var price: float = (ours + worth(world, defs, rep, kind)) / 2.0
	if price < ours:
		return
	var pay := _pay(world, defs, e, rep, to, price)
	if pay.is_empty():
		return
	e.ai.round.erase("drove")
	a.ai.erase("driven")
	var seen: bool = a.tier == 1 and rep.tier == 1 and rep.pos != null and maxi(absi(a.pos.x - rep.pos.x), absi(a.pos.y - rep.pos.y)) <= Lazy.l(LIVESTOCK).LEAD_MOST
	Lazy.l(LIVESTOCK).hand_over(world, defs, e, rep, kind, pay, a)
	if not seen:   # (away from the eyes: into its new pen; near them its new keeper leads it in)
		_pen(world, defs, a, to)
	Lazy.l(PENS).forget(world, to)


static func _pen(world, defs, a, pid: String) -> void:
	a.ai.erase("led_by")
	a.ai.erase("led_from")
	var mid: Vector2i = Places.area(world, pid).get_center()
	var pen = Lazy.l(PENS).pen_for(world, defs, pid, String(a.animal), mid)
	a.pos = Lazy.l(LIVESTOCK).pen_tile(world, defs, pen, mid) if pen != null else beside(world, mid)


## The price from `to`'s stores into the drover's pack: coin, then goods they can use (worth as much to
## them as to the village, or near it). {item: n}, or {} with nothing moved when it won't stretch.
static func _pay(world, defs, e, rep, to: String, price: float) -> Dictionary:
	var R = Lazy.l(ROUNDS)
	var Trade = Lazy.l(TRADE)
	var area := Places.area(world, to)
	var coin := String(R._coin(defs))
	var room: float = Inventory.carry_limit(defs, e) - Inventory.weight(defs, e.inventory)
	var left := price
	var out := {}
	var cw := float(Trade.coin_worth(world, defs))
	if coin != "" and cw > 0.0:
		var n: int = mini(Places.count_at(world, defs, area, coin), roundi(left / cw))
		if n > 0:
			out[coin] = n
			left -= n * cw
	var lots := []
	var seen := {}
	for st in Places.stock(world, defs, area):
		var item := String(st.item)
		if seen.has(item) or item == coin or not _payable(defs, item):
			continue
		seen[item] = true
		var mine: float = Trade.value(world, defs, e, item)
		var theirs: float = Trade.value(world, defs, rep, item)
		if mine > 0.0 and mine >= theirs * float(R.TAKE_FLOOR):
			lots.append([mine / maxf(0.01, theirs), item, (mine + theirs) / 2.0])
	lots.sort_custom(func(x, y): return x[0] > y[0] if x[0] != y[0] else x[1] < y[1])
	for l in lots:
		var wt := float(defs.get_def("items", l[1]).get("weight", 0.0))
		var n: int = mini(Places.count_at(world, defs, area, l[1]) / 2, int(left / l[2]))
		if wt > 0.0:
			n = mini(n, int(room / wt))
		if n > 0:
			out[l[1]] = n
			left -= n * float(l[2])
			room -= n * wt
	if left > price * (1.0 - PAYS_LEAST):
		return {}
	for item in out.keys():
		out[item] = Places.fetch_at(world, defs, area, String(item), int(out[item]), e.inventory)
	return out


## Home again with it unsold: off the rope, into its pen.
static func home(world, defs, e, r: Dictionary) -> void:
	if not r.has("drove"):
		return
	var a = world.entities.get(int(r.drove))
	if a == null or not a.alive or int(a.ai.get("driven", -1)) != int(e.id):
		return
	a.ai.erase("driven")
	if a.tier == 1 and e.tier == 1 and e.alive:
		a.ai["led_by"] = int(e.id)   # (Livestock's own job sees it in)
		a.ai["led_from"] = -1
		return
	_pen(world, defs, a, String(r.from))
	Lazy.l(PENS).forget(world, String(r.from))
