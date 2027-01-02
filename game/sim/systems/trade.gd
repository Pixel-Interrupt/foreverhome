extends RefCounted
## Trade (Slice 5, piece T; design 4.4): barter by need and scarcity, coin as an item.
##
## Value is what an item does for *this* person now: the sum over its properties of
## (amount × how badly their matching need wants it × how scarce that property is at
## their place), plus what gear and materials are good for from small config tables
## (`trade` in data/config). Coin (any item tagged "coin") is worth `coin_value` to
## everyone, hungry or full. Nobody initiates a trade in this slice: the player offers
## through the Trade sheet (`trade {of, give, take}`), and the other side accepts when what
## they're given is worth, to them, what they give up (a little less from a friend), or
## refuses and says roughly what more they'd want. A trade moves items; the ledger is
## untouched. Prices are the storyteller's voice: when food at a place is twice its
## plentiful worth, word reaches the player through the rumour path (`rumours`).
##
## 0.50.3 (the player's playtest of 0.50.2):
##  - Kept animals are traded on the same table, as `animal:<kind>` lines (`ANIMAL`): worth to
##    whoever holds or would hold one what it gives (its product for `animal_days` days, valued
##    as that product is to them, so a hungry place prizes its goats), what it would butcher to,
##    and a mouser's keep; a place keeps its last (Livestock.MIN_KEPT) and sells no young or
##    sitting hen. It replaces the fixed `livestock.price` ("can't buy animals in spring year
##    1 because they cost dried berries and I can't dry berries").
##  - Things nobody uses up (gear, clothes, tools, and kept animals) are worth less to a
##    household that has more than one a head already (`held_mult`, config `trade.held`): the
##    scarcity rule, for what is owned rather than eaten ("I can just make a couple of spears").
##  - Coin is worth more (`coin_value` 8, was 2: a day's food was nine coin, Orrin's whole hoard
##    two days' eating).
##
## 0.53 (playtest: "'nearly rotten' goods should be worth less, AFAIK I can sell them for the same
## as new ones"): what spoils is worth what is left of it (`fresh_mult`): fresh in full, falling
## with its freshness to `trade.fresh_floor` of it when it is about to rot, reckoned on the very
## stacks that would change hands (the giver's pack, or the seller's pack then store, as a trade
## moves them).

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Far := preload("res://sim/systems/far.gd")   # slice 7: a trader from beyond the map values by their home's needs
const Quality := preload("res://sim/systems/quality.gd")  # 0.30: good and fine gear is worth more

const NONE := {}
const NO_TAGS := []
const COIN_TAG := "coin"
const DISLIKE := -20.0      # below this opinion of you they won't trade at all (as a chat)
const NEAR := 1.5
const REMEDY_WANT := 2.0    # 0.46: what a remedy is worth more to someone it would help now
const ANIMAL := "animal:"    # 0.50.3: a table line for one kept animal of a kind ("animal:goat")
const ANIMAL_DAYS := 25.0    # (default for config trade.animal_days)
const HELD := 1.0            # (default for config trade.held)
const GIVE_WITHIN := 10      # 0.50.3: how near (tiles) an animal of yours must be to hand it over

## Slice 7: while a trader's dealings value many things at one place at once (Far._deal sets
## it to {} and back to null), a place's scarcity of a property is worked out once: prices
## as they stood when the dealing began. Null otherwise: every value is live.
static var memo = null


# --- value ---------------------------------------------------------------------------------

## What one of `item` is worth to `e` right now. 0.30: `item` may name a grade
## (Inventory.key: "spear+2" is a fine spear), worth a quarter more a grade.
static func value(world, defs, e, item: String) -> float:
	if is_animal(item):   # 0.50.3
		return animal_worth(world, defs, e, animal_kind(item))
	if item.contains("#"):   # 0.68: a written plan, by what it teaches (systems/calligraphy.gd)
		return Lazy.l("res://sim/systems/calligraphy.gd").value_to(world, defs, e, Inventory.key_plan(item))
	if item.contains("@"):   # 0.64: an enchanted thing, worth more while its enchantment holds (systems/enchant.gd)
		var en := Inventory.key_en(item)
		return value(world, defs, e, Inventory.key(Inventory.key_item(item), Inventory.key_grade(item))) * Lazy.l("res://sim/systems/enchant.gd").worth_mult(world, defs, en)
	var q := Inventory.key_grade(item)
	if q > 0:
		return value(world, defs, e, Inventory.key_item(item)) * Quality.worth_mult(q)
	if e != null and e.ai.has("trader"):  # slice 7: their far home's worth of it (its store, what it makes and wants)
		return Far.trader_worth(world, defs, e, item)
	return _worth(world, defs, e, item, true)


## What one of `item` is worth to anyone with every need met and nothing scarce: the
## plentiful price (seeds are valued by it; the sheet can show it as a baseline).
static func base_worth(defs, item: String) -> float:
	if is_animal(item):
		return animal_worth(null, defs, null, animal_kind(item))
	if item.contains("#"):   # 0.68: a written plan's plentiful worth
		return Lazy.l("res://sim/systems/calligraphy.gd").worth(defs, Inventory.key_plan(item))
	return _worth(null, defs, null, item, false)


## 0.97: what one coin is worth now: `coin_value`, less as more is struck on the land
## (systems/mint.gd: x supply / (supply + minted)); exactly `coin_value` while none has been. Every
## price in coin follows it (Far's and Trip's dealings, the Prices tab).
static func coin_worth(world, defs) -> float:
	var cv := float(defs.config.trade.coin_value)
	if world == null:
		return cv
	return cv * Lazy.l("res://sim/systems/mint.gd").debase(world, defs)


## 0.71: `parts`, when a Dictionary, is filled with how the worth is made up (systems/pricing.gd
## follows each part through a lot): "props" {prop: what it adds}, "want" {prop: the need's
## multiplier}, "raw" (the sum before the household's multipliers: held, bent, carts).
static func _worth(world, defs, e, item: String, live: bool, parts = null) -> float:
	var cfg: Dictionary = defs.config.trade
	var d: Dictionary = defs.get_def("items", item)
	if d.is_empty():
		return 0.0
	if COIN_TAG in d.get("tags", NO_TAGS):
		return coin_worth(world, defs) if live else float(cfg.coin_value)
	var v := 0.0
	var props: Dictionary = d.get("properties", NONE)
	var per_point: Dictionary = cfg.property_value
	var keys: Array = props.keys()
	keys.sort()
	for prop in keys:
		var amount := float(props[prop])
		var per := float(per_point.get(prop, 0.0))
		if amount <= 0.0 or per <= 0.0:
			continue
		var mult := 1.0
		if live:
			mult = want(defs, e, need_for(defs, prop)) * scarcity(world, defs, e, prop)
			if prop == "nutrition" and e != null and world.time < int(e.ai.get("dread_until", 0)):
				mult *= Lazy.l("res://sim/systems/news.gd").DREAD   # 0.38: hard times heard of (News.dread)
		v += amount * per * mult
		if parts != null:
			parts.get_or_add("props", {})[prop] = amount * per * mult
			parts.get_or_add("want", {})[prop] = want(defs, e, need_for(defs, prop)) if live else 1.0
	var gear: Dictionary = cfg.gear_value
	if d.has("weapon"):
		v += _average_damage(String(d.weapon.damage)) * float(gear.get("damage", 0.0))
	if int(d.get("armour", 0)) > 0:
		v += int(d.armour) * float(gear.get("armour", 0.0))
	if int(d.get("block", 0)) > 0:   # 0.42: a shield's block is armour while held
		v += int(d.block) * float(gear.get("armour", 0.0))
	var mv := float(cfg.material_value.get(item, 0.0))
	if live and e != null and mv > 0.0 and d.has("remedy") and Lazy.l("res://sim/systems/remedies.gd").refusal(world, defs, e, item) == "":
		mv *= REMEDY_WANT   # 0.46: a remedy that would help them now (sick, hurt)
	elif live and e != null and mv > 0.0 and d.has("remedy") and not d.remedy.has("hp") and Lazy.l("res://sim/systems/remedies.gd").short_for_winter(world, defs, e):
		mv *= Lazy.l("res://sim/systems/remedies.gd").NO_HEALER_WANT   # 0.89: nobody at home to brew, short of what they keep for winter
	v += mv
	v += _seed_worth(defs, item)
	if v <= 0.0:
		v = float(d.get("weight", 0.0)) * float(cfg.base_value)
	if parts != null:
		parts["raw"] = v
	if live and e != null and is_kept_thing(defs, item):   # 0.50.3: the more of it they have, the less one more is worth
		v *= held_mult(defs, holding(world, defs, e, item))
		v *= Lazy.l("res://sim/systems/knowledge.gd").want_mult(defs, e, item)   # 0.68: a thing they can't make for themselves is worth more to them
	if live and e != null:   # 0.54 (systems/bent.gd): what their village makes, they have to spare: farmers sell food, miners stone
		v *= Lazy.l("res://sim/systems/bent.gd").goods_mult(world, defs, e, item)
	if live and e != null and float(d.get("carry_mult", 1.0)) > 1.0:   # 0.65: a cart to a household with hauling to do (systems/carts.gd)
		v *= Lazy.l("res://sim/systems/carts.gd").worth_mult(world, defs, e)
	return v


# --- 0.50.3: what is kept, not used up --------------------------------------------------------

## Whether an item is one people keep rather than use up: gear (a weapon, armour, a shield),
## clothes (a slot), a tool. Food, fuel and materials are valued by the needs and scarcity.
static func is_kept_thing(defs, item: String) -> bool:
	var d: Dictionary = defs.get_def("items", item)
	if d.is_empty() or COIN_TAG in d.get("tags", NO_TAGS):
		return false
	return d.has("weapon") or int(d.get("armour", 0)) > 0 or int(d.get("block", 0)) > 0 or d.has("slot") or "tool" in d.get("tags", NO_TAGS)


## [how many of it `e`'s household holds (their pack and every store at home: any grade), how
## many people it is for]. Someone with no home counts their pack, for one.
static func holding(world, defs, e, item: String) -> Array:
	var n := Inventory.count(e.inventory, item)
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return [n, 1]
	var area := Places.area(world, home)
	for s in Places.stores(world, defs, area):
		n += Inventory.count(s.storage, item)
	return [n, maxi(1, Places.members(world, home).size())]


## The scarcity rule for what is kept: full worth while the household has no more than one a
## head; beyond that 1 / (1 + held x (n - people) / people): two a head halves it, three a
## head a third. `got` is [n, people].
static func held_mult(defs, got: Array) -> float:
	var n := float(got[0])
	var p := maxf(1.0, float(got[1]))
	var k := float(defs.config.trade.get("held", HELD))
	return 1.0 / (1.0 + k * maxf(0.0, n - p) / p)


# --- 0.50.3: kept animals on the table ---------------------------------------------------------

static func is_animal(k: String) -> bool:
	return k.begins_with(ANIMAL)


static func animal_kind(k: String) -> String:
	return k.substr(ANIMAL.length())


## What one kept animal of `kind` is worth to `e` now (e null: the plentiful worth): its
## product for `animal_days` days, each valued as that product is to them; what it would
## butcher to; a mouser's keep (`mouser_worth` a point). Then the held rule over the grown
## animals of that kind their place keeps.
static func animal_worth(world, defs, e, kind: String) -> float:
	var a: Dictionary = defs.get_def("animals", kind)
	var lv: Dictionary = a.get("livestock", NONE)
	if lv.is_empty():
		return 0.0
	var cfg: Dictionary = defs.config.trade
	var live: bool = world != null and e != null and not e.ai.has("trader")
	var v := 0.0
	for s in a.get("drops", NO_TAGS):
		v += (value(world, defs, e, String(s.item)) if live else base_worth(defs, String(s.item))) * int(s.qty)
	if lv.has("product"):
		var pi := String(lv.product.item)
		# 0.54: a yearly product (a fleece) counts its years in those days, and at least a year's
		var days := float(cfg.get("animal_days", ANIMAL_DAYS))
		if bool(lv.product.get("yearly", false)):
			days = maxf(1.0, days / float(Clock.year_days(defs.config.calendar)))
		v += (value(world, defs, e, pi) if live else base_worth(defs, pi)) * int(lv.product.qty) * days
	v += float(lv.get("mouser", 0.0)) * float(cfg.get("mouser_worth", 0.0))
	v += float(lv.get("stock_worth", 0.0))   # 0.60 (playtest: "sheep should be pricier"): a yearly fleece counted once left a sheep at a tenth of a goat; a sheep is now worth a goat
	if live:
		v *= held_mult(defs, animals_held(world, defs, e, kind))
		var Haul = Lazy.l("res://sim/systems/haulage.gd")
		if kind == Haul.draws(defs) and Haul.wants_cow(world, defs, Places.home_id(world, e)):   # 1.5 (cart_cows)
			v += Lazy.l("res://sim/systems/droving.gd").PULLS
	return v


## [grown animals of `kind` `e`'s place keeps, its people]: the held rule's count for an animal.
static func animals_held(world, defs, e, kind: String) -> Array:
	var home := Places.home_id(world, e)
	var n := 0
	if home != "" and world.place_ids.has(home):
		for o in Lazy.l("res://sim/systems/livestock.gd").owned(world, home):
			if o.alive and o.animal == kind and Lazy.l("res://sim/systems/livestock.gd")._sellable(world, o):
				n += 1
	return [n, maxi(1, Places.members(world, home).size()) if home != "" else 1]


## How many of `kind` `e` could hand over now: kept by their home's place, grown, not sitting,
## in sight (within GIVE_WITHIN tiles) in the bubble. (A place's last is a villager's rule:
## `Livestock.for_sale`.)
static func animals_to_give(world, defs, e, kind: String) -> Array:
	var out := []
	var home := Places.home_id(world, e)
	if home == "" or not world.place_ids.has(home) or e.pos == null:
		return out
	var L = Lazy.l("res://sim/systems/livestock.gd")
	for a in L.owned(world, home):
		if a.alive and a.animal == kind and a.tier == 1 and a.pos != null and L._sellable(world, a) \
				and maxi(absi(a.pos.x - e.pos.x), absi(a.pos.y - e.pos.y)) <= GIVE_WITHIN:
			out.append(a)
	return out


## How many of a key `e` can put down: items in the pack, or animals of theirs in sight.
static func count_to_give(world, defs, e, k: String) -> int:
	if is_animal(k):
		return animals_to_give(world, defs, e, animal_kind(k)).size()
	return count_key(e.inventory, k)


## The animal lines `e` could offer, [{item, qty}] by kind.
static func animals_on_hand(world, defs, e) -> Array:
	var out := []
	for kind in defs.ids("animals"):
		if defs.get_def("animals", kind).has("livestock"):
			var n := animals_to_give(world, defs, e, kind).size()
			if n > 0:
				out.append({"item": ANIMAL + kind, "qty": n})
	return out


## Why `e` couldn't take one in ("" if they could): a home that is a map place keeps animals.
static func keep_refusal(world, e) -> String:
	var home := Places.home_id(world, e)
	if home == "" or not world.place_ids.has(home) or e.ai.has("trader"):
		return "%s has nowhere to keep it." % e.name
	return ""


## How badly a need wants more: 1 at or above `want.full_at`, rising to `want.max` at 0.
static func want(defs, e, need: String) -> float:
	if e == null or need == "" or not defs.has("needs", need):
		return 1.0
	var w: Dictionary = defs.config.trade.want
	var full := float(w.full_at)
	var level: float = e.needs.get(need, 100.0)
	if level >= full or full <= 0.0:
		return 1.0
	return 1.0 + (float(w.max) - 1.0) * (full - level) / full


## The need a property satisfies ("nutrition" -> "food"), or "".
static func need_for(defs, prop: String) -> String:
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).get("satisfied_by", "") == prop:
			return id
	return ""


## Scarcer things cost more: 1 + k / (1 + days of the property in the stores of e's place,
## per person). Properties nobody uses up by the day (insulation, comfort...) are never
## scarce. Someone with no home counts what's in their pack.
## 0.71 (playtest: "a well-stocked root cellar pays less per unit as you sell more"): and past
## `plenty_days` a head a full larder wants more less and less (`of_days`); `offset` is units of
## the property more (or, below 0, fewer) than they hold now: the stock a unit of a lot would meet
## (systems/pricing.gd).
static func scarcity(world, defs, e, prop: String, offset := 0.0) -> float:
	var use := daily_use(defs, prop)
	if use <= 0.0 or e == null:
		return 1.0
	var got := stock_base(world, defs, e, prop)
	return of_days(defs, maxf(0.0, float(got[0]) + offset) / float(got[1]))


## [units of a property e's household holds, what they use of it a day]: the scarcity rule's
## stock (kept in `memo` while a trader deals: prices as they stood when the dealing began).
static func stock_base(world, defs, e, prop: String) -> Array:
	var use := daily_use(defs, prop)
	var home := Places.home_id(world, e)
	var key := home + "|" + prop
	if memo != null and home != "" and memo.has(key):
		return memo[key]
	var units := 0.0
	var people := 1
	if home == "":
		units = property_in(defs, e.inventory, prop)
	else:
		units = stock(world, defs, home, prop)
		people = maxi(1, members(world, home).size())
	var out := [units, maxf(1e-9, people * use)]
	if memo != null and home != "":
		memo[key] = out
	return out


## The scarcity factor at `days` of a property a head: 1 + k / (1 + days), and (0.71) past
## `plenty_days` x 1 / (1 + glut x (days - plenty) / plenty): a larder with twice plenty in it
## wants the next meal half as much. Far places' food goes by it too (Far.worth).
static func of_days(defs, days: float) -> float:
	var cfg: Dictionary = defs.config.trade
	var out: float = 1.0 + float(cfg.scarcity) / (1.0 + days)
	var plenty := float(cfg.get("plenty_days", 0.0))
	if plenty > 0.0 and days > plenty:
		out /= 1.0 + float(cfg.get("glut", 0.0)) * (days - plenty) / plenty
	return out


## Units of a property one person uses in a day: from the need it satisfies when that need
## drains at a constant rate (food, water), else the config's `daily_use` (fuel), else 0.
static func daily_use(defs, prop: String) -> float:
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		if d.get("satisfied_by", "") == prop and d.change.driver == "constant":
			return 100.0 / float(d.change.empty_after_hours) * 24.0
	return float(defs.config.trade.daily_use.get(prop, 0.0))


## Units of a property in a list of stacks.
static func property_in(defs, stacks: Array, prop: String) -> float:
	var n := 0.0
	for st in stacks:
		n += float(defs.get_def("items", st.item).get("properties", NONE).get(prop, 0.0)) * st.qty
	return n


## Units of a property in every store of a place.
static func stock(world, defs, place_id: String, prop: String) -> float:
	var area := Places.area(world, place_id)
	var n := 0.0
	for s in world.structures:
		if Places.is_store(defs, s) and area.has_point(Vector2i(s.pos[0], s.pos[1])):   # 0.38 playtest: not a nest's eggs
			n += property_in(defs, s.storage, prop)
	return n


## Living people whose home is the place.
static func members(world, place_id: String) -> Array:
	return Places.members(world, place_id).duplicate()   # 0.55 (speed): the roster's (the same people, in id order), not a scan of everyone


## The place's price of food against plenty: its scarcity factor for nutrition.
static func food_scarcity(world, defs, place_id: String) -> float:
	var use := daily_use(defs, "nutrition")
	if use <= 0.0:
		return 1.0
	var people := maxi(1, members(world, place_id).size())
	var days := stock(world, defs, place_id, "nutrition") / (people * use)
	return of_days(defs, days)   # (0.71: with the glut past plenty)


## A seed is worth a share (`seed_value`) of what one sowing of it harvests, at the
## plentiful price, divided by the seeds a sowing takes.
static func _seed_worth(defs, item: String) -> float:
	var cfg: Dictionary = defs.config.trade
	for cid in defs.ids("crops"):
		var c: Dictionary = defs.get_def("crops", cid)
		if c.seed != item:
			continue
		var harvest := 0.0
		for y in c.yields:
			if y.item != item:
				harvest += base_worth(defs, y.item) * int(y.qty)
		var per_sowing := 1
		for pid in defs.ids("processes"):
			var p: Dictionary = defs.get_def("processes", pid)
			if p.get("plants", "") == cid:
				for inp in p.inputs:
					if inp.item == item:
						per_sowing = maxi(1, int(inp.qty))
		return harvest * float(cfg.seed_value) / per_sowing
	return 0.0


## "d6" -> 3.5, "2d6" -> 7.
static func _average_damage(dice: String) -> float:
	var count := 1
	var left := dice.get_slice("d", 0)
	if left != "":
		count = int(left)
	var faces := int(dice.get_slice("d", 1))
	return count * (faces + 1) / 2.0


# --- offers --------------------------------------------------------------------------------

## Why `target` won't trade with `asker` at all, or "".
static func refusal(world, defs, asker, target) -> String:
	if not target.alive:
		return "%s is dead." % target.name
	if target.in_break:
		return "%s isn't listening: %s." % [target.name, target.break_state.get("why", "a bad spell")]
	if target.action != null and target.action.type == "sleep":
		return "%s is asleep." % target.name
	if target.hostile or not target.combat.is_empty():
		return "%s wants nothing to do with you." % target.name
	if Lazy.l("res://sim/systems/mercantile.gd").open_to_all(world, defs, target):
		return ""   # 1.3 (market_day): on market day everyone there trades with anyone
	var shun: String = Lazy.l("res://sim/systems/repute.gd").shun_words(world, defs, target, asker)   # 0.59: a stranger who has heard ill of you
	if shun != "":
		return shun
	if Social.opinion(world, target.id, asker.id) < DISLIKE:
		return "%s has nothing to trade with you." % target.name
	return ""


## Whether someone is at their home place (then they trade from its store too).
static func at_home(world, e) -> bool:
	return e.pos != null and Places.home_area(world, e).has_point(e.pos)


## What `target` sells from, in the order it's taken: their pack, then the home store
## when they're at home.
## 0.58 (everything in its place): every store at home, the one by their bed first (the coin and
## the spare tools are in the storehouse now, the spears in the armoury), as Asks gives from.
static func sources(world, defs, target) -> Array:
	var out := [target.inventory]
	if at_home(world, target):
		var home: Rect2i = Places.home_area(world, target)
		var st = Places.store(world, defs, target, home)
		if st != null:
			for s in Places.take_order(world, defs, home, st):
				out.append(s.storage)
	return out


## 1.7 (own_gear_not_for_sale; the designer: "Maybe don't sell stuff you're short of mate, just bring the stuff you
## have plenty of"): what somebody out trading has on them for themselves, {key: n}: what they set out with that isn't
## goods (`kit`: the sling in hand, the shield, their cloak, the food for the road), the finest of it first. The stalls they call
## at never see it (Far, Rounds); nor do you. Coin is for dealing with. {} for anybody not on a trading round.
static func own_kit(defs, target) -> Dictionary:
	var kit: Dictionary = target.ai.get("round", target.ai.get("trader", {})).get("kit", {})
	if kit.is_empty():
		return {}
	var left := {}
	for item in kit:
		if not COIN_TAG in defs.get_def("items", String(item)).get("tags", NO_TAGS):
			left[String(item)] = int(kit[item])
	var stacks: Array = target.inventory.filter(func(st): return int(left.get(String(st.item), 0)) > 0)
	stacks.sort_custom(func(a, b): return Inventory.grade(a) > Inventory.grade(b) if Inventory.grade(a) != Inventory.grade(b) else Inventory.stack_key(a) < Inventory.stack_key(b))
	var out := {}
	for st in stacks:
		var n := mini(int(st.qty), int(left[String(st.item)]))
		if n > 0:
			out[Inventory.stack_key(st)] = int(out.get(Inventory.stack_key(st), 0)) + n
			left[String(st.item)] = int(left[String(st.item)]) - n
	return out


## What `target` has to offer, pack and store together: [{item, qty}] sorted by id.
## 0.30: a graded thing is its own line, `item` being its key ("spear+2").
static func on_offer(world, defs, target) -> Array:
	var counts := {}
	for src in sources(world, defs, target):
		for st in src:
			var k := Inventory.stack_key(st)   # (0.64: an enchanted one its own line; 0.68: a plan of each thing its own)
			counts[k] = int(counts.get(k, 0)) + int(st.qty)
	var own := own_kit(defs, target)
	for k in own:
		counts[k] = int(counts.get(k, 0)) - int(own[k])
		if int(counts[k]) <= 0:
			counts.erase(k)
	var ids: Array = counts.keys()
	ids.sort()
	var out := []
	for id in ids:
		out.append({"item": id, "qty": counts[id]})
	for kind in Lazy.l("res://sim/systems/livestock.gd").for_sale(world, defs, target):   # 0.50.3: the animals they'd part with
		out.append({"item": ANIMAL + kind, "qty": Lazy.l("res://sim/systems/livestock.gd").sellable_count(world, defs, target, kind)})
	return out


## How many of a key (an item of one grade: "spear" is the plain one) `target` can sell.
static func count_on_offer(world, defs, target, item: String) -> int:
	if is_animal(item):   # 0.50.3
		var L = Lazy.l("res://sim/systems/livestock.gd")
		return L.sellable_count(world, defs, target, animal_kind(item)) if animal_kind(item) in L.for_sale(world, defs, target) else 0
	var n := 0
	for src in sources(world, defs, target):
		n += count_key(src, item)
	return maxi(0, n - int(own_kit(defs, target).get(item, 0)))


## How many of a key are in the stacks: exactly that grade.
static func count_key(stacks: Array, k: String) -> int:
	return Inventory.count_exact(stacks, Inventory.key_item(k), Inventory.key_grade(k), Inventory.key_en(k), Inventory.key_plan(k))   # 0.64: and its enchantment (none for a plain key); 0.68: and its plan


## A plain key that asks for more than there are plain ones is met from the better grades,
## the plainest first: {key: qty} naming exactly what would move from `lists`.
static func _exact(lists: Array, items: Dictionary) -> Dictionary:
	var out := {}
	for k in _sorted_keys(items):
		if Inventory.key_grade(k) > 0 or is_animal(k) or k.contains("@") or k.contains("#"):   # (0.50.3: an animal has no grade; 0.64: an enchanted one is itself)
			out[k] = int(out.get(k, 0)) + int(items[k])
			continue
		var left := int(items[k])
		for q in [0, 1, 2]:
			if left <= 0:
				break
			var gk := Inventory.key(k, q)
			var there := 0
			for src in lists:
				there += Inventory.count_exact(src, k, q, Inventory.NO_EN)
			there -= int(out.get(gk, 0)) + (int(items.get(gk, 0)) if q > 0 else 0)
			var n := mini(left, maxi(there, 0))
			if n > 0:
				out[gk] = int(out.get(gk, 0)) + n
				left -= n
		if left > 0:
			out[k] = int(out.get(k, 0)) + left  # more than there is: the count check says so
	return out


## 0.53: what `qty` of `key` from `lists` is worth against fresh ones, as a trade would move them
## (each list in turn, its stacks of that grade in their order): the mean over those units of
## floor + (1 - floor) x freshness. 1 for what doesn't spoil, an animal, or nothing there.
static func fresh_mult(defs, lists: Array, key: String, qty: int) -> float:
	if is_animal(key) or qty <= 0:
		return 1.0
	var item := Inventory.key_item(key)
	if defs.get_def("items", item).get("spoilage", NONE).is_empty():
		return 1.0
	var floor_v := float(defs.config.trade.get("fresh_floor", 1.0))
	var q := Inventory.key_grade(key)
	var left := qty
	var sum := 0.0
	var n := 0
	for src in lists:
		for st in src:
			if left <= 0:
				break
			if String(st.item) != item or int(st.get("q", 0)) != q:
				continue
			var k := mini(left, int(st.qty))
			var f := maxf(0.0, Lazy.l("res://sim/systems/spoilage.gd").freshness(defs, st))
			sum += float(k) * (floor_v + (1.0 - floor_v) * f)
			n += k
			left -= k
	return 1.0 if n == 0 else sum / float(n)


## How the offer looks to `target`: {ok, give, take, need, short, verdict, words, why, lines}.
## `give` is what the asker puts down, `take` what they ask for ({item: qty} each); values
## are the target's. Accepted when give >= take × (1 − opinion / opinion_divisor).
## 0.71 (systems/pricing.gd): each line is priced unit by unit as a lot (`Pricing.lot`): what they'd
## hold by then, how fresh each one is, what would rot, what they're short of. The same whoever
## asks: a villager's offer to a villager is weighed exactly as the player's. `lines` {key: the
## reason in words}, `why` the table's strongest ("roots: they have plenty"), "" for none.
static func appraise(world, defs, asker, target, give: Dictionary, take: Dictionary) -> Dictionary:
	var cfg: Dictionary = defs.config.trade
	var gv := 0.0
	var tv := 0.0
	var from_target := sources(world, defs, target)
	var Pricing = Lazy.l("res://sim/systems/pricing.gd")
	var lines := {}
	var why := ""
	var strongest := 0.0
	for side in [[give, true, [asker.inventory]], [take, false, from_target]]:
		var table: Dictionary = side[0]
		for item in _sorted_keys(table):
			var l: Dictionary = Pricing.lot(world, defs, target, item, int(table[item]), bool(side[1]), side[2])
			if bool(side[1]):
				gv += float(l.sum)
			else:
				tv += float(l.sum)
			if String(l.words) != "":
				lines[item] = String(l.words)
				if float(l.strength) > strongest:
					strongest = float(l.strength)
					why = "%s: %s" % [key_words(defs, item, int(table[item])), String(l.words)]
	var factor: float = 1.0 - (Social.opinion(world, target.id, asker.id) + Lazy.l("res://sim/systems/finery.gd").regard(defs, asker)) / float(cfg.opinion_divisor)   # (1.5: and how finely they're dressed)
	factor *= deal_mult(world, defs, target)   # 0.54: a trading village, a market stall at home
	factor *= Lazy.l("res://sim/systems/mercantile.gd").ask_mult(world, defs, asker, target)   # 1.3: market day, trading partners
	var need := tv * factor
	var ok: bool = gv + 1e-9 >= need
	var verdict := "fair"
	if give.is_empty() and take.is_empty():
		verdict = "empty"
	elif not ok:
		verdict = "more"
	elif take.is_empty():
		verdict = "gift"
	elif gv >= need * float(cfg.pleased_at):
		verdict = "pleased"
	var out := {"ok": ok, "give": gv, "take": tv, "need": need, "short": maxf(0.0, need - gv), "verdict": verdict, "why": why, "lines": lines}
	out["words"] = _verdict_words(world, defs, asker, target, give, out)
	return out


## 0.54 (systems/bent.gd): what a village given to trade asks less (the `trade` effect), and a
## market stall at the target's home (its `market` effect): x this on what they'd want in return.
static func deal_mult(world, defs, target) -> float:
	if target == null or target.ai.has("trader"):
		return 1.0
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var m: float = 1.0 - clampf(Bent.effect_of(world, defs, target, "trade"), 0.0, 0.4)
	var h: String = Places.home_id(world, target)
	if h != "" and not Places.is_group_home(h):
		var B = Lazy.l("res://sim/systems/buildings.gd")
		var best := 0.0
		for s in B.at_home(world, defs, Places.area(world, h), "market"):
			best = maxf(best, B.effect(defs, String(s.type), "market"))
		m *= 1.0 - best
	return m


static func _verdict_words(world, defs, asker, target, give: Dictionary, ap: Dictionary) -> String:
	match ap.verdict:
		"empty":
			return "Nothing on the table yet."
		"gift":
			return "%s would take that gladly." % target.name
		"pleased":
			return "%s would be pleased with this." % target.name
		"fair":
			return "%s would call this fair." % target.name
	# What more they'd want, in the thing already on the table if there is one, else the
	# best thing in the asker's pack.
	var item := ""
	var best := 0.0
	for id in _sorted_keys(give):
		var v := value(world, defs, target, id)
		if v > best and count_to_give(world, defs, asker, id) > int(give[id]):
			best = v
			item = id
	if item == "":
		for st in asker.inventory:
			var k := Inventory.stack_key(st)
			if give.has(k):
				continue
			var v := value(world, defs, target, k)
			if v > best:
				best = v
				item = k
	if item == "" or best <= 0.0:
		return "%s wants more than you have to offer." % target.name
	# 0.71 (systems/pricing.gd): counted unit by unit as the lot would be, each worth less as they fill up
	var on := int(give.get(item, 0))
	var have := count_to_give(world, defs, asker, item)
	var Pricing = Lazy.l("res://sim/systems/pricing.gd")
	var units: Array = Pricing.lot(world, defs, target, item, maxi(have, on + 1), true, [asker.inventory]).units
	var got := 0.0
	var n := 0
	var last := best
	while got + 1e-9 < float(ap.short):
		if on + n < units.size():
			last = float(units[on + n])
		if last <= 1e-9:
			return "%s wants more than you have to offer." % target.name
		got += last
		n += 1
	return "%s wants more: about %d more %s." % [target.name, maxi(1, n), key_words(defs, item, maxi(1, n))]


## The trade command: `asker` offers `give` for `take` to `target` beside them. Returns ""
## or why the command itself is wrong; the other side's answer is a "reply" event
## (agreed / declined), and an accepted trade moves the items and records `traded`.
static func offer(world, defs, asker, target, give_in, take_in) -> String:
	var give_ok = _normalised(defs, give_in)
	var take_ok = _normalised(defs, take_in)
	if give_ok == null or take_ok == null:
		return "trade: give and take should be {item: qty} with known items and whole quantities of 1 or more"
	var give: Dictionary = _exact([asker.inventory], give_ok)
	var take: Dictionary = _exact(sources(world, defs, target), take_ok)
	if target.pos == null or target.tier != 1 or (target.pos - asker.pos).length() > NEAR:
		return "Go up to %s first." % target.name
	var why := refusal(world, defs, asker, target)
	if why != "":
		return why
	if give.is_empty() and take.is_empty():
		return "Nothing on the table."
	for item in _sorted_keys(give):
		if count_to_give(world, defs, asker, item) < int(give[item]):
			return ("You haven't %d %s of yours here to hand over." if is_animal(item) else "You don't have %d %s.") % [int(give[item]), key_words(defs, item, int(give[item]))]
	for item in _sorted_keys(take):
		if count_on_offer(world, defs, target, item) < int(take[item]):
			return "%s doesn't have %d %s." % [target.name, int(take[item]), key_words(defs, item, int(take[item]))]
	# 0.50.3: an animal goes to a place that can keep it (the buyer's home); not your own household's
	var same_home: bool = Places.home_id(world, asker) != "" and Places.home_id(world, asker) == Places.home_id(world, target)
	for item in _sorted_keys(take):
		if is_animal(item):
			if same_home:
				return "The animals at home are your household's already."
			var kw := keep_refusal(world, asker)
			if kw != "":
				return kw
	for item in _sorted_keys(give):
		if is_animal(item):
			if same_home:
				return "The animals at home are %s's already." % target.name
			var kw2 := keep_refusal(world, target)
			if kw2 != "":
				return kw2
	var after: float = Inventory.weight(defs, asker.inventory) - _weight(defs, give) + _weight(defs, take)
	var bought := []   # 0.45: a handcart bought carries itself and the rest at once
	for k in take:
		bought.append(Inventory.key_item(String(k)))
	if after > Inventory.limit_with(defs, asker, bought) + 1e-9:
		return "%s can't carry all that." % asker.name
	var dest := _destinations(world, defs, target, give, false, take)
	if dest.is_empty() and not give.is_empty():
		return "%s can't take all that." % target.name
	var ap := appraise(world, defs, asker, target, give, take)
	if not ap.ok:
		return _reply(world, target, asker, "declined", ap.words)
	# The exchange: a move of items, not a change (the ledger is untouched).
	var L = Lazy.l("res://sim/systems/livestock.gd")
	for item in _sorted_keys(take):
		if is_animal(item):   # 0.50.3: the rope handed over (the place's animal becomes the asker's place's)
			for i in int(take[item]):
				L.hand_over(world, defs, target, asker, animal_kind(item), _plain(give))
			continue
		var left := int(take[item])
		for src in sources(world, defs, target):
			if left <= 0:
				break
			var got := Inventory.move(src, asker.inventory, Inventory.key_item(item), left, Inventory.key_grade(item), Inventory.key_en(item), Inventory.key_plan(item))
			left -= got.qty
	for item in _sorted_keys(give):
		if is_animal(item):
			var mine := animals_to_give(world, defs, asker, animal_kind(item))
			for i in mini(int(give[item]), mine.size()):
				L.hand_over(world, defs, asker, target, animal_kind(item), _plain(take), mine[i])
			continue
		Inventory.move(asker.inventory, dest[item], Inventory.key_item(item), int(give[item]), Inventory.key_grade(item), Inventory.key_en(item), Inventory.key_plan(item))
	var by := float(defs.config.trade.trade_opinion)
	Social.shift(world, target.id, asker.id, by)
	Social.shift(world, asker.id, target.id, by)
	world.record("traded", [asker.id, target.id], {"give": give, "take": take}, asker.id == world.pc or target.id == world.pc)
	var words := ""
	if take.is_empty():
		words = "%s takes %s with thanks." % [target.name, items_words(defs, give)]
	elif give.is_empty():
		words = "%s hands over %s." % [target.name, items_words(defs, take)]
	elif ap.verdict == "pleased":
		words = "%s is pleased: takes %s and hands over %s." % [target.name, items_words(defs, give), items_words(defs, take)]
	else:
		words = "%s takes %s and hands over %s." % [target.name, items_words(defs, give), items_words(defs, take)]
	return _reply(world, target, asker, "agreed", words)


## Where each given item goes: the target's home store when they're at home and it has
## the room (a slot for a new kind), else their pack if it can bear the weight. {} when
## something has nowhere to go.
## 0.88 (playtest: "Kester the trader from hearthfold turned up overloaded and I can't trade with
## them at all, whatever I do it says they can't take all that"): `take`, what leaves their pack in the
## same trade, comes off it first, and someone already over what they can carry may still take a
## load that leaves them no heavier than they were.
static func _destinations(world, defs, target, give: Dictionary, lenient := false, take := {}) -> Dictionary:
	var out := {}
	var store = null
	var home := Rect2i()
	if at_home(world, target):
		home = Places.home_area(world, target)
		store = Places.store(world, defs, target, home)
	var used := {}   # 0.58: store id -> kinds it will hold once these are in
	var pack_weight := Inventory.weight(defs, target.inventory)
	var limit := maxf(Inventory.carry_limit(defs, target), pack_weight)   # (over it already: no heavier than now)
	for k in _sorted_keys(take):
		if not is_animal(k):
			pack_weight -= float(defs.get_def("items", Inventory.key_item(k)).get("weight", 0.0)) * mini(int(take[k]), count_key(target.inventory, k))
	for item in _sorted_keys(give):
		if is_animal(item):
			out[item] = []   # 0.50.3: an animal walks; it is no load
			continue
		if store != null:
			# 0.58: into the store it belongs in (Places.put_order), the first with room for it
			var placed := false
			for s in Places.put_order(world, defs, target, home, Inventory.key_item(item)):
				var n_used: int = int(used.get(int(s.id), s.storage.size()))
				var new_kind: bool = Inventory.count(s.storage, Inventory.key_item(item)) == 0
				if not new_kind or n_used < int(defs.get_def("structures", s.type).storage.slots):
					out[item] = s.storage
					if new_kind:
						used[int(s.id)] = n_used + 1
					placed = true
					break
			if placed:
				continue
		var w: float = float(defs.get_def("items", Inventory.key_item(item)).get("weight", 0.0)) * int(give[item])
		if pack_weight + w > limit + 1e-9 and not lenient:   # (0.69.1: `lenient`, for loads_after: into the pack whatever it weighs)
			return {}
		pack_weight += w
		out[item] = target.inventory
	return out


## 0.69.1 (playtest: "pin the inventory weight outcomes alongside the offer/acceptance/value, so
## it's visible when either party would end up overweight"): each side's load if the table went
## through as it stands, against what they can carry: {"you": [kg, limit], "them": [kg, limit]}.
## The asker's is the very sum the trade refuses on (a handcart bought carries itself); the
## target's is their pack less what leaves it, and what of the asker's lands in it rather than in a
## store at home with room (as `_destinations` places it). View only: nothing is moved.
static func loads_after(world, defs, asker, target, give: Dictionary, take: Dictionary) -> Dictionary:
	var bought := []
	for k in take:
		bought.append(Inventory.key_item(String(k)))
	var mine: float = Inventory.weight(defs, asker.inventory) - _weight(defs, give) + _weight(defs, take)
	var theirs: float = Inventory.weight(defs, target.inventory)
	for k in _sorted_keys(take):
		if not is_animal(k):
			theirs -= float(defs.get_def("items", Inventory.key_item(k)).get("weight", 0.0)) * mini(int(take[k]), count_key(target.inventory, k))
	var dest := _destinations(world, defs, target, give, true)
	var given := []
	for k in _sorted_keys(give):
		if is_animal(k):
			continue
		given.append(Inventory.key_item(k))
		if is_same(dest.get(k), target.inventory):
			theirs += float(defs.get_def("items", Inventory.key_item(k)).get("weight", 0.0)) * int(give[k])
	return {"you": [maxf(0.0, mine), Inventory.limit_with(defs, asker, bought)], "them": [maxf(0.0, theirs), Inventory.limit_with(defs, target, given)]}


## {item: qty} with known items and whole quantities >= 1, or null when malformed.
static func _normalised(defs, raw) -> Variant:
	if raw == null:
		return {}
	if not raw is Dictionary:
		return null
	var out := {}
	for k in raw:
		var q = raw[k]
		if k is String and is_animal(k):   # 0.50.3: "animal:goat", a kind that is kept
			if not defs.has("animals", animal_kind(k)) or not defs.get_def("animals", animal_kind(k)).has("livestock") \
					or not ((q is int or q is float) and not q is bool) or int(q) < 1 or float(q) != floorf(float(q)):
				return null
			out[k] = int(q)
			continue
		if not k is String or not defs.has("items", Inventory.key_item(k)) or Inventory.key_grade(k) < 0 or Inventory.key_grade(k) > 2 \
				or ((k.contains("+") or k.contains("@") or k.contains("#")) and k != Inventory.key(Inventory.key_item(k), Inventory.key_grade(k), Inventory.key_en(k), Inventory.key_plan(k))) \
				or (k.contains("#") and not Lazy.l("res://sim/systems/calligraphy.gd").valid_key(defs, Inventory.key_plan(k))) \
				or (k.contains("@") and not Lazy.l("res://sim/systems/enchant.gd").is_enchant(defs, String(Inventory.key_en(k).id))) or not ((q is int or q is float) and not q is bool) or int(q) < 1 or float(q) != floorf(float(q)):
			return null
		out[k] = int(q)
	return out


static func _weight(defs, items: Dictionary) -> float:
	var w := 0.0
	for item in items:
		if not is_animal(item):
			w += float(defs.get_def("items", Inventory.key_item(item)).get("weight", 0.0)) * int(items[item])
	return w


## The items of a table, less its animals: what an animal's sale is recorded as paid for with.
static func _plain(items: Dictionary) -> Dictionary:
	var out := {}
	for k in _sorted_keys(items):
		if not is_animal(k):
			out[k] = int(items[k])
	return out


static func _sorted_keys(d: Dictionary) -> Array:
	var keys: Array = d.keys()
	keys.sort()
	return keys


## "4 roots, 2 coin".
static func items_words(defs, items: Dictionary) -> String:
	var bits := PackedStringArray()
	for item in _sorted_keys(items):
		bits.append("%d %s" % [int(items[item]), key_words(defs, item, int(items[item]))])
	return ", ".join(bits)


## "fine spear" for "spear+2".
static func key_words(defs, k: String, n := -1) -> String:   # 0.59: `n`, the name for that many
	if is_animal(k):
		var kind := animal_kind(k)
		return String(defs.get_def("animals", kind).get("label", kind)).to_lower() if n == 1 or n < 0 else Lazy.l("res://sim/systems/livestock.gd").plural(defs, kind)
	if k.contains("#"):   # 0.68: "plan: stone bridge"
		return Lazy.l("res://sim/systems/calligraphy.gd").label(defs, Inventory.key_plan(k), maxi(n, 1)).to_lower()
	var w := Quality.words(defs, Inventory.key_item(k), Inventory.key_grade(k), n)
	if k.contains("@"):   # 0.64: "warded hide cloak"
		w = "%s %s" % [Lazy.l("res://sim/systems/enchant.gd").mark(defs, String(Inventory.key_en(k).id)), w]
	return w


static func _reply(world, target, asker, kind: String, text: String) -> String:
	world.record("reply", [target.id, asker.id], {"kind": kind, "text": text})
	return ""
