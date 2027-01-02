extends RefCounted
## Pricing by need (0.71; playtest: "ECONOMICS OVERHAUL: pricing by need. Food about to spoil
## shouldn't sell well. A well-stocked root cellar pays less per unit as you sell more
## (diminishing). The second copy of the same plan is worth less. Pay more for a food you lack
## (comfort/variety), for stone when you want stone housing, etc. Tie it into existing mechanics.").
##
## Trade.value says what one more of a thing is worth to someone now. A trade moves a lot, so a
## lot is priced unit by unit (`lot`), in the order the units would move, each against the
## household as it would stand by then. One rule wherever a trade is valued: the Trade sheet
## (Trade.appraise: whoever asks, whoever is asked), a far trader's or a caravan's dealings with a
## village (Far._deal_at) and the plan trade (Calligraphy.trader_deal). Each unit is Trade.value x:
##  - stock: the scarcity rule (Trade.scarcity, the glut past `plenty_days` with it) followed
##    through the lot, at the stock that unit would meet; for gear, clothes, tools and kept animals
##    the held rule (Trade.held_mult) at the count it would meet. Coin is coin: always the same;
##  - freshness: what is left of it (Trade.fresh_mult's curve, on that unit's own stack);
##  - rot: food that spoils, past what the household could eat before that stack turns (the
##    household's own glut rule, Priorities.fresh_room, with the hours the stack has left):
##    `rot_floor`. A seller parts cheaply with what would rot on its own shelves; a far trader
##    values food that would turn on the road home at the floor;
##  - plans: Calligraphy.value_to with the copies the household would hold by then;
##  - need (the household's needs and intents, read where they already live): materials for the
##    building it has begun or the house it wants (Priorities `plan`, `beds`), feed its herd
##    is short of for the stretch without grazing (Livestock.feed_pools), a food none of them has
##    eaten lately or holds when their Comfort wants variety (Comfort.variety): x(1 + need[kind] x
##    how short) on the units that make up the shortfall, and on every unit parted with while short.
## Each unit carries its strongest reason; a lot's strongest over all its units is said in a few
## plain words on the Trade sheet (`WORDS`). Pure reads: nothing is stored, no draw is made.

const Lazy := preload("res://sim/core/lazy.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")

const NONE := {}
const SAID_FROM := 0.1      # a reason moves the price by at least this share (as a log) to be said
const TURN_BELOW := 0.5     # freshness below which it is "on the turn"
const SHORT_AT := 1.5       # the scarcity factor from which they're "short of it" (about five days a head)
const ROUND_U := 0.7        # 0.88: how short a round's want counts (as a plan's lack: the carrier was sent for it)
const PLAN_U := 0.7         # how short a household is of what its plan begun lacks (Priorities' `plan` want's u)

## The words for a reason, the valuer called "they" (the sheet says whose worth it is).
const WORDS := {
	"short": "they're short of it",
	"plenty": "they have plenty",
	"hungry": "they're hungry for it",
	"turn": "it's on the turn",
	"rot": "it would rot before they ate it",
	"road": "it would rot on the road",
	"known": "they already know it",
	"copy": "they have a copy",
	"build": "they need %s",
	"feed": "their animals need it",
	"variety": "a change from what they eat",
	"round": "it's what they came for",
}


## The worth to `e` of each of `n` units of `key` (a Trade table key) changing hands: `receiving`
## when `e` is given them, else parting with them; `lists` are the stacks they would come from, in
## the order they'd be taken (the giver's pack; a seller's pack then stores). Returns {"units":
## [worth of each, in order], "sum", "why" (the strongest reason's id, "" for none), "words"}.
static func lot(world, defs, e, key: String, n: int, receiving: bool, lists: Array) -> Dictionary:
	var out := {"units": [], "sum": 0.0, "why": "", "words": ""}
	if n <= 0:
		return out
	var units := []
	var why := []   # per unit: {reason: log of what it did}
	for i in n:
		units.append(0.0)
		why.append({})
	var item := Inventory.key_item(key)
	var trader: bool = e != null and e.ai.has("trader")
	# Plans, by the copies held by then
	if key.contains("#") and not trader and e != null:
		var C = Lazy.l("res://sim/systems/calligraphy.gd")
		var pk := Inventory.key_plan(key)
		var held: int = C.copies_held(world, defs, e, pk)
		var known: bool = C.knows(world, defs, e, pk)
		var w0: float = C.worth_in(world, defs, pk)
		for i in n:
			var k: int = held + i if receiving else maxi(0, held - 1 - i)
			units[i] = C.value_to(world, defs, e, pk, k)
			if w0 > 0.0 and units[i] < w0:
				_note(why[i], "known" if known else "copy", log(units[i] / w0))
		return _finish(defs, out, units, why, key)
	var base: float = Trade.value(world, defs, e, key)
	for i in n:
		units[i] = base
	if base <= 0.0 or e == null:
		return _finish(defs, out, units, why, key)
	var d: Dictionary = defs.get_def("items", item)
	if Trade.COIN_TAG in d.get("tags", Trade.NO_TAGS):
		return _finish(defs, out, units, why, key)   # coin is coin
	# Stock: the scarcity rule through the lot, or the held rule
	if not trader:
		if Trade.is_animal(key):
			_held(defs, units, why, Trade.animals_held(world, defs, e, Trade.animal_kind(key)), receiving)
		elif Trade.is_kept_thing(defs, item):
			_held(defs, units, why, Trade.holding(world, defs, e, item), receiving)
		else:
			_stock(world, defs, e, item, units, why, receiving)
	if Trade.is_animal(key):
		return _finish(defs, out, units, why, key)
	# Freshness, the stack's own, and food that would rot first
	_fresh(world, defs, e, item, units, why, receiving, lists, trader)
	# Need: what the household is short of
	if not trader:
		_need(world, defs, e, item, units, why, receiving)
	return _finish(defs, out, units, why, key)


## The worth to `e` of one more unit of `key` after `on_table` of them are already in the lot
## (the Trade sheet's "each"), and its reason: {"worth", "why", "words"}.
static func next_unit(world, defs, e, key: String, on_table: int, receiving: bool, lists: Array) -> Dictionary:
	var l := lot(world, defs, e, key, on_table + 1, receiving, lists)
	var w: float = float(l.units[-1]) if not l.units.is_empty() else 0.0
	return {"worth": w, "why": String(l.get("last_why", "")), "words": String(l.get("last_words", ""))}


## A carrier's worth of each of `n` units of `item` (`worth` one, as they value it: a far
## place's, or a caravan carrier's own), from `lists` in order: what is left of each (the freshness
## curve), and food that would turn within `road_hours` (> 0: the road home) at `rot_floor`. A
## trader on the map is priced by `lot` (its trader branch is this); a far trader's dealings have
## no entity, so Far._deal_at asks this.
static func carried(defs, item: String, n: int, lists: Array, worth: float, road_hours: float) -> Array:
	var units := []
	for i in n:
		units.append(worth)
	var why := []
	for i in n:
		why.append({})
	_spoil(defs, item, units, why, lists, road_hours)
	return units


## The freshness curve and road rot of `_fresh`, for a carrier (no household).
static func _spoil(defs, item: String, units: Array, why: Array, lists: Array, road_hours: float) -> void:
	var sp: Dictionary = defs.get_def("items", item).get("spoilage", NONE)
	if sp.is_empty() or units.is_empty():
		return
	var floor_v := float(defs.config.trade.get("fresh_floor", 1.0))
	var rot := float(defs.config.trade.get("rot_floor", 1.0))
	var keeps := float(sp.fresh_for_hours)
	var food: bool = Places.food_value(defs, item, "nutrition") > 0.0
	var at := _stack_states(defs, item, lists, units.size(), keeps)
	for i in units.size():
		var f: float = float(at[i][0]) if i < at.size() else 1.0
		var left: float = float(at[i][1]) if i < at.size() else keeps
		var m: float = floor_v + (1.0 - floor_v) * f
		if m < 1.0:
			units[i] = float(units[i]) * m
			if f < TURN_BELOW:
				_note(why[i], "turn", log(m))
		if food and road_hours > 0.0 and left < road_hours:
			units[i] = float(units[i]) * rot
			_note(why[i], "road", log(rot))


## [freshness, hours of keeping left] for each of the first `n` units of `item` in `lists`, in order.
static func _stack_states(defs, item: String, lists: Array, n: int, keeps: float) -> Array:
	var at := []
	var Spoilage = Lazy.l("res://sim/systems/spoilage.gd")
	for src in lists:
		for st in src:
			if at.size() >= n:
				return at
			if String(st.item) != item:
				continue
			var f: float = maxf(0.0, Spoilage.freshness(defs, st))
			var left: float = maxf(0.0, keeps - float(st.get("spoil", 0.0)))
			for k in mini(int(st.qty), n - at.size()):
				at.append([f, left])
	return at


# --- the parts ----------------------------------------------------------------------------------

static func _note(r: Dictionary, reason: String, lg: float) -> void:
	r[reason] = float(r.get(reason, 0.0)) + lg


## Gear, clothes, tools and kept animals: Trade.held_mult at the count each unit meets (`got` is
## [held, people]): receiving the i-th, they hold held + i; parting with it, held - 1 - i.
static func _held(defs, units: Array, why: Array, got: Array, receiving: bool) -> void:
	var h := int(got[0])
	var p := int(got[1])
	var now: float = Trade.held_mult(defs, [h, p])
	if now <= 0.0:
		return
	for i in units.size():
		var at: int = h + i if receiving else maxi(0, h - 1 - i)
		var m: float = Trade.held_mult(defs, [at, p])
		units[i] = float(units[i]) * m / now
		if m < 1.0:
			_note(why[i], "plenty", log(m))
		# (1.7, own_gear_not_for_sale: it said "short of it" at fewer than one a head, two clubs among eleven people, and no
		# dearer for it: a reason is only what moves the price)


## What is used up by the day (food, water, fuel): each property's share of the worth followed
## through the scarcity rule at the stock each unit meets. The worth's other parts stand.
static func _stock(world, defs, e, item: String, units: Array, why: Array, receiving: bool) -> void:
	var parts := {}
	Trade._worth(world, defs, e, item, true, parts)
	var raw := float(parts.get("raw", 0.0))
	var props: Dictionary = parts.get("props", NONE)
	if raw <= 0.0 or props.is_empty():
		return
	var amounts: Dictionary = defs.get_def("items", item).get("properties", NONE)
	var keys: Array = props.keys()
	keys.sort()
	for prop in keys:
		if Trade.daily_use(defs, prop) <= 0.0:
			continue
		var share: float = float(props[prop]) / raw
		var amount := float(amounts.get(prop, 0.0))
		var got := Trade.stock_base(world, defs, e, prop)
		var u0 := float(got[0])
		var per_day := float(got[1])
		var s0: float = Trade.of_days(defs, u0 / per_day)
		var wanted: float = float(parts.get("want", NONE).get(prop, 1.0))
		for i in units.size():
			var at: float = u0 + i * amount if receiving else maxf(0.0, u0 - (i + 1) * amount)
			var s: float = Trade.of_days(defs, at / per_day)
			units[i] = float(units[i]) * (1.0 + share * (s / s0 - 1.0))
			# why: how far this unit's stock puts it from plenty (1), and the hunger in it
			if s >= SHORT_AT:
				_note(why[i], "short", share * log(s))
			elif s < 1.0:
				_note(why[i], "plenty", share * log(s))
			if wanted > 1.0:
				_note(why[i], "hungry", share * log(wanted))


## Freshness and rot. `lists`' stacks of the item, unit by unit in the order they'd move: what is
## left of each (Trade.fresh_mult's curve), and past what the household could eat before that
## stack turns, `rot_floor` (receiving: the stack's hours left; parting: the seller's own glut of
## it, Priorities.fresh_room's rule, goes first and cheap). A trader: what would turn on the road.
static func _fresh(world, defs, e, item: String, units: Array, why: Array, receiving: bool, lists: Array, trader: bool) -> void:
	if trader:
		var p = Lazy.l("res://sim/systems/far.gd").place_by_id(world, int(e.ai.trader.get("from", -1)))
		_spoil(defs, item, units, why, lists, 24.0 * float(p.days) if p != null and receiving else 0.0)   # (what they buy goes home with them)
		return
	var sp: Dictionary = defs.get_def("items", item).get("spoilage", NONE)
	if sp.is_empty():
		return
	_spoil(defs, item, units, why, lists, 0.0)
	if Places.food_value(defs, item, "nutrition") <= 0.0:
		return
	var rot := float(defs.config.trade.get("rot_floor", 1.0))
	var keeps := float(sp.fresh_for_hours)
	var hh := _household(world, defs, e)
	if not receiving:
		# what the seller holds past what it could eat before it turns goes first, and cheap
		var glut := maxi(0, int(ceil(-room(world, defs, hh, item, keeps) - 1e-9)))
		for i in mini(glut, units.size()):
			units[i] = float(units[i]) * rot
			_note(why[i], "rot", log(rot))
		return
	var at := _stack_states(defs, item, lists, units.size(), keeps)
	var rooms := {}
	for i in units.size():
		var left: float = float(at[i][1]) if i < at.size() else keeps
		var rk := snappedf(left, 1.0)
		if not rooms.has(rk):
			rooms[rk] = room(world, defs, hh, item, left)
		if float(i) + 1.0 > float(rooms[rk]) + 1e-9:
			units[i] = float(units[i]) * rot
			_note(why[i], "rot", log(rot))


## [home rect (zero size: none), people, the stacks they eat from]: `e`'s household as the glut
## rule reads it (someone with no home: themselves and their pack).
static func _household(world, defs, e) -> Array:
	var mk := "hh|%d" % e.id
	if Trade.memo != null and Trade.memo.has(mk):
		return Trade.memo[mk]
	var out := _household_now(world, defs, e)
	if Trade.memo != null:
		Trade.memo[mk] = out
	return out


static func _household_now(world, defs, e) -> Array:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return [Rect2i(), 1, e.inventory]
	var area := Places.area(world, home)
	var stacks: Array = Places.stock(world, defs, area).duplicate()
	stacks.append_array(e.inventory)
	return [area, maxi(1, Places.members(world, home).size()), stacks]


## Units of a food the household (`hh` from _household) could still eat before a stack with
## `hours` of keeping left turns, past what of it and of sooner-spoiling food it holds already:
## Priorities.fresh_room's rule (half its keeping, a day more where a rack or smokehouse could lay
## it by), the days themselves when under a day. Below 0: that many too many already.
static func room(world, defs, hh: Array, item: String, hours: float) -> float:
	var per: float = Places.food_value(defs, item, "nutrition")
	if per <= 0.0 or hours >= Priorities.LASTING_HOURS:
		return 1e9
	var kd: float = Priorities.keep_days(world, defs, hours)
	var days := maxf(minf(Priorities.FRESH_DAYS, kd), kd / 2.0)
	var home: Rect2i = hh[0]
	if home.size != Vector2i.ZERO and Priorities.layable(world, defs, home, item):
		days += Priorities.FRESH_LAY_DAYS
	var eat := float(hh[1]) * Priorities._per_day(defs, "nutrition")
	var have: float = Priorities._sooner_food(defs, hh[2], hours, item, eat)
	return (eat * days - have) / per


## What the household is short of: materials for its building, feed for its herd, a change of food.
static func _need(world, defs, e, item: String, units: Array, why: Array, receiving: bool) -> void:
	var cfg: Dictionary = defs.config.trade.get("need", NONE)
	if cfg.is_empty():
		return
	for want in shortfalls(world, defs, e, item):
		var w := float(cfg.get(String(want.kind), 0.0))
		if w <= 0.0 or float(want.u) <= 0.0:
			continue
		var m: float = 1.0 + w * clampf(float(want.u), 0.0, 1.0)
		var q := int(want.qty)
		if not receiving and String(want.kind) == "variety":
			continue   # (what they hold is no change for them)
		for i in units.size():
			if receiving and i >= q:
				break
			units[i] = float(units[i]) * m
			_note(why[i], String(want.kind), log(m))


## The shortfalls of `e`'s household that `item` would make up: [{kind, qty (units short), u (how
## short, 0..1)}] from its own wants: Priorities (the building begun, or one wanted), its herd's
## feed (Livestock.feed_pools), Comfort's variety.
static func shortfalls(world, defs, e, item: String) -> Array:
	var mk := "sf|%d|%s" % [e.id, item]   # (while a trader deals, or the sheet is drawn: Trade.memo)
	if Trade.memo != null and Trade.memo.has(mk):
		return Trade.memo[mk]
	var out := _shortfalls(world, defs, e, item)
	if Trade.memo != null:
		Trade.memo[mk] = out
	return out


static func _shortfalls(world, defs, e, item: String) -> Array:
	var out := []
	var home_id := Places.home_id(world, e)
	if home_id == "" or Places.is_group_home(home_id) or not world.place_ids.has(home_id):
		return out
	var area := Places.area(world, home_id)
	var held: int = Places.count_at(world, defs, area, item) + Inventory.count(e.inventory, item)
	# Building: the plan begun at home, short of it (Priorities' `plan` want); else, with no bed
	# free, the house they'd raise (Priorities' `beds`: a stone house when one of them could). Read
	# from the same functions Priorities.of calls, not through it: a deal in the day step meets
	# each home at a fresh hour, and the whole hour's wants were most of a century's dealing.
	var need_n := 0
	var u := 0.0
	var plan = Priorities.home_plan(world, defs, area)
	if plan != null:
		need_n = int(Lazy.l("res://sim/systems/building.gd").missing(defs, plan).get(item, 0))
		u = PLAN_U
	else:
		var bw: Dictionary = Priorities._bed_want(world, defs, area, Places.members(world, home_id), home_id) if _builds_with(defs, item) else NONE
		var type := String(bw.get("type", ""))
		if type != "" and defs.has("structures", type):
			for inp in defs.get_def("structures", type).get("build", NONE).get("inputs", []):
				if String(inp.item) == item:
					need_n = int(inp.qty)
					u = float(bw.get("u", 0.0))
	var HC = Lazy.l("res://sim/systems/home_crafts.gd")
	if item == HC.HIDE and need_n <= held:   # 1.6 (oxcart_hides): the hides of the oxcart they'd build, had they the hides
		need_n = HC.hides_due(world, defs, area, home_id)
		u = PLAN_U
	if need_n - held > 0 and u > 0.0:
		out.append({"kind": "build", "qty": need_n - held, "u": u})
	# Feed: a herd short of it for the stretch without grazing
	var L = Lazy.l("res://sim/systems/livestock.gd")
	if _is_feed(defs, item):
		var fk := "fp|" + home_id
		var pools = Trade.memo.get(fk) if Trade.memo != null else null
		if pools == null:
			pools = L.feed_pools(world, defs, home_id).pools
			if Trade.memo != null:
				Trade.memo[fk] = pools
		for pool in pools:
			if not item in pool.items or int(pool.short) <= 0:
				continue
			var per_round := 1
			for kind in pool.kinds:
				for fp in L.feed_processes(defs, String(kind)):
					for inp in defs.get_def("processes", fp).inputs:
						if String(inp.item) == item:
							per_round = maxi(per_round, int(inp.qty))
			out.append({"kind": "feed", "qty": int(pool.short) * per_round, "u": clampf(float(pool.short) / maxf(1.0, float(pool.want)), 0.0, 1.0)})
			break
	# Variety: a food none of them holds and they haven't eaten lately, when Comfort wants a change
	if Places.food_value(defs, item, "nutrition") > 0.0 and held == 0:
		var Comfort = Lazy.l("res://sim/systems/comfort.gd")
		var c: Dictionary = Comfort.config(defs)
		if not c.is_empty():
			var since: int = Lazy.l("res://sim/core/clock.gd").day(world.time) - int(c.variety_days) + 1
			var ate: Dictionary = e.ai.get("ate", NONE)
			if not ate.has(item) or int(ate[item]) < since:
				var band: int = _band(world, defs, home_id)
				var want: float = Comfort._by_band(c, "variety_wanted", band)
				var have: float = Comfort.variety(world, defs, e, int(c.variety_days), float(c.get("meal_counts", 2.0)))
				if want > 0.0 and have < want:
					out.append({"kind": "variety", "qty": maxi(1, Places.members(world, home_id).size()), "u": (want - have) / want})
	# 0.88 (systems/rounds.gd): a village's trader out for what home lacks (fuel, seed, arms, a plan's
	# material) values that by the lack: the round's want, as many as it was short, how short ROUND_U
	var r: Dictionary = e.ai.get("round", NONE)
	if r.has("want") and String(r.get("stage", "")) != "back" and Lazy.l("res://sim/systems/rounds.gd").wants_item(defs, r.want, item):
		out.append({"kind": "round", "qty": maxi(1, int(r.want.get("n", 1))), "u": ROUND_U})
	return out


## The home's prosperity band as Comfort reads it: in a skip, the band Comfort keeps on the place
## (`band_at`) when it is this period's, read and not written; else Prosperity.of (its hour's memo).
static func _band(world, defs, home_id: String) -> int:
	if world.skipping:
		var pe = world.entities.get(int(world.place_ids[home_id]))
		var memo = pe.ai.get("band_at") if pe != null else null
		if memo is Array and memo.size() == 3 and int(memo[0]) == Lazy.l("res://sim/core/clock.gd").day(world.time) / Lazy.l("res://sim/systems/comfort.gd").BAND_DAYS_SKIPPING:
			return int(memo[1])
	return int(Lazy.l("res://sim/systems/prosperity.gd").of(world, defs, home_id).band)


static var _mat_defs = null
static var _mat := {}

## Whether any building takes `item` (a build input): fixed by the data.
static func _builds_with(defs, item: String) -> bool:
	if not is_same(_mat_defs, defs):
		_mat_defs = defs
		_mat = {}
		for sid in defs.ids("structures"):
			if defs.get_def("structures", sid).has("raft"):
				continue   # 0.77: boats are the player's and the bands' to build, never a village's: a longship's hides and linen aren't building stuff to them
			for inp in defs.get_def("structures", sid).get("build", NONE).get("inputs", []):
				_mat[String(inp.item)] = true
	return _mat.has(item)


static var _feed_defs = null
static var _feed := {}

## Whether any kept kind eats `item` (a feed process's input): fixed by the data.
static func _is_feed(defs, item: String) -> bool:
	if not is_same(_feed_defs, defs):
		_feed_defs = defs
		_feed = {}
		var L = Lazy.l("res://sim/systems/livestock.gd")
		for kind in defs.ids("animals"):
			for fp in L.feed_processes(defs, String(kind)):
				for inp in defs.get_def("processes", fp).inputs:
					_feed[String(inp.item)] = true
	return _feed.has(item)


## Sums the units and picks the reasons: the lot's strongest over all its units, the last unit's own.
static func _finish(defs, out: Dictionary, units: Array, why: Array, key: String) -> Dictionary:
	var sum := 0.0
	var total := {}
	for i in units.size():
		sum += float(units[i])
		for r in why[i]:
			total[r] = float(total.get(r, 0.0)) + float(why[i][r])
	out["units"] = units
	out["sum"] = sum
	out["why"] = _strongest(total, float(units.size()))
	out["words"] = words(defs, String(out.why), key)
	out["strength"] = absf(float(total.get(out.why, 0.0))) if out.why != "" else 0.0
	var last: Dictionary = why[-1] if not why.is_empty() else NONE
	out["last_why"] = _strongest(last, 1.0)
	out["last_words"] = words(defs, String(out.last_why), key)
	return out


static func _strongest(r: Dictionary, n: float) -> String:
	var best := ""
	var most := SAID_FROM * n
	var keys: Array = r.keys()
	keys.sort()
	for k in keys:
		if absf(float(r[k])) > most:
			most = absf(float(r[k]))
			best = String(k)
	return best


## A reason in plain words ("they need stone"), "" for none.
static func words(defs, reason: String, key: String) -> String:
	if reason == "" or not WORDS.has(reason):
		return ""
	if reason == "build":
		return WORDS.build % Trade.key_words(defs, Inventory.key_item(key), 2)
	return WORDS[reason]
