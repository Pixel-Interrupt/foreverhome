extends RefCounted
## Coin pouches (0.68; playtest: coin moves out of the general pack into a coin pouch, so
## "put away" never stores coin by itself; pouches of different materials hold different amounts;
## craftable; NPCs and traders use them too).
##
## The rule, everyone's:
##  - **A pouch is worn by being carried**, as clothing is: an item with `pouch` N in its data (and
##    `slot` "pouch") holds up to N coin. Of the pouches carried the biggest is worn, unless one is
##    chosen (`wear {item}` sets `ai.wear.pouch`, as for clothing: Needs.chosen) or the slot is left
##    bare (`wear {slot: "pouch", none: true}`). A linen pouch holds 20, a hide purse 60, an
##    iron-bound purse 200 (data/items/pouches.json).
##  - **Coin goes in the pouch up to its size, the rest in the pack.** Coin is still one count in
##    the pack's stacks (every payment, wage, gift and trade reads and takes it there, as before):
##    the pouch's share is `held` = the coin carried, up to the pouch's size, worked out, never
##    saved. So paying takes from the pouch first and the pack's coin fills it again at once; the
##    pouch is always as full as the coin carried lets it be.
##  - **Coin in the pouch is never put away or stored by itself**: the player's Put away
##    (Buildings.put_away_list), the villagers' putting away (AI._to_put_away), the hourly tier's
##    (Tiers._deposit) and the day step keep it back (`keep_back`), and the worn pouch with it. The
##    coin beyond it is put away as it always was. A Store or Drop the player taps is theirs to make.
##  - **With no pouch worn, nothing changes**: `held` is 0, `keep_back` gives back what it was
##    handed, and every rule above reads exactly as it did before 0.68 (check_gear068 holds it).
##  - Villagers: a household keeps one hide purse made (`sew_hide_purse`'s `villagers_keep`,
##    systems/home_crafts.gd), and whoever of them carries coin with no pouch takes the best one
##    from the stores at home (`take_from`: the day step's weekly gear look, and the bubble's
##    putting away at a store, by the `take` command). Traders set out with an iron-bound purse
##    (config far.trader.kit), and far places sell pouches.
## Nothing new is saved: the pouch is an item; the choice is `ai.wear` as clothing's.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SLOT := "pouch"
const COIN_TAG := "coin"
const NONE := {}

static var _defs = null
static var _sizes := {}   # item -> the coin it holds
static var _coins := []   # the coin items, by id
static var _order := []   # the pouches, smallest first (then by id)


static func _ix(defs) -> void:
	if is_same(_defs, defs):
		return
	_defs = defs
	_sizes = {}
	_coins = []
	_order = []
	var ids: Array = defs.ids("items").duplicate()
	ids.sort()
	for id in ids:
		var d: Dictionary = defs.get_def("items", id)
		if int(d.get("pouch", 0)) > 0:
			_sizes[String(id)] = int(d.pouch)
			_order.append(String(id))
		if COIN_TAG in d.get("tags", []):
			_coins.append(String(id))
	_order.sort_custom(func(a, b): return int(_sizes[a]) < int(_sizes[b]) or (int(_sizes[a]) == int(_sizes[b]) and String(a) < String(b)))


## How much coin a pouch holds (0: not a pouch).
static func size_of(defs, item: String) -> int:
	_ix(defs)
	return int(_sizes.get(item, 0))


static func is_pouch(defs, item: String) -> bool:
	return size_of(defs, item) > 0


## Every pouch in the data, smallest first.
static func pouches(defs) -> Array:
	_ix(defs)
	return _order


static func is_coin(defs, item: String) -> bool:
	_ix(defs)
	return item in _coins


## The pouch worn ("" none): the one chosen while carried, none when the slot is left bare, else
## the biggest carried.
static func worn(defs, e) -> String:
	_ix(defs)
	if _order.is_empty() or e == null:
		return ""
	var Needs = Lazy.l("res://sim/systems/needs.gd")
	if Needs.bare(e, SLOT):
		return ""
	var pick: Array = Needs.chosen(e, SLOT)
	if not pick.is_empty() and _sizes.has(String(pick[0])):
		return String(pick[0])
	var best := ""
	for s in e.inventory:
		var it := String(s.item)
		if _sizes.has(it) and int(s.qty) > 0 and (best == "" or int(_sizes[it]) > int(_sizes[best]) or (int(_sizes[it]) == int(_sizes[best]) and it < best)):
			best = it
	return best


## 1.3 (belt_swap): the grade of the pouch worn: the chosen one's, else the best carried of the one
## worn (0 none). The slot and the pack read it, so a good one worn shows as itself.
static func worn_q(defs, e) -> int:
	var it := worn(defs, e)
	if it == "":
		return 0
	var pick: Array = Lazy.l("res://sim/systems/needs.gd").chosen(e, SLOT)
	if not pick.is_empty() and String(pick[0]) == it:
		return int(pick[1])
	var best := 0
	for s in e.inventory:
		if String(s.item) == it and int(s.qty) > 0:
			best = maxi(best, int(s.get("q", 0)))
	return best

## The coin the worn pouch holds at most (0 with none).
static func room(defs, e) -> int:
	var p := worn(defs, e)
	return size_of(defs, p) if p != "" else 0


## The coin in the pouch: {coin item: n}, the coin carried up to its size (coin items by id).
static func held(defs, e) -> Dictionary:
	var left := room(defs, e)
	if left <= 0:
		return NONE
	var out := {}
	for c in _coins:
		var n := mini(left, Inventory.count(e.inventory, c))
		if n > 0:
			out[c] = n
			left -= n
	return out


## How many coin are in the pouch (all coin items).
static func held_count(defs, e) -> int:
	var n := 0
	var h := held(defs, e)
	for c in h:
		n += int(h[c])
	return n


## Of `n` of `item` someone would put away, how many may go: what the pouch holds (of coin) and the
## worn pouch itself stay. With no pouch worn, `n` as it was.
static func keep_back(defs, e, item: String, n: int) -> int:
	if n <= 0:
		return n
	var p := worn(defs, e)
	if p == "":
		return n
	var keep := 0
	if item == p:
		keep = 1
	elif is_coin(defs, item):
		keep = int(held(defs, e).get(item, 0))
	var carried := Inventory.count(e.inventory, item)
	# (`n` is of what's carried: what stays is the pouch's share of it, whatever else held some back)
	return clampi(mini(n, carried - keep), 0, n)


## The best pouch in `stacks` ("" none).
static func best_in(defs, stacks: Array) -> String:
	_ix(defs)
	for i in range(_order.size() - 1, -1, -1):
		if Inventory.count(stacks, String(_order[i])) > 0:
			return String(_order[i])
	return ""


## Whether a villager wants a pouch: coin carried and no pouch carried. Never the player (their
## hands are theirs).
static func wants_one(world, defs, e) -> bool:
	_ix(defs)
	if e == null or e.id == world.pc or e.kind != "person" or _order.is_empty():
		return false
	var coin := 0
	for c in _coins:
		coin += Inventory.count(e.inventory, c)
	if coin <= 0:
		return false
	for s in e.inventory:
		if _sizes.has(String(s.item)):
			return false
	return true


## The day step's weekly gear look (beside Arms.take_from): a villager carrying coin with no pouch
## takes the best one in the stores at home. A move, no ledger.
static func take_from(world, defs, e, store) -> void:
	if store == null or not wants_one(world, defs, e):
		return
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: Rect2i = Places.home_area(world, e)
	var stock: Array = Places.stock_from(world, defs, home, store) if home.size != Vector2i.ZERO else store.storage
	var p := best_in(defs, stock)
	if p == "":
		return
	var from = Places.store_with(world, defs, home, p, null, store) if home.size != Vector2i.ZERO else store
	if from != null:
		Inventory.move(from.storage, e.inventory, p, 1, Inventory.BEST)


## The bubble's: standing at `store` (putting things away), the `take` command for the best pouch
## it holds, when they want one ({} none).
static func take_cmd(world, defs, e, store) -> Dictionary:
	if store == null or not store.has("storage") or not wants_one(world, defs, e):
		return NONE
	var p := best_in(defs, store.storage)
	if p == "":
		return NONE
	return {"type": "take", "item": p, "qty": 1, "at": int(store.id), "ai": true}
