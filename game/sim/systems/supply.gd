extends RefCounted
## 0.86: the stone chain (the designer's save: the player quarried 657 of their village's 726 stone).
## What a household can bring to a building plan, and what it does when it can't. The lead's trace
## of the causes, and the answer to each:
##  - gathering: the bubble and the hourly tier knew one gatherer an item (AI.gather_for: quarry_stone
##    for stone), so rubble was never picked and quarried rock is rubble for good. Now every gatherer
##    of the item (`gatherers`, the data's order, as the day step's Chronicle._gatherers), the first
##    with a source in reach (`sources`). Rubble a quarry left is found by the rock's spot lists (the
##    lists are the ground as first held: AI._nearest_tag_spot asks the worked ground's source tag
##    and the tile as it is now);
##  - dead goals: AI.can_supply offered supply_plan with no rock in reach (it checked season, tools
##    and skill, not that the land gives it), so villagers chose it and stood idle (a dead think in
##    the bubble, an idle hour away). Now a material is to be had only from a store at home or a
##    source within reach of home (AI.NEAR from the home's middle, AI's own search), worked out once
##    a game hour a home and item (`sources`, kept on the place entity's `ai.supply`: saved state, so
##    a reloaded world asks the same);
##  - stuck plans: the household's plan was the first standing, suppliable or not, and no new one was
##    laid while it stood. Now the first whose every missing material can be had is worked
##    (`plan_to_work`: the day step's 0.46 rule, Chronicle.standing_plan, live); a plan waiting still
##    stands (no new building while one is planned, as ever);
##  - deciding: Buildings.want passes over a kind wanting more than `FEW_STONE` stone while none is
##    in a store at home or in reach (`stone_to_hand`): a timber storehouse, a timber granary, or
##    nothing;
##  - buying: a village whose plan waits on stone sends its trader to the nearest that has some
##    (Rounds' reason "stone"; the carrier values stone by the plan: Pricing's build shortfall, so a
##    deal buys it). The player's home sends no rounds (its stores are the player's) and far traders
##    deal there with the player alone, so its housemates gather or wait;
##  - giving up: a plan whose materials can't be had stands `GIVE_UP_DAYS` (10), then is dropped
##    (`day`: live at the day's turn by this rule, the day step by its own, Chronicle._can_supply).
##    What was brought for it goes into the stores at home. Event `plan_dropped` (history). Never a
##    plan the player laid, nor one at the player's home that a villager isn't known to have laid;
##    never a mend, a clearing, a raise, a grave or a bridge (their own rules).
## The search distances stay as they are (AI.NEAR live, Chronicle.SUPPLY_RADIUS in the day step).
## 1.1 (reach_border): both are now the village's gathering reach (Land.reach_rect), in `sources` too.
##
## Ties and cost: needs & intents (the household's plan want, AI.choose's supply_plan, Tiers' hour),
## Priorities (`plan`), Buildings.want, Rounds and Pricing (trade), Chronicle's day step. Cost: one
## spot search a home, item and game hour while a plan is short (the candidate lists are the map's,
## cached); the day's pass is a look at each standing plan. State: the place entity's `ai.supply`
## {h, items}, a plan's `by` and `waits` (whole numbers): no format change.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const AI := "res://sim/systems/ai.gd"
const BUILDING := "res://sim/systems/building.gd"
const CHRONICLE := "res://sim/systems/chronicle.gd"

const GIVE_UP_DAYS := 10     # a plan whose materials can't be had this long is dropped
const FEW_STONE := 10        # a building wanting more stone than this isn't planned with none to hand
const STONE := "stone"
const NONE := {}
const NO_LIST := []


# --- who can bring what ---------------------------------------------------------------------------

static var _gatherers_defs = null
static var _gatherers := {}

## Every gathering process that yields `item`, in the data's order (fixed by the data).
static func gatherers(defs, item: String) -> Array:
	if _gatherers_defs != defs:
		_gatherers = {}
		_gatherers_defs = defs
	if not _gatherers.has(item):
		var out := []
		for pid in defs.listed("processes"):
			var d: Dictionary = defs.get_def("processes", pid)
			if d.kind == "gather" and d.outputs.any(func(o): return o.item == item):
				out.append(pid)
		_gatherers[item] = out
	return _gatherers[item]


## The gatherers of `item` that have a source within reach of the home's middle this season
## (a process with no ground of its own counts), in the data's order. Worked out once a game hour a
## home and item: kept on the home's place entity (`ai.supply`), so a reload goes on the same.
static func sources(world, defs, home: Rect2i, item: String) -> Array:
	var all := gatherers(defs, item)
	if all.is_empty() or home.size == Vector2i.ZERO:
		return NO_LIST
	var hour: int = world.time / Clock.HOUR
	var pe = _place_entity(world, home)
	if pe != null:
		var m: Dictionary = pe.ai.get("supply", NONE)
		if int(m.get("h", -1)) == hour and m.get("items", NONE).has(item):
			return m.items[item]
	var out := []
	var ai = Lazy.l(AI)
	var cal: Dictionary = defs.config.calendar
	var centre := home.get_center()
	var reach := Rect2i()   # 1.1 (reach_border): the village's gathering reach (Land.reach_rect), not NEAR from its middle
	for p in world.map.places:
		if world.place_ids.has(String(p.id)) and Places.area(world, String(p.id)) == home:
			reach = Lazy.l("res://sim/systems/land.gd").reach_rect(world, String(p.id))
			break
	for pid in all:
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", NONE)
		if req.has("season") and not Clock.season(world.time, cal) in req.season:
			continue
		var tag := String(req.get("terrain_tag", ""))
		if tag == "" or ai._nearest_tag_spot(world, defs, centre, tag, pid, null, reach).x >= 0:   # (the reach only for the living land: Land.reach_holds, in the search)
			out.append(pid)
	if pe != null:
		var m: Dictionary = pe.ai.get("supply", NONE)
		if int(m.get("h", -1)) != hour:
			m = {"h": hour, "items": {}}
		else:
			m = m.duplicate(true)
		m.items[item] = out
		pe.ai["supply"] = m
	return out


static func _place_entity(world, home: Rect2i):
	for p in world.map.places:
		var pid := String(p.id)
		if world.place_ids.has(pid) and Places.area(world, pid) == home:
			return world.entities.get(int(world.place_ids[pid]))
	return null


## Whether a household at `home` could have `item`: in a store there (`stacks`, every store at
## home), or gathered within reach.
static func can_have(world, defs, home: Rect2i, item: String, stacks: Array) -> bool:
	return Inventory.count(stacks, item) > 0 or not sources(world, defs, home, item).is_empty()


## Whether every material a plan still needs can be had.
static func plan_ok(world, defs, home: Rect2i, pl: Dictionary, stacks: Array) -> bool:
	var need: Dictionary = Lazy.l(BUILDING).missing(defs, pl)
	for item in need:
		if not can_have(world, defs, home, String(item), stacks):
			return false
	return true


## The plan at home the household works on now: a mend first (as Priorities.home_plan), then the
## first plan whose materials can all be had; with none, the first standing (it waits: what of it
## can be had is still brought, and no new plan is laid while it stands). null if none stands.
static func plan_to_work(world, defs, home: Rect2i, stacks: Array):
	var P = Lazy.l("res://sim/systems/priorities.gd")
	var first = P.home_plan(world, defs, home)
	if first == null or first.has("mend"):
		return first
	var Bridges = Lazy.l("res://sim/systems/bridges.gd")
	var B = Lazy.l(BUILDING)
	var ok = null
	for pl in world.plans:
		var lamp := bool(defs.get_def("structures", String(pl.type)).get("lamp", false))   # 1.5 (village_lights): half an hour's work: before the long ones
		if ok != null and not lamp:
			continue
		if B.of_home(world, pl, home) and Bridges.workable(world, defs, pl) and not defs.get_def("structures", String(pl.type)).has("grows") and not pl.has("proj") \
				and plan_ok(world, defs, home, pl, stacks):
			if lamp:
				return pl
			ok = pl
	return ok if ok != null else first


## Whether stone is to hand for a building at home: in a store there, or a source in reach.
static func stone_to_hand(world, defs, home: Rect2i, stacks: Array) -> bool:
	return can_have(world, defs, home, STONE, stacks)


## The stone a kind of building takes.
static func stone_of(defs, type: String) -> int:
	for inp in defs.get_def("structures", type).get("build", NONE).get("inputs", NO_LIST):
		if String(inp.item) == STONE:
			return int(inp.qty)
	return 0


# --- giving up ------------------------------------------------------------------------------------

## Once a day (live at the day's turn; `abstract` in the day step, by its own supply rule): each
## village's plans that can't be supplied are marked waiting (`waits`, the day first found), the
## mark cleared once they can; one waiting GIVE_UP_DAYS is dropped.
static func day(world, defs, abstract := false) -> void:
	if world.plans.is_empty():
		return
	var today: int = Clock.day(world.time)
	var C = Lazy.l(CHRONICLE)
	var B = Lazy.l(BUILDING)
	for p in world.map.places:
		var pid := String(p.id)
		if not world.place_ids.has(pid) or Places.members(world, pid).is_empty():
			continue
		var home: Rect2i = Places.area(world, pid)
		var stacks = null
		for pl in world.plans.duplicate():
			if not droppable(world, pl, pid) or not B.of_home(world, pl, home):
				continue
			if B.missing(defs, pl).is_empty():
				pl.erase("waits")
				continue
			if stacks == null:
				stacks = Places.stock(world, defs, home)
			var ok: bool = C._can_supply(world, defs, p, pl, stacks) if abstract else plan_ok(world, defs, home, pl, stacks)
			if ok:
				pl.erase("waits")
			elif not pl.has("waits"):
				pl["waits"] = today
			elif today - int(pl.waits) >= GIVE_UP_DAYS:
				drop(world, defs, pl, pid)


## Whether a plan may be given up by the household of `place_id`: a plain building plan, not the
## player's (laid by them, or at their home and not known to be a villager's).
static func droppable(world, pl: Dictionary, place_id: String) -> bool:
	for k in ["mend", "clear", "on", "of", "span", "axis", "rebuild", "home"]:
		if pl.has(k):
			return false
	var by := int(pl.get("by", -1))
	if by == world.pc:
		return false
	var pc = world.pc_entity()
	if pc != null and Places.home_id(world, pc) == place_id and by < 0:
		return false
	return true


## The plan dropped: what was brought for it into the stores at home (the first with room, else as
## Places.lay_in), the plan gone, any work on it ended. Event `plan_dropped` {type, place, days}.
static func drop(world, defs, pl: Dictionary, place_id: String) -> void:
	var stores: Array = Places.stores(world, defs, Places.area(world, place_id))
	for item in pl.delivered:
		var n := int(pl.delivered[item])
		if n <= 0:
			continue
		var into = null
		for st in stores:
			if Places.room_for(defs, st, String(item)):
				into = st
				break
		if into == null:
			into = Places.lay_in(world, defs, null, Places.area(world, place_id), String(item))
		if into != null:
			Inventory.add(into.storage, String(item), n)
		else:
			world.ledger_change(String(item), -n)   # (nowhere to put it: gone with the plan)
	world.plans.erase(pl)
	for id in world.entity_ids():
		var o = world.entities[id]
		if o.action != null and o.action is Dictionary and String(o.action.get("type", "")) == "build" and int(o.action.get("plan", -1)) == int(pl.id):
			o.action = null
	var who := []
	for m in Places.members(world, place_id):
		if m.kind == "person" and m.alive:
			who.append(m.id)
			break
	world.record("plan_dropped", who, {"type": String(pl.type), "place": place_id, "days": GIVE_UP_DAYS}, true)
