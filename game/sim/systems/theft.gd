extends RefCounted
## Theft (0.22, playtest: "can I just take stuff from Brackenford's store? Is there a
## consequence for that?" There wasn't.)
##
## A store standing in a settlement belongs to the people who live there. Someone who
## doesn't live there may put things in it (they are kept for them: `kept` on the store,
## and theirs to take back), but taking anything else is stealing, and the `take` command
## refuses unless it says so (`steal: true`): nothing takes from another household's store
## by accident (eating and drinking beside it, and building, leave it alone).
##
## Stolen in sight of one of the household (awake, within SEEN_WITHIN): they think far less
## of the thief, the rest of the household hears and thinks less, and a friendship there can
## end on the spot. Unseen: the store is found short at the next day's turn; if one of
## them was awake within ABOUT_WITHIN when it happened (the thief was seen about the
## place) the household suspects them, less sharply; if nobody was, nobody knows who.
##
## Applies to the player (the villagers' own raids are Raids'). A place nobody lives in
## any more owns nothing.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.50
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Trade := preload("res://sim/systems/trade.gd")
const Raids := preload("res://sim/systems/raids.gd")
const HOSPITALITY := "res://sim/systems/hospitality.gd"

const SEEN_WITHIN := 6          # tiles: one of the household this near, awake, sees it done
const ABOUT_WITHIN := 16        # tiles: ...this near, awake, saw the thief about the place
const SEEN_BASE := 10.0         # what a witness thinks less, before the worth of what went
const PER_WORTH := 0.5
const SEEN_MAX := 40.0
const HEARD_SHARE := 0.5        # the rest of the household, of a witness's anger
const SUSPECT_SHARE := 0.35     # the household, of a witness's anger, when it's only suspicion


## The place whose people own a store, as far as `e` is concerned: "" when it is e's own
## household's, a loose pile, or nobody's (no one lives there).
static func owner(world, defs, store, e) -> String:
	if store == null or not store.has("storage") or bool(defs.get_def("structures", store.type).get("loose", false)):
		return ""
	if String(store.type) == "oxcart":   # 1.5: a cart left standing is still somebody's, its load too
		return Lazy.l("res://sim/systems/rafts.gd").owner_for(world, defs, store, e)
	if defs.get_def("structures", store.type).has("raft"):
		return ""   # 0.77: a boat's hold is nobody's, as the boat is once left (systems/rafts.gd)
	if bool(defs.get_def("structures", store.type).get("chest", false)):   # 0.99: a chest is its holder's (systems/chest.gd): their household's, to anyone else
		var Chest = Lazy.l("res://sim/systems/chest.gd")
		if Chest.may_open(world, defs, store, e):
			return ""
		var hh: String = Chest.household(world, defs, store)
		return hh if hh != "" else "chest"
	var place := String(world.map.place_at(Vector2i(store.pos[0], store.pos[1])).get("id", ""))
	if place == "" or place == Places.home_id(world, e):
		return ""
	for m in Raids.members(world, place):
		if m.alive and m.id != e.id:
			return place
	return ""


## How many of an item in a store are kept there for `e` (they put them in).
static func kept(store, e, item: String) -> int:
	return int(store.get("kept", {}).get("%d:%s" % [e.id, item], 0))


## `e` puts `qty` of an item into someone else's store: remembered as theirs.
static func keep(store, e, item: String, qty: int) -> void:
	var k: Dictionary = store.get("kept", {})
	var key := "%d:%s" % [e.id, item]
	k[key] = int(k.get(key, 0)) + qty
	store["kept"] = k


## `e` takes `qty` of an item out: what was kept for them goes first. Returns how many of
## the `qty` were NOT theirs.
static func unkeep(store, e, item: String, qty: int) -> int:
	var k: Dictionary = store.get("kept", {})
	var key := "%d:%s" % [e.id, item]
	var mine: int = mini(qty, mini(int(k.get(key, 0)), Inventory.count(store.storage, item)))
	if mine > 0:
		k[key] = int(k[key]) - mine
		if int(k[key]) <= 0:
			k.erase(key)
		if k.is_empty():
			store.erase("kept")
		else:
			store["kept"] = k
	return qty - mine


## Who of a place would see something done at `pos` now: [seen (within SEEN_WITHIN), about
## (within ABOUT_WITHIN, not seeing)], each a list of people, awake and in their senses.
static func watchers(world, place: String, pos: Vector2i, thief_id: int, people = null, near := SEEN_WITHIN) -> Array:
	var seen := []
	var about := []
	var Repute = Lazy.l("res://sim/systems/repute.gd")   # 0.59: those who have heard the thief steals keep an eye on their stores
	var watch: int = Repute.watch_tiles(world._defs) if world._defs != null else SEEN_WITHIN
	for m in (people if people is Array else Raids.members(world, place)):   # (0.88: a boat's keepers, Rafts.keepers)
		if not m.alive or m.id == thief_id or m.tier != 1 or m.pos == null or m.in_break:
			continue
		if m.action != null and m.action.type == "sleep":
			continue
		var d: int = maxi(absi(m.pos.x - pos.x), absi(m.pos.y - pos.y))
		if d <= near or (d <= watch and world._defs != null and (Repute.wary(world, world._defs, m, thief_id) or Lazy.l("res://sim/systems/unease.gd").wary(world, m, thief_id))):   # (0.99: `near`, a chest broken open is heard further)
			seen.append(m)
		elif d <= ABOUT_WITHIN:
			about.append(m)
	return [seen, about]


static func _anger(defs, items: Dictionary) -> float:
	var worth := 0.0
	for item in items:
		worth += Trade.base_worth(defs, String(item)) * int(items[item])
	return minf(SEEN_MAX, SEEN_BASE + PER_WORTH * worth)


## Something has been stolen from a place's store by `thief`: `items` {item: qty}. 0.99: `near`, how
## far it is seen (a chest broken open is heard further), `extra` more for the event ({chest: owner}).
static func stolen(world, defs, thief, store, place: String, items: Dictionary, near := SEEN_WITHIN, extra := {}) -> void:
	Lazy.l("res://sim/systems/covenant.gd").act(world, defs, thief, "steal", Vector2i(int(store.pos[0]), int(store.pos[1])) if store is Dictionary and store.has("pos") else null)   # 0.84: a covenant against theft
	var w := watchers(world, place, thief.pos if thief.pos != null else Vector2i(int(store.pos[0]), int(store.pos[1])), thief.id, null, near)
	var seen: Array = w[0]
	var anger := _anger(defs, items)
	if not seen.is_empty():
		var saw := {}
		for m in seen:
			saw[m.id] = true
			Social.shift(world, m.id, thief.id, -anger)
		for m in Raids.members(world, place):
			if m.alive and m.id != thief.id and not saw.has(m.id):
				Social.shift(world, m.id, thief.id, -anger * HEARD_SHARE)
		_strain(world, defs, thief, place)
		Lazy.l(HOSPITALITY).wronged(world, place)   # 0.88: a head shuts up shop for a while (Hospitality.openness)
		var sd := {"place": place, "items": items, "seen": true}
		sd.merge(extra)
		world.record("theft", [thief.id] + seen.map(func(m): return m.id), sd, true)
		Lazy.l("res://sim/systems/grudges.gd").on_caught(world, defs, thief, seen[0], place)   # 0.50: caught, and remembered
		return
	# Unseen: found out at the day's turn.
	var missing: Dictionary = store.get("missing", {})
	var mi: Dictionary = missing.get("items", {})
	for item in items:
		mi[item] = int(mi.get(item, 0)) + int(items[item])
	store["missing"] = {"items": mi, "by": thief.id, "about": bool(missing.get("about", false)) or not (w[1] as Array).is_empty(), "at": world.time}
	var ud := {"place": place, "items": items, "seen": false}
	ud.merge(extra)
	world.record("theft", [thief.id], ud)


## Friendships (and any bond that breaks on low regard) between the thief and the household
## are tested at once.
static func _strain(world, defs, thief, place: String) -> void:
	for m in Raids.members(world, place):
		for b in Social.bonds_between(world, thief.id, m.id):
			if world.bonds.has(b):
				Social.check_breaks(world, defs, b)


## Once a day (Sim.step's day change): a store found short. Suspicion if the thief was seen
## about the place when it went; otherwise only the loss is known.
static func day(world, defs) -> void:
	for s in world.structures:
		if not s.has("missing"):
			continue
		var missing: Dictionary = s.missing
		s.erase("missing")
		var place := String(world.map.place_at(Vector2i(s.pos[0], s.pos[1])).get("id", ""))
		var thief = world.entities.get(int(missing.get("by", -1)))
		Lazy.l(HOSPITALITY).wronged(world, place)   # 0.88: found short, the head shuts up shop for a while
		var suspected: bool = bool(missing.get("about", false)) and thief != null and thief.alive
		if suspected:
			var by: float = _anger(defs, missing.get("items", {})) * SUSPECT_SHARE
			for m in Raids.members(world, place):
				if m.alive and m.id != thief.id:
					Social.shift(world, m.id, thief.id, -by)
			_strain(world, defs, thief, place)
		world.record("theft_found", [thief.id] if suspected else [], {"place": place, "items": missing.get("items", {}), "suspected": suspected}, true)


# --- 0.88: taking someone else's boat ----------------------------------------------------------------
# (playtest: "If I try to take someone else's longship or other water craft and they see it, they
# should become hostile or at least dislike me very much, maybe dependent on their personality.
# Otherwise at the moment I can just walk into villages and sail off.")
# Whose a boat is lives in Rafts (`holder`, `owner_for`); boarding one that isn't yours is refused
# unless the command says `steal` (Rafts.board), the same guard as `take`. Taken, it is theft by
# these rules, the store's, with the boat's worth for the goods' (`boat_worth`: what goes into
# building it, the labour counted, so a longship costs far more regard than a raft):
#  - seen (one of its keepers awake within SEEN_WITHIN, or a wary one within Repute's watch): each
#    thinks `boat_anger` less of you, the rest of the household half that, bonds tested at once, the
#    grudges of the caught. And each witness acts by their nature (`reaction`): one who is bold and
#    has the nerve for it (Stances.nerve) comes at you ("fights": Combat.engage, and the thief marked
#    `boat_thief` so it is no unprovoked attack); a timid one only thinks the less of you ("dislikes");
#    anyone else shouts it ("shouts": the screen floats it), which brings the household's word round
#    at SHOUT_SHARE of the witness's anger, not HEARD_SHARE.
#  - unseen with one of them about (within ABOUT_WITHIN): suspected at once at SUSPECT_SHARE (a boat
#    is missed at once, not at the day's turn).
#  - unseen and nobody about: nobody knows who.
# Event `boat_taken` {place, type, seen, suspected, fought, shouted, x, y}: Repute's sources make it a
# thief's name (config repute), as `theft` is; the covenant against theft is broken; the village's head
# shuts up shop for a while (Hospitality.wronged).
# Ties and cost: Theft's witnesses and anger, Social, Grudges, Repute's news, Covenant.act, Combat;
# nothing per tick: it runs once, when a boat is taken.

const BOAT_SEEN_MAX := 60.0     # a boat may cost more regard than a store's goods (SEEN_MAX 40)
const BOAT_LABOUR_WORTH := 1.0  # an hour of building, in worth
const SHOUT_SHARE := 0.75      # the rest of the household, of a witness's anger, when one shouts it or comes at you
const THIEF := "boat_thief"     # the thief's ai: {p: whose boat it was, until}: setting on them is no assault


## What a boat is worth, for anger: its building's inputs at their plentiful worth, and its hours.
static func boat_worth(defs, type: String) -> float:
	var b: Dictionary = defs.get_def("structures", type).get("build", {})
	var worth := float(b.get("labour_hours", 0.0)) * BOAT_LABOUR_WORTH
	for i in b.get("inputs", []):
		worth += Trade.base_worth(defs, String(i.item)) * int(i.qty)
	return worth


static func boat_anger(defs, type: String) -> float:
	return minf(BOAT_SEEN_MAX, SEEN_BASE + PER_WORTH * boat_worth(defs, type))


## How a witness answers a boat taken before their eyes: "fights", "shouts" or "dislikes".
static func reaction(world, defs, w) -> String:
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	if Traits.has(defs, w, "timid"):
		return "dislikes"
	if w.id != world.pc and Traits.has(defs, w, "bold") and Lazy.l("res://sim/systems/stances.gd").nerve(w) \
			and w.tier == 1 and w.pos != null and w.combat.is_empty() and not w.in_break and not bool(w.hostile):
		return "fights"
	return "shouts"


## `thief` has taken boat `s` (its dict, already aboard) belonging to `owner` (a home id), whose
## living keepers are `people`. Returns the event's data.
static func boat_taken(world, defs, thief, s: Dictionary, owner: String, people: Array) -> Dictionary:
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	Lazy.l("res://sim/systems/covenant.gd").act(world, defs, thief, "steal", at)   # a covenant against theft
	var place := owner if world.place_ids.has(owner) else ""
	var w := watchers(world, owner, at, thief.id, people)
	var seen: Array = w[0]
	var anger := boat_anger(defs, String(s.type))
	var data := {"place": owner, "type": String(s.type), "seen": not seen.is_empty(), "x": at.x, "y": at.y}
	if not seen.is_empty():
		var fought := []
		var shouted := []
		var saw := {}
		for m in seen:
			saw[m.id] = true
			Social.shift(world, m.id, thief.id, -anger)
			match reaction(world, defs, m):
				"fights":
					fought.append(m)
				"shouts":
					shouted.append(m)
		var share := HEARD_SHARE if shouted.is_empty() and fought.is_empty() else SHOUT_SHARE
		for m in people:
			if m.alive and m.id != thief.id and not saw.has(m.id):
				Social.shift(world, m.id, thief.id, -anger * share)
		for b_m in people:
			for b in Social.bonds_between(world, thief.id, b_m.id):
				if world.bonds.has(b):
					Social.check_breaks(world, defs, b)
		data["fought"] = fought.map(func(m): return int(m.id))
		data["shouted"] = shouted.map(func(m): return int(m.id))
		if not fought.is_empty():
			thief.ai[THIEF] = {"p": owner, "until": world.time + Clock.DAY}
		world.record("boat_taken", [thief.id] + seen.map(func(m): return m.id), data, true)
		Lazy.l("res://sim/systems/grudges.gd").on_caught(world, defs, thief, seen[0], place)
		for m in fought:
			Lazy.l("res://sim/systems/combat.gd").engage(world, defs, m, thief)
	elif not (w[1] as Array).is_empty():
		for m in people:
			if m.alive and m.id != thief.id:
				Social.shift(world, m.id, thief.id, -anger * SUSPECT_SHARE)
		data["suspected"] = true
		world.record("boat_taken", [thief.id], data, true)
	else:
		world.record("boat_taken", [thief.id], data, thief.id == world.pc)
	if place != "":
		Lazy.l(HOSPITALITY).wronged(world, place)
	return data


## Whether `attacker` sets on `target` as one whose boat they were seen taking (Combat: no assault).
static func caught_boat_thief(world, attacker, target) -> bool:
	var t = target.ai.get(THIEF)
	if not t is Dictionary or world.time >= int(t.get("until", 0)):
		return false
	var p := String(t.get("p", ""))
	return p != "" and (Places.home_id(world, attacker) == p or p == "bed:%d" % int(attacker.id))
