extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## Pets come to you when they're hungry (0.72; playtest: "I forgot to feed my cat and it died -
## let's have the cat walk up to and around you when it's hungry, and then if it's starving get it
## to meow at you in a talk dialogue with some 'maybe it's hungry' text. Do it for dogs too, and
## any other pets we add").
##
## A pet is any animal whose data has a `pet` block (or the tag "pet"): the cat (kept by a place,
## livestock that feeds itself from the stores) and the dog (a companion, fed by hand). Nothing
## here names a kind: a new pet in the data gets all of it.
##
## Its keepers: a kept pet's household (the members of the place that keeps it), a companion's
## keeper. Hungry (its food at or below `hungry_below`), with a keeper within `seeks_within` tiles
## (at its home, for a kept one), awake and out of a fight, it walks up to them and goes round them
## within `round` tiles, a minute at a time in the bubble, until it is fed or they are out of reach.
## The player first, when the player is one of them; else the nearest. Nothing visual away from
## the bubble: its hunger runs on there as it always did.
##
## Starving (at or below `starving_below`) and beside a keeper, it calls on them: beside the player
## that is `pc.ai.pet_call` {animal, t, until} and event `pet_called`, which the screen opens as a
## talk sheet ("The cat meows at you, over and over." / "Maybe it's hungry.") with Feed it and Not
## now (the `pet_call` command). Beside a villager, they answer at once (parity): they feed it
## if they can. Once a starving spell, or again after `call_again_hours`; never in a fight, asleep,
## in a break, or over another call.
##
## Feeding (`feed`, the `feed_pet` command, anyone of its keepers): one round of what it eats from
## the pack, else from the household's stores at home while the feeder is at home. A kept pet by
## its feed processes (Livestock._take_feed / _fed: the same path the day step feeds by); a
## companion by what it `tames.eats` (Companion.eat: the same as a meal tossed). Food back to full.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Companion := preload("res://sim/systems/companion.gd")

## Defaults for a `pet` block's numbers (the data may set each).
const HUNGRY_BELOW := 50.0       # food at or below: it comes to its keeper (Livestock's hungry line)
const STARVING_BELOW := 10.0     # food at or below: it calls on them
const SEEKS_WITHIN := 16         # tiles: a keeper this close is near enough to go to
const ROUND := 2                 # tiles: it goes round them this close
const CALL_AGAIN_HOURS := 6.0    # a starving spell's call comes again after this
const CALL_REACH := 2            # tiles: beside them, it calls
const FEED_REACH := 3            # tiles: within this a keeper can feed it
const CALL_WAITS := Clock.HOUR   # an unanswered call goes by itself after this
const CALL := "cries at you, over and over"
const HINT := "Maybe they're hungry."   # (0.98: only a kept pet calls, and a kept pet is "they")
const SOUND := "Mew!"
const NONE := {}

## Round the keeper: the eight ways, clockwise from east (y grows down).
const RING := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]


# --- what a pet is ------------------------------------------------------------------------------

static func is_pet_kind(defs, kind: String) -> bool:
	if not defs.has("animals", kind):
		return false
	var d: Dictionary = defs.get_def("animals", kind)
	return d.has("pet") or "pet" in d.get("tags", [])


static func spec(defs, kind: String) -> Dictionary:
	return defs.get_def("animals", kind).get("pet", NONE) if defs.has("animals", kind) else NONE


## 0.98 (the designer: "once a dog or cat is a companion they are a 'them' not an 'it'"): a dog or
## cat someone keeps (a companion, or a household's cat) is "they"; a stray, and livestock, stay "it".
## `it` and `they` are the two wordings of the same line.
static func say(world, defs, e, it: String, they: String) -> String:
	return they if is_pet(world, defs, e) else it


## A pet that someone keeps now (a stray dog or a cat nobody keeps is no one's pet yet).
static func is_pet(world, defs, e) -> bool:
	if e == null or e.kind != "animal" or not e.alive or not is_pet_kind(defs, String(e.animal)):
		return false
	return Livestock.is_kept(e) or Companion.keeper(world, e) != null


static func _n(defs, e, key: String, default: float) -> float:
	return float(spec(defs, String(e.animal)).get(key, default))


static func hungry(defs, e) -> bool:
	return float(e.needs.get("food", 100.0)) <= _n(defs, e, "hungry_below", HUNGRY_BELOW)


static func starving(defs, e) -> bool:
	return float(e.needs.get("food", 100.0)) <= _n(defs, e, "starving_below", STARVING_BELOW)


## Whether `p` keeps the pet `e`: of the household that keeps it, or its companion's keeper.
static func keeps(world, p, e) -> bool:
	if p == null or e == null or p.kind != "person":
		return false
	if Livestock.is_kept(e):
		var place := Livestock.place_of(world, e)
		return place != "" and Places.home_id(world, p) == place
	return Companion.keeper(world, e) == p


## Someone who can see to a pet now: alive, here, awake, in their right mind, out of a fight.
static func _attends(p) -> bool:
	return p != null and p.alive and p.pos != null and p.tier == 1 and not p.in_break and p.combat.is_empty() \
			and not (p.action != null and String(p.action.type) == "sleep")


## The keeper a hungry pet goes to now, or null: the player when the player is one of them and
## near enough, else the nearest. A kept pet goes only to someone at its home (it never follows
## anyone off; a hungry cat away from home may stray).
static func keeper_near(world, defs, e) -> Variant:
	if e.pos == null:
		return null
	var reach := int(_n(defs, e, "seeks_within", SEEKS_WITHIN))
	if not Livestock.is_kept(e):
		var k = Companion.keeper(world, e)
		return k if _attends(k) and Combat.dist(k.pos, e.pos) <= reach else null
	var place := Livestock.place_of(world, e)
	if place == "":
		return null
	var area := Places.area(world, place)
	var best = null
	var best_d := 1 << 30
	for m in Places.members(world, place):
		if not _attends(m):
			continue
		var d := Combat.dist(m.pos, e.pos)
		if d > reach or not Places.on_outskirts(world, area, m.pos):
			continue
		if m.id == world.pc:
			return m
		if d < best_d:
			best = m
			best_d = d
	return best


# --- 0.88: a pet is company ----------------------------------------------------------------------

## 0.88 (pets give belonging): whether `p` keeps a living pet that is not starving: a kept pet of
## their household (a cat: Livestock.owned of their home) or their own companion (a dog). Belonging's
## `per_pet` reads it (Needs.belonging_target), counted once however many pets: company, not a tally.
## A starving pet gives nothing. Everyone alike, the player and villagers (parity).
## Ties and cost: Livestock.owned (the herds index) once a game hour per household, kept here by
## [world, hour]; a companion's bond read from the bond index per ask (Companion.companion_of).
## Nothing saved, no draw on world.rng.
static var _kept_at := [-1, -1]
static var _kept := {}   # home -> whether it keeps a fed pet, this hour

static func has_fed_pet(world, defs, p) -> bool:
	if p == null or p.kind != "person":
		return false
	var c = Companion.companion_of(world, p)
	if c != null and is_pet_kind(defs, String(c.animal)) and not starving(defs, c):
		return true
	var home := Places.home_id(world, p)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return false
	var hour: int = world.time / Clock.HOUR
	if _kept_at[0] != world.get_instance_id() or _kept_at[1] != hour:
		_kept_at = [world.get_instance_id(), hour]
		_kept = {}
	var got = _kept.get(home)
	if got == null:
		got = false
		for a in Livestock.owned(world, home):
			if is_pet_kind(defs, String(a.animal)) and not starving(defs, a):
				got = true
				break
		_kept[home] = got
	return bool(got)


# --- the minute: to them and round them ---------------------------------------------------------

## A pet's minute in the bubble (Livestock.ai_tick for a kept one, Companion.tick for a companion,
## before their own rules). True when it went to its keeper (nothing else moves it this minute).
static func tick(world, defs, e, tiles: int) -> bool:
	if not is_pet_kind(defs, String(e.animal)):
		return false
	if not starving(defs, e):
		e.ai.erase("pet_called")   # (a starving spell is over: the next one may call again)
	if not hungry(defs, e) or not e.combat.is_empty() or e.pos == null:
		e.ai.erase("seek")
		return false
	if not Livestock.is_kept(e) and _to_larder(world, defs, e, tiles):   # 0.98: a companion fetches its own meal first
		return true
	var k = keeper_near(world, defs, e)
	if k == null:
		e.ai.erase("seek")
		return false
	e.ai["seek"] = k.id
	var r := maxi(1, int(_n(defs, e, "round", ROUND)))
	if Combat.dist(k.pos, e.pos) > r:
		Livestock._toward(world, e, k.pos, tiles, 1)
	else:
		_go_round(world, e, k, r, tiles)
	if starving(defs, e) and Combat.dist(k.pos, e.pos) <= CALL_REACH:
		_call(world, defs, e, k)
	return true


## 0.98 (the designer: "companion/tame cats and dogs should feed themselves from huts/storehouses/root
## cellars... Maybe if I'm too far away she doesn't go and then when I come within say 6 tiles she runs
## off, eats, runs back"): a hungry companion whose keeper stands within LARDER_REACH tiles of one of
## their home's stores holding something it eats goes to that store and eats one (out of the world,
## through the ledger), then is back at heel by the companion's own rule. It counts as fed today (no
## regard lost at midnight) but wins no regard: being fed by hand is what builds the bond. Too far from
## home, it goes round its keeper as before. Kept pets (the cat) already feed themselves
## (Livestock._feed_itself). Anyone's companion, the player's or a villager's (parity).
## Ties and cost: the keeper's home stores (Pets._home_stores, as Feed them uses), the dog's walk
## (Livestock._toward), Companion's fed marks; only while hungry, in the bubble, a store id kept on
## `ai.larder` while it goes. No draw on world.rng.
const LARDER_REACH := 6

static func _to_larder(world, defs, e, tiles: int) -> bool:
	var k = Companion.keeper(world, e)
	if not _attends(k):
		e.ai.erase("larder")
		return false
	var eats: Array = Companion.tames(defs, e).get("eats", [])
	var best = null
	var best_d := 1 << 30
	var best_at := Vector2i.ZERO
	for st in _home_stores(world, defs, k):
		var item := ""
		for it in eats:
			if Inventory.count(st.storage, it) > 0:
				item = String(it)
				break
		if item == "":
			continue
		var fp: Array = defs.get_def("structures", String(st.type)).get("footprint", [1, 1])
		var r := Rect2i(int(st.pos[0]), int(st.pos[1]), int(fp[0]), int(fp[1]))
		var at := Vector2i(clampi(k.pos.x, r.position.x, r.end.x - 1), clampi(k.pos.y, r.position.y, r.end.y - 1))
		if Combat.dist(k.pos, at) > LARDER_REACH:
			continue
		var mine := Vector2i(clampi(e.pos.x, r.position.x, r.end.x - 1), clampi(e.pos.y, r.position.y, r.end.y - 1))
		var d := Combat.dist(e.pos, mine)
		if st.id == int(e.ai.get("larder", -1)):
			d -= 1000   # (the one it set out for, while it still holds a meal)
		if d < best_d:
			best = st
			best_d = d
			best_at = mine
	if best == null:
		e.ai.erase("larder")
		return false
	e.ai["larder"] = best.id
	e.ai.erase("seek")
	if Combat.dist(e.pos, best_at) > 1:
		Livestock._toward(world, e, best_at, tiles, 1)
		return true
	for it in eats:
		if Inventory.count(best.storage, it) > 0:
			world.ledger_change(String(it), -int(Inventory.take(best.storage, String(it), 1).qty))
			e.ai["fed_at"] = world.time
			e.ai["fed_day"] = Clock.day(world.time)
			e.needs["food"] = 100.0
			e.ai.erase("larder")
			e.ai.erase("pet_called")
			world.record("fed_itself", [e.id], {"animal": e.animal, "item": String(it)})
			break
	return true


## A step or two round the keeper: to the next tile of the ring (orthogonal ones `r` out, the
## diagonals one), the way it was going; blocked, it turns back the other way next time.
static func _go_round(world, e, k, r: int, tiles: int) -> void:
	var off: Vector2i = e.pos - k.pos
	var i := 0 if off == Vector2i.ZERO else posmod(roundi(atan2(float(off.y), float(off.x)) / (PI / 4.0)), 8)
	var way := int(e.ai.get("seek_way", 1))
	for n in range(1, 4):
		var j := posmod(i + way * n, 8)
		var at: Vector2i = k.pos + RING[j] * (r if j % 2 == 0 else 1)
		if at != k.pos and world.map.walkable(at) and world.structure_at(at) == null:
			Livestock._amble_to(world, e, at, mini(tiles, 2))
			return
	e.ai["seek_way"] = -way


# --- starving: it calls on them -----------------------------------------------------------------

static func _may_call(world, defs, e) -> bool:
	return not e.ai.has("pet_called") or world.time - int(e.ai.pet_called) >= int(_n(defs, e, "call_again_hours", CALL_AGAIN_HOURS) * Clock.HOUR)


static func _call(world, defs, e, k) -> void:
	if not _may_call(world, defs, e):
		return
	if k.id == world.pc:
		pending(world, defs)   # (one gone by is put away first)
		if not world.arena.is_empty() or k.ai.has("pet_call") or not Combat.hostiles_near(world, defs, k).is_empty():
			return   # (not over another call, not with danger about)
		e.ai["pet_called"] = world.time
		k.ai["pet_call"] = {"animal": e.id, "t": world.time, "until": world.time + CALL_WAITS}
		world.record("pet_called", [e.id, k.id], {"animal": String(e.animal)})
		return
	# A villager answers at once: they feed it if they can (as the player's Feed it), else not now.
	e.ai["pet_called"] = world.time
	var why := String(Lazy.l("res://sim/core/commands.gd").apply(world, defs, {"type": "feed_pet", "animal": e.id, "who": k.id, "ai": true}))
	world.record("pet_called", [e.id, k.id], {"animal": String(e.animal), "fed": 1 if why == "" else 0})


## The player's call still standing ({} when none): an unanswered one goes by itself after
## CALL_WAITS, and at once when the pet is fed, gone or dead. `tidy` false is a pure read (the
## screen's: it puts nothing away).
static func pending(world, defs, tidy := true) -> Dictionary:
	var pc = world.pc_entity()
	if pc == null or not pc.ai.has("pet_call"):
		return NONE
	var c: Dictionary = pc.ai.pet_call
	var e = world.entities.get(int(c.get("animal", -1)))
	if e == null or not e.alive or world.time >= int(c.get("until", 0)) or not hungry(defs, e) or not keeps(world, pc, e):
		if tidy:
			pc.ai.erase("pet_call")
		return NONE
	return c


## Once an hour (Sim): a call gone by is put away.
static func hour(world, defs) -> void:
	pending(world, defs)


## The player's answer (the `pet_call` command): "feed" or "not_now". "" or why not.
static func answer(world, defs, choice: String) -> String:
	var c := pending(world, defs)
	if c.is_empty():
		return "Nothing is calling on you."
	var pc = world.pc_entity()
	var e = world.entities.get(int(c.animal))
	match choice:
		"feed":
			var why := feed(world, defs, pc, e)
			if why != "":
				return why
			pc.ai.erase("pet_call")
			return ""
		"not_now":
			pc.ai.erase("pet_call")
			return ""
	return "That isn't one of the answers."


# --- words --------------------------------------------------------------------------------------

## "The cat", "Moss".
static func called(defs, e) -> String:
	if e.ai.has("named"):
		return String(e.name)
	return "The " + noun(defs, e)


static func noun(defs, e) -> String:
	var s := spec(defs, String(e.animal))
	return String(s.get("noun", String(defs.get_def("animals", String(e.animal)).get("label", "animal")).to_lower()))


## "The cat meows at you, over and over."
static func call_words(defs, e) -> String:
	return "%s %s." % [called(defs, e), String(spec(defs, String(e.animal)).get("call", CALL))]


static func hint_words(defs, e) -> String:
	return String(spec(defs, String(e.animal)).get("hint", HINT))


## Its sound over its head ("Meow!").
static func sound(defs, kind: String) -> String:
	return String(spec(defs, kind).get("sound", SOUND))


## What it eats, as words: "fish, raw meat, ... or smoked meat".
static func food_words(defs, e) -> String:
	if Livestock.is_kept(e):
		return Livestock.food_words(defs, String(e.animal))
	var names := PackedStringArray()
	for item in Companion.tames(defs, e).get("eats", []):
		names.append(String(defs.get_def("items", item).get("label", item)).to_lower())
	if names.size() <= 2:
		return Words.or_list(names)
	return Words.or_list(names)


# --- feeding ------------------------------------------------------------------------------------

## The household's stores at home, while `p` is at home (on its outskirts); else none.
static func _home_stores(world, defs, p) -> Array:
	var home := Places.home_area(world, p)
	if home.size == Vector2i.ZERO or p.pos == null or not Places.on_outskirts(world, home, p.pos):
		return []
	return Places.stores(world, defs, home)


## Where a meal for `e` would come from for `p`: {from: "pack" | "store", pid (a kept pet's feed
## process) | item (a companion's), store (the structure, from a store)}, or {} when there's none.
## The pack first, then the stores at home; within each, what keeps least first.
static func source(world, defs, p, e) -> Dictionary:
	var stores := _home_stores(world, defs, p)
	if Livestock.is_kept(e):
		var pids: Array = Livestock.feed_processes(defs, String(e.animal))
		for pid in pids:
			if _has_round(defs, pid, [p.inventory]):
				return {"from": "pack", "pid": pid}
		for pid in pids:
			for s in stores:
				if _has_round(defs, pid, [s.storage]):
					return {"from": "store", "pid": pid, "store": s}
		return NONE
	var eats: Array = Companion.tames(defs, e).get("eats", [])
	for item in eats:
		if Inventory.count(p.inventory, item) > 0:
			return {"from": "pack", "item": item}
	for item in eats:
		for s in stores:
			if Inventory.count(s.storage, item) > 0:
				return {"from": "store", "item": item, "store": s}
	return NONE


static func _has_round(defs, pid: String, sources: Array) -> bool:
	for inp in defs.get_def("processes", pid).inputs:
		var have := 0
		for src in sources:
			have += Inventory.count(src, inp.item)
		if have < int(inp.qty):
			return false
	return true


## What a meal from `src` is, in words: "a dried fish from your pack", "a dried fish from the stores".
static func source_words(defs, src: Dictionary, mine := true) -> String:
	var item := String(src.get("item", ""))
	if src.has("pid"):
		var ins: Array = defs.get_def("processes", String(src.pid)).inputs
		item = String(ins[0].item) if not ins.is_empty() else ""
	var what: String = String(defs.get_def("items", item).get("label", item)).to_lower() if item != "" else "food"
	return "%s from %s" % [what, ("your pack" if mine else "the pack") if String(src.get("from", "")) == "pack" else "the stores at home"]


## Why `p` can't feed `e` now ("" if they can).
static func refusal(world, defs, p, e) -> String:
	if e == null or e.kind != "animal" or not e.alive:
		return "That animal is gone."
	if not is_pet(world, defs, e) or not keeps(world, p, e):
		return say(world, defs, e, "It isn't yours to feed.", "They aren't yours to feed.")
	if p.pos == null or e.pos == null or Combat.dist(p.pos, e.pos) > FEED_REACH:
		return say(world, defs, e, "Get within %d tiles of it.", "Get within %d tiles of them.") % FEED_REACH
	if not hungry(defs, e):
		return say(world, defs, e, "It isn't hungry.", "They aren't hungry.")
	if source(world, defs, p, e).is_empty():
		return say(world, defs, e, "Nothing it eats (%s) in your pack%s.", "Nothing they eat (%s) in your pack%s.") % [food_words(defs, e), " or the stores at home" if not _home_stores(world, defs, p).is_empty() else " (the stores are at home)"]
	return ""


## `p` feeds the pet `e` one round of what it eats (the `feed_pet` command). "" or why not.
static func feed(world, defs, p, e) -> String:
	var why := refusal(world, defs, p, e)
	if why != "":
		return why
	var src := source(world, defs, p, e)
	var from: Array = [p.inventory] if String(src.from) == "pack" else [src.store.storage]
	if Livestock.is_kept(e):
		if not Livestock._take_feed(world, defs, String(src.pid), from):
			return say(world, defs, e, "Nothing it eats to hand.", "Nothing they eat to hand.")
		Livestock._fed(world, defs, p, e, String(src.pid))
	else:
		var item := String(src.item)
		world.ledger_change(item, -int(Inventory.take(from[0], item, 1).qty))
		Companion.eat(world, defs, p, e, item)
	e.ai.erase("seek")
	e.ai.erase("pet_called")
	return ""
