extends RefCounted
## 1.2 Industrial, piece 11 (sell_to_eat; the designer, 2026-12-24: "lots of extraction of stone, ore,
## etc, smithing, trading for food, a bit of farming"; INDUSTRIAL_120_PLAN: "When a household weighs
## where its next food comes from, 'make and sell' is weighed beside foraging, hunting, fishing, and
## farming ... On stripped land smithing wins; on rich land foraging does. No village-type rule").
##
##  - **The appraisal** (`appraise`, once a household a day, kept on the place entity's `ai.sell`):
##    of the crafts the member at work can make (Textiles.can_do: a known recipe, the skill, the
##    station at home) from what the home holds for a round, each output's worth to the nearest
##    village that wants it and has food to spare (Rounds.markets, within its REACH; its first
##    member's Trade.value), turned into the food that village would give for it (its own worth of
##    its commonest food, a nutrition point at a time), less what the inputs are worth at home in
##    the same food, over the round's labour plus the walk there and back shared over a load of
##    LOAD_ROUNDS rounds. The best is the household's "make and sell" rate, in nutrition an hour.
##  - **The weighing** (`member_day`, the day step's and tier 3's food part, before the food round):
##    the same household's best food as the land about home gives it today (Chronicle.rank_by_land's
##    first, AI._food_rate x Land.abstract_yield x the worker's hand). Making to sell wins when its
##    rate is better by EDGE, the household holds FLOOR_DAYS of food a head or more (the walk takes
##    days: near empty, they gather), and fewer than STOCK_MOST of what it makes wait at home unsold.
##    Then the member's food hours go to rounds of the craft (Smithing._forge_day: inputs from the
##    stores, the forge lit as for any smithing), the goods into the stores.
##  - **The selling** is the village's own caravan (Rounds: a village short of food with goods to
##    spare sends one to whoever would pay it the most food: village_caravans), so the food comes home
##    by the road, not out of the air.
##  - Never the player's household (their stores are theirs to trade; they make and sell by hand:
##    parity), nor a group's camp. Live tiers 1 and 2 keep their gathering (descoped: their food goes
##    by spots on the map, and a walk to market is the caravan's).
##
## State, whole numbers only: the place entity's `ai.sell` {d: day, p: process, r: nutrition an hour
## x1000, g: the land's best x1000, to: the buyer}. Ties and cost: needs and intents (the household's
## food want and its weighing), Trade's worth by need, Rounds, Smithing, Land; one appraisal a
## household a day: its crafts that the stores can feed x one buyer each, a few Trade.value calls.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Smithing := preload("res://sim/systems/smithing.gd")

const KEY := "sell"
const LOAD_ROUNDS := 6       # rounds' goods carried to market in one walk
const EDGE := 1.1            # making to sell wins at this x the land's best
const FLOOR_DAYS := 2.0      # ...while home holds this many days of food a head
const SHELF_FOOD := 0.25   # 1.6: of the slots a home's stores share, those left free for food by what people make for themselves
const SHELF_CLEAR := 0.5
const STOCK_MOST := 12       # ...and fewer than this of what it makes wait at home unsold
const WANT_FLOOR := 0.5      # a buyer wants a thing it values at this x its plain worth or more
const SKILLS_FROM := 1.0     # a craft weighed only by someone with this much of its skill
const BUYER_HOURS := 120     # what a neighbour would give for a thing (`own_work`) is asked again this often: about as often as a craft in hand is weighed against the others (Longing.WEIGH_DAYS)
const DEPTH := 2             # crafts down the chain an input the stores lack is followed (iron <- smelted <- charcoal burned)
const NONE := {}
const NO_LIST := []
const AT_HAND := {"fed": true, "fetch": 0.0, "gathered": {}}

## Tools only (never read by the simulation): hours made to sell by home id; census tools read and clear it.
static var tally = null
static var _crafts_defs = null
static var _crafts := []
static var _mk := {"k": ""}


## Crafts that make goods, not food (the data's order): kind craft, outputs with a plain worth and no
## nutrition, not crop or animal work, not a material kept at home (`material`).
static func crafts(defs) -> Array:
	if _crafts_defs == defs:
		return _crafts
	_crafts_defs = defs
	_crafts = []
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("kind", "")) != "craft" or d.has("crop_work") or d.has("animal_work") or d.get("outputs", NO_LIST).is_empty():
			continue
		if d.get("requires", NONE).has("terrain_tag") or d.has("batch") or d.has("snare"):
			continue
		var ok := true
		for o in d.outputs:
			var props: Dictionary = defs.get_def("items", String(o.item)).get("properties", NONE)
			if float(props.get("nutrition", 0.0)) > 0.0 or float(props.get("hydration", 0.0)) > 0.0 or Trade.base_worth(defs, String(o.item)) <= 0.0:
				ok = false
		if ok:
			_crafts.append(pid)
	return _crafts


## The villages that trade today (Rounds.markets), worked out once a game day.
static func _markets(world, defs) -> Array:
	var k := "%d|%d" % [world.get_instance_id(), Clock.day(world.time)]
	if String(_mk.k) != k:
		_mk = {"k": k, "list": Lazy.l("res://sim/systems/rounds.gd").markets(world, defs)}
	return _mk.list


static func _pe(world, pid: String):
	if pid == "" or Places.is_group_home(pid) or not world.place_ids.has(pid):
		return null
	return world.entities.get(int(world.place_ids[pid]))


## A village's commonest food in store and its first member's worth of one nutrition point of it.
static func food_price(world, defs, pid: String, who) -> float:
	var best := ""
	var bn := 0
	var counts := {}
	for st in Places.stock(world, defs, Places.area(world, pid)):
		var nut := float(defs.get_def("items", String(st.item)).get("properties", NONE).get("nutrition", 0.0))
		if nut <= 0.0:
			continue
		counts[String(st.item)] = int(counts.get(String(st.item), 0)) + int(st.qty)
	var keys: Array = counts.keys()
	keys.sort()
	for it in keys:
		if int(counts[it]) > bn:
			bn = int(counts[it])
			best = String(it)
	if best == "" or who == null:
		return 0.0
	var nut := float(defs.get_def("items", best).get("properties", NONE).get("nutrition", 1.0))
	return float(Lazy.l("res://sim/systems/trade.gd").value(world, defs, who, best)) / maxf(nut, 0.01)


## The nearest market within Rounds.FAR_REACH of `from` (not `home_id`) that wants `item` and has food to
## spare: {id, d, who, fp, w} or {}.
static func buyer(world, defs, home_id: String, from: Vector2, item: String, n := 1) -> Dictionary:
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	for row in _near(world, defs, home_id, from):   # (1.6, speed: the nearest asked first, and no further once one wants it)
		var d: float = row[0]
		var m: Dictionary = row[2]
		var folk: Array = Places.members(world, String(m.id))
		if folk.is_empty():
			continue
		if makes_it(world, defs, String(m.id), folk, item):
			continue   # 1.2: nobody buys what they make themselves (found by the census: every village made stone axes and clubs to sell, a glut nobody needed)
		var w: float = _home_worth(world, defs, String(m.id), folk[0], item)   # (1.6, speed: these three once a village an hour, not once a household asking)
		if w < WANT_FLOOR * Trade.base_worth(defs, item):
			continue
		var kept := _hour(world, String(m.id))
		if not kept.has("food price"):
			kept["food price"] = food_price(world, defs, String(m.id), folk[0])
		var fp: float = kept["food price"]
		if fp <= 0.0:
			continue
		if n > 1:   # 1.2: a load's worth unit by unit (Pricing.lot: the held rule, the glut), as the barter will price it (found by the census: torches at a weapon's worth each, made by the hundred)
			w = float(Lazy.l("res://sim/systems/pricing.gd").lot(world, defs, folk[0], item, n, true, NO_LIST).sum) / n
		return {"id": String(m.id), "d": d, "who": folk[0], "fp": fp, "w": w}
	return NONE


## The markets within Rounds.FAR_REACH of a home (or of `from`, for nobody's) with food to spare, nearest
## first, [how far, its place in the list, the market]. A home's kept for the hour.
static func _near(world, defs, home_id: String, from: Vector2) -> Array:
	var placed: bool = world.place_ids.has(home_id)
	var memo: Dictionary = _hour(world, home_id) if placed else {}
	if memo.has("near"):
		return memo.near
	var R = Lazy.l("res://sim/systems/rounds.gd")
	var out := []
	for m in _markets(world, defs):
		if String(m.id) == home_id or m.get("lone", false) or float(m.days) - float(m.keep) < R.SPARE_LEAST:
			continue
		var d: float = Lazy.l("res://sim/systems/ways.gd").between(world, home_id, String(m.id)) if placed else (m.mid as Vector2).distance_to(from)   # 1.5: by the way there is
		if d <= R.FAR_REACH:
			out.append([d, out.size(), m])
	out.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	memo["near"] = out
	return out


## 1.2: whether someone of `pid` (its people `folk`) could make `item` at home: a recipe of it they
## know, their skill for it, its station there (Textiles.can_do).
static func makes_it(world, defs, pid: String, folk: Array, item: String) -> bool:
	var memo := _hour(world, pid)
	var k := "makes " + item
	if not memo.has(k):
		memo[k] = _makes_it(world, defs, pid, folk, item)
	return memo[k]


static func _makes_it(world, defs, pid: String, folk: Array, item: String) -> bool:
	var T = Lazy.l("res://sim/systems/textiles.gd")
	var home: Rect2i = Places.area(world, pid)
	for cp in Lazy.l("res://sim/systems/knowledge.gd").makers(defs, item):
		for m in folk:
			if T.can_do(world, defs, m, String(cp), home):
				return true
	return false


## `e`'s household's best "make and sell" today: {p, r (nutrition an hour), to} or {} (nothing worth
## it). Pure but for Trade's reads.
static func best_for(world, defs, e, home: Rect2i, hid: String, supply = null) -> Dictionary:
	var T = Lazy.l("res://sim/systems/textiles.gd")
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	var Movement = Lazy.l("res://sim/systems/movement.gd")
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	var have := {}
	var kept: Dictionary = Lazy.l("res://sim/systems/smithing.gd").kept_for_plans(world, defs, home)   # 1.5: a building's iron is no spear to sell
	for st in Places.stock(world, defs, home):
		have[String(st.item)] = int(have.get(String(st.item), 0)) + int(st.qty)
	_leave(have, kept)
	var own_fp := food_price(world, defs, hid, e)
	var from := Vector2(home.get_center())
	var per_hour := float(Movement.tiles_an_hour(defs, e))
	var best: Dictionary = NONE
	var br := 0.0
	var seen := {}
	var sub := {}
	for pid in crafts(defs):
		var d: Dictionary = defs.get_def("processes", pid)
		if float(e.skills.get(String(d.get("skill", "")), 0.0)) < SKILLS_FROM:
			continue
		if not T.can_do(world, defs, e, pid, home):   # (1.6, speed: the cheap question first)
			continue
		var got := _to_hand(world, defs, e, d, have, supply, home, sub)
		var fetch: float = got.fetch
		var gathered: Dictionary = got.gathered
		if not got.fed:
			continue
		var food := 0.0
		var to := ""
		var walk := 0.0
		for o in d.outputs:
			var item := String(o.item)
			var b: Dictionary = seen.get(item, NONE) if seen.has(item) else buyer(world, defs, hid, from, item, int(o.qty) * LOAD_ROUNDS)
			seen[item] = b
			if b.is_empty():
				food = 0.0
				break
			food += float(o.qty) * float(b.w) / float(b.fp)
			to = String(b.id)
			walk = maxf(walk, 2.0 * float(b.d) / per_hour)
		if food <= 0.0:
			continue
		if own_fp > 0.0:
			for i in d.inputs:
				if not gathered.has(String(i.item)):
					food -= float(i.qty) * float(Trade.value(world, defs, e, String(i.item))) / own_fp
		var labour: float = (float(d.labour_minutes) / 60.0 + fetch) / maxf(float(Needs.work_capacity(defs, e)), 0.05)
		var r: float = food * LOAD_ROUNDS / (labour * LOAD_ROUNDS + walk)
		if r > br:
			br = r
			best = {"p": pid, "r": r, "to": to}
	return best


## Whether a round of `d` can be fed from the stores' `have`, or what they lack come by (`source`, with a
## `supply`): {fed, fetch (hours that takes), gathered (those items)}. 1.2: hours coming by the inputs the
## stores lack (the land about home, or ore smelted to iron).
static func _to_hand(world, defs, e, d: Dictionary, have: Dictionary, supply, home: Rect2i, seen := {}) -> Dictionary:
	if d.inputs.all(func(i): return int(have.get(i.item, 0)) >= int(i.qty)):
		return AT_HAND
	var out := {"fed": true, "fetch": 0.0, "gathered": {}}
	for i in d.inputs:
		var short: int = int(i.qty) - int(have.get(String(i.item), 0))
		if short <= 0:
			continue
		var src: Array = source(world, defs, e, String(i.item), have, supply, home, DEPTH, seen) if supply != null else NO_LIST
		if src.is_empty():
			out.fed = false
			break
		out.fetch += float(short) * float(src[0])
		out.gathered[String(i.item)] = true
	return out


## 1.6 (enough_then_craft, systems/longing.gd): the best thing `e` could make for its own sake by a craft
## of one of `skills`: {p, w, h (hours a round, what it lacks come by too), skill}, or {}. Worth is what the
## nearest village that wants it would give for it (`buyer`), or home's own use of it when that is more,
## less and less for each that waits at home unsold (none at STOCK_MOST: nobody makes a hundred axes),
## and for the shelf it takes as the stores fill (`shelf`), over what its materials are worth to home. The most worth for the time, or with `finest` the piece
## worth most, whatever time it takes. `c`: what Longing._look saw.
static func own_work(world, defs, e, c: Dictionary, skills: Array, finest: bool) -> Dictionary:
	var best: Dictionary = NONE
	var br := 0.0
	var most: float = c.get("most", INF)
	var but: Dictionary = c.get("not_now", NONE)
	for sk in skills:
		for w in _own_ways(world, defs, e, c, sk):
			if float(w.h) > most or but.has(w.p):
				continue
			var r: float = w.w if finest else float(w.w) / maxf(w.h, 0.1)
			if r > br or (r == br and r > 0.0 and int(w.i) < int(best.i)):   # (alike: the data's order)
				br = r
				best = w
	return best


## Every round of `skill` that `e` could make now and is worth more than it is made of, {p, w, h, skill, i}; worked
## out once for a look (`c.ways`), and only for the skills asked after.
static func _own_ways(world, defs, e, c: Dictionary, skill: String) -> Array:
	if not c.has("ways"):
		c["ways"] = {}
		c["from"] = {}
		c["sub"] = {}
	if c.ways.has(skill):
		return c.ways[skill]
	var T = Lazy.l("res://sim/systems/textiles.gd")
	var have: Dictionary = c.have
	var from: Dictionary = c.from   # what the stores lack -> how it is come by (`source`)
	var out := []
	c.ways[skill] = out
	var goods := _hour(world, c.hid)
	for row in _own_crafts(defs).get(skill, NO_LIST):   # (the cheap questions first: this is asked for everyone, every day)
		if (row[3] and not c.fire) or (row[2] != "" and int(have.get(row[2], 0)) <= 0):
			continue
		var pid: String = row[0]
		if goods.has("+" + pid) and float(goods["+" + pid][0]) <= 0.0:
			continue
		if not c.can.has(pid):
			c.can[pid] = T.can_do(world, defs, e, pid, c.home)
		if not c.can[pid]:
			continue
		var fetch := 0.0
		var fed := true
		for i in row[4].inputs:
			var short: int = int(i.qty) - int(have.get(i.item, 0))
			if short <= 0:
				continue
			if not from.has(i.item):
				from[i.item] = source(world, defs, e, String(i.item), have, c.supply, c.home, DEPTH, c.sub)
			if from[i.item].is_empty():
				fed = false
				break
			fetch += float(short) * float(from[i.item][0])
		if not fed:
			continue
		if not goods.has("+" + pid):
			goods["+" + pid] = _goods_worth(world, defs, c, row[4])
		var g: Array = goods["+" + pid]
		if float(g[0]) <= 0.0:
			continue
		var worth: float = g[0]
		for k in row[4].inputs.size():
			if int(have.get(row[4].inputs[k].item, 0)) >= int(row[4].inputs[k].qty):   # (what is gathered for it costs only the time)
				worth -= g[1][k]
		if worth > 0.0:
			out.append({"p": pid, "w": worth, "h": T.round_hours(world, defs, e, pid) + fetch, "skill": skill, "i": row[1]})
	return out


## What a round's goods are worth to a home now, and what each input is: [worth, [input's worth]]. The same
## for all who live there, so worked out once an hour.
static func _goods_worth(world, defs, c: Dictionary, d: Dictionary) -> Array:
	var Trade = Lazy.l("res://sim/systems/trade.gd")
	var folk: Array = Places.members(world, c.hid)
	var worth := 0.0
	for o in d.outputs:
		var room := _room(Trade, defs, c, String(o.item), folk.size())
		if room > 0.0:
			room *= shelf(world, defs, c.home, c.hid, String(o.item))
		if room > 0.0:
			worth += float(o.qty) * room * _worth_of(world, defs, c.hid, folk[0], String(o.item))
	if worth <= 0.0:
		return [0.0, NO_LIST]   # (nobody asks what it is made of)
	return [worth, d.inputs.map(func(i): return float(i.qty) * _home_worth(world, defs, c.hid, folk[0], String(i.item), BUYER_HOURS))]


## How much of its worth one more `item` has, for those that wait at home already (`waiting`, of the stores
## counted once): all of it with none, none at STOCK_MOST.
static func _room(Trade, defs, c: Dictionary, item: String, heads: int) -> float:
	var n: int = int(c.home_has.get(item, 0)) - (maxi(1, heads) if Trade.is_kept_thing(defs, item) else 0)
	return clampf(1.0 - float(n) / float(STOCK_MOST), 0.0, 1.0)


## 1.6: how much of its worth one more `item` keeps for the shelf it takes: none while less than SHELF_FOOD of
## the slots food shares with it are free, all of it from SHELF_CLEAR. All of it too where it adds to a pile
## of its own, or has a craft's store to go in. (Found by the census: a village of three with two huts filled
## them with a cloak, an axe, and a pot of each kind, and the day's fish was left on the bank: hungry villages
## and emptied ones, twice 1.5's.)
static func shelf(world, defs, home: Rect2i, hid: String, item: String) -> float:
	var kept: bool = Lazy.l("res://sim/systems/trade.gd").is_kept_thing(defs, item)   # (each grade of it a slot of its own)
	for s in Places._store_list(world, defs, home):
		if Places.general(defs, s):
			if not kept and Inventory.count(s.storage, item) > 0:
				return 1.0
		elif Places.keeps_item(defs, s, item) and Places.room_for(defs, s, item):
			return 1.0
	var memo := _hour(world, hid)
	if not memo.has("shelf"):
		var free := 0
		var slots := 0
		for s in Places._store_list(world, defs, home):
			if Places.general(defs, s):
				var n: int = int(defs.get_def("structures", s.type).storage.slots)
				slots += n
				free += maxi(0, n - s.storage.size())
		memo["shelf"] = clampf((float(free) / maxf(1.0, slots) - SHELF_FOOD) / (SHELF_CLEAR - SHELF_FOOD), 0.0, 1.0)
	return memo.shelf


static var _own_defs = null
static var _own := {}

## The crafts `own_work` may weigh, {skill: [[process, its place in the data, tool, whether it burns wood, its data]]},
## worked out once: made of something, and never of a crop's seed or the herd's fodder.
static func _own_crafts(defs) -> Dictionary:
	if is_same(_own_defs, defs):
		return _own
	_own_defs = defs
	_own = {}
	var n := 0
	var HC = Lazy.l("res://sim/systems/home_crafts.gd")
	var Tailoring = Lazy.l("res://sim/systems/tailoring.gd")
	var reserved: Dictionary = Tailoring._reserved(defs)
	for pid in crafts(defs):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.has("sung") or d.inputs.is_empty() or d.inputs.any(func(i): return Tailoring._touches(defs, String(i.item), reserved, 0)):
			continue
		var sk := String(d.get("skill", ""))
		if not _own.has(sk):
			_own[sk] = []
		_own[sk].append([String(pid), n, String(d.get("requires", NONE).get("tool", "")), _wants_fire(defs, d, HC), d])
		n += 1
	return _own


## Whether a craft burns wood or charcoal: its inputs, or the station it is worked at.
static func _wants_fire(defs, d: Dictionary, HC) -> bool:
	if HC._burns_inputs(defs, String(d.id)):
		return true
	var st := String(d.get("requires", NONE).get("station", ""))
	return st == Smithing.STATION


## What an `item` is worth to whoever would give most for it: a buyer in reach, or home (`who`, its first
## member). Kept a home an item for the game hour, and let go of on a save (`forget`), as the wants are.
static func _worth_of(world, defs, hid: String, who, item: String) -> float:
	var memo := _hour(world, hid, BUYER_HOURS)
	if not memo.has(item):
		memo[item] = _nearest_worth(world, defs, hid, item)
	return maxf(memo[item], _home_worth(world, defs, hid, who, item, BUYER_HOURS))


## What one `item` is worth at the nearest village in reach that wants it (`buyer`'s test of wanting), 0 with none.
static func _nearest_worth(world, defs, hid: String, item: String) -> float:
	var R = Lazy.l("res://sim/systems/rounds.gd")
	var near := _hour(world, hid, BUYER_HOURS)
	if not near.has("="):   # the villages in reach with food to spare, nearest first
		var rows := []
		for m in _markets(world, defs):
			if String(m.id) == hid or m.get("lone", false) or float(m.days) - float(m.keep) < R.SPARE_LEAST:
				continue
			var d: float = Lazy.l("res://sim/systems/ways.gd").between(world, hid, String(m.id))
			if d <= R.FAR_REACH:
				rows.append([d, String(m.id)])
		rows.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
		near["="] = rows
	for row in near["="]:
		var theirs := _hour(world, String(row[1]), BUYER_HOURS)
		var k := "?" + item
		if not theirs.has(k):
			var folk: Array = Places.members(world, String(row[1]))
			var w := 0.0
			if not folk.is_empty() and not makes_it(world, defs, String(row[1]), folk, item):
				w = float(Lazy.l("res://sim/systems/trade.gd").value(world, defs, folk[0], item))
			theirs[k] = w if w >= WANT_FLOOR * Lazy.l("res://sim/systems/trade.gd").base_worth(defs, item) else 0.0
		if float(theirs[k]) > 0.0:
			return theirs[k]
	return 0.0


## What one `item` is worth at home, asked again `every` hours (the glut at home is `_room`'s, and always fresh).
static func _home_worth(world, defs, hid: String, who, item: String, every := 1) -> float:
	var memo := _hour(world, hid, every)
	var k := "=" + item
	if not memo.has(k):
		memo[k] = float(Lazy.l("res://sim/systems/trade.gd").value(world, defs, who, item))
	return memo[k]


static var _hours := {}

## What was worked out for a home, kept `every` hours.
static func _hour(world, hid: String, every := 1) -> Dictionary:
	var hour: int = world.time / (Clock.HOUR * every)
	var key := "%d|%s|%d" % [world.get_instance_id(), hid, every]
	var got = _hours.get(key)
	if got == null or int(got[0]) != hour:
		if _hours.size() > 256:
			_hours.clear()
		got = [hour, {}]
		_hours[key] = got
	return got[1]


static func forget(world) -> void:
	var me := "%d|" % world.get_instance_id()
	for k in _hours.keys():
		if String(k).begins_with(me):
			_hours.erase(k)


## 1.6: what `e` does now toward a round of `pid`: [the process, whether it is a gathering]: the craft
## itself when all it takes is to hand, else the same for the first thing it lacks (`source`, one step
## at a time), or [] when that can't be had.
static func step_toward(world, defs, e, pid: String, have: Dictionary, supply, home: Rect2i, depth := DEPTH) -> Array:
	var T = Lazy.l("res://sim/systems/textiles.gd")
	for i in defs.get_def("processes", pid).inputs:
		var item := String(i.item)
		if int(have.get(item, 0)) >= int(i.qty):
			continue
		var src: Array = source(world, defs, e, item, have, supply, home, depth) if supply != null else NO_LIST
		if src.is_empty():
			return NO_LIST
		if String(src[1]) != "":
			return step_toward(world, defs, e, String(src[1]), have, supply, home, depth - 1)
		var best := ""
		var bh := INF
		for gpid in _gatherers(defs, item):
			var gd: Dictionary = defs.get_def("processes", gpid)
			var h := float(gd.labour_minutes) / float(_out_qty(gd, item))
			if h < bh and supply.has(gpid) and Smithing._in_season(world, defs, gpid) and _tool_to_hand(defs, e, gd, have):
				best = String(gpid)
				bh = h
		return [best, true] if best != "" else NO_LIST
	return [pid, false] if T.can_do(world, defs, e, pid, home) else NO_LIST


## 1.2 (sell_to_eat; the designer: "lots of extraction of stone, ore, etc, then lots of smithing"): how `e`
## comes by one more `item` the stores lack, and the hours it takes: from the land about home (a
## gathering the day's `supply` holds, in season, its tool carried or in the stores: ore with a
## pickaxe), or, one step down, by a craft of their own whose inputs the stores hold or the land
## gives (ore and charcoal smelted to iron). [hours a unit, the craft or ""], or [] (not to be had).
## `seen` (1.6, speed): what was answered already of the same stores, for whoever asks after many things at once.
static func source(world, defs, e, item: String, have: Dictionary, supply, home: Rect2i, depth := DEPTH, seen := {}) -> Array:
	var k := [item, depth]
	if not seen.has(k):
		seen[k] = _source(world, defs, e, item, have, supply, home, depth, seen)
	return seen[k]


static func _source(world, defs, e, item: String, have: Dictionary, supply, home: Rect2i, depth: int, seen: Dictionary) -> Array:
	var best: Array = NO_LIST
	for gpid in _gatherers(defs, item):
		var gd: Dictionary = defs.get_def("processes", gpid)
		if not supply.has(gpid) or not Smithing._in_season(world, defs, gpid) or not _tool_to_hand(defs, e, gd, have):
			continue
		var h := float(gd.labour_minutes) / 60.0 / float(_out_qty(gd, item))
		if best.is_empty() or h < float(best[0]):
			best = [h, ""]
	if not best.is_empty() or depth <= 0:
		return best
	var T = Lazy.l("res://sim/systems/textiles.gd")
	for cp in Lazy.l("res://sim/systems/knowledge.gd").makers(defs, item):
		var cd: Dictionary = defs.get_def("processes", cp)
		if String(cd.get("kind", "")) != "craft" or float(e.skills.get(String(cd.get("skill", "")), 0.0)) < SKILLS_FROM or not T.can_do(world, defs, e, cp, home):
			continue
		var h := float(cd.labour_minutes) / 60.0
		for i in cd.inputs:
			var short: int = int(i.qty) - int(have.get(String(i.item), 0))
			if short > 0:
				var sub := source(world, defs, e, String(i.item), have, supply, home, depth - 1, seen)
				if sub.is_empty():
					h = INF
					break
				h += float(short) * float(sub[0])
		h /= float(_out_qty(cd, item))
		if h < INF and (best.is_empty() or h < float(best[0])):
			best = [h, String(cp)]
	return best


static var _gath_defs = null
static var _gath := {}

## The gatherings that yield `item` (the data's order), worked out once.
static func _gatherers(defs, item: String) -> Array:
	if _gath_defs != defs:
		_gath_defs = defs
		_gath = {}
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if String(d.get("kind", "")) != "gather":
				continue
			for o in d.get("outputs", NO_LIST):
				if not _gath.has(String(o.item)):
					_gath[String(o.item)] = []
				_gath[String(o.item)].append(String(pid))
	return _gath.get(item, NO_LIST)


static func _out_qty(d: Dictionary, item: String) -> int:
	for o in d.get("outputs", NO_LIST):
		if String(o.item) == item:
			return maxi(1, int(o.qty))
	return 1


## Whether the tool a gathering can't be done without is carried or in the stores at home.
static func _tool_to_hand(defs, e, d: Dictionary, have: Dictionary) -> bool:
	var need: Dictionary = Smithing.Tools.needed(defs, d)
	if need.is_empty():
		return not Smithing.Tools.ranged(d)
	for k in need:
		if Inventory.count(e.inventory, String(k)) > 0 or int(have.get(String(k), 0)) > 0:
			return true
	return false


## The household's appraisal for today, worked out once a day and kept on its place entity.
static func appraise(world, defs, e, home: Rect2i, hid: String, supply = null) -> Dictionary:
	var pe = _pe(world, hid)
	if pe == null:
		return NONE
	var today := Clock.day(world.time)
	var a = pe.ai.get(KEY)
	if a is Dictionary and int(a.get("d", -1)) == today:
		return a
	var b := best_for(world, defs, e, home, hid, supply)
	var out := {"d": today, "p": String(b.get("p", "")), "r": roundi(float(b.get("r", 0.0)) * 1000.0), "to": String(b.get("to", ""))}
	pe.ai[KEY] = out
	return out


## The land's best food for `e` today, in nutrition an hour (the day step's ranking's first; 1.5: fruit only for
## as much of the day as there is ripe fruit on the household's own trees, then the next best).
static func land_rate(world, defs, e, hid: String, foods: Array) -> float:
	if foods.is_empty():
		return 0.0
	var C = Lazy.l("res://sim/systems/chronicle.gd")
	var Work = Lazy.l("res://sim/systems/work.gd")
	var Land = Lazy.l("res://sim/systems/land.gd")
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var best := 0.0
	var left := 1.0
	for pid in C.rank_by_land(world, defs, hid, foods, e):
		var part: float = left * float(Lazy.l("res://sim/systems/orchard.gd").day_share(world, defs, hid, String(pid)))
		if part <= 0.0:
			continue
		var hand: float = Work.yield_mult(defs, e, defs.get_def("processes", pid))
		best += part * AI._food_rate(defs, pid) * 60.0 * Land.abstract_yield(world, defs, hid, pid) * hand
		left -= part
		if left <= 0.0:
			break
	return best


## Whether `e`'s household makes to sell today rather than gather (and what): the process, or "".
static func choice(world, defs, e, home: Rect2i, foods: Array, supply = null) -> String:
	var hid := Places.home_id(world, e)
	if e.id == world.pc or hid == "" or Places.is_group_home(hid) or not world.place_ids.has(hid):
		return ""
	var pc = world.pc_entity()
	if pc != null and Places.home_id(world, pc) == hid:
		return ""
	var a := appraise(world, defs, e, home, hid, supply)
	if String(a.get("p", "")) == "":
		return ""
	var g := land_rate(world, defs, e, hid, foods)
	var pe = _pe(world, hid)
	pe.ai[KEY]["g"] = roundi(g * 1000.0)
	var ad: Dictionary = defs.get_def("processes", String(a.p))
	if float(e.skills.get(String(ad.get("skill", "")), 0.0)) < SKILLS_FROM or not Lazy.l("res://sim/systems/textiles.gd").can_do(world, defs, e, String(a.p), home):
		return ""   # (the appraisal is the household's, worked out by whoever came first: a housemate who doesn't know the craft gathers. Found by check_know068: wound salves made by one who never learned them)
	if float(a.r) / 1000.0 < g * EDGE:
		return ""
	var per: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
	if float(Places.food_days(world, defs, hid, per).days) < FLOOR_DAYS:
		return ""
	var d: Dictionary = defs.get_def("processes", String(a.p))
	var heads: int = Places.members(world, hid).size()
	for o in d.outputs:
		if waiting(world, defs, home, String(o.item), heads) >= STOCK_MOST:
			return ""
	return String(a.p)


## 1.2: how many of `item` wait at home to be sold: those in its stores, less the one a head the
## household keeps of a thing it keeps (a tool, gear, clothes: the caravan's packing rule, Trip.load_goods),
## so the household's own axes don't count against what it makes to sell (found by the census: a
## smiths' household's own stone axes sat at the cap and nothing more was made).
static func waiting(world, defs, home: Rect2i, item: String, heads: int) -> int:
	var n: int = Places.count_at(world, defs, home, item)
	if Lazy.l("res://sim/systems/trade.gd").is_kept_thing(defs, item):
		n -= maxi(1, heads)
	return maxi(0, n)


## The day step's and tier 3's food part (before the food round): rounds of the household's best craft
## for market, when making to sell beats the land. The hours used.
static func member_day(world, defs, d, hours: float) -> float:
	var e = d.e
	if d.store == null or hours <= 0.0:
		return 0.0
	var pid := choice(world, defs, e, d.home, d.ctx.get("foods", NO_LIST), d.supply)
	if pid == "":
		return 0.0
	var used := make(world, defs, d, pid, hours)
	if tally != null and used > 0.0:
		var hid := Places.home_id(world, e)
		tally[hid] = float(tally.get(hid, 0.0)) + used
	return used


## Rounds of the craft `pid` by `d`'s member for up to `hours`, what they lack made or gathered first,
## the goods into the stores, until enough of them wait there. The hours used. (1.6: also what someone
## makes for its own sake, systems/longing.gd.)
static func make(world, defs, d, pid: String, hours: float, most := STOCK_MOST) -> float:
	var e = d.e
	var Smithing = Lazy.l("res://sim/systems/smithing.gd")
	var pd: Dictionary = defs.get_def("processes", pid)
	var used := 0.0
	var had := {}
	for i in pd.inputs:
		had[String(i.item)] = Inventory.count(e.inventory, String(i.item))
	while used < hours:
		if not _past_the_herd(world, defs, d, pd):
			break
		var before := {}
		for o in pd.outputs:
			before[String(o.item)] = Inventory.count(e.inventory, String(o.item))
		used += _ready_inputs(world, defs, d, pd, hours - used)
		if used >= hours:
			break
		var u: float = Smithing._forge_day(world, defs, e, d.home, d.store, pid, hours - used, d.supply, d.taken, true)
		if u <= 0.0:
			break
		used += u
		var full := false
		for item in before:   # what the round made (not their own tool) into the store it belongs in
			var n: int = Inventory.count(e.inventory, String(item)) - int(before[item])
			if n > 0:
				var into = Places.store_for(world, defs, e, d.home, String(item))
				if into == null and Places.room_for(defs, d.store, String(item)):
					into = d.store
				if into == null:
					full = true   # (no store at home takes it, or none has room: it stays in the pack, and no more is made. Was put in the day's store whatever it took: a granary held paper frames)
					continue
				Inventory.move(e.inventory, into.storage, String(item), n, Inventory.BEST)
		if full:
			break
		if Inventory.count(e.inventory, String(pd.outputs[0].item)) == int(before[String(pd.outputs[0].item)]) and u < 0.01:
			break
		if waiting(world, defs, d.home, String(pd.outputs[0].item), Places.members(world, Places.home_id(world, e)).size()) >= most:
			break
	_put_back(world, defs, d, had)
	return used


## 1.6: what was taken up for a round there was no time to finish goes back where others can come by it (one of the
## village carried the ore and the charcoal of an iron project about for days, and the smith had none to smelt).
static func _put_back(world, defs, d, had: Dictionary) -> void:
	for item in had:
		var n: int = Inventory.count(d.e.inventory, item) - int(had[item])
		if n <= 0:
			continue
		var into = Places.store_for(world, defs, d.e, d.home, item)
		if into == null and Places.room_for(defs, d.store, item):
			into = d.store
		if into != null:
			Inventory.move(d.e.inventory, into.storage, item, n, Inventory.BEST)


## 1.6: whether a round of `pd` leaves the herd the grain kept back for its winter (Livestock.herd_keep):
## counted afresh each round, as an afternoon's cooking could take the lot.
static func _past_the_herd(world, defs, d, pd: Dictionary) -> bool:
	var keep: Dictionary = Lazy.l("res://sim/systems/livestock.gd").herd_keep(world, defs, Places.home_id(world, d.e))
	return keep.is_empty() or pd.inputs.all(func(i): return not keep.has(String(i.item)) \
			or Inventory.count(d.e.inventory, String(i.item)) + Places.count_at(world, defs, d.home, String(i.item)) - int(keep[String(i.item)]) >= int(i.qty))


## 1.5 (smelter_iron): `have` less what the household's buildings wait for (Smithing.kept_for_plans).
static func _leave(have: Dictionary, kept: Dictionary) -> void:
	for item in kept:
		have[item] = maxi(0, int(have.get(item, 0)) - int(kept[item]))


## 1.2: the inputs of a round of `pd` the stores and pack lack that are made by a craft of the
## worker's (`source`: iron smelted from ore, the ore dug if the stores have none), made first, a round
## at a time while the hours last. The hours used.
static func _ready_inputs(world, defs, d, pd: Dictionary, hours: float, depth := DEPTH) -> float:
	var e = d.e
	var used := 0.0
	var kept: Dictionary = Lazy.l("res://sim/systems/smithing.gd").kept_for_plans(world, defs, d.home)
	for i in pd.inputs:
		var item := String(i.item)
		for k in 8:
			var have := {}
			for st in Places.stock(world, defs, d.home):
				have[String(st.item)] = int(have.get(String(st.item), 0)) + int(st.qty)
			_leave(have, kept)
			if Inventory.count(e.inventory, item) + int(have.get(item, 0)) >= int(i.qty) or used >= hours:
				break
			var src := source(world, defs, e, item, have, d.supply, d.home, depth)
			if src.is_empty() or String(src[1]) == "":
				break
			var cd: Dictionary = defs.get_def("processes", String(src[1]))
			if depth > 1:
				used += _ready_inputs(world, defs, d, cd, hours - used, depth - 1)   # (the charcoal burned before the iron is smelted)
				if used >= hours:
					break
			var before := Inventory.count(e.inventory, item) + Places.count_at(world, defs, d.home, item)
			var u: float = Smithing._forge_day(world, defs, e, d.home, d.store, String(src[1]), hours - used, d.supply, d.taken, true)
			used += u
			if Inventory.count(e.inventory, item) + Places.count_at(world, defs, d.home, item) <= before:
				break
	return used
