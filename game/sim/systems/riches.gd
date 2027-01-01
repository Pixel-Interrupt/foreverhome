extends RefCounted
## 1.6 (long_to_be_rich, own_stall_sells; docs/WANTS_160_PLAN.md): what somebody does whose life's goal is wealth.
## Their goal said "grow rich in trade" and moved them to nothing: they waited for the household's coin to pile up.
##
## Two sources of Purpose (Longing.SOURCES), theirs alone:
##  - **making to sell** (`_to_sell`): the best paid work their hands can do, of any craft (Selling.own_work: what the
##    nearest who wants it would give, by the hour). It is their life's work, whatever the craft (`lives_for`).
##  - **their own stall** (`_stall`): what they made to sell and home has no use for (Selling.waiting: past what it keeps)
##    is left in their own name with the keeper of the village's market stall (Consign.leave), who sells it to the traders
##    who come and keeps a share, smaller the better they think of them; and the coin it fetched is fetched. A village
##    without a stall: they put one up.
##
## **On the rounds** they are the first to go of those who may (`keen`, Rounds.carrier), and dealing is work at what they live for.
## The shorter of Purpose they are, the smaller the bargain that is worth their walk (`least`, SettingOut).
## **Saving**: the coin their own goods fetch stays in their own purse, and counts toward the goal (Purpose.coin_of).
##
## The player's own way of it is the same stall and the same keeper (Commands "leave_to_sell", "collect_sales").
##
## Driven by: Purpose, with wealth for a life's goal (in a fed home: Longing.stocked).
## Over-optimised: a full purse goes on the road with them; what they make for the stall isn't there for the household, whose
## stores they made it from; and a stall full of one thing sells no faster.
## Ties and cost: Longing, Selling, Consign, Buildings, Rounds. Nothing for anyone without the goal. State: `ai.wares`
## {item: how many they made to sell, not yet on the stall}, whole numbers.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const LONGING := "res://sim/systems/longing.gd"
const SELLING := "res://sim/systems/selling.gd"
const CONSIGN := "res://sim/systems/consign.gd"
const BUILDINGS := "res://sim/systems/buildings.gd"
const BUILDING := "res://sim/systems/building.gd"
const BENT := "res://sim/systems/bent.gd"
const WISHES := "res://sim/systems/wishes.gd"
const AI := "res://sim/systems/ai.gd"

const GOAL := "own_stall"
const KEY := "wares"
const TRADE_SKILL := "social"
const STALL := "market_stall"
const HOURS := 0.25       # to the stall and back
const STALL_WORTH := 3.0  # an hour spent on putting up a stall, against one at the bench: all they make is sold from it
const KEEN := 50.0        # levels of the trader's skill that wanting to go is worth, of those who may
const LEAST_CUT := 0.5    # how much less a bargain need be worth to somebody with no Purpose left
const EMPTY := {}

static var off := false   # tools: a world without any of this (tools/census_trade160.gd)


## Whether their life's goal is wealth.
static func seeks(defs, e) -> bool:
	if off or e.kind != "person" or not e.ai.has("aim"):
		return false
	var id := String(e.ai.aim.get("id", ""))
	return defs.has("goals", id) and String(defs.get_def("goals", id).get("kind", "")) == "wealth"


## Whether work at `skill` is work at what they live for (Longing.gave): any craft with things to sell, and dealing.
static func lives_for(defs, e, skill: String) -> bool:
	return seeks(defs, e) and (skill == TRADE_SKILL or skill in Lazy.l(LONGING)._craft_skills(defs))


## What wanting to go counts for in who takes the village's goods to market (Rounds.carrier).
static func keen(defs, e) -> float:
	return KEEN if seeks(defs, e) else 0.0


## The least a bargain must be worth to `e` for the walk, of the village's `least`.
static func least(defs, e, village_least: float) -> float:
	return village_least * (1.0 - LEAST_CUT * float(Lazy.l(LONGING).short_of(defs, e, "purpose"))) if seeks(defs, e) else village_least


# --- making to sell ------------------------------------------------------------------------------

static func _to_sell(world, defs, e, c: Dictionary) -> Dictionary:
	if not seeks(defs, e):
		return EMPTY
	var L = Lazy.l(LONGING)
	return L._craft_way(world, defs, e, c, L._trades(defs, e), 1.0, false, "purpose")


## `n` more of `item` made to sell (Longing: a round done in the bubble, or a day's worth in the day step).
static func made(e, item: String, n: int) -> void:
	if n > 0:
		var w: Dictionary = e.ai.get(KEY, {})
		w[item] = int(w.get(item, 0)) + n
		e.ai[KEY] = w


## The day step: made, and taken over to the stall with the day's other errands.
static func _made_day(world, defs, d, item: String, n: int) -> void:
	made(d.e, item, n)
	if Lazy.l(BUILDINGS).market(world, defs, Places.home_id(world, d.e)) != null:
		_leave(world, defs, d.e, d.home, true)


# --- their own stall -----------------------------------------------------------------------------

static func _stall(world, defs, e, c: Dictionary) -> Dictionary:
	if not seeks(defs, e) or not c.light:
		return EMPTY
	var L = Lazy.l(LONGING)
	var rate: float = L._per_hour(defs, "purpose")
	if Lazy.l(BUILDINGS).market(world, defs, c.hid) != null:
		if to_leave(world, defs, e, c.home).is_empty() and Lazy.l(CONSIGN).owed_to(world, c.hid, e.id) <= 0:
			return EMPTY
		return {"goal": GOAL, "gives": rate, "hours": HOURS, "skill": TRADE_SKILL}   # (what the making was for)
	if Places.members(world, c.hid).size() < 2 or Lazy.l(BENT).against(world, defs, c.hid, STALL):
		return EMPTY
	var way := {"gives": rate * STALL_WORTH, "hours": 1.0, "skill": TRADE_SKILL}
	for pl in world.plans:
		if String(pl.type) == STALL and Lazy.l(BUILDING).of_home(world, pl, c.home):
			return Lazy.l(WISHES).toward(world, defs, e, c.home, pl, way)
	if Lazy.l("res://sim/systems/priorities.gd").home_plan(world, defs, c.home) != null \
			or Lazy.l(AI).benched(world, e, "plan_build:" + STALL) or not Lazy.l("res://sim/systems/wary.gd")._can_raise(world, defs, e, c.home, STALL):
		return EMPTY
	return way.merged({"goal": "plan_build", "type": STALL, "on": -1})


static func _stall_day(world, defs, d, way: Dictionary, hours: float) -> float:
	if String(way.goal) != GOAL:
		return Lazy.l(WISHES)._build_day(world, defs, d, way, hours)
	return HOURS if _deal(world, defs, d.e, d.home, true) else 0.0


## What of theirs the stall would take today: {item: n}, what they made to sell and home doesn't need after all.
static func to_leave(world, defs, e, home: Rect2i) -> Dictionary:
	var out := {}
	var hid := Places.home_id(world, e)
	var C = Lazy.l(CONSIGN)
	var theirs: Dictionary = C.left_of(world, hid, e.id)
	for item in e.ai.get(KEY, EMPTY):
		var there := 0
		for k in theirs:
			there += int(theirs[k]) if Inventory.key_item(String(k)) == String(item) else 0
		if there <= 0 and theirs.size() >= C.KINDS_MOST:
			continue
		var n: int = mini(int(e.ai[KEY][item]), _in_hand(world, e, String(item)) + Lazy.l(SELLING).waiting(world, defs, home, String(item), Places.members(world, hid).size()))
		n = mini(n, C.LOT_MOST - there)
		if n > 0 and not defs.get_def("items", String(item)).has("spoilage"):
			out[String(item)] = n
	return out


## How many of `item` in their pack are for the stall: made and not put away yet, or fetched for it (what they wear, or
## work with, is their own).
static func _in_hand(world, e, item: String) -> int:
	var n: int = Inventory.count(e.inventory, item)
	if item in e.ai.get("longing", EMPTY).get("out", []):
		return n
	var f: Dictionary = e.ai.get("fetched", EMPTY)
	return mini(n, int(f.get("items", EMPTY).get(item, 0))) if world.time < int(f.get("until", 0)) else 0


## The bubble: their goods fetched from the stores, then over to the stall, and the dealing.
static func act(world, defs, e, _goal: Dictionary) -> void:
	var A = Lazy.l(AI)
	var home: Rect2i = Places.home_area(world, e)
	var goods := to_leave(world, defs, e, home)
	for item in goods:
		var short: int = mini(int(goods[item]) - _in_hand(world, e, item), Inventory.room_for(defs, e, item))   # (as many as they can carry)
		if short > 0 and A._fetch_home(world, defs, e, home, null, item, short):
			return
	var spot: Vector2i = Lazy.l(BUILDINGS).market_spot(world, defs, Places.home_id(world, e), e.pos)
	if spot.x < 0:
		A._bench(world, e, GOAL)
	elif Lazy.l(CONSIGN).stall_beside(world, defs, e) != Places.home_id(world, e):
		if not A._walk(world, defs, e, spot):
			A._bench(world, e, GOAL)
	elif not _deal(world, defs, e, home, false):
		A._bench(world, e, GOAL)


## Away from the player, in an hour.
static func act_away(world, defs, e, _goal: Dictionary) -> void:
	if not _deal(world, defs, e, Places.home_area(world, e), true):
		Lazy.l(AI)._bench(world, e, GOAL)


## At the stall: what it fetched taken, and what they made left (`far`: away from the player, straight from the stores).
## Whether anything came of it.
static func _deal(world, defs, e, home: Rect2i, far: bool) -> bool:
	var got: Dictionary = Lazy.l(CONSIGN).collect(world, defs, e, Places.home_id(world, e), false, "coin")
	return _leave(world, defs, e, home, far) or int(got.coin) > 0


static func _leave(world, defs, e, home: Rect2i, far: bool) -> bool:
	var hid := Places.home_id(world, e)
	var did := false
	var goods := to_leave(world, defs, e, home)
	for item in goods:
		var n := int(goods[item])
		var hand := _in_hand(world, e, item)
		while n > 0:   # (a grade at a time: what is in hand, then what is in the stores)
			var st = Places.store_with(world, defs, home, item) if hand <= 0 and far else null
			var stack = _finest(e.inventory if hand > 0 else st.storage, item) if hand > 0 or st != null else null
			if stack == null:
				break
			var key := Inventory.stack_key(stack)
			var k := mini(n, mini(int(stack.qty), hand) if hand > 0 else int(stack.qty))
			if hand <= 0:
				Inventory.move(st.storage, e.inventory, item, k, Inventory.key_grade(key), Inventory.NO_EN)
			if Lazy.l(CONSIGN).leave(world, defs, e, hid, key, k) != "":
				break
			did = true
			n -= k
			hand -= k
			e.ai[KEY][item] = int(e.ai[KEY][item]) - k
	var rest := to_leave(world, defs, e, home)
	for item in e.ai.get(KEY, EMPTY).keys():   # (what home has used, or sold: no longer theirs)
		if not rest.has(item):
			e.ai[KEY].erase(item)
	if e.ai.get(KEY, EMPTY).is_empty():
		e.ai.erase(KEY)
	return did


static func _finest(stacks: Array, item: String):
	var best = null
	for st in stacks:
		if String(st.item) == item and int(st.qty) > 0 and not Inventory.stack_key(st).contains("@") and (best == null or Inventory.key_grade(Inventory.stack_key(st)) > Inventory.key_grade(Inventory.stack_key(best))):
			best = st
	return best
