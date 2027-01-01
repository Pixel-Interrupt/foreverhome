extends RefCounted
## Favours and gifts (0.16, playtest: "need more ways to be friends with people; otherwise
## making friends is boring as hell").
##
## A **favour** answers what someone needs or is about: hungry or thirsty (or on their way
## to eat or drink), and you hand them food or water for nothing; out for firewood or to
## feed the fire, and you hand them the wood. They think more of you for it, most when
## they were going short. The same favour from the same person inside half a day is still
## taken, but counts for little.
##
## A **gift** is something made, given for nothing: a spear, a cape, torches. Never what
## was only picked or dug (berries, firewood, stone), and never food or drink (that is a
## favour, when they want it). The warmth is small, in proportion to what the thing is
## worth, and it wears thin: each gift counts for less while the last ones are remembered
## (the memory halves every GIFT_FADE_DAYS).
##
## 0.20: a favour can also be what someone is short of for what they're making, and work
## on another household's field is a hand lent (the harvest goes to their store).
##
## Both are remembered in the receiver's ai (free-form, saved): ai.favours
## {"<giver>:<what>": game time}, ai.gifts {"<giver>": {"sum": worth, "at": game time}}.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Movement := preload("res://sim/systems/movement.gd")   # 0.38 playtest: the road's pace, cart and all
const Trade := preload("res://sim/systems/trade.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Building := preload("res://sim/systems/building.gd")
const Places := preload("res://sim/systems/places.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Quality := preload("res://sim/systems/quality.gd")   # 0.30: a good or fine thing is more of a gift
const SIGHT := "res://sim/systems/sight.gd"   # 1.0 (help_by_need): how badly someone needs it

const FAVOUR_NEED := 9.0        # they were going short (past a need's first stage: weak, parched)
const FAVOUR_ERRAND := 5.0      # peckish, thirsty, or only on their way to it
const FAVOUR_AGAIN := 0.25      # of that, for the same favour again inside FAVOUR_REST
const FAVOUR_REST := Clock.DAY / 2
const FAVOUR_BACK := 2.0        # the giver warms to them a little too
const TOP_UP_BELOW := 70.0      # the level people start thinking about food and water at (ai.gd urgency)
const FUEL_QTY := 2             # logs handed over for a fire
const FOOD_FOR_STORE := 4       # portions handed to someone out gathering for the store
const FUEL_GOALS := ["tend_fire", "stock_firewood"]

const GIFT_PER_WORTH := 0.5     # opinion a point of plentiful worth
const GIFT_MAX := 6.0           # the most one gift can do, fresh
const GIFT_SCALE := 10.0        # remembered worth that halves the next gift's warmth
const GIFT_FADE_DAYS := 20      # the memory of past gifts halves in this long
const GIFT_BACK := 1.0
const GIFT_REFUSED_BELOW := -20.0   # thinking less of you than this, they take nothing from you

const VERBS := {"nutrition": "to eat", "hydration": "to drink"}

# Others' kindnesses (0.17): someone carrying food or water hands it to someone near who is
# really going short and has none, if they think well enough of them.
const HELP_WITHIN := 16         # tiles
const HELP_OPINION := 0.0       # anyone they don't dislike; or anyone of their own household
const STORE_SPARE := 10         # portions in their own store before they'll take from it for someone
const FETCH_QTY := 4
const HELP_KEEP := 2            # portions they must be carrying to spare any

# A friend calls (0.17): now and then a friend who lives elsewhere walks over to see the
# player, brings something from their store, and any word from beyond the map.
const CALL_CHANCE := 0.1        # a day, per friend with nothing else on (0.2 until the floor on regard kept every friend calling)
const CALL_REST := 6 * Clock.DAY
const CALL_SETS_OUT := 9 * Clock.HOUR
const CALL_LASTS := 9 * Clock.HOUR
const CALL_WARMTH := 3.0
const PRESENT_QTY := 3
# 0.45 (playtest: "Aldith walked halfway across the map from brackenford to a ruin just to
# tell me there was a trader on the road. Maybe reduce the radius"): a call is on the player
# at home. A friend sets out only to a home within CALL_MAX_TILES of their own, and keeps on
# only while the player is within CALL_HOME_REACH of home (or already within CALL_CLOSE of
# the caller): off in the wilds, the call is given up and word goes round by mouth instead.
const CALL_MAX_TILES := 160     # Brackenford to the homestead is ~150; Eastmere to the homestead ~260
const CALL_HOME_REACH := 40     # tiles from the middle of the player's home
const CALL_CLOSE := 40          # the caller is already this close: they come the last stretch
# 0.56 (systems/settling.gd): a partner who lives elsewhere calls oftener, after less rest, and
# from further off (they come for you, not for an errand); seeing each other keeps the bond.
const PARTNER_CALL_CHANCE := 0.3
const PARTNER_CALL_REST := 3 * Clock.DAY
const PARTNER_CALL_TILES := 2 * CALL_MAX_TILES


# --- favours -----------------------------------------------------------------------------

## What `giver` could do for `target` now: [{id, label, sub, why}] (`why` "" when it can
## be done; otherwise what's missing). `id` is a need's id, or "fuel".
static func favours(world, defs, giver, target) -> Array:
	var out := []
	if not target.alive or target.kind != "person" or target.id == giver.id:
		return out
	var goal := String(target.ai.get("goal", ""))
	for need in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", need)
		var prop := String(d.get("satisfied_by", ""))
		if prop == "" or d.change.driver == "exposure" or not VERBS.has(prop):
			continue
		var level: float = float(target.needs.get(need, 100.0))
		var stage: Dictionary = Needs.stage(d, level)
		var for_store: bool = prop == "nutrition" and goal == "gather_food" and stage.is_empty()
		if level >= TOP_UP_BELOW and stage.is_empty() and not for_store:
			continue
		var have := _carried(defs, giver, prop)
		var state: String = ("%s is %s." % [target.name, String(stage.get("label", "going short")).to_lower()]) if not stage.is_empty() \
				else ("%s is out gathering food for the store." % target.name) if for_store \
				else ("%s is getting ready %s." % [target.name, VERBS[prop]])
		out.append({"id": need, "label": "Give %s something %s" % [target.name, VERBS[prop]],
				"sub": "%s Yours, for nothing." % state, "why": "" if have > 0 else "You carry nothing %s." % VERBS[prop]})
	# Materials for a plan at their place (not at one you share): what you carry of what it still needs.
	var their_home := Places.home_id(world, target)
	if their_home != "" and their_home != Places.home_id(world, giver):
		for pl in world.plans:
			if String(world.map.place_at(Vector2i(pl.pos[0], pl.pos[1])).get("id", "")) != their_home:
				continue
			var need: Dictionary = Building.missing(defs, pl)
			if need.is_empty():
				continue
			var bring := {}
			for item in need:
				var n: int = mini(int(need[item]), Inventory.count(giver.inventory, item))
				if n > 0:
					bring[item] = n
			var what: String = defs.get_def("structures", pl.type).label.to_lower()
			out.append({"id": "plan:%d" % int(pl.id), "label": "Give %s what you carry for the %s" % [target.name, what],
					"sub": "The %s still needs %s. Yours, for nothing." % [what, Building.materials_words(defs, need)],
					"why": "" if not bring.is_empty() else "You carry none of what it needs (%s)." % Building.materials_words(defs, need)})
			break
	# What they're short of for the thing they're making (0.20): a smith's axe, winter clothes.
	var making := _making(defs, target, goal, world)
	if making != "":
		var md: Dictionary = defs.get_def("processes", making)
		var short := {}
		var bring := {}
		for inp in md.inputs:
			var n: int = int(inp.qty) - Inventory.count(target.inventory, inp.item)
			if n > 0:
				short[inp.item] = n
				var have: int = mini(n, Inventory.count(giver.inventory, inp.item))
				if have > 0:
					bring[inp.item] = have
		if not short.is_empty():
			var thing: String = String(defs.get_def("items", md.outputs[0].item).label).to_lower() if not md.outputs.is_empty() else String(md.label).to_lower()
			out.append({"id": "work:%s" % making, "label": "Give %s what they're short of for the %s" % [target.name, thing],
					"sub": "%s is after %s. Yours, for nothing." % [target.name, Building.materials_words(defs, short)],
					"why": "" if not bring.is_empty() else "You carry none of it (%s)." % Building.materials_words(defs, short)})
	if goal in FUEL_GOALS:
		var fuel := _fuel_item(defs, giver)
		out.append({"id": "fuel", "label": "Give %s wood for the fire" % target.name,
				"sub": "%s is seeing to the fire. Yours, for nothing." % target.name, "why": "" if fuel != "" else "You carry nothing that burns."})
	return out


## Does a favour ("" on success, else why not). The things change hands (the ledger doesn't
## move: nothing is made or lost); food and drink are had at once.
static func favour(world, defs, giver, target, id: String) -> String:
	if (target.pos - giver.pos).length() > 1.5:
		return "Go up to %s first." % target.name
	var found := {}
	for f in favours(world, defs, giver, target):
		if f.id == id:
			found = f
	if found.is_empty():
		return "%s doesn't need that just now." % target.name
	if found.why != "":
		return found.why
	var given := {}
	var short := false
	if id == "fuel":
		var item := _fuel_item(defs, giver)
		_hand(giver, target, item, FUEL_QTY, given)
	elif id.begins_with("work:"):
		var md: Dictionary = defs.get_def("processes", id.get_slice(":", 1))
		for inp in md.get("inputs", []):
			var n: int = int(inp.qty) - Inventory.count(target.inventory, inp.item)
			_hand(giver, target, inp.item, n, given)
	elif id.begins_with("plan:"):
		var pl = Building.get_plan(world, int(id.get_slice(":", 1)))
		if pl == null:
			return "That plan is gone."
		var need: Dictionary = Building.missing(defs, pl)
		for item in need:  # straight onto the plan: it holds what's brought
			var got: int = int(Inventory.take(giver.inventory, item, int(need[item])).qty)
			if got > 0:
				pl.delivered[item] = int(pl.delivered.get(item, 0)) + got
				given[item] = got
		if not given.is_empty():
			world.record("delivered", [giver.id], {"plan": pl.id, "items": given})
	else:
		var d: Dictionary = defs.get_def("needs", id)
		var prop := String(d.satisfied_by)
		var level: float = float(target.needs.get(id, 100.0))
		short = d.stages.find(Needs.stage(d, level)) >= 1  # past the first twinge: really going short
		var for_store: bool = Needs.stage(d, level).is_empty() and level >= TOP_UP_BELOW
		var gap: float = 100.0 - level
		var portions := 0
		# Smallest portions first, enough to fill them (or a few for the store).
		var stacks: Array = giver.inventory.filter(func(s): return float(defs.get_def("items", s.item).get("properties", {}).get(prop, 0.0)) > 0.0)
		stacks.sort_custom(func(a, b):
			var va: float = defs.get_def("items", a.item).properties[prop]
			var vb: float = defs.get_def("items", b.item).properties[prop]
			return va < vb or (va == vb and a.item < b.item))
		# 0.26: someone other than the player gives a day's worth at most, and no more than half
		# of what they carry (a trader once handed a starving stranger all thirty of his road
		# rations). The player gives what it takes: that is theirs to decide.
		var day_cap: float = Raids.per_day_food(defs) if giver.id != world.pc else 1e9
		var may_give: int = (_carried(defs, giver, prop) + 1) / 2 if giver.id != world.pc else 1 << 30
		var given_worth := 0.0
		for s in stacks.duplicate():
			var v: float = defs.get_def("items", s.item).properties[prop]
			var n := 0
			while n < int(s.qty) and portions < may_give and given_worth < day_cap and (gap > v / 2.0 or (for_store and portions < FOOD_FOR_STORE)):
				given_worth += v
				n += 1
				portions += 1
				gap -= v
			if n == 0 and given.is_empty() and portions == 0:
				n = 1  # always at least something
				portions = 1
				gap -= v
			_hand(giver, target, s.item, n, given)
		_have(world, defs, target, id, prop)
	if given.is_empty():
		return "You carry nothing for that."
	var key := "%d:%s" % [giver.id, id]
	var seen: Dictionary = target.ai.get("favours", {})
	var again := _favour_again(world, giver, target, id)
	var warmth := _warmth_for(short, again)
	seen[key] = world.time
	target.ai["favours"] = seen
	Social.shift(world, target.id, giver.id, warmth)
	Social.shift(world, giver.id, target.id, FAVOUR_BACK * (FAVOUR_AGAIN if again else 1.0))
	Social.add_moodlet(world, target, 4.0, 6.0, "a kindness")
	Social.practised(defs, giver, Social.KINDNESS_PRACTICE)
	world.record("favour", [giver.id, target.id], {"what": id, "items": given, "warmth": warmth, "short": short}, short)
	return ""


static func _favour_again(world, giver, target, id: String) -> bool:
	return world.time - int(target.ai.get("favours", {}).get("%d:%s" % [giver.id, id], -FAVOUR_REST)) < FAVOUR_REST


static func _warmth_for(short: bool, again: bool) -> float:
	return (FAVOUR_NEED if short else FAVOUR_ERRAND) * (FAVOUR_AGAIN if again else 1.0)


## 1.6 (kindness_ideas): what favour `id` would do for `target`'s regard of `giver` now (favour's own sum).
static func favour_warmth(world, defs, giver, target, id: String) -> float:
	var short := false
	if defs.has("needs", id):   # going short, past the need's first stage, counts for more
		var d: Dictionary = defs.get_def("needs", id)
		short = d.stages.find(Needs.stage(d, float(target.needs.get(id, 100.0)))) >= 1
	return _warmth_for(short, _favour_again(world, giver, target, id))


## The process someone is gathering for, by what they're about: the settlement's axe, or
## their winter clothes ("" otherwise).
static func _making(defs, e, goal: String, world = null) -> String:
	if goal in ["smith", "make_tool"] and world != null:   # 0.54.2: the household's tool, or the smith's job
		var Places = Lazy.l("res://sim/systems/places.gd")
		var home: Rect2i = Places.home_area(world, e)
		var store = Places.store(world, defs, e, home)
		if store == null:
			return ""
		if goal == "make_tool":
			var Tools = Lazy.l("res://sim/systems/tools.gd")
			var tj: String = Tools.job(world, defs, e, home, store, "need")
			return tj if tj != "" else Tools.job(world, defs, e, home, store, "better")
		return Lazy.l("res://sim/systems/smithing.gd").job(world, defs, e, home, store)
	if goal == "smith":
		return Lazy.l("res://sim/systems/smithing.gd").tool_process(defs, "axe")
	if goal == "stock_clothes":
		return Lazy.l("res://sim/systems/ai.gd").clothing_process(defs, e, world)
	return ""


# --- a hand in someone else's field (0.20) --------------------------------------------------

const HAND_HARVEST := 3.0       # what each of the household thinks of a round's harvest brought in for them
const HAND_TEND := 2.0          # ...of a round's sowing or tending
const HAND_DAY_CAP := 6.0       # the most a day's help earns from each of them

## The place whose field this is, if it isn't the worker's own home ("" otherwise).
static func others_field(world, e, f: Dictionary) -> String:
	var owner := String(world.map.place_at(Vector2i(f.pos[0], f.pos[1])).get("id", ""))
	return owner if owner != "" and owner != Places.home_id(world, e) else ""


## Work done on another household's field: each of them thinks the better of the worker
## (up to HAND_DAY_CAP a day each). 0.99 (chores_regard): `by` (when not -1) what this hand is
## worth to each of them, and `work` what it was ("water", "firewood", "food", "fodder", "fire").
static func lent_a_hand(world, e, place_id: String, harvest: bool, by_given := -1.0, work := "") -> void:
	var by: float = by_given if by_given >= 0.0 else (HAND_HARVEST if harvest else HAND_TEND)
	var day: int = Clock.day(world.time)
	var any := false
	for m in Raids.members(world, place_id):
		if m.id == e.id or not m.alive:
			continue
		var seen: Dictionary = m.ai.get("helped", {})
		var rec: Array = seen.get(str(e.id), [day, 0.0])
		if int(rec[0]) != day:
			rec = [day, 0.0]
		var add: float = minf(by, HAND_DAY_CAP - float(rec[1]))
		if add <= 0.0:
			continue
		var total: float = float(rec[1]) + add
		rec[1] = int(total) if is_equal_approx(total, roundf(total)) else total   # (a whole number is kept whole: a save brings 2.0 back as 2, and the reload must match)
		seen[str(e.id)] = rec
		m.ai["helped"] = seen
		Social.shift(world, m.id, e.id, add)
		any = true
	world.record("lent_a_hand", [e.id], {"place": place_id, "work": work if work != "" else ("harvest" if harvest else "tend"), "thanked": any}, any)


# --- another household's chores, unasked (0.99) -------------------------------------------------

## 0.99 (chores_regard; the designer: "Doing another household's chores unasked counts as a hand
## lent (warms the household, the daily cap): water, firewood, or food put in their store as theirs
## (not kept for you), feeding their fire, feeding or caring for their animals"). Each is
## `lent_a_hand` (HAND_TEND for a full load, less for less; the household's HAND_DAY_CAP a day, the
## same `ai.helped` record), so a chore and a field's work share the day's cap:
##  - stored as theirs (any `store` at their store, Commands; designer 2026-12-22: always, not the 0.22 `kept`): water, firewood,
##    food, or what their animals eat (since 0.79 kept animals feed themselves from the stores, so
##    fodder in their store is feeding their animals), CHORE_LOAD of it for a full hand;
##  - their fire fed (Fire.feed, anyone's: a hearth, a forge, a torch of theirs), FIRE_LOAD logs;
##  - villagers too (`neighbourly`): once a day a place short of firewood or food may be brought a
##    load of it from a neighbour village's stores by one of its people, the same thanks.
## Ties and cost: Kindness.lent_a_hand and its cap, Theft.owner's rule for whose a store is, Fire.feed,
## Services' daily serving minute for the villagers (no new clock), Places.food_at. A dictionary
## look per store or fire fed by hand; the villagers' half once a day a place, a scan of the
## people only for a place short of something.
const CHORE_LOAD := 4
const FIRE_LOAD := 2

## The chore that `item` put in `place_id`'s store is: "firewood", "water", "fodder" (an animal of
## theirs eats it), "food", or "" (anything else is a gift of goods, not a chore).
static func chore_of(world, defs, place_id: String, item: String) -> String:
	if not defs.has("items", item):
		return ""
	var props: Dictionary = defs.get_def("items", item).get("properties", {})
	if float(props.get("fuel", 0.0)) > 0.0:
		return "firewood"
	if float(props.get("hydration", 0.0)) > 0.0 and float(props.get("nutrition", 0.0)) <= 0.0:
		return "water"
	var Livestock = Lazy.l("res://sim/systems/livestock.gd")
	var kinds := {}
	for a in Livestock.owned(world, place_id):
		kinds[String(a.animal)] = true
	for k in kinds:
		for pid in Livestock.feed_processes(defs, String(k)):
			for i in defs.get_def("processes", pid).get("inputs", []):
				if String(i.item) == item:
					return "fodder"
	return "food" if float(props.get("nutrition", 0.0)) > 0.0 else ""


## The household a thing at `pos` belongs to, if not `e`'s own and someone else lives there ("" otherwise).
static func theirs_at(world, e, pos: Vector2i) -> String:
	var place := String(world.map.place_at(pos).get("id", ""))
	if place == "" or place == Places.home_id(world, e):
		return ""
	for m in Raids.members(world, place):
		if m.alive and m.id != e.id:
			return place
	return ""


## `e` put `qty` of `item` into a store of `place_id`, as theirs: a hand lent, by the load.
static func stored_for(world, defs, e, place_id: String, item: String, qty: int) -> void:
	var kind := chore_of(world, defs, place_id, item)
	if kind == "" or qty <= 0 or place_id == "":
		return
	lent_a_hand(world, e, place_id, false, HAND_TEND * minf(1.0, float(qty) / CHORE_LOAD), kind)


## `e` fed `fed` fuel to fire `f` (Fire.feed): another household's, a hand lent.
static func fed_their_fire(world, e, f: Dictionary, fed: int) -> void:
	if fed <= 0 or e.kind != "person":
		return
	var place := theirs_at(world, e, Vector2i(int(f.pos[0]), int(f.pos[1])))
	if place != "":
		lent_a_hand(world, e, place, false, HAND_TEND * minf(1.0, float(fed) / FIRE_LOAD), "fire")


## 0.99 (chores_regard, parity): a place's day (Services' serving minute, live): short of firewood or
## food (under NEIGHBOUR_SHORT days a head), one of a neighbour village (Services' `npc_reach`, free,
## not of a band, thinking no ill of them) whose home has twice that to spare carries a load of it
## (CHORE_LOAD) from their stores into this place's, as theirs, NEIGHBOUR_CHANCE of the time: a hand
## lent, as the player's is. Off the map, as the serving neighbour's game is.
const NEIGHBOUR_SHORT := 2.0
const NEIGHBOUR_CHANCE := 0.5
const SHORT_PROPS := [["fuel", "firewood"], ["nutrition", "food"]]

static func neighbourly(world, defs, pid: String) -> void:
	var members: Array = Raids.members(world, pid).filter(func(m): return m.alive and m.kind == "person")
	if members.is_empty() or not world.place_ids.has(pid):
		return
	var area := Places.area(world, pid)
	var Sight = Lazy.l("res://sim/systems/sight.gd")
	var per: float = Sight._per_day(defs) * members.size()
	var want := ""
	for pk in SHORT_PROPS:
		var a_day: float = per if pk[0] == "nutrition" else _fuel_a_day(defs, members.size())
		if Places.food_at(world, defs, area, String(pk[0])) < NEIGHBOUR_SHORT * a_day:
			want = String(pk[0])
			break
	if want == "" or world.rng.randf() >= NEIGHBOUR_CHANCE:
		return
	var reach := int(Lazy.l("res://sim/systems/services.gd").cfg(defs).get("npc_reach", 0))
	var at: Vector2i = area.get_center()
	var helper = null
	var from_store = null
	var item := ""
	var homes := {}   # a neighbour home: its store and item, or null (looked at once)
	for o in world.living_people():
		if o.kind != "person" or not o.alive or o.id == world.pc or o.hostile or o.in_break or o.ai.has("trader") or o.ai.has("raid") or o.ai.has("commit") or o.ai.has("undead"):
			continue
		var oh := Places.home_id(world, o)
		if oh == "" or oh == pid or not world.place_ids.has(oh) or Places.is_group_home(oh) or Lazy.l("res://sim/systems/groups.gd").group_of(world, o) != null:
			continue
		if Sight._dist(at, Places.area(world, oh).get_center()) > reach or Social.opinion(world, members[0].id, o.id) < 0.0:
			continue
		if not homes.has(oh):
			homes[oh] = _spare_load(world, defs, oh, want)
		if homes[oh] == null:
			continue
		helper = o
		from_store = homes[oh][0]
		item = String(homes[oh][1])
		break
	if helper == null:
		return
	var into = Places.lay_in(world, defs, members[0], area, item)
	if into == null:
		return
	var got: int = int(Inventory.move(from_store.storage, into.storage, item, CHORE_LOAD).qty)
	if got > 0:
		stored_for(world, defs, helper, pid, item, got)


## About a day's firewood for a household of `n`, in fuel (a log is 1: a hearth burns 0.1-0.15 an
## hour), the hearth's and a little more a head.
static func _fuel_a_day(_defs, n: int) -> float:
	return 2.0 + 0.5 * float(n)


## A neighbour home's store and the item it could spare a load of (`prop` past twice the short
## mark for its own people), or null.
static func _spare_load(world, defs, home: String, prop: String):
	var n: int = maxi(1, Raids.members(world, home).size())
	var Sight = Lazy.l("res://sim/systems/sight.gd")
	var a_day: float = Sight._per_day(defs) * n if prop == "nutrition" else _fuel_a_day(defs, n)
	var area := Places.area(world, home)
	if Places.food_at(world, defs, area, prop) < 2.0 * NEIGHBOUR_SHORT * a_day:
		return null
	for s in Places.stores(world, defs, area):
		for st in s.storage:
			var d: Dictionary = defs.get_def("items", String(st.item))
			if float(d.get("properties", {}).get(prop, 0.0)) > 0.0 and int(st.qty) >= CHORE_LOAD and not String(st.item).ends_with("_seed") and not "seed" in d.get("tags", []):
				return [s, String(st.item)]
	return null


## 0.46 (the player, on a granary their new character finished for the homestead: "I don't think I
## got any regard from the homesteaders, maybe I did"): a building finished for a household
## (raised at home or on its outskirts: Building.of_home) is thanked by each of the others there.
## 0.84 (the designer: "regard should improve proportional to how much I spend on building
## something for another village. if I spend 20 mins finishing a field vs a day on a granary I
## should get more regard for the latter"): not the finisher by the building's size, but each who
## put work into it and isn't of that household, by their own share (Building.hand: the plan's
## `hands`): BUILT_PER_HOUR a labour-hour of theirs, the materials they brought counted as hours at
## BUILT_WORTH_HOUR plentiful worth an hour, up to BUILT_MOST (a day's work, ~10 h, is ~10; a whole
## granary on your own the most), nothing under BUILT_LEAST. Housemates building for their own
## household are not thanked by it (the household's work is shared: systems/share.gd). Anyone,
## the player or not (NPCs of one village building for another the same). Labour from before the
## plan kept hands is nobody's. Not a grave (the burial is its own thanks) nor a bridge's sections.
## Live and in the day step alike. Fills `data` (the `built` event's): `thanked` how many were
## thanked, `place`, and `pc` the regard to the player (rounded, at least 1) when they were.
## Returns the place id when anyone was thanked, else "".
const BUILT_PER_HOUR := 1.0
const BUILT_WORTH_HOUR := 6.0    # plentiful worth of materials brought that counts as an hour's work
const BUILT_MOST := 12.0
const BUILT_LEAST := 0.25

## The regard a share earns: `seconds` of labour (at the builder's capacity) and `worth` brought.
static func built_regard(seconds: float, worth: float) -> float:
	var by: float = minf(BUILT_MOST, (seconds / Clock.HOUR + worth / BUILT_WORTH_HOUR) * BUILT_PER_HOUR)
	return by if by >= BUILT_LEAST else 0.0


static func built_for(world, defs, _e, plan: Dictionary, data: Dictionary = {}) -> String:   # (`_e` the finisher: thanked by their share like anyone)
	var d: Dictionary = defs.get_def("structures", String(plan.type))
	if bool(d.get("grave", false)) or d.has("bridge") or bool(d.get("makeshift", false)):
		return ""   # (1.1 camp_no_border: nobody is thanked for a campfire or a tent: Places.makeshift)
	var hands: Dictionary = plan.get("hands", {})
	if hands.is_empty():
		return ""
	var Building = Lazy.l("res://sim/systems/building.gd")
	for p in world.map.places:
		if not Building.of_home(world, plan, p.area):
			continue
		var pid := String(p.id)
		var members: Array = Raids.members(world, pid).filter(func(m): return not m.ai.has("undead"))
		var thanked := 0
		for k in hands:
			var c = world.entities.get(int(k))
			if c == null or not c.alive or c.kind != "person" or Places.home_id(world, c) == pid:
				continue
			var by := built_regard(float(hands[k][0]), float(hands[k][1]))
			if by <= 0.0:
				continue
			var any := false
			for m in members:
				if m.id != c.id:
					Social.shift(world, m.id, c.id, by)
					any = true
			if any:
				thanked += 1
				if c.id == world.pc:
					data["pc"] = maxi(1, roundi(by))
		if thanked > 0:
			data["thanked"] = thanked
			data["place"] = pid
			return pid
		return ""
	return ""


# --- the day step (0.20) ------------------------------------------------------------------------

const DAY_CHANCE := 0.25        # a day, per settlement of two or more: one of them does another a kindness

## A settlement's day with nobody watching (Chronicle): now and then one of its people does
## another a small kindness, and they think the better of each other for it. No goods move
## (a household shares its store); it is the regard that the years add up.
static func day_step(world, members: Array) -> void:
	if members.size() < 2 or world.rng.randf() >= DAY_CHANCE:
		return
	var a = members[world.rng.randi_range(0, members.size() - 1)]
	var b = members[world.rng.randi_range(0, members.size() - 2)]
	if b == a:
		b = members[members.size() - 1]
	if a.in_break or b.in_break:
		return
	Social.shift(world, b.id, a.id, FAVOUR_ERRAND)
	Social.shift(world, a.id, b.id, FAVOUR_BACK)


# --- gifts -------------------------------------------------------------------------------

static var _made := {}       # item -> true: the output of a craft with inputs (fixed by the data)
static var _made_defs = null

## Whether an item can be a gift: made by hand from other things (or sung from a tree), and not food or drink.
static func giftable(defs, item: String) -> bool:
	if _made_defs != defs:
		_made_defs = defs
		_made = {}
		for pid in defs.ids("processes"):
			var p: Dictionary = defs.get_def("processes", pid)
			if String(p.get("kind", "")) != "craft" or (p.inputs.is_empty() and not p.has("sung")) or Farming.is_crop_work(p) or p.has("animal_work"):   # (0.99, gift_oaksung: a thing sung from a tree is made too, though it takes no materials)
				continue
			for o in p.outputs:
				_made[o.item] = true
	if not _made.has(item):
		return false
	var props: Dictionary = defs.get_def("items", item).get("properties", {})
	for prop in VERBS:
		if float(props.get(prop, 0.0)) > 0.0:
			return false
	return true


## What `giver` carries that could be given: [[item, qty, warmth now, grade]] (0.30: a
## good or fine thing is its own line, and means more).
static func gifts(world, defs, giver, target) -> Array:
	var out := []
	for s in giver.inventory:
		if giftable(defs, s.item):
			out.append([s.item, int(s.qty), warmth_of(world, defs, giver, target, s.item, int(s.get("q", 0)), Inventory.en_of(s)), int(s.get("q", 0)), Inventory.en_of(s)])   # 0.64: and its enchantment ({} none)
	return out


## What one of `item` would do for `target`'s opinion of `giver` now: by its plentiful
## worth, capped, and thinned by the gifts still remembered.
static func warmth_of(world, defs, giver, target, item: String, q := 0, en: Dictionary = {}) -> float:
	# 0.30: a quarter more a grade, and past the cap too (a fine iron spear is more of a
	# gift than a plain one, though both are at the most a plain thing can mean).
	var raw: float = minf(GIFT_MAX, GIFT_PER_WORTH * Trade.base_worth(defs, item)) * Quality.worth_mult(q) * Lazy.l("res://sim/systems/enchant.gd").worth_mult(world, defs, en)   # 0.64: an enchanted one, more
	return raw / (1.0 + _remembered(world, giver, target) / GIFT_SCALE)


static func _remembered(world, giver, target) -> float:
	var g: Dictionary = target.ai.get("gifts", {}).get(str(giver.id), {})
	if g.is_empty():
		return 0.0
	var days: float = float(world.time - int(g.at)) / float(Clock.DAY)
	return float(g.sum) * pow(0.5, days / float(GIFT_FADE_DAYS))


## Gives one of `item` ("" on success, else why not). `q` names the grade to give (0.30);
## -1 is the plainest carried.
static func gift(world, defs, giver, target, item: String, q := -1, en = null) -> String:   # 0.64: `en` which enchantment (Inventory.en_matches: null any, the unenchanted first; "" none; a spell id)
	if not target.alive or target.kind != "person" or target.id == giver.id:
		return "Give it to whom?"
	if (target.pos - giver.pos).length() > 1.5:
		return "Go up to %s first." % target.name
	if target.action != null and target.action.type == "sleep":
		return "%s is asleep." % target.name
	if not defs.has("items", item) or Inventory.count(giver.inventory, item) < 1:
		return "You aren't carrying that."
	if q >= 0 and Inventory.count_grade(giver.inventory, item, q) < 1:
		return "You aren't carrying one like that."
	var have_en: Dictionary = {}
	if en != null:
		var found := false
		for s in giver.inventory:
			if String(s.item) == item and (q < 0 or int(s.get("q", 0)) == q) and Inventory.en_matches(Inventory.en_of(s), en):
				found = true
				have_en = Inventory.en_of(s)
				if q < 0:
					q = int(s.get("q", 0))
				break
		if not found:
			return "You aren't carrying one like that."
	if q < 0:
		for g in [0, 1, 2]:
			if Inventory.count_grade(giver.inventory, item, g) > 0:
				q = g
				break
	if not giftable(defs, item):
		return "A gift is something made: %s is not." % String(defs.get_def("items", item).label).to_lower()
	if Social.opinion(world, target.id, giver.id) < GIFT_REFUSED_BELOW:
		return "%s won't take anything from you." % target.name
	var warmth := warmth_of(world, defs, giver, target, item, q, have_en)
	var all: Dictionary = target.ai.get("gifts", {})
	all[str(giver.id)] = {"sum": _remembered(world, giver, target) + Trade.base_worth(defs, item) * Quality.worth_mult(q) * Lazy.l("res://sim/systems/enchant.gd").worth_mult(world, defs, have_en), "at": world.time}
	target.ai["gifts"] = all
	var moved := Inventory.move(giver.inventory, target.inventory, item, 1, q, en if en == null else have_en)
	Social.shift(world, target.id, giver.id, warmth)
	Social.shift(world, giver.id, target.id, GIFT_BACK)
	Social.add_moodlet(world, target, 3.0, 12.0, "a gift")
	Social.practised(defs, giver, Social.KINDNESS_PRACTICE)
	var gift_data := {"item": item, "warmth": warmth}
	if q > 0:
		gift_data["q"] = q
	var en_moved: Dictionary = moved.parts[0][3] if not moved.parts.is_empty() else {}
	if not en_moved.is_empty():
		gift_data["en"] = String(en_moved.id)   # 0.64
	Lazy.l("res://sim/systems/outlaws.gd").shared(world, Places.home_id(world, giver), Places.home_id(world, target))   # 1.5
	world.record("gift", [giver.id, target.id], gift_data, true)
	return ""


# --- helpers -----------------------------------------------------------------------------

static func _carried(defs, e, prop: String) -> int:
	var n := 0
	for s in e.inventory:
		if float(defs.get_def("items", s.item).get("properties", {}).get(prop, 0.0)) > 0.0:
			n += int(s.qty)
	return n


## The plainest thing that burns in someone's pack (the least fuel a piece), or "".
static func _fuel_item(defs, e) -> String:
	var best := ""
	var best_v := INF
	for s in e.inventory:
		var v: float = float(defs.get_def("items", s.item).get("properties", {}).get("fuel", 0.0))
		if v > 0.0 and (v < best_v or (v == best_v and s.item < best)):
			best = s.item
			best_v = v
	return best


## Moves up to `qty` of an item from one pack to another, keeping its freshness.
static func _hand(from, to, item: String, qty: int, given: Dictionary) -> void:
	if item == "" or qty <= 0:
		return
	var got: Dictionary = Inventory.take(from.inventory, item, qty)
	if int(got.qty) <= 0:
		return
	Inventory.give(to.inventory, item, got)
	given[item] = int(given.get(item, 0)) + int(got.qty)


## They eat or drink what they were handed, as anyone does with what they carry.
static func _have(world, defs, e, need: String, prop: String) -> void:
	var used := {}
	for s in e.inventory:
		var v: float = float(defs.get_def("items", s.item).get("properties", {}).get(prop, 0.0))
		if v <= 0.0:
			continue
		while int(s.qty) > 0 and float(e.needs[need]) + v / 2.0 <= 100.0:
			s.qty -= 1
			world.ledger_change(s.item, -1)
			e.needs[need] = minf(100.0, float(e.needs[need]) + v)
			used[s.item] = int(used.get(s.item, 0)) + 1
	e.inventory = e.inventory.filter(func(s): return int(s.qty) > 0)
	if not used.is_empty():
		if prop == "nutrition":   # 0.39: for Comfort's variety
			for item in used:
				Lazy.l("res://sim/systems/comfort.gd").ate(world, e, String(item))
		world.record("satisfied", [e.id], {"need": need, "used": used})


# --- others' kindnesses ------------------------------------------------------------------------

## 1.0 (help_by_need; the designer, 2026-12-23: "Helping others is scored by how badly the other needs
## it (a dying neighbour comes before every chore and all but your own emergencies; a peckish one barely
## registers), in place of the flat score that let a harvest beat feeding a starving neighbour"): the AI's
## pull to help is HELP_PER_U x the other's urgency on the reading's scale (Sight.stage_urgency): a
## peckish neighbour 0.09 (just over idling, 0.05), one weak from hunger or thirst 0.45 (over the
## harvest's 0.4 and the household's wants), one starving or dehydrating 0.86 (over every chore: the
## hearth going out in the cold is 0.65; under one's own deadly need, 1.2 and up, a fire to fight, 1.1,
## and a raid, 1.5). Among several, the worst off first, then the nearest.
const HELP_PER_U := 0.9

static func help_score(u: float, kindly := false) -> float:   # (1.6, long_to_be_loved: sooner by somebody who longs to be thought well of; no more than the starving get from anyone)
	return HELP_PER_U * u if not kindly else maxf(HELP_PER_U * u, minf(HELP_PER_U * u * Lazy.l("res://sim/systems/wishes.gd").KIND_HELPS, 0.86))


## Someone near `e` it would hand food or water to now: {"target": id, "what": need, "fetch", "u"},
## or {}. (The bubble only: away from the player a household shares its store, and nobody goes
## short beside a full one.) 1.0: anyone in a stage of the need (the peckish too, weighed little),
## the worst off first (`u`, Sight.stage_urgency), then the nearest.
static func to_help(world, defs, e) -> Dictionary:
	if e.tier != 1 or e.in_break or e.pos == null:
		return {}
	var home := Places.home_id(world, e)
	var store = _own_store(world, defs, e)
	var near = null   # 0.49 (speed): who could be helped at all, found once for every need (it was a scan of everyone alive per need)
	var out := {}
	for need in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", need)
		var prop := String(d.get("satisfied_by", ""))
		if not VERBS.has(prop) or float(e.needs.get(need, 100.0)) < TOP_UP_BELOW:
			continue
		# 0.24: what they carry, or what their own store can spare (they fetch it: act_help).
		var carried: bool = _carried(defs, e, prop) >= HELP_KEEP
		if not carried and (store == null or _stored(defs, store, prop) < STORE_SPARE):
			continue
		var best = null
		var best_d := 1e9
		var best_u := 0.0
		if near == null:
			near = []
			for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
				if o.tier != 1 or o == e or o.kind != "person" or not o.alive or o.pos == null or o.hostile or o.in_break:
					continue
				if o.action != null and o.action.type == "sleep":
					continue
				var od: float = (Vector2(o.pos) - Vector2(e.pos)).length()
				if od <= HELP_WITHIN:
					near.append([o, od])
		for od in near:
			var o = od[0]
			var dist: float = od[1]
			var u: float = Lazy.l(SIGHT).stage_urgency(Needs.stage(d, float(o.needs.get(need, 100.0))))
			if u <= 0.0 or u < best_u or (u == best_u and dist >= best_d) or _carried(defs, o, prop) > 0:
				continue
			# Someone with their own store to eat from doesn't need it brought (unless it's bare).
			var theirs = _own_store(world, defs, o)
			var at_home: bool = theirs != null and maxi(absi(int(theirs.pos[0]) - o.pos.x), absi(int(theirs.pos[1]) - o.pos.y)) <= HELP_WITHIN
			if theirs != null and theirs != store and at_home and _stored(defs, theirs, prop) > 0:
				continue  # (away from home it's no use to them)
			if theirs != null and theirs == store and not carried:
				continue  # the same store: they can reach it as well as the giver can
			if Social.opinion(world, e.id, o.id) < HELP_OPINION and not (home != "" and home == Places.home_id(world, o)):
				continue
			if world.time - int(o.ai.get("favours", {}).get("%d:%s" % [e.id, need], -FAVOUR_REST)) < FAVOUR_REST:
				continue
			best = o
			best_d = dist
			best_u = u
		if best != null and best_u > float(out.get("u", 0.0)):
			out = {"target": best.id, "what": need, "fetch": not carried, "u": best_u}
	return out


## Their household's store (null for someone with no home, or a home with none).
static func _own_store(world, defs, e):
	var area := Places.home_area(world, e)
	return Places.store(world, defs, e, area) if area.size != Vector2i.ZERO else null


static func _stored(defs, store, prop: String) -> int:
	var n := 0
	for st in store.storage:
		if float(defs.get_def("items", st.item).get("properties", {}).get(prop, 0.0)) > 0.0:
			n += int(st.qty)
	return n


## The AI's "kindness" goal: fetch it from the store if they aren't carrying it, walk over,
## and hand it to them.
static func act_help(world, defs, e) -> bool:
	var h := to_help(world, defs, e)
	if h.is_empty():
		return false
	var o = world.entities[int(h.target)]
	if bool(h.fetch):
		var store = _own_store(world, defs, e)
		var prop := String(defs.get_def("needs", String(h.what)).satisfied_by)
		if Lazy.l("res://sim/systems/fire.gd").touches(defs, store, e.pos):
			for st in store.storage.duplicate():
				if float(defs.get_def("items", st.item).get("properties", {}).get(prop, 0.0)) > 0.0:
					Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "take", "item": st.item, "qty": mini(int(st.qty), FETCH_QTY), "who": e.id, "ai": true})
					return true
			return false
		var beside := Places.free_beside(world, Rect2i(store.pos[0], store.pos[1], 1, 1), e.pos)
		return beside.x >= 0 and _walk(world, defs, e, beside)
	if (o.pos - e.pos).length() <= 1.5:
		favour(world, defs, e, o, String(h.what))
		return true
	var spot := Places.by_person(world, defs, o.pos, e.pos, e)   # 1.6 (come_inside)
	if spot.x < 0:
		return false
	return _walk(world, defs, e, spot)


static func _walk(world, defs, e, to: Vector2i) -> bool:
	return Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "walk_to", "x": to.x, "y": to.y, "who": e.id, "ai": true}) == ""


# --- one village to another (0.24) -------------------------------------------------------------

const ALMS_PLENTY_DAYS := 8.0   # a store with this many days of food a head has some to spare (20 at first: no village ever had it)
const ALMS_SHORT_DAYS := 2.0    # a store with less than this a head is going short
const ALMS_DAYS := 3.0          # what is sent: this many days for those going short
const ALMS_SHARE := 0.25        # ...but no more than this much of the giver's store
const ALMS_REST := 5 * Clock.DAY
const ALMS_WARMTH := 4.0        # what each of the fed thinks of each of the givers for it

## Once a day (live and in the day step): a settlement with plenty sends food to one that is
## going short (the census: Eastmere empty while Brackenford sat on four hundred). The
## nearest giver, a parcel at a time, no more than once every ALMS_REST to the same place;
## the fed think the better of the givers. Not to or from the player's own home: that is
## the player's to give (a favour) or ask for (a trade). The goods move store to store.
## 1.5 (banditry_drivers): a village under a greedy head wants twice as much put by before it gives any away.
static func _tight(world, defs, pid: String) -> float:
	var h = Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, pid)
	return 2.0 if h != null and Lazy.l("res://sim/systems/traits.gd").has(defs, h, "greedy") else 1.0


static func alms(world, defs) -> void:
	var per_day: float = Raids.per_day_food(defs)
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var pc = world.pc_entity()
	var pc_home := Places.home_id(world, pc) if pc != null else ""
	var places := []   # [id, store, members, food]
	for p in world.map.places:
		if String(p.id) == pc_home or not world.place_ids.has(p.id):
			continue
		var members: Array = Raids.members(world, String(p.id)).filter(func(m): return m.alive)
		var store = Places.fullest_store(world, defs, p.area)   # 0.38: the village's food is all its stores'
		if members.is_empty() or store == null:
			continue
		places.append([String(p.id), store, members, Places.food_at(world, defs, p.area), Vector2(p.area.get_center())])
	for needy in places:
		if float(needy[3]) >= ALMS_SHORT_DAYS * per_day * needy[2].size():
			continue
		var to_store = needy[1]
		if world.time - int(to_store.get("alms_at", -ALMS_REST)) < ALMS_REST:
			continue
		var best = null
		for giver in places:
			if giver == needy or float(giver[3]) < ALMS_PLENTY_DAYS * per_day * giver[2].size() * _tight(world, defs, String(giver[0])):
				continue
			if best == null or (giver[4] as Vector2).distance_to(needy[4]) < (best[4] as Vector2).distance_to(needy[4]):
				best = giver
		if best == null:
			continue
		var want: float = minf(ALMS_DAYS * per_day * needy[2].size(), float(best[3]) * ALMS_SHARE)
		var slots: int = int(defs.get_def("structures", to_store.type).storage.slots)
		var sent := {}
		for st in best[1].storage.duplicate():
			var v: float = float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0))
			if v <= 0.0 or want <= 0.0:
				continue
			if (Inventory.count(to_store.storage, st.item) == 0 and to_store.storage.size() >= slots) or not Places.accepts(defs, to_store, st.item):
				continue   # (0.40: the needy's fullest store may be a granary: grain only)
			var n: int = mini(int(st.qty), int(ceil(want / v)))
			var got: Dictionary = Inventory.take(best[1].storage, st.item, n)
			Inventory.give(to_store.storage, st.item, got)
			sent[st.item] = int(got.qty)
			want -= v * int(got.qty)
		if sent.is_empty():
			continue
		to_store["alms_at"] = world.time
		best[3] = Places.food_at(world, defs, Places.area(world, String(best[0])))
		for m in needy[2]:
			for g in best[2]:
				Social.shift(world, m.id, g.id, ALMS_WARMTH)
		Lazy.l("res://sim/systems/outlaws.gd").shared(world, String(best[0]), String(needy[0]))   # 1.5: not stingy
		world.record("alms", [], {"from": best[0], "to": needy[0], "items": sent}, true)


# --- a friend calls -----------------------------------------------------------------------------

## Once a day: maybe one friend from another place decides to call on the player today.
static func day(world, defs) -> void:
	if world.skipping:
		return
	var pc = world.pc_entity()
	if pc == null or not pc.alive or pc.pos == null:
		return
	var pc_home := Places.home_id(world, pc)
	var friends := []
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		var id: int = e.id
		if e.kind != "person" or not e.alive or id == world.pc:
			continue
		if e.ai.has("calling"):
			return  # one caller at a time
		var partner: bool = not Social.bonds_between(world, pc.id, id, "partner").is_empty()
		if (Social.bonds_between(world, pc.id, id, "friend").is_empty() and not partner) or Social.opinion(world, id, pc.id) < 30.0:
			continue
		var home := Places.home_id(world, e)
		if home != "" and _too_far_to_call(world, e, pc, PARTNER_CALL_TILES if partner else CALL_MAX_TILES):
			continue   # 0.45
		if home == "" or home == pc_home or e.in_break or e.ai.has("commit") or e.ai.has("raid") or e.ai.has("trader"):
			continue
		if world.time - int(e.ai.get("called_at", -CALL_REST)) < (PARTNER_CALL_REST if partner else CALL_REST):
			continue
		friends.append(e)
	for e in friends:
		var partner: bool = not Social.bonds_between(world, pc.id, e.id, "partner").is_empty()
		if world.rng.randf() < (PARTNER_CALL_CHANCE if partner else CALL_CHANCE):
			e.ai["calling"] = {"from": world.time + CALL_SETS_OUT, "until": world.time + CALL_SETS_OUT + CALL_LASTS, "met": false}
			e.ai["called_at"] = world.time
			return


## 1.6 (seek_company): whether `e`, lonely, may call on the player now: a friend or a partner, by the call's own
## rules, with nobody else on the way.
static func may_call(world, e, pc) -> bool:
	var partner: bool = not Social.bonds_between(world, pc.id, e.id, "partner").is_empty()
	if (Social.bonds_between(world, pc.id, e.id, "friend").is_empty() and not partner) or Social.opinion(world, e.id, pc.id) < 30.0 \
			or e.ai.has("commit") or e.ai.has("raid") or e.ai.has("calling") \
			or world.time - int(e.ai.get("called_at", -CALL_REST)) < (PARTNER_CALL_REST if partner else CALL_REST) \
			or _too_far_to_call(world, e, pc, PARTNER_CALL_TILES if partner else CALL_MAX_TILES) or not player_receives(world, e):
		return false
	return not world.living_people().any(func(o): return o.ai.has("calling"))


## ...and off they go.
static func call_on(world, e) -> void:
	e.ai["calling"] = {"from": world.time, "until": world.time + CALL_LASTS, "met": false}
	e.ai["called_at"] = world.time


## Whether someone is on a call now (set out, not yet over). 0.45: a call not yet made is
## given up when the player is away from home (and not already near the caller).
static func calling(world, e) -> bool:
	var c = e.ai.get("calling")
	if c == null:
		return false
	if world.time > int(c.until) or not world.pc_entity().alive:
		e.ai.erase("calling")
		return false
	if world.time < int(c.from):
		return false
	if not bool(c.get("met", false)) and not player_receives(world, e):
		e.ai.erase("calling")
		world.record("call_given_up", [e.id, world.pc], {}, false)
		if c.has("seek") and world._defs != null:   # 0.59: come to ask, and the player not home: word is left instead
			Lazy.l("res://sim/systems/repute.gd").gave_up(world, world._defs, e, c)
		return false
	return true


## 0.45: whether the player can be called on by `e` now: at home (within CALL_HOME_REACH of
## its middle), or `e` is already close by.
static func player_receives(world, e) -> bool:
	var pc = world.pc_entity()
	if pc == null or pc.pos == null:
		return false
	if e.pos != null and Vector2(e.pos).distance_to(Vector2(pc.pos)) <= CALL_CLOSE:
		return true
	var home := _home_middle(world, pc)
	return home.x < 0 or Vector2(home).distance_to(Vector2(pc.pos)) <= CALL_HOME_REACH


## 0.45: the caller's home is further than CALL_MAX_TILES from the player's.
static func _too_far_to_call(world, e, pc, most := CALL_MAX_TILES) -> bool:
	var a := _home_middle(world, e)
	var b := _home_middle(world, pc)
	return a.x >= 0 and b.x >= 0 and Vector2(a).distance_to(Vector2(b)) > most


static func _home_middle(world, e) -> Vector2i:
	var r: Rect2i = Places.home_area(world, e)
	return r.get_center() if r.size != Vector2i.ZERO else Vector2i(-1, -1)


## The settlement tier's hour for a caller (Tiers.step): on the road to the player, so many
## tiles an hour, with something from the home store. True when the hour went on that.
static func hour_away(world, defs, e) -> bool:
	if not calling(world, e) or bool(e.ai.calling.met):
		return false
	var pc = world.pc_entity()
	_pack_present(world, defs, e)
	var tiles := Movement.tiles_an_hour(defs, e)   # 0.38 playtest: fewer pushing a loaded handcart
	e.pos = Raids._toward(world, e.pos, pc.pos, tiles, defs)
	e.t2["activity"] = "travel"
	return true


## The AI's "calling" goal in the bubble: to the player's side; greet them (the present,
## the news); then stay about until the call is over.
static func act_calling(world, defs, e) -> bool:
	if not calling(world, e):
		return false
	var c: Dictionary = e.ai.calling
	var pc = world.pc_entity()
	if bool(c.met):
		return false  # idling about where they are (the AI's idle)
	_pack_present(world, defs, e)
	if (Combat.dist(e.pos, pc.pos) <= 1 and not Places.in_doorway(world, defs, e.pos)) or _calls_from_door(world, defs, e, pc):   # 1.6 (come_inside): in past the doorway first
		if (pc.action != null and pc.action.type == "sleep") or not pc.combat.is_empty():
			return true  # waits by them
		_greet(world, defs, e, pc)
		return true
	var spot := Places.by_person(world, defs, pc.pos, e.pos, e)   # 1.6 (come_inside): inside, where the door is open to them
	var front := _door_shut(world, defs, e, pc)   # ...else at its door
	if front.x >= 0:
		spot = front
	if spot.x < 0:
		return false
	return _walk(world, defs, e, spot)


## 1.6 (come_inside): `e` in front of the door of a dwelling shut to them, `pc` within: they call from there
## (someone in the middle of a hut has no tile outside beside them).
static func _calls_from_door(world, defs, e, pc) -> bool:
	return e.pos == _door_shut(world, defs, e, pc)


## The tile in front of the door of the dwelling `pc` is in, when it is shut to `e` ((-1, -1) otherwise).
static func _door_shut(world, defs, e, pc) -> Vector2i:
	var s = Places.indoors_at(world, defs, pc.pos)
	if s == null or not Places.shut_to(world, defs, s, e.pos, e):
		return Vector2i(-1, -1)
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Places.door_front(world, Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1])))


## Once, as they set out: a few of the food their home store has most of, if it can spare them.
static func _pack_present(world, defs, e) -> void:
	var c: Dictionary = e.ai.calling
	if c.has("packed"):
		return
	c["packed"] = true
	var got := pack(world, defs, e)
	if got != "":
		c["present"] = got


## A few of the food `e`'s home store has most of, taken to give away: the item, or "" when it can spare none.
static func pack(world, defs, e) -> String:
	var area := Places.home_area(world, e)
	var store = Places.store(world, defs, e, area) if area.size != Vector2i.ZERO else null
	if store == null or Trade.food_scarcity(world, defs, Places.home_id(world, e)) > 1.5:
		return ""
	var best := ""
	var most := PRESENT_QTY * 3 - 1  # only from a stack that won't miss them
	for st in store.storage:
		if float(defs.get_def("items", st.item).get("properties", {}).get("nutrition", 0.0)) > 0.0 and int(st.qty) > most:
			best = st.item
			most = int(st.qty)
	if best == "":
		return ""
	var got: Dictionary = Inventory.take(store.storage, best, PRESENT_QTY)
	Inventory.give(e.inventory, best, got)
	return best


static func _greet(world, defs, e, pc) -> void:
	var c: Dictionary = e.ai.calling
	if c.has("seek"):   # 0.59: someone who has heard of the player, come to ask in person (repute.gd)
		Lazy.l("res://sim/systems/repute.gd").arrived(world, defs, e, pc, c)
		return
	c["met"] = true
	var given := {}
	if c.has("present"):
		_hand(e, pc, String(c.present), PRESENT_QTY, given)
	Social.shift(world, pc.id, e.id, CALL_WARMTH)
	Social.shift(world, e.id, pc.id, CALL_WARMTH)
	Social.add_moodlet(world, pc, 6.0, 12.0, "a friend called")
	Social.add_moodlet(world, e, 4.0, 12.0, "a visit")
	world.record("visit", [e.id, pc.id], {"brought": given, "news": {}}, true)
	Lazy.l("res://sim/systems/settling.gd").meeting(world, e.id, pc.id)   # 0.56: a partner's call keeps the bond
	# 0.38: what's going round where they live (systems/news.gd), heard after the greeting.
	Lazy.l("res://sim/systems/news.gd").tell(world, defs, e, pc, Lazy.l("res://sim/systems/news.gd").CALLER_TELLS)
