extends RefCounted
## Companions (0.31; design 4.6: bonds with animals, which hold opinions and keep a few
## obligations: follow, defend). A stray (an animal with `tames` in its data) is wary of
## people like any prey. Toss it something it eats from up to TOSS_REACH tiles and it thinks
## `per_feed` better of you (once every FEED_REST). At `trusts_at` it no longer bolts from
## you; at `follows_at` it becomes your companion: a `companion` bond (animal -> person),
## kept for good while the bond lasts (`persistent`), at your heel, and in a fight it goes
## for whoever attacks you (Combat._call_allies). Each day it isn't fed its regard falls by
## `drift_per_day`; below `leaves_below`, or starving for its pet's `leaves_after_days` (1.6), it leaves
## (the bond ends, it is a stray again and finds its own food). Feeding it is the keeper's side of the bond: needs and bonds, nothing new.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const TOSS_REACH := 4
const FEED_REST := 2 * 3600
const HEEL := 2
const NONE := {}


static func tames(defs, e) -> Dictionary:
	if e == null or e.kind != "animal":
		return {}
	return defs.get_def("animals", e.animal).get("tames", {})


## 0.98: a companion is "they", a stray "it" (Pets.say, the same rule).
static func _say(world, e, it: String, they: String) -> String:
	return they if keeper(world, e) != null else it


## 1.6 (dog_not_stray; the designer: "My dog is still listed as stray dog, it should just be dog now"): what
## one nobody has named goes by: "Dog" while it is somebody's companion, "Stray dog" while it is nobody's.
static func plain_name(defs, e, kept: bool) -> void:
	var d: Dictionary = defs.get_def("animals", e.animal)
	if d.has("stray_name") and not e.ai.has("named"):
		e.name = String(d.label if kept else d.stray_name)


## The person this animal is the companion of, or null.
static func keeper(world, e):
	for b in Social.bonds_of(world, e.id, "companion"):
		if int(b.a) == e.id:
			var p = world.entities.get(int(b.b))
			if p != null and p.alive:
				return p
	return null


## The companion animal of a person, or null.
static func companion_of(world, p):
	for b in Social.bonds_of(world, p.id, "companion"):
		if int(b.b) == p.id:
			var a = world.entities.get(int(b.a))
			if a != null and a.alive:
				return a
	return null


## What `feeder` carries that `e` would eat (the first such item), or "".
static func food_for(defs, e, feeder) -> String:
	for item in tames(defs, e).get("eats", []):
		if Inventory.count(feeder.inventory, item) > 0:
			return item
	return ""


## Why `feeder` can't toss `e` something now ("" if they can).
static func cannot_feed(world, defs, feeder, e) -> String:
	if tames(defs, e).is_empty() or not e.alive:
		return _say(world, e, "It won't take food from you.", "They won't take food from you.")
	if feeder.pos == null or e.pos == null or maxi(absi(feeder.pos.x - e.pos.x), absi(feeder.pos.y - e.pos.y)) > TOSS_REACH:
		return _say(world, e, "Get within %d tiles of it.", "Get within %d tiles of them.") % TOSS_REACH
	if food_for(defs, e, feeder) == "":
		var names := PackedStringArray()
		for item in tames(defs, e).get("eats", []):
			names.append(String(defs.get_def("items", item).get("label", item)).to_lower())
		return _say(world, e, "You have nothing it eats (%s).", "You have nothing they eat (%s).") % Lazy.l("res://sim/core/words.gd").and_list(names)
	if world.time - int(e.ai.get("fed_at", -FEED_REST)) < FEED_REST:
		return _say(world, e, "It has just eaten.", "They have just eaten.")
	return ""


## A meal tossed to it: one of what it eats leaves the world (eaten), its regard rises, and
## it may trust, then follow.
static func feed(world, defs, feeder, e) -> String:
	var no := cannot_feed(world, defs, feeder, e)
	if no != "":
		return no
	var item := food_for(defs, e, feeder)
	world.ledger_change(item, -int(Inventory.take(feeder.inventory, item, 1).qty))
	eat(world, defs, feeder, e, item)
	return ""


## 0.72 (systems/pets.gd): what follows a meal it has been given, whoever gave it and from where
## (tossed from the pack, or a keeper's Feed it from the stores at home): fed, regard, and it may
## trust, then follow. The meal itself is already out of the world.
static func eat(world, defs, feeder, e, item: String) -> void:
	var t := tames(defs, e)
	e.ai["fed_at"] = world.time
	e.ai["fed_day"] = Clock.day(world.time)
	e.needs["food"] = 100.0
	Social.shift(world, e.id, feeder.id, float(t.per_feed) * Lazy.l("res://sim/systems/peoples.gd").tames_mult(defs, feeder))   # the peoples: beasts take to an orc
	e.born = world.time   # (a wild animal wanders off a day after it came: being fed, it stays)
	var regard := Social.opinion(world, e.id, feeder.id)
	world.record("fed_stray", [feeder.id, e.id], {"item": item, "regard": roundi(regard)}, false)
	if keeper(world, e) == null:   # 0.96 (playtest: "I fed a stray dog twice and now I can't find it"): fed, it hangs about (`persistent`) while it still thinks well of whoever last fed it (`day`)
		e.persistent = true
		e.ai["fed_by"] = feeder.id
		Lazy.l("res://sim/systems/strays.gd").fed(e, feeder.pos)
	# 0.97 (the designer: "it says it trusts you (60)... at 60 it would follow you", and it didn't): regard
	# drifts a little between meals, so four meals of 15 came to 59.5, shown as 60; the lines are held
	# to the whole number the sheet shows
	if keeper(world, e) == null and roundi(regard) >= int(t.follows_at):
		e.ai.erase("fed_by")
		Social.form(world, "companion", e.id, feeder.id)
		e.persistent = true
		plain_name(defs, e, true)
		world.record("companion", [e.id, feeder.id], {"animal": e.animal}, true)


## Whether `e` (an animal) keeps its nerve with this person near: its companion, or someone
## it has come to trust.
static func trusts(world, defs, e, person) -> bool:
	var t := tames(defs, e)
	return not t.is_empty() and roundi(Social.opinion(world, e.id, person.id)) >= int(t.trusts_at)   # (0.97: the number shown)


## 1.3 (tame_stray_flee; the designer: "Make stray dogs not run so far/fast when you're trying to tame
## them, it's basically impossible without them being asleep"): a stray startled by someone used to
## bolt at its full pace (a dog three tiles a minute) from as far off as its sight, so it was never
## within TOSS_REACH of anyone awake. Now, from someone carrying what it eats (someone who could be
## taming it), it backs off only while they are within SHY_FOOD tiles, at SHY_TILES a minute, so a
## patient approach ends within a toss; and once they have fed it (the taming begun: it thinks better
## of them than nothing), it holds unless they come right beside it (SHY_BEGUN). From anyone else it
## bolts as before. The same rule for whoever it is, the player or a villager.
## Ties and cost: bonds (its regard for the person), needs (the food they carry); asked only of a
## startled stray, a pack count and a regard look.
const SHY_FOOD := 3     # tiles: it backs off from someone with its food in the pack only this near
const SHY_BEGUN := 1    # tiles: from someone who has fed it, only right beside it
const SHY_TILES := 1    # tiles a minute it backs off at (it bolts at its full pace from anyone else)


## How near this person may come before the stray backs off (SHY_BEGUN, SHY_FOOD), or -1: it bolts
## from them as any prey does. A companion is never a stray.
static func shy_reach(world, defs, e, person) -> int:
	if tames(defs, e).is_empty() or keeper(world, e) != null:
		return -1
	if roundi(Social.opinion(world, e.id, person.id)) > 0:
		return SHY_BEGUN
	if food_for(defs, e, person) != "":
		return SHY_FOOD
	return -1


## The animal's minute: a companion keeps to its keeper's heel. Returns true when it acted.
static func tick(world, defs, e, tiles: int) -> bool:
	var k = keeper(world, e)
	if k == null or k.pos == null:
		return false
	var d: int = maxi(absi(k.pos.x - e.pos.x), absi(k.pos.y - e.pos.y))
	# 0.57 (playtest: "Tame cats and dogs should sleep in huts"): its keeper asleep under a roof,
	# it goes in and lies by them, on a tile of that dwelling.
	var hut = world._dwelling_at.get(k.pos) if k.action != null and String(k.action.type) == "sleep" else null
	if hut != null:
		if world._dwelling_at.get(e.pos) == hut:
			return true
		var Livestock = Lazy.l("res://sim/systems/livestock.gd")
		var fp: Array = defs.get_def("structures", String(hut.type)).footprint
		var at: Vector2i = Livestock.den_tile(world, defs, Rect2i(int(hut.pos[0]), int(hut.pos[1]), int(fp[0]), int(fp[1])), e.pos)
		if at.x >= 0:
			Livestock._toward(world, e, at, tiles, 0)
			return true
	# 1.3 (dog_joins_fights; the designer: "I've never seen my companion dog go after anyone in
	# combat"): a fight its keeper is in, theirs to start too, is its fight, while it is close by
	# (CLOSE): it goes for whatever is fighting them, never after one running off.
	if _keeper_fight(world, defs, e, k, d):
		return true
	# 0.72 (playtest: "...the cat walk up to and around you when it's hungry... Do it for dogs too"):
	# hungry, it goes round its keeper instead of keeping to heel (systems/pets.gd).
	if Lazy.l("res://sim/systems/pets.gd").tick(world, defs, e, tiles):
		return true
	if d > HEEL:
		var Animals = Lazy.l("res://sim/systems/animals.gd")
		Animals._move_toward(world, e, k.pos, mini(tiles, d - HEEL))
	return true


## 1.3: how near its keeper a companion must be to join a fight they started (Combat._call_allies
## still brings it from further when they are set upon).
const CLOSE := 4


## 1.3 (dog_joins_fights): its keeper `k` (`d` tiles off) in a fight and it within CLOSE: the
## nearest within CLOSE of it that is going for the keeper (a beast turned on them, a person), not
## running, not of the keeper's own, is engaged. True when it went in.
static func _keeper_fight(world, defs, e, k, d: int) -> bool:
	if d > CLOSE or k.combat.is_empty() or not e.combat.is_empty():
		return false
	var Combat = Lazy.l("res://sim/systems/combat.gd")
	var best = null
	var best_d := 1 << 30
	for o in Combat.threats(world):
		if o == e or o == k or not o.alive or o.pos == null or o.combat.get("flight", false):
			continue
		if int(o.combat.get("target", -1)) != k.id or Combat.is_mine(world, k, o) or keeper(world, o) == k:
			continue
		var od: int = Combat.dist(o.pos, e.pos)
		if od > CLOSE:
			continue
		if od < best_d or (od == best_d and int(o.id) < int(best.id)):
			best = o
			best_d = od
	if best == null:
		return false
	Combat.engage(world, defs, e, best)
	world.record("ally_joined", [e.id, k.id], {"for": k.id}, k.id == world.pc)
	return true


## Once a day: a companion not fed today thinks less of its keeper, and leaves below the line.
## 1.1: first, villagers feed strays and their own companions (`_villagers`).
static func day(world, defs) -> void:
	var ctx := {}
	for id in world.entity_ids():
		var e = world.entities[id]
		var t := tames(defs, e)
		if t.is_empty() or not e.alive:
			continue
		_villagers(world, defs, e, ctx)
		plain_name(defs, e, keeper(world, e) != null)   # (a world from before 1.6: a companion still called a stray)
		if int(e.ai.get("fed_day", -1)) >= Clock.day(world.time) - 1:
			continue
		if e.ai.has("fed_by") and keeper(world, e) == null:   # 0.96: a stray fed but not yet following forgets its feeder as days go by unfed, and wanders off at nothing
			var by := int(e.ai.fed_by)
			Social.shift(world, e.id, by, -float(t.drift_per_day))
			if Social.opinion(world, e.id, by) <= 0.0:
				e.ai.erase("fed_by")
				e.persistent = false
				e.born = world.time
			continue
		for b in Social.bonds_of(world, e.id):
			Social.shift(world, e.id, Social.other(b, e.id), -float(t.drift_per_day))
		var k = keeper(world, e)
		if k != null and (starved_out(world, defs, e) or Social.opinion(world, e.id, k.id) < float(t.leaves_below)):
			_leave(world, defs, e, k)


## 1.6 (starving_pets_leave; the designer: "they should both just leave if they're starving and find their own food
## and become strays again"): whether a companion has had nothing for its pet's `leaves_after_days` since its food
## ran out. By the days since it was last fed, so the same near the player and far from them.
static func starved_out(world, defs, e) -> bool:
	var d: Dictionary = defs.get_def("animals", e.animal)
	var days: float = float(d.get("pet", NONE).get("leaves_after_days", 0.0))
	return days > 0.0 and e.ai.has("fed_day") and Clock.day(world.time) - int(e.ai.fed_day) >= float(d.food_need_hours) / 24.0 + days


## It is nobody's again, a stray like one that has been fed (`persistent`, `fed_by`): it keeps about where it left
## them, helps itself from a store with meat in it (Strays), and a meal or two brings it back, until it forgets them (`day`).
## Driven by: its hunger. Over-optimised: a dog kept on a meal every fifth day is a dog soon gone.
## Ties and cost: the fed stray's own rules, all of them; one comparison a companion a day.
static func _leave(world, defs, e, k) -> void:
	for b in Social.bonds_of(world, e.id, "companion"):
		Social.end(world, b, "unfed")
	for key in ["seek", "larder", "lap"]:
		e.ai.erase(key)
	e.persistent = true
	e.born = world.time
	e.ai["fed_by"] = k.id
	if e.pos != null:
		Lazy.l("res://sim/systems/strays.gd").fed(e, e.pos)
	plain_name(defs, e, false)
	world.record("companion_left", [e.id, k.id], {"animal": e.animal}, true)


# --- villagers' dogs (1.1) -----------------------------------------------------------------------

## 1.1 (npc_tame_dogs; the designer, 2026-12-23: villagers befriend stray dogs as the player does,
## "if that needs to change put it in 1.1"): once a day, from `day`, for each animal with `tames`:
##  - **A stray** (no keeper) that the player isn't already winning over (`fed_by` the player): the
##    village nearest it within STRAY_NEAR tiles of its border, lived in, with something it eats in a
##    store and SPARE_DAYS of food a head at home, feeds it (1.6, stray_at_home; the designer,
##    2026-12-29: "Villagers in the player's village should be able to take in a stray too, if I
##    haven't started feeding it myself": the player's own village as well, once the player has let a
##    day go by without feeding it; every day while somebody there wants one, not by a roll of a
##    chance): one of what it eats from that store (the ledger), through
##    `eat`, the very path a tossed meal takes, so its regard of the feeder rises by `per_feed` (x the
##    feeder's people's way with beasts), it keeps about the store it was fed from (Strays' patch), and
##    at `follows_at` it is the feeder's companion. The feeder is whoever of that village fed it
##    before, else the one shortest of Belonging that a pet would do some good, with no pet yet. Days unfed between meals drift as for the player's.
##  - **A villager's companion** not fed since yesterday (in the bubble it fetches its own from the
##    stores near its keeper, Pets._to_larder): its keeper's household feeds it from the stores at
##    home, so it stays; with nothing it eats there, it drifts and may leave, as the player's does.
## Cats are left alone (households take them in as livestock). Ties and cost: Companion.eat (regard,
## the companion bond, Strays' patch, the fed_stray and companion events), the stores and the ledger,
## Places.food_days; nothing a tick, and once a day only for an animal with `tames` (a stray dog is
## rare and near the player): the villages weighed once a day while one is about.
## Driven by (1.6): Belonging. Over-optimised: every lonely heart with a dog is another mouth on the stores.
const STRAY_NEAR := 20        # tiles from a village's border to the stray
const PLAYER_FIRST := 12 * Clock.HOUR   # 1.6: a stray by the player's village is the player's to feed this long
const SPARE_DAYS := 4.0       # food a head at home a village keeps before it feeds a stray (Livestock.SPARE_FOOD_DAYS)

static func _villagers(world, defs, e, ctx: Dictionary) -> void:
	if e.pos == null:
		return
	var k = keeper(world, e)
	if k != null:
		if k.id == world.pc or int(e.ai.get("fed_day", -1)) >= Clock.day(world.time) - 1:
			return
		if _from_pack(world, defs, k, e):   # 1.3 (band_companion_food): away from home, from what its keeper packed for it
			return
		var meal := _meal(world, defs, e, Places_().home_id(world, k))
		if not meal.is_empty():
			_give(world, defs, k, e, meal)
		return
	if int(e.ai.get("fed_by", -1)) == world.pc and int(e.ai.get("fed_day", -1)) >= Clock.day(world.time) - 1:
		return   # 1.6 (stray_at_home): the player's to win while they feed it; a day unfed, it's anybody's
	var feeder = null
	var meal := {}
	var by = world.entities.get(int(e.ai.get("fed_by", -1)))
	if by != null and by.alive and by.kind == "person" and by.id != world.pc:
		meal = _meal(world, defs, e, Places_().home_id(world, by))
		feeder = by if not meal.is_empty() else null
	if feeder == null:
		var place := _village_near(world, defs, e, ctx)
		if place == "":
			return
		meal = _meal(world, defs, e, place)
		feeder = _wants_one(world, defs, place)
	if feeder == null or meal.is_empty():
		return
	_give(world, defs, feeder, e, meal)


## 1.3 (band_companion_food): a villager's companion fed from its keeper's pack while the keeper is away
## from home (out with a band: TripKit packed its meals), through `eat` as any meal. True if it was fed.
static func _from_pack(world, defs, k, e) -> bool:
	var P = Places_()
	var home: String = P.home_id(world, k)
	if k.pos == null or (home != "" and world.place_ids.has(home) and P.on_outskirts(world, P.area(world, home), k.pos)):
		return false
	var item := food_for(defs, e, k)
	if item == "":
		return false
	world.ledger_change(item, -int(Inventory.take(k.inventory, item, 1).qty))
	eat(world, defs, k, e, item)
	return true


static func Places_():
	return Lazy.l("res://sim/systems/places.gd")


## The village (map place id) nearest `e` within STRAY_NEAR of its border, lived in, not the player's
## home until it has been about PLAYER_FIRST, with SPARE_DAYS of food a head; "" if none. The villages lived in are found once a day (ctx).
static func _village_near(world, defs, e, ctx: Dictionary) -> String:
	var P = Places_()
	if not ctx.has("lived"):
		var lived := {}
		for o in world.living_people():
			var h: String = P.home_id(world, o)
			if h != "" and o.kind == "person" and o.alive:
				lived[h] = true
		ctx["lived"] = lived
		var pc = world.pc_entity()
		ctx["mine"] = P.home_id(world, pc) if pc != null else ""
	var Livestock = Lazy.l("res://sim/systems/livestock.gd")
	var best := ""
	var best_d := STRAY_NEAR + 1
	for place in world.map.places:
		if not ctx.lived.has(place.id) or not world.place_ids.has(place.id):
			continue
		if place.id == ctx.mine and world.time - int(e.born) < PLAYER_FIRST:
			continue   # 1.6 (stray_at_home): the player has the first go at it
		var d: int = Livestock._dist_to(place.area, e.pos)
		if d < best_d and float(P.food_days(world, defs, String(place.id), _per_day(defs)).days) >= SPARE_DAYS:
			best = String(place.id)
			best_d = d
	return best


static func _per_day(defs) -> float:
	return Lazy.l("res://sim/systems/priorities.gd")._per_day(defs, "nutrition")   # (as Livestock's eggs: a head's food a day)


## One of what `e` eats from a store of the village `place`: {item, store}, or {}.
static func _meal(world, defs, e, place: String) -> Dictionary:
	if place == "" or not world.place_ids.has(place):
		return {}
	var P = Places_()
	var stores: Array = P.stores(world, defs, P.area(world, place))
	for item in tames(defs, e).get("eats", []):
		for s in stores:
			if Inventory.count(s.storage, item) > 0:
				return {"item": item, "store": s}
	return {}


## 1.6 (stray_at_home): who of the village takes a stray in: the one shortest of Belonging that a pet would do some
## good (`per_pet` of the need), with none of their own (grown, settled, not the player); null when nobody wants one.
static func _wants_one(world, defs, place: String):
	var best = null
	var need := ""
	var full := 100.0
	for id in defs.ids("needs"):
		var ch: Dictionary = defs.get_def("needs", id).change
		if String(ch.driver) == "from_bonds":
			need = id
			full = 100.0 - float(ch.get("per_pet", 0.0))
	for o in Places_().members(world, place):
		if o.id == world.pc or o.kind != "person" or not o.alive or o.in_break or o.ai.has("trader") or o.ai.has("undead") \
				or not Lazy.l("res://sim/systems/trouble.gd")._grown(world, defs, o):
			continue
		if float(o.needs.get(need, 100.0)) > full or companion_of(world, o) != null:
			continue
		if best == null or float(o.needs[need]) < float(best.needs[need]):
			best = o
	return best


static func _give(world, defs, feeder, e, meal: Dictionary) -> void:
	var s: Dictionary = meal.store
	var item := String(meal.item)
	world.ledger_change(item, -int(Inventory.take(s.storage, item, 1).qty))
	eat(world, defs, feeder, e, item)
	if keeper(world, e) == null:   # it keeps about the store it was fed from
		Lazy.l("res://sim/systems/strays.gd").fed(e, Vector2i(int(s.pos[0]), int(s.pos[1])))
