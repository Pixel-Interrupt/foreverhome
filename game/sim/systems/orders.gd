extends RefCounted
## Band orders (0.79 "Here Be Dragons"; the designer: a band of villagers taken to trade, raid "or
## whatever" needs good on-the-road orders: "follow me but feed yourselves, and a 'stop for the
## night' button so everyone pitches tents"). One order at a time a band, on any map, at home too:
##
##   - **follow** (Follow me): keep near the leader (the band's own way: Sally.follow_tick).
##   - **feed** (Feed yourselves): follow, but eat and drink from the pack first and forage when the
##     pack runs short (under SHORT_DAYS of food: gathering near the leader until ENOUGH_DAYS).
##     Never from another household's store: `satisfy` is guarded for everyone (0.31), and nothing
##     here takes from a store at all. A raid is the raid's own (Trip lets the raiders go).
##   - **camp** (Make camp here): where the leader stands. Each who carries a tent pitches it about
##     the spot (Tents: the 0.62 command and its 20 minutes); the fire-maker (the first of the rota)
##     lays and builds a campfire (Building: the plan and its hour) unless one stands at hand, and
##     whoever carries firewood feeds it from dusk; with no wood among them the fire-maker chops some
##     (by day). By night one keeps watch by turns of WATCH_HOURS (the rota: an NPC leader and those
##     following, by id), the rest sleep in their tents or by the fire; a watcher who sees a hostile
##     near the camp wakes everyone of it (Rouse.wake: danger, not taken amiss), the leader too.
##   - **break** (Break camp): each strikes their own tent into their pack (Tents, 15 minutes);
##     once none of the band's is left standing the order is Follow me again. Following on (Follow
##     me, Feed yourselves) from a camp strikes the tents first too.
##   - **wait** (Wait here): stay within WAIT_NEAR of the spot, eat from the pack, sleep there.
##   - **free** (Free time until called): their own day (their AI), kept within FREE_REACH of the
##     spot (AI.act, as 0.35 keeps people near home after dark); Follow me calls them back.
##
##   - **board** (Take to the boats; 0.84, the designer: "a band order that sends members to board
##     the boats near the player, and the boarders follow the player's boat"): the boats moored
##     within BOAT_REACH of the leader, nearest first, are shared out among those following who
##     aren't aboard, nearest first (`_assign_boats`: `ai.boat` [boat id, seat, x, y], seat 0 the
##     helm); each walks beside theirs and boards it (Rafts.board), or, a seat in it, waits beside it
##     for its helm and is taken aboard (Rafts.seat). The rest follow on the shore. At the helm, a
##     band member follows the leader's boat over the water (Rafts.convoy_tick): waits for its crew
##     (CREW_WAIT at most) and for the leader to board, then keeps near the leader's boat; steps
##     ashore with its crew once the leader has stepped off. The leader's own boat takes whoever is
##     beside them as it always did (Rafts.band_aboard).
##
##   - **raze** (Raze the village; 1.3, band_raze: the designer, "Raze the village is a band order for
##     raiding bands: every member sets buildings alight one at a time, each a single action; the
##     one-tap raze goes"): only for a band out on a raid, given in or at the edge of a village not the
##     leader's own that hasn't been razed (`o.p`, the place). Each member with a torch goes to the
##     nearest of its buildings that will burn and isn't alight yet, and sets it alight from beside it
##     (Burning.set_alight, the very act the leader does by hand: one building, one torch, at a time);
##     one without a torch follows. When nothing there is left to burn they follow on. A raid draws a
##     torch a head from home for it (TripKit). The village is razed as ever, when its last dwelling
##     burns down.
##
## Whoever is starving under any order forages near the spot rather than starve.
##
## Who gives them: anyone leading a band out (`ai.sally`: a 0.66 sally, a 0.67 trip, a 0.69 defence),
## through the command `order {o}` (parity: `who`). An NPC leader on the road (`npc_choice`): camp at
## nightfall, break at morning, feed when the band runs short and follow again once fed (no draw).
## Wait and free time are the player's: an NPC leader has no errand that leaves the band behind.
##
## Where it runs (nothing new a tick): a follower's minute is Sally.follow_tick's (`follower_minute`,
## from AI.tick, as following already was); an NPC leader's is Trip.act_lead's (`lead_minute`); away
## from the player the hour is Tiers.step's (`hour_away`: pitching, striking, the fire and the watch
## done at once, as tier 2 does its work); tier 3 never has them (Tier3.held: "band"); a skip settles
## them first (`settle_all`: the tents struck into their pitchers' packs). The band ending
## (Sally.end) does the same (`on_end`).
##
## State, whole numbers and words only (no format change: `ai` is free-form): the leader's
## `ai.order` {o, t (since), x, y (the spot), tn [[structure id, x, y]: tents pitched in this camp],
## f [id, x, y] (the camp's fire), fp [x, y] (its plan), w (the last on watch), r (last roused)}.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SALLY := "res://sim/systems/sally.gd"
const TRIP := "res://sim/systems/trip.gd"
const TENTS := "res://sim/systems/tents.gd"
const COMMANDS := "res://sim/core/commands.gd"
const AI := "res://sim/systems/ai.gd"
const COMBAT := "res://sim/systems/combat.gd"
const FIRE := "res://sim/systems/fire.gd"
const BUILDING := "res://sim/systems/building.gd"
const SLEEP := "res://sim/systems/sleep.gd"
const ROUSE := "res://sim/systems/rouse.gd"
const RAIDS := "res://sim/systems/raids.gd"
const TIERS := "res://sim/systems/tiers.gd"
const WORK := "res://sim/systems/work.gd"
const MOVEMENT := "res://sim/systems/movement.gd"
const MARCH := "res://sim/systems/march.gd"   # 0.80: a band's loose marching order

const ORDERS := ["follow", "feed", "camp", "break", "wait", "free", "board", "raze"]   # vocabulary: the screen's order too (0.84: board; 1.3: raze)
const RAZE := "raze"
const BOAT_REACH := 12      # 0.84: tiles from the leader a moored boat is taken from (Take to the boats)
const CREW_WAIT := 30 * 60  # 0.84: a band's helm waits this long at most for its crew to come aboard
const RAFTS := "res://sim/systems/rafts.gd"
const STILL := ["camp", "wait", "free"]   # orders that hold them to a spot

const CAMP_NEAR := 3        # tiles from the spot: tents pitched within this, the camp's ground
const WAIT_NEAR := 3        # tiles: waiting, they keep this near the spot
const FREE_REACH := 24      # tiles: free time keeps them this near the spot (Sally.CALL_REACH: within call)
const FORAGE_REACH := 16    # tiles from the leader (or the spot) they'll go to forage or drink
const EAT_AT := 55.0        # food or water under this: they eat and drink (Trip.follower_minute's)
const STARVING := 40.0      # under any order, this hungry with nothing in the pack: forage
const SHORT_DAYS := 1.0     # feeding themselves: under this much food in the pack, forage...
const ENOUGH_DAYS := 2.0    # ...until this much
const WATCH_HOURS := 2      # a turn on watch
const WATCH_SIGHT := 12     # tiles from the spot a watcher sees a hostile coming
const ROUSE_AGAIN := 30 * 60   # a watcher's shout, not again for this long
const FIRE_LOW := 3.0       # hours of fuel: fed under this from dusk
const SLEEP_UNDER := 95.0   # by night in camp, rest under this: to sleep
const NPC_SHORT := 0.5      # an NPC leader: someone under this many days' food in the pack: Feed yourselves
const NPC_FED := 1.5        # ...and Follow me again once nobody is under this
const FIREWOOD := "chop_firewood"
const NIGHT_WOOD := 4    # pieces of firewood among the band for a night's fire (a log is ~4 h): fewer, the fire-maker chops by day
const TENT_ROOM := 2   # tents' worth of room kept in the pack while theirs stands (gathering in camp)
const NPC_PRESS_ON := ["raid", "defend"]   # an NPC leader's trips that don't stop for the night
const FIRE_KINDS := ["campfire"]   # a camp's fire: one of these at hand, or one built

const FOLLOW := 0   # follower_minute: following as ever (Sally.follow_tick goes on)
const TOOK := 1     # ...the order took the minute
const FREE := 2     # ...their own think (AI.tick goes on to it)

const NONE := {}
const NO_LIST := []


# --- reading it -----------------------------------------------------------------------------------

## The order `leader`'s band is under ({} for none: following, as ever).
static func of(leader) -> Dictionary:
	return leader.ai.get("order", NONE) if leader != null else NONE


## Its word ("follow" when none was given).
static func word(leader) -> String:
	return String(of(leader).get("o", "follow"))


## The leader `e` follows, or null (Sally.leader_of without the band's own checks).
static func leader_for(world, e):
	if e == null or not e.ai.has("follow"):
		return null
	var l = world.entities.get(int(e.ai.follow.get("l", -1)))
	return l if l != null and l.alive and l.ai.has("sally") else null


## Those following `leader` now, in id order (Trip._following's rule, any band kind).
static func following(world, leader) -> Array:
	var out := []
	for id in leader.ai.get("sally", NONE).get("f", NO_LIST):
		var f = world.entities.get(int(id))
		if f != null and f.alive and f.ai.has("follow") and int(f.ai.follow.get("l", -1)) == leader.id:
			out.append(f)
	return out


static func spot(o: Dictionary) -> Vector2i:
	return Vector2i(int(o.get("x", -1)), int(o.get("y", -1)))


## Night for the camp: no daylight.
static func night(world, defs) -> bool:
	return Clock.daylight(world.time, defs.config.calendar) <= 0.0


## Days of food in a pack that can be eaten as it is (Raids.per_day_food a day; raw meat and fish
## want a fire and don't count).
static func pack_days(defs, e) -> float:
	var n := 0.0
	for st in e.inventory:
		n += Places.food_value(defs, String(st.item), "nutrition") * float(st.qty)
	return n / maxf(1.0, Lazy.l(RAIDS).per_day_food(defs))


## A gathering on the road: its food can be eaten as it comes (berries, roots: not raw fish or game).
static func _road_food(defs, pid: String) -> bool:
	for o in defs.get_def("processes", pid).get("outputs", NO_LIST):
		if Places.food_value(defs, String(o.get("item", "")), "nutrition") > 0.0:
			return true
	return false


# --- giving it ------------------------------------------------------------------------------------

## Why `leader` can't give order `k` now ("" if they can).
static func refusal(world, defs, leader, k: String) -> String:
	if not k in ORDERS:
		return "There's no such order."
	var you: bool = leader.id == world.pc
	if not leader.ai.has("sally"):
		return "You aren't leading a band out: set out with one first (Talk → Band)." if you else "%s leads no band out." % leader.name
	if k != RAZE and following(world, leader).is_empty():   # (1.3: raze reaches the band's raiders too: raze_refusal)
		return "Nobody is with you to order." if you else "Nobody is with %s." % leader.name
	var o := of(leader)
	var now := String(o.get("o", "follow"))
	if k == now and k != "camp" and k != "board":
		return "They're doing that already."
	if k == "board":   # 0.84
		if leader.pos == null:
			return "There's no water here."
		if not leader.combat.is_empty():
			return "Not in the middle of a fight."
		if boats_near(world, defs, leader).is_empty():
			return ("There's no boat moored within %d tiles of you for them to take (the one beside you is yours)." % BOAT_REACH) if you else "No boat near."
	if k in STILL and leader.pos == null:
		return "There's nowhere here to stop."
	if k in STILL and not leader.combat.is_empty():
		return "Not in the middle of a fight."
	if k in STILL and Lazy.l("res://sim/systems/rafts.gd").aboard(leader):
		return "Not on a raft: step off onto dry ground first."
	if k == "camp" and (now == "camp" or not _tents(world, o).is_empty()):
		return "You've made camp already: break camp first to move it." if you else "Camped already."
	if k == "break" and now != "camp" and _tents(world, o).is_empty():
		return "There's no camp to break."
	if k == RAZE:
		return raze_refusal(world, defs, leader)
	return ""


## 1.3 (band_raze): the band's people the order to raze reaches: those following, and those of the
## raid let go at the village to go for its stores (Raids: `ai.raid.trip`).
static func hands(world, leader) -> Array:
	var out := following(world, leader)
	var Trip = Lazy.l(TRIP)
	var g = Trip.band_of(world, leader)
	if g == null:
		return out
	for id in Trip.state(g).get("raiders", NO_LIST):
		var r = world.entities.get(int(id))
		if r != null and r.alive and r != leader and r.ai.has("raid") and int(r.ai.raid.get("trip", -1)) == int(g.id) and not r in out:
			out.append(r)
	return out


## 1.3 (band_raze): in Raids.act, a raider of a band whose leader ordered the village razed: their
## part of it first (`_raze`). True while it takes their minute.
static func raider_razes(world, defs, e, raid: Dictionary) -> bool:
	var g = world.entities.get(int(raid.get("trip", -1)))
	var l = Lazy.l(TRIP).leader(world, g) if g != null else null
	if l == null or word(l) != RAZE or String(of(l).get("p", "")) != String(raid.get("place", "")):
		return false
	return _raze(world, defs, e, of(l)) == TOOK


## 1.3 (band_raze): whether `leader`'s band is out on a raid.
static func raiding(world, leader) -> bool:
	var Trip = Lazy.l(TRIP)
	var g = Trip.band_of(world, leader)
	return g != null and String(Trip.state(g).get("k", "")) == "raid"


## 1.3 (band_raze): why `leader` can't order their band to raze the village they stand in ("" if they can).
static func raze_refusal(world, defs, leader) -> String:
	if not raiding(world, leader):
		return "Only a raiding band razes a village."
	if hands(world, leader).is_empty():
		return "Nobody is with you to order." if leader.id == world.pc else "Nobody is with %s." % leader.name
	var Burning = Lazy.l("res://sim/systems/burning.gd")
	var place: String = Burning.place_near(world, leader.pos)
	if place == "" or not world.place_ids.has(place):
		return "There's no village here to raze."
	if place == Places.home_id(world, leader):
		return "That's your own village." if leader.id == world.pc else "That's their own village."
	if Lazy.l("res://sim/systems/salt.gd").struck(world, place):
		return "It was razed already."
	if Burning.to_burn(world, defs, place).is_empty():
		return "Nothing there will burn."
	return ""


## Command `order {o}`: `leader`'s band is under order `k` from now. "" or why not.
static func give(world, defs, leader, k: String) -> String:
	var why := refusal(world, defs, leader, k)
	if why != "":
		return why
	var old := of(leader)
	var o := {"o": k, "t": world.time}
	var at: Vector2i = leader.pos if leader.pos != null else spot(old)
	if k in STILL:
		o["x"] = at.x
		o["y"] = at.y
	else:
		o["x"] = int(old.get("x", at.x))
		o["y"] = int(old.get("y", at.y))
	for key in ["tn", "f", "fp"]:   # the camp's tents and fire are remembered until they're struck
		if old.has(key) and k != "camp":
			o[key] = old[key].duplicate()
	if k == "break":
		o["x"] = int(old.get("x", at.x))
		o["y"] = int(old.get("y", at.y))
	if k == RAZE:   # 1.3: the village to burn
		o["p"] = String(Lazy.l("res://sim/systems/burning.gd").place_near(world, leader.pos))
	leader.ai["order"] = o
	var fs := following(world, leader) if k != RAZE else hands(world, leader)
	for f in fs:
		f.ai.erase("boat")   # 0.84: a boat to take is this order's only
	if k == "board":
		_assign_boats(world, defs, leader, fs)
	if k in ["follow", "feed", "break"] and (String(old.get("o", "")) in STILL or old.has("tn")):
		for f in fs:   # (on the move again: whoever is asleep is woken for it, called, not taken amiss)
			if Lazy.l(ROUSE).asleep(f):
				Lazy.l(ROUSE).wake(world, defs, f, leader, true)
	for f in fs:
		f.ai["next_think"] = 0
		f.ai["idle_until"] = 0
		if f.combat.is_empty() and f.action != null and String(f.action.type) in ["walk", "work"]:
			f.action = null   # (a new order: whatever they were about, they turn to it)
	var who: Array = [leader.id]
	who.append_array(fs.map(func(f): return int(f.id)))
	world.record("band_order", who, {"o": k, "n": fs.size(), "x": int(o.x), "y": int(o.y)})
	if k == "break" and _band_tents(world, defs, leader, o).is_empty():
		_broken(world, leader, o)
	return ""


## The camp struck: Follow me again.
static func _broken(world, leader, o: Dictionary) -> void:
	o["o"] = "follow"
	o["t"] = world.time
	o.erase("tn")
	o.erase("w")
	world.record("camp_broken", [leader.id], {"x": int(o.get("x", -1)), "y": int(o.get("y", -1))})


# --- the camp's things -----------------------------------------------------------------------------

## The tents of this camp still standing ([[id, x, y]...]): pitched by anyone of the band.
static func _tents(world, o: Dictionary) -> Array:
	var out := []
	for t in o.get("tn", NO_LIST):
		var s = world.structure_at(Vector2i(int(t[1]), int(t[2])))
		if s != null and int(s.id) == int(t[0]):
			out.append(s)
	return out


## The standing tents of this camp the band (not the player) pitched: what Break camp strikes.
static func _band_tents(world, defs, leader, o: Dictionary) -> Array:
	return _tents(world, o).filter(func(s): return int(s.get("pitched_by", -1)) != world.pc)


## `e`'s own tent in this camp, or null.
static func _own_tent(world, o: Dictionary, e):
	for s in _tents(world, o):
		if int(s.get("pitched_by", -1)) == e.id:
			return s
	return null


## Tents.tick: a tent pitched. If it is a camp's (its pitcher is of a band camped there, or leads
## it), the camp remembers it.
static func pitched(world, e, s: Dictionary) -> void:
	var leader = e if e.ai.has("sally") else leader_for(world, e)
	if leader == null:
		return
	var o := of(leader)
	if String(o.get("o", "")) != "camp":
		return
	var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	if Lazy.l(COMBAT).dist(at, spot(o)) > CAMP_NEAR + 2:
		return
	if not o.has("tn"):
		o["tn"] = []
	o.tn.append([int(s.id), at.x, at.y])


## The camp's fire, or null: the one remembered, else a fire standing at hand (`f` set to it).
static func fire(world, defs, o: Dictionary):
	var f = o.get("f", NO_LIST)
	if f is Array and f.size() == 3:
		var s = world.structure_at(Vector2i(int(f[1]), int(f[2])))
		if s != null and int(s.id) == int(f[0]):
			return s
		o.erase("f")
	var c := spot(o)
	for r in range(0, CAMP_NEAR + 1):
		for p in _ring(c, r):
			var s = world.structure_at(p)
			if s != null and String(s.type) in FIRE_KINDS:
				o["f"] = [int(s.id), int(s.pos[0]), int(s.pos[1])]
				return s
	return null


## The tiles `r` steps out from `c` (Chebyshev ring), in a fixed order.
static func _ring(c: Vector2i, r: int) -> Array:
	if r == 0:
		return [c]
	var out := []
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if maxi(absi(dx), absi(dy)) == r:
				out.append(c + Vector2i(dx, dy))
	return out


## Where the camp's fire goes: the first open tile one step from the spot.
static func _fire_spot(world, defs, o: Dictionary) -> Vector2i:
	var fp = o.get("fp", NO_LIST)
	if fp is Array and fp.size() == 2:
		return Vector2i(int(fp[0]), int(fp[1]))
	var Building = Lazy.l(BUILDING)
	for r in [1, 2]:
		for p in _ring(spot(o), r):
			if Building.placement_problem(world, defs, "campfire", p) == "":
				return p
	return Vector2i(-1, -1)


## Where `e` pitches: the camp's open ground about the spot, starting at their place in the rota
## (so the band spreads out rather than all making for one tile).
static func _pitch_spot(world, defs, o: Dictionary, e, rota: Array) -> Vector2i:
	var c := spot(o)
	var cands := []
	var fire_at := _fire_spot(world, defs, o)
	for r in range(1, CAMP_NEAR + 1):
		for p in _ring(c, r):
			if p != fire_at:
				cands.append(p)
	if cands.is_empty():
		return Vector2i(-1, -1)
	var i := maxi(0, rota.find(e))
	var Tents = Lazy.l(TENTS)
	for k in cands.size():
		var p: Vector2i = cands[(i * 3 + k) % cands.size()]
		if p == e.pos or not _stood_on(world, p, e):
			if Tents.ground_refusal(world, defs, p) == "":
				return p
	return Vector2i(-1, -1)


static func _stood_on(world, p: Vector2i, but) -> bool:
	for o in world.bubble():
		if o != but and o.kind == "person" and o.alive and o.pos == p:
			return true
	return false


## The watch's rota: an NPC leader and those following (grown, alive), by id.
static func rota(world, defs, leader) -> Array:
	var out := []
	if leader.id != world.pc and leader.alive:
		out.append(leader)
	out.append_array(following(world, leader))
	out.sort_custom(func(a, b): return a.id < b.id)
	return out


## Who is on watch now (by night, in camp), or null.
static func watcher(world, defs, leader, o: Dictionary, the_rota := []):
	if String(o.get("o", "")) != "camp" or not night(world, defs):
		return null
	var r: Array = the_rota if not the_rota.is_empty() else rota(world, defs, leader)
	if r.is_empty():
		return null
	var turn: int = maxi(0, world.time - int(o.get("t", world.time))) / (WATCH_HOURS * Clock.HOUR)
	return r[turn % r.size()]


static func _carries_fuel(defs, e) -> bool:
	return Lazy.l(AI)._fuel_count(defs, e.inventory) > 0


## Enough fuel among `people` for a night's fire (NIGHT_WOOD pieces).
static func _fuel_among(defs, people: Array) -> bool:
	var n := 0
	for p in people:
		n += Lazy.l(AI)._fuel_count(defs, p.inventory)
	return n >= NIGHT_WOOD


# --- a follower's minute (the bubble) -------------------------------------------------------------

## Sally.follow_tick, before following: what the order has `e` do this minute. FOLLOW (follow as
## ever), TOOK, or FREE (their own think).
static func follower_minute(world, defs, e, leader) -> int:
	var o := of(leader)
	if o.is_empty():
		return FOLLOW
	var k := String(o.get("o", "follow"))
	if k == "follow" and not o.has("tn"):
		return FOLLOW
	var C = Lazy.l(COMBAT)
	if not leader.combat.is_empty() and leader.pos != null and C.dist(e.pos, leader.pos) <= Lazy.l(SALLY).CALL_REACH:
		return FOLLOW   # (the leader in a fight: the band comes to it, whatever the order)
	return member_minute(world, defs, e, leader, o)


## The order's minute for `e` (a follower, or an NPC leader as one of the camp).
static func member_minute(world, defs, e, leader, o: Dictionary) -> int:
	var k := String(o.get("o", "follow"))
	match k:
		"follow", "feed":
			if o.has("tn"):
				var r := _strike_own(world, defs, e, leader, o)
				if r != FOLLOW:
					return r
				_prune(world, defs, leader, o)
			if k == "follow":
				return FOLLOW
			return _feed(world, defs, e, leader)
		"camp":
			return _camp(world, defs, e, leader, o)
		"break":
			return _break(world, defs, e, leader, o)
		"wait":
			return _wait(world, defs, e, leader, o)
		"free":
			return FREE
		"board":
			return _board(world, defs, e, leader, o)
		"raze":
			return _raze(world, defs, e, o)
	return FOLLOW


## 1.3 (band_raze): to the nearest building of the village that will burn and isn't alight, and set it
## alight from beside it; FOLLOW without a torch, or once nothing there is left to burn.
static func _raze(world, defs, e, o: Dictionary) -> int:
	var place := String(o.get("p", ""))
	var Burning = Lazy.l("res://sim/systems/burning.gd")
	if place == "" or e.pos == null or not Burning.has_torch(world, defs, e) or Lazy.l("res://sim/systems/salt.gd").struck(world, place):
		return FOLLOW
	var best = null
	var bd := 1 << 30
	for s in Burning.to_burn(world, defs, place):
		var d: int = Burning._dist(Burning._rect(defs, s), e.pos)
		if d < bd:
			bd = d
			best = s
	if best == null:
		return FOLLOW
	e.ai["goal"] = RAZE
	if Lazy.l(FIRE).touches(defs, best, e.pos):
		Burning.set_alight(world, defs, e, int(best.id))
		e.action = null
		return TOOK
	var to: Vector2i = Lazy.l(AI)._beside(world, defs, best, e.pos)
	_go(world, defs, e, to)
	return TOOK


# --- 0.84: take to the boats ----------------------------------------------------------------------

## The boats moored within BOAT_REACH of the leader that nobody stands on, nearest first (then by
## id); the one beside a leader still ashore is left for them (the boat the rest follow).
static func boats_near(world, defs, leader) -> Array:
	var out := []
	if leader.pos == null:
		return out
	var Rafts = Lazy.l(RAFTS)
	var C = Lazy.l(COMBAT)
	var theirs = null
	if not Rafts.aboard(leader):
		var by: Array = Rafts.beside(world, defs, leader)
		theirs = by[0] if not by.is_empty() else null
	for s in world.structures:
		if not Rafts.is_raft(defs, s) or s == theirs:
			continue
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if C.dist(p, leader.pos) > BOAT_REACH or _stood_on(world, p, null):
			continue
		if Rafts.owner_for(world, defs, s, leader) != "":
			continue   # 0.88: someone else's boat is not the band's to take (Theft.boat_taken)
		out.append(s)
	out.sort_custom(func(a, b):
		var da: int = C.dist(Vector2i(int(a.pos[0]), int(a.pos[1])), leader.pos)
		var db: int = C.dist(Vector2i(int(b.pos[0]), int(b.pos[1])), leader.pos)
		return da < db if da != db else int(a.id) < int(b.id))
	return out


## Seats in the boats near the leader shared out among `fs` not aboard (nearest the leader first,
## then by id): each boat's seats in turn, the first its helm. `ai.boat` [boat id, seat, x, y].
static func _assign_boats(world, defs, leader, fs: Array) -> void:
	var Rafts = Lazy.l(RAFTS)
	var C = Lazy.l(COMBAT)
	var them := fs.filter(func(f): return f.pos != null and f.tier == 1 and not Rafts.aboard(f))
	them.sort_custom(func(a, b):
		var da: int = C.dist(a.pos, leader.pos)
		var db: int = C.dist(b.pos, leader.pos)
		return da < db if da != db else a.id < b.id)
	var i := 0
	for s in boats_near(world, defs, leader):
		for seat in Rafts.capacity(defs, s):
			if i >= them.size():
				return
			them[i].ai["boat"] = [int(s.id), seat, int(s.pos[0]), int(s.pos[1])]
			i += 1


## Take to the boats, for one following: to their boat and aboard, or follow on the shore.
static func _board(world, defs, e, leader, o: Dictionary) -> int:
	var a = e.ai.get("boat")
	if not (a is Array) or a.size() < 4 or e.pos == null:
		return FOLLOW
	var Rafts = Lazy.l(RAFTS)
	var C = Lazy.l(COMBAT)
	var sid := int(a[0])
	var at := Vector2i(int(a[2]), int(a[3]))
	var s = world.structure_at(at)
	if s != null and int(s.id) == sid:   # moored still
		if int(a[1]) > 0 and not _helm_coming(world, leader, sid, e):
			a[1] = 0   # (whoever was to take the helm isn't coming: this one does)
		if C.dist(e.pos, at) > 1:
			return _near(world, defs, e, at, 1)
		if int(a[1]) == 0:
			e.ai.erase("boat")
			if Rafts.board(world, defs, e, sid, false, leader) != "":   # (0.88: whose it is as the leader sees it)
				return FOLLOW
			e.ai["next_think"] = 0
			return TOOK
		return _idle(e, "board")
	# ridden: by one of the band? then aboard beside its helm
	var h = null
	for f in following(world, leader):
		if Rafts.at_helm(f) and int(f.ai.raft.get("id", -1)) == sid:
			h = f
	if h == null or h.pos == null or C.dist(h.pos, e.pos) > BOAT_REACH * 2:
		e.ai.erase("boat")
		return FOLLOW
	if C.dist(h.pos, e.pos) <= 1:
		e.ai.erase("boat")
		return TOOK if Rafts.seat(world, defs, h, e, false) == "" else FOLLOW
	return _near(world, defs, e, h.pos, 1)


## Whether another of the band is to take the helm of boat `sid` (seat 0), alive and coming.
static func _helm_coming(world, leader, sid: int, but) -> bool:
	for f in following(world, leader):
		if f != but and f.ai.get("boat") is Array and int(f.ai.boat[0]) == sid and int(f.ai.boat[1]) == 0 and not Lazy.l(RAFTS).aboard(f):
			return true
	return false


## Rafts.convoy_tick: whether any of the band is still on the way to the boat `sid` for a seat in it.
static func crew_coming(world, leader, sid: int) -> bool:
	for f in following(world, leader):
		if f.ai.get("boat") is Array and int(f.ai.boat[0]) == sid and int(f.ai.boat[1]) > 0 and not Lazy.l(RAFTS).aboard(f):
			return true
	return false


## 0.80: one of a band sent to help, following `head` (Defend: Follow me), under `head`'s band order:
## Make camp, Wait here and Free time keep them by the spot (they wait there, fed from their packs and
## asleep there by night: the camp's tents and watch are the band's own); Feed yourselves has them eat and
## gather near; anything else, or the head in a fight, they follow (FOLLOW).
static func heed(world, defs, e, head) -> int:
	var o := of(head)
	if o.is_empty() or e.pos == null or head.pos == null:
		return FOLLOW
	if not head.combat.is_empty() and Lazy.l(COMBAT).dist(e.pos, head.pos) <= Lazy.l(SALLY).CALL_REACH:
		return FOLLOW
	match String(o.get("o", "follow")):
		"camp", "wait", "free":
			if spot(o).x >= 0:
				return _wait(world, defs, e, head, o)
		"feed":
			return _feed(world, defs, e, head)
	return FOLLOW


## Eat and drink what's at hand (`forage`: and go for food or water within reach of `around` when
## there is none). TOOK when it took the minute, else -1.
static func _eat(world, defs, e, around: Vector2i, forage: bool) -> int:
	var Commands = Lazy.l(COMMANDS)
	for need in ["water", "food"]:
		if not e.needs.has(need) or float(e.needs[need]) >= EAT_AT:
			continue
		if Commands.apply(world, defs, {"type": "satisfy", "need": need, "who": e.id, "ai": true}) == "":
			return TOOK
		if need == "water":
			var w: Vector2i = Lazy.l(AI).nearest_drink_spot(world, defs, e.pos)
			if w.x >= 0 and Lazy.l(COMBAT).dist(w, around) <= FORAGE_REACH and w != e.pos:
				_go(world, defs, e, w)
				e.ai["goal"] = "satisfy"
				return TOOK
		elif forage or float(e.needs[need]) < STARVING:
			if _forage(world, defs, e, around):
				return TOOK
	return -1


## A round of gathering food where they stand, or a walk to the nearest food within FORAGE_REACH of
## `around` (the richest first, as AI.food_processes lists them). False when there's none.
static func _forage(world, defs, e, around: Vector2i) -> bool:
	if e.action != null and String(e.action.type) == "work" and String(e.ai.get("goal", "")) == "forage":
		return true
	if not _room_kept(world, defs, e):
		return false
	var AIs = Lazy.l(AI)
	var Work = Lazy.l(WORK)
	var cal: Dictionary = defs.config.calendar
	var C = Lazy.l(COMBAT)
	var best := Vector2i(-1, -1)
	for pid in AIs.food_processes(world, defs, e):
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", NONE)
		if not req.has("terrain_tag") or not _road_food(defs, pid):
			continue
		if req.has("season") and not Clock.season(world.time, cal) in req.season:
			continue
		if Work.pack_full(defs, e, d):
			continue   # 0.83.2: a round that won't fit the pack: no walk to where it grows (_chop's loop)
		if Work.check(world, defs, e, pid).why == "":
			if Lazy.l(COMMANDS).apply(world, defs, {"type": "work", "process": pid, "repeat": true, "who": e.id, "ai": true}) == "":
				e.ai["goal"] = "forage"
				return true
		if best.x < 0:
			var p: Vector2i = AIs._nearest_tag_spot(world, defs, e.pos, String(req.terrain_tag), pid)
			if p.x >= 0 and C.dist(p, around) <= FORAGE_REACH:
				best = p
	if best.x >= 0 and best != e.pos:
		_go(world, defs, e, best)
		e.ai["goal"] = "forage"
		return true
	return false


static func _go(world, defs, e, to: Vector2i) -> void:
	if e.action != null and String(e.action.type) == "walk" and not e.action.get("path", NO_LIST).is_empty() \
			and Lazy.l("res://sim/systems/roads.gd").dest(e.action) == to:
		return
	if Lazy.l(COMMANDS).apply(world, defs, {"type": "walk_to", "x": to.x, "y": to.y, "who": e.id, "ai": true}) != "":
		e.action = null


## To beside `at` (or there when nothing beside is free): TOOK; already within `near`: -1.
static func _near(world, defs, e, at: Vector2i, near: int) -> int:
	if Lazy.l(COMBAT).dist(e.pos, at) <= near:
		return -1
	var to: Vector2i = Places.free_beside(world, Rect2i(at, Vector2i.ONE), e.pos)
	_go(world, defs, e, to if to.x >= 0 else at)
	return TOOK


static func _idle(e, goal: String) -> int:
	if e.action != null and String(e.action.type) == "walk":
		e.action = null
	e.ai["goal"] = goal
	return TOOK


## Feed yourselves: eat and drink, and forage when the pack runs short, near the leader.
static func _feed(world, defs, e, leader) -> int:
	var r := _eat(world, defs, e, leader.pos, true)
	if r != -1:
		return r
	var days := pack_days(defs, e)
	var at_it: bool = e.action != null and String(e.action.type) == "work" and String(e.ai.get("goal", "")) == "forage"
	if Lazy.l(COMBAT).dist(e.pos, leader.pos) > FORAGE_REACH:
		if at_it:
			e.action = null
		return FOLLOW   # (the leader has gone on: after them)
	if days < SHORT_DAYS or (at_it and days < ENOUGH_DAYS):
		if _forage(world, defs, e, leader.pos):
			return TOOK
	elif at_it:
		e.action = null   # (enough in the pack: on with the leader)
	return FOLLOW


## Their own tent of this camp struck before going on (Break camp, and following on from a camp).
static func _strike_own(world, defs, e, leader, o: Dictionary) -> int:
	if e.id == world.pc:
		return FOLLOW
	if e.action != null and String(e.action.type) == "pitch":
		return TOOK
	var t = _own_tent(world, o, e)
	if t == null:
		return FOLLOW
	var at := Vector2i(int(t.pos[0]), int(t.pos[1]))
	if Lazy.l(COMBAT).dist(e.pos, at) <= Lazy.l(TENTS).REACH:
		e.ai["goal"] = "strike_camp"
		if Lazy.l(COMMANDS).apply(world, defs, {"type": "strike", "structure": int(t.id), "who": e.id, "ai": true}) == "":
			return TOOK
		if _strike_now(world, defs, e, t, true):
			return TOOK   # (someone of the band only standing in its door steps aside: down at once)
		_forget(o, t)
		return FOLLOW   # (can't: a full pack, someone asleep in it; it stays standing, theirs to fetch)
	_go(world, defs, e, at if world.map.walkable(at) else Places.free_beside(world, Rect2i(at, Vector2i.ONE), e.pos))
	e.ai["goal"] = "strike_camp"
	return TOOK


## Break camp: their own tent struck, then follow; the order is Follow me once none of the band's stand.
static func _break(world, defs, e, leader, o: Dictionary) -> int:
	var r := _strike_own(world, defs, e, leader, o)
	if r != FOLLOW:
		return r
	if String(o.get("o", "")) == "break" and _band_tents(world, defs, leader, o).is_empty() and not _striking(world, leader):
		_broken(world, leader, o)
	return FOLLOW


## Following on from a camp: once none of the band's tents stand, the camp is forgotten.
static func _prune(world, defs, leader, o: Dictionary) -> void:
	if _band_tents(world, defs, leader, o).is_empty() and not _striking(world, leader):
		for key in ["tn", "f", "fp", "w"]:
			o.erase(key)


static func _striking(world, leader) -> bool:
	for f in [leader] + following(world, leader):
		if f.action != null and String(f.action.type) == "pitch" and f.action.has("strike"):
			return true
	return false


## Wait here: within WAIT_NEAR of the spot, fed from the pack, asleep there at night. 0.80: each at their
## own place about the spot, as the band marches (systems/march.gd), not all on the tile beside it.
static func _wait(world, defs, e, leader, o: Dictionary) -> int:
	var at := spot(o)
	var r := _eat(world, defs, e, at, false)
	if r != -1:
		return r
	var M = Lazy.l(MARCH)
	var mine: Vector2i = M.slot(world, defs, leader, e, [], at) if at.x >= 0 else Vector2i(-1, -1)
	if mine.x >= 0 and e.pos != mine and Lazy.l(COMBAT).dist(mine, at) <= WAIT_NEAR + 2:
		if M.walk(world, defs, e, leader, [], at):
			e.ai["goal"] = "wait"
			return TOOK
	r = _near(world, defs, e, at, WAIT_NEAR)
	if r != -1:
		e.ai["goal"] = "wait"
		return r
	if _tired(world, defs, e):
		if night(world, defs) and to_camp_bed(world, defs, e, leader, at) == TOOK:
			e.ai["goal"] = "wait"
			return TOOK   # 0.83.2: a free bed about the spot
		if Lazy.l(COMMANDS).apply(world, defs, {"type": "sleep", "who": e.id, "ai": true}) == "":
			return TOOK
	return _idle(e, "wait")


static func _tired(world, defs, e) -> bool:
	var rest := float(e.needs.get("rest", 100.0))
	return rest < 40.0 or (night(world, defs) and rest < 85.0)


## Make camp here: a tent, the fire, then the night (the watch by turns, the rest asleep) or the day
## about the camp.
static func _camp(world, defs, e, leader, o: Dictionary) -> int:
	var at := spot(o)
	var C = Lazy.l(COMBAT)
	var r := _eat(world, defs, e, at, false)
	if r != -1:
		return r
	if e.action != null and String(e.action.type) in ["pitch", "build"]:
		return TOOK
	var the_rota := rota(world, defs, leader)
	var dark := night(world, defs)
	var on_watch = watcher(world, defs, leader, o, the_rota)
	# a tent, while they carry one and theirs isn't up
	var Tents = Lazy.l(TENTS)
	if e.id != world.pc and _own_tent(world, o, e) == null and not Tents.carried(defs, e).is_empty() and not (dark and on_watch == e):
		var p := _pitch_spot(world, defs, o, e, the_rota)
		if p.x >= 0:
			if e.pos == p:
				if Lazy.l(COMMANDS).apply(world, defs, {"type": "pitch", "who": e.id, "ai": true}) == "":
					e.ai["goal"] = "camp"
					return TOOK
			else:
				_go(world, defs, e, p)
				e.ai["goal"] = "camp"
				return TOOK
	# the fire
	var f = fire(world, defs, o)
	var maker = the_rota[0] if not the_rota.is_empty() else null
	if f == null and maker == e:
		return _make_fire(world, defs, e, o)
	if f != null and Lazy.l(FIRE).hours_left(defs, f) < FIRE_LOW:
		if (dark or Clock.hour(world.time) >= 17) and _carries_fuel(defs, e):
			var beside: Vector2i = Places.beside(world, defs, f, e.pos)
			if Lazy.l(FIRE).touches(defs, f, e.pos):
				Lazy.l(COMMANDS).apply(world, defs, {"type": "feed_fire", "fire": int(f.id), "qty": 1, "who": e.id, "ai": true})
				e.ai["goal"] = "camp"
				return TOOK
			if beside.x >= 0:
				_go(world, defs, e, beside)
				e.ai["goal"] = "camp"
				return TOOK
	if f != null and maker == e and not dark and not _fuel_among(defs, the_rota) and _chop(world, defs, e, at):
		return TOOK   # (not wood enough among them for the night: the fire-maker fetches some by day)
	if dark:
		if on_watch == e:
			o["w"] = e.id
			_look_out(world, defs, e, leader, o, the_rota)
			var post: Vector2i = at
			if f != null:
				post = Vector2i(int(f.pos[0]), int(f.pos[1]))
			r = _near(world, defs, e, post, 1)
			e.ai["goal"] = "camp_watch"
			return TOOK if r == TOOK else _idle(e, "camp_watch")
		if int(o.get("w", -1)) == e.id and on_watch != null and on_watch != e:   # a turn done: the next woken for theirs
			if Lazy.l(ROUSE).asleep(on_watch):
				Lazy.l(ROUSE).wake(world, defs, on_watch, e, true)
			o["w"] = on_watch.id
		if float(e.needs.get("rest", 100.0)) < SLEEP_UNDER:
			return _bed_down(world, defs, e, o, f)
		return _idle(e, "camp")
	r = _near(world, defs, e, at, CAMP_NEAR + 1)
	if r != -1:
		e.ai["goal"] = "camp"
		return r
	if float(e.needs.get("rest", 100.0)) < 40.0:
		return _bed_down(world, defs, e, o, f)
	return _idle(e, "camp")


## To their tent (or beside the fire) and asleep.
static func _bed_down(world, defs, e, o: Dictionary, f) -> int:
	var t = _own_tent(world, o, e)
	var bed := Vector2i(-1, -1)
	if t != null:
		bed = Vector2i(int(t.pos[0]), int(t.pos[1]))
	elif to_camp_bed(world, defs, e, band_leader(world, e), spot(o)) == TOOK:
		e.ai["goal"] = "camp"
		return TOOK   # 0.83.2: a free bed of the camp's
	elif f != null:
		bed = Places.beside(world, defs, f, e.pos)
		if Lazy.l(FIRE).touches(defs, f, e.pos) and world.structure_at(e.pos) == null:
			bed = e.pos
	if bed.x >= 0 and e.pos != bed:
		_go(world, defs, e, bed)
		e.ai["goal"] = "camp"
		return TOOK
	if Lazy.l(COMMANDS).apply(world, defs, {"type": "sleep", "who": e.id, "ai": true}) == "":
		return TOOK
	return _idle(e, "camp")


# --- 0.83.2: the camp's beds -----------------------------------------------------------------------
#
# The designer (day 420, a trip camped on free time: Brida asleep on the bare ground beside the
# player's lean-to): "While we're in a band camping people should just take whatever beds are
# available." One of a band out (and the player) sleeps in any free bed about the camp: the tents
# the band pitched, the leader's left for the leader (and the player's for the player, who goes to
# bed when they please), and shelters that are nobody's home (a lean-to put up on the way: Doors'
# "nobody"). Never a household's: a village's hut is still asked for (Talk → Could I stay the night?).
# The bed is a night's claim, `ai.camp_bed` [x, y, until noon] (whole numbers: no format bump), not
# their home bed: `bed` and home bonds are untouched. Doors opens a claimed bed, and a tent of the
# band, to them (`Doors.door` → `band_door`). Nearest first, then by id; a bed is free while fewer
# sleep or have claimed it than it holds (a tent one, a lean-to its capacity). Warmth and comfort
# are the roof's, as for anyone sleeping under it (Needs reads the structure where they lie).

const CAMP_BEDS := 6   # tiles about the camp's spot (or the leader) a bed is looked for

## The band `e` is out with: its leader (themselves when they lead), or null.
static func band_leader(world, e):
	if e == null:
		return null
	if e.ai.has("sally"):
		return e
	return leader_for(world, e)


## 0.83.2: the living of `e`'s band out (its leader and those following it) within `near` tiles of
## `e` (as the king walks), but `e`: whose packs `e` eats from (Commands._satisfy) and the player may
## take from and store into (Pack sheet). Never hostile, never asleep-in-a-fight oddities: tier 1 or 2
## alike (an hour's eating away reads the same packs).
static func band_mates(world, e, near: int) -> Array:
	var leader = band_leader(world, e)
	if leader == null or e.pos == null:
		return NO_LIST
	var out := []
	for m in [leader] + following(world, leader):
		if m != e and m.alive and m.pos != null and not m.hostile and Lazy.l(COMBAT).dist(m.pos, e.pos) <= near:
			out.append(m)
	return out


## Whether `s` is a tent pitched by one of `leader`'s band (or the leader).
static func _band_tent(world, s, leader) -> bool:
	var p = world.entities.get(int(s.get("pitched_by", -1)))
	if p == null or not p.alive or leader == null:
		return false
	return p == leader or leader_for(world, p) == leader


## Doors.door: a dwelling opened to `e` by their band ("" when it isn't): the bed they have claimed
## for tonight, or a tent of their band while it is out.
static func band_door(world, defs, s: Dictionary, e) -> bool:
	var cb = e.ai.get("camp_bed")
	if cb is Array and cb.size() >= 3 and world.time < int(cb[2]) and Lazy.l("res://sim/systems/doors.gd").rect(defs, s).has_point(Vector2i(int(cb[0]), int(cb[1]))):
		return true
	if not (e.ai.has("follow") or e.ai.has("sally")) or not Lazy.l(TENTS).is_tent(defs, s):
		return false
	return _band_tent(world, s, band_leader(world, e))


## A free bed about `around` for `e` of `leader`'s band tonight: the tile to lie on, claimed
## (`ai.camp_bed`), or (-1, -1). Their own tent first; a claim of theirs that still holds is kept.
static func camp_bed(world, defs, e, leader, around: Vector2i) -> Vector2i:
	if e.pos == null or around.x < 0:
		return Vector2i(-1, -1)
	var Doors = Lazy.l("res://sim/systems/doors.gd")
	var Tents = Lazy.l(TENTS)
	var cands := {}
	for dy in range(-CAMP_BEDS, CAMP_BEDS + 1):
		for dx in range(-CAMP_BEDS, CAMP_BEDS + 1):
			var s = world.dwelling_at(around + Vector2i(dx, dy))
			if s != null and not cands.has(int(s.id)):
				cands[int(s.id)] = s
	if cands.is_empty():
		e.ai.erase("camp_bed")
		return Vector2i(-1, -1)
	# who lies or has a claim where: the others asleep about here, and tonight's claims
	var used := {}
	for o in world.living_people():
		if o == e or o.pos == null or o.kind != "person":
			continue
		var cb = o.ai.get("camp_bed")
		if cb is Array and cb.size() >= 3 and world.time < int(cb[2]):
			used[Vector2i(int(cb[0]), int(cb[1]))] = o.id
		elif o.action != null and String(o.action.type) == "sleep" and Lazy.l(COMBAT).dist(o.pos, around) <= CAMP_BEDS + 2:
			used[o.pos] = o.id
		if o.bed != null:
			used[o.bed] = o.id
	var best = null
	var best_tile := Vector2i(-1, -1)
	var best_d := 1 << 30
	var mine = e.ai.get("camp_bed")
	for sid in cands:
		var s: Dictionary = cands[sid]
		var tent: bool = Tents.is_tent(defs, s)
		var by := int(s.get("pitched_by", -1))
		if tent:
			if by != e.id:
				if (leader != null and by == leader.id) or by == world.pc:
					continue   # (the leader's own, and the player's, kept for them)
				var p = world.entities.get(by)
				if p != null and p.alive and not _band_tent(world, s, leader):
					continue   # (someone else's tent: not the band's)
		elif Doors.household(world, defs, s) != "":
			continue   # (a household's: asked for, never taken)
		var cap := 1 if tent else int(defs.get_def("structures", String(s.type)).get("capacity", 0))
		var r: Rect2i = Doors.rect(defs, s)
		var n := 0
		var tile := Vector2i(-1, -1)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var q := Vector2i(x, y)
				if used.has(q):
					n += 1
				elif tile.x < 0 and world.map.walkable(q):
					tile = q
		if tile.x < 0 or n >= cap:
			continue
		if mine is Array and mine.size() >= 3 and r.has_point(Vector2i(int(mine[0]), int(mine[1]))) and not used.has(Vector2i(int(mine[0]), int(mine[1]))):
			tile = Vector2i(int(mine[0]), int(mine[1]))
		var d: int = 0 if (tent and by == e.id) else 1 + Lazy.l(COMBAT).dist(e.pos, tile)
		if d < best_d or (d == best_d and int(s.id) < int(best.id)):
			best = s
			best_d = d
			best_tile = tile
	if best == null:
		e.ai.erase("camp_bed")
		return Vector2i(-1, -1)
	e.ai["camp_bed"] = [best_tile.x, best_tile.y, Lazy.l("res://sim/systems/doors.gd").stay_until(world.time)]
	return best_tile


## To a free bed of the camp (camp_bed) and asleep there: TOOK, or -1 with none to be had.
static func to_camp_bed(world, defs, e, leader, around: Vector2i) -> int:
	var b := camp_bed(world, defs, e, leader, around)
	if b.x < 0:
		return -1
	if e.pos != b:
		_go(world, defs, e, b)
		return TOOK
	if Lazy.l(COMMANDS).apply(world, defs, {"type": "sleep", "who": e.id, "ai": true}) == "":
		return TOOK
	e.ai.erase("camp_bed")
	return -1


## The fire-maker: the campfire laid where it goes, then built (an hour's work).
static func _make_fire(world, defs, e, o: Dictionary) -> int:
	var Building = Lazy.l(BUILDING)
	var p := _fire_spot(world, defs, o)
	if p.x < 0:
		return _idle(e, "camp")
	var plan = Building.plan_at(world, defs, p)
	if plan == null or String(plan.type) != "campfire":
		if Lazy.l(COMMANDS).apply(world, defs, {"type": "place_plan", "structure": "campfire", "x": p.x, "y": p.y, "who": e.id, "ai": true}) != "":
			return _idle(e, "camp")
		o["fp"] = [p.x, p.y]
		plan = Building.plan_at(world, defs, p)
		if plan == null:
			return _idle(e, "camp")
	e.ai["goal"] = "camp"
	if Building.beside_plan(defs, plan, e):
		if Lazy.l(COMMANDS).apply(world, defs, {"type": "build", "plan": int(plan.id), "who": e.id, "ai": true}) == "":
			return TOOK
		return _idle(e, "camp")
	var to: Vector2i = Places.free_beside(world, Rect2i(p, Vector2i.ONE), e.pos)
	_go(world, defs, e, to if to.x >= 0 else p)
	return TOOK


## Room in `e`'s pack for their tent and a round's gathering besides (TENT_ROOM tents' worth),
## while their tent stands in camp: gathering never leaves them unable to strike it.
static func _room_kept(world, defs, e) -> bool:
	var leader = e if e.ai.has("sally") else leader_for(world, e)
	if leader == null:
		return true
	var t = _own_tent(world, of(leader), e)
	if t == null:
		return true
	var item := String(defs.get_def("structures", String(t.type)).tent.item)
	return Inventory.room_for(defs, e, item) >= TENT_ROOM


## A round of firewood from the woods near the camp (by day). 0.83.2 (the designer's day-419 save:
## Brida, the camp's fire-maker with 970 barley in her pack for the trade, walked to the wood at the
## edge of Lindenthorpe, couldn't chop there for the full pack, walked back to the camp, and round
## again every four minutes, in and out of the village all afternoon): a pack that can't take a round
## goes for no wood at all (Work.check names the source before the pack, so it was only refused there).
static func _chop(world, defs, e, at: Vector2i) -> bool:
	if not defs.has("processes", FIREWOOD) or not _room_kept(world, defs, e):
		return false
	if (e.action == null or String(e.action.type) != "work") and Lazy.l(WORK).pack_full(defs, e, defs.get_def("processes", FIREWOOD)):
		return false
	if e.action != null and String(e.action.type) == "work":
		return true
	if Lazy.l(WORK).check(world, defs, e, FIREWOOD).why == "":
		if Lazy.l(COMMANDS).apply(world, defs, {"type": "work", "process": FIREWOOD, "repeat": false, "who": e.id, "ai": true}) == "":
			e.ai["goal"] = "camp"
			return true
	var tag := String(defs.get_def("processes", FIREWOOD).get("requires", NONE).get("terrain_tag", "forest"))
	var p: Vector2i = Lazy.l(AI)._nearest_tag_spot(world, defs, e.pos, tag, FIREWOOD)
	if p.x >= 0 and p != e.pos and Lazy.l(COMBAT).dist(p, at) <= FORAGE_REACH:
		_go(world, defs, e, p)
		e.ai["goal"] = "camp"
		return true
	return false


## AI.tick_begin: `e`, one of a camp, in a fight by night: they shout, and the camp is woken.
static func alarm(world, defs, e) -> void:
	var leader = leader_for(world, e)
	if leader == null:
		return
	var o := of(leader)
	if String(o.get("o", "")) != "camp" or not night(world, defs) or Lazy.l(ROUSE).asleep(e) or e.pos == null:
		return
	var foe = null
	var C = Lazy.l(COMBAT)
	for h in world.hostiles():
		if h.alive and h.pos != null and h.tier == 1 and C.dist(h.pos, e.pos) <= WATCH_SIGHT:
			foe = h
			break
	if foe != null:
		_look_out(world, defs, e, leader, o, rota(world, defs, leader), foe)


## The watcher's look-out: a hostile near the camp, and everyone of it is woken (`seen`: already
## known, as when they're set upon).
static func _look_out(world, defs, e, leader, o: Dictionary, the_rota: Array, seen = null) -> void:
	if world.time - int(o.get("r", -ROUSE_AGAIN)) < ROUSE_AGAIN:
		return
	var at := spot(o)
	var C = Lazy.l(COMBAT)
	if seen == null:
		for h in world.hostiles():
			if h.alive and h.pos != null and h.tier == 1 and C.dist(h.pos, at) <= WATCH_SIGHT:
				seen = h
				break
	if seen == null:
		return
	o["r"] = world.time
	var woke := []
	var Rouse = Lazy.l(ROUSE)
	for m in [leader] + the_rota:
		if m != e and m.pos != null and C.dist(m.pos, at) <= CAMP_NEAR + 3 and Rouse.asleep(m) and not woke.has(m.id):
			Rouse.wake(world, defs, m, e, true)
			woke.append(m.id)
	world.record("camp_roused", [e.id] + woke, {"n": woke.size(), "foe": int(seen.id), "x": at.x, "y": at.y}, leader.id == world.pc)


# --- an NPC leader ------------------------------------------------------------------------------

## The order an NPC leader on the road would give now ("" for no change): camp at nightfall, break at
## morning, feed when the band runs short, follow again once fed. No draw.
static func npc_choice(world, defs, leader) -> String:
	if leader.id == world.pc or not leader.ai.has("sally") or not leader.combat.is_empty():
		return ""
	var s: Dictionary = leader.ai.sally
	if String(s.get("k", "")) != "trip":
		return ""   # (a sally is a few hours by day: following)
	var g = world.entities.get(int(s.get("g", -1)))
	var tr: Dictionary = Lazy.l(TRIP).state(g) if g != null else NONE
	if String(tr.get("k", "")) in NPC_PRESS_ON:
		return ""   # (a raid goes by night, a defence can't wait: they press on)
	var stage := String(tr.get("stage", ""))
	var fs := following(world, leader)
	if fs.is_empty():
		return ""
	var now := word(leader)
	var dark := night(world, defs)
	if stage == "out" or (stage == "there" and Lazy.l("res://sim/systems/crossings.gd").is_bridge(String(tr.get("to", "")))):   # (1.5: days at a bridge: camped by it each night)
		if dark and now != "camp" and now != "break":
			return "camp"
		if not dark and now == "camp":
			return "break"
	if now in ["camp", "break"]:
		return ""
	var least := 1e9
	for f in [leader] + fs:
		least = minf(least, pack_days(defs, f))
	if now != "feed" and least < NPC_SHORT:
		return "feed"
	if now == "feed" and least >= NPC_FED:
		return "follow"
	return ""


## An NPC leader's minute (Trip.act_lead): the order they'd give, and the camp's minute for themselves.
## True when it took the minute (they stay with the camp).
static func lead_minute(world, defs, e) -> bool:
	var k := npc_choice(world, defs, e)
	if k != "" and refusal(world, defs, e, k) == "":
		give(world, defs, e, k)
	var o := of(e)
	if String(o.get("o", "")) in ["camp", "break"]:
		var r := member_minute(world, defs, e, e, o)
		if r == TOOK:
			e.ai["next_think"] = world.time + 60
		return String(of(e).get("o", "")) in ["camp", "break"]
	return false


# --- away from the player: an hour at a time ------------------------------------------------------

## Tiers.step: a follower (or an NPC leader) whose band is under an order that holds them, away
## from the player's eyes. True when the hour was the order's.
static func hour_away(world, defs, e) -> bool:
	var leader = e if e.ai.has("sally") else null
	if leader == null and e.ai.has("follow"):
		leader = world.entities.get(int(e.ai.follow.get("l", -1)))
		if leader == null or not leader.alive or not leader.ai.has("sally"):
			return false
	if leader == null or (leader == e and e.id == world.pc):
		return false
	if leader == e:   # an NPC leader away: the order they'd give, and the camp's hour for themselves
		var nk := npc_choice(world, defs, e)
		if nk != "" and refusal(world, defs, e, nk) == "":
			give(world, defs, e, nk)
	var o := of(leader)
	var k := String(o.get("o", "follow"))
	if k == "follow" and not o.has("tn"):
		return false
	if leader == e and not k in ["camp", "break"]:
		return false   # (an NPC leader's road is Trip's hour)
	return member_hour(world, defs, e, leader, o)


## The order's hour for `e`, done at once (tier 2's way).
static func member_hour(world, defs, e, leader, o: Dictionary) -> bool:
	var k := String(o.get("o", "follow"))
	var Sleep = Lazy.l(SLEEP)
	var C = Lazy.l(COMBAT)
	if e.action != null and String(e.action.type) in ["walk", "work", "build", "pitch"]:
		e.action = null   # (in-hand jobs are done the hour's way)
	if k in ["follow", "feed", "break", "board"]:   # 0.84: taking to the boats is following, away (no boat is sailed out of sight)
		var t = _own_tent(world, o, e)
		if t != null and not _strike_now(world, defs, e, t, true):
			_forget(o, t)
		if k == "break" and _band_tents(world, defs, leader, o).is_empty():
			_broken(world, leader, o)
		if k == "feed":
			_eat_hour(world, defs, e, leader.pos if leader.pos != null else e.pos, pack_days(defs, e) < SHORT_DAYS)
		return k == "break" and leader == e   # (followers then go on with the leader: Trip's hour)
	var at := spot(o)
	Sleep.collapse_if_spent(world, defs, e)
	if e.action != null and String(e.action.type) == "sleep":
		Sleep.maybe_wake(world, defs, e)
	_eat_hour(world, defs, e, at, false)
	var dark := night(world, defs)
	if k == "camp":
		var the_rota := rota(world, defs, leader)
		var on_watch = watcher(world, defs, leader, o, the_rota)
		var Tents = Lazy.l(TENTS)
		if e.id != world.pc and _own_tent(world, o, e) == null and not Tents.carried(defs, e).is_empty():
			var p := _pitch_spot(world, defs, o, e, the_rota)
			if p.x >= 0:
				var s: Dictionary = Tents.pitch_now(world, defs, e, p)
				if not s.is_empty():
					pitched(world, e, s)
		var f = fire(world, defs, o)
		var maker: bool = not the_rota.is_empty() and the_rota[0] == e
		if f == null and maker:
			f = _fire_now(world, defs, e, o)
		if f != null and maker and not dark and not _fuel_among(defs, the_rota) and e.action == null and _room_kept(world, defs, e):
			_chop_hour(world, defs, e, at)   # (no wood among them: the fire-maker fetches some by day)
		if f != null and Lazy.l(FIRE).hours_left(defs, f) < FIRE_LOW and (dark or Clock.hour(world.time) >= 17):
			for m in [e] + the_rota:
				if _carries_fuel(defs, m) and m.alive and m.tier != 1:
					var was = m.pos
					m.pos = _by_fire(world, defs, f, at)
					Lazy.l(FIRE).feed(world, defs, m, 2, f)
					if m != e:
						m.pos = was
					break
		if dark and on_watch == e:
			if e.action != null and String(e.action.type) == "sleep":
				world.record("woke", [e.id], {"reason": "watch", "slept": world.time - int(e.action.since)})
				e.action = null
			o["w"] = e.id
			e.pos = _by_fire(world, defs, f, at)
			e.t2["activity"] = "camp_watch"
			return true
		if e.action == null and (float(e.needs.get("rest", 100.0)) < (SLEEP_UNDER if dark else 40.0)):
			var t = _own_tent(world, o, e)
			var b := camp_bed(world, defs, e, leader, at) if t == null else Vector2i(-1, -1)   # 0.83.2
			e.pos = Vector2i(int(t.pos[0]), int(t.pos[1])) if t != null else b if b.x >= 0 else _by_fire(world, defs, f, at)
			Sleep.start(world, e, false)
		elif e.action == null:
			e.pos = _about(world, e.pos, at, CAMP_NEAR + 1)
		e.t2["activity"] = "sleep" if e.action != null and String(e.action.type) == "sleep" else "camp"
		return true
	# wait, and free time away: about the spot, fed, asleep by night
	if e.action == null and _tired(world, defs, e):
		var b := camp_bed(world, defs, e, leader, at) if dark else Vector2i(-1, -1)   # 0.83.2: a free bed about the spot
		e.pos = b if b.x >= 0 else _about(world, e.pos, at, WAIT_NEAR)
		Sleep.start(world, e, false)
	elif e.action == null:
		e.pos = _about(world, e.pos, at, WAIT_NEAR if k == "wait" else FREE_REACH)
	e.t2["activity"] = "sleep" if e.action != null and String(e.action.type) == "sleep" else k
	return true


## Beside the camp's fire (or the spot, with none).
static func _by_fire(world, defs, f, at: Vector2i) -> Vector2i:
	if f == null:
		return _about(world, null, at, 0)
	var b: Vector2i = Places.beside(world, defs, f, at)
	return b if b.x >= 0 else _about(world, null, at, 0)


## Where `e` is, if within `near` of `at`; else beside `at`.
static func _about(world, pos, at: Vector2i, near: int) -> Vector2i:
	if pos != null and Lazy.l(COMBAT).dist(pos, at) <= near and world.map.walkable(pos):
		return pos
	var b: Vector2i = Places.free_beside(world, Rect2i(at, Vector2i.ONE), at)
	return b if b.x >= 0 else at


## The hour's eating and drinking from the pack (the ground's water where they are); `forage` (or
## starving with nothing): an hour's gathering for food near `around`.
static func _eat_hour(world, defs, e, around: Vector2i, forage: bool) -> void:
	var Commands = Lazy.l(COMMANDS)
	for need in ["water", "food"]:
		if e.needs.has(need) and float(e.needs[need]) < EAT_AT:
			Commands.apply(world, defs, {"type": "satisfy", "need": need, "who": e.id, "ai": true})
	if e.needs.has("water") and float(e.needs.water) < EAT_AT:
		var w: Vector2i = Lazy.l(AI).nearest_drink_spot(world, defs, around)
		if w.x >= 0 and Lazy.l(COMBAT).dist(w, around) <= FORAGE_REACH:
			var was = e.pos
			e.pos = w
			Commands.apply(world, defs, {"type": "satisfy", "need": "water", "who": e.id, "ai": true})
			e.pos = was
	if forage or (e.needs.has("food") and float(e.needs.food) < STARVING and pack_days(defs, e) <= 0.0):
		var AIs = Lazy.l(AI)
		var cal: Dictionary = defs.config.calendar
		for pid in AIs.food_processes(world, defs, e):
			var req: Dictionary = defs.get_def("processes", pid).get("requires", NONE)
			if not req.has("terrain_tag") or not _road_food(defs, pid) or (req.has("season") and not Clock.season(world.time, cal) in req.season):
				continue
			var p: Vector2i = AIs._nearest_tag_spot(world, defs, around, String(req.terrain_tag), pid)
			if p.x >= 0 and Lazy.l(COMBAT).dist(p, around) <= FORAGE_REACH:
				Lazy.l(TIERS)._work_hour(world, defs, e, pid, p, false)
				e.t2.erase("spot")
				e.t2["activity"] = "forage"
				if e.needs.has("food") and float(e.needs.food) < EAT_AT:
					Commands.apply(world, defs, {"type": "satisfy", "need": "food", "who": e.id, "ai": true})
				return


## An hour's firewood from the woods near the camp (the hour's way, Tiers._work_hour).
static func _chop_hour(world, defs, e, at: Vector2i) -> void:
	if not defs.has("processes", FIREWOOD):
		return
	var tag := String(defs.get_def("processes", FIREWOOD).get("requires", NONE).get("terrain_tag", "forest"))
	var p: Vector2i = Lazy.l(AI)._nearest_tag_spot(world, defs, at, tag, FIREWOOD)
	if p.x >= 0 and Lazy.l(COMBAT).dist(p, at) <= FORAGE_REACH:
		var was = e.pos
		Lazy.l(TIERS)._work_hour(world, defs, e, FIREWOOD, p, false)
		e.t2.erase("spot")
		e.pos = was


## The campfire laid and built at once (an hour's work, the hour's way), fed if they carry wood.
static func _fire_now(world, defs, e, o: Dictionary):
	var Building = Lazy.l(BUILDING)
	var p := _fire_spot(world, defs, o)
	if p.x < 0:
		return null
	var plan = Building.plan_at(world, defs, p)
	if plan == null:
		if Building.place(world, defs, "campfire", p, e.id) != "":
			return null
		plan = Building.plan_at(world, defs, p)
		o["fp"] = [p.x, p.y]
	if plan == null or String(plan.type) != "campfire":
		return null
	var hours := float(defs.get_def("structures", "campfire").build.get("labour_hours", 1.0))
	Building.add_labour(world, defs, e, plan, int(ceil(hours * Clock.HOUR)) + 60)
	return fire(world, defs, o)


## Tents.strike_now for `e`'s own tent (the hour's way: into their pack, if there is room).
static func _strike_now(world, defs, e, t, awake_ok := false) -> bool:
	return Lazy.l(TENTS).strike_now(world, defs, e, t, awake_ok)


## A tent the band can't take down (a full pack, a sleeper in it) left out of the camp's reckoning:
## it stands where it is, still its pitcher's.
static func _forget(o: Dictionary, t) -> void:
	if o.has("tn"):
		o["tn"] = o.tn.filter(func(x): return int(x[0]) != int(t.id))


# --- the end --------------------------------------------------------------------------------------

## Sally.end: the band's camp is taken down with it (each villager's tent into their pack: the
## player's own is the player's to strike) and the order goes.
static func on_end(world, defs, leader) -> void:
	var o := of(leader)
	if o.is_empty():
		return
	for f in following(world, leader):
		f.ai.erase("boat")   # 0.84
	for t in _tents(world, o):
		var p = world.entities.get(int(t.get("pitched_by", -1)))
		if p != null and p.alive and p.id != world.pc:
			_strike_now(world, defs, p, t, true)
	leader.ai.erase("order")


## Skip.begin: every band's camp struck and its order gone (the day step has no camps).
static func settle_all(world, defs) -> void:
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "person" and e.ai.has("order"):
			on_end(world, defs, e)


# --- free time (AI.act) ---------------------------------------------------------------------------

## The ground free time keeps `e` on (Rect2i() for none).
static func free_ground(world, e) -> Rect2i:
	if not e.ai.has("follow"):
		return Rect2i()
	var l = leader_for(world, e)
	if l == null:
		return Rect2i()
	var o := of(l)
	if String(o.get("o", "")) != "free":
		return Rect2i()
	return Rect2i(spot(o) - Vector2i(FREE_REACH, FREE_REACH), Vector2i(FREE_REACH * 2 + 1, FREE_REACH * 2 + 1))


## AI.act for someone on free time: out of reach, back; sleep and getting warm where they are (their
## tent, a fire within reach); hunger and thirst met from the pack and the land about (never home's
## stores, far off). True when it took the goal.
static func act_free(world, defs, e, goal: Dictionary, ground: Rect2i) -> bool:
	var at := ground.get_center()
	if e.pos == null:
		return false
	if not ground.has_point(e.pos):
		_go(world, defs, e, at)
		return true
	var leader = leader_for(world, e)
	var o := of(leader)
	match String(goal.name):
		"sleep":
			var t = _own_tent(world, o, e)
			if t != null and e.pos != Vector2i(int(t.pos[0]), int(t.pos[1])):
				_go(world, defs, e, Vector2i(int(t.pos[0]), int(t.pos[1])))
				return true
			if t == null and to_camp_bed(world, defs, e, leader, at) == TOOK:
				return true   # 0.83.2: a free bed of the camp's (Brida, day 420, on the bare ground by an empty lean-to)
			Lazy.l(COMMANDS).apply(world, defs, {"type": "sleep", "who": e.id, "ai": true})
			return true
		"warm":
			var f = fire(world, defs, o)
			if f != null and Lazy.l(FIRE).lit(f) and not Lazy.l(FIRE).touches(defs, f, e.pos):
				_go(world, defs, e, Places.beside(world, defs, f, e.pos))
			return true
		"satisfy":
			_eat(world, defs, e, at, true)
			return true
		"go_home", "sally", "muster":
			return true
	return false
