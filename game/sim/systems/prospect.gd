extends RefCounted
## 0.96: villagers chase ore tales (the designer: "Villagers should chase ore tales"). Tales.gd lets
## villages tell of ore, a third of the tales true; this file is who goes and looks.
##   - **Who sends** (`npc_day`, from Bands.day, live and in a skip): a village whose people carry an
##     ore tale (news kind `ore`) and that would gain from ore (`wants_ore`: someone of it knows
##     smithing, or it has a forge; no ore-tagged ground within the day step's reach of home, its
##     supply of `mine_ore` nil; no deposit known already; not under the no-iron covenant) may send a
##     prospector on a hashed day's chance (CHANCE, FOUND_CHANCE for a tale already found true): at
##     most one out a village, SEASON_MOST a season across the map, one sent a day. Never the player's
##     household: that is the player's choice (they may lead a Prospect band themselves, Talk → Band).
##     The prospector is the steadiest or most curious who is free (Seek.seeker_of), alone.
##   - **Going** (one more trip kind, trip.gd's `prospect`, its `to` "ore:x,y" the tale's spot): in
##     the bubble and the hourly tier a real trip (Trip.set_trip/set_out, Sally's walking, the hourly
##     tier's road); a prospector of a tier-3 village, or in a skip, is settled by the numbers
##     (`settle_far`, the result landing the road's days there and back later: `_land`; at once in a skip).
##   - **There** (`look`, Trip.arrive and Trip.resolve_away alike): ore within LOOK tiles of the spot,
##     and the tale was true. The village learns the deposit (`learn_deposit`: the place entity's
##     `ai.ore`, whole numbers) and its people a fresh, true piece of the tale (`v` 1, `o` the finder's
##     village), which travels by every road news takes, so other villages that hear it may send their
##     own (the goldrush); the prospector digs DIG_HOURS by the numbers when they carry a pickaxe, and
##     brings that ore home. No ore, and the tale is found out: dropped from the village's people (as
##     Tales._found_out does for the player), and the word of it (the trip's news piece, with the
##     spot) travels; a village whose people carry that word won't send to the same spot.
##   - **Mining it** (`known_spot`, `known_supply`): the ore gathering's spot search
##     (AI._nearest_tag_spot) finding no ore in reach asks the deposits the searcher's home knows,
##     nearest first; the day step's supply about a home (Chronicle._supply_for) counts the ore tiles
##     about each known deposit. So a smith practising their craft goes to the deposit to dig.
##   - **The player**: their home learns a deposit the same way, when they see a true tale's spot
##     (Tales.note) or lead a Prospect band to it; their housemates' searches then reach it too.
##
## State, whole numbers and words only (no format change): the place entity's `ai.ore` [[x, y]...];
## the homestead entity's `ai.prospect_n` [season, n] and `ai.prospect_far` [ids]; a far prospector's
## `ai.prospect_far` {x, y, back, p}; the trip's `to` "ore:x,y". Ties and cost: CLAUDE.md "0.96:
## villagers chase ore tales".

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const TRIP := "res://sim/systems/trip.gd"
const NEWS := "res://sim/systems/news.gd"
const TALES := "res://sim/systems/tales.gd"
const SEEK := "res://sim/systems/seek.gd"
const AI := "res://sim/systems/ai.gd"
const COMBAT := "res://sim/systems/combat.gd"
const TROUBLE := "res://sim/systems/trouble.gd"

const KIND := "prospect"
const MINE := "mine_ore"
const ORE := "iron_ore"
const CHANCE := 0.2            # a wanting village's day, hashed
const FOUND_CHANCE := 0.4      # ...when the tale it carries was found true by someone
const SEASON_MOST := 3         # prospectors sent across the map a season
const LOOK := 5                # tiles about the tale's spot looked over
const DIG_HOURS := 3           # a prospector with a pickaxe digs this long at a find
const KNOWN_NEAR := 10         # tiles about a known deposit its ore is looked for
const KNOWN_MOST := 4          # deposits a village keeps in mind (the oldest forgotten)
const NONE := {}
const NO_LIST := []


# --- known deposits ---------------------------------------------------------------------------------

static func _pe(world, pid: String):
	if pid == "" or Places.is_group_home(pid) or not world.place_ids.has(pid):
		return null
	return world.entities.get(int(world.place_ids[pid]))


## The deposits `pid` knows: [[x, y]...] (the place entity's `ai.ore`).
static func known(world, pid: String) -> Array:
	var pe = _pe(world, pid)
	return pe.ai.get("ore", NO_LIST) if pe != null else NO_LIST


static func knows(world, pid: String, at: Vector2i, near := LOOK) -> bool:
	for r in known(world, pid):
		if maxi(absi(int(r[0]) - at.x), absi(int(r[1]) - at.y)) <= near:
			return true
	return false


## `pid` comes to know the deposit at `at` (once; KNOWN_MOST kept).
static func learn_deposit(world, pid: String, at: Vector2i) -> void:
	var pe = _pe(world, pid)
	if pe == null or at.x < 0 or knows(world, pid, at):
		return
	var list: Array = pe.ai.get("ore", []).duplicate()
	list.append([at.x, at.y])
	while list.size() > KNOWN_MOST:
		list.pop_front()
	pe.ai["ore"] = list


## AI._nearest_tag_spot, ore found nowhere in reach: a spot at a deposit `who`'s home knows, the
## nearest to `from` first; (-1, -1) for none.
static func known_spot(world, who, from: Vector2i, pid: String) -> Vector2i:
	var list := known(world, Places.home_id(world, who))
	if list.is_empty():
		return Vector2i(-1, -1)
	var order := list.duplicate()
	order.sort_custom(func(a, b):
		var da := maxi(absi(int(a[0]) - from.x), absi(int(a[1]) - from.y))
		var db := maxi(absi(int(b[0]) - from.x), absi(int(b[1]) - from.y))
		return da < db if da != db else (int(a[0]) < int(b[0]) or (int(a[0]) == int(b[0]) and int(a[1]) < int(b[1]))))
	var A = Lazy.l(AI)
	for r in order:
		var s: Vector2i = A._search_tag_spot(world, Vector2i(int(r[0]), int(r[1])), "ore", pid, KNOWN_NEAR)
		if s.x >= 0:
			return s
	return Vector2i(-1, -1)


## Chronicle._supply_for: `base` with the ore about each deposit the place knows counted for the
## ore gatherings (a copy when anything is added; the cached dict untouched).
static var _supply_memo := {}

static func known_supply(world, defs, place: Dictionary, base: Dictionary) -> Dictionary:
	var list := known(world, String(place.get("id", "")))
	if list.is_empty() or not defs.has("processes", MINE):
		return base
	var key := "%s|%s|%s" % [world.map_id, place.id, str(list)]
	if not _supply_memo.has(key):
		if _supply_memo.size() > 64:
			_supply_memo = {}
		var d: Dictionary = defs.get_def("processes", MINE)
		var per := 0
		for o in d.outputs:
			per += int(o.qty)
		var regrow: float = float(d.get("depletes_source", NONE).get("regrows_after_days", 1.0))
		var tiles := 0
		var Chronicle = Lazy.l("res://sim/systems/chronicle.gd")
		for r in list:
			tiles += int(Chronicle.tag_tiles_within(world, Vector2i(int(r[0]), int(r[1])), "ore", KNOWN_NEAR))
		_supply_memo[key] = int(ceil(tiles * per / maxf(1.0, regrow)))
	var add: int = int(_supply_memo[key])
	if add <= int(base.get(MINE, 0)):
		return base
	var out := base.duplicate()
	out[MINE] = add
	return out


## The ore-tagged tile nearest `at` within `r` (Chebyshev), or (-1, -1).
static func ore_near(world, at: Vector2i, r := LOOK) -> Vector2i:
	var m = world.map
	var best := Vector2i(-1, -1)
	var bd := 1 << 30
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var p := at + Vector2i(dx, dy)
			if not m.in_bounds(p) or not m.has_tag(p, "ore"):
				continue
			var d := dx * dx + dy * dy
			if d < bd or (d == bd and (p.y < best.y or (p.y == best.y and p.x < best.x))):
				best = p
				bd = d
	return best


# --- the tales ------------------------------------------------------------------------------------

static func _is_tale(it: Dictionary) -> bool:
	return String(it.get("k", "")) == "ore" and int(it.get("x", -1)) >= 0


## Whether any of `folk` carries word that a prospector found nothing at (x, y).
static func found_false(folk: Array, x: int, y: int) -> bool:
	for f in folk:
		for it in f.ai.get("news", NO_LIST):
			if String(it.get("k", "")) == "trip" and String(it.get("o", "")) == KIND and String(it.get("s", "")) == "nothing" \
					and int(it.get("x", -1)) == x and int(it.get("y", -1)) == y:
				return true
	return false


## The ore tales `e` carries worth going after: fresh, not found false by word their home carries,
## not of a deposit their home knows. Nearest home first.
static func tales_of(world, defs, e) -> Array:
	var out := []
	var News = Lazy.l(NEWS)
	var home := Places.home_id(world, e)
	var folk: Array = Places.members(world, home) if home != "" and not Places.is_group_home(home) else [e]
	var c: Vector2i = Places.area(world, home).get_center() if home != "" and world.place_ids.has(home) else (e.pos if e.pos != null else Vector2i.ZERO)
	for it in e.ai.get("news", NO_LIST):
		if not _is_tale(it) or not News.fresh(world, it):
			continue
		var x := int(it.x)
		var y := int(it.y)
		if knows(world, home, Vector2i(x, y)) or found_false(folk, x, y):
			continue
		out.append(it)
	out.sort_custom(func(a, b):
		var da: int = Lazy.l(COMBAT).dist(c, Vector2i(int(a.x), int(a.y)))
		var db: int = Lazy.l(COMBAT).dist(c, Vector2i(int(b.x), int(b.y)))
		return da < db if da != db else (int(a.x) < int(b.x) or (int(a.x) == int(b.x) and int(a.y) < int(b.y))))
	return out


static func _to(it: Dictionary) -> String:
	return "ore:%d,%d" % [int(it.x), int(it.y)]


## The tale's spot from a trip's `to` "ore:x,y".
static func spot_of(to: String) -> Vector2i:
	if not to.begins_with("ore:"):
		return Vector2i(-1, -1)
	var xy := to.trim_prefix("ore:").split(",")
	return Vector2i(xy[0].to_int(), xy[1].to_int()) if xy.size() == 2 else Vector2i(-1, -1)


## Words for where: "near Ashby".
static func near_words(world, it: Dictionary) -> String:
	var p := String(it.get("p", ""))
	return ("near " + Places.label(world, p)) if p != "" and world.place_ids.has(p) else "out in the wilds"


## Trip.targets for `prospect`: a row an ore tale `e` carries: {to, nm, x, y, d}.
static func targets(world, defs, e) -> Array:
	var out := []
	for it in tales_of(world, defs, e):
		var at := Vector2i(int(it.x), int(it.y))
		var go := at if world.map.walkable(at) else Places.free_beside(world, Rect2i(at, Vector2i.ONE), e.pos)
		if go.x < 0:
			continue
		out.append({"to": _to(it), "nm": near_words(world, it), "x": go.x, "y": go.y, "d": Lazy.l(COMBAT).dist(e.pos, go)})
	return out


# --- who sends ---------------------------------------------------------------------------------------

## Whether `pid` would gain from ore: a smith or a forge, no ore within the day's reach of home, no
## deposit known, not under the no-iron covenant.
static func wants_ore(world, defs, place: Dictionary) -> bool:
	var pid := String(place.id)
	var folk: Array = Places.members(world, pid)
	if folk.size() < 2 or not known(world, pid).is_empty() or not defs.has("processes", MINE):
		return false
	if Lazy.l("res://sim/systems/covenant.gd").of(world, pid) == "no_iron":
		return false
	var smith: bool = folk.any(func(m): return m.id != world.pc and float(m.skills.get("smithing", 0.0)) >= 1.0)
	if not smith and Lazy.l("res://sim/systems/smithing.gd").forge_at(world, defs, Places.area(world, pid)) == null:
		return false
	return int(Lazy.l("res://sim/systems/chronicle.gd")._supply_for(world, defs, place).get(MINE, 0)) <= 0


## Whether `pid` has a prospector out (a trip, or one settled by the numbers).
static func out_from(world, pid: String) -> bool:
	var Trip = Lazy.l(TRIP)
	for g in Trip.trips(world):
		var tr: Dictionary = Trip.state(g)
		if String(tr.get("k", "")) == KIND and String(tr.get("p", "")) == pid:
			return true
	var h = Trip._home(world)
	for id in (h.ai.get("prospect_far", NO_LIST) if h != null else NO_LIST):
		var l = world.entities.get(int(id))
		if l != null and String(l.ai.get("prospect_far", NONE).get("p", "")) == pid:
			return true
	return false


static func _season(world, defs) -> int:
	return Clock.day(world.time) / maxi(1, int(defs.config.calendar.season_days))


## Once a day: perhaps one village sends a prospector. Returns the prospector, or null.
static func npc_day(world, defs):
	if not defs.has("groups", "trip"):
		return null
	var Trip = Lazy.l(TRIP)
	var h = Trip._home(world)
	if h == null:
		return null
	var s := _season(world, defs)
	var sn: Array = h.ai.get("prospect_n", [s, 0])
	if int(sn[0]) == s and int(sn[1]) >= SEASON_MOST:
		return null
	var d := Clock.day(world.time)
	var pc_home := Places.home_id(world, world.pc_entity()) if world.entities.has(int(world.pc)) else ""
	for p in world.map.places:
		var pid := String(p.id)
		if pid == pc_home or not world.place_ids.has(pid):
			continue
		var roll := absi(hash([pid, d, KIND])) % 1000
		if roll >= roundi(FOUND_CHANCE * 1000.0):
			continue   # (not today: the cheap test first)
		if not wants_ore(world, defs, p) or out_from(world, pid):
			continue
		var l = Lazy.l(SEEK).seeker_of(world, defs, pid)
		if l == null:
			continue
		var tales := tales_of(world, defs, l)
		if tales.is_empty():
			continue
		var it: Dictionary = tales[0]
		if int(it.get("v", 0)) != 1 and roll >= roundi(CHANCE * 1000.0):
			continue   # (a tale nobody has found true: the lower chance)
		var ok := false
		if world.skipping or l.tier == 3:
			ok = settle_far(world, defs, l, it)
		else:
			ok = start_npc(world, defs, l, _to(it))
		if ok:
			h.ai["prospect_n"] = [s, (int(sn[1]) if int(sn[0]) == s else 0) + 1]
			return l
	return null


## A real trip (the bubble, the hourly tier): the prospector sets it and sets out alone. True when out.
static func start_npc(world, defs, l, to: String) -> bool:
	var Trip = Lazy.l(TRIP)
	if Trip.set_trip(world, defs, l, KIND, to) != "":
		return false
	if Trip.set_out(world, defs, l) != "":
		Trip.finish(world, defs, Trip.band_of(world, l), "called_off")
		return false
	return true


# --- there -----------------------------------------------------------------------------------------

## Trip.arrive and Trip.resolve_away for `prospect`: the spot looked over; the trip over, found or not.
static func look(world, defs, g, leader) -> void:
	var Trip = Lazy.l(TRIP)
	var tr: Dictionary = Trip.state(g)
	var tale := spot_of(String(tr.get("to", "")))
	var home := String(tr.get("p", ""))
	var at := ore_near(world, tale) if tale.x >= 0 else Vector2i(-1, -1)
	if at.x >= 0:
		var got := _dig(world, defs, leader, at)
		found(world, defs, leader, home, tale, at)
		Trip.finish(world, defs, g, "found", {"x": tale.x, "y": tale.y, "ore": got})
	else:
		nothing(world, defs, leader, home, tale)
		Trip.finish(world, defs, g, "nothing", {"x": tale.x, "y": tale.y})


## A prospector with a pickaxe digs DIG_HOURS at the find, by the numbers (where they stand kept):
## the ore got. Never the player (their digging is theirs).
static func _dig(world, defs, l, at: Vector2i) -> int:
	if l == null or l.id == world.pc or not defs.has("processes", MINE) or not Lazy.l(AI).could_do(world, defs, l, MINE):
		return 0
	var spot: Vector2i = Lazy.l(AI)._search_tag_spot(world, at, "ore", MINE, KNOWN_NEAR)
	if spot.x < 0:
		return 0
	var before := Inventory.count(l.inventory, ORE)
	var was = l.pos
	var Tiers = Lazy.l("res://sim/systems/tiers.gd")
	for h in DIG_HOURS:
		Tiers._work_hour(world, defs, l, MINE, spot, false)
	l.pos = was
	l.t2.erase("work")
	l.t2.erase("spot")
	return maxi(0, Inventory.count(l.inventory, ORE) - before)


## A true tale: the village knows the deposit, and its people a fresh, true word of it.
static func found(world, defs, l, home: String, tale: Vector2i, at: Vector2i) -> void:
	learn_deposit(world, home, at)
	var News = Lazy.l(NEWS)
	var it := {"k": "ore", "p": News._nearest_place(world, tale), "t": world.time, "x": tale.x, "y": tale.y, "v": 1, "o": home}
	var folk: Array = Places.members(world, home) if home != "" and world.place_ids.has(home) else []
	if l != null and not l in folk:
		folk.append(l)
	for m in folk:
		News.learn(world, m, it)
	if l != null and l.id == world.pc:
		_drop_noted(world, tale)


## A false tale, found out: dropped from the village's people (the player's by Tales._found_out).
static func nothing(world, defs, l, home: String, tale: Vector2i) -> void:
	var folk: Array = Places.members(world, home) if home != "" and world.place_ids.has(home) else []
	if l != null and not l in folk:
		folk.append(l)
	for m in folk:
		if m.id == world.pc:
			Lazy.l(TALES)._found_out(world, defs, m, [tale.x, tale.y, "ore", 1, ""])
			_drop_noted(world, tale)
			continue
		var news: Array = m.ai.get("news", NO_LIST)
		if news.any(func(it): return _is_tale(it) and int(it.x) == tale.x and int(it.y) == tale.y):
			m.ai["news"] = news.filter(func(it): return not (_is_tale(it) and int(it.x) == tale.x and int(it.y) == tale.y))


static func _drop_noted(world, tale: Vector2i) -> void:
	var home = world.entities.get(world.homestead)
	if home == null or not home.ai.has(Lazy.l(TALES).KEY):
		return
	home.ai[Lazy.l(TALES).KEY] = home.ai[Lazy.l(TALES).KEY].filter(func(r): return not (int(r[0]) == tale.x and int(r[1]) == tale.y and String(r[2]) == "ore"))


# --- by the numbers --------------------------------------------------------------------------------

## A prospector of a tier-3 village, or in a skip: away the road's days there and back (`back`), the
## result landing then (at once in a skip). True when sent.
static func settle_far(world, defs, l, it: Dictionary) -> bool:
	var Trip = Lazy.l(TRIP)
	var h = Trip._home(world)
	var home := Places.home_id(world, l)
	var tale := Vector2i(int(it.x), int(it.y))
	var from: Vector2i = l.pos if l.pos != null else Places.area(world, home).get_center()
	var pace: float = maxf(1.0, float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, l)))
	var road := ceili(float(Lazy.l(COMBAT).dist(from, tale)) / pace / 10.0)   # (ten hours' walking a day)
	l.ai["prospect_far"] = {"x": tale.x, "y": tale.y, "back": world.time + maxi(1, 2 * road) * Clock.DAY, "p": home, "nm": near_words(world, it)}
	var ids: Array = h.ai.get("prospect_far", []).duplicate()
	ids.append(int(l.id))
	h.ai["prospect_far"] = ids
	world.record("trip_out", [l.id], {"k": KIND, "nm": near_words(world, it), "n": 0, "to": _to(it), "si": -1, "place": home, "away": 1}, false)
	if world.skipping:
		_land(world, defs, l)
	return true


## Prospectors settled by the numbers whose time has come: their result lands.
static func far_due(world, defs) -> void:
	var h = Lazy.l(TRIP)._home(world)
	if h == null or not h.ai.has("prospect_far"):
		return
	for id in h.ai.prospect_far.duplicate():
		var l = world.entities.get(int(id))
		if l == null or not l.alive or not l.ai.has("prospect_far"):
			_drop_far(world, int(id))
			if l != null:
				l.ai.erase("prospect_far")
			continue
		if world.time >= int(l.ai.prospect_far.get("back", 0)):
			_land(world, defs, l)


static func _drop_far(world, id: int) -> void:
	var h = Lazy.l(TRIP)._home(world)
	var ids: Array = h.ai.get("prospect_far", []).duplicate()
	ids.erase(id)
	ids.erase(float(id))
	if ids.is_empty():
		h.ai.erase("prospect_far")
	else:
		h.ai["prospect_far"] = ids


## A reckoned prospector's result: as `look`, the word of it a trip's (`trip_over`, `away` 1).
static func _land(world, defs, l) -> void:
	var f: Dictionary = l.ai.get("prospect_far", NONE)
	l.ai.erase("prospect_far")
	_drop_far(world, int(l.id))
	var tale := Vector2i(int(f.get("x", -1)), int(f.get("y", -1)))
	var home := String(f.get("p", Places.home_id(world, l)))
	var at := ore_near(world, tale) if tale.x >= 0 else Vector2i(-1, -1)
	var data := {"k": KIND, "nm": String(f.get("nm", "")), "n": 0, "lost": 0, "place": home, "x": tale.x, "y": tale.y, "away": 1}
	if at.x >= 0:
		data["ore"] = _dig(world, defs, l, at)
		found(world, defs, l, home, tale, at)
		data["outcome"] = "found"
	else:
		nothing(world, defs, l, home, tale)
		data["outcome"] = "nothing"
	world.record("trip_over", [l.id], data, false)


## Once a day (Bands.day): the prospectors settled by the numbers that are due, then perhaps a new one.
static func day(world, defs) -> void:
	far_due(world, defs)
	npc_day(world, defs)
