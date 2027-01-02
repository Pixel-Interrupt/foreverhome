extends RefCounted
## 0.85: villages' own traders (the designer: "now traders come from other villages that are real, as
## opposed to imaginary, make sure the world economy kind of works"). The map's villages trade with
## each other: one of a village's own people packs what it can spare from its stores, walks the road
## to another village, deals with its stores by worth (Far._deal_at, the carrier valuing by their own
## household's needs: the 0.67 caravan's rule, villager to villager), and walks home with what they
## got. Nothing is made up on the way: the goods and the coin are the two villages' own.
##
## Who goes, and where (`_day`, once a day: the hour's `SET_HOUR` live, and the day step): a village
## of two or more (a hermit is no market; never the player's: their stores are theirs to trade) with
## a reason sends one of its people when the trip is worth it (1.6, ordinary_day_trade:
## systems/setting_out.gd; a roll each day until then), at most one round out at a time; it weighs one every
## `REST_DAYS`, and every day when it is desperate for food (1.3.2: a market in reach on its day is weighed as it
## opens: `_to_market`). The reasons:
##   - "sell": food beyond `SELL_DAYS` a head, to the village nearest that is short (likelier one that
##     can pay);
##   - "buy": short (under `SHORT_DAYS` a head), to the nearest with food to spare, with coin or goods;
##   - "goods": coin to spend (`PURSE` x2), or (1.5, `glut`) things to spare that another lacks, to the village whose wants are most
##     unlike its own (what one has plenty of, the other lacks);
##   - "stone" (0.86, systems/supply.gd): a plan at home waits on stone, none in store and none in
##     reach, to the nearest with stone in store (the carrier values it by the plan, so a deal buys it).
## Each within `REACH` tiles; nearer is likelier (score / (1 + d / REACH)).
##
## The carrier (`carrier`): grown, able, at home and free; not the head while another can; the one
## best at Social first (ties by id). Packing is the caravan's (Trip.load_goods: half a material, gear
## beyond one a head, food beyond 20 days a head, half the coin, the household's cart if one stands
## there). What they carried before is theirs (`kit`): never sold, never put in the stores at home.
##
## On the road: in the bubble the AI walks them (`option`/`act`, goal "round"); away an hour at a
## time (`hour_away`, Tiers), day and night as a tithe's carrier; held out of tier 3 while out
## (Tier3.HELD_BY). In the day step, or past `DEADLINE`, the round happens at once (`_whole`/`_finish`).
## There: dealt for coin both ways, then goods for goods where coin ran short (`barter`: each unit at
## the middle of the two sides' worths; light and dear things taken first, at most `LOT_MOST` of any
## one, nothing moves unless both sides do, and a swap worth under `GAIN_LEAST` isn't made)
## (`round_dealt`), a word of regard each way with the village's first member. A carrier sets out
## laden to `PACK_SHARE` of what they can carry (`_lighten`), so there is room to bring things home. Home:
## everything beyond their own kit into the stores (Pacts._into_stores), `round_back`.
##
## Live, a round calls at the player's home when that is the trip most worth making: no dealing with its stores; the carrier waits `STAY_HOURS` by them for the
## player to trade with (`round_called`, toasted), then goes home.
##
## State (whole numbers and words, no format change): the carrier's `ai.round` {from, to, x, y,
## stage (out/staying/back), kit {item: qty}, until, set, why, leave}; the place entity's `ai.round_at` (the day the
## last set out). Events `round_set`, `round_dealt` {from, to, sold, bought, got, paid}, `round_back`.
##
## Ties and cost: Trip (packing), Far (the dealing), Pricing (lots priced unit by unit), Pacts (the
## carrier's rule and stores), Bent (the trade bent), Tier3 (held), Contagion (`round_dealt` names
## both: a deal is a meeting), the trade sheet (a carrier at the player's home offers their pack).
## Cost: a pass over the map's places once a day (food days and coin each), a carrier's hour on the
## road like a tithe's; a deal is Far._deal_at's, as a caravan's (measured: ~70 ms a day-step day
## on a made map of 12 places, of 1.4-2.3 s).
##
## 0.88: neighbours trade for what they lack (the designer: "no one from Lindenthorpe walked down
## the road and asked for anything of Ithevael or vice versa... tie it back to need and core
## mechanics"). The designer's save: three markets on the map, rounds fired only at food extremes,
## three rounds in fifty days, and the player's village (2.6 days of food a head) never in it.
##  - The food band follows the season (`food_target`: Priorities' putting-by, Priorities.climb,
##    the winter's figure x the lean-year and store-bent multipliers): a village under it (or
##    under SHORT_DAYS) buys; a village keeps its target + KEEP_OVER before food is spare (`keep`),
##    and that, not the far traders' 30 days, is what it will part with to a neighbour.
##  - A village also sends when its household lacks something it can't meet itself (`want_of`, read
##    at the roll, so only villages that roll pay for it): fuel in autumn and winter under FUEL_SHORT
##    of the hearths' want; seed when a field lies bare in a sowing season with no seed for any sowing
##    now; arms in wolf season (now or next) when someone carries none and none can be had at home;
##    any material a plan waits on with none in store (0.86's "stone", generalised: why "plan", or
##    "stone" for stone). The target is the nearest in reach with that thing spare by the same
##    measure (`_spare`); the carrier values the wanted thing by the round's want (Pricing's
##    "round" shortfall), and the place dealt with may part with fuel or seed it can spare (`allow`).
##  - The player's village (their home, a map place) never sends by itself. On the same roll and
##    rest it would, one of its villagers asks the player (a petition of kind "round": `ask_home`,
##    `options`, `answered`): yes and the goods named (`_ask_goods`: up to GOODS_KINDS things worth
##    most to the neighbour, to PACK_SHARE of the carrier's back) go from the stores, and what comes
##    back goes into them; no, and nothing moves until the next rest is over. Never while another
##    petition waits. 1.3 (trade_errand_to_head): asked of the village's head; the player only when
##    they head it, another head answers by the honour chance (`_head_answers`).
##  - A neighbour that lacks something the player's village has spare may call there (live only):
##    it waits by the stores for the player to trade with, as `round_called` always did, and never
##    deals with the stores itself.
## Ties and cost (0.88): needs & intents (Priorities' food and fuel wants, the seed and arms wants,
## Supply's waiting plans), Pricing (the round shortfall), Petitions (the ask), the trade sheet (a
## caller at home), Years and Bent (the target). Rolls stay `_roll` hashes, no world.rng. Cost: the
## daily pass adds a count of each market's waiting plans and its season target; a village that rolls
## reads its wants (its stores once, its fires, its fields, its unarmed in wolf season) and, for an
## item want, each market's stock of it; the player's ask once on a day it rolls. Nothing hourly.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const BUILDINGS := "res://sim/systems/buildings.gd"   # 0.86: the market stall traders stand by
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")

const TRIP := "res://sim/systems/trip.gd"
const FAR := "res://sim/systems/far.gd"
const TRADE := "res://sim/systems/trade.gd"
const RAIDS := "res://sim/systems/raids.gd"
const PACTS := "res://sim/systems/pacts.gd"
const TROUBLE := "res://sim/systems/trouble.gd"
const PRIORITIES := "res://sim/systems/priorities.gd"   # 0.88: the season's food target, the fuel want
const BENT := "res://sim/systems/bent.gd"
const TIER3 := "res://sim/systems/tier3.gd"   # 1.3 (neighbour_traders): a far trader coming to the player is lifted
const SALT := "res://sim/systems/salt.gd"
const AI := "res://sim/systems/ai.gd"
const MOVEMENT := "res://sim/systems/movement.gd"
const RICHES := "res://sim/systems/riches.gd"   # 1.6: whoever longs to be rich
const WISHES := "res://sim/systems/wishes.gd"   # 1.6: what its people would like and can't make
const REMEDIES := "res://sim/systems/remedies.gd"   # 0.89: the doses a village with nobody to brew keeps for winter
const MERC := "res://sim/systems/mercantile.gd"   # 1.3: market day, the carrying trade, trading partners, the warehouse
const CONSIGN := "res://sim/systems/consign.gd"   # 1.3: goods left with a market's stall keeper to sell
const Merc := preload("res://sim/systems/mercantile.gd")
const Drove := preload("res://sim/systems/droving.gd")   # 1.5 (drive_to_market): an animal sold on the hoof
const Haul := preload("res://sim/systems/haulage.gd")   # 1.5 (oxcart_villagers): the oxcart, for more than a handcart holds
const WAYLAY := "res://sim/systems/waylay.gd"   # 1.6: bands on the road
const ESCORT := "res://sim/systems/escort.gd"   # 1.6: guards hired for it
const SettingOut := preload("res://sim/systems/setting_out.gd")   # 1.6 (ordinary_day_trade): whether a trip is worth it
const Ways := preload("res://sim/systems/ways.gd")   # 1.5 (travel_time_trade): how long it is from village to village

const SET_HOUR := 7             # live: a village's trader sets out in the morning
const REST_DAYS := 4            # a village sends one at most this often
const REACH := 200.0            # tiles between villages: within a round (1.5: by the way there is, Ways.between, not as the crow flies)
const FAR_REACH := 450.0        # 1.2: ...and for goods made to sell, or a tool nobody at home can make (a day's walk and more: a smith's buyers are few and far)
const SELL_DAYS := 20.0         # food a head beyond this goes to market (Trip.FOOD_KEEP_DAYS)
const SHORT_DAYS := 6.0         # a village under this goes to buy food
const FORAGE_GOOD := 0.5        # 0.97 (playtest: "try hunting and foraging first before you go sell all our shit"): wild food in season near home at this share of untouched ground's yield or better...
const FORAGE_SHORT_DAYS := 3.0  # ...and they buy food only under this many days a head (they gather first)
const PURSE := 4                # coin at home that sends a buyer out
const DEADLINE := 3 * Clock.DAY # out longer than this: the round is settled at once
const ARRIVE_NEAR := 2          # tiles from the store: there
const WALK_LEAST := 10          # tiles an hour away from the eyes, however laden
const SCORE := 0.45             # the AI goal's pull by day: above the day's work, below pressing needs
const STONE := "stone"           # 0.86: what a plan waiting on stone sends a buyer for
const STONE_ENOUGH := 30.0      # ...to the village with this much in store or more, before one with less
const PACK_SHARE := 0.6         # a carrier sets out with goods to this share of what they can carry (room to bring some home)
const LEAST_SHARE := 0.35       # 1.6: ...and to no less than this share of the room their own kit leaves
const GAIN_LEAST := 4.0         # barter: a swap worth less than this to each side isn't worth the haggling
const LOT_MOST := 80            # barter: at most this many of any one thing a round (each unit is priced: the cost)
const TAKE_FLOOR := 0.85        # barter: what the village pays with is worth at least this x its own worth to the carrier
const STAY_HOURS := 8           # ...and waits there this long for the player to trade with them
## 1.3 (neighbour_traders): the wait is the errand's word, kept as a promise is (AI's commit, 0.55):
## over their own household's chores (0.27 to 0.42: they are away on business), over the night's
## sleep (0.45) and a need's first stage, under its second (weak with hunger or thirst, chilled
## through: AI.urgency's 0.55 and up, and the need is listed first, so it wins a tie). At 0.06 a
## carrier waiting by the player's store went off to dry food for home in the hour it arrived; at
## 0.44 one that came in the afternoon walked home to its own bed at dusk (check_traders130).
const STAY_SCORE := 0.55
const WARMTH := 1.0             # regard each way between the carrier and the village dealt with
const KEEP_OVER := 2.0          # 0.88: a village keeps its season's food target + this (days a head) before food is spare
const SPARE_LEAST := 1.0        # 0.88: ...and a neighbour is worth the walk with this many days a head beyond that
const FUEL_SHORT := 0.5         # 0.88: autumn and winter: fuel under this share of the hearths' want sends a buyer
const SEED_KEEP := 8            # 0.88: a village parts only with seed beyond this of a kind (Livestock.SEED_RESERVE)
const GOODS_KINDS := 3          # 0.88: the player's village packs at most this many kinds of thing for an asked round
const ASK_HOURS := 24           # 0.88: an asked round's petition waits this long
const KIND := "round"           # 0.88: the petition's kind
const WANTS := ["buy", "fuel", "seed", "arms", "plan", "stone", "remedy", "tool", "wish"]   # 0.88: the reasons that are a lack, not a glut
const BUSY := ["trader", "undead", "raid", "sally", "follow", "abroad", "tithe", "round", "trip_goods", "calling",
		"visit", "commit", "wandering", "order", "summon", "escort", "cure"]
const NONE := {}


# --- the day's decisions -------------------------------------------------------------------------

## Live, once a game hour (Sim.step): rounds past their time settled at once; at SET_HOUR the day's.
static func hour(world, defs, spread := false) -> void:   # 1.7 (`spread`, as played): the villages a minute each after it (`minute`), not all at once
	if world.skipping:
		return
	Lazy.l(WAYLAY).hour(world, defs)   # 1.6: before anyone overdue is settled
	_settle_late(world, defs, false)
	SettingOut.hour(world, defs)   # 1.6 (ordinary_day_trade): a village weighs its next trip, at an hour of its own
	if Clock.hour(world.time) == SET_HOUR:
		Ways.tell(world, defs)   # 1.5 (travel_time_shown)
		Haul.day(world, defs)
		if not spread:
			_day(world, defs, false)


## 1.7 (village_stutter), as played: at SET_HOUR the talk of prices on a market day, then each village's morning at a
## minute of its own, in the map's order, and last what the player's village asks for (all of it in one instant was a
## pause of up to half a second on a market day). Each weighs the stores as they are at its minute.
static func minute(world, defs) -> void:
	if world.skipping or Clock.hour(world.time) != SET_HOUR or world.map == null:
		return
	var k := int(world.time % Clock.HOUR / Clock.MINUTE)
	var places: Array = world.map.places
	if k > places.size() + 1:
		return
	var i := k - 1
	if i >= 0 and i < places.size() and (String(places[i].id) == Places.home_id(world, world.pc_entity()) if world.pc_entity() != null else false):
		return   # (theirs is asked last)
	var ms := markets(world, defs)
	var hm := home_market(world, defs)
	if ms.size() + (0 if hm.is_empty() else 1) < 2:
		return
	var all: Array = ms + ([] if hm.is_empty() else [hm])
	if i < 0:
		Merc.market_talk(world, defs, all)
	elif i == places.size():
		if not hm.is_empty() and not _out(world).has(String(hm.id)):
			ask_home(world, defs, ms, hm, Clock.day(world.time))
	else:
		for m in ms:
			if String(m.id) == String(places[i].id) and not _out(world).has(String(m.id)):
				_morning(world, defs, m, ms, hm, all, Clock.day(world.time), [SettingOut.LATE], false)


## The villages with a carrier out, {id: true}.
static func _out(world) -> Dictionary:
	var out := {}
	for e in world.living_people():
		if e.ai.has("round"):
			out[String(e.ai.round.get("from", ""))] = true
	return out


## The day step (Chronicle.day): any round on the road settled at once, then the day's, each whole.
static func day_step(world, defs) -> void:
	_settle_late(world, defs, true)
	Haul.day(world, defs)
	_day(world, defs, true)


static func _settle_late(world, defs, all: bool) -> void:
	for e in world.living_people().duplicate():
		if e.ai.has("round") and (all or world.time >= int(e.ai.round.get("until", 0))):
			_finish(world, defs, e)


## The villages that trade: {id, mid, n, days, coin, stone, stone_short, waits, target, keep}, in the
## map's order (never the player's home: `home_market`).
static func markets(world, defs) -> Array:
	var out := []
	var pc_home := Places.home_id(world, world.pc_entity()) if world.pc_entity() != null else ""
	var per: float = Lazy.l(RAIDS).per_day_food(defs)
	for p in world.map.places:
		var pid := String(p.id)
		if pid == pc_home:
			continue
		var m := _market(world, defs, pid, per)
		if not m.is_empty():
			out.append(m)
	return out


## 0.88: the player's home as a market (`pc: true`), for a neighbour's buyer to call at and for the
## player's own ask; {} when it isn't one (no map place, no store, struck, or fewer than two).
static func home_market(world, defs) -> Dictionary:
	var pc = world.pc_entity()
	if pc == null or not pc.alive:
		return NONE
	var home := Places.home_id(world, pc)
	if home == "":
		return NONE
	var m := _market(world, defs, home, Lazy.l(RAIDS).per_day_food(defs))
	if not m.is_empty():
		m["pc"] = true
	return m


## One place as a market, or {} (a group's camp, no store, struck, or fewer than two).
static func _market(world, defs, pid: String, per: float) -> Dictionary:
	if Places.is_group_home(pid) or not world.place_ids.has(pid):
		return NONE
	var area: Rect2i = Places.area(world, pid)
	if Lazy.l(RAIDS).store_in(world, area) == null or Lazy.l(SALT).struck(world, pid):
		return NONE
	var fd: Dictionary = Places.food_days(world, defs, pid, per)
	if int(fd.people) < 1:
		return NONE
	var stone: int = Places.count_at(world, defs, area, STONE)
	var waits := _waits_on(world, defs, area)
	var target := food_target(world, defs, pid)
	var m := {"id": pid, "mid": Vector2(area.get_center()), "n": int(fd.people), "days": float(fd.days),
			"coin": Places.count_at(world, defs, area, _coin(defs)), "stone": stone, "stone_short": waits == STONE,
			"waits": waits, "target": target, "keep": maxf(SHORT_DAYS, target) + KEEP_OVER}
	if int(fd.people) < 2:
		m["lone"] = true   # 1.2 (found by the census: a smiths' village down to one could never send its wares to market): it sends, but nobody comes to it to deal
	if _wares_piled(world, defs, pid, area):
		m["wares"] = true   # 1.2 (sell_to_eat): what it made to sell waits in its stores: the caravan takes it out for food
	if float(fd.days) < maxf(SHORT_DAYS, target):
		m["forage"] = forage_kept(world, defs, area, pid)   # (read only when short: the land isn't asked otherwise)
	elif Clock.season(world.time, defs.config.calendar) == "winter" and float(fd.days) > float(m.keep) + SPARE_LEAST \
			and Lazy.l(MERC).hoard_mult(world, defs, pid) > 1.0:
		m["hoard"] = true   # 1.3 (warehouse): what it put by at harvest goes to market late in winter, when food is dear
	return m


## 1.7 (village_stutter; the designer agreed): `forage`, looked over once in FORAGE_DAYS and remembered between
## (the place's `ai.forage`: [day, thousandths, asked since]): every village short of food had its land looked
## over every morning at seven, the longest pause of the phone's day.
const FORAGE := "forage"
const FORAGE_DAYS := 3

static func forage_kept(world, defs, area: Rect2i, pid: String) -> float:
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	if pe == null:
		return forage(world, defs, area, pid)
	var kept = pe.ai.get(FORAGE)
	if kept == null or Clock.day(world.time) - int(kept[0]) >= FORAGE_DAYS or Clock.season(world.time, defs.config.calendar) != Clock.season(int(kept[0]) * Clock.DAY, defs.config.calendar):
		kept = [Clock.day(world.time), roundi(1000.0 * forage(world, defs, area, pid)), 1]
		pe.ai[FORAGE] = kept
	kept[2] = 1
	return float(kept[1]) / 1000.0


## In the village's own part of the night: its land looked over again before the morning asks, if it was asked of
## lately; else forgotten.
static func forage_night(world, defs, pid: String) -> void:
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	if pe == null or not pe.ai.has(FORAGE) or Clock.day(world.time) - int(pe.ai[FORAGE][0]) < FORAGE_DAYS:
		return
	var asked: bool = int(pe.ai[FORAGE][2]) > 0
	pe.ai.erase(FORAGE)
	if asked:
		forage_kept(world, defs, Places.area(world, pid), pid)
		pe.ai[FORAGE][2] = 0


## 0.97: how well the land round a village gives wild food now (gathering and hunting that make food,
## in season), as the best share of untouched ground's yield in the square of its centre or the eight
## round it (the land's own memo: a pure read, no draw). 0 in a winter with nothing to gather.
## 1.6: `pid_place` given, only what its land has at all (Hands.best_wild): a village with no water in reach was
## thought to have fish, and waited for them with its stores running down.
static func forage(world, defs, area: Rect2i, pid_place := "") -> float:
	if pid_place != "":
		return Lazy.l("res://sim/systems/hands.gd").best_wild(world, defs, pid_place)
	var Land = Lazy.l("res://sim/systems/land.gd")
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var c: Vector2i = area.get_center()
	var step: int = Land.cell_size(defs)
	var best := 0.0
	for pid in Lazy.l(AI).food_processes(world, defs):
		if not Land.wild(defs, pid) or not Farming.in_season(world, defs, pid):
			continue
		for dy in [-step, 0, step]:
			for dx in [-step, 0, step]:
				var p := Vector2i(clampi(c.x + dx, 0, world.map.width - 1), clampi(c.y + dy, 0, world.map.height - 1))
				best = maxf(best, float(Land.mult_at(world, defs, String(pid), p)))
	return best


## 0.88: the food a village would have put by now, in days a head: Priorities' putting-by (Priorities.climb:
## from a standing few days evenly up to a winter's eating, and in winter down again), that winter's eating x the lean-year
## multiplier (Years.store_mult) and the store bent, as the household's own food want.
static func food_target(world, defs, pid: String) -> float:
	var P = Lazy.l(PRIORITIES)
	var cal: Dictionary = defs.config.calendar
	var season := Clock.season(world.time, cal)
	var put_by: float = 1.0 + maxf(0.0, float(Lazy.l(BENT).effect(world, defs, pid, "store")))
	if season in ["summer", "autumn"]:
		put_by *= float(Lazy.l(MERC).hoard_mult(world, defs, pid))   # 1.3 (warehouse): a traders' village with a big store buys in at harvest
	return P.climb(P.winter_share(world.time, cal), float(cal.season_days) * float(Lazy.l("res://sim/systems/years.gd").store_mult(world, defs)) * put_by, P.STANDING_DAYS)


## 0.86 (systems/supply.gd), 0.88 any material: the first thing a plan waiting at home (`waits`) still
## lacks with none of it in store there ("" for none). (Stone, the 0.86 case, reads "stone_short".)
static func _waits_on(world, defs, area: Rect2i) -> String:
	var B = Lazy.l("res://sim/systems/building.gd")
	for pl in world.plans:
		if not pl.has("waits") or not B.of_home(world, pl, area):
			continue
		var missing: Dictionary = B.missing(defs, pl)
		var items: Array = missing.keys()
		items.sort()
		if items.has(STONE):   # (stone first: the 0.86 reason, and the commonest lack)
			items.erase(STONE)
			items.push_front(STONE)
		for item in items:
			if int(missing[item]) > 0 and Places.count_at(world, defs, area, String(item)) == 0:
				return String(item)
	return ""


static func _coin(defs) -> String:
	return Lazy.l(FAR)._coin(defs)


static func _day(world, defs, abstract: bool) -> void:
	var ms := markets(world, defs)
	var hm := NONE if abstract else home_market(world, defs)   # 0.88: the player's village (live only)
	if ms.size() + (0 if hm.is_empty() else 1) < 2:
		return
	var all: Array = ms + ([] if hm.is_empty() else [hm])
	Merc.market_talk(world, defs, all)   # 1.3: word of prices passes at a market
	var out := _out(world)
	var today: int = Clock.day(world.time)
	var late := [1 << 30 if abstract else SettingOut.LATE]
	for m in ms:
		if not out.has(String(m.id)) and _morning(world, defs, m, ms, hm, all, today, late, abstract):
			out[String(m.id)] = true
	if not hm.is_empty() and not out.has(String(hm.id)):
		ask_home(world, defs, ms, hm, today)


## Village `m`'s morning: its carrier out to a market in reach today, or on the trip it weighed. True when one set out.
static func _morning(world, defs, m: Dictionary, ms: Array, hm: Dictionary, all: Array, today: int, late: Array, abstract: bool) -> bool:
	var pe = world.entities.get(int(world.place_ids[String(m.id)]))
	if pe == null:
		return false
	var calls: bool = not hm.is_empty() and _calls_home(world, m)
	var trip: Dictionary = SettingOut.this_morning(world, defs, pe, m, ms, hm, today, late)   # 1.6 (ordinary_day_trade): what it weighed, and thought worth the going (the hour before)
	var near := _markets_near(world, defs, m, all)   # 1.3 (market_day): a market in reach today
	if near.today and not (String(trip.get("why", "")) in WANTS and not near.open.any(func(o): return String(o.id) == String(trip.to))) \
			and _to_market(world, defs, m, near.open, hm, abstract):   # (a lack that only somebody else can meet comes first)
		return true   # 1.3.2 (market_day_draws): weighed as it opens
	return not trip.is_empty() and _go(world, defs, m, trip, ms, hm if calls else NONE, abstract)


## 1.6 (ordinary_day_trade): `m`'s carrier out on the trip it decided on (SettingOut.look), if what sent them still
## holds this morning. True when one set out.
static func _go(world, defs, m: Dictionary, trip: Dictionary, ms: Array, hm: Dictionary, abstract: bool) -> bool:
	var pid := String(m.id)
	var why := String(trip.why)
	var to := String(trip.to)
	var want := NONE
	var carry := NONE
	var beast = null
	if why in WANTS:
		if _why(world, defs, m) != why:
			return false   # (seen to since)
		want = m.get("want", NONE)
	elif why == Merc.CARRY:
		carry = _carry(world, defs, m, ms, 1.0)
		if carry.is_empty():
			return false
		to = String(carry.from)
		want = {"k": Merc.CARRY, "item": String(carry.item), "n": int(carry.n)}
	else:
		aways(world, m, ms + ([] if hm.is_empty() else [hm]))
		var drive: Dictionary = Drove.plan(world, defs, m, ms + ([] if hm.is_empty() else [hm]))   # 1.5: a beast to spare, and somebody who wants it
		if not drive.is_empty() and (why == SettingOut.BEAST or String(drive.to) == to):
			to = String(drive.to)
			beast = drive.animal
		elif why == SettingOut.BEAST:
			return false
		if why == SettingOut.BEAST:
			why = "sell" if trade_reason(m) == "sell" else "goods"
	var c = carrier(world, defs, pid)
	if c == null or not _set_out(world, defs, c, pid, to, why, NONE, want, beast):
		return false
	world.entities[int(world.place_ids[pid])].ai["round_at"] = Clock.day(world.time)
	if int(trip.get("road", 0)) == 1:
		c.ai.round["road"] = 1   # 1.5: were the player's village as far as the other, it would have gone there
	if not carry.is_empty():   # the second leg: where it is dear, and what was heard of it at both ends (tenths)
		c.ai.round["then"] = String(carry.to)
		c.ai.round["buy"] = roundi(float(carry.buy) * 10.0)
		c.ai.round["sell"] = roundi(float(carry.sell) * 10.0)
		if String(carry.item) == Merc.FOOD:
			c.ai.round["nut"] = roundi(float(carry.nut) * 100.0)   # (the staple's nourishment the prices were heard for, hundredths)
	_on_the_road(world, defs, c, to, hm, abstract)
	return true


## A carrier just set out: a round from tier 3 or in the day step happens at once (`_finish`); one
## in tier 2 walks. 1.3 (neighbour_traders; the designer: "more often than not I can never find
## them"): a trader from a village past the far radius but in reach, coming to the player's village
## (`hm`, live only), was settled at once like any far round: called, traded, and home in the same
## instant, never seen. Lifted to tier 2 instead (Tier3's HELD_BY "round" keeps them there), they
## walk over, wait by the store, and walk home as a nearer village's trader does.
static func _on_the_road(world, defs, c, to: String, hm: Dictionary, abstract: bool) -> void:
	if not abstract and c.tier >= 3 and not hm.is_empty() and to == String(hm.id):
		Lazy.l(TIER3).lift_one(world, defs, c)
	elif abstract or c.tier >= 3:
		_finish(world, defs, c)


## 1.3 (carrying_trade): the best carry `m` knows of, when its gain is worth `over` x the least; else {}.
static func _carry(world, defs, m: Dictionary, ms: Array, over: float) -> Dictionary:
	var carry: Dictionary = Merc.carry_plan(world, defs, m, ms)
	return carry if not carry.is_empty() and float(carry.gain) >= Merc.carry_least(world, defs, String(m.id)) * over else NONE


## Who of `cands` `m` would go to for its lack `why` ("" for nobody in reach with it to spare).
static func _to_meet(world, defs, m: Dictionary, why: String, cands: Array) -> String:
	_spares(world, defs, cands, why, m.get("want", NONE))
	if why == "buy":
		pays(world, defs, m, cands)   # 1.2 (village_caravans): to whoever would pay the most food for what it can spare
	_pulls(world, defs, m, cands)
	return target(m, why, cands)


## 1.3.2 (market_day_draws; the designer: "its market day in ardbakk and I can't see anyone visiting",
## and "poorer villages should come less often naturally, as the system drives behaviour, because
## they have nothing to trade - not because of some stepped dice roll"): a village with markets in
## reach today (`open`) sends its carrier when it is worth the walk, with no roll: for a lack one of
## them can meet, else to the one where what the carrier would pack, and could bring home for it,
## gains most over the day's work the walk costs (Merc.market_worth, market_cost). A village with
## nothing beyond its own use packs nothing and gains nothing; one short of food needs its hands.
## No rest is asked (the goods that went last time aren't there to take again): only that no other
## round of theirs is out. A lack comes first: one that only somebody else can meet, when it is worth the walk to
## them, leaves the market be (`_day`). True when one set out.
static func _to_market(world, defs, m: Dictionary, open: Array, hm: Dictionary, abstract: bool) -> bool:
	var pid := String(m.id)
	var c = carrier(world, defs, pid)
	if c == null:
		return false
	var why := _why(world, defs, m)
	var to := _to_meet(world, defs, m, why, open) if why in WANTS else ""
	var want: Dictionary = m.get("want", NONE) if to != "" else NONE
	if to == "":
		why = "sell" if float(m.days) > SELL_DAYS or bool(m.get("hoard", false)) else "goods"
		var goods := would_pack(world, defs, c, pid)
		if goods.is_empty():
			return false
		var best := 0.0
		for o in open:
			var net: float = Merc.market_worth(world, defs, m, c, goods, o) - Merc.market_cost(world, defs, m, c, o)
			if net > best:
				best = net
				to = String(o.id)
	if to == "" or not _set_out(world, defs, c, pid, to, why, NONE, want):
		return false
	world.entities[int(world.place_ids[pid])].ai["round_at"] = Clock.day(world.time)
	_on_the_road(world, defs, c, to, hm, abstract)
	return true


## What `c` would set out with from `pid`'s stores for trade, {item: n}, nothing moved: as
## Trip.load_goods packs it and `_lighten` puts it back.
static func would_pack(world, defs, c, pid: String) -> Dictionary:
	var T = Lazy.l(TRIP)
	var area := Places.area(world, pid)
	var heads := maxi(1, Places.members(world, pid).size())
	var spare: float = Places.food_at(world, defs, area) - heads * Lazy.l(RAIDS).per_day_food(defs) * T.FOOD_KEEP_DAYS
	var counts := {}
	for st in Places.stock(world, defs, area):
		counts[String(st.item)] = int(counts.get(String(st.item), 0)) + int(st.qty)
	var weight: float = Inventory.weight(defs, c.inventory)
	var limit: float = Inventory.carry_limit(defs, c)
	if int(counts.get("handcart", 0)) > 0 and Inventory.count(c.inventory, "handcart") == 0:
		limit = Inventory.limit_with(defs, c, ["handcart"])
		weight += float(defs.get_def("items", "handcart").get("weight", 0.0))
	var most: float = weight + _load_most(limit, weight)   # (their own kit, and what may go with it)
	var keys := counts.keys()
	keys.sort()
	var out := {}
	var kg := {}
	for item in keys:
		var d: Dictionary = defs.get_def("items", item)
		var wt := float(d.get("weight", 0.0))
		var n: int = T.beyond_use(defs, item, int(counts[item]), heads, spare)
		if wt > 0.0:
			n = mini(n, int((limit - weight) / wt + 1e-9))
		if n <= 0:
			continue
		out[item] = n
		kg[item] = wt
		weight += n * wt
		spare -= n * float(d.get("properties", NONE).get("nutrition", 0.0))
	keys = out.keys()
	keys.sort_custom(func(x, y): return int(out[x]) * float(kg[x]) > int(out[y]) * float(kg[y]))
	for item in keys:   # (`_lighten`: the heaviest share put back first, for room to bring things home)
		var over: float = weight - most
		if over <= 0.0:
			break
		if float(kg[item]) <= 0.0:
			continue
		var n := mini(int(out[item]), int(ceil(over / float(kg[item]))))
		if out.size() == 1 and n == int(out[item]) and over - (n - 1) * float(kg[item]) <= limit - most:
			n -= 1   # (1.6: as `_lighten`, for whoever is out for food)
		weight -= n * float(kg[item])
		out[item] = int(out[item]) - n
		if int(out[item]) <= 0:
			out.erase(item)
	return out


## 1.3 (market_day): whether a market other than `m`'s own, in reach of it, falls today ({today}; 1.3.2:
## {open}, which) or in the next MARKET_WAIT days ({soon}).
static func _markets_near(world, defs, m: Dictionary, ms: Array) -> Dictionary:
	var out := {"today": false, "soon": false, "open": []}
	if Merc.off:
		return out
	for o in ms:
		if String(o.id) == String(m.id) or Ways.between(world, String(m.id), String(o.id)) > REACH:
			continue
		var dd: int = Merc.days_to_market(world, defs, String(o.id))
		if dd == 0:
			out.today = true
			out.open.append(o)
		elif dd > 0 and dd <= Merc.MARKET_WAIT:
			out.soon = true
	return out


## 1.3: each candidate's pull for `m`'s round (`pull`, read by `target`): a market on its day x
## MARKET_PULL, a trading partner of `m`'s x(1 + PARTNER_PULL).
static func _pulls(world, defs, m: Dictionary, ms: Array) -> void:
	aways(world, m, ms)
	for o in ms:
		var pull := 1.0
		if not Merc.off and String(o.id) != String(m.id):
			if Merc.is_market_day(world, defs, String(o.id)):
				pull *= Merc.MARKET_PULL
			if Merc.partners(world, String(m.id), String(o.id)):
				pull *= 1.0 + Merc.PARTNER_PULL
		o["pull"] = pull * (1.0 - Lazy.l(WAYLAY).SHY * Lazy.l(WAYLAY).danger(world, String(m.id), String(o.id)))   # 1.6: less, down a road people are robbed on


## 1.0 (systems/projects.gd): a village whose project is wealth sends a trading caravan of its own
## people: goods to sell to the likeliest buyer in reach (`target`'s "sell", else "goods"), packed and
## carried as the day's rounds are (never the player's village, one out at a time; it counts as the
## village's round for REST_DAYS). Settled at once in a skip or from tier 3. True when one set out.
static func send(world, defs, pid: String) -> bool:
	var ms := markets(world, defs)
	var m: Dictionary = NONE
	for o in ms:
		if String(o.id) == pid:
			m = o
	if m.is_empty() or ms.size() < 2:
		return false
	for e in world.living_people():
		if e.ai.has("round") and String(e.ai.round.get("from", "")) == pid:
			return false
	var why := "sell"
	aways(world, m, ms)
	var to := target(m, why, ms)
	if to == "":
		why = "goods"
		to = target(m, why, ms)
	if to == "":
		return false
	var c = carrier(world, defs, pid)
	if c == null:
		return false
	var pe = world.entities.get(int(world.place_ids[pid]))
	if not _set_out(world, defs, c, pid, to, why):
		return false
	pe.ai["round_at"] = Clock.day(world.time)
	if world.skipping or c.tier >= 3:
		_finish(world, defs, c)
	return true


## 0.88: why `m` would send someone today: reason() once its household's wants are read (`want_of`,
## kept on `m` as "want").
static func _why(world, defs, m: Dictionary) -> String:
	var why := reason(m)
	if why in ["sell", "buy"]:
		return why
	var w := want_of(world, defs, m)
	if not w.is_empty():
		m["want"] = w
		return String(w.k)
	if why in ["plan", "stone"]:
		m["want"] = {"k": why, "item": String(m.waits), "n": _missing_n(world, defs, String(m.id), String(m.waits))}
	return why


## 0.88: what a household lacks that it can't meet itself, beyond food (reason's): {k, item, n} or
## {}. Fuel (autumn and winter: under FUEL_SHORT of the hearths' want), seed when a field lies bare
## in a sowing season with none for any sowing now, arms (wolves about now or next season: someone carries
## no weapon and none can be had at home). A waiting plan's material is reason's (`waits`).
static func want_of(world, defs, m: Dictionary) -> Dictionary:
	var pid := String(m.id)
	var area: Rect2i = Places.area(world, pid)
	var P = Lazy.l(PRIORITIES)
	var season := Clock.season(world.time, defs.config.calendar)
	var stacks: Array = Places.stock(world, defs, area)
	if season in ["autumn", "winter"]:
		var f := _fuel(world, defs, area, stacks)
		if float(f.want) > 0.0 and float(f.have) < float(f.want) * FUEL_SHORT:
			return {"k": "fuel", "item": FUEL_ITEM, "n": ceili(float(f.want) - float(f.have))}
	var seed := _seed_want(world, defs, area, stacks)
	if seed != "":
		return {"k": "seed", "item": seed, "n": SEED_KEEP}
	if P._wolf_season(defs, season) or P._wolf_season(defs, P._next_season(defs.config.calendar, season)):
		var Needs = Lazy.l("res://sim/systems/needs.gd")
		var Arms = Lazy.l("res://sim/systems/arms.gd")
		var Trouble = Lazy.l(TROUBLE)
		var n := 0
		for o in Places.members(world, pid):
			if o.kind != "person" or not o.alive or o.id == world.pc or o.ai.has("trader") or not Trouble._grown(world, defs, o):
				continue
			if Needs.carried_weapon(defs, o, "melee").is_empty() and Needs.carried_weapon(defs, o, "ranged").is_empty() \
					and Arms.want(defs, o, stacks, season).is_empty():
				n += 1
		if n > 0:
			return {"k": "arms", "item": "", "n": n}
	var tw := tool_want(world, defs, pid)   # 1.2 (tools_wear; the plan: "so smiths always have buyers"): a tool its work wants that none of it can make
	if tw != "":
		return {"k": "tool", "item": tw, "n": 1}
	if season in ["autumn", "winter"] or Places.members(world, pid).any(func(m): return m.alive and (not m.conditions.is_empty() or not m.injuries.is_empty())):   # (1.7, medicine_for_sale: or somebody ill or hurt now)   # 0.89 (systems/remedies.gd): nobody at home to brew, and short of the doses kept for winter
		var rn: int = Lazy.l(REMEDIES).winter_short(world, defs, pid, stacks)
		if rn > 0:
			return {"k": "remedy", "item": "", "n": rn}
	return Lazy.l(WISHES).to_buy(world, defs, pid)   # 1.6 (hangings_wanted, dye_for_esteem, varied_table): and last, what its people would like


const FUEL_ITEM := "firewood"


## 1.2 (tools_wear): the tool `pid`'s household should buy, or "": the first of its tool wants
## (Tools.wants: one it lacks, or better than its best) with a tool better than what it has that
## nobody of it could make at home (Selling.makes_it: an iron one, for a village without a forge),
## the plainest such. A stone tool any household makes for itself is never bought.
static func tool_want(world, defs, pid: String) -> String:
	var folk: Array = Places.members(world, pid)
	if folk.is_empty():
		return ""
	var Selling = Lazy.l("res://sim/systems/selling.gd")
	for x in Lazy.l("res://sim/systems/tools.gd").wants(world, defs, pid, folk):
		var fam: Dictionary = x.fam
		var than := float(x.get("best", INF))
		var pick := ""
		var pm := -1.0
		for k in fam.order:
			var m := float(fam.items[k])
			if m >= than or Selling.makes_it(world, defs, pid, folk, String(k)):
				continue
			if m > pm:
				pm = m
				pick = String(k)
		if pick != "" and Lazy.l("res://sim/systems/knowledge.gd").makers(defs, pick).size() > 0:
			return pick
	return ""


## The home's fuel as Priorities weighs it: {have (logs in store and held in the hearths), want (the
## hearths' and lamps' standing few days and the season's share of a winter's burning)}.
static func _fuel(world, defs, area: Rect2i, stacks: Array) -> Dictionary:
	var P = Lazy.l(PRIORITIES)
	var cal: Dictionary = defs.config.calendar
	var burn: float = P.burn_per_day(world, defs, area) + Places.lamps_burn_per_day(world, defs, area)
	return {"have": float(P.fuel_in(defs, stacks)) + P.held_in_hearths(world, defs, area), "want": burn * float(P.fire_days(P.winter_share(world.time, cal), cal))}


## A field at home lying bare in a sowing season, and no seed for any sowing in season: the seed of
## the first such sowing ("" when the fields are sown or seed is to hand).
static func _seed_want(world, defs, area: Rect2i, stacks: Array) -> String:
	var F = Lazy.l("res://sim/systems/farming.gd")
	var bare := false
	for f in F.fields_in(world, defs, area):
		if F.crop_of(f).is_empty():
			bare = true
			break
	if not bare:
		return ""
	var first := ""
	for pid in F.sow_processes(defs):
		var d: Dictionary = defs.get_def("processes", pid)
		if not F.in_season(world, defs, pid) or int(defs.get_def("crops", String(d.plants)).get("max_fields", 0)) > 0:
			continue
		var has := true
		for inp in d.inputs:
			if Inventory.count(stacks, String(inp.item)) < int(inp.qty):
				has = false
		if has:
			return ""
		if first == "" and not d.inputs.is_empty():
			first = String(d.inputs[0].item)
	return first


## How many of `item` the plans waiting at `pid` still lack (at least 1).
static func _missing_n(world, defs, pid: String, item: String) -> int:
	var B = Lazy.l("res://sim/systems/building.gd")
	var area := Places.area(world, pid)
	var n := 0
	for pl in world.plans:
		if pl.has("waits") and B.of_home(world, pl, area):
			n += int(B.missing(defs, pl).get(item, 0))
	return maxi(1, n)


## Whether `item` is what a round's `want` is after (any fuel for fuel, any weapon for arms).
static func wants_item(defs, want: Dictionary, item: String) -> bool:
	match String(want.get("k", "")):
		"fuel":
			return float(defs.get_def("items", item).get("properties", NONE).get("fuel", 0.0)) > 0.0
		"arms":
			return defs.get_def("items", item).has("weapon")
		"remedy":   # 0.89
			return defs.get_def("items", item).has("remedy")
		"seed", "plan", "stone", "tool":
			return item == String(want.get("item", ""))
		"wish":
			return Lazy.l(WISHES).is_wished(defs, String(want.get("item", "")), item, want.get("had", NONE))
	return false


## 0.88: each candidate's `spare` of what `want` is after, by its own measure: fuel beyond its own
## fuel want; seed beyond SEED_KEEP; weapons in store beyond one a head; half a material (the
## caravan's packing rule). Food ("buy") is read off days and keep in `target`.
static func _spares(world, defs, ms: Array, why: String, want: Dictionary) -> void:
	if not why in WANTS or why == "buy":
		return
	for o in ms:
		o["spare"] = spare_of(world, defs, String(o.id), want)


static func spare_of(world, defs, pid: String, want: Dictionary) -> float:
	var area := Places.area(world, pid)
	var item := String(want.get("item", ""))
	match String(want.get("k", "")):
		"fuel":
			var f := _fuel(world, defs, area, Places.stock(world, defs, area))
			return maxf(0.0, float(f.have) - float(f.want))
		"seed":
			return float(maxi(0, Places.count_at(world, defs, area, item) - SEED_KEEP))
		"arms":
			var n := 0
			for st in Places.stock(world, defs, area):
				if defs.get_def("items", String(st.item)).has("weapon"):
					n += int(st.qty)
			return float(maxi(0, n - Places.members(world, pid).size()))
		"plan", "stone":
			return float(Places.count_at(world, defs, area, item) / 2)
		"tool":   # 1.2: beyond the one a head the household keeps (Selling.waiting: a smith's goods made to sell)
			return float(Lazy.l("res://sim/systems/selling.gd").waiting(world, defs, area, item, Places.members(world, pid).size()))
		"wish":   # 1.6
			return float(Lazy.l(WISHES).spare_of(world, defs, pid, want))
		"remedy":   # 0.89: beyond what a household keeps (a brewer's shelf, or the winter's doses)
			return float(maxi(0, Lazy.l(REMEDIES).doses_in(defs, Places.stock(world, defs, area)) - Lazy.l(REMEDIES).WINTER_DOSES))
	return 0.0


## Whether a round from market `m` could call at the player's home: a map place they live in, in reach.
static func _calls_home(world, m: Dictionary) -> bool:
	var pc = world.pc_entity()
	if pc == null or not pc.alive:
		return false
	var home := Places.home_id(world, pc)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home) or Lazy.l(RAIDS).store_in(world, Places.area(world, home)) == null:
		return false
	return Ways.between(world, home, String(m.id)) <= REACH


## 1.5: `m` given `away`: {market id: how far, by the way there is}, for `target`.
static func aways(world, m: Dictionary, ms: Array) -> void:
	var out := {}
	for o in ms:
		if String(o.id) != String(m.id) and world.place_ids.has(String(o.id)) and world.place_ids.has(String(m.id)):
			out[String(o.id)] = Ways.between(world, String(m.id), String(o.id))
	m["away"] = out
	m["shown"] = Lazy.l("res://sim/systems/cartography.gd").shown(world, world._defs, String(m.id)).get("places", NONE)   # 1.7


## The day's chance for a village, 0..1: a hash of its id, the day and what for (no draw on
## world.rng: a world runs as it did until a round sets out and deals). 1.3.2 (market_day_draws): the
## three are hashed as a list, which mixes them. As one text ("id|day|what") the last letters only
## added to the hash: a village's roll crept up by 0.11 a day, and `what` 1 and 2 were the same roll.
static func _roll(pid: String, day: int, what: int) -> float:
	return float(posmod(hash([pid, day, what]), 1000003)) / 1000003.0


## Why a village would send someone: "sell", "buy", "goods", "plan"/"stone" or "" (none). 0.88: "buy"
## under the season's target as well as SHORT_DAYS; the household's other wants ("fuel", "seed",
## "arms") are read by `_why` (want_of) when a village rolls, and set on `m` as "want".
## 0.97: short of food, but the land round them still gives it and they aren't very short: they gather
## and hunt rather than send for it (a village sells nothing of its own for food it could find).
static func foraging(m: Dictionary) -> bool:
	return float(m.get("forage", 0.0)) >= FORAGE_GOOD and float(m.days) >= FORAGE_SHORT_DAYS


## 1.6 (winter_food_by_trade): under the food its season wants, and the land gives none.
static func none_to_gather(m: Dictionary) -> bool:
	return m.has("forage") and float(m.forage) <= 0.0


static func reason(m: Dictionary) -> String:
	if bool(m.get("wares", false)):
		return "buy"   # 1.2: made to sell, and enough of it waiting: out to whoever pays most food for it (before "sell": found by the census, a fed village's wares waited for a neighbour short of food)
	if float(m.days) > SELL_DAYS or bool(m.get("hoard", false)):
		return "sell"
	if float(m.days) < maxf(SHORT_DAYS, float(m.get("target", 0.0))) and not foraging(m):
		return "buy"   # (with coin, or with goods to barter: packing finds which, and nothing to take is no round)
	var w: Dictionary = m.get("want", NONE)
	if not w.is_empty():
		return String(w.k)
	if bool(m.get("stone_short", false)):
		return "stone"   # 0.86: a plan waits on stone none at home can get (the carrier values it by the plan: Pricing)
	if String(m.get("waits", "")) != "":
		return "plan"   # 0.88: ...or on anything else none at home holds
	return trade_reason(m)


## Why a village would send someone for trade alone, its lacks aside: "sell", "goods" (coin to spend),
## or "".
static func trade_reason(m: Dictionary) -> String:
	if float(m.days) > SELL_DAYS or bool(m.get("hoard", false)):
		return "sell"
	return "goods" if int(m.coin) >= 2 * PURSE else ""


## Where to: the best other market within REACH for `why`, else "". 0.88: a lack goes to whoever has
## it spare by their own measure (`spare`, filled by `_spares`; food: days beyond their `keep`).
static func target(m: Dictionary, why: String, ms: Array) -> String:
	var best := ""
	var bs := 0.0
	var reach := FAR_REACH if why == "tool" or (why == "buy" and m.get("wares", false)) else REACH   # 1.2 (found by the census: a smiths' village with one small neighbour in reach)
	for o in ms:
		if o.id == m.id or o.get("lone", false):
			continue
		var d: float = m.away[String(o.id)] if m.get("away", NONE).has(String(o.id)) else (o.mid as Vector2).distance_to(m.mid)   # 1.5: by the way there is (aways)
		if d > reach and not (d <= FAR_REACH and m.get("shown", NONE).has(String(o.id))):
			continue   # (1.7, tower_maps_used: further, to a village on their watchtower's maps; the way still counts against it below)
		var s := 0.0
		match why:
			"sell":   # to the short, likelier those who can pay
				s = clampf((SELL_DAYS - float(o.days)) / SELL_DAYS, 0.0, 1.0) + minf(float(o.coin), 30.0) / 60.0
			"buy":    # to food to spare (0.88: beyond what they keep for the season)
				var spare: float = float(o.days) - float(o.get("keep", SHORT_DAYS + KEEP_OVER))
				s = clampf(spare / SELL_DAYS, 0.0, 1.5) if spare >= SPARE_LEAST else 0.0
				if s > 0.0 and o.has("pays") and float(m.get("short_nut", 0.0)) > 0.0:   # 1.2 (village_caravans): the food it would pay for what we carry, against what we lack
					s = clampf(float(o.pays) / float(m.short_nut), 0.0, 1.5)
			"goods":  # to the unlike: a fuller larder than ours, or one with coin to buy ours
				s = absf(float(o.days) - float(m.days)) / SELL_DAYS + minf(float(o.coin), 30.0) / 60.0
				if m.has("glut"):   # 1.5 (cascading_trade): to whoever lacks what this one has over
					s = clampf(float(o.get("takes", 0.0)) / GLUT_FULL, 0.0, 1.5) + 0.2 * s if float(o.get("takes", 0.0)) > 0.0 else 0.0
			"fuel", "seed", "arms", "plan", "stone", "remedy", "tool", "wish":   # 0.86 stone, 0.88 any lack (0.89: remedies; 1.2: a tool): to it in store, the more the likelier
				var sp := float(o.get("spare", o.get("stone", 0) if why == "stone" else 0))
				var need := float(m.get("want", NONE).get("n", 0))
				if need <= 0.0:
					need = STONE_ENOUGH if why == "stone" else 1.0
				s = minf(sp, need) / need
		s *= float(o.get("pull", 1.0))   # 1.3: markets on their day, and partners, first
		s /= 1.0 + d / reach
		if s > bs + 1e-9:
			bs = s
			best = String(o.id)
	return best

## 1.2 (village_caravans; INDUSTRIAL_120_PLAN piece 12: "A village short of food with goods to spare
## sends its own caravan to whoever would pay it the most food"): on a day `m` would go to buy food,
## each market in `ms` is given `pays`: the food (nutrition) it would part with for what `m` can spare,
## as the caravan packs it (Trip.load_goods' measure: half a material, gear beyond one a head, half
## the coin; never food, fuel, seed, or water), its GOODS_LOOKED most worth at home, each at that
## market's own worth (its first member's Trade.value) turned into its commonest food at its worth
## (Selling.food_price), no more than its food beyond its keep. `m` gets `short_nut`: the food it lacks
## to its target. `target` then weighs "buy" by pays / short_nut. A few Trade.value calls a market, on
## a buying village's roll day only.
const GOODS_LOOKED := 6


## What `pid`, a home of `heads`, has beyond its own use, food and fuel aside, as the caravan packs it (half of
## a material, gear beyond one a head): [[worth at large x n, item, n]], the GOODS_LOOKED most worth first.
## `counts` is filled with all it has.
static func spare_goods(world, defs, pid: String, heads: int, counts := {}) -> Array:
	var Trade = Lazy.l(TRADE)
	for st in Places.stock(world, defs, Places.area(world, pid)):
		counts[String(st.item)] = int(counts.get(String(st.item), 0)) + int(st.qty)
	var goods := []
	for item in counts:
		var d: Dictionary = defs.get_def("items", String(item))
		var props: Dictionary = d.get("properties", NONE)
		var tags: Array = d.get("tags", [])
		if float(d.get("carry_mult", 1.0)) > 1.0 or "seed" in tags or String(item).ends_with("_seed") or float(props.get("fuel", 0.0)) > 0.0 \
				or float(props.get("nutrition", 0.0)) > 0.0 or float(props.get("hydration", 0.0)) > 0.0:
			continue
		var have: int = int(counts[item])
		var n: int = have - maxi(1, heads) if Trade.is_kept_thing(defs, String(item)) else have / 2
		if n > 0:
			goods.append([Trade.base_worth(defs, String(item)) * n, String(item), n])
	goods.sort_custom(func(a, b): return float(a[0]) > float(b[0]) or (float(a[0]) == float(b[0]) and String(a[1]) < String(b[1])))
	return goods.slice(0, GOODS_LOOKED)


## 1.5 (cascading_trade; the designer: "If I walk up the road and sell the next village more iron tools they
## need, they should be trading their surplus to the next village for what they DO need, and so on"; measured:
## a village that lacked nothing and had no coin sat on a pile of tools while the next had none): what `m` has
## to spare, against what each market in `ms` in reach would give for it over what it is worth here. Each
## gets `takes`; true when one is worth the walk (GLUT_LEAST). GLUT_LOT of a thing count: the tenth is worth
## little anywhere. Read on a village's roll day only, and only when no lack sends it.
## Driven by: what the other village lacks (Trade.value is its need), and what this one could have for it.
## Over-optimised: a village that sells all it can spare has nothing by it when its own wear out.
const GLUT_LOT := 3
const GLUT_LEAST := 12.0      # worth gained, in coin's worth: a tool the next village has none of
const GLUT_FULL := 60.0

static func glut(world, defs, m: Dictionary, ms: Array) -> bool:
	var pid := String(m.id)
	var here: Array = Places.members(world, pid)
	var goods := spare_goods(world, defs, pid, int(m.n))
	if here.is_empty() or goods.is_empty():
		return false
	var Trade = Lazy.l(TRADE)
	var home := goods.map(func(g): return float(Trade.value(world, defs, here[0], String(g[1]))))
	var best := 0.0
	for o in ms:
		o.erase("takes")
		if String(o.id) == pid or o.get("lone", false) or o.get("pc", false):
			continue
		var d: float = m.away[String(o.id)] if m.get("away", NONE).has(String(o.id)) else (o.mid as Vector2).distance_to(m.mid)
		var folk: Array = Places.members(world, String(o.id)) if d <= REACH or (d <= FAR_REACH and m.get("shown", NONE).has(String(o.id))) else []
		if folk.is_empty():
			continue
		var t := 0.0
		for i in goods.size():
			t += mini(GLUT_LOT, int(goods[i][2])) * maxf(0.0, float(Trade.value(world, defs, folk[0], String(goods[i][1]))) - float(home[i]))
		o["takes"] = t
		best = maxf(best, t)
	m["glut"] = true
	return best >= GLUT_LEAST


## 1.2 (sell_to_eat): whether the craft `pid` makes to sell (its place's `ai.sell.p`, Selling) has piled
## up to the most it makes ahead (Selling.STOCK_MOST) in its stores.
static func _wares_piled(world, defs, pid: String, area: Rect2i) -> bool:
	var item := wares_item(world, defs, pid)
	if item == "":
		return false
	var Selling = Lazy.l("res://sim/systems/selling.gd")
	return Selling.waiting(world, defs, area, item, Places.members(world, pid).size()) >= int(Selling.STOCK_MOST)


## 1.2: what `pid` makes to sell (its place's `ai.sell.p`'s first output), or "".
static func wares_item(world, defs, pid: String) -> String:
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	if pe == null or not pe.ai.has("sell"):
		return ""
	var p := String(pe.ai.sell.get("p", ""))
	if p == "" or not defs.has("processes", p) or defs.get_def("processes", p).get("outputs", []).is_empty():
		return ""
	return String(defs.get_def("processes", p).outputs[0].item)

static func pays(world, defs, m: Dictionary, ms: Array) -> void:
	var pid := String(m.id)
	var per: float = Lazy.l(RAIDS).per_day_food(defs)
	m["short_nut"] = maxf(1.0, maxf(SHORT_DAYS, float(m.get("target", 0.0))) - float(m.days)) * float(m.n) * per
	var Trade = Lazy.l(TRADE)
	var counts := {}   # (item -> how many it has)
	var goods := spare_goods(world, defs, pid, int(m.n), counts)
	var coin := _coin(defs)
	if coin != "" and int(counts.get(coin, 0)) / 2 > 0 and not goods.any(func(g): return String(g[1]) == coin):
		goods.append([0.0, coin, int(counts[coin]) / 2])   # (the purse always goes: half the coin)
	var Selling = Lazy.l("res://sim/systems/selling.gd")
	for o in ms:
		if String(o.id) == pid or o.get("pc", false):
			continue
		var folk: Array = Places.members(world, String(o.id))
		if folk.is_empty():
			continue
		var fp: float = Selling.food_price(world, defs, String(o.id), folk[0])
		if fp <= 0.0:
			o["pays"] = 0.0
			continue
		var w := 0.0
		for g in goods:
			w += float(Trade.value(world, defs, folk[0], String(g[1]))) * int(g[2])
		var spare: float = maxf(0.0, float(o.days) - float(o.get("keep", SHORT_DAYS + KEEP_OVER))) * float(o.n) * per
		o["pays"] = minf(w / fp, spare)
		if m.get("wares", false):   # 1.2: wares go to whoever pays most for them, not to the nearest that pays a little (found by the census: every round to one small village with little to spare)
			m["short_nut"] = maxf(float(m.short_nut), float(o.pays))


## Who of `pid` carries its round: grown, able, home and free; not the head while another can; the
## best at Social first (ties by id). Null if nobody.
static func carrier(world, defs, pid: String):
	var head = Lazy.l(PACTS).head_of(world, defs, pid)
	var best = null
	var bk := -INF
	for m in Places.members(world, pid):
		if not able(world, defs, m):
			continue
		if m.tier == 1 and not Places.area(world, pid).grow(Lazy.l(TRIP).LOAD_NEAR).has_point(m.pos):
			continue   # (in the player's sight: one at home packs; one out at work isn't fetched)
		var k := float(m.skills.get("social", 0.0)) - (100.0 if m == head else 0.0) + float(Lazy.l(RICHES).keen(defs, m))   # (1.6: whoever longs to be rich first)
		if best == null or k > bk:
			best = m
			bk = k
	return best


## Whether `m` could carry a round now (wherever they stand): a living grown person, not the player,
## not in a break, a fight or bed, and on no errand of their own.
static func able(world, defs, m) -> bool:
	if m == null or m.kind != "person" or not m.alive or m.id == world.pc or m.in_break or m.hostile or m.pos == null or not m.combat.is_empty():
		return false
	if BUSY.any(func(k): return m.ai.has(k)) or not Lazy.l(TROUBLE)._grown(world, defs, m):
		return false
	return not Lazy.l("res://sim/systems/disease.gd").bedridden(defs, m)


# --- the round -----------------------------------------------------------------------------------

## Packs and sets out (false when there was nothing to take: no round). 0.88: `goods` given (an asked
## round from the player's village: what the player agreed to), those are packed from the stores
## instead of the caravan's packing; `want` (a lack: {k, item, n}) rides on the round, so the carrier
## values the thing wanted by it (Pricing's "round" shortfall) and the place dealt with may part with it.
static func _set_out(world, defs, c, from: String, to: String, why: String, goods_in: Dictionary = NONE, want: Dictionary = NONE, beast = null) -> bool:   # (1.5: `beast`, the animal driven to market)
	if why == "buy":
		Lazy.l("res://sim/systems/clothes.gd").wake(world, defs, c, true)   # 1.6 (winter_food_by_trade): the warmest home has, for the road
	var kit := {}
	for sk in c.inventory:
		kit[String(sk.item)] = int(kit.get(String(sk.item), 0)) + int(sk.qty)
	var at: Vector2i = c.pos
	var home := Places.area(world, from)
	if c.tier >= 2 and not home.grow(Lazy.l(TRIP).LOAD_NEAR).has_point(c.pos):
		var p := Places.free_beside(world, home, home.get_center())   # (away from the eyes, their day starts at home)
		if p.x >= 0:
			c.pos = p
	var goods: Dictionary
	var wares := ""
	var spot := _deal_spot(world, defs, to, c.pos)
	var haul: Dictionary = Haul.take(world, defs, c, from, to, spot) if why != Merc.CARRY and beast == null else NONE   # 1.5
	var hold: Dictionary = Haul.Cart.open(world, defs, c, haul.cart) if not haul.is_empty() else NONE
	if goods_in.is_empty():
		var first := {}
		if why == "buy":   # 1.2 (sell_to_eat): what was made to sell goes first, and is the last put back (found by the census: the heaviest lot was put back first, so a pile of axes never left home)
			wares = wares_item(world, defs, from)
			var n: int = Lazy.l("res://sim/systems/selling.gd").waiting(world, defs, home, wares, Places.members(world, from).size()) if wares != "" else 0
			n = mini(n, Inventory.room_for(defs, c, wares)) if n > 0 else 0
			if n > 0:
				var got: int = Places.fetch_at(world, defs, home, wares, n, c.inventory)
				if got > 0:
					first[wares] = got
		Lazy.l(TRIP).load_goods(world, defs, c)
		goods = c.ai.get("trip_goods", {})
		c.ai.erase("trip_goods")
		for item in first:
			goods[item] = int(goods.get(item, 0)) + int(first[item])
	else:
		goods = _pack(world, defs, c, from, goods_in)
	_lighten(world, defs, c, goods, from, wares, to, why)
	if not haul.is_empty():
		Haul.shut(world, defs, c, hold)
		_lighten(world, defs, c, goods, from, wares, to, why)   # (what the hold had no place for)
	if goods.is_empty() and beast == null:
		c.pos = at
		return false
	c.ai["round"] = {"from": from, "to": to, "x": spot.x, "y": spot.y, "stage": "out", "kit": kit, "why": why,
			"until": world.time + DEADLINE, "set": world.time}
	if not haul.is_empty():
		Haul.begin(world, c.ai.round, haul)
	if not want.is_empty():
		c.ai.round["want"] = {"k": String(want.get("k", why)), "item": String(want.get("item", "")), "n": int(want.get("n", 1))}
		if want.has("had"):   # 1.6 (varied_table): the foods they have already
			c.ai.round.want["had"] = want.had
	elif goods_in.is_empty() and why != Merc.CARRY:   # 1.6: out to trade, they look out for what home would like
		var wish: Dictionary = Lazy.l(WISHES).to_buy(world, defs, from)
		if not wish.is_empty():
			c.ai.round["want"] = wish
	if not goods_in.is_empty():
		c.ai.round["asked"] = 1
	var data := {"from": from, "to": to, "why": why, "items": goods}
	if not want.is_empty() and String(want.get("item", "")) != "":
		data["item"] = String(want.item)
	if not goods_in.is_empty():
		data["asked"] = 1
	if not haul.is_empty():
		data["cart"] = 1
	if beast != null:
		c.ai.round["drove"] = int(beast.id)
		data["drove"] = String(beast.animal)
	var guards: int = Lazy.l(ESCORT).hire(world, defs, c, from, to, goods)
	if guards > 0:
		data["guards"] = guards
	world.record("round_set", [c.id], data, not goods_in.is_empty())
	if guards == 0:
		Lazy.l(WAYLAY).sent(world, from, to, Lazy.l(WAYLAY).worth_of(defs, goods) + (Lazy.l("res://sim/systems/rustle.gd").value(defs, [beast]) if beast != null else 0.0))   # 1.6: a road loads go down
	return true


## 0.88: the goods the player agreed to, from the stores at home into the carrier's pack (the
## household's cart first, if one stands there and they carry none), as many of each as are still
## there and they have room for. {item: n packed}.
static func _pack(world, defs, c, from: String, goods_in: Dictionary) -> Dictionary:
	var area := Places.area(world, from)
	if defs.has("items", "handcart") and not Inventory.extra.has(int(c.id)) and Inventory.count(c.inventory, "handcart") == 0 and Places.count_at(world, defs, area, "handcart") > 0:
		Places.fetch_at(world, defs, area, "handcart", 1, c.inventory)
	var out := {}
	var keys := goods_in.keys()
	keys.sort()
	for item in keys:
		var n: int = mini(int(goods_in[item]), Inventory.room_for(defs, c, String(item)))
		if n <= 0:
			continue
		var got: int = Places.fetch_at(world, defs, area, String(item), n, c.inventory)
		if got > 0:
			out[String(item)] = got
	return out


# --- 0.88: the player's village asks ------------------------------------------------------------

static func owns(kind: String) -> bool:
	return kind == KIND


## Once a day (live, `_day`): the player's village, on a day it would send a round of its own (the
## same roll and rest as any village's), has one of its villagers ask the player instead, when it
## lacks something (food under its season's target, fuel, seed, arms, a plan's material) a neighbour
## in reach has to spare. Never while another petition waits, nor with one of its rounds out.
## 1.3 (trade_errand_to_head; the designer: "Ottrek came asking me to go trade poles for food - I'm
## not the village head, he should be asking them"): the one asked is whoever decides for the village
## (Pacts.head_of: its head, or the one standing in). The player is asked, by the petition, only when
## that is the player (a village of the player alone is headed by them). Another head is asked off
## the screen and says yes by the honour chance (their regard for the one asking: Social.honour_chance,
## the asks' rule), rolled as the rest of the rounds are (`_roll`, no world.rng): yes, and the one who
## asked goes with the goods named, as a yes from the player sends them (`asked`, through the same
## `_set_out`); no, and nothing moves. Either way the rest begins (`round_at`), and the news says so
## (`round_asked_head`). A head who would carry it themselves (nobody else able) just goes. Returns
## true when someone was asked. Driven by: the village's lack (the round's wants, as before); this
## changes only who is asked.
static func ask_home(world, defs, ms: Array, hm: Dictionary, today: int) -> bool:
	var P = Lazy.l("res://sim/systems/petitions.gd")
	var pid := String(hm.id)
	var pe = world.entities.get(int(world.place_ids[pid]))
	if pe == null:
		return false
	var head = Lazy.l(PACTS).head_of(world, defs, pid)
	var to_pc: bool = head == null or int(head.id) == world.pc
	if to_pc and not P.pending(world).is_empty():
		return false
	if today - int(pe.ai.get("round_at", -REST_DAYS)) < REST_DAYS:
		return false
	var trip: Dictionary = SettingOut.this_morning(world, defs, pe, hm, ms, hm, today, [1])   # 1.6 (ordinary_day_trade): weighed as any village weighs it
	if not String(trip.get("why", "")) in WANTS:
		return false
	var why := _why(world, defs, hm)
	if why != String(trip.why):
		return false
	var want: Dictionary = hm.get("want", NONE)
	var to := _to_meet(world, defs, hm, why, ms)
	if to == "":
		return false
	var c = carrier(world, defs, pid)
	if c == null:
		return false
	var goods := _ask_goods(world, defs, c, pid, to)
	if goods.is_empty():
		return false
	pe.ai["round_at"] = today   # (asked: the rest runs from here, yes or no)
	if not to_pc:
		return _head_answers(world, defs, head, c, pid, to, why, want, goods, today)
	return P.arrive(world, defs, {"kind": KIND, "from": c.id, "nm": c.name, "place": pid, "to": to, "why": why,
			"item": String(want.get("item", "")), "n": int(want.get("n", 0)), "goods": goods, "hours": ASK_HOURS, "need": why})


## 1.3 (trade_errand_to_head): the head of the player's village (not the player) asked by `c` to go
## and trade: yes by the honour chance of their regard for `c` (a hash roll: `_roll` what 3), always
## when `c` is the head; yes, and `c` sets out with `goods` from the stores. Recorded as
## `round_asked_head` {from, to, why, item, yes} (who: [c, head]) unless the head goes themselves.
static func _head_answers(world, defs, head, c, pid: String, to: String, why: String, want: Dictionary, goods: Dictionary, today: int) -> bool:
	var yes: bool = c == head or _roll(pid, today, 3) < Social.honour_chance(world, head.id, c.id)
	if c != head:
		world.record("round_asked_head", [c.id, head.id], {"from": pid, "to": to, "why": why, "item": String(want.get("item", "")), "yes": 1 if yes else 0}, false)
	if not yes:
		return true
	var w := {}
	if why != "buy":
		w = {"k": why, "item": String(want.get("item", "")), "n": int(want.get("n", 1))}
	_set_out(world, defs, c, pid, to, why, goods, w)
	return true


## 0.88: what the carrier would take for an asked round: of what home can spare by the caravan's
## rule (Trip.load_goods: food beyond FOOD_KEEP_DAYS a head, gear beyond one a head, half a material,
## never seed, fuel, water or the cart), the GOODS_KINDS things worth most to the neighbour in all (its
## first member's Trade.value, by its needs; only what barter would take, worth TAKE_FLOOR of what it
## is to home or more), as many as fit PACK_SHARE of their back (the household's cart counted if one stands there); and half
## the coin. {item: n}.
static func _ask_goods(world, defs, c, from: String, to: String) -> Dictionary:
	var area := Places.area(world, from)
	var people: Array = Lazy.l(RAIDS).members(world, to)
	if people.is_empty():
		return NONE
	var rep = people[0]
	var Trade = Lazy.l(TRADE)
	var heads: int = maxi(1, Places.members(world, from).size())
	var per: float = Lazy.l(RAIDS).per_day_food(defs)
	var food_spare: float = Places.food_at(world, defs, area) - heads * per * float(Lazy.l(TRIP).FOOD_KEEP_DAYS)
	var coin := _coin(defs)
	var counts := {}
	for st in Places.stock_from(world, defs, area):
		counts[String(st.item)] = int(counts.get(String(st.item), 0)) + int(st.qty)
	var cands := []
	var keys := counts.keys()
	keys.sort()
	for item in keys:
		var d: Dictionary = defs.get_def("items", item)
		var props: Dictionary = d.get("properties", NONE)
		var tags: Array = d.get("tags", [])
		if item == coin or float(d.get("carry_mult", 1.0)) > 1.0 or "seed" in tags or item.ends_with("_seed") or float(props.get("fuel", 0.0)) > 0.0 or item == Lazy.l(FAR).PLAN or item == Lazy.l(FAR).SCROLL \
				or float(props.get("hydration", 0.0)) > 0.0 and float(props.get("nutrition", 0.0)) <= 0.0:   # (nor water: drawn, not carried to market)
			continue
		var have: int = int(counts[item])
		var n := 0
		var nut := float(props.get("nutrition", 0.0))
		if nut > 0.0:
			n = mini(int(maxf(0.0, food_spare) / nut), have / 2)
		elif Trade.is_kept_thing(defs, item):
			n = maxi(0, have - heads)
		else:
			n = have / 2
		if n <= 0:
			continue
		var wt := float(d.get("weight", 0.0))
		var theirs := float(Trade.value(world, defs, rep, item))
		var ours := float(Trade.value(world, defs, c, item))
		if theirs < ours * TAKE_FLOOR:
			continue   # (worth less to them than near what it is to us: barter's rule for a round out for a lack)
		cands.append([item, n, theirs * n, wt])   # (the most worth to them first: what pays for the most of what we lack)
	cands.sort_custom(func(x, y): return float(x[2]) > float(y[2]) or (float(x[2]) == float(y[2]) and String(x[0]) < String(y[0])))
	var mult: float = Inventory.carry_mult(defs, c.inventory)
	if counts.has("handcart") and defs.has("items", "handcart"):
		mult = maxf(mult, float(defs.get_def("items", "handcart").get("carry_mult", 1.0)))
	var room: float = float(defs.config.person.carry_weight) * float(c.attributes.get("strength", 10)) / 10.0 * mult * PACK_SHARE \
			- Inventory.weight(defs, c.inventory) - (float(defs.get_def("items", "handcart").get("weight", 0.0)) if counts.has("handcart") and Inventory.count(c.inventory, "handcart") == 0 else 0.0)
	var out := {}
	for cand in cands.slice(0, GOODS_KINDS):
		var n: int = int(cand[1])
		if float(cand[3]) > 0.0:
			n = mini(n, int(room / float(cand[3])))
		if n <= 0:
			continue
		out[String(cand[0])] = n
		room -= n * float(cand[3])
	if out.is_empty():
		return NONE   # (nothing they'd want: no ask; coin alone is the player's to spend)
	if int(counts.get(coin, 0)) / 2 > 0:
		out[coin] = int(counts[coin]) / 2
	return out


## The petition's answers: send them with the goods named, or not now.
static func options(world, defs, p: Dictionary) -> Array:
	var c = world.entities.get(int(p.get("from", -1)))
	var why := _ask_refusal(world, defs, p, c)
	var to := Places.mid(world, String(p.get("to", "")))
	return [{"id": "send", "label": "Send %s" % (c.name if c != null else "them"), "can": why == "",
			"sub": why if why != "" else "They take it from the stores to %s; whatever they get comes home to the stores." % to},
			{"id": "no", "label": "Not now", "can": true, "sub": "Nothing leaves the stores. They may ask again in a few days, if it's still wanted."}]


## Why an asked round can't go now ("" when it can): the one who asked can't go, or what was named
## has left the stores.
static func _ask_refusal(world, defs, p: Dictionary, c) -> String:
	if c == null or not able(world, defs, c) or Places.home_id(world, c) != String(p.get("place", "")):
		return "%s can't go now." % String(p.get("nm", "They"))
	var area := Places.area(world, String(p.get("place", "")))
	for item in p.get("goods", NONE):
		if Places.count_at(world, defs, area, String(item)) > 0 and String(item) != _coin(defs):
			return ""
	return "What they'd take has gone from the stores."


## 0.88: stale when the lack has passed (food back over its target, the plan no longer waiting...).
static func stale(world, defs, p: Dictionary) -> String:
	var hm := home_market(world, defs)
	if hm.is_empty() or String(hm.id) != String(p.get("place", "")):
		return "It isn't wanted now." if Places.home_id(world, world.pc_entity()) == String(p.get("place", "")) else "You don't live there any more."
	var why := String(p.get("why", ""))
	var r := reason(hm)
	if why == "buy":
		return "" if r == "buy" else ("The land still gives food: they'll gather and hunt first." if foraging(hm) else "There's food enough now.")
	if why in ["plan", "stone"]:
		return "" if String(hm.waits) != "" else "The building isn't waiting on it now."
	var w := want_of(world, defs, hm)
	return "" if String(w.get("k", "")) == why else "It isn't wanted now."


## The player's answer (Petitions.answer, or its lapse: not now).
static func answered(world, defs, p: Dictionary, choice: String) -> void:
	if choice != "send":
		return
	var c = world.entities.get(int(p.get("from", -1)))
	if _ask_refusal(world, defs, p, c) != "":
		return
	var want := {}
	if String(p.get("why", "")) != "buy":
		want = {"k": String(p.why), "item": String(p.get("item", "")), "n": int(p.get("n", 1))}
	_set_out(world, defs, c, String(p.place), String(p.to), String(p.why), p.get("goods", NONE), want)


## The petition in words: "We're short of food. Brida would take 20 poles and 4 wool to Lindenthorpe
## for some."
static func words(world, defs, p: Dictionary) -> String:
	var Trade = Lazy.l(TRADE)
	var why := String(p.get("why", ""))
	var item := String(p.get("item", ""))
	var lack := ""
	var get := "for some"
	match why:
		"buy":
			lack = "We're short of food for the season"
		"fuel":
			lack = "We're short of firewood for the cold"
		"seed":
			lack = "There's a field lying bare and no seed to sow it"
			get = "for %s" % Trade.key_words(defs, item, 2)
		"arms":
			lack = "Wolves are about, and not all of us have anything to fight with"
			get = "for a weapon or two"
		"remedy":
			lack = "Nobody here can brew a remedy, and there are few in the stores"
			get = "for a few remedies"
		"plan", "stone":
			lack = "The building at home waits on %s, and there's none in the stores" % Trade.key_words(defs, item, 2)
		"tool":   # 1.2
			lack = "We could do with a new %s, and nobody here can make one" % Trade.key_words(defs, item, 1)
			get = "for a new %s" % Trade.key_words(defs, item, 1)
		"wish":   # 1.6
			lack = "We'd like %s, and nobody here can make any" % Lazy.l(WISHES).wish_words(defs, item, 2)
			if item == Lazy.l(WISHES).FOOD:
				lack = "We're tired of eating the same things"
			get = "for some"
	return "%s. %s would take %s to %s %s." % [lack, String(p.get("nm", "Someone")), Trade.items_words(defs, p.get("goods", NONE)),
			Places.mid(world, String(p.get("to", ""))), get]


## 0.88: what a round is after, for the screen's words ("food", "firewood", "barley seed",
## "weapons", "stone"); "" for a glut or coin to spend.
static func want_words(defs, why: String, item := "") -> String:
	match why:
		"buy":
			return "food"
		"fuel":
			return "firewood"
		"arms":
			return "weapons"
		"remedy":
			return "remedies"
		"seed", "plan", "stone":
			return Lazy.l(TRADE).key_words(defs, item if item != "" else STONE, 2)
		"tool":   # 1.2
			return Lazy.l(TRADE).key_words(defs, item, 1)
		"wish":   # 1.6
			return Lazy.l(WISHES).wish_words(defs, item)
		"carry":   # 1.3: bought cheap here to sell dear elsewhere
			return "food" if item == Merc.FOOD else (Lazy.l(TRADE).key_words(defs, item, 2) if item != "" else "")
	return ""


## 0.88: the chore board's line on trade for `pid`: one of its rounds out, else what it lacks and
## the neighbour that has it to spare ("" for nothing). On a tap: a market's worth of reads.
static func board_line(world, defs, pid: String) -> String:
	for e in world.living_people():
		if e.ai.has("round") and String(e.ai.round.get("from", "")) == pid:
			var r: Dictionary = e.ai.round
			var w := want_words(defs, String(r.get("why", "")), String(r.get("want", NONE).get("item", "")))
			return "%s is away trading at %s%s." % [e.name, Places.mid(world, String(r.to)), (" for " + w) if w != "" else ""]
	var per: float = Lazy.l(RAIDS).per_day_food(defs)
	var m := _market(world, defs, pid, per)
	if m.is_empty():
		return ""
	var why := _why(world, defs, m)
	if not why in WANTS:
		return ""
	var ms := markets(world, defs).filter(func(o): return String(o.id) != pid)
	var hm := home_market(world, defs)
	if not hm.is_empty() and String(hm.id) != pid:
		ms.append(hm)
	_spares(world, defs, ms, why, m.get("want", NONE))
	aways(world, m, ms)
	var to := target(m, why, ms)
	var w := want_words(defs, why, String(m.get("want", NONE).get("item", "")))
	if to == "":
		return "Short of %s, and no neighbour in reach has any to spare." % w
	return "Short of %s: %s has some to spare." % [w, _cap(Places.mid(world, to))]


static func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s


## Room to bring things home: the pack's goods put back (the heaviest share first) until it weighs
## no more than PACK_SHARE of what they can carry. 1.6: their own kit never crowds out all of it (LEAST_SHARE: a
## heavily dressed carrier put everything back, and the round a hungry village had settled on never left), and a
## road people are robbed on takes from the goods alone, but not from those out to buy food: the hungry risk it.
static func _lighten(world, defs, c, goods: Dictionary, from: String, last := "", to := "", why := "") -> void:
	var carry: float = Inventory.carry_limit(defs, c)
	var own: float = Inventory.weight(defs, c.inventory)
	for item in goods:
		own -= int(goods[item]) * float(defs.get_def("items", String(item)).get("weight", 0.0))
	own = maxf(own, 0.0)
	var load_most := _load_most(carry, own)
	if to != "" and why != "buy":
		load_most *= 1.0 - Lazy.l(WAYLAY).LESS * Lazy.l(WAYLAY).danger(world, from, to)
	var limit: float = own + load_most
	var keys := goods.keys()
	keys.sort_custom(func(x, y): return int(goods[x]) * float(defs.get_def("items", String(x)).get("weight", 0.0)) \
			> int(goods[y]) * float(defs.get_def("items", String(y)).get("weight", 0.0)))
	if last != "" and keys.has(last):   # 1.2: the wares put back last
		keys.erase(last)
		keys.append(last)
	var Pacts = Lazy.l(PACTS)
	for item in keys:
		var over: float = Inventory.weight(defs, c.inventory) - limit
		var wt := float(defs.get_def("items", String(item)).get("weight", 0.0))
		if over <= 0.0:
			break
		if wt <= 0.0:
			continue
		var n := mini(int(goods[item]), int(ceil(over / wt)))
		if why == "buy" and goods.size() == 1 and n == int(goods[item]) and over - (n - 1) * wt <= carry - limit:
			n -= 1   # (1.6: something to pay with, if they can lift it at all)
		if n <= 0:
			break
		var got := Inventory.take(c.inventory, String(item), n)
		if got.is_empty() or int(got.get("qty", 0)) <= 0:
			continue
		Pacts._into_stores(world, defs, from, String(item), got)
		goods[item] = int(goods[item]) - int(got.qty)
		if int(goods[item]) <= 0:
			goods.erase(item)


## The goods, by weight, somebody who can carry `carry` sets out with beside their own kit, `own`.
static func _load_most(carry: float, own: float) -> float:
	return maxf(0.0, maxf(carry * PACK_SHARE - own, (carry - own) * LEAST_SHARE))


## 0.86: where they stand and deal at the village they go to: by its market stall if it has one
## (Buildings.market_spot), else by its fullest store.
static func _deal_spot(world, defs, pid: String, from: Vector2i) -> Vector2i:
	var m: Vector2i = Lazy.l(BUILDINGS).market_spot(world, defs, pid, from)
	return m if m.x >= 0 else _store_spot(world, defs, pid, from)


static func _store_spot(world, defs, pid: String, from: Vector2i) -> Vector2i:
	var area := Places.area(world, pid)
	var st = Places.fullest_store(world, defs, area)
	if st != null:
		var b := Places.beside(world, defs, st, from)
		if b.x >= 0:
			return b
		return Vector2i(int(st.pos[0]), int(st.pos[1]))
	return area.get_center()


## At the other village: deal with its stores, then turn for home. At the player's home: no dealing
## with its stores (they are the player's to trade); they wait STAY_HOURS by the store with their pack
## for the player to trade with (the trade sheet: a villager away from home offers what they carry).
static func _reach(world, defs, e) -> void:
	var o: Dictionary = Haul.open(world, defs, e, e.ai.round)   # 1.5: the oxcart's hold to deal out of
	Lazy.l("res://sim/systems/whereabouts.gd").been(world, [e], String(e.ai.round.to))   # 1.6: they know the way from now on
	_deal_there(world, defs, e)
	Haul.shut(world, defs, e, o)


static func _deal_there(world, defs, e) -> void:
	var r: Dictionary = e.ai.round
	var to := String(r.to)
	var pc = world.pc_entity()
	if pc != null and to == Places.home_id(world, pc):
		if String(r.stage) == "out":
			r.stage = "staying"
			r["leave"] = world.time + STAY_HOURS * Clock.HOUR
			world.record("round_called", [e.id], {"from": String(r.from), "to": to, "name": e.name, "why": String(r.get("why", "")),
					"item": String(r.get("want", NONE).get("item", "")), "road": int(r.get("road", 0)),
					"drove": String(Drove.animal_of(world, e).animal) if Drove.animal_of(world, e) != null else ""}, false)   # 0.88: what they came for; 1.5: or for the good road
			return
		if String(r.stage) == "staying" and world.time < int(r.get("leave", 0)):
			return
		r.stage = "back"   # (the wait over: home, nothing dealt with the player's stores)
		var back := _store_spot(world, defs, String(r.from), e.pos)
		r.x = back.x
		r.y = back.y
		return
	if String(r.stage) == "staying":   # 1.3 (market_day): a stay by a market's stall over: home
		if world.time < int(r.get("leave", 0)):
			return
		r.stage = "back"
		var bk := _store_spot(world, defs, String(r.from), e.pos)
		r.x = bk.x
		r.y = bk.y
		return
	if String(r.get("why", "")) == Merc.CARRY:
		_carry_reach(world, defs, e)
		return
	var coin := _coin(defs)
	var before := Inventory.count(e.inventory, coin)
	var res := {}
	Drove.sell(world, defs, e, to)   # 1.5
	if world.place_ids.has(to) and not Lazy.l(RAIDS).members(world, to).is_empty():
		var Trade = Lazy.l(TRADE)
		Trade.memo = {}
		var keep := -1.0   # 0.88: the place dealt with keeps its season's food target (its `keep`), not the far traders' 30 days
		var allow := {}    # 0.88: and parts with fuel or seed it can spare when that is what the round is after
		var dm := _market(world, defs, to, Lazy.l(RAIDS).per_day_food(defs))
		if not dm.is_empty():
			keep = float(dm.keep)
			allow = _allow(world, defs, to, r.get("want", NONE))
		var only := _only(defs, r)   # 0.88: a round out for a lack brings that home, not whatever else is dear to the carrier
		res = Lazy.l(FAR)._deal_at(world, defs, e.inventory, r.kit, Inventory.carry_limit(defs, e), NONE, to,
				func(item): return Trade.value(world, defs, e, item), e, keep, allow, only)
		var bt := barter(world, defs, e, r.kit, to, keep, allow, only)   # then goods for goods, where coin ran short
		if not bt.is_empty():
			res = res.duplicate(true) if not res.is_empty() else {"sold": {}, "bought": {}}
			for k in ["sold", "bought"]:
				for item in bt[k]:
					res[k][item] = int(res[k].get(item, 0)) + int(bt[k][item])
		Trade.memo = null
	var after := Inventory.count(e.inventory, coin)
	var rep = null
	var people: Array = Lazy.l(RAIDS).members(world, to)
	if not people.is_empty():
		rep = people[0]
	if not res.is_empty():
		if rep != null and rep.id != world.pc:
			Social.shift(world, e.id, rep.id, WARMTH)
			Social.shift(world, rep.id, e.id, WARMTH)
			Lazy.l("res://sim/systems/whereabouts.gd").chatted(world, e, rep)   # 1.6: and each says the way to somewhere
		var dealt := {"from": String(r.from), "to": to,
				"sold": res.get("sold", NONE), "bought": res.get("bought", NONE), "got": maxi(0, after - before), "paid": maxi(0, before - after)}
		var wish: Dictionary = r.get("want", NONE)
		if String(wish.get("k", "")) == "wish" and res.get("bought", NONE).keys().any(func(it): return wants_item(defs, wish, Inventory.key_item(String(it)))):
			dealt["wish"] = String(wish.item)   # 1.6: and what home had been wanting
		world.record("round_dealt", [e.id] + ([rep.id] if rep != null else []), dealt, false)
		if String(r.get("why", "")) == "buy" and not res.get("bought", NONE).is_empty():
			var fe = world.entities.get(int(world.place_ids.get(String(r.from), -1)))
			if fe != null and res.bought.keys().any(func(it): return float(defs.get_def("items", String(it)).get("properties", NONE).get("nutrition", 0.0)) > 0.0):
				fe.ai["fed_at"] = Clock.day(world.time)   # 1.2 (sell_to_eat): its caravan is bringing food home (Moving.ties: it holds its people)
		Merc.dealt(world, defs, String(r.from), to)   # 1.3 (trading_partners)
	_after_dealing(world, defs, e, to)
	if not world.skipping and String(r.stage) == "out" and Merc.is_market_day(world, defs, to) and Lazy.l(BUILDINGS).market(world, defs, to) != null:
		r.stage = "staying"   # 1.3 (market_day): on the day they keep by the stall a while for whoever comes, the player too
		r["leave"] = world.time + Merc.MARKET_STAY_HOURS * Clock.HOUR
		return
	r.stage = "back"
	var spot := _store_spot(world, defs, String(r.from), e.pos)
	r.x = spot.x
	r.y = spot.y


## 1.3: after a round's dealing at `to` (any tier): the prices heard both ways (Merc.heard_at), and
## at a market stall the household's coin collected and what wasn't sold left to sell (Consign).
static func _after_dealing(world, defs, e, to: String) -> void:
	if Merc.off or not world.place_ids.has(to):
		return
	Merc.heard_at(world, defs, e, to)
	var r: Dictionary = e.ai.get("round", NONE)
	Lazy.l(CONSIGN).at_market(world, defs, e, to, r.get("kit", NONE), not String(r.get("why", "")) in WANTS)   # (what a round out to sell couldn't sell is left; a round for a lack takes its goods home)


## 1.3 (carrying_trade): a carry's legs. At the first (`then` still set) the carrier buys the thing it
## carries, valuing it by the price heard at the dear end (x CARRY_SHARE), with coin and then goods,
## and goes on to the second; there it sells all the village will take, valuing it by what it paid,
## and with what it made buys food for home (unless home is full), then turns for home. A first leg
## that bought nothing goes home.
static func _carry_reach(world, defs, e) -> void:
	var r: Dictionary = e.ai.round
	var to := String(r.to)
	var from := String(r.from)
	var item := String(r.get("want", NONE).get("item", ""))
	var Trade = Lazy.l(TRADE)
	var Far = Lazy.l(FAR)
	var coin := _coin(defs)
	var res := {}
	var leg2 := not r.has("then")
	var by_food := item == Merc.FOOD   # (any food, valued by nourishment against the staple heard of)
	var ref_nut: float = maxf(0.01, float(r.get("nut", 100)) / 100.0)
	var nut_of := func(it: String) -> float: return float(defs.get_def("items", Inventory.key_item(it)).get("properties", NONE).get("nutrition", 0.0))
	var is_item := func(it: String) -> bool: return float(nut_of.call(it)) > 0.0 if by_food else Inventory.key_item(it) == item
	if world.place_ids.has(to) and not Lazy.l(RAIDS).members(world, to).is_empty() and item != "":
		Trade.memo = {}
		var dm := _market(world, defs, to, Lazy.l(RAIDS).per_day_food(defs))
		var keep: float = float(dm.keep) if not dm.is_empty() else SHORT_DAYS + KEEP_OVER
		var limit: float = Inventory.carry_limit(defs, e)
		var base: float = float(defs.config.far.trader.margin)
		if not leg2:
			var fetch: float = float(r.get("sell", 0)) / 10.0 * Merc.CARRY_SHARE / Merc.margin(world, defs, String(r.then), base, from)
			var worth := func(it: String) -> float:
				if not bool(is_item.call(it)):
					return float(Trade.value(world, defs, e, it))
				return fetch * float(nut_of.call(it)) / ref_nut if by_food else fetch
			res = Far._deal_at(world, defs, e.inventory, r.kit, limit, NONE, to, worth, null, keep, NONE, is_item, from)
			res = _merged(res, barter(world, defs, e, r.kit, to, keep, NONE, is_item, worth))
			r["cost"] = roundi(float(r.get("buy", 0)) * Merc.margin(world, defs, to, base, from))   # (what it paid a unit, as heard there: what it won't sell under)
		else:
			var cost: float = float(r.get("cost", 0)) / 10.0
			var worth2 := func(it: String) -> float:
				if not bool(is_item.call(it)):
					return float(Trade.value(world, defs, e, it))
				return cost * float(nut_of.call(it)) / ref_nut if by_food else cost
			var none := func(_it: String) -> bool: return false
			res = Far._deal_at(world, defs, e.inventory, r.kit, limit, NONE, to, worth2, null, keep, NONE, none, from, true)   # (what the dear end won't pay well for comes home)
			if by_food:   # a hungry village short of coin pays for food in goods
				var not_food := func(it: String) -> bool: return float(nut_of.call(it)) <= 0.0
				res = _merged(res, barter(world, defs, e, r.kit, to, keep, NONE, not_food, worth2))
			var home_m := _market(world, defs, from, Lazy.l(RAIDS).per_day_food(defs))
			if not by_food and not home_m.is_empty() and float(home_m.days) < SELL_DAYS:   # with what it made, food for home (unless home is full)
				var food := func(it: String) -> bool: return float(defs.get_def("items", Inventory.key_item(it)).get("properties", NONE).get("nutrition", 0.0)) > 0.0
				res = _merged(res, Far._deal_at(world, defs, e.inventory, r.kit, limit, NONE, to, func(it): return Trade.value(world, defs, e, it), e, keep, NONE, food, from))
				res = _merged(res, barter(world, defs, e, r.kit, to, keep, NONE, food, worth2))
		Trade.memo = null
		if not res.is_empty():
			var people: Array = Lazy.l(RAIDS).members(world, to)
			var rep = people[0] if not people.is_empty() else null
			if rep != null and rep.id != world.pc:
				Social.shift(world, e.id, rep.id, WARMTH)
				Social.shift(world, rep.id, e.id, WARMTH)
			world.record("round_dealt", [e.id] + ([rep.id] if rep != null else []), {"from": from, "to": to, "carry": item, "leg": 2 if leg2 else 1,
					"sold": res.get("sold", NONE), "bought": res.get("bought", NONE)}, false)
			Merc.dealt(world, defs, from, to)
			if leg2 and res.get("bought", NONE).keys().any(func(it): return float(defs.get_def("items", Inventory.key_item(String(it))).get("properties", NONE).get("nutrition", 0.0)) > 0.0):
				var fe = world.entities.get(int(world.place_ids.get(from, -1)))
				if fe != null:
					fe.ai["fed_at"] = Clock.day(world.time)
		_after_dealing(world, defs, e, to)
	var carried := 0
	var held := {}
	for st in e.inventory:
		if bool(is_item.call(String(st.item))):
			held[String(st.item)] = int(held.get(String(st.item), 0)) + int(st.qty)
	for it in held:
		carried += maxi(0, int(held[it]) - int(r.kit.get(it, 0)))
	if not leg2 and carried > 0 and world.place_ids.has(String(r.then)):
		r.to = String(r.then)
		r.erase("then")
		var spot2 := _deal_spot(world, defs, String(r.to), e.pos)
		r.x = spot2.x
		r.y = spot2.y
		r.stage = "out"
		return
	r.erase("then")
	r.stage = "back"
	var spot := _store_spot(world, defs, from, e.pos)
	r.x = spot.x
	r.y = spot.y


static func _merged(a: Dictionary, b: Dictionary) -> Dictionary:
	if b.is_empty():
		return a
	var out: Dictionary = a.duplicate(true) if not a.is_empty() else {"sold": {}, "bought": {}}
	for k in ["sold", "bought"]:
		for item in b.get(k, NONE):
			out[k][item] = int(out[k].get(item, 0)) + int(b[k][item])
	return out


## 0.88: what the place dealt with may part with that the caravan's rule never sells (fuel, seed),
## when that is what the round is after: {item: most}, by its own spare (`spare_of`).
static func _allow(world, defs, to: String, want: Dictionary) -> Dictionary:
	var k := String(want.get("k", ""))
	if k == "wish":
		return Lazy.l(WISHES).allowed(world, defs, to, want)
	if not k in ["fuel", "seed", "plan", "stone", "tool"]:
		return NONE
	var most := int(spare_of(world, defs, to, want))
	if most <= 0:
		return NONE
	if k == "tool":
		most = mini(most, maxi(1, int(want.get("n", 1))))   # 1.2: the tool it lacks, one, not the smith's stock (the next break is the next buyer)
	if k == "fuel":
		var out := {}
		for st in Places.stock(world, defs, Places.area(world, to)):
			if wants_item(defs, want, String(st.item)):
				out[String(st.item)] = most
		return out
	return {String(want.get("item", "")): most}


## 0.88: what a round out for a lack buys: food for "buy", the wanted thing for the others; any
## other round anything (an invalid Callable).
static func _only(defs, r: Dictionary) -> Callable:
	var why := String(r.get("why", ""))
	if why == "buy":
		return func(item: String) -> bool: return float(defs.get_def("items", Inventory.key_item(item)).get("properties", NONE).get("nutrition", 0.0)) > 0.0
	var want: Dictionary = r.get("want", NONE)
	if why in WANTS and not want.is_empty():
		return func(item: String) -> bool: return wants_item(defs, want, Inventory.key_item(item))
	return Callable()


## Goods for goods (coin is scarce on a young map: a village with none can still trade): what the
## carrier has beyond their kit that the village values more (`margin` x) against what the village
## can spare (Far._deal_at's rule: food beyond `keep_food_days` a head, half of anything else; never
## fuel, seed, coin, plans or scrolls) that the carrier values near as much as it does or more
## (`TAKE_FLOOR`), each unit at the middle of the two worths; the larger side cut to the smaller. At
## middle prices both gain alike, and it is done only while that gain is `margin` - 1 of the deal. A
## move of items: the ledger untouched. {sold, bought} ({} when nothing moved).
## 1.3 (carrying_trade): `worth_fn`, when valid, is the carrier's worth of a thing (item key -> worth) in
## place of their household's (a carry values what it carries by the price at the other end).
static func barter(world, defs, e, kit: Dictionary, to: String, keep_days := -1.0, allow: Dictionary = NONE, only := Callable(), worth_fn := Callable()) -> Dictionary:
	var Far = Lazy.l(FAR)
	var Pricing = Lazy.l("res://sim/systems/pricing.gd")
	var people: Array = Lazy.l(RAIDS).members(world, to)
	var store = Lazy.l(RAIDS).store_in(world, Places.area(world, to))
	if people.is_empty() or store == null:
		return NONE
	var rep = people[0]
	var home := Places.area(world, to)
	var coin := _coin(defs)
	var margin: float = Merc.margin(world, defs, to, float(defs.config.far.trader.margin), Places.home_id(world, e))   # 1.3: market day, partners
	var no := [coin, Far.PLAN, Far.SCROLL]
	# 0.88: a round out for a lack pays with what is worth near as much to the village as to it
	# (TAKE_FLOOR, as the village's side always could): the gain is in what it takes home
	var give_floor: float = TAKE_FLOOR if only.is_valid() else margin
	var give := []   # [item, n, mid worth a unit]
	var gv := 0.0
	var mine := {}
	for sk in e.inventory:
		mine[String(sk.item)] = true
	var keys := mine.keys()
	keys.sort()
	for item in keys:
		var have: int = mini(LOT_MOST, Inventory.count(e.inventory, item) - int(kit.get(item, 0)))
		if have <= 0 or item in no:
			continue
		if Places.store_for(world, defs, rep, home, item) == null:
			continue
		var vu: Array = Pricing.lot(world, defs, rep, item, have, true, [e.inventory]).units
		var tu: Array = Pricing.lot(world, defs, e, item, have, false, [e.inventory]).units if not worth_fn.is_valid() \
				else Pricing.carried(defs, item, have, [e.inventory], float(worth_fn.call(item)), 0.0)
		var n: int = Far._worth_while(vu, tu, give_floor)
		if n <= 0:
			continue
		var w := _mid(vu, tu, n)
		give.append([item, n, w / n, _gain(vu, tu, n)])
		gv += w
	if give.is_empty():
		return NONE
	var take := []
	var tv := 0.0
	var all: Array = Places.stock_from(world, defs, home, store)
	var per: float = Lazy.l(RAIDS).per_day_food(defs)
	var food_spare: float = Places.food_at(world, defs, home) - people.size() * per * (keep_days if keep_days >= 0.0 else float(defs.config.far.trader.keep_food_days))
	var theirs := {}
	for st in all:
		theirs[String(st.item)] = true
	keys = theirs.keys()
	keys.sort()
	for item in keys:
		if item in no:
			continue
		var d: Dictionary = defs.get_def("items", item)
		var props: Dictionary = d.get("properties", NONE)
		if (float(props.get("fuel", 0.0)) > 0.0 or "seed" in d.get("tags", []) or item.ends_with("_seed")) and not allow.has(item):
			continue
		if only.is_valid() and not bool(only.call(item)):
			continue
		var n: int = Places.count_at(world, defs, home, item)
		var nut := float(props.get("nutrition", 0.0))
		n = mini(n, int(maxf(0.0, food_spare) / nut)) if nut > 0.0 else n / 2
		if allow.has(item):
			n = mini(n, int(allow[item]))
		n = mini(n, LOT_MOST)
		if n <= 0:
			continue
		var tu: Array = Pricing.lot(world, defs, e, item, n, true, [all]).units if not worth_fn.is_valid() \
				else Pricing.carried(defs, item, n, [all], float(worth_fn.call(item)), 0.0)
		var vu: Array = Pricing.lot(world, defs, rep, item, n, false, [all]).units
		n = Far._worth_while(tu, vu, TAKE_FLOOR)   # (what pays for it need not be dear to the carrier: the gain is in what they give)
		if n <= 0:
			continue
		var w := _mid(tu, vu, n)
		take.append([item, n, w / n, _gain(tu, vu, n)])
		tv += w
	if take.is_empty():
		return NONE
	var worth := minf(gv, tv)
	# At the middle prices both sides gain the same: half the sum of (receiver's worth - giver's) over
	# what moves. Worth doing only when that is `margin` - 1 of the deal or more.
	var gain := 0.0
	for g in give:
		gain += float(g[3]) * worth / gv
	for t in take:
		gain += float(t[3]) * worth / tv
	if gain < (margin - 1.0) * worth or gain < GAIN_LEAST:
		return NONE
	# Each side's lots cut in proportion to the smaller side's worth; what the carrier can take home
	# (their back, once what they give is off it) may cut the village's side, and the carrier's then
	# follows it down. Nothing moves unless both sides do.
	var gn := {}
	var room: float = Inventory.carry_limit(defs, e) - Inventory.weight(defs, e.inventory)
	for g in give:
		var n := int(floor(int(g[1]) * worth / gv))
		if n > 0 and Places.store_for(world, defs, rep, home, String(g[0])) != null:
			gn[String(g[0])] = [n, float(g[2])]
			room += n * float(defs.get_def("items", String(g[0])).get("weight", 0.0))
	var tn := {}
	var took := 0.0
	# (light and dear first: the carrier's back is the limit)
	take.sort_custom(func(x, y): return float(x[2]) / maxf(0.01, float(defs.get_def("items", String(x[0])).get("weight", 0.0))) \
			> float(y[2]) / maxf(0.01, float(defs.get_def("items", String(y[0])).get("weight", 0.0))))
	for t in take:
		var n := int(floor(int(t[1]) * worth / tv))
		var wt := float(defs.get_def("items", String(t[0])).get("weight", 0.0))
		if wt > 0.0:
			n = mini(n, int(room / wt))
		if n > 0:
			tn[String(t[0])] = n
			room -= n * wt
			took += n * float(t[2])
	var given := 0.0
	for item in gn:
		given += int(gn[item][0]) * float(gn[item][1])
	if gn.is_empty() or tn.is_empty() or given <= 0.0:
		return NONE
	if given > took:
		for item in gn.keys():
			gn[item][0] = int(floor(int(gn[item][0]) * took / given))
			if int(gn[item][0]) <= 0:
				gn.erase(item)
		if gn.is_empty():
			return NONE
	var out := {"sold": {}, "bought": {}}
	for item in gn:
		# (0.85: room is asked again as each lot goes in: the lot before may have taken the store's
		# last free slot, and then this one stays in the carrier's pack, nothing taken)
		var into = Places.store_for(world, defs, rep, home, item)
		if into == null:
			continue
		var got := Inventory.take(e.inventory, item, int(gn[item][0]))
		if got.is_empty() or int(got.qty) <= 0:
			continue
		Inventory.give(into.storage, item, got)
		out.sold[item] = int(got.qty)
	if out.sold.is_empty():
		return NONE   # (nothing went in: nothing comes out, as when the lots are worked out)
	for item in tn:
		var got: int = Places.fetch_at(world, defs, home, item, int(tn[item]), e.inventory, store)
		if got > 0:
			out.bought[item] = got
	return out


## What the first `n` of a lot gain: the receiver's worth less the giver's.
static func _gain(recv: Array, giver: Array, n: int) -> float:
	var g := 0.0
	for i in mini(n, mini(recv.size(), giver.size())):
		g += float(recv[i]) - float(giver[i])
	return g


## The worth of the first `n` of a lot at the middle of two sides' unit worths.
static func _mid(a: Array, b: Array, n: int) -> float:
	var w := 0.0
	for i in mini(n, mini(a.size(), b.size())):
		w += (float(a[i]) + float(b[i])) / 2.0
	return w


## Home: what they bring into the stores (their own kit kept); the round is over.
static func _home(world, defs, e) -> void:
	var r: Dictionary = e.ai.get("round", NONE)
	var o: Dictionary = Haul.open(world, defs, e, r)
	_unpack(world, defs, e, r)
	Haul.shut(world, defs, e, o)
	Haul.put_up(world, defs, e, r)
	Drove.home(world, defs, e, r)
	Lazy.l(ESCORT).home(world, defs, e, r)   # 1.6: the guards paid


static func _unpack(world, defs, e, r: Dictionary) -> void:
	e.ai.erase("round")
	var from := String(r.get("from", ""))
	var kit: Dictionary = r.get("kit", NONE)
	var brought := {}
	var counts := {}
	for sk in e.inventory:
		counts[String(sk.item)] = int(counts.get(String(sk.item), 0)) + int(sk.qty)
	var keys := counts.keys()
	keys.sort()
	if from == "" or not world.place_ids.has(from) or Places.home_id(world, e) != from:
		from = Places.home_id(world, e)   # (moved away meanwhile: to where they live now)
	if from == "" or Places.is_group_home(from):
		return
	var Pacts = Lazy.l(PACTS)
	for item in keys:
		var n: int = int(counts[item]) - int(kit.get(item, 0))
		if n <= 0:
			continue
		var got := Inventory.take(e.inventory, String(item), n)
		if got.is_empty() or int(got.get("qty", 0)) <= 0:
			continue
		brought[String(item)] = int(got.qty)
		Pacts._into_stores(world, defs, from, String(item), got)
	var data := {"from": from, "to": String(r.get("to", "")), "items": brought}
	if int(r.get("asked", 0)) == 1:
		data["asked"] = 1   # 0.88: a round the player sent: in the history, and toasted
	Lazy.l(WAYLAY).came_home(world, defs, from, String(r.get("to", "")), brought, not r.get("guards", []).is_empty())   # 1.6
	world.record("round_back", [e.id], data, int(r.get("asked", 0)) == 1)
	Merc.tell_home(world, defs, e)   # 1.3: what they heard of prices on the road, told at home


## The rest of a round at once (the day step, a carrier far off, or one past its time).
static func _finish(world, defs, e) -> void:
	if not e.ai.has("round"):
		return
	if not e.alive:
		e.ai.erase("round")   # (1.5: an oxcart of theirs stands where they left it: Haulage.day)
		return
	var legs := 0
	var at := String(e.ai.round.from)
	Lazy.l(ESCORT).gather(world, e)
	if (world.skipping or e.tier >= 3) and String(e.ai.round.stage) == "out":
		Lazy.l("res://sim/systems/imprint.gd").trip(world, defs, e)   # 1.6 (land_shows_kind): the road it wore
	while e.ai.has("round") and String(e.ai.round.stage) == "out" and legs < 3:   # (1.3: a carry has two legs)
		var on := String(e.ai.round.to)
		Lazy.l(WAYLAY).leg(world, defs, e, at, on)   # 1.6: robbed on the way there, they may turn back or fall
		if not e.alive or not e.ai.has("round"):
			e.ai.erase("round")
			return
		if String(e.ai.round.stage) != "out":
			break
		at = on
		_reach(world, defs, e)
		legs += 1
	if legs > 0 and e.ai.has("round"):
		Lazy.l(WAYLAY).leg(world, defs, e, at, String(e.ai.round.from))   # ...or on the way home
		if not e.alive:
			e.ai.erase("round")
			return
	_home(world, defs, e)   # (a wait at the player's home ends here too)
	if e.tier >= 2 and e.pos != null:
		var home := Places.home_area(world, e)
		if home.size != Vector2i.ZERO and not home.grow(Lazy.l(TRIP).LOAD_NEAR).has_point(e.pos):
			var p := Places.free_beside(world, home, home.get_center())
			if p.x >= 0:
				e.pos = p


# --- on the road -------------------------------------------------------------------------------

static func _there(e, r: Dictionary) -> bool:
	return maxi(absi(e.pos.x - int(r.x)), absi(e.pos.y - int(r.y))) <= ARRIVE_NEAR


static func _arrived(world, defs, e) -> void:
	if String(e.ai.round.stage) in ["out", "staying"]:
		_reach(world, defs, e)
	else:
		_home(world, defs, e)


## A wait at the player's home over: turn for home.
static func _done_staying(world, defs, e) -> bool:
	var r: Dictionary = e.ai.round
	if String(r.stage) != "staying":
		return false
	if world.time < int(r.get("leave", 0)):
		return true
	if String(r.to) == Places.home_id(world, world.pc_entity()):
		var hold: Dictionary = Haul.open(world, defs, e, r)   # 1.6 (own_stall_sells): into the oxcart too
		Lazy.l(FAR).at_players_stall(world, defs, e, r.get("kit", NONE), String(r.from))
		Haul.shut(world, defs, e, hold)
	r.stage = "back"
	var spot := _store_spot(world, defs, String(r.from), e.pos)
	r.x = spot.x
	r.y = spot.y
	return false


## AI.choose: someone on a round gets on with it (by day; at night only once rested).
static func option(world, defs, e) -> Dictionary:
	if not e.ai.has("round") or e.in_break or e.id == world.pc:
		return NONE
	if String(e.ai.round.stage) == "staying" and world.time < int(e.ai.round.get("leave", 0)):
		return {"name": "round", "score": STAY_SCORE}
	if Lazy.l(ESCORT).waiting(world, e):
		return NONE   # 1.6: their own day at home, till the guards come
	if Clock.daylight(world.time, defs.config.calendar) <= 0.0 and _tired(defs, e):
		return {"name": "round", "score": 0.3}
	return {"name": "round", "score": SCORE}   # (1.3, neighbour_traders: by night too once rested; at 0.3 a trader who had slept by the player's store woke at three and went to see to home's drying, 176 tiles off)


## Tired enough for the night's sleep (AI's: rest under 85 by night).
static func _tired(defs, e) -> bool:
	var rest: String = Lazy.l(AI)._awake_need(defs)
	return rest != "" and float(e.needs.get(rest, 100.0)) < 85.0


static func act(world, defs, e) -> void:
	var r: Dictionary = e.ai.get("round", NONE)
	if r.is_empty() or e.pos == null:
		return
	if _done_staying(world, defs, e):
		if maxi(absi(e.pos.x - int(r.x)), absi(e.pos.y - int(r.y))) > ARRIVE_NEAR + 2:
			Lazy.l(AI)._walk(world, defs, e, Vector2i(int(r.x), int(r.y)))
		# (they keep their place by the store or the stall: 1.3, neighbour_traders, AI._idle wanders
		# their own home's ground, so a trader waiting 176 tiles from home set off toward it every
		# think and was back by the store only between)
		e.ai["next_think"] = world.time + 20 * 60
		return
	if Haul.foot(world, defs, e) or Drove.foot(world, defs, e):
		return
	if _there(e, r):
		_arrived(world, defs, e)
		return
	var to := Vector2i(int(r.x), int(r.y))
	var spot: Vector2i = Places.free_beside(world, Rect2i(to, Vector2i.ONE), e.pos)
	var kept: bool = Lazy.l(AI).kept_from(world, defs, spot if spot.x >= 0 else to)   # (1.3: kept in for the night or the storm: they wait, they haven't arrived)
	if not Lazy.l(AI)._walk(world, defs, e, spot if spot.x >= 0 else to):
		if not kept:
			_arrived(world, defs, e)   # (no way there: as good as arrived, the round goes on)
		return
	e.ai["next_think"] = world.time + 10 * 60


## Tiers: an hour of the road away from the eyes; there or home on arrival. True while on a round.
static func hour_away(world, defs, e) -> bool:
	if not e.ai.has("round") or e.pos == null:
		return false
	var r: Dictionary = e.ai.round
	if _done_staying(world, defs, e):
		e.t2["activity"] = "visit"
		return true
	if Lazy.l(ESCORT).waiting(world, e):   # 1.6: at home, till the guards come
		e.t2["activity"] = "visit"
		return true
	if e.action != null and e.action.type == "sleep":
		e.action = null
	if Haul.hour(world, defs, e):
		e.t2["activity"] = "travel"
		return true
	var to := Vector2i(int(r.x), int(r.y))
	var Imprint = Lazy.l("res://sim/systems/imprint.gd")
	Imprint.laden = Imprint.feet(world, defs, e)   # 1.6 (land_shows_kind): the way worn by their load
	e.pos = Lazy.l(RAIDS)._toward(world, e.pos, to, maxi(WALK_LEAST, Lazy.l(MOVEMENT).tiles_an_hour(defs, e)), defs)
	Imprint.laden = 1
	e.t2["activity"] = "travel"
	Drove.hour(world, e)
	if _there(e, r):
		_arrived(world, defs, e)
	return true
