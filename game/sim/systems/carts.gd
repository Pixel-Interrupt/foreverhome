extends RefCounted
## 0.65: the household's handcart (playtest: "make sure handcarts are craftable and that villagers
## use them when moving crops, stone, poles, etc if they need to").
##
## The cart is the item with the best `carry_mult` (the handcart: four times the carry, half pace full:
## Inventory.carry_limit, pace_mult). A household that hauls a lot wants one, and one is enough:
##  - the want (`want`, Priorities' "cart" {u, kind, kg}): no cart in a store at home or in a
##    villager's pack, and the hauling before it (a plan's materials still to bring, the
##    firewood still to stock) HAUL_RUNS or more of a back's carry. `kind` "make" when one of
##    them (not the player) has the craft's skill level and its inputs are at home or to be cut
##    from the land about it (poles); else "buy": a cart is worth more to them in trade
##    (`worth_mult`), and a market town's trader sells one;
##  - the making (AI goal `make_cart`, every tier): the short input gathered, then the craft at
##    the home store holding the most of what it takes (poles off the shelf: ten poles and the
##    rest are more than a back carries), the cart put away in a store at home.
## The using, when an errand moves more than a back carries (RUNS or more runs without it):
##  - the bubble (`fetch_step`, from AI.act): a villager on a haul (supply_plan, stock_firewood,
##    hay for the herd) walks to the store with the cart and takes it (never from a pack: the
##    player's cart is theirs), carries a cart's armful a run (`armful`: x the cart's carry,
##    within its weight), and puts it back in a store at home when the haul no longer needs it
##    (`due_back`: AI._to_put_away), or IDLE after their last haul with it;
##  - the hourly tier (`hour`, Tiers.step): the cart taken or put back at the hour's turn; an
##    hour's carrying to a plan is a cart's load at its pace (`hour_load`: four times the room,
##    half pace full), and an hour's heavy gathering with it goes quicker (`labour_mult`);
##  - the day step and tier 3 (`day_mult`, Chronicle._work): a household with a cart at home
##    hauls its heavy gatherings (firewood, poles, timber, stone, hay, thatch) in fewer trips:
##    DAY_MULT of the hours. A cart in a pack goes back to the store at the day's work (`day_return`).
## Only whole numbers and words on `ai` (`cart` {g, p, i, t}, `cart_try`): no format change.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")

const GOAL := "make_cart"
const KEY := "cart"            # ai.cart {g: the haul's goal, p: its plan (-1), i: its item, t: when last hauled with}
const TRY := "cart_try"        # ai.cart_try: when a walk for the cart was last begun
const RUNS := 2                # an errand worth the cart: it would take this many runs without one
const HAUL_RUNS := 3           # a household wants a cart with this many runs of a back's carry of hauling before it
const SCORE := 0.32            # AI: making it before the hauling it is for: with one housemate at the plan's
const SCORE_PER_U := 0.08      # materials (0.37 less DIVIDE), the next makes the cart; a very big haul (u 1) first
const IDLE := 3 * 3600         # a cart not hauled with this long goes back to the store
const REST := 2 * 3600         # a walk for the cart isn't begun again inside this
const REACH := 24              # tiles: the cart is worth a walk to a store this near
const HEAVY_KG_HOUR := 4.0     # a gathering heavy enough to haul: its output weighs this many kg an hour of labour
const DAY_MULT := 0.87         # the abstract tiers: heavy gathering with a cart at home (fewer runs home: see CLAUDE.md 0.65)
const WANT_WORTH := 1.5        # trade: a cart to a household that wants one...
const IDLE_WORTH := 0.5        # ...to one with no hauling for it, and a second cart
const HAUL_GOALS := ["supply_plan", "stock_firewood", "tend_animals"]
const NONE := {}
const NO_LIST := []

static var _defs_seen = null
static var _item := ""
static var _pid := ""
static var _heavy := {}


static func _ix(defs) -> void:
	if is_same(_defs_seen, defs):
		return
	_defs_seen = defs
	_item = ""
	_pid = ""
	_heavy = {}
	var ids: Array = defs.ids("items").duplicate()
	ids.sort()
	var best := 1.0
	for id in ids:   # 1.2: the one that carries most (the handcart, not the sumpter pack: a pack is a traveller's, TripKit)
		var m := float(defs.get_def("items", id).get("carry_mult", 1.0))
		if m > best:
			best = m
			_item = String(id)
	if _item == "":
		return
	var pids: Array = defs.ids("processes").duplicate()
	pids.sort()
	for p in pids:
		var d: Dictionary = defs.get_def("processes", p)
		if String(d.get("kind", "")) == "craft" and d.get("outputs", NO_LIST).any(func(o): return String(o.item) == _item):
			_pid = String(p)
			break


## The cart's item ("handcart"), or "" when the data has none.
static func item(defs) -> String:
	_ix(defs)
	return _item


## The craft that makes it ("make_handcart"), or "".
static func pid(defs) -> String:
	_ix(defs)
	return _pid


## What a back carries, kg: the carry limit without a cart (Strength's).
static func back(defs, e) -> float:
	return float(defs.config.person.carry_weight) * float(e.attributes.get("strength", 10)) / 10.0


## Whether a gathering's output is heavy enough to haul (HEAVY_KG_HOUR): firewood, poles, timber,
## stone, hay, thatch; not food, herbs or ore (two hours a round).
static func heavy(defs, d: Dictionary) -> bool:
	_ix(defs)
	var id := String(d.get("id", ""))
	if _heavy.has(id):
		return _heavy[id]
	var kg := 0.0
	for o in d.get("outputs", NO_LIST):
		kg += float(defs.get_def("items", String(o.item)).get("weight", 0.0)) * int(o.qty)
	var h: bool = String(d.get("kind", "")) == "gather" and float(d.get("labour_minutes", 0)) > 0.0 \
			and kg / (float(d.labour_minutes) / 60.0) >= HEAVY_KG_HOUR
	_heavy[id] = h
	return h


## Whether `e` is a villager pushing a cart (in their pack): not the player, nor a trader (theirs is their road kit).
static func pushing(world, defs, e) -> bool:
	var c := item(defs)
	if c == "" or e.id == world.pc or e.ai.has("trader"):
		return false
	return Inventory.count(e.inventory, c) > 0


## How many times a run a villager carries: the cart's carry while they push one, else 1.
static func armful(world, defs, e) -> int:
	if not pushing(world, defs, e):
		return 1
	return maxi(1, int(defs.get_def("items", _item).get("carry_mult", 1.0)))


## The carts a household has: in its stores at home and its villagers' packs (not the player's).
static func household(world, defs, home: Rect2i, people: Array, stacks = null) -> int:
	var c := item(defs)
	if c == "":
		return 0
	var n := Inventory.count(stacks, c) if stacks != null else Places.count_at(world, defs, home, c)
	for o in people:
		if o.id != world.pc:
			n += Inventory.count(o.inventory, c)
	return n


# --- a haul ---------------------------------------------------------------------------------------

## [load kg, run kg] of an errand (a goal as AI.choose makes it), or [] when it isn't a haul:
## a plan's material still to bring (a run: what a back carries from a store, SUPPLY_CARRY of it
## gathered), the firewood still to stock (eight logs a run), hay for the herd (FODDER_CARRY).
static func haul(world, defs, e, goal: Dictionary) -> Array:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	match String(goal.get("name", "")):
		"supply_plan":
			var pl = Lazy.l("res://sim/systems/building.gd").get_plan(world, int(goal.get("plan", -1)))
			var it := String(goal.get("item", ""))
			if pl == null or not defs.has("items", it):
				return NO_LIST
			var w := float(defs.get_def("items", it).get("weight", 0.0))
			var need: int = int(Lazy.l("res://sim/systems/building.gd").missing(defs, pl).get(it, 0))
			var home := Places.home_area(world, e)
			var stored: bool = home.size != Vector2i.ZERO and Places.store_with(world, defs, home, it) != null
			return [need * w, back(defs, e) if stored else minf(back(defs, e), AI.SUPPLY_CARRY * w)]
		"stock_firewood":
			var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
			if not pri.has("fuel") or not defs.has("items", "firewood"):
				return NO_LIST
			var fw := float(defs.get_def("items", "firewood").get("weight", 0.0))
			return [maxf(0.0, float(pri.fuel.want) - float(pri.fuel.have)) * fw, AI.FUEL_RUN * fw]
		"tend_animals":
			var j: Dictionary = goal.get("job", NONE)
			if String(j.get("kind", "")) != "fodder" or not defs.has("items", String(j.get("item", ""))):
				return NO_LIST
			var hw := float(defs.get_def("items", String(j.item)).get("weight", 0.0))
			return [int(j.get("short", 0)) * hw, Lazy.l("res://sim/systems/livestock.gd").FODDER_CARRY * hw]
	return NO_LIST


## Whether a haul [load, run] is worth the cart: RUNS or more runs without it.
static func worth(h: Array) -> bool:
	return not h.is_empty() and float(h[1]) > 0.0 and float(h[0]) > float(h[1]) * float(RUNS - 1) + 1e-6


static func _mark(world, e, goal: Dictionary) -> void:
	var j: Dictionary = goal.get("job", NONE)
	e.ai[KEY] = {"g": String(goal.get("name", "")), "p": int(goal.get("plan", -1)), "i": String(goal.get("item", j.get("item", ""))),
			"s": int(j.get("short", 0)), "t": int(world.time)}


## The bubble (AI.act, before the errand): a villager on a haul worth the cart takes the
## household's from a store at home when beside it (and the errand goes on this same turn), else
## walks there when it is near. True when the turn went on the walk. One already pushing a cart
## is marked as hauling with it.
static func fetch_step(world, defs, e, goal: Dictionary) -> bool:
	if not String(goal.get("name", "")) in HAUL_GOALS or e.id == world.pc or e.ai.has("trader") or e.in_break or e.pos == null:
		return false
	var c := item(defs)
	if c == "":
		return false
	if Inventory.count(e.inventory, c) > 0:
		if worth(haul(world, defs, e, goal)) or e.ai.has(KEY):
			_mark(world, e, goal)
		return false
	var h := haul(world, defs, e, goal)
	if not worth(h):
		return false
	var home := Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return false
	var s = Places.store_with(world, defs, home, c, e.pos)
	if s == null:
		return false
	if Places.touches(defs, s, e.pos):
		var C = Lazy.l("res://sim/core/commands.gd")
		# (Commands directly, not AI._do: taking the cart and putting it back after a short haul
		# is not the churn AI._churn guards against)
		if C.apply(world, defs, {"type": "take", "who": e.id, "ai": true, "item": c, "qty": 1, "at": int(s.id)}) == "":
			_mark(world, e, goal)
			e.ai.erase(TRY)
			world.record("cart_taken", [e.id], {"for": String(goal.name), "kg": roundi(float(h[0]))})
		return false
	if world.time - int(e.ai.get(TRY, -REST)) < REST:
		return false   # (set out for it lately and never got there: do it by hand)
	if (Vector2(s.pos[0], s.pos[1]) - Vector2(e.pos)).length() > REACH:
		return false
	var spot: Vector2i = Places.beside(world, defs, s, e.pos)
	if spot.x < 0:
		return false
	e.ai[TRY] = int(world.time)
	return Lazy.l("res://sim/systems/ai.gd")._walk(world, defs, e, spot)


## Whether the cart a villager pushes should go back to a store at home now: no haul marked
## (made, or found), IDLE since their last haul with it, or (off the haul) what is left of it
## no longer worth a cart.
static func due_back(world, defs, e) -> bool:
	if not pushing(world, defs, e):
		return false
	var c = e.ai.get(KEY)
	if not c is Dictionary:
		return true
	if world.time - int(c.get("t", 0)) > IDLE:
		return true
	if String(e.ai.get("goal", "")) in HAUL_GOALS:
		return false
	var g := {"name": String(c.get("g", "")), "plan": int(c.get("p", -1)), "item": String(c.get("i", ""))}
	if g.name == "tend_animals":
		g["job"] = {"kind": "fodder", "item": g.item, "short": maxi(0, int(c.get("s", 0)) - Inventory.count(e.inventory, String(g.item)))}
	return not worth(haul(world, defs, e, g))


## The bubble (AI.act, before any other errand): a cart due back goes into the store at home it
## belongs in first, the walk there if it is near (a builder at the plan the stone was for doesn't
## keep it all through the building). Not before eating, sleep, warmth or a raid. True when the
## turn went on it.
const RETURN_AFTER := ["satisfy", "sleep", "warm", "raid", "put_away"]

static func return_step(world, defs, e, goal: Dictionary) -> bool:
	if String(goal.get("name", "")) in HAUL_GOALS or String(goal.get("name", "")) in RETURN_AFTER or e.pos == null or e.in_break:
		return false
	if not due_back(world, defs, e):
		return false
	var home := Places.home_area(world, e)
	var s = Places.store_for(world, defs, e, home, _item) if home.size != Vector2i.ZERO else null
	if s == null:
		return false
	if Places.touches(defs, s, e.pos):
		var C = Lazy.l("res://sim/core/commands.gd")
		if C.apply(world, defs, {"type": "store", "who": e.id, "ai": true, "item": _item, "qty": 1, "at": int(s.id)}) == "":
			e.ai.erase(KEY)
		return false   # (stored where they stand: the errand goes on this turn)
	if (Vector2(s.pos[0], s.pos[1]) - Vector2(e.pos)).length() > REACH:
		return false
	var spot: Vector2i = Places.beside(world, defs, s, e.pos)
	return spot.x >= 0 and Lazy.l("res://sim/systems/ai.gd")._walk(world, defs, e, spot)


## AI._to_put_away's row for the cart, when it is due back.
static func to_return(world, defs, e) -> Array:
	if due_back(world, defs, e):
		return [[_item, Inventory.count(e.inventory, _item)]]
	return NO_LIST


## What the walk-and-talk says while a villager pushes the cart on a haul: "Hauling stone with
## the cart", "" otherwise.
static func doing_words(world, defs, e) -> String:
	if not pushing(world, defs, e):
		return ""
	var c = e.ai.get(KEY)
	if not c is Dictionary or not String(e.ai.get("goal", "")) in HAUL_GOALS + ["put_away"]:
		return ""
	var it := String(c.get("i", ""))
	if String(c.get("g", "")) == "stock_firewood" or it == "":
		it = "firewood" if defs.has("items", "firewood") else ""
	if it == "" or not defs.has("items", it):
		return "Pushing the cart"
	return "Hauling %s with the cart" % String(defs.get_def("items", it).label).to_lower()


# --- the hourly tier ------------------------------------------------------------------------------

## Tiers.step, the hour's goal chosen (at home, at their anchor): a cart due back goes into a
## store at home; on a haul worth it, the household's cart is taken from one.
static func hour(world, defs, e, goal: Dictionary) -> void:
	var c := item(defs)
	if c == "" or e.id == world.pc or e.ai.has("trader"):
		return
	var home := Places.home_area(world, e)
	if home.size == Vector2i.ZERO:
		return
	if Inventory.count(e.inventory, c) > 0:
		if String(goal.get("name", "")) in HAUL_GOALS and (e.ai.has(KEY) or worth(haul(world, defs, e, goal))):
			_mark(world, e, goal)
		elif due_back(world, defs, e):
			put_back(world, defs, e, home)
		return
	if not String(goal.get("name", "")) in HAUL_GOALS or e.in_break:
		return
	var h := haul(world, defs, e, goal)
	if not worth(h):
		return
	var s = Places.store_with(world, defs, home, c, e.pos)
	if s == null:
		return
	Inventory.move(s.storage, e.inventory, c, 1, Inventory.BEST)
	_mark(world, e, goal)
	world.record("cart_taken", [e.id], {"for": String(goal.name), "kg": roundi(float(h[0]))})


## The cart out of `e`'s pack into the store at home it belongs in, at once (away from the player).
static func put_back(world, defs, e, home: Rect2i) -> void:
	var n := Inventory.count(e.inventory, _item)
	if n > 0 and Places.put_away_from(world, defs, e, home, e.inventory, _item, n, Inventory.BEST) > 0:
		e.ai.erase(KEY)


## An hour's carrying of `item` to a plan, from the stores, by one pushing a cart: of the `n`
## the cart's room takes, what its pace lets an hour bring (a load L of the room R goes at
## 1 + L / R the time: a full cart brings half its load an hour, twice a back's), and never
## less than a back brings. `n` as is without a cart.
static func hour_load(world, defs, e, it: String, n: int) -> int:
	if n <= 0 or not pushing(world, defs, e):
		return n
	var w := float(defs.get_def("items", it).get("weight", 0.0))
	if w <= 0.0:
		return n
	var cw := float(defs.get_def("items", _item).get("weight", 0.0))
	var room: float = Inventory.carry_limit(defs, e) - cw
	if room <= 0.0:
		return n
	var by_back := int(floor(maxf(0.0, back(defs, e) - (Inventory.weight(defs, e.inventory) - cw)) / w + 1e-9))
	var pace: float = 1.0 + minf(1.0, (Inventory.weight(defs, e.inventory) - cw + n * w) / room)
	return clampi(int(floor(float(n) / pace + 1e-9)), mini(n, by_back), n)


## An hour's (or a day's) heavy gathering by one pushing a cart: its labour x DAY_MULT (fewer
## runs home with what it gives). 1 otherwise.
static func labour_mult(world, defs, e, d: Dictionary) -> float:
	return DAY_MULT if heavy(defs, d) and pushing(world, defs, e) else 1.0


# --- the day step and tier 3 ----------------------------------------------------------------------

## Chronicle._work: a heavy gathering's hours x DAY_MULT for someone whose household has a cart
## (in a store at home or a housemate's pack): the cart is shared over the day, as the stores are.
static func day_mult(world, defs, e, d: Dictionary) -> float:
	if e.id == world.pc or item(defs) == "" or not heavy(defs, d):
		return 1.0
	if Inventory.count(e.inventory, _item) > 0:
		return DAY_MULT
	var home := Places.home_area(world, e)
	if home.size == Vector2i.ZERO or Places.count_at(world, defs, home, _item) <= 0:
		return 1.0
	return DAY_MULT


## The day step's work begins with a pushed cart put back (no haul is walked a run at a time there).
static func day_return(world, defs, e, home: Rect2i) -> void:
	if home.size != Vector2i.ZERO and pushing(world, defs, e):
		put_back(world, defs, e, home)


# --- wanting one, and making it -------------------------------------------------------------------

## Priorities' "cart" want for a home, or {}: {u, kind "make" | "buy", kg (the hauling before
## it)}. `out` is the wants worked out so far (the plan's, the firewood's).
static func want(world, defs, home_id: String, home: Rect2i, people: Array, stacks: Array, out: Dictionary) -> Dictionary:
	var c := item(defs)
	if c == "" or people.is_empty() or home.size == Vector2i.ZERO:
		return NONE
	if household(world, defs, home, people, stacks) > 0:
		return NONE
	var kg := hauling(world, defs, home, out)
	var folk := people.filter(func(o): return o.id != world.pc)
	if folk.is_empty():
		return NONE
	var b: float = back(defs, folk[0])
	if kg < b * HAUL_RUNS:
		return NONE
	var u: float = clampf(kg / (b * HAUL_RUNS * 3.0), 0.3, 1.0)
	var kind := "make" if _makeable(world, defs, home_id, home, folk, stacks) else "buy"
	return {"u": u, "kind": kind, "kg": roundi(kg)}


## The hauling a household has before it, kg: every plan of home's materials still to bring, the
## firewood still to stock.
static func hauling(world, defs, home: Rect2i, out: Dictionary) -> float:
	var kg := 0.0
	var B = Lazy.l("res://sim/systems/building.gd")
	for pl in world.plans:
		if B.of_home(world, pl, home):
			var miss: Dictionary = B.missing(defs, pl)
			for it in miss:
				kg += float(defs.get_def("items", String(it)).get("weight", 0.0)) * int(miss[it])
	if out.has("fuel") and defs.has("items", "firewood"):
		kg += maxf(0.0, float(out.fuel.want) - float(out.fuel.have)) * float(defs.get_def("items", "firewood").get("weight", 0.0))
	return kg


## Whether one of `folk` can make the cart (its skill level) and each input is at home (the
## stores, their packs) or to be cut from the land about it.
static func _makeable(world, defs, home_id: String, home: Rect2i, folk: Array, stacks: Array) -> bool:
	var p := pid(defs)
	if p == "":
		return false
	var Tex = Lazy.l("res://sim/systems/textiles.gd")
	if not folk.any(func(o): return Tex.can_do(world, defs, o, p, home)):
		return false
	for inp in defs.get_def("processes", p).inputs:
		var have := Inventory.count(stacks, String(inp.item))
		for o in folk:
			have += Inventory.count(o.inventory, String(inp.item))
		if have >= int(inp.qty):
			continue
		if _land_gather(world, defs, home_id, String(inp.item)) == "":
			return false
	return true


## The gathering of the land about home that gives `it` (cut poles), or "".
static func _land_gather(world, defs, home_id: String, it: String) -> String:
	var g: String = Lazy.l("res://sim/systems/ai.gd").gather_for(defs, it)
	if g == "" or not defs.get_def("processes", g).get("requires", NONE).has("terrain_tag"):
		return ""
	return g if int(Lazy.l("res://sim/systems/tools.gd")._supply(world, defs, home_id).get(g, 0)) > 0 else ""


static func score(pri: Dictionary) -> float:
	return SCORE + SCORE_PER_U * float(pri.get("cart", NONE).get("u", 0.0))


## 0.80.1: the AI's score for `e`, who may be at the cart already: a cart under their hands (the
## making begun) keeps BEGUN more. SCORE was set for a household with one of them at the plan's
## materials (DIVIDE off the supply's score); the making is one round of six hours, all of it
## lost if the maker walks off, and whenever that housemate went to the fire the supply's DIVIDE
## came off and the maker was pulled to the plan (check_cart065 villagers_make_one_in_the_bubble:
## 1.5 h in, on 0.79.0 as well, and again 4.5 h in). Before 0.79 the second pull was hidden by luck:
## the hearth was low, so the maker's own think chose the fire (0.4), which left the work running;
## 0.79's hearths are topped up from the woodpile at once, the fire's option was gone and the
## supply's won, and the cart was never made. A fire going out in the cold (0.65) or a need that
## presses still takes them off it. Bubble only (tier 2 and the day step make it in one go).
const BEGUN := 0.06

static func score_for(defs, e, pri: Dictionary) -> float:
	return score(pri) + (BEGUN if making(defs, e) else 0.0)


## Whether `e` is at the cart's making with some of it done.
static func making(defs, e) -> bool:
	return e.action != null and String(e.action.get("type", "")) == "work" and String(e.action.get("process", "")) == pid(defs) and int(e.action.get("progress", 0)) > 0


## The AI's job for `e` toward the cart: {pid, item, gather} (gather: the land's gathering for an
## input still short at home, else ""), or {} (not theirs to do: the player, no skill, no want).
static func job(world, defs, e, pri: Dictionary) -> Dictionary:
	if e.id == world.pc or e.in_break or String(pri.get("cart", NONE).get("kind", "")) != "make":
		return NONE
	var p := pid(defs)
	var home: Rect2i = Places.home_area(world, e)
	if p == "" or home.size == Vector2i.ZERO or not Lazy.l("res://sim/systems/textiles.gd").can_do(world, defs, e, p, home):
		return NONE
	if Places.count_at(world, defs, home, _item) + Inventory.count(e.inventory, _item) > 0:
		return NONE   # (made this hour by a housemate: the want is kept an hour)
	for inp in defs.get_def("processes", p).inputs:
		var it := String(inp.item)
		if Inventory.count(e.inventory, it) + Places.count_at(world, defs, home, it) >= int(inp.qty):
			continue
		var g := _land_gather(world, defs, Places.home_id(world, e), it)
		if g == "" or not Lazy.l("res://sim/systems/ai.gd").could_do(world, defs, e, g):
			return NONE
		return {"pid": p, "item": _item, "gather": g}
	return {"pid": p, "item": _item, "gather": ""}


## The bubble: one step a think. A short input cut from the land; else to the home store that
## holds the most of what the craft takes (by weight: the poles), what it lacks fetched into the
## pack from the others, and the work there, off the shelf.
static func act(world, defs, e, j: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var home: Rect2i = Places.home_area(world, e)
	var p := String(j.get("pid", ""))
	if p == "" or home.size == Vector2i.ZERO:
		return
	if String(j.get("gather", "")) != "":
		AI._gather_by(world, defs, e, String(j.gather))
		return
	var d: Dictionary = defs.get_def("processes", p)
	var bench = bench_store(world, defs, home, d)
	if bench == null:
		AI._bench(world, e, GOAL)
		return
	for inp in d.inputs:
		var it := String(inp.item)
		var short: int = int(inp.qty) - Inventory.count(e.inventory, it) - Inventory.count(bench.storage, it)
		if short <= 0:
			continue
		for s in Places.stores(world, defs, home):
			if s != bench and Inventory.count(s.storage, it) > 0:
				if Places.touches(defs, s, e.pos):
					AI._fetch(world, defs, e, s, it, short)
				else:
					AI._walk(world, defs, e, Places.beside(world, defs, s, e.pos))
				return
		AI._bench(world, e, GOAL)   # (it was there when the job was chosen: someone took it)
		return
	if not Places.touches(defs, bench, e.pos):
		AI._walk(world, defs, e, Places.beside(world, defs, bench, e.pos))
		return
	if Lazy.l("res://sim/systems/work.gd").check(world, defs, e, p).why == "":
		AI._do(world, defs, e, {"type": "work", "process": p, "repeat": false})
	else:
		AI._bench(world, e, GOAL)


## The store at home holding the most (by weight) of what `d` takes, or null with none of it.
static func bench_store(world, defs, home: Rect2i, d: Dictionary):
	var best = null
	var best_kg := 0.0
	for s in Places.stores(world, defs, home):
		var kg := 0.0
		for inp in d.inputs:
			kg += float(defs.get_def("items", String(inp.item)).get("weight", 0.0)) * mini(int(inp.qty), Inventory.count(s.storage, String(inp.item)))
		if kg > best_kg:
			best = s
			best_kg = kg
	return best


## The hourly tier's arm for `make_cart`: an hour cutting the short input at the nearest spot (put
## by), else an hour's work on the craft (HomeCrafts' progress, the round from the stores when due).
static func act_away(world, defs, e, j: Dictionary) -> void:
	var home: Rect2i = Places.home_area(world, e)
	if home.size == Vector2i.ZERO or String(j.get("pid", "")) == "":
		return
	var g := String(j.get("gather", ""))
	if g != "":
		var AI = Lazy.l("res://sim/systems/ai.gd")
		var tag := String(defs.get_def("processes", g).get("requires", NONE).get("terrain_tag", ""))
		var spot: Vector2i = AI._nearest_tag_spot(world, defs, e.pos, tag, g, e) if tag != "" else Vector2i(-1, -1)
		if spot.x >= 0:
			Lazy.l("res://sim/systems/tiers.gd")._work_hour(world, defs, e, g, spot)
		for o in defs.get_def("processes", g).outputs:
			var n := Inventory.count(e.inventory, String(o.item))
			if n > 0:
				Places.put_away_from(world, defs, e, home, e.inventory, String(o.item), n)
		return
	Lazy.l("res://sim/systems/home_crafts.gd").act_away(world, defs, e, {"pid": String(j.pid), "item": String(j.item)})


## The day step and tier 3 (Chronicle._member_work): the short input cut (into the stores), then
## the craft once, done at once from the stores, if the hours allow it. Hours used.
static func member_day(world, defs, e, home: Rect2i, hours: float, supply: Dictionary, taken: Dictionary, slots: int, into: Array) -> float:
	if e.id == world.pc:
		return 0.0
	var pri: Dictionary = Lazy.l("res://sim/systems/priorities.gd").of(world, defs, e)
	if not pri.has("cart"):
		return 0.0
	var used := 0.0
	var C = Lazy.l("res://sim/systems/chronicle.gd")
	for i in 3:
		var j := job(world, defs, e, pri)
		if j.is_empty() or used >= hours:
			break
		var g := String(j.gather)
		if g == "":
			var Tex = Lazy.l("res://sim/systems/textiles.gd")
			var need: float = Tex.round_hours(world, defs, e, String(j.pid))
			if used + need > hours + 1e-6 or not Tex.do_round(world, defs, e, String(j.pid), home):
				break
			used += need
			var n := Inventory.count(e.inventory, _item)
			if n > 0:
				Places.put_away_from(world, defs, e, home, e.inventory, _item, n)
			break
		var short := 0
		for inp in defs.get_def("processes", String(j.pid)).inputs:
			if String(inp.item) in defs.get_def("processes", g).outputs.map(func(o): return String(o.item)):
				short = maxi(short, int(inp.qty) - Inventory.count(e.inventory, String(inp.item)) - Places.count_at(world, defs, home, String(inp.item)))
		if short <= 0:
			break
		var sub := supply.duplicate()
		sub[g] = mini(int(supply.get(g, 1 << 30)), int(taken.get(g, 0)) + short)
		var got: float = C._work(world, defs, e, g, hours - used, into, slots, sub, taken, home)
		if got <= 0.0:
			break
		used += got
	return used


## Trade (`Trade._worth`, live): a cart is worth WANT_WORTH more to a household that wants one,
## IDLE_WORTH to one with no hauling for it (or for a second); the one they have, its worth.
static func worth_mult(world, defs, e) -> float:
	if e == null or e.ai.has("trader"):
		return 1.0
	var hid := Places.home_id(world, e)
	if hid == "" or Places.is_group_home(hid):
		return 1.0
	var P = Lazy.l("res://sim/systems/priorities.gd")
	var people: Array = P.members(world, hid)
	var n := household(world, defs, Places.area(world, hid), people)
	if n == 1:
		return 1.0
	if n >= 2:
		return IDLE_WORTH
	return WANT_WORTH if P.of(world, defs, e).has("cart") else IDLE_WORTH


## The chore board's words for the cart want: "A handcart to make: 120 kg to haul" /
## "A handcart to buy from a trader: 120 kg to haul, and nobody here can make one".
static func want_words(defs, w: Dictionary) -> String:
	var label := String(defs.get_def("items", item(defs)).get("label", "Handcart")).to_lower()
	if String(w.get("kind", "")) == "make":
		return "A %s to make: %d kg to haul" % [label, int(w.get("kg", 0))]
	return "A %s to buy from a trader: %d kg to haul, and nobody here can make one" % [label, int(w.get("kg", 0))]


## 0.94 (designer: "carrying a handcart, a fight's start drops the cart and whatever overloads
## you into a pile where you stand"): everyone, the player and villagers alike. The cart goes
## first, then what Put away would put away (never what is worn, in hand, the tool, the pouch
## and its coin, the belt and what is on it, one light), heaviest first, until what is left is
## within the carry limit without a cart. Not aboard a boat (nowhere to drop it). A pile is the
## 0.72.1 spill's: anyone's to pick up again. Returns how many things went.
static func drop_for_fight(world, defs, e) -> int:
	if e == null or e.kind != "person" or e.pos == null or Inventory.carry_mult(defs, e.inventory) <= 1.0:
		return 0
	var Work = Lazy.l("res://sim/systems/work.gd")
	var pile = Work.spill_pile(world, defs, e, true)
	if pile == null:
		return 0
	var moved := {}
	for st in e.inventory.duplicate():
		if float(defs.get_def("items", String(st.item)).get("carry_mult", 1.0)) > 1.0:
			var got: Dictionary = Inventory.move(e.inventory, pile.storage, String(st.item), int(st.qty))
			if int(got.get("qty", 0)) > 0:
				moved[String(st.item)] = int(moved.get(String(st.item), 0)) + int(got.qty)
	var limit: float = Inventory.carry_limit(defs, e)
	var rows: Array = Lazy.l("res://sim/systems/buildings.gd").put_away_list(defs, e)
	rows.sort_custom(func(a, b):
		var wa := float(defs.get_def("items", String(a[0])).get("weight", 0.0))
		var wb := float(defs.get_def("items", String(b[0])).get("weight", 0.0))
		return wa > wb if wa != wb else String(a[0]) < String(b[0]))
	for row in rows:
		var item := String(row[0])
		var w := float(defs.get_def("items", item).get("weight", 0.0))
		if w <= 0.0:
			continue
		var n := 0
		while n < int(row[1]) and Inventory.weight(defs, e.inventory) > limit + 1e-6:
			if int(Inventory.move(e.inventory, pile.storage, item, 1).get("qty", 0)) <= 0:
				break
			n += 1
		if n > 0:
			moved[item] = int(moved.get(item, 0)) + n
		if Inventory.weight(defs, e.inventory) <= limit + 1e-6:
			break
	if moved.is_empty():
		return 0
	world.index_structures(defs)
	world.record("dropped_for_fight", [e.id], {"items": moved, "pile": int(pile.id), "x": e.pos.x, "y": e.pos.y})
	_remember_drop(e, int(pile.id), moved)   # 0.95: taken up again once the fight is over (pick_up_job; the player's, player_minute)
	var total := 0
	for k in moved:
		total += int(moved[k])
	return total


# --- 0.95: taken up again after the fight ---------------------------------------------------------

## 0.95 (playtest: "If villagers drop handcarts and items so they aren't overloaded for combat they
## should pick them up again afterwards"): a villager remembers what drop_for_fight put down
## (`ai.dropped` {p: the pile's id, items: {item: qty}}, whole numbers, saved) and, out of the fight
## and calm (no fight, not in a break, no hostile within CALM_TILES), walks back and takes it up
## (AI goal PICK_UP_GOAL, PICK_UP_SCORE: above idling and the day's chores, below a pressing need,
## a fight, or bed when sick). The hourly tier, tier 3 (as they are lowered), and the day step take
## it back at once, without the walk. Gone from the pile (someone else took it, or tidied it away),
## it is forgotten. The player's own (0.95, the designer: "fights are watched; the optimal moves are
## automatic"): player_minute takes it back once calm while they stand beside the pile, or when they
## next step beside it; never walked there for them (told where it lies as the fight ends).
const DROPPED := "dropped"
const PICK_UP_GOAL := "pick_up"
const PICK_UP_SCORE := 0.42
const CALM_TILES := 8


static func _remember_drop(e, pile_id: int, moved: Dictionary) -> void:
	var mem = e.ai.get(DROPPED)
	var items := {}
	if mem is Dictionary and int(mem.get("p", -1)) == pile_id:
		for k in mem.get("items", {}):
			items[String(k)] = int(mem.items[k])
	for k in moved:
		items[String(k)] = int(items.get(String(k), 0)) + int(moved[k])
	e.ai[DROPPED] = {"p": pile_id, "items": items}


## The pile `e` dropped things on for a fight, while it still holds any of them; else null, and
## the memory is forgotten.
static func dropped_pile(world, e):
	var mem = e.ai.get(DROPPED)
	if not mem is Dictionary:
		return null
	var pid := int(mem.get("p", -1))
	for s in world.structures:
		if int(s.id) == pid and s.has("storage"):
			for k in mem.get("items", {}):
				if Inventory.count(s.storage, String(k)) > 0:
					return s
			break
	e.ai.erase(DROPPED)
	return null


## Whether `e` is calm enough to go back for it: out of any fight, not in a break, no hostile near.
static func calm(world, e) -> bool:
	if not e.combat.is_empty() or e.in_break or e.pos == null or not e.alive:
		return false
	for h in world.hostiles():
		if h.alive and h.pos != null and maxi(absi(h.pos.x - e.pos.x), absi(h.pos.y - e.pos.y)) <= CALM_TILES:
			return false
	return true


## The AI's option, or {}: only for one who remembers a drop, so a dictionary look for everyone else.
static func pick_up_job(world, defs, e) -> Dictionary:
	if e.id == world.pc or not e.ai.has(DROPPED) or not calm(world, e):
		return {}
	var s = dropped_pile(world, e)
	if s == null:
		return {}
	return {"name": PICK_UP_GOAL, "pile": int(s.id), "score": PICK_UP_SCORE}


## What of the memory is still on the pile, the cart first: [[item, qty], ...].
static func _still_there(defs, e, s) -> Array:
	var out := []
	var items: Dictionary = e.ai[DROPPED].get("items", {})
	var keys: Array = items.keys()
	keys.sort_custom(func(a, b):
		var ca := float(defs.get_def("items", String(a)).get("carry_mult", 1.0))
		var cb := float(defs.get_def("items", String(b)).get("carry_mult", 1.0))
		return ca > cb if ca != cb else String(a) < String(b))
	for k in keys:
		var n := mini(int(items[k]), Inventory.count(s.storage, String(k)))
		if n > 0:
			out.append([String(k), n])
	return out


## The bubble: to beside the pile, then each thing taken up through Commands (`take` at the pile),
## the cart first (it makes the room for the rest). Then forgotten, whatever would not fit left.
static func pick_up_act(world, defs, e, goal: Dictionary) -> void:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var s = dropped_pile(world, e)
	if s == null:
		return
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	if maxi(absi(at.x - e.pos.x), absi(at.y - e.pos.y)) > 1:
		var by: Vector2i = Places.free_beside(world, Rect2i(at, Vector2i.ONE), e.pos)
		if by.x < 0 or not AI._walk(world, defs, e, by):
			e.ai.erase(DROPPED)   # (no way back to it: let it go, the household's tidying may)
		return
	for row in _still_there(defs, e, s):
		var n := mini(int(row[1]), Inventory.room_for(defs, e, String(row[0])))
		if n > 0:
			AI._do(world, defs, e, {"type": "take", "item": String(row[0]), "qty": n, "at": int(s.id)})
	e.ai.erase(DROPPED)


## Away (the hourly tier's arm, tier 3 as they are lowered, the day step): taken back at once if
## the pile still holds it, as much as the pack takes.
static func pick_up_now(world, defs, e) -> void:
	if not e.ai.has(DROPPED):
		return
	var s = dropped_pile(world, e)
	if s == null:
		return
	for row in _still_there(defs, e, s):
		var n := mini(int(row[1]), Inventory.room_for(defs, e, String(row[0])))
		if n > 0:
			Inventory.move(s.storage, e.inventory, String(row[0]), n)
	e.ai.erase(DROPPED)
	Lazy.l("res://sim/core/commands.gd").clear_empty_piles(world, defs)


## 0.95: the player's own drop, once a game minute (Sim's minute, after the fight's turn): calm and
## beside the pile, taken back up at once (`took_back`); calm and away from it, told once where it lies
## (`dropped_where`), and taken up whenever they step beside it. Only for a player who remembers a
## drop: a dictionary look for everyone else.
static func player_minute(world, defs) -> void:
	var pc = world.pc_entity()
	if pc == null or not pc.alive or not pc.ai.has(DROPPED) or not world.arena.is_empty() or not calm(world, pc):
		return
	var s = dropped_pile(world, pc)
	if s == null:
		return
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	if maxi(absi(at.x - pc.pos.x), absi(at.y - pc.pos.y)) > 1:
		if not pc.ai[DROPPED].has("told"):
			pc.ai[DROPPED]["told"] = 1
			var b: String = Places.bearing(Rect2i(pc.pos, Vector2i.ONE), at)
			world.record("dropped_where", [pc.id], {"x": at.x, "y": at.y, "d": maxi(absi(at.x - pc.pos.x), absi(at.y - pc.pos.y)), "way": b, "cart": int(_has_cart(defs, pc.ai[DROPPED].get("items", {}))), "c": carrier_of(defs, pc.ai[DROPPED].get("items", {}))}, false)
		return
	var took := {}
	for row in _still_there(defs, pc, s):
		var n := mini(int(row[1]), Inventory.room_for(defs, pc, String(row[0])))
		if n > 0:
			var got: Dictionary = Inventory.move(s.storage, pc.inventory, String(row[0]), n)
			if int(got.get("qty", 0)) > 0:
				took[String(row[0])] = int(got.qty)
	pc.ai.erase(DROPPED)
	Lazy.l("res://sim/core/commands.gd").clear_empty_piles(world, defs)
	if not took.is_empty():
		world.record("took_back", [pc.id], {"items": took, "cart": int(_has_cart(defs, took))}, false)


static func _has_cart(defs, items: Dictionary) -> bool:
	for k in items:
		if float(defs.get_def("items", String(k)).get("carry_mult", 1.0)) > 1.0:
			return true
	return false


## 1.2: the load-carrier among `items` ({item: n}) with the best `carry_mult` ("handcart", "sumpter_pack"), or "".
static func carrier_of(defs, items: Dictionary) -> String:
	var best := ""
	var m := 1.0
	for k in items:
		var c := float(defs.get_def("items", String(k)).get("carry_mult", 1.0))
		if c > m or (c == m and c > 1.0 and String(k) < best):
			m = c
			best = String(k)
	return best
