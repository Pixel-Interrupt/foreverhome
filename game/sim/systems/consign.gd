extends RefCounted
## 1.3 Mercantile, piece 5 (`leave_to_sell`; the designer, 2026-12-25: all three optional pieces in):
## leave goods with a market's stall keeper, who sells them to visitors while the owner is away and
## keeps a share; the owner comes back for the coin. The better the keeper thinks of the owner, the
## smaller the share. Parity: the player (Commands "leave_to_sell", "collect_sales") and a village's
## carrier (Rounds: what a round couldn't sell at a market it leaves there, and the household's
## coin is collected on the next round there) through the same calls.
##
## Built on the goods an outsider keeps in a village's store (`kept`, systems/theft.gd, 0.22), here
## kept by the village itself on its place entity (`ai.consign` {"<owner id>|<key>": n}, `ai.owed`
## {"<owner id>": coin}, and 1.7 `ai.sold` {"<key>": n}, the player's sold since they last collected; whole numbers: no format change), so a village's own dealing never sells
## them as its own. 1.6 (own_stall_sells): at one's own village's stall too, on the same terms; a visitor there waits for the
## player to deal with them first, and buys at the stall as they go (Far.at_players_stall). While left they are off the ledger (nothing made or lost: they come back onto
## it in the buyer's pack or the owner's), so only things that keep may be left (nothing spoils
## there). They are sold in the visitors' own dealing (Far._deal_at, which rounds, caravans, and far
## traders all deal through: `sell`): a visitor buys a unit while it is worth to them the plentiful
## price (Trade.base_worth, by grade) x the dealer's margin there; the keeper's share of the coin goes
## into the village's stores, the rest is owed to the owner.
##
## Ties and cost: bonds (the keeper's regard sets the share), needs and intents (the visitors buy by
## their own worth, as in any deal). Work only when a deal happens: a look at one dictionary at the
## place dealt with; nothing a day, a tick, or a think.

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")

const BUILDINGS := "res://sim/systems/buildings.gd"
const TRADE := "res://sim/systems/trade.gd"
const FAR := "res://sim/systems/far.gd"

const SHARE_MOST := 0.3      # the keeper's share of what a stranger's goods fetch...
const SHARE_LEAST := 0.05    # ...and of a friend's they think the world of
const SHARE_REGARD := 60.0   # the keeper's regard at which the share is least
const KINDS_MOST := 6        # kinds of thing one owner may leave with one keeper
const LOT_MOST := 40         # ...and at most this many of each
const NPC_KINDS := 2         # a carrier leaves at most this many kinds of what it couldn't sell
const ASK_LEAST := 0.5       # ...and asks at least this much of the plentiful price for it
const SEP := "|"

const NONE := {}


static func _pe(world, pid: String):
	if pid == "" or not world.place_ids.has(pid):
		return null
	return world.entities.get(int(world.place_ids[pid]))


## The one who keeps `pid`'s stall: of its people (never the player), able and at home, the best at
## Social (ties by id). Null with nobody.
static func keeper(world, defs, pid: String):
	var best = null
	for m in Places.members(world, pid):
		if m.kind != "person" or not m.alive or m.id == world.pc or m.ai.has("undead"):
			continue
		if best == null or float(m.skills.get("social", 0.0)) > float(best.skills.get("social", 0.0)):
			best = m
	return best


## The keeper's share of what `owner`'s goods fetch: SHARE_MOST from a stranger, down to SHARE_LEAST
## from someone the keeper holds at SHARE_REGARD or better.
static func share(world, defs, pid: String, owner_id: int) -> float:
	var k = keeper(world, defs, pid)
	if k == null:
		return SHARE_MOST
	var r: float = clampf(Social.opinion(world, k.id, owner_id) / SHARE_REGARD, 0.0, 1.0)
	return SHARE_MOST - (SHARE_MOST - SHARE_LEAST) * r


## The market village whose stall `e` stands beside ("" for none).
static func stall_beside(world, defs, e) -> String:
	if e == null or e.pos == null:
		return ""
	var at := String(world.map.place_at(e.pos).get("id", ""))
	var near: Array = [at] if at != "" else []
	for p in world.map.places:
		if not String(p.id) in near:
			near.append(String(p.id))
	var B = Lazy.l(BUILDINGS)
	for pid in near:
		var s = B.market(world, defs, String(pid))
		if s != null and B._rect(defs, s).grow(1).has_point(e.pos):
			return String(pid)
	return ""


## What `owner_id` has left at `pid`: {key: n}.
static func left_of(world, pid: String, owner_id: int) -> Dictionary:
	var out := {}
	var pe = _pe(world, pid)
	if pe == null:
		return out
	var pre := "%d%s" % [owner_id, SEP]
	for k in pe.ai.get("consign", NONE):
		if String(k).begins_with(pre):
			out[String(k).substr(pre.length())] = int(pe.ai.consign[k])
	return out


## The coin `pid`'s keeper holds for `owner_id`.
static func owed_to(world, pid: String, owner_id: int) -> int:
	var pe = _pe(world, pid)
	return 0 if pe == null else int(pe.ai.get("owed", NONE).get(str(owner_id), 0))


## 1.7 (stall_overview): what of the player's has sold at `pid` since they last collected the coin: {key: n}.
static func sold_of(world, pid: String) -> Dictionary:
	var pe = _pe(world, pid)
	return {} if pe == null else pe.ai.get("sold", NONE).duplicate()


## Every stall holding something for `owner_id`: [{place, goods {key: n}, coin}] in the map's order.
static func held_for(world, owner_id: int) -> Array:
	var out := []
	for p in world.map.places:
		var pid := String(p.id)
		var g := left_of(world, pid, owner_id)
		var c := owed_to(world, pid, owner_id)
		if not g.is_empty() or c > 0:
			out.append({"place": pid, "goods": g, "coin": c})
	return out


## Why `e` can't leave `qty` of `key` with `pid`'s keeper ("" when they can).
static func refusal(world, defs, e, pid: String, key: String, qty: int) -> String:
	if pid == "" or Lazy.l(BUILDINGS).market(world, defs, pid) == null:
		return "There's no market stall here."
	if keeper(world, defs, pid) == null:
		return "Nobody keeps this stall."
	var item := Inventory.key_item(key)
	var d: Dictionary = defs.get_def("items", item)
	if d.is_empty() or qty <= 0:
		return "leave_to_sell: an item and a quantity of 1 or more"
	if "coin" in d.get("tags", []):
		return "Coin is coin: there's nothing to sell."
	if d.has("spoilage"):
		return "The keeper takes only what keeps."
	if key.contains("@"):
		return "The keeper won't take enchanted things."
	if Inventory.count_exact(e.inventory, item, Inventory.key_grade(key), Inventory.NO_EN, Inventory.key_plan(key)) < qty:   # 1.5 (leave_writings): a plan, map, or scroll by what is written on it
		return "You don't have that many."
	var mine := left_of(world, pid, e.id)
	if not mine.has(key) and mine.size() >= KINDS_MOST:
		return "The keeper has enough of yours to sell already."
	if int(mine.get(key, 0)) + qty > LOT_MOST:
		return "The keeper won't take more than %d of a thing." % LOT_MOST
	return ""


## Whether `pid` has a stall with somebody to keep it and anything left there to sell.
static func holds(world, defs, pid: String) -> bool:
	var pe = _pe(world, pid)
	return pe != null and pe.ai.has("consign") and Lazy.l(BUILDINGS).market(world, defs, pid) != null and keeper(world, defs, pid) != null


## `e` leaves `qty` of `key` (an item, maybe graded) with `pid`'s keeper: off their pack and the
## ledger, onto the village's book. "" or why not.
static func leave(world, defs, e, pid: String, key: String, qty: int) -> String:
	var why := refusal(world, defs, e, pid, key, qty)
	if why != "":
		return why
	var item := Inventory.key_item(key)
	var got := Inventory.take(e.inventory, item, qty, Inventory.key_grade(key), Inventory.NO_EN, Inventory.key_plan(key))
	var n := int(got.get("qty", 0))
	if n <= 0:
		return "You don't have that many."
	world.ledger_change(item, -n)
	var pe = _pe(world, pid)
	var book: Dictionary = pe.ai.get("consign", {})
	var k := "%d%s%s" % [e.id, SEP, key]
	book[k] = int(book.get(k, 0)) + n
	pe.ai["consign"] = book
	world.record("left_to_sell", [e.id], {"place": pid, "item": key, "n": n, "share": roundi(share(world, defs, pid, e.id) * 100.0)}, e.id == world.pc)
	return ""


## `e` takes back from `pid`'s keeper the coin owed them and what is still unsold ({coin, goods}).
## Owners may collect for their household: a carrier collects for anyone of their home.
## 1.5 (collect_coin): `what` is "coin" (the goods stay on sale), "goods" (the coin stays), or "" for both.
static func collect(world, defs, e, pid: String, household := false, what := "") -> Dictionary:
	var pe = _pe(world, pid)
	var out := {"coin": 0, "goods": {}}
	if pe == null or e == null:
		return out
	var owners := [e.id]
	if household:
		owners = []
		for m in Places.members(world, Places.home_id(world, e)):
			owners.append(int(m.id))
	var coin := String(Lazy.l(FAR)._coin(defs))
	var owed: Dictionary = pe.ai.get("owed", {})
	for o in (owners if what != "goods" else []):
		var c := int(owed.get(str(o), 0))
		if c > 0 and coin != "":
			Inventory.add(e.inventory, coin, c)
			world.ledger_change(coin, c)
			out.coin = int(out.coin) + c
			owed.erase(str(o))
	if owed.is_empty():
		pe.ai.erase("owed")
	if what != "goods" and owners.has(world.pc):   # (the coin is in hand: a fresh tally)
		pe.ai.erase("sold")
	if not household and what != "coin":   # (the owner themself takes back what is unsold; a carrier leaves a household's goods to sell on)
		var book: Dictionary = pe.ai.get("consign", {})
		for k in book.keys():
			if not String(k).begins_with("%d%s" % [e.id, SEP]):
				continue
			var key := String(k).substr(String(k).find(SEP) + 1)
			var n := int(book[k])
			var item := Inventory.key_item(key)
			Inventory.add(e.inventory, item, n, 0.0, Inventory.key_grade(key), Inventory.NO_EN, Inventory.key_plan(key))
			world.ledger_change(item, n)
			out.goods[key] = n
			book.erase(k)
		if book.is_empty():
			pe.ai.erase("consign")
	if int(out.coin) > 0 or not out.goods.is_empty():
		world.record("sales_collected", [e.id], {"place": pid, "coin": int(out.coin), "items": out.goods}, e.id == world.pc)
	return out


## What each of `n` `key` is asked for, at most `plenty` (the plentiful price). The player's goods, and those of somebody
## dead or gone, are asked for at that. 1.6 (own_stall_sells): a villager takes what a thing is worth to them with what home has
## of it, as their village does for its own goods, so that a visitor who would sell it on has something to gain by it (asked for at
## the plentiful price, nothing but the odd thing somebody badly wanted ever sold).
static func _asks(world, defs, them, key: String, n: int, plenty: float) -> Array:
	var out := []
	for i in n:
		out.append(plenty)
	if them == null or not them.alive or them.id == world.pc or Lazy.l("res://sim/systems/riches.gd").off or key.contains("#"):
		return out
	var home: Array = Places.stock(world, defs, Places.home_area(world, them))
	var worth: Array = Lazy.l("res://sim/systems/pricing.gd").lot(world, defs, them, key, n, false, [home]).units
	for i in mini(n, worth.size()):
		out[i] = clampf(float(worth[i]), plenty * ASK_LEAST, plenty)
	return out


## A visitor dealing at `pid` (Far._deal_at) buys what is left there to sell: each lot by the
## visitor's worth of each unit (`units_fn`(key, n) -> Array) against what is asked for it (`_asks`) x `margin`,
## paid in whole coin from `pack` (no more than `purse_fn`.call() allows), as far as their back goes.
## The keeper's share into the village's store (`store`), the rest owed to the owner. {key: n bought}.
static func sell(world, defs, pid: String, pack: Array, limit: float, units_fn: Callable, purse_fn: Callable, margin: float, cv: float, store) -> Dictionary:
	var out := {}
	var pe = _pe(world, pid)
	if pe == null or store == null or not pe.ai.has("consign") or cv <= 0.0:
		return out
	var Far = Lazy.l(FAR)
	var Trade = Lazy.l(TRADE)
	var Quality = Lazy.l("res://sim/systems/quality.gd")
	var coin := String(Far._coin(defs))
	var book: Dictionary = pe.ai.consign
	var keys: Array = book.keys()
	keys.sort()
	for k in keys:
		var owner := int(String(k).get_slice(SEP, 0))
		var key := String(k).substr(String(k).find(SEP) + 1)
		var item := Inventory.key_item(key)
		var have := int(book[k])
		var purse: int = int(purse_fn.call())
		if have <= 0 or purse <= 0:
			continue
		var wt := float(defs.get_def("items", item).get("weight", 0.0))
		var n := have
		if wt > 0.0:
			n = mini(n, int((limit - Inventory.weight(defs, pack)) / wt))
		if n <= 0:
			continue
		var ask: float = float(Trade.base_worth(defs, item)) * float(Quality.worth_mult(Inventory.key_grade(key)))
		if key.contains("#"):   # 1.5 (leave_writings): a writing at what it is worth to someone who has read it, as a village parts with its spare ones (Calligraphy.trader_deal)
			ask = float(Trade.base_worth(defs, key)) * float(Lazy.l("res://sim/systems/calligraphy.gd").KNOWN_MULT)
		var them = world.entities.get(owner)
		var asks: Array = _asks(world, defs, them, key, n, ask)
		var vu: Array = units_fn.call(key, n)
		n = Far._worth_while(vu, asks, margin)
		if n <= 0:
			continue
		var pay: int = Far._lot_price(n, asks, vu, cv)
		while pay <= 0 and n < have and n < vu.size():   # (a cheap thing is sold by enough of it to make a whole coin, as Far's selling does)
			n += 1
			pay = Far._lot_price(n, asks, vu, cv)
		if pay > purse:
			n = n * purse / maxi(1, pay)
			pay = Far._lot_price(n, asks, vu, cv) if n > 0 else 0
			while n > 0 and pay > purse:
				n -= 1
				pay = Far._lot_price(n, asks, vu, cv)
		if n <= 0 or pay <= 0 or pay > purse:
			continue
		# the goods: off the book, onto the ledger in the visitor's pack
		Inventory.add(pack, item, n, 0.0, Inventory.key_grade(key), Inventory.NO_EN, Inventory.key_plan(key))
		world.ledger_change(item, n)
		book[k] = have - n
		if int(book[k]) <= 0:
			book.erase(k)
		# the coin: the keeper's share into the store, the owner's onto the book (off the ledger)
		var got := Inventory.take(pack, coin, pay)
		var paid := int(got.get("qty", 0))
		var theirs := paid - roundi(paid * share(world, defs, pid, owner)) if them != null and them.alive else 0   # (1.6: an owner who has died leaves it to the village)
		if paid - theirs > 0:
			Inventory.add(store.storage, coin, paid - theirs)
		if theirs > 0:
			world.ledger_change(coin, -theirs)
			var owed: Dictionary = pe.ai.get("owed", {})
			owed[str(owner)] = int(owed.get(str(owner), 0)) + theirs
			pe.ai["owed"] = owed
		out[key] = int(out.get(key, 0)) + n
		if owner == world.pc:   # 1.7 (stall_overview): what of the player's has gone since they last came for the coin (`sold_of`)
			var gone: Dictionary = pe.ai.get("sold", {})
			gone[key] = int(gone.get(key, 0)) + n
			pe.ai["sold"] = gone
		world.record("left_sold", [owner] if world.entities.has(owner) else [], {"place": pid, "item": key, "n": n, "coin": theirs}, owner == world.pc)
	if book.is_empty():
		pe.ai.erase("consign")
	return out


## A carrier at a market (Rounds' dealing, every tier): first the coin owed to anyone of their
## household; then what they carry beyond their kit that `pid` didn't buy (non-food things that keep,
## worth something) is left to sell, up to NPC_KINDS kinds. Not at their own village.
static func at_market(world, defs, e, pid: String, kit: Dictionary, leaves := true) -> void:
	if Lazy.l("res://sim/systems/mercantile.gd").off or e == null or Lazy.l(BUILDINGS).market(world, defs, pid) == null:
		return
	if Places.home_id(world, e) == pid:
		return
	collect(world, defs, e, pid, true)
	if not leaves:
		return
	var Trade = Lazy.l(TRADE)
	var rows := []
	var counts := {}
	for st in e.inventory:
		var k := Inventory.stack_key(st)
		counts[k] = int(counts.get(k, 0)) + int(st.qty)
	for k in counts:
		var item := Inventory.key_item(String(k))
		var n: int = int(counts[k]) - (int(kit.get(item, 0)) if Inventory.key_grade(String(k)) == 0 else 0)
		var d: Dictionary = defs.get_def("items", item)
		if n <= 0 or d.has("spoilage") or "coin" in d.get("tags", []) or float(d.get("carry_mult", 1.0)) > 1.0 \
				or float(d.get("properties", NONE).get("nutrition", 0.0)) > 0.0 or String(k).contains("@") or String(k).contains("#"):
			continue
		var w: float = float(Trade.base_worth(defs, item))
		if w < 1.0:
			continue
		rows.append([w * n, String(k), n])
	rows.sort_custom(func(x, y): return float(x[0]) > float(y[0]) or (float(x[0]) == float(y[0]) and String(x[1]) < String(y[1])))
	var left := 0
	for r in rows:
		if left >= NPC_KINDS:
			break
		var n: int = mini(int(r[2]), LOT_MOST - int(left_of(world, pid, e.id).get(String(r[1]), 0)))
		if n > 0 and leave(world, defs, e, pid, String(r[1]), n) == "":
			left += 1
