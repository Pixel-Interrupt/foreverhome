extends RefCounted
## 1.2 Industrial (work_parties; INDUSTRIAL_120_PLAN: "a village with a smith sends three to five out
## with handcarts to far stone, ore, or silver; they camp for days and come home laden. The player can
## lead or join one").
##
##  - **The trip** is one more kind of 0.67's bands (trip.gd's `quarry`, "a work party"): its ground is
##    the nearest rock, a deposit of ore the home knows (Prospect.known), or a silver vein (Mint.veins,
##    with seams struck since), within REACH (`targets`). There the band works the rock as a hunting band
##    hunts (Trip's gathering: GATHERS `quarry`, silver first, then ore, then stone, near the leader),
##    for STAY_HOURS (a day and its night camped: the band's camp is Orders'), then home with what it
##    dug. Members draw a pickaxe and the household's handcart from home as they set out (TripKit).
##  - **Who sends** (`npc_day`, from Bands.day, live and in a skip): a village with a forge at home, of
##    MIN_FOLK able people or more, short of what its smiths work (ore under ORE_LOW, or stone under
##    STONE_LOW with no rock within its day's reach), on a hashed day's CHANCE, at most one party out a
##    village and one set out every REST_DAYS. Three to five go: the best at construction and smithing
##    leads, the next best follow (Rounds.able). Never the player's household: theirs to lead (Talk →
##    Band → Work party), or to join (`join`: beside the leader of a party out, Talk → Join their work
##    party).
##  - **By the numbers** (`settle_now`): a party of a tier-3 village, or in a skip, works the ground by
##    the hour as the hourly tier does (Tiers._work_hour), STAY_HOURS each, and its haul goes into the
##    stores at home at once.
##
## State, whole numbers and words only: the trip's own (Trip `ai.trip`, k `quarry`, `to` "stone",
## "ore:x,y", or "silver:x,y"); the place entity's `ai.party_d` (the day its last party set out).
## Ties and cost: bands, Prospect's deposits, Mint's veins, Seams, Rounds' carriers, TripKit, Tiers;
## a hash a village a day, then only a sending village's stores and its targets.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Tools := preload("res://sim/systems/tools.gd")

const KIND := "quarry"
const REACH := 150            # tiles from home a party goes
const STAY_HOURS := 20        # at the ground (a day, and the night camped)
const CHANCE := 0.15          # a wanting village's day, hashed
const CROSSINGS := "res://sim/systems/crossings.gd"   # 1.5 (cart_bridges)
const REST_DAYS := 12         # between a village's parties
const MIN_FOLK := 3           # able people a village needs to send one
const MOST := 5               # in a party
const ORE_LOW := 6            # ore at home under this: a party for ore
const STONE_LOW := 20         # stone at home under this...
const STONE_NEAR := 30        # ...with no rock this near home: a party for stone
const LAST := "party_d"
const GROUND := 16            # tiles from the party's ground it moves on to fresh faces (by the numbers)
const NONE := {}
const NO_LIST := []


static func _pe(world, pid: String):
	if pid == "" or Places.is_group_home(pid) or not world.place_ids.has(pid):
		return null
	return world.entities.get(int(world.place_ids[pid]))


static func _near_words(world, p: Vector2i) -> String:
	var near: String = Lazy.l("res://sim/systems/news.gd")._nearest_place(world, p)
	return ("near " + Places.label(world, near)) if near != "" else "out in the wilds"


## Trip.targets for `quarry`: [{to, nm, x, y, d, what}], the ground a work party from `e`'s home could
## go to (silver veins, known ore, the nearest rock).
static func targets(world, defs, e) -> Array:
	var out := []
	if e == null or e.pos == null:
		return out
	var C = Lazy.l("res://sim/systems/combat.gd")
	var home := Places.home_id(world, e)
	var area: Rect2i = Places.area(world, home) if home != "" and world.place_ids.has(home) else Rect2i(e.pos, Vector2i.ONE)
	var c: Vector2i = area.get_center()
	if defs.has("processes", "mine_silver"):
		var seen := {}
		for v in Lazy.l("res://sim/systems/mint.gd").veins(world):
			var p := Vector2i(int(v[0]), int(v[1]))
			if C.dist(c, p) > REACH or world.map.terrain_at(p) != "silver_vein":
				continue
			var key := "%d,%d" % [p.x / 8, p.y / 8]
			if seen.has(key):
				continue   # (one row a vein)
			seen[key] = true
			var at: Vector2i = Places.free_beside(world, Rect2i(p, Vector2i.ONE), e.pos)
			if at.x >= 0:
				out.append({"to": "silver:%d,%d" % [p.x, p.y], "nm": "the silver vein " + _near_words(world, p), "x": at.x, "y": at.y, "d": C.dist(e.pos, at), "what": "silver"})
	for v in Lazy.l("res://sim/systems/prospect.gd").known(world, home):
		var p := Vector2i(int(v[0]), int(v[1]))
		if C.dist(c, p) > REACH:
			continue
		var at := p if world.map.walkable(p) else Places.free_beside(world, Rect2i(p, Vector2i.ONE), e.pos)
		if at.x >= 0:
			out.append({"to": "ore:%d,%d" % [p.x, p.y], "nm": "the ore " + _near_words(world, p), "x": at.x, "y": at.y, "d": C.dist(e.pos, at), "what": "ore"})
	if defs.has("processes", "mine_ore") and not out.any(func(x): return String(x.what) == "ore"):
		# 1.2 (found by the industry census: no work party went in any run): ore no tale told of, but the
		# nearest outcrop within the reach, as the rock below (a village's own ore needs no prospector,
		# so it was never a deposit "known", and a party short of ore had nowhere to go)
		var ore: Vector2i = Lazy.l("res://sim/systems/ai.gd")._nearest_tag_spot(world, defs, c, "ore", "mine_ore")
		if ore.x >= 0 and C.dist(c, ore) <= REACH:
			out.append({"to": "ore:%d,%d" % [ore.x, ore.y], "nm": "the ore " + _near_words(world, ore), "x": ore.x, "y": ore.y, "d": C.dist(e.pos, ore), "what": "ore"})
	if defs.has("processes", "quarry_stone"):
		var rock: Vector2i = Lazy.l("res://sim/systems/ai.gd")._nearest_tag_spot(world, defs, c, "rock", "quarry_stone")
		if rock.x >= 0 and C.dist(c, rock) <= REACH:
			out.append({"to": "stone", "nm": "the nearest rock", "x": rock.x, "y": rock.y, "d": C.dist(e.pos, rock), "what": "stone"})
	out.append_array(Lazy.l(CROSSINGS).targets(world, defs, e, home))   # 1.5: a stream to bridge on the way to another village
	return out


## Whether a party of `pid` is out (a real trip).
static func out_from(world, pid: String) -> bool:
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	for g in Trip.trips(world):
		var tr: Dictionary = Trip.state(g)
		if String(tr.get("k", "")) == KIND and String(tr.get("p", "")) == pid:
			return true
	return false


## What village `pid` would send a party for today: "ore", "stone", or "" (nothing it lacks).
static func want_of(world, defs, pid: String, area: Rect2i) -> String:
	var Smithing = Lazy.l("res://sim/systems/smithing.gd")
	if Smithing.forge_at(world, defs, area) == null:
		return ""
	if Places.count_at(world, defs, area, "iron_ore") < ORE_LOW:
		return "ore"
	if Places.count_at(world, defs, area, "stone") < STONE_LOW:
		var rock: Vector2i = Lazy.l("res://sim/systems/ai.gd")._nearest_tag_spot(world, defs, area.get_center(), "rock", "quarry_stone")
		if rock.x < 0 or Lazy.l("res://sim/systems/combat.gd").dist(area.get_center(), rock) > STONE_NEAR:
			return "stone"
	return ""


## The party of `pid`: its leader first, then up to MOST - 1 more, the best at construction and
## smithing first (ties by id); [] when fewer than MIN_FOLK can go.
static func party_of(world, defs, pid: String, builds := false) -> Array:   # (1.5: `builds`, led by who can lay a bridge)
	var R = Lazy.l("res://sim/systems/rounds.gd")
	var able := []
	for m in Places.members(world, pid):
		if R.able(world, defs, m) and Lazy.l("res://sim/systems/groups.gd").group_of(world, m) == null and not m.ai.has("sally") and not Lazy.l("res://sim/systems/children.gd").is_child(m):
			able.append(m)
	if able.size() < MIN_FOLK:
		return []
	able.sort_custom(func(a, b):
		var ka := float(a.skills.get("construction", 0.0)) + float(a.skills.get("smithing", 0.0))
		var kb := float(b.skills.get("construction", 0.0)) + float(b.skills.get("smithing", 0.0))
		return ka > kb or (ka == kb and int(a.id) < int(b.id)))
	if builds:
		var l = Lazy.l(CROSSINGS).layer(world, defs, able)
		if l == null:
			return []
		able.erase(l)
		able.push_front(l)
	return able.slice(0, mini(MOST, able.size() - 1 if able.size() > MIN_FOLK else able.size()))   # (one stays home when they can)


## Once a day (Bands.day): perhaps a village sends a work party. Returns the leader, or null.
static func npc_day(world, defs):
	if not defs.has("groups", "trip"):
		return null
	var d := Clock.day(world.time)
	var pc_home := Places.home_id(world, world.pc_entity()) if world.entities.has(int(world.pc)) else ""
	for p in world.map.places:
		var pid := String(p.id)
		if pid == pc_home or not world.place_ids.has(pid):
			continue
		if absi(hash([pid, d, KIND])) % 1000 >= roundi(CHANCE * 1000.0):
			continue   # (the cheap test first)
		var pe = _pe(world, pid)
		if pe == null or d - int(pe.ai.get(LAST, -REST_DAYS)) < REST_DAYS or out_from(world, pid):
			continue
		var want := want_of(world, defs, pid, p.area)
		var party := party_of(world, defs, pid, want == "")
		if party.is_empty():
			continue
		var l = party[0]
		var to: String = Lazy.l(CROSSINGS).want(world, defs, pid, l) if want == "" else ""   # 1.5: nothing to dig for: a stream to bridge?
		if want == "" and to == "":
			continue
		var best := 1 << 30
		for t in (targets(world, defs, l) if want != "" else NO_LIST):
			var fits: bool = String(t.what) == want or (want == "ore" and String(t.what) == "silver")
			if fits and int(t.d) < best:
				best = int(t.d)
				to = String(t.to)
		if to == "":
			continue
		var ok := false
		if world.skipping or party.any(func(m): return int(m.tier) == 3):
			ok = settle_now(world, defs, party, to)
		else:
			ok = start(world, defs, party, to)
		if ok:
			pe.ai[LAST] = d
			return l
	return null


## A real trip (the bubble, the hourly tier): the leader sets it, the rest join, out they go.
static func start(world, defs, party: Array, to: String) -> bool:
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	var l = party[0]
	if Trip.set_trip(world, defs, l, KIND, to) != "":
		return false
	var g = Trip.band_of(world, l)
	for m in party.slice(1):
		Trip.add_member(world, defs, g, m)
	if Trip.set_out(world, defs, l) != "":
		Trip.finish(world, defs, g, "called_off")
		return false
	return true


## By the numbers: each of the party works the ground STAY_HOURS (where they stand kept), the haul into
## the stores at home. True when it went.
static func settle_now(world, defs, party: Array, to: String) -> bool:
	var l = party[0]
	var t: Dictionary = NONE
	for x in targets(world, defs, l):
		if String(x.to) == to:
			t = x
	if t.is_empty():
		return false
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	var Tiers = Lazy.l("res://sim/systems/tiers.gd")
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var spot := Vector2i(int(t.x), int(t.y))
	var home := Places.home_id(world, l)
	var area: Rect2i = Places.area(world, home)
	if String(t.what) == Lazy.l(CROSSINGS).WHAT:
		return _bridge_now(world, defs, party, t, home, area)
	var pids: Array = Trip.GATHERS[KIND]
	var items := []
	for pid in pids:
		for o in defs.get_def("processes", pid).get("outputs", NO_LIST):
			if not String(o.item) in items:
				items.append(String(o.item))
	var got := {}
	world.record("trip_out", party.map(func(m): return int(m.id)), {"k": KIND, "nm": String(t.nm), "n": party.size() - 1, "to": to, "si": -1, "place": home, "away": 1}, false)
	for m in party:
		var pid := ""
		for p in pids:
			if defs.has("processes", p) and _can_at(world, defs, m, p, spot):
				var pd: Dictionary = defs.get_def("processes", p)
				if Tools.refusal(defs, m, pd) != "":
					Tools.fetch(world, defs, m, pd)   # 1.2: the household's pickaxe from the stores, as TripKit gives a live party one
			if defs.has("processes", p) and _can_at(world, defs, m, p, spot) and AI.could_do(world, defs, m, p):
				pid = p
				break
		if pid == "":
			continue
		var before := {}
		for it in items:
			before[it] = Inventory.count(m.inventory, it)
		var was = m.pos
		var here := spot
		var tag := String(defs.get_def("processes", pid).get("requires", NONE).get("terrain_tag", ""))
		for h in STAY_HOURS:
			m.pos = here
			if Lazy.l("res://sim/systems/work.gd").check(world, defs, m, pid).why != "":   # 1.2: this face dug out, on to the next of the ground (found by the census: a fixed spot gave a party one round)
				var nx: Vector2i = AI._nearest_tag_spot(world, defs, here, tag, pid)
				if nx.x < 0 or Lazy.l("res://sim/systems/combat.gd").dist(nx, spot) > GROUND:
					break
				here = nx
			Tiers._work_hour(world, defs, m, pid, here, false)
		m.pos = was
		m.t2.erase("work")
		m.t2.erase("spot")
		for it in items:
			var n: int = Inventory.count(m.inventory, it) - int(before[it])
			if n <= 0:
				continue
			got[it] = int(got.get(it, 0)) + n
			var into = Places.store_for(world, defs, m, area, it)
			if into != null:
				Inventory.move(m.inventory, into.storage, it, n, Inventory.BEST)
	world.record("trip_over", party.map(func(m): return int(m.id)), {"k": KIND, "nm": String(t.nm), "n": party.size() - 1, "lost": 0, "place": home, "outcome": "hunted", "got": got, "away": 1}, false)
	return true


## 1.5: a bridge by the numbers, home's stores to draw on.
static func _bridge_now(world, defs, party: Array, t: Dictionary, home: String, area: Rect2i) -> bool:
	var X = Lazy.l(CROSSINGS)
	var tr := {"to": String(t.to), "x": int(t.x), "y": int(t.y), "p": home}
	var who := party.map(func(m): return int(m.id))
	world.record("trip_out", who, {"k": KIND, "nm": String(t.nm), "n": party.size() - 1, "to": String(t.to), "si": -1, "place": home, "away": 1}, false)
	X.ready_trip(world, defs, tr, party)
	var was := party.map(func(m): return m.pos)
	var stands: bool = X.toil(world, defs, party, tr, X.STAY_HOURS, Places.stores(world, defs, area).map(func(s): return s.storage))
	for i in party.size():
		party[i].pos = was[i]
		party[i].t2.erase("work")
		party[i].t2.erase("spot")
	world.record("trip_over", who, {"k": KIND, "nm": String(t.nm), "n": party.size() - 1, "lost": 0, "place": home, "outcome": "bridged" if stands else "unbridged", "away": 1}, false)
	return true


## Whether `p`'s ground is at `spot` (the tag the process needs on or beside it).
static func _can_at(world, defs, _e, pid: String, spot: Vector2i) -> bool:
	var tag := String(defs.get_def("processes", pid).get("requires", NONE).get("terrain_tag", ""))
	if tag == "":
		return false
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var q := spot + Vector2i(dx, dy)
			if world.map.in_bounds(q) and world.map.has_tag(q, tag):
				return true
	return false


# --- the player joins ------------------------------------------------------------------------------

## The work party `leader` leads, out and not yet home, or null.
static func party_led_by(world, leader):
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	var g = Trip.band_of(world, leader)
	if g == null or Lazy.l("res://sim/systems/groups.gd").leader_id(g) != leader.id:
		return null
	var tr: Dictionary = Trip.state(g)
	if String(tr.get("k", "")) != KIND or not String(tr.get("stage", "")) in ["set", "out", "there"]:
		return null
	return g


## Why `e` can't join `leader`'s work party ("" they can).
static func join_refusal(world, defs, e, leader) -> String:
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	var g = party_led_by(world, leader)
	if g == null:
		return "%s isn't leading a work party." % leader.name
	if Trip.band_of(world, e) != null:
		return "You're already with a band."
	if e.pos == null or leader.pos == null or Lazy.l("res://sim/systems/combat.gd").dist(e.pos, leader.pos) > 1:
		return "Walk over first."
	if Lazy.l("res://sim/systems/social.gd").opinion(world, leader.id, e.id) < 0.0:
		return "%s doesn't want you along." % leader.name
	return ""


## `e` joins `leader`'s work party: of the band, on its leader's list; what they dig counts for it.
static func join(world, defs, e, leader) -> String:
	var why := join_refusal(world, defs, e, leader)
	if why != "":
		return why
	var g = party_led_by(world, leader)
	Lazy.l("res://sim/systems/trip.gd").add_member(world, defs, g, e)
	if leader.ai.has("sally"):
		var fs: Array = leader.ai.sally.get("f", [])
		if not int(e.id) in fs:
			fs.append(int(e.id))
			leader.ai.sally["f"] = fs
	return ""
