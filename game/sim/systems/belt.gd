extends RefCounted
## The potion belt (0.92; the designer: "potion belt (hide 1 slot, leather 2, auto-use, auto-equip
## draughts, poisons too)"). Built the way the coin pouch is (systems/pouch.gd), so nothing new is
## saved:
##  - **A belt is worn by being carried**: an item with `belt` N in its data (slot "belt") holds N
##    potions. Of the belts carried the biggest is worn, unless one is chosen (`wear {item}`) or the
##    slot is left bare (`wear {slot: "belt", none: true}`). A hide belt holds 1, a leather belt 2
##    (data/items/pouches.json).
##  - **What is on it is worked out, never saved** (`held`): the potions carried, up to its size,
##    healing draughts first (the best kind first), then poison for someone who knows the lore (it
##    is no use to anyone else). So a draught or a vial in the pack goes on a free place by itself
##    (the designer's auto-equip), draughts before poisons.
##  - **In a fight it is the quick hand** (fights are watched): the first round of a fight counts
##    the draughts on the belt (`c.belt` on the fighter's combat state, gone with the fight) and coats
##    the weapon from a vial on it (Poison.coat, as a raider coats theirs setting out). Hurt below
##    half, a draught from the belt is drunk and the round goes on (`drink`, from Combat's round);
##    with the belt's draughts gone, one from the pack is still drunk as the round (0.89's rule).
##  - **The belt's potions are never put away by themselves** (`keep_back`, beside 0.89's one kept
##    draught and the pouch's coin), and the worn belt with them.
##  - **Villagers** (parity): a household keeps a belt made (`villagers_keep` on the hide belt's
##    craft, systems/home_crafts.gd), and whoever carries a draught or a vial with no belt takes the
##    best one from the stores at home (`take_from`: the day step's weekly gear look; the bubble's
##    putting away at a store: `take_cmd`). Belts are worth something in trade like any made thing.
## Cost: a fight's first round reads the pack once; every later round one compare for the unhurt.
## No world.rng.

const Lazy := preload("res://sim/core/lazy.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SLOT := "belt"
const POISON := "poison"
const REMEDIES := "res://sim/systems/remedies.gd"
const NONE := {}
const NO_LIST := []

static var _defs = null
static var _sizes := {}   # item -> the potions it holds
static var _order := []   # the belts, smallest first (then by id)


static func _ix(defs) -> void:
	if is_same(_defs, defs):
		return
	_defs = defs
	_sizes = {}
	_order = []
	var ids: Array = defs.ids("items").duplicate()
	ids.sort()
	for id in ids:
		var d: Dictionary = defs.get_def("items", id)
		if int(d.get("belt", 0)) > 0:
			_sizes[String(id)] = int(d.belt)
			_order.append(String(id))
	_order.sort_custom(func(a, b): return int(_sizes[a]) < int(_sizes[b]) or (int(_sizes[a]) == int(_sizes[b]) and String(a) < String(b)))


## How many potions a belt holds (0: not a belt).
static func size_of(defs, item: String) -> int:
	_ix(defs)
	return int(_sizes.get(item, 0))


static func is_belt(defs, item: String) -> bool:
	return size_of(defs, item) > 0


## Every belt in the data, smallest first.
static func belts(defs) -> Array:
	_ix(defs)
	return _order


## The belt worn ("" none): the one chosen while carried, none when the slot is left bare, else the
## biggest carried.
static func worn(defs, e) -> String:
	_ix(defs)
	if _order.is_empty() or e == null or e.kind != "person":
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


## 1.3 (belt_swap; the designer: "Says good leather belt worn. In equipment slots it has leather belt
## and good leather belt still in pack"): the grade of the belt worn: the chosen one's, else the best
## carried of the one worn (0 none). The slot and the pack read it, so a good one worn shows as itself.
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

static func room(defs, e) -> int:
	var b := worn(defs, e)
	return size_of(defs, b) if b != "" else 0


## Whether `item` goes on `e`'s belt: a healing draught, or poison for one who knows the lore.
static func goes_on(defs, e, item: String) -> bool:
	if Lazy.l(REMEDIES).heals_hp(defs, item):
		return true
	return item == POISON and Lazy.l("res://sim/systems/poison.gd").knows(e)


## What is on the belt: [[item, n]], draughts first (the best kind first), then poison; [] with none.
static func held(defs, e) -> Array:
	var left := room(defs, e)
	if left <= 0:
		return NO_LIST
	var out := []
	var order: Array = Lazy.l(REMEDIES).hp_items(defs).duplicate()
	if defs.has("items", POISON) and Lazy.l("res://sim/systems/poison.gd").knows(e):
		order.append(POISON)
	for item in order:
		if left <= 0:
			break
		var n := mini(left, Inventory.count(e.inventory, String(item)))
		if n > 0:
			out.append([String(item), n])
			left -= n
	return out


## How many of `item` are on the belt.
static func held_of(defs, e, item: String) -> int:
	for row in held(defs, e):
		if String(row[0]) == item:
			return int(row[1])
	return 0


static func held_count(defs, e) -> int:
	var n := 0
	for row in held(defs, e):
		n += int(row[1])
	return n


## Of `n` of `item` someone would put away, how many may go: the belt's potions and the worn belt
## stay. With no belt worn, `n` as it was.
static func keep_back(defs, e, item: String, n: int) -> int:
	if n <= 0:
		return n
	var b := worn(defs, e)
	if b == "":
		return n
	var keep := 0
	if item == b:
		keep = 1
	else:
		keep = held_of(defs, e, item)
	if keep <= 0:
		return n
	return clampi(mini(n, Inventory.count(e.inventory, item) - keep), 0, n)


# --- in a fight ----------------------------------------------------------------------------------

## The first round of a fight (Combat._person_round): the draughts on the belt counted for the fight,
## and a vial on it coats what they fight with. Once a fight (`c.belt` marks it).
static func fight_start(world, defs, e) -> void:
	var c: Dictionary = e.combat
	if c.is_empty() or c.has("belt") or e.kind != "person":
		return
	var on := held(defs, e)
	var draughts := 0
	var vial := false
	for row in on:
		if String(row[0]) == POISON:
			vial = true
		else:
			draughts += int(row[1])
	c["belt"] = draughts
	if vial and not e.ai.has("coated"):
		var P = Lazy.l("res://sim/systems/poison.gd")
		var first := "ranged" if String(e.stance.get("method", "melee")) == "ranged" else "melee"
		for kind in [first, "ranged" if first == "melee" else "melee"]:
			if P.coat(world, defs, e, kind) == "":
				break


## Hurt below half (Remedies.DRINK_BELOW) with a draught left on the belt this fight: the best is
## drunk and the round goes on. Whether one was.
static func drink(world, defs, e) -> bool:
	var c: Dictionary = e.combat
	if int(c.get("belt", 0)) <= 0 or not e.alive or float(e.hp) >= float(e.hp_max) * Lazy.l(REMEDIES).DRINK_BELOW:
		return false
	var R = Lazy.l(REMEDIES)
	for item in R.hp_items(defs):
		if Inventory.count(e.inventory, item) <= 0:
			continue
		var got := Inventory.take(e.inventory, item, 1, Inventory.BEST)
		world.ledger_change(item, -int(got.qty))
		R.apply(world, defs, e, item, int(got.parts[0][0]) if not got.parts.is_empty() else 0, e)
		c["belt"] = int(c.belt) - 1
		return true
	c["belt"] = 0
	return false


# --- villagers --------------------------------------------------------------------------------------

## Whether a villager wants a belt: a draught (or a vial they can use) carried and no belt carried.
## Never the player (their hands are theirs).
static func wants_one(world, defs, e) -> bool:
	_ix(defs)
	if e == null or e.id == world.pc or e.kind != "person" or _order.is_empty():
		return false
	var potion := false
	for s in e.inventory:
		var it := String(s.item)
		if _sizes.has(it):
			return false
		if not potion and int(s.qty) > 0 and goes_on(defs, e, it):
			potion = true
	return potion


## The best belt in `stacks` ("" none).
static func best_in(defs, stacks: Array) -> String:
	_ix(defs)
	for i in range(_order.size() - 1, -1, -1):
		if Inventory.count(stacks, String(_order[i])) > 0:
			return String(_order[i])
	return ""


## The day step's weekly gear look (beside Pouch.take_from): a villager with a potion and no belt
## takes the best one in the stores at home. A move, no ledger.
static func take_from(world, defs, e, store) -> void:
	if store == null or not wants_one(world, defs, e):
		return
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home: Rect2i = Places.home_area(world, e)
	var stock: Array = Places.stock_from(world, defs, home, store) if home.size != Vector2i.ZERO else store.storage
	var b := best_in(defs, stock)
	if b == "":
		return
	var from = Places.store_with(world, defs, home, b, null, store) if home.size != Vector2i.ZERO else store
	if from != null:
		Inventory.move(from.storage, e.inventory, b, 1, Inventory.BEST)


## The bubble's: at `store` putting things away, the `take` command for the best belt it holds, when
## they want one ({} none).
static func take_cmd(world, defs, e, store) -> Dictionary:
	if store == null or not store.has("storage") or not wants_one(world, defs, e):
		return NONE
	var b := best_in(defs, store.storage)
	if b == "":
		return NONE
	return {"type": "take", "item": b, "qty": 1, "at": int(store.id), "ai": true}
