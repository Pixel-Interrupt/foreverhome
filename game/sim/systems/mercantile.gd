extends RefCounted
## 1.3 Mercantile, the traders' half (docs/MERCANTILE_130_PLAN.md pieces 1 to 4; the designer's answers
## of 2026-12-25: market day every fifth day at any village with a market stall, the player's
## included; the warehouse in). The traders' edge: they live off the difference. Built on the rounds
## (systems/rounds.gd), the far traders (systems/far.gd), pricing (Trade, Pricing), and news.
##
##  - Market day (`market_day`): a village with a market stall (`Buildings.market`) holds a market on
##    every fifth day (`MARKET_EVERY`, its own day of the five by a hash of its id: three a season).
##    Rounds aim for it (Rounds: a non-urgent round waits up to `MARKET_WAIT` days for a market in
##    reach; on the day (1.3.2, market_day_draws) every village in reach weighs it, with no roll:
##    what its carrier would pack and bring home, by the two villages' own worths (`market_worth`),
##    against the day's work the walk takes from home (`market_cost`)), and so do far traders (Far: a
##    trader due waits for a market among the villages by its gate, and calls there first). On the day the dealer's margin there narrows
##    (`margin`: x`MARKET_GAP` of what is beyond even), the player's trade asks `MARKET_FAIR` less
##    (`ask_mult`), anyone of the village trades with anyone (`open_to_all`), and a round's carrier
##    stays by the stall a while for whoever comes (Rounds). News: a standing piece "market" per
##    village with its next day (News.day), so "Market day at Sedgeham, in two days".
##  - The carrying trade (`carrying_trade`): a third kind of round, "carry" (`carry_plan`): from
##    what its people know of prices (the `prices` news pieces they carry, `known_prices`), a
##    village finds a thing cheap at one village and dear at another, both in reach, and sends its
##    carrier to buy it at the one and sell it at the other (two legs: Rounds), keeping the
##    difference; at the second a carrier buys food for home with it. Weighed against "sell" and
##    "goods" (never a lack: needs first) by the gain it promises, the threshold lower with a
##    stronger trade bent (`CARRY_LEAST` / (1 + `CARRY_BENT` x bent)).
##  - Trading partners (`trading_partners`): every deal between two places (a round, a caravan, a
##    far trader's call) adds `TIE_DEAL` to a counter kept on both places' entities (`ai.ties`
##    {other: [points, day]}, whole numbers; a far place's on the map side only, "far:<id>"), fading
##    `TIE_FADE` every `TIE_FADE_DAYS` days (worked out when read: no daily pass). At `PARTNER_AT` they are partners: the
##    margin narrows (x`PARTNER_GAP`), the player's trade asks `PARTNER_OFF` less, their carriers go
##    to each other first (`PARTNER_PULL`), and their people tell each other everything when they
##    meet (News). A raid or a theft between them ends it (`saw`, from World.record).
##  - The warehouse (`warehouse`, `warehouse_upgrade`): a building of its own, the stone storehouse
##    built up (data/structures/buildings.json: storehouse -> stone storehouse -> warehouse, by
##    Upgrades; 90 kinds of thing, food keeping longest). Its plan is the traders' own: once a world
##    (`populate`) a traders' village's best builder learns it, and villagers raise one as they raise
##    any store (Upgrades.want: nearly full, or doing well). A traders' village with one
##    (`hoard_mult`) puts by more at harvest (its food target x up to 1 + `HOARD`), buying cheap, and
##    sells late in winter what is beyond its keep (Rounds.reason). A storehouse alone does not.
##
## Ties and cost: needs and intents (rounds go where food is short and come back with food; a lack
## always comes before a carry), bonds (partners: the village-to-village tie; the keeper's regard in
## consign.gd), Pricing (the margin and the player's ask are terms in the existing rule, as regard and
## the trade bent are). Cost: market day is a hash and a stall look when a round or trader picks where
## to go; a carry is worked out only for a village that rolled a round today with no lack (its
## people's price pieces, a few places x six staples); a tie is one dictionary entry a pair, touched on
## a deal. Nothing a tick or a think. `off` switches every piece off (the census's before).

const WAYS := "res://sim/systems/ways.gd"   # 1.5: how long it is from village to village
const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const BUILDINGS := "res://sim/systems/buildings.gd"
const TRADE := "res://sim/systems/trade.gd"
const NEWS := "res://sim/systems/news.gd"
const BENT := "res://sim/systems/bent.gd"
const RAIDS := "res://sim/systems/raids.gd"

static var off := false   # the census's before: every 1.3 traders' piece switched off

# --- market day ---------------------------------------------------------------------------------
const MARKET_EVERY := 5       # days: a market every fifth day (three a season of fifteen)
const MARKET_WAIT := 2        # days a round or a far trader will wait for a market in reach
const MARKET_PULL := 1.5      # a market on its day draws rounds this much more
const MARKET_GAP := 0.5       # on market day what a dealer asks beyond even narrows to this share
const MARKET_FAIR := 0.05     # ...and someone of the village asks the player this share less
const MARKET_STAY_HOURS := 5  # a carrier at a market on its day stays by the stall this long

# --- the carrying trade -------------------------------------------------------------------------
const CARRY := "carry"
const CARRY_LEAST := 10.0     # worth: the gain a carry must promise to be worth the walk...
const CARRY_BENT := 1.5       # ...divided by 1 + this x the village's trade bent (0..2)
const CARRY_SHARE := 0.85     # the carrier counts on this share of the price heard (prices move)
const CARRY_LOT := 40         # at most this many of a thing carried
const CARRY_SELL_OVER := 2.0  # a carry wins over "sell" or "goods" at this x the least gain

# --- trading partners ---------------------------------------------------------------------------
const TIE_DEAL := 10          # a deal between two places adds this to their tie
const TIE_FADE := 1           # ...and it fades this much...
const TIE_FADE_DAYS := 3      # ...every this many days (a deal a month holds a tie where it is)
const TIE_MOST := 100
const PARTNER_AT := 30        # partners from here (three deals close together, or a deal a fortnight for a season)
const PARTNER_GAP := 0.5      # partners' dealers ask this share of what is beyond even
const PARTNER_OFF := 0.08     # ...and someone of a partner village asks the player this share less
const PARTNER_PULL := 0.6     # a round goes to a partner x(1 + this)

# --- the warehouse ------------------------------------------------------------------------------
const HOARD := 0.5            # a traders' village with a big store puts by up to this much more at harvest
const WAREHOUSE := "warehouse"   # the building (the stone storehouse's better kind)
const WAREHOUSE_STAMP := "warehouse130"   # the homestead entity's: the traders given the warehouse's plan, once a world

const NONE := {}


# --- market day ---------------------------------------------------------------------------------

## Which of the five days is `pid`'s market day (a hash of its id: neighbours' markets fall apart).
static func market_offset(pid: String) -> int:
	return absi(hash("market|" + pid)) % MARKET_EVERY


## Whether `pid` holds markets: a map village with a market stall and someone living there (the
## player's included).
static func holds_market(world, defs, pid: String) -> bool:
	if off or pid == "" or Places.is_group_home(pid) or not world.place_ids.has(pid):
		return false
	if Lazy.l(BUILDINGS).market(world, defs, pid) == null:
		return false
	return not Places.members(world, pid).is_empty()


## Whether day `day` (default today) is a market day at `pid`.
static func is_market_day(world, defs, pid: String, day := -1) -> bool:
	if day < 0:
		day = Clock.day(world.time)
	return day % MARKET_EVERY == market_offset(pid) and holds_market(world, defs, pid)


## Days from today to `pid`'s next market (0: today), or -1 where it holds none.
static func days_to_market(world, defs, pid: String) -> int:
	if not holds_market(world, defs, pid):
		return -1
	var today: int = Clock.day(world.time)
	return (market_offset(pid) - today % MARKET_EVERY + MARKET_EVERY) % MARKET_EVERY


## Whether a market falls today at a place among `ids` (Array of place ids).
static func market_today_among(world, defs, ids: Array) -> bool:
	for pid in ids:
		if is_market_day(world, defs, String(pid)):
			return true
	return false


## The place `e` stands in (else their home), for "is this deal at a market on its day".
static func _where(world, e) -> String:
	if e == null:
		return ""
	if e.pos != null:
		var at := String(world.map.place_at(e.pos).get("id", ""))
		if at != "":
			return at
	return Places.home_id(world, e)


## Market day at the place `e` stands in: anyone there trades with anyone (Trade.refusal's grudges
## put by for the day).
static func open_to_all(world, defs, e) -> bool:
	if off:
		return false
	var at := _where(world, e)
	return at != "" and is_market_day(world, defs, at)


## A dealer's margin (the trader's `margin`, 1.1: what they ask beyond even) at `place_id` for a
## visitor from `from` ("" unknown; "far:<id>" a far place): narrowed on market day and between
## partners.
static func margin(world, defs, place_id: String, base: float, from := "") -> float:
	if off or base <= 1.0:
		return base
	var gap := base - 1.0
	if is_market_day(world, defs, place_id):
		gap *= MARKET_GAP
	if from != "" and partners(world, place_id, from):
		gap *= PARTNER_GAP
	return 1.0 + gap


## The player's trade (Trade.appraise): what `target` would want in return, x this: a little less at
## a market on its day, and from someone of a partner of the asker's village.
static func ask_mult(world, defs, asker, target) -> float:
	if off or target == null or asker == null:
		return 1.0
	var m := 1.0
	if open_to_all(world, defs, target):
		m *= 1.0 - MARKET_FAIR
	var a := Places.home_id(world, asker)
	var b := Places.home_id(world, target)
	if a != "" and b != "" and a != b and partners(world, a, b):
		m *= 1.0 - PARTNER_OFF
	return m


## News (News.day): the standing piece for a village's next market ({} for none):
## {k: "market", p, d: the day it falls on, t}.
static func market_news(world, defs, pid: String) -> Dictionary:
	var dd := days_to_market(world, defs, pid)
	if dd < 0:
		return NONE
	return {"k": "market", "p": pid, "d": Clock.day(world.time) + dd, "t": world.time}


# --- worth the walk (1.3.2, market_day_draws) ----------------------------------------------------

## What `m`'s carrier `c` could gain at the market of `o`, in worth: `goods` ({item: n}, Rounds.would_pack)
## sold there, and what that village can spare brought home for them, each lot priced unit by unit as
## the dealing prices it (Pricing.lot for both sides, the day's margin, half-way prices: Rounds.barter).
## Each side buys no more than it can pay for: half its coin, and its goods (`paid`). (Of the worthiest
## things there, the GOODS_LOOKED they'd gain most by are priced; the rest is small change.)
## 1.6 (ordinary_day_trade): with `only` ({item: the most of it}), what of those they could pay for and bring home is
## worth to them, all of it (SettingOut._met).
static func market_worth(world, defs, m: Dictionary, c, goods: Dictionary, o: Dictionary, only := NONE) -> float:
	var folk: Array = Places.members(world, String(o.id))
	if folk.is_empty():
		return 0.0
	var Rounds = Lazy.l("res://sim/systems/rounds.gd")
	var Pricing = Lazy.l("res://sim/systems/pricing.gd")
	var Far = Lazy.l("res://sim/systems/far.gd")
	var Trade = Lazy.l(TRADE)
	var rep = folk[0]
	var least := margin(world, defs, String(o.id), float(defs.config.far.trader.margin), String(m.id))
	var coin: String = Far._coin(defs)
	var cw: float = Trade.coin_worth(world, defs)
	var mine: Array = Places.stock(world, defs, Places.area(world, String(m.id)))
	var there: Rect2i = Places.area(world, String(o.id))
	var theirs: Array = Places.stock(world, defs, there)
	Trade.memo = {}
	var sold := [0.0, 0.0]     # worth at the prices between, and what it gains the seller's home
	var bought := [0.0, 0.0]
	for item in goods:
		if item == coin or item == Far.PLAN or item == Far.SCROLL:
			continue
		_lot(Pricing, Far, Rounds, world, defs, rep, c, String(item), mini(int(goods[item]), Rounds.LOT_MOST), mine, least if only.is_empty() else float(Rounds.TAKE_FLOOR), sold)   # (out for a lack they part with a thing for near its worth: Rounds.barter)
	var pays: float = int(goods.get(coin, 0)) * cw + sold[0]
	if pays <= 0.0:   # (nothing they'd take, and no coin: nothing to buy with)
		Trade.memo = null
		return 0.0
	if not only.is_empty():
		for item in only:
			_lot(Pricing, Far, Rounds, world, defs, c, rep, String(item), mini(Rounds.LOT_MOST, int(only[item])), theirs, least, bought)
		Trade.memo = null
		return (bought[0] + bought[1]) * minf(1.0, pays / bought[0]) if bought[0] > 0.0 else 0.0
	var spare: float = Places.food_at(world, defs, there) - folk.size() * float(Lazy.l(RAIDS).per_day_food(defs)) * float(o.get("keep", 0.0))
	var counts := {}
	for st in theirs:
		counts[String(st.item)] = int(counts.get(String(st.item), 0)) + int(st.qty)
	var looked := []   # [plain worth x n, item, n]
	for item in counts:
		if item == coin or not carriable(defs, item) or item == Far.PLAN or item == Far.SCROLL \
				or float(defs.get_def("items", item).get("carry_mult", 1.0)) > 1.0:   # (a cart's worth asks after all the hauling at home: seconds, the first time)
			continue
		var nut := float(defs.get_def("items", item).get("properties", NONE).get("nutrition", 0.0))
		var n: int = mini(Rounds.LOT_MOST, mini(int(counts[item]), int(maxf(0.0, spare) / nut)) if nut > 0.0 else int(counts[item]) / 2)
		if n > 0:
			looked.append([Trade.base_worth(defs, item) * n, item, n])
	var most := func(x, y): return x[0] > y[0] or (x[0] == y[0] and String(x[1]) < String(y[1]))
	looked.sort_custom(most)   # (valued for both sides only among the worthiest: valuing is the cost)
	looked = looked.slice(0, 2 * Rounds.GOODS_LOOKED)
	for l in looked:   # what the first of each is worth more to them than there, x n
		l[0] = (float(Trade.value(world, defs, c, l[1])) - float(Trade.value(world, defs, rep, l[1]))) * int(l[2])
	looked.sort_custom(most)
	for l in looked.slice(0, Rounds.GOODS_LOOKED):
		if float(l[0]) > 0.0:
			_lot(Pricing, Far, Rounds, world, defs, c, rep, String(l[1]), int(l[2]), theirs, least, bought)
	# 1.6 (ordinary_day_trade): what they can't pay for with those they pay with whatever else is worth near as much to us, as
	# the bartering lets them (Rounds.barter, TAKE_FLOOR): where nobody has a coin, goods still pass from hand to hand
	var has: float = int(o.get("coin", 0)) / 2 * cw + bought[0]
	var paid := [0.0, 0.0]
	var tried := 0
	for l in looked:
		if has + paid[0] >= sold[0] or tried >= Rounds.GOODS_LOOKED:
			break
		if float(l[0]) <= 0.0:
			tried += 1
			_lot(Pricing, Far, Rounds, world, defs, c, rep, String(l[1]), int(l[2]), theirs, float(Rounds.TAKE_FLOOR), paid)
	Trade.memo = null
	var out := 0.0
	if sold[0] > 0.0:
		out += sold[1] * minf(1.0, (has + paid[0]) / sold[0])
	if paid[0] > 0.0:
		out += paid[1] * minf(1.0, maxf(0.0, sold[0] - has) / paid[0])   # (next to nothing, or a little lost by it)
	if bought[0] > 0.0:
		out += bought[1] * minf(1.0, pays / bought[0])
	return out


## One lot of `n` `item` from `giver` to `taker`, as many as are worth `least` x to the taker: its worth
## at the prices between added to `sum`[0], and one side's gain by it to `sum`[1].
static func _lot(Pricing, Far, Rounds, world, defs, taker, giver, item: String, n: int, from: Array, least: float, sum: Array) -> void:
	if n <= 0:
		return
	var tu: Array = Pricing.lot(world, defs, taker, item, n, true, [from]).units
	var gu: Array = Pricing.lot(world, defs, giver, item, n, false, [from]).units
	n = Far._worth_while(tu, gu, least)
	if n > 0:
		sum[0] += Rounds._mid(tu, gu, n)
		sum[1] += Rounds._gain(tu, gu, n) / 2.0


## What `c`'s walk to `o` and back costs `m`, in worth: the least a carry must gain to be worth a walk
## (`carry_least`), and the food they would have brought home in the working hours it takes (by what
## the land about home gives today, Selling.land_rate, at what food is worth there,
## Selling.food_price), by how far home is short of what it should have by now (the share of its
## season's target it lacks): a home with its food in can spare a pair of hands, one without can't.
## 1.6 (ordinary_day_trade): only what the others at home couldn't gather for them meanwhile is lost: in a land of plenty a
## home of four is as well fed by three, and a home of one goes without.
static func market_cost(world, defs, m: Dictionary, c, o: Dictionary) -> float:
	var pid := String(m.id)
	var least := carry_least(world, defs, pid)
	var full: float = maxf(float(Lazy.l("res://sim/systems/rounds.gd").SHORT_DAYS), float(m.get("target", 0.0)))
	var short: float = 1.0 - float(m.days) / full
	if short <= 0.0:
		return least
	var Selling = Lazy.l("res://sim/systems/selling.gd")
	var pace: float = maxf(1.0, float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, c)))
	var away: float = 2.0 * float(Lazy.l(WAYS).cost(world, pid, String(o.id))) / pace + MARKET_STAY_HOURS
	var day: float = float(defs.config.chronicle.work_hours_per_day)
	var hours: float = minf(away, day) + maxf(0.0, away - 24.0) * day / 24.0
	var Chron = Lazy.l("res://sim/systems/chronicle.gd")
	var foods: Array = Lazy.l("res://sim/systems/ai.gd").food_processes(world, defs, c).filter(func(p): return Chron._in_season(world, defs, p))
	var gathers: float = hours * float(Selling.land_rate(world, defs, c, pid, foods))
	if gathers <= 0.0:
		return least
	var Rounds = Lazy.l("res://sim/systems/rounds.gd")
	var others := 0
	for p in Places.members(world, pid):
		others += int(p.id != c.id and (p.id == world.pc or Rounds.able(world, defs, p)))
	var wanted: float = (full - float(m.days)) * float(m.n) * float(Lazy.l(RAIDS).per_day_food(defs))
	return least + short * clampf(wanted - others * gathers, 0.0, gathers) * Selling.food_price(world, defs, pid, c)


# --- trading partners ---------------------------------------------------------------------------

static func _pe(world, pid: String):
	if pid == "" or pid.begins_with("far:") or not world.place_ids.has(pid):
		return null
	return world.entities.get(int(world.place_ids[pid]))


## The tie between `a` and `b` now (faded to today): 0..TIE_MOST. Read from whichever side keeps it
## (a far place's only on the map side).
static func tie(world, a: String, b: String) -> int:
	if off or a == b:
		return 0
	var pe = _pe(world, a)
	if pe == null:
		pe = _pe(world, b)
		var t := a
		a = b
		b = t
	if pe == null:
		return 0
	var ties = pe.ai.get("ties")
	if not ties is Dictionary or not ties.has(b):
		return 0
	var v = ties[b]
	if not v is Array or v.size() < 2:
		return 0
	return maxi(0, int(v[0]) - TIE_FADE * (maxi(0, Clock.day(world.time) - int(v[1])) / TIE_FADE_DAYS))


static func partners(world, a: String, b: String) -> bool:
	return tie(world, a, b) >= PARTNER_AT


## The places `pid` is partners with, strongest first (map villages and far places).
static func partners_of(world, pid: String) -> Array:
	var out := []
	var pe = _pe(world, pid)
	if off or pe == null:
		return out
	var ties = pe.ai.get("ties")
	if not ties is Dictionary:
		return out
	var rows := []
	var keys: Array = ties.keys()
	keys.sort()
	for k in keys:
		var t := tie(world, pid, String(k))
		if t >= PARTNER_AT:
			rows.append([t, String(k)])
	rows.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and String(x[1]) < String(y[1])))
	for r in rows:
		out.append(r[1])
	return out


static func _set_tie(world, a: String, b: String, n: int) -> void:
	var pe = _pe(world, a)
	if pe == null:
		return
	var ties = pe.ai.get("ties")
	if not ties is Dictionary:
		ties = {}
	if n <= 0:
		ties.erase(b)
	else:
		ties[b] = [n, Clock.day(world.time)]
	if ties.is_empty():
		pe.ai.erase("ties")
	else:
		pe.ai["ties"] = ties


## A deal between places `a` and `b` (a round, a caravan, a far trader's call): their tie grows;
## crossing PARTNER_AT they become partners (event `partners_made`, in the history and toasted when
## the player's village is one of them).
static func dealt(world, defs, a: String, b: String) -> void:
	if off or a == "" or b == "" or a == b or Places.is_group_home(a) or Places.is_group_home(b):
		return
	var was := tie(world, a, b)
	var now := mini(TIE_MOST, was + TIE_DEAL)
	_set_tie(world, a, b, now)
	_set_tie(world, b, a, now)
	if was < PARTNER_AT and now >= PARTNER_AT:
		var mine := _players(world, a) or _players(world, b)
		world.record("partners_made", [], {"a": a, "b": b, "nm": _far_name(world, a if a.begins_with("far:") else b)}, mine)


static func _players(world, pid: String) -> bool:
	var pc = world.pc_entity()
	return pc != null and pc.alive and Places.home_id(world, pc) == pid


static func _far_name(world, pid: String) -> String:
	if not pid.begins_with("far:"):
		return ""
	var p = Lazy.l("res://sim/systems/far.gd").place_by_id(world, int(pid.substr(4)))
	return String(p.name) if p != null else ""


## World.record: a raid or a theft between two places ends any tie between them (event
## `partners_broken` if they were partners).
static func saw(world, ev: Dictionary) -> void:
	if off:
		return
	var d: Dictionary = ev.get("data", NONE)
	var a := ""
	var b := ""
	match String(ev.kind):
		"raided":
			a = String(d.get("place", ""))   # (the raiders' home)
			b = String(d.get("from", ""))    # (the robbed)
		"theft":
			b = String(d.get("place", ""))
			var who: Array = ev.get("who", [])
			if not who.is_empty():
				var thief = world.entities.get(int(who[0]))
				if thief != null:
					a = Places.home_id(world, thief)
	if a == "" or b == "" or a == b or tie(world, a, b) <= 0:
		return
	var were := partners(world, a, b)
	_set_tie(world, a, b, 0)
	_set_tie(world, b, a, 0)
	if were:
		world.record("partners_broken", [], {"a": a, "b": b, "why": String(ev.kind)}, _players(world, a) or _players(world, b))


# --- the warehouse ------------------------------------------------------------------------------

## A traders' village with a warehouse puts by more at harvest: x this on its
## food target in summer and autumn (Rounds.food_target). 1 for anyone else.
static func hoard_mult(world, defs, pid: String) -> float:
	if off:
		return 1.0
	var bent: float = float(Lazy.l(BENT).strength(world, defs, pid, "mercantile"))
	if bent <= 0.0 or not has_warehouse(world, defs, pid):
		return 1.0
	return 1.0 + HOARD * minf(1.0, bent)


## Whether `pid` has a warehouse (1.3, warehouse_upgrade: the building itself, not any big store).
static func has_warehouse(world, defs, pid: String) -> bool:
	if pid == "" or not world.place_ids.has(pid):
		return false
	for st in Places.stores(world, defs, Places.area(world, pid)):
		if String(st.type) == WAREHOUSE:
			return true
	return false


## The warehouse's plan to the traders, once a world (at founding and on an older world's first load,
## stamp WAREHOUSE_STAMP on the homestead entity): in each village other than the player's that is a
## traders' village (its map kind, or a trade bent already grown), the best builder learns the plan
## (Knowledge, "history"); the rest may learn it from them as any plan is taught. The villages given
## it: [place id, ...].
static func populate(world, defs, _founding := false) -> Array:
	var hs = world.entities.get(world.homestead)
	var out := []
	if hs == null or hs.ai.has(WAREHOUSE_STAMP) or not defs.has("structures", WAREHOUSE):
		return out
	hs.ai[WAREHOUSE_STAMP] = 1
	var K = Lazy.l("res://sim/systems/knowledge.gd")
	var Rings = Lazy.l("res://sim/systems/rings.gd")
	var pc_home := Places.home_id(world, world.pc_entity()) if world.pc_entity() != null else ""
	for p in world.map.places:
		var hid := String(p.id)
		if hid == pc_home or Places.is_group_home(hid):
			continue
		if String(Rings.kind_of(world, hid)) != "traders" and float(Lazy.l(BENT).strength(world, defs, hid, "mercantile")) <= 0.0:
			continue
		var best = null
		for o in Places.members(world, hid):
			if o.id == world.pc or not o.alive or o.ai.has("trader") or o.ai.has("undead"):
				continue
			if best == null or float(o.skills.get("construction", 0.0)) > float(best.skills.get("construction", 0.0)):
				best = o
		if best == null:
			continue
		K.learn(world, defs, best, K.structure_key(WAREHOUSE), "history")
		out.append(hid)
	return out


# --- the carrying trade -------------------------------------------------------------------------

## What `pid`'s people know of prices: {place: {item: worth}} from the freshest `prices` piece each of
## them carries for each place (map villages only), and their own village's now.
static func known_prices(world, defs, pid: String) -> Dictionary:
	var News = Lazy.l(NEWS)
	var best := {}   # place -> piece
	for o in Places.members(world, pid):
		for it in o.ai.get("news", []):
			if String(it.get("k", "")) != "prices":
				continue
			var p := String(it.get("p", ""))
			if p == "" or p.begins_with("far:") or not world.place_ids.has(p) or not News.fresh(world, it):
				continue
			if not best.has(p) or int(it.t) > int(best[p].t):
				best[p] = it
	var own: Dictionary = News.prices_of(world, defs, pid)
	if not own.is_empty():
		best[pid] = own
	var out := {}
	for p in best:
		var w := {}
		var pw: Dictionary = best[p].get("w", NONE)
		for item in pw:
			w[String(item)] = float(pw[item]) / 10.0
		out[p] = w
	return out


## Whether `item` may be carried: a thing a village parts with (not fuel, seed, coin, water).
static func carriable(defs, item: String) -> bool:
	var d: Dictionary = defs.get_def("items", item)
	if d.is_empty():
		return false
	var props: Dictionary = d.get("properties", NONE)
	if float(props.get("fuel", 0.0)) > 0.0 or "seed" in d.get("tags", []) or item.ends_with("_seed") or "coin" in d.get("tags", []):
		return false
	return not (float(props.get("hydration", 0.0)) > 0.0 and float(props.get("nutrition", 0.0)) <= 0.0)


## The best carry `m` (a market from Rounds.markets) knows of among `ms`: {item, from, to, buy, sell
## (worths heard), n, gain} or {} for none worth the walk. Gain: (the price heard at the dear end x
## CARRY_SHARE, less the margin there) less (the price at the cheap end plus its margin), x as many as
## the carrier could buy (the room a round's pack leaves, the village's spendable coin and goods,
## what the cheap end has to spare), over the walk (home, there, on, and back) against a round's reach.
## The cheap end is in a round's reach of home, the dear end in reach of the cheap one.
static func carry_plan(world, defs, m: Dictionary, ms: Array) -> Dictionary:
	if off:
		return NONE
	var pid := String(m.id)
	var known := known_prices(world, defs, pid)
	if known.size() < 2:
		return NONE
	var Rounds = Lazy.l("res://sim/systems/rounds.gd")
	var base: float = float(defs.config.far.trader.margin)
	var by_id := {}
	for o in ms:
		by_id[String(o.id)] = o
	var purse: float = _purse(world, defs, pid, int(m.get("coin", 0)))
	if purse <= 0.0:
		return NONE
	var back: float = float(defs.config.person.carry_weight) * (1.0 - Rounds.PACK_SHARE)   # (the room a round leaves in the pack)
	var best := NONE
	var bg := 0.0
	var places: Array = known.keys()
	places.sort()
	for a in places:
		if a == pid or not by_id.has(a) or by_id[a].get("pc", false) or by_id[a].get("lone", false):
			continue
		var da: float = Lazy.l(WAYS).between(world, pid, a)
		if da > Rounds.REACH:
			continue
		for b in places:
			if b == a or b == pid or not by_id.has(b) or by_id[b].get("pc", false) or by_id[b].get("lone", false):
				continue
			var dab: float = Lazy.l(WAYS).between(world, a, b)
			var db: float = Lazy.l(WAYS).between(world, pid, b)
			if dab > Rounds.REACH or db > Rounds.FAR_REACH:   # (the dear end in reach of the cheap; home a long walk back at most)
				continue
			var ma := margin(world, defs, a, base, pid)
			var mb := margin(world, defs, b, base, pid)
			var wa: Dictionary = known[a]
			var wb: Dictionary = known[b]
			var items: Array = wa.keys()
			items.sort()
			for item in items:
				if not wb.has(item) or not carriable(defs, String(item)):
					continue
				var cost: float = float(wa[item]) * ma
				var fetch: float = float(wb[item]) * CARRY_SHARE / mb
				var unit := fetch - cost
				if unit <= 0.0 or cost <= 0.0:
					continue
				var wt := float(defs.get_def("items", String(item)).get("weight", 0.0))
				var nut := float(defs.get_def("items", String(item)).get("properties", NONE).get("nutrition", 0.0))
				var n := CARRY_LOT
				if wt > 0.0:
					n = mini(n, int(back / wt))
				n = mini(n, int(purse / cost))
				# food: a staple's price tells how dear food is there, so any of the cheap end's spare
				# food will do, valued by how much it feeds (the staple the measure)
				n = mini(n, _spare_food(world, defs, a, nut, by_id[a]) if nut > 0.0 else _spare_at(world, defs, a, String(item), by_id[a]))
				if n <= 0:
					continue
				var gain: float = unit * n / (1.0 + (da + dab + db) / (3.0 * float(Rounds.REACH)))
				if gain > bg + 1e-9:
					bg = gain
					best = {"item": FOOD if nut > 0.0 else String(item), "ref": String(item), "nut": nut, "from": String(a), "to": String(b),
							"buy": float(wa[item]), "sell": float(wb[item]), "n": n, "gain": gain}
	return best


## A carry of food: any food, valued by nourishment against the staple whose price was heard.
const FOOD := "food"


## How much food (in units of a staple feeding `nut`) the cheap end `a` would part with: beyond its keep.
static func _spare_food(world, defs, a: String, nut: float, ma: Dictionary) -> int:
	var per: float = Lazy.l(RAIDS).per_day_food(defs)
	var spare: float = (float(ma.get("days", 0.0)) - float(ma.get("keep", 8.0))) * float(ma.get("n", 1)) * per
	return int(maxf(0.0, spare) / nut) if nut > 0.0 else 0


## Whether a carry is worth it for `pid`: its gain past CARRY_LEAST / (1 + CARRY_BENT x trade bent).
static func carry_least(world, defs, pid: String) -> float:
	return CARRY_LEAST / (1.0 + CARRY_BENT * float(Lazy.l(BENT).strength(world, defs, pid, "mercantile")))


## What `pid` could spend on a carry, in worth: half its coin (as a round packs it) and half the worth
## of its spare goods (Trip.load_goods' measure, read loosely: the GOODS_LOOKED worthiest beyond one a
## head or half of a material).
static func _purse(world, defs, pid: String, coin: int) -> float:
	var Trade = Lazy.l(TRADE)
	var w: float = float(coin / 2) * float(Trade.coin_worth(world, defs))
	var counts := {}
	for st in Places.stock(world, defs, Places.area(world, pid)):
		counts[String(st.item)] = int(counts.get(String(st.item), 0)) + int(st.qty)
	var heads := maxi(1, Places.members(world, pid).size())
	var goods := []
	for item in counts:
		if not carriable(defs, String(item)) or float(defs.get_def("items", String(item)).get("properties", NONE).get("nutrition", 0.0)) > 0.0 \
				or float(defs.get_def("items", String(item)).get("carry_mult", 1.0)) > 1.0:
			continue
		var n: int = int(counts[item]) - heads if Trade.is_kept_thing(defs, String(item)) else int(counts[item]) / 2
		if n > 0:
			goods.append(Trade.base_worth(defs, String(item)) * n)
	goods.sort()
	goods.reverse()
	for i in mini(goods.size(), 6):
		w += float(goods[i]) * 0.5
	return w


## How many of `item` the cheap end `a` would part with: food beyond its keep, half of anything else.
static func _spare_at(world, defs, a: String, item: String, ma: Dictionary) -> int:
	var area := Places.area(world, a)
	var have: int = Places.count_at(world, defs, area, item)
	var nut := float(defs.get_def("items", item).get("properties", NONE).get("nutrition", 0.0))
	if nut > 0.0:
		var per: float = Lazy.l(RAIDS).per_day_food(defs)
		var spare: float = (float(ma.get("days", 0.0)) - float(ma.get("keep", 8.0))) * float(ma.get("n", 1)) * per
		return mini(have, int(maxf(0.0, spare) / nut))
	return have / 2


## The prices a carrier hears where they deal (both ways: the village learns theirs, partners tell
## everything). Rounds' dealing calls it in every tier, so prices travel in a skip too.
static func heard_at(world, defs, e, to: String) -> void:
	if off or e == null:
		return
	var News = Lazy.l(NEWS)
	var pr: Dictionary = News.prices_of(world, defs, to)
	if not pr.is_empty():
		News.learn(world, e, pr)
	var home := Places.home_id(world, e)
	var people: Array = Places.members(world, to)
	if people.is_empty():
		return
	var mine: Dictionary = News.prices_of(world, defs, home) if home != "" and not Places.is_group_home(home) else NONE
	if not mine.is_empty():
		News.learn(world, people[0], mine, e.id)
	if home != "" and partners(world, home, to):
		News.share(world, e, people[0])


## A market day spreads word of prices (Rounds' day, every tier): at each village holding its market
## today, its people hear what things cost in every village within a round's reach (their people come
## to market), and those villages hear its prices. Cheap: a few villages on a market day, the prices
## worked out once an hour (News.prices_of).
static func market_talk(world, defs, ms: Array) -> void:
	if off:
		return
	var News = Lazy.l(NEWS)
	var reach: float = float(Lazy.l("res://sim/systems/rounds.gd").REACH)
	for m in ms:
		var pid := String(m.id)
		if not is_market_day(world, defs, pid):
			continue
		var people: Array = Places.members(world, pid)
		if people.is_empty():
			continue
		var mine: Dictionary = News.prices_of(world, defs, pid)
		for o in ms:
			var oid := String(o.id)
			if oid == pid or Lazy.l(WAYS).between(world, pid, oid) > reach:
				continue
			var theirs: Array = Places.members(world, oid)
			if theirs.is_empty():
				continue
			var pr: Dictionary = News.prices_of(world, defs, oid)
			if not pr.is_empty():
				News.learn(world, people[0], pr)
			if not mine.is_empty():
				News.learn(world, theirs[0], mine)


## Home again: what the carrier heard of prices goes to the household (the evening's talk does it
## live; the day step has no evenings).
static func tell_home(world, defs, e) -> void:
	if off or e == null:
		return
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return
	var News = Lazy.l(NEWS)
	var pieces := []
	for it in e.ai.get("news", []):
		if String(it.get("k", "")) == "prices" and News.fresh(world, it):
			pieces.append(it)
	if pieces.is_empty():
		return
	for o in Places.members(world, home):
		if o.id == e.id or o.id == world.pc:
			continue
		for it in pieces:
			News.learn(world, o, it, e.id)
