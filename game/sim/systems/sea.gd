extends RefCounted
## 0.77 Viking: raiders come by longship and land from the water (docs/ROADMAP.md "## 0.77 Viking").
##
## A band with a longship at its camp may raid by water. Everything here hangs off two calls in
## raids.gd (marked there) and the raft engine (systems/rafts.gd): no second boat engine.
##
##  - **The band's longship** (`day`, from Raids.hour at midnight): a band of `MIN_CREW` or more
##    whose camp is within `WATER_WITHIN` tiles of open water, and that has no longship of its
##    own near camp, now and then (`BUILD_ONE_IN` days, by a hash of the band and the day: no draw
##    on the world's chance) has built one on the bank nearest the camp. Their labour is the
##    land's: poles cut and hides of their hunting, never through the ledger (no item is made or
##    spent; the boat is a structure). Its id is kept on the band (`g.ai.ship`). A longship left
##    elsewhere (taken by someone, beached after a raid) isn't theirs any more: anyone's, as a raft.
##  - **Setting out** (`set_out`, from Raids.start for every raider of a band): the first of the
##    party decides for the band (`g.ai.sea` {t, boat, land, seats}: the same set-out is one
##    decision). They go by water when the longship lies within `SHIP_REACH` of the camp, a water
##    route runs from it to a bank by the target (`landing`), and that way is shorter than walking
##    (the route's tiles at the longship's pace plus the walk up from the landing, against the
##    walk from the camp), or, for the look of it, one night in `FLAVOUR_ONE_IN` when it is no
##    more than `FLAVOUR_LONGER` times as far. The longship carries its crew: the first raider
##    takes the helm and the next ones up to its crew take the seats (`raid.sea` {boat, land,
##    role, helm}); the rest walk, as ever.
##  - **In the bubble** (`act` from Raids.act; `helm_tick` from Rafts.ai_tick while at the helm):
##    the helm walks to the boat and boards; the crew walk to the helm and take their seats; the
##    helm waits up to `WAIT_MINUTES` for them, then sails the water route to the landing
##    (Rafts.walk_to: a route over the water, once), steps off with the crew, and the raid goes on
##    on foot from there (the raid's give-up clock starts again on landing). The longship is left
##    beached at the landing: beat the raiders off and it is anyone's.
##  - **Away** (`hour_away` from Raids.hour_away): an abstract voyage, the route's length at the
##    longship's pace; when it is done the longship lies at the landing and the raiders stand by
##    it, and the raid goes on on foot.
##  - Cost: one water route and one land path when a band with a longship sets out (once a night
##    at most); nothing a tick or a frame; nothing at all for a band without one.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

const TYPE := "longship"
const MIN_CREW := 3           # a band this big builds a longship, and sails it
const WATER_WITHIN := 12      # tiles from the camp to the bank it is built on
const SHIP_REACH := 16        # tiles from the camp a longship still counts as the band's
const BUILD_ONE_IN := 6       # a band able to, about one day in this many
const FLAVOUR_ONE_IN := 4     # by water for the look of it, one night in this many...
const FLAVOUR_LONGER := 1.5   # ...when it is no more than this much further
const LAND_SEARCH := 30       # tiles round the target looked over for a landing
const LANDINGS_TRIED := 4     # landings, nearest the target first, a water route is sought to
const WAIT_MINUTES := 30      # the helm waits this long for the crew to come aboard
const SAIL_HOURS := 12        # a voyage not ended by then is given up (ashore, on foot)


# --- the band's longship -----------------------------------------------------------------------

## The band's longship (a structure dict, moored or ridden), near enough its camp to be theirs, or null.
static func ship_of(world, defs, g) -> Variant:
	if not g.ai.has("ship") or g.pos == null:
		return null
	var sid := int(g.ai.ship)
	var s = _moored(world, sid)
	if s == null:
		return null   # (ridden: a raid under way has it; the band builds no other meanwhile)
	if maxi(absi(int(s.pos[0]) - g.pos.x), absi(int(s.pos[1]) - g.pos.y)) > SHIP_REACH:
		return null
	var mine := "group:" + str(g.id)   # 0.88: whose a boat is (Rafts.holder)
	if String(s.get("owner", "")) == "":
		s["owner"] = mine   # (a band's ship from before boats had owners)
	elif String(s.owner) != mine and String(s.get("taken_from", "")) != mine:
		return null   # someone else's now: not the band's to sail
	return s


static func _moored(world, sid: int) -> Variant:
	for s in world.structures:
		if int(s.id) == sid:
			return s
	return null


static func _ridden(world, sid: int) -> bool:
	for e in world.living_people():
		var r = e.ai.get("raft")
		if r is Dictionary and int(r.get("id", -1)) == sid:
			return true
	return false


## At midnight (Raids.hour): bands able to build a longship sometimes have.
static func day(world, defs) -> void:
	if not defs.has("structures", TYPE):
		return
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var dnum: int = world.time / Clock.DAY
	for g in Groups.groups(world):
		if g.pos == null or not Groups.kind_of(defs, g).camp:
			continue
		if g.ai.has("ship") and (ship_of(world, defs, g) != null or _ridden(world, int(g.ai.ship))):
			continue
		if posmod(hash([int(g.id), dnum]), BUILD_ONE_IN) != 0:
			continue
		if Groups.members(world, g).size() < MIN_CREW:
			continue
		var at := build_spot(world, defs, g.pos)
		if at.x < 0:
			continue
		var s: Dictionary = world.add_structure(defs, TYPE, at)
		s["owner"] = "group:" + str(g.id)   # 0.88: the band's (Rafts.holder)
		g.ai["ship"] = int(s.id)
		world.record("band_built_ship", [Groups.leader_id(g)], {"group": int(g.id), "name": String(g.name), "x": at.x, "y": at.y}, true)


## The bank nearest `camp` (within WATER_WITHIN) a longship may be built on, or (-1, -1).
static func build_spot(world, defs, camp: Vector2i) -> Vector2i:
	var Rafts = Lazy.l("res://sim/systems/rafts.gd")
	var Building = Lazy.l("res://sim/systems/building.gd")
	for r in range(1, WATER_WITHIN + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := camp + Vector2i(dx, dy)
				if Rafts.beachable(world, defs, p) and _by_water(world, p) and Building.placement_problem(world, defs, TYPE, p) == "":
					return p
	return Vector2i(-1, -1)


static func _by_water(world, p: Vector2i) -> bool:
	var Rafts = Lazy.l("res://sim/systems/rafts.gd")
	for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		if Rafts.floatable(world, p + d) and not world.map.walkable(p + d):
			return true   # open water (not only the reeds or a ford): a longship floats off from here
	return false


# --- setting out -------------------------------------------------------------------------------

## Raids.start, for each raider as they set out: a band's raid by water, decided once for the
## band, a seat in the longship for the first few. Nothing for anyone outside a band with one.
static func set_out(world, defs, e, raid: Dictionary) -> void:
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	var g = Groups.group_of(world, e)
	if g == null or not g.ai.has("ship"):
		return
	var plan: Dictionary = g.ai.get("sea", {})
	if plan.is_empty() or int(plan.get("t", -1)) != world.time or String(plan.get("place", "")) != String(raid.place):
		plan = decide(world, defs, g, raid)
		if plan.is_empty():
			g.ai.erase("sea")
			return
		g.ai["sea"] = plan
	var s = _moored(world, int(plan.boat))
	if s == null:
		return
	var seats: Array = plan.seats
	if seats.size() >= Lazy.l("res://sim/systems/rafts.gd").capacity(defs, s):
		return
	seats.append(e.id)
	raid["sea"] = {"boat": int(plan.boat), "land": plan.land.duplicate(), "helm": int(seats[0]), "since": world.time}


## Whether the band goes by water this time: {t, place, boat, land, seats: []}, or {}.
static func decide(world, defs, g, raid: Dictionary) -> Dictionary:
	var s = ship_of(world, defs, g)
	if s == null:
		return {}
	var Places = Lazy.l("res://sim/systems/places.gd")
	var store = null
	for st in world.structures:
		if int(st.id) == int(raid.store):
			store = st
			break
	if store == null:
		return {}
	var target := Vector2i(int(raid.spot[0]), int(raid.spot[1]))
	var boat_at := Vector2i(int(s.pos[0]), int(s.pos[1]))
	var got := landing(world, defs, boat_at, target)
	if got.is_empty():
		return {}
	var mc := float(Lazy.l("res://sim/systems/rafts.gd").cfg(defs, TYPE).get("move_cost", 1.0))
	var by_water: float = float(got.tiles) * mc + _far(got.land, target) + _far(g.pos, boat_at)
	var walk: Array = Lazy.l("res://sim/systems/pathing.gd").find(world.map, g.pos, target)
	var by_land: float = float(walk.size()) if not walk.is_empty() else 1e9
	var flavour: bool = posmod(hash([int(g.id), world.time / Clock.DAY, 77]), FLAVOUR_ONE_IN) == 0
	if not (by_water < by_land or (flavour and by_water <= by_land * FLAVOUR_LONGER)):
		return {}
	return {"t": world.time, "place": String(raid.place), "boat": int(s.id), "land": [got.land.x, got.land.y], "seats": []}


static func _far(a: Vector2i, b: Vector2i) -> float:
	return float(maxi(absi(a.x - b.x), absi(a.y - b.y)))


## The bank nearest `target` a longship lying at `from` can sail to and be run up on:
## {land: tile, tiles: the route's length}, or {}.
static func landing(world, defs, from: Vector2i, target: Vector2i) -> Dictionary:
	var Rafts = Lazy.l("res://sim/systems/rafts.gd")
	var tried := 0
	for r in range(0, LAND_SEARCH + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := target + Vector2i(dx, dy)
				if not (Rafts.beachable(world, defs, p) and _by_water(world, p)):
					continue
				var path: Array = Rafts.route_from(world, defs, from, p)
				if not path.is_empty():
					return {"land": p, "tiles": path.size()}
				tried += 1
				if tried >= LANDINGS_TRIED:
					return {}
	return {}


# --- in the bubble -----------------------------------------------------------------------------

## Raids.act, for a raider going by water who isn't aboard yet: to the longship (the helm boards
## it, the crew take their seats). True while the voyage has them; false once it is off (they
## raid on foot, as ever).
static func act(world, defs, e, raid: Dictionary) -> bool:
	var Rafts = Lazy.l("res://sim/systems/rafts.gd")
	var sea: Dictionary = raid.sea
	if world.time - int(sea.get("since", world.time)) > SAIL_HOURS * Clock.HOUR:
		_ashore(world, defs, e, raid)
		return false
	var Commands = Lazy.l("res://sim/core/commands.gd")
	if int(sea.helm) == e.id:
		var s = _moored(world, int(sea.boat))
		if s == null:
			raid.erase("sea")   # the longship is gone (taken): on foot
			return false
		if Rafts.board(world, defs, e, int(s.id)) == "":
			sea["boarded"] = world.time
			_seat_those_beside(world, defs, e)
			return true
		var spot: Vector2i = Lazy.l("res://sim/systems/places.gd").beside(world, defs, s, e.pos)
		if spot.x < 0 or Commands.apply(world, defs, {"type": "walk_to", "x": spot.x, "y": spot.y, "who": e.id, "ai": true}) != "":
			raid.erase("sea")
			return false
		return true
	# one of the crew: to the helm, aboard, waiting
	var h = world.entities.get(int(sea.helm))
	if h == null or not h.alive:
		raid.erase("sea")
		return false
	if Rafts.at_helm(h) and h.ai.has("raid") and h.ai.raid.get("sea", {}).has("sailing"):
		raid.erase("sea")   # gone without them: on foot
		return false
	if Rafts.at_helm(h) and Rafts.seat(world, defs, h, e, false) == "":
		return true
	var to: Vector2i = h.pos
	if not Rafts.at_helm(h):
		var s = _moored(world, int(sea.boat))
		if s == null:
			raid.erase("sea")
			return false
		to = Vector2i(int(s.pos[0]), int(s.pos[1]))
	var spot: Vector2i = Lazy.l("res://sim/systems/places.gd").free_beside(world, Rect2i(to, Vector2i.ONE), e.pos)
	if spot.x < 0:
		raid.erase("sea")
		return false
	if spot != e.pos:
		Commands.apply(world, defs, {"type": "walk_to", "x": spot.x, "y": spot.y, "who": e.id, "ai": true})
	return true


## The raiders of the same voyage standing beside the helm take their seats.
static func _seat_those_beside(world, defs, h) -> void:
	var Rafts = Lazy.l("res://sim/systems/rafts.gd")
	var sea: Dictionary = h.ai.raid.sea
	for o in world.living_people():
		if o == h or not o.ai.has("raid") or not o.ai.raid.has("sea"):
			continue
		if int(o.ai.raid.sea.get("helm", -1)) == h.id and int(o.ai.raid.sea.get("boat", -1)) == int(sea.boat):
			Rafts.seat(world, defs, h, o, false)


## Rafts.ai_tick, for a raider at the helm of their band's longship: wait for the crew, sail to
## the landing, step off there with them.
static func helm_tick(world, defs, e) -> void:
	var Rafts = Lazy.l("res://sim/systems/rafts.gd")
	var raid: Dictionary = e.ai.raid
	var sea: Dictionary = raid.sea
	var land := Vector2i(int(sea.land[0]), int(sea.land[1]))
	if world.time - int(sea.get("since", world.time)) > SAIL_HOURS * Clock.HOUR or not e.combat.is_empty() or String(raid.get("stage", "")) != "going":
		_ashore(world, defs, e, raid)
		return
	if e.pos == land:
		_ashore(world, defs, e, raid)   # landed: off, the crew with them, and on foot to the store
		return
	if not sea.has("sailing"):
		_seat_those_beside(world, defs, e)
		var waiting := 0
		for o in world.living_people():
			if o != e and o.ai.has("raid") and int(o.ai.raid.get("sea", {}).get("helm", -1)) == e.id and not Rafts.aboard(o):
				waiting += 1
		if waiting > 0 and world.time - int(sea.get("boarded", world.time)) < WAIT_MINUTES * Clock.MINUTE:
			return
		sea["sailing"] = 1
	if e.action != null and String(e.action.type) == "walk" and not e.action.path.is_empty():
		return
	if Rafts.walk_to(world, defs, e, land) != "":
		_ashore(world, defs, e, raid)   # no way there by water after all: ashore where they are, on foot


## Off the water (the crew with them), the voyage done or given up: the raid goes on on foot,
## its clock started again.
static func _ashore(world, defs, e, raid: Dictionary) -> void:
	var Rafts = Lazy.l("res://sim/systems/rafts.gd")
	var crew: Array = []
	if Rafts.at_helm(e):
		crew = Rafts.crew_ids(e.ai.raft).duplicate()
		if Rafts.leave(world, defs, e) != "":
			Rafts.land(world, defs, e)
	elif Rafts.aboard(e):
		Rafts.land(world, defs, e)
	raid.erase("sea")
	raid["since"] = world.time
	for cid in crew:
		var o = world.entities.get(int(cid))
		if o != null and o.ai.has("raid"):
			o.ai.raid.erase("sea")
			o.ai.raid["since"] = world.time
	if e.action != null and String(e.action.type) == "walk":
		e.action = null
	e.ai["next_think"] = 0


# --- away from the player ------------------------------------------------------------------------

## Raids.hour_away, for a raider going by water: the voyage an hour at a time, abstract. True
## while it has them (the hour spent); false once they are ashore at the landing (on foot from
## there, this same hour).
static func hour_away(world, defs, e, raid: Dictionary) -> bool:
	var sea: Dictionary = raid.sea
	var s = _moored(world, int(sea.boat))
	if s == null:
		raid.erase("sea")
		return false
	var land := Vector2i(int(sea.land[0]), int(sea.land[1]))
	if not sea.has("eta"):
		var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
		var path: Array = Lazy.l("res://sim/systems/rafts.gd").route_from(world, defs, at, land)
		if path.is_empty() and at != land:
			raid.erase("sea")
			return false
		var per: float = float(defs.config.clock.tile_walk_seconds) * float(Lazy.l("res://sim/systems/rafts.gd").cfg(defs, String(s.type)).get("move_cost", 1.0))
		sea["eta"] = world.time + Clock.HOUR + int(per * float(path.size()))   # an hour to put off, then the water
		if not path.is_empty():   # 0.82b: the heading of its last step, so a long boat run up out of sight lies as it came in
			var before: Vector2i = at if path.size() < 2 else Vector2i(path[path.size() - 2])
			var last := Vector2i(path[path.size() - 1])
			sea["head"] = [signi(last.x - before.x), signi(last.y - before.y)]
	if world.time < int(sea.eta):
		e.t2["activity"] = "travel"
		return true
	if Vector2i(int(s.pos[0]), int(s.pos[1])) != land and world.structure_at(land) == null:
		s["pos"] = [land.x, land.y]   # the longship run up on the bank at the landing
		var head = sea.get("head")
		if head is Array and head.size() == 2 and Lazy.l("res://sim/systems/rafts.gd").long(defs, s) and (int(head[0]) != 0 or int(head[1]) != 0):
			s["face"] = [int(head[0]), int(head[1])]   # Rafts.FACE, whole numbers, as Rafts.moved writes
		world.index_structures(defs)
	e.pos = land if world.map.walkable(land) else e.pos
	raid.erase("sea")
	raid["since"] = world.time
	raid["landed"] = 1   # 0.79: ashore together, a party of their own (Raids.party_of)
	# 0.79 (the designer's Zug's band, who came in one by one): the whole crew steps ashore with the
	# first of them, not each at their own minute of the hour (Raids._with_clock sets them beside).
	var crew := [e]
	for o in world.living_people():
		if o != e and o.tier == 2 and o.ai.has("raid") and o.ai.raid.has("sea") and int(o.ai.raid.sea.get("boat", -1)) == int(sea.boat) \
				and String(o.ai.raid.get("stage", "")) == "going":
			o.ai.raid.erase("sea")
			o.ai.raid["since"] = world.time
			o.ai.raid["landed"] = 1
			o.t2["activity"] = "travel"
			crew.append(o)
	if crew.size() > 1:
		Lazy.l("res://sim/systems/raids.gd")._with_clock(world, defs, crew, e.pos)
	return false
