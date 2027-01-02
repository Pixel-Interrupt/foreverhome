extends RefCounted
## Culture War (0.78; docs/ROADMAP.md "## 0.78 Culture War", agreed with the designer: "like Civ's
## peaceful annexing, where you spread culture until your borders envelop theirs. A big town with
## amenities draws settlers and can 'eat' a tiny neighbour").
##
## **Draw** (`day`, once a game day, from figures the game already keeps): one figure a village,
## the sum of five parts, each with a ceiling (DRAW_MOST 140 in all):
##  - people: PER_HEAD a head (to HEADS_MOST);
##  - kinds of building (amenities): PER_KIND each different kind it has built (`Places.grows`'s
##    buildings, in `Places.in_area`'s cached list; fields count as plantings), to KINDS_MOST;
##  - wealth: WEALTH_PER_DOUBLING a doubling of (1 + wealth / WEALTH_UNIT) (Prosperity's wealth, noted
##    when the storyteller's day reads it: `note_wealth`), to WEALTH_MOST;
##  - food: a point each FOOD_DAYS_PER_POINT days of food a head in its stores, to FOOD_MOST;
##  - plantings: PER_PLANTING each field, young planting and tile its plantings grew into
##    (`Work.work_out`'s list on the homestead entity), to PLANTINGS_MOST.
## **The border**: the grown area (0.72, `Places.grow_areas`, which 0.77's burning shrinks) out by
## `reach` tiles on every side, kept to the map. Reach heads for round(REACH_PER_DRAW x draw), at
## most REACH_MOST, creeping GROW_A_DAY tiles out a day and pulling back SHRINK_A_DAY (famine,
## burning, people gone). An enclave or a quarter keeps none (its border is its ground).
##
## **Eating a village** (the pair's day, in the map's order): when A's border covers COVER of B's
## ground (its grown area) and A draws RATIO x B's, A's head chooses: eat them or let them be (not
## within FIRST_DAYS of a new world, nor while a pact binds them, nor within ASK_REST_DAYS of the
## pair's last choice or LET_BE_DAYS of a letting be). Let be, B is an **enclave**. Eaten, B's head
## chooses: **rebel** (a village feud: the two heads hold hot grudges against each other at once,
## Grudges' own day acts on them, and raids between them cost no regard: `feuding`) or **accept**
## (B is a **quarter** of A: its houses and stores stay, `Trouble.decider` of B is A's head, and each
## of B's people stays or leaves: misfits by Bent leave for the village that suits them). A rebellion
## ends with a pact between them, a fight A wins that brings B's head to yield, or the draw shifting.
## A quarter breaks away when its people turn against A's head (their mean regard under TURN_AT) or
## A's draw falls below the quarter's own; its most respected person leads it out.
## An NPC head decides by fit (Bent), fighters on each side (Pacts.strength) and temper; the player,
## when they head A or B, by a petition (kind "culture"); a member, the player included, gets the
## stay-or-leave choice as one. Nothing of the player's is decided in a skip (it waits).
##
## **Warning**: news of a border creeping toward home (News kind "border") reaches B's people when it
## will close round them within WARN_DAYS at its pace.
##
## **Benefits** (each read where it already was): band camps keep their berth from the border
## (Groups.footprints), wolves don't come inside one (Animals.spawn_pack), settlers weigh draw
## (Moving's ties and pull, Chronicle's migrants), traders call oftener at a home of great draw
## (Far.day), a neighbour in reach leans toward a pact or a levy (Pacts.weigh, Defend.npc_choice),
## strained land heals faster (Strain.day) and worked ground rests inside a border (Land), and a
## head whose border grows makes a name (Repute: `realm_builder`).
##
## State (whole numbers, on each place entity's `ai.cw`; no format bump): d (draw), w (its slow mean:
## the trend), r (reach), f [people, kinds, wealth, food, plantings] (points), wl (wealth), rm (the
## reach's high mark, by tens), of (the place it is a quarter of), qt (since), rb {on, t, w, seen}
## (rebelling), lb {place: when let be}, enc (the place it is an enclave in), ask {place: when chosen},
## wn {place: when warned}, bk {from, t} (broke away), ap (the player still to be asked: the place).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")

const KEY := "cw"
const NONE := {}

# --- draw -----------------------------------------------------------------------------------------
const PER_HEAD := 3.0
const HEADS_MOST := 45.0
const PER_KIND := 1.5
const KINDS_MOST := 30.0
const WEALTH_UNIT := 1000.0
const WEALTH_PER_DOUBLING := 5.0
const WEALTH_MOST := 25.0
const FOOD_DAYS_PER_POINT := 5.0
const FOOD_MOST := 20.0
const PER_PLANTING := 0.5
const PLANTINGS_MOST := 20.0
# 0.88 (roads tie to needs): a sixth part, the village's roads (Paths.roads, once a day): PAVED_DRAW at
# its paths about home laid in full (`pv` 100), JOINED_DRAW while a road joins it to another village
# (`rj`). Only a village's day has it: a spot in the wilds (Strike Out's `score`) has no roads yet.
# Ties and cost: the paths layer, read once a day with the draw (Paths.roads); nothing a tick.
const PAVED_DRAW := 3.0
const JOINED_DRAW := 2.0
const ROADS_MOST := PAVED_DRAW + JOINED_DRAW
const DRAW_MOST := 140.0
const FACTORS := ["people", "kinds", "wealth", "food", "plantings", "roads"]
const MOSTS := [HEADS_MOST, KINDS_MOST, WEALTH_MOST, FOOD_MOST, PLANTINGS_MOST, ROADS_MOST]

# --- the border -------------------------------------------------------------------------------------
const REACH_PER_DRAW := 0.35   # tiles of reach a point of draw
const REACH_MOST := 50
const DRAW_DAYS := 7          # 1.7: a village's draw is worked out every so many days
const GROW_A_DAY := 2
const SHRINK_A_DAY := 3

# --- eating -----------------------------------------------------------------------------------------
const COVER := 0.6             # "most of B's ground"
const RATIO := 1.5             # "well above": A's draw at least this x B's
const FIRST_DAYS := 14         # a new world's grace
const ASK_REST_DAYS := 7       # a pair's choices at most once a week
const LET_BE_DAYS := 28        # a letting be holds this long before A's head may be asked again
const WARN_DAYS := 4           # news comes when the border will close in within this many days
const WARN_REST_DAYS := 20
const DRAWN_COVER := 0.15      # the Realm's "drawn toward X": this much of its ground inside X's border
const PETITION_HOURS := 48
const REBEL_HEAT := 60.0       # the rebellion's grudges: past Grudges' act_at, so acted on
const MISFIT_LEAVE := -0.1     # a person this far from A's ways leaves when A eats their village
const TURN_AT := -20.0         # a quarter whose people think this little of A's head breaks away
const BROKE_SHOWN_DAYS := 30
const RENOWN_STEP := 10        # tiles of reach a "border grew" deed

# --- benefits ---------------------------------------------------------------------------------------
const PULL_MOST := 0.15        # Moving: at full draw (ties at home, pull elsewhere)
const SETTLE_LEAST := 0.5      # Chronicle's migrants: x this at no draw...
const SETTLE_MOST := 1.5       # ...to this at full draw
const TRADER_MOST := 0.5       # Far: traders call up to this much oftener at a home of full draw
const PACT_LEAN := 0.5         # Pacts.weigh: one village within the other's border
const LEVY_LEAN := 0.3         # Defend.npc_choice: the called village within the threatened one's border
const HEAL_MOST := 1.0         # Strain: heals up to (1 + this) x as fast at the full reach
const LAND_REST := 0.9         # Land: worked ground inside a border keeps this of its pressure a day

## Tools: time spent in `day` (microseconds) and days run.
static var STATS := {"us": 0, "days": 0, "most": 0}


# --- reading -----------------------------------------------------------------------------------------

static func _pe(world, pid: String):
	return world.entities.get(int(world.place_ids.get(pid, -1)))


static func state(world, pid: String) -> Dictionary:
	var pe = _pe(world, pid)
	return pe.ai.get(KEY, NONE) if pe != null else NONE


static func _st(pe) -> Dictionary:
	if not pe.ai.has(KEY):
		pe.ai[KEY] = {}
	return pe.ai[KEY]


static func draw(world, pid: String) -> int:
	return int(state(world, pid).get("d", 0))


static func reach(world, pid: String) -> int:
	return int(state(world, pid).get("r", 0))


## The place `pid` is a quarter of ("" for none).
static func quarter_of(world, pid: String) -> String:
	return String(state(world, pid).get("of", ""))


## The place `pid` rebels against ("" for none).
static func rebelling(world, pid: String) -> String:
	return String(state(world, pid).get("rb", NONE).get("on", ""))


## The place `pid` is an enclave in ("" for none).
static func enclave_in(world, pid: String) -> String:
	return String(state(world, pid).get("enc", ""))


## Whether raids between the two places are a feud (a rebellion either way): no regard lost for them.
static func feuding(world, a: String, b: String) -> bool:
	if a == "" or b == "" or a == b:
		return false
	return rebelling(world, a) == b or rebelling(world, b) == a


## A place's border: its grown area out by its reach, kept to the map.
static func border(world, pid: String) -> Rect2i:
	var a := Places.area(world, pid)
	if a.size == Vector2i.ZERO:
		return a
	var r := reach(world, pid)
	if r <= 0:
		return a
	return a.grow(r).intersection(Rect2i(0, 0, int(world.map.width), int(world.map.height)))


## 0.96 (the designer: "influence borders push on each other rather than overlap"): the border as it
## is drawn and felt (the map's dotted line, "home" reaching out to it): `border`, pushed back where a
## neighbour's would overlap it, the two meeting halfway across the gap between their grounds, on the
## axis they lie apart most along (a quarter and the village that took it in don't push). Never in
## past a village's own ground. What a reach does in the sim (culture's pull, covenant bounds, camps
## kept off, hunters) still reads the whole `border`: this is where the lines meet, not who holds sway.
## Cost: the places' borders once a game hour (cached with `borders`), a few comparisons each.
static var _shown_key := []
static var _shown := {}

static func shown_border(world, pid: String) -> Rect2i:
	var k := [world.get_instance_id(), world.time / Clock.HOUR, _rev, world.map.places.size() if world.map != null else 0]
	if k != _shown_key:
		_shown_key = k
		_shown = {}
	if _shown.has(pid):
		return _shown[pid]
	var mine := border(world, pid)
	var a := Places.area(world, pid)
	if a.size == Vector2i.ZERO or mine == a:
		_shown[pid] = mine
		return mine
	for pl in world.map.places:
		var q := String(pl.id)
		if q == pid or quarter_of(world, q) == pid or quarter_of(world, pid) == q:
			continue
		var b := Places.area(world, q)
		if b.size == Vector2i.ZERO:
			continue
		var theirs := border(world, q)
		if not theirs.intersects(mine):
			continue
		mine = push(mine, a, b)
	_shown[pid] = mine
	return mine


## `mine` (a border about the ground `a`) cut back to halfway across the gap to the ground `b`, on
## the axis `a` and `b` lie apart most along; unchanged where the grounds touch on both.
static func push(mine: Rect2i, a: Rect2i, b: Rect2i) -> Rect2i:
	var gx := maxi(b.position.x - a.end.x, a.position.x - b.end.x)
	var gy := maxi(b.position.y - a.end.y, a.position.y - b.end.y)
	if gx < 0 and gy < 0:
		return mine
	var x0 := mine.position.x
	var y0 := mine.position.y
	var x1 := mine.end.x
	var y1 := mine.end.y
	if gx >= gy:
		if a.end.x <= b.position.x:
			x1 = mini(x1, maxi(a.end.x, a.end.x + gx / 2))
		else:
			x0 = maxi(x0, mini(a.position.x, b.end.x + gx / 2))
	else:
		if a.end.y <= b.position.y:
			y1 = mini(y1, maxi(a.end.y, a.end.y + gy / 2))
		else:
			y0 = maxi(y0, mini(a.position.y, b.end.y + gy / 2))
	return Rect2i(x0, y0, maxi(0, x1 - x0), maxi(0, y1 - y0))


## How much of `b`'s ground (its grown area) lies inside `a`'s border (0..1).
static func cover(world, a: String, b: String) -> float:
	return _cover(border(world, a), Places.area(world, b))


static func _cover(bd: Rect2i, ground: Rect2i) -> float:
	var n := ground.size.x * ground.size.y
	if n <= 0 or not bd.intersects(ground):
		return 0.0
	var i := bd.intersection(ground)
	return float(i.size.x * i.size.y) / float(n)


## Whether a tile lies inside any village's border (band camps keep out).
static func inside(world, p: Vector2i) -> bool:
	for r in borders(world):
		if (r as Rect2i).has_point(p):
			return true
	return false


## How far into its border a village keeps hunters off (a share of its reach). The lead's call
## at the merge (more teeth): wolves still come up in the outer half of a big border.
const HUNTERS_KEPT := 0.5

## Whether wolves and other hunters keep off this tile: within half a village's reach.
static func hunters_kept(world, p: Vector2i) -> bool:
	borders(world)
	for r in _inner:
		if (r as Rect2i).has_point(p):
			return true
	return false


static var _borders_key := []
static var _borders := []
static var _inner := []
static var _rev := 0   # bumped whenever a reach or a quarter changes (the day; touch())


static func rev() -> int:
	return _rev


static func touch() -> void:
	_rev += 1

## (speed: asked by every camp spot a band weighs, and each wolf's try) every lived place's border, or
## its area while it has no reach; kept for the game hour.
static func borders(world) -> Array:
	if world.map == null:
		return []
	var k := [world.get_instance_id(), world.time / Clock.HOUR, _rev]
	if k == _borders_key:
		return _borders
	var out := []
	var inner := []
	for pl in world.map.places:
		var pe = _pe(world, String(pl.id))
		var a := Places.area(world, String(pl.id))
		if pe == null or int(pe.ai.get(KEY, NONE).get("r", 0)) <= 0:
			out.append(a)
			inner.append(a)
		else:
			out.append(border(world, String(pl.id)))
			inner.append(a.grow(int(reach(world, String(pl.id)) * HUNTERS_KEPT)) if a.size != Vector2i.ZERO else a)
	_borders_key = k
	_borders = out
	_inner = inner
	return out


## The living people of a place (not traders or the dead walking).
static func people(world, pid: String) -> Array:
	return Places.members(world, pid).filter(func(m): return m.kind == "person" and m.alive and not m.ai.has("trader") and not m.ai.has("undead"))


static func _lived(world, pid: String) -> bool:
	if pid == "" or not world.place_ids.has(pid) or Places.is_group_home(pid):
		return false
	for m in Places.members(world, pid):
		if m.kind == "person" and m.alive and not m.ai.has("trader") and not m.ai.has("undead"):
			return true
	return false


static func _head(world, defs, pid: String):
	return Lazy.l("res://sim/systems/trouble.gd").decider(world, defs, pid)


# --- draw ----------------------------------------------------------------------------------------------

## The storyteller's day has worked out the place's wealth (Trouble.note_day): kept for the draw.
static func note_wealth(world, pid: String, wealth: float) -> void:
	var pe = _pe(world, pid)
	if pe != null:
		_st(pe)["wl"] = roundi(wealth)


static var _plant_src = null      # the homestead entity's worked-out list last read
static var _plant_n := 0          # how far
static var _plant_to := {}        # "x,y" -> what it became, the last word for the tile
static var _plant_into := {}      # terrain ids plantings grow into
static var _plant_defs = null
static var _plant_pts := []       # (speed) the tiles whose last word is a planting's, worked out when the list grows


## Tiles in `area` the plantings grew into (woods, thickets) and still are, from Work.work_out's list.
static func _planted_in(world, defs, area: Rect2i) -> int:
	var home = world.entities.get(world.homestead)
	if home == null:
		return 0
	var list: Array = home.ai.get("worked", [])
	if _plant_defs != defs:
		_plant_defs = defs
		_plant_into = {}
		for sid in defs.ids("structures"):
			var g = defs.get_def("structures", sid).get("grows")
			if g is Dictionary and String(g.get("into", "")) != "":
				_plant_into[String(g.into)] = true
		_plant_src = null
	if not is_same(_plant_src, list) or _plant_n > list.size():
		_plant_src = list
		_plant_n = 0
		_plant_to = {}
	if _plant_n < list.size():
		for i in range(_plant_n, list.size()):
			var bits := String(list[i]).split(",")
			if bits.size() == 3:
				_plant_to[bits[0] + "," + bits[1]] = bits[2]
		_plant_n = list.size()
		_plant_pts = []
		for k in _plant_to:
			if _plant_into.has(_plant_to[k]):
				var bits := String(k).split(",")
				_plant_pts.append(Vector2i(int(bits[0]), int(bits[1])))
	var n := 0
	for p in _plant_pts:
		if area.has_point(p):
			n += 1
	return n


static var _sort := {}
static var _sort_defs = null

## The parts of a place's draw now: [people, kinds, wealth, food, plantings] in points (floats).
static func parts(world, defs, pid: String, folk: Array) -> Array:
	if folk.is_empty():
		return [0.0, 0.0, 0.0, 0.0, 0.0]
	var area := Places.area(world, pid)
	var counts := ground_counts(world, defs, Places.in_area(world, area), area)
	var st := state(world, pid)
	var wealth: float = float(st.get("wl", -1))
	if wealth < 0.0:
		wealth = float(Lazy.l("res://sim/systems/prosperity.gd").of(world, defs, pid).wealth)
		var pe = _pe(world, pid)
		if pe != null:
			_st(pe)["wl"] = roundi(wealth)
	var per := float(Lazy.l("res://sim/systems/raids.gd").per_day_food(defs))
	var days: float = float(Places.food_days(world, defs, pid, per).days)
	return score(folk.size(), int(counts[0]), wealth, days, int(counts[1]))


## 0.83 (sim/systems/strikeout.gd): the one rule a village's draw and a spot in the wilds share. From
## structures (a place's in_area list, or the spot's ground): [kinds of building, plantings], the
## plantings with the tiles plantings grew into within `area`.
static func ground_counts(world, defs, structures: Array, area: Rect2i) -> Array:
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var kinds := {}
	var plants := 0
	if _sort_defs != defs:
		_sort_defs = defs
		_sort = {}
	for s in structures:
		var t := String(s.type)
		var k = _sort.get(t)
		if k == null:   # 1 a planting (a field, a young tree or bush), 2 a kind of building, 0 neither
			k = 1 if Farming.is_field(defs, s) else (2 if not Places.grows(defs, t).is_empty() else (1 if defs.get_def("structures", t).has("grows") else 0))
			_sort[t] = k
		if k == 1:
			plants += 1
		elif k == 2:
			kinds[t] = true
	plants += _planted_in(world, defs, area)
	return [kinds.size(), plants]


## 0.83: the five parts in points (floats) from their figures: heads, kinds of building, wealth, days
## of food a head, plantings. Each to its ceiling.
static func score(heads: int, kinds: int, wealth: float, food_days: float, plants: int) -> Array:
	return [minf(HEADS_MOST, PER_HEAD * heads),
			minf(KINDS_MOST, PER_KIND * kinds),
			minf(WEALTH_MOST, WEALTH_PER_DOUBLING * log(1.0 + maxf(0.0, wealth) / WEALTH_UNIT) / log(2.0)),
			minf(FOOD_MOST, maxf(0.0, food_days) / FOOD_DAYS_PER_POINT),
			minf(PLANTINGS_MOST, PER_PLANTING * plants)]


## 0.97: the wealth part's curve in words: "5 at 1,000 worth, 10 at 3,000, 15 at 7,000, up to 25".
static func wealth_steps() -> String:
	var bits := PackedStringArray()
	var n := 1
	while WEALTH_PER_DOUBLING * n < WEALTH_MOST and n <= 3:
		bits.append("%d at %s%s" % [int(WEALTH_PER_DOUBLING * n), _thousands(int(WEALTH_UNIT * (pow(2.0, n) - 1.0))), " worth" if n == 1 else ""])
		n += 1
	return ", ".join(bits) + ", up to %d" % int(WEALTH_MOST)


static func _thousands(v: int) -> String:
	var s := str(v)
	return (s.left(s.length() - 3) + "," + s.right(3)) if s.length() > 3 else s


## 0.83: the draw the parts make: each part rounded, then summed (as the day keeps it).
static func total(f: Array) -> int:
	var d := 0
	for x in f:
		d += roundi(float(x))
	return d


## 0.88: the roads part of a village's draw, in points, from Paths.roads' paved (0..100) and joined (0/1).
static func roads_part(paved: int, joined: int) -> float:
	return PAVED_DRAW * clampf(float(paved) / 100.0, 0.0, 1.0) + (JOINED_DRAW if joined > 0 else 0.0)


## 0.88: how well paved a village's ground is, 0..100, as its day found it (Paths.roads; 0 before).
static func paved(world, pid: String) -> int:
	return int(state(world, pid).get("pv", 0))


static func target_reach(d: int) -> int:
	return mini(REACH_MOST, roundi(REACH_PER_DRAW * float(d)))


# --- the day --------------------------------------------------------------------------------------------

## Once a game day (Night's job "culture" at 00:13 live; Chronicle.day in a skip; Sim._day_turn).
## 1.7 (village_stutter; the designer agreed): what a village draws is worked out every DRAW_DAYS days, and
## its border goes on creeping toward that day by day between.
static func day(world, defs, whole := true) -> void:
	if defs == null or world.map == null or world.map.places.is_empty() or String(world.map.id).begins_with("arena"):
		return
	var t0 := Time.get_ticks_usec()
	var lived := {}
	var weigh: bool = Clock.day(world.time) % DRAW_DAYS == 0
	var roads = null
	for pl in world.map.places:
		var pid := String(pl.id)
		var pe = _pe(world, pid)
		if pe == null:
			continue
		var folk := people(world, pid)
		var st := _st(pe)
		var d := int(st.get("d", 0))
		if weigh or not st.has("d") or folk.is_empty() != (int((st.get("f", [0]) as Array)[0]) == 0):   # (and a village new, settled, or left)
			if roads == null:
				roads = Lazy.l("res://sim/systems/paths.gd").roads(world, defs)   # 0.88: [paved 0..100, joined 0/1] a place
			d = _weigh(world, defs, pid, folk, st, roads.get(pid, [0, 0]))
		elif _mine(world, pid):   # (a path the player lays is felt the next day, not the next week)
			st["pv"] = Lazy.l("res://sim/systems/paths.gd").paved_about(world, defs, Rect2i(pl.area))
		st["w"] = int(st.get("w", d)) + roundi(float(d - int(st.get("w", d))) / 4.0)   # (day by day, as it was: what `trend` is read from)
		var want := 0 if (folk.is_empty() or String(st.get("of", "")) != "" or String(st.get("enc", "")) != "") else target_reach(d)
		var r := int(st.get("r", 0))
		r = mini(want, r + GROW_A_DAY) if want > r else maxi(want, r - SHRINK_A_DAY)
		st["r"] = r
		if not folk.is_empty():
			lived[pid] = folk
			if not st.has("rm"):   # (a world from before borders: catching up to the border it has earned is no deed)
				st["rm"] = (target_reach(d) / RENOWN_STEP) * RENOWN_STEP
			var mark := int(st.get("rm", 0))
			if r >= mark + RENOWN_STEP:
				st["rm"] = (r / RENOWN_STEP) * RENOWN_STEP
				var h = _head(world, defs, pid)
				if h != null and mark > 0:   # (the first ten tiles are any village's: no name in them)
					world.record("border_grew", [h.id], {"place": pid, "r": r}, _mine(world, pid))
	_rev += 1
	_quarters(world, defs, lived)
	_rebellions(world, defs, lived)
	_pairs(world, defs, lived)
	_rev += 1
	if whole:   # (live, each at a minute of its own: Night)
		_rest_land(world, defs)
		Lazy.l("res://sim/systems/habits.gd").day(world, defs)   # 1.6: habits nobody keeps up wear off (systems/habits.gd)
		Lazy.l("res://sim/systems/projects.gd").day(world, defs)   # 1.0: each village's project, from the draw just kept (systems/projects.gd)
	var us := Time.get_ticks_usec() - t0
	STATS.us = int(STATS.us) + us
	STATS.days = int(STATS.days) + 1
	STATS.most = maxi(int(STATS.most), us)


## A village's draw and its parts, kept on `st`.
static func _weigh(world, defs, pid: String, folk: Array, st: Dictionary, rd: Array) -> int:
	var f := parts(world, defs, pid, folk)
	st["pv"] = int(rd[0])
	st["rj"] = int(rd[1])
	f.append(roads_part(int(rd[0]), int(rd[1])) if not folk.is_empty() else 0.0)
	var d := 0
	var fi := []
	for x in f:
		d += roundi(float(x))
		fi.append(roundi(float(x)))
	st["d"] = d
	st["f"] = fi
	return d


static func _mine(world, pid: String) -> bool:
	var pc = world.pc_entity()
	return pc != null and pid != "" and Places.home_id(world, pc) == pid


static func _days(world, t) -> float:
	return float(world.time - int(t)) / float(Clock.DAY)


## Every lived, independent pair: warnings, enclaves, and the choice to eat.
static func _pairs(world, defs, lived: Dictionary) -> void:
	var ids: Array = []
	for pl in world.map.places:
		if lived.has(String(pl.id)):
			ids.append(String(pl.id))
	var bounds := Rect2i(0, 0, int(world.map.width), int(world.map.height))
	var Exodus = Lazy.l("res://sim/systems/exodus.gd")
	var Pacts = Lazy.l("res://sim/systems/pacts.gd")
	# enclaves first: still let be and still closed round?
	for b in ids:
		var sb := _st(_pe(world, b))
		var enc := ""
		var lb: Dictionary = sb.get("lb", NONE)
		for a in lb.keys():
			if lived.has(a) and quarter_of(world, a) == "" and cover(world, a, b) >= COVER:
				enc = a
			elif _days(world, lb[a]) >= LET_BE_DAYS:
				lb.erase(a)
		if enc != "":
			sb["enc"] = enc
		else:
			sb.erase("enc")
		if lb.is_empty():
			sb.erase("lb")
	var today := Clock.day(world.time)
	var out := {}     # (speed) what the inner loop asks of each, once: [ground, state, free to be eaten]
	for x in ids:
		var px = _pe(world, x)
		var sx: Dictionary = _st(px) if px != null else NONE
		out[x] = [Places.area(world, x), sx, px != null and String(sx.get("of", "")) == "" and sx.get("rb", NONE).is_empty() and not Exodus.founding(world, x)]
	for a in ids:
		var sa: Dictionary = out[a][1]
		if sa.is_empty() or String(sa.get("of", "")) != "" or Exodus.founding(world, a):
			continue
		var da := int(sa.get("d", 0))
		var ba := border(world, a)
		var full: Rect2i = (out[a][0] as Rect2i).grow(target_reach(da)).intersection(bounds) if int(sa.get("r", 0)) < target_reach(da) else ba
		for b in ids:
			if b == a or not out[b][2]:
				continue
			var gb: Rect2i = out[b][0]
			if not full.intersects(gb):
				continue
			var sb: Dictionary = out[b][1]
			var db := int(sb.get("d", 0))
			if float(da) < RATIO * float(db) or da <= 0:
				continue
			if not Pacts.between(world, a, b).is_empty():
				continue   # (a pact between them: B is safe inside A's border, and nobody need warn it)
			var c := _cover(ba, gb)
			if c < COVER:
				_warn(world, defs, a, b, sa, sb, gb)
				continue
			if today < FIRST_DAYS or rebelling(world, a) == b:
				continue
			if sb.get("lb", NONE).has(a):
				continue   # (let be, and not yet asked again)
			var ask: Dictionary = sa.get("ask", NONE)
			if ask.has(b) and _days(world, ask[b]) < ASK_REST_DAYS:
				continue
			_choose(world, defs, a, b)


## Days until `a`'s border closes round `b` at its pace (-1: it won't on its present draw).
static func closes_in(world, a: String, b: String) -> int:
	var sa := state(world, a)
	var r := int(sa.get("r", 0))
	var want := target_reach(int(sa.get("d", 0)))
	var ga := Places.area(world, a)
	var gb := Places.area(world, b)
	var bounds := Rect2i(0, 0, int(world.map.width), int(world.map.height))
	for k in range(r, want + 1):
		if _cover(ga.grow(k).intersection(bounds), gb) >= COVER:
			return ceili(float(k - r) / float(GROW_A_DAY))
	return -1


static func _warn(world, defs, a: String, b: String, sa: Dictionary, sb: Dictionary, gb: Rect2i) -> void:
	var wn: Dictionary = sb.get("wn", NONE)
	if wn.has(a) and _days(world, wn[a]) < WARN_REST_DAYS:
		return
	var days := closes_in(world, a, b)
	if days < 1 or days > WARN_DAYS:
		return
	if not sb.has("wn"):
		sb["wn"] = {}
	sb.wn[a] = world.time
	var it := {"k": "border", "p": b, "t": world.time, "s": a, "nm": Places.label(world, a), "n": days}
	var News = Lazy.l("res://sim/systems/news.gd")
	for m in people(world, b):
		News.learn(world, m, it)
	world.record("border_near", [], {"place": b, "by": a, "days": days}, _mine(world, b))


# --- the choices -------------------------------------------------------------------------------------------

static func _player_busy(world) -> bool:
	return world.skipping or not Lazy.l("res://sim/systems/petitions.gd").pending(world).is_empty()


## A's head chooses: eat B, or let it be.
static func _choose(world, defs, a: String, b: String) -> void:
	var ah = _head(world, defs, a)
	var bh = _head(world, defs, b)
	if ah == null or bh == null:
		return
	if (ah.id == world.pc or bh.id == world.pc) and _player_busy(world):
		return   # (the player's choice waits for a quiet day)
	_rest(world, a, b)
	if ah.id == world.pc:
		Lazy.l("res://sim/systems/petitions.gd").arrive(world, defs, {"kind": "culture", "k": "eat", "need": "eat", "from": bh.id, "nm": bh.name,
				"place": a, "other": b, "far_name": Places.label(world, b), "hours": PETITION_HOURS})
		return
	var w := eat_weigh(world, defs, a, b)
	if bool(w.yes):
		_demand(world, defs, a, b)
	else:
		_let_be(world, defs, a, b)


static func _rest(world, a: String, b: String) -> void:
	var sa := _st(_pe(world, a))
	if not sa.has("ask"):
		sa["ask"] = {}
	sa.ask[b] = world.time


static func _traits(defs, e) -> Dictionary:
	var out := {}
	if e == null:
		return out
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	for t in ["bold", "timid", "caring", "ambitious", "steady"]:
		if Traits.has(defs, e, t):
			out[t] = true
	return out


static func _odds(world, defs, a: String, b: String) -> float:
	var Pacts = Lazy.l("res://sim/systems/pacts.gd")
	return log(maxf(0.05, float(Pacts.strength(world, defs, a)) / maxf(0.5, float(Pacts.strength(world, defs, b)))))


## Whether A's head would eat B: {yes, score}. No draw: the same world, the same answer. Temper
## (ambitious and bold eat, caring and timid let be), their fit to B's ways (like-minded are taken in
## gladly), the odds if it came to a fight.
static func eat_weigh(world, defs, a: String, b: String) -> Dictionary:
	var ah = _head(world, defs, a)
	var t := _traits(defs, ah)
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var s := 0.3
	s += (0.6 if t.has("ambitious") else 0.0) + (0.4 if t.has("bold") else 0.0) - (0.5 if t.has("caring") else 0.0) - (0.4 if t.has("timid") else 0.0) - (0.2 if t.has("steady") else 0.0)
	s += 0.8 * float(Bent.fit_to(world, defs, ah, b)) if ah != null else 0.0
	s += 0.3 * _odds(world, defs, a, b)
	return {"yes": s >= 0.0, "score": s}


## Whether B's head would yield to A: {yes, score, why}. Fit to A's ways, fighters on each side, temper
## (bold rebels, timid accepts), what they think of A's head, and fights already lost to A.
static func yield_weigh(world, defs, a: String, b: String) -> Dictionary:
	var ah = _head(world, defs, a)
	var bh = _head(world, defs, b)
	var t := _traits(defs, bh)
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var f := {}
	f["fit"] = 1.5 * float(Bent.fit_to(world, defs, bh, a)) if bh != null else 0.0
	f["odds"] = 0.8 * _odds(world, defs, a, b)
	f["temper"] = (1.0 if t.has("timid") else 0.0) + (0.3 if t.has("caring") else 0.0) + (0.2 if t.has("steady") else 0.0) - (1.0 if t.has("bold") else 0.0) - (0.6 if t.has("ambitious") else 0.0)
	f["regard"] = Social.opinion(world, bh.id, ah.id) / 50.0 if bh != null and ah != null else 0.0
	f["beaten"] = 0.8 * float(int(state(world, b).get("rb", NONE).get("w", 0)))
	var s := 0.0
	for k in f:
		s += float(f[k])
	var yes := s >= 0.0
	var why := ""
	var bv := 0.0
	for k in f:
		var v := float(f[k])
		if (yes and v > bv) or (not yes and v < bv):
			bv = v
			why = k
	return {"yes": yes, "score": s, "why": why}


static func _let_be(world, defs, a: String, b: String) -> void:
	var sb := _st(_pe(world, b))
	if not sb.has("lb"):
		sb["lb"] = {}
	sb.lb[a] = world.time
	sb["enc"] = a
	var ah = _head(world, defs, a)
	world.record("let_be", [ah.id] if ah != null else [], {"place": b, "by": a}, _mine(world, a) or _mine(world, b))


## A's head has chosen to eat B: B's head answers.
static func _demand(world, defs, a: String, b: String) -> void:
	var ah = _head(world, defs, a)
	var bh = _head(world, defs, b)
	if ah == null or bh == null:
		return
	world.record("eat_chosen", [ah.id, bh.id], {"place": b, "by": a}, _mine(world, a) or _mine(world, b))
	if bh.id == world.pc:
		if _player_busy(world):
			return   # (asked again when the pair's rest is over)
		Lazy.l("res://sim/systems/petitions.gd").arrive(world, defs, {"kind": "culture", "k": "yield", "need": "yield", "from": ah.id, "nm": ah.name,
				"place": b, "other": a, "far_name": Places.label(world, a), "hours": PETITION_HOURS})
		return
	if bool(yield_weigh(world, defs, a, b).yes):
		absorb(world, defs, a, b)
	else:
		rebel(world, defs, a, b)


## B rebels against A: a village feud begun at once.
static func rebel(world, defs, a: String, b: String) -> void:
	var sb := _st(_pe(world, b))
	sb["rb"] = {"on": a, "t": world.time, "w": int(sb.get("rb", NONE).get("w", 0)), "seen": world.time}
	sb.erase("enc")
	var ah = _head(world, defs, a)
	var bh = _head(world, defs, b)
	var Grudges = Lazy.l("res://sim/systems/grudges.gd")
	if ah != null and bh != null:
		Grudges.hold(world, defs, bh, ah, "rebel", REBEL_HEAT)
		Grudges.hold(world, defs, ah, bh, "rebel", REBEL_HEAT)
	world.record("rebelled", [bh.id] if bh != null else [], {"place": b, "against": a}, _mine(world, a) or _mine(world, b))


static func _end_rebellion(world, defs, b: String, why: String) -> void:
	var sb := _st(_pe(world, b))
	var a := String(sb.get("rb", NONE).get("on", ""))
	sb.erase("rb")
	if a != "" and _pe(world, a) != null:
		_rest(world, a, b)
	world.record("rebellion_over", [], {"place": b, "against": a, "why": why}, _mine(world, a) or _mine(world, b))


## B is a quarter of A from now: its houses and stores stay, A's head leads it, and each of its people
## stays or leaves.
static func absorb(world, defs, a: String, b: String) -> void:
	_rev += 1
	var sb := _st(_pe(world, b))
	for k in ["rb", "lb", "enc", "bk"]:
		sb.erase(k)
	sb["of"] = a
	sb["qt"] = world.time
	sb["r"] = 0
	for pl in world.map.places:   # B's own quarters go with it
		var q := String(pl.id)
		if quarter_of(world, q) == b:
			_st(_pe(world, q))["of"] = a
	var ah = _head(world, defs, a)
	world.record("absorbed", [ah.id] if ah != null else [], {"place": b, "into": a}, _mine(world, a) or _mine(world, b))
	var pc = world.pc_entity()
	var left := 0
	for e in people(world, b):
		if pc != null and e.id == pc.id:
			continue
		if float(Lazy.l("res://sim/systems/bent.gd").fit_to(world, defs, e, a)) < MISFIT_LEAVE:
			var to := leave_for(world, defs, e, a, b)
			if to != "":
				_leave(world, defs, e, to, a)
				left += 1
	if pc != null and pc.alive and Places.home_id(world, pc) == b:
		sb["ap"] = a
		ask_player(world, defs, b)


## Where someone of an eaten village goes: the village that suits them best (Bent's like-minded, else
## the best fit with a bed free and people living there), never A or their own; "" for nowhere.
static func leave_for(world, defs, e, a: String, b: String) -> String:
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	var Salt = Lazy.l("res://sim/systems/salt.gd")
	var best := ""
	var bf := -INF
	for pl in world.map.places:
		var pid := String(pl.id)
		if pid == a or pid == b or quarter_of(world, pid) == a or not _lived(world, pid) or Salt.barred(world, pid):
			continue
		if Places.free_bed(world, defs, Places.area(world, pid)).x < 0:
			continue
		var f := float(Bent.fit_to(world, defs, e, pid))
		if f > bf:
			bf = f
			best = pid
	return best


static func _leave(world, defs, e, to: String, a: String) -> void:
	var from := Places.home_id(world, e)
	Lazy.l("res://sim/systems/moving.gd").move(world, defs, e, to, "quarter")
	world.record("left_quarter", [e.id], {"place": from, "to": to, "into": a}, _mine(world, from) or e.id == world.pc)


## The player, one of an eaten village's people: stay or leave (a petition; waits for a quiet day).
static func ask_player(world, defs, b: String) -> void:
	var sb := _st(_pe(world, b))
	var a := String(sb.get("ap", ""))
	var pc = world.pc_entity()
	if a == "" or pc == null or not pc.alive or Places.home_id(world, pc) != b or quarter_of(world, b) != a:
		sb.erase("ap")
		return
	if _player_busy(world):
		return
	sb.erase("ap")
	var ah = _head(world, defs, a)
	Lazy.l("res://sim/systems/petitions.gd").arrive(world, defs, {"kind": "culture", "k": "stay", "need": "stay", "from": ah.id if ah != null else -1,
			"nm": ah.name if ah != null else "Someone", "place": b, "other": a, "far_name": Places.label(world, a), "hours": PETITION_HOURS})


# --- quarters and rebellions, each day ----------------------------------------------------------------------

static func _quarters(world, defs, lived: Dictionary) -> void:
	var Groups = Lazy.l("res://sim/systems/groups.gd")
	for pl in world.map.places:
		var b := String(pl.id)
		var pe = _pe(world, b)
		if pe == null or not pe.ai.has(KEY):
			continue
		var sb: Dictionary = pe.ai[KEY]
		if sb.has("bk") and _days(world, sb.bk.get("t", 0)) > BROKE_SHOWN_DAYS:
			sb.erase("bk")
		var a := String(sb.get("of", ""))
		if a == "":
			continue
		if not lived.has(b):
			continue   # (an empty quarter stays one: settlers will find A's head leading it)
		if sb.has("ap"):
			ask_player(world, defs, b)
		var why := ""
		if not lived.has(a):
			why = "empty"
		elif int(state(world, a).get("d", 0)) < int(sb.get("d", 0)):
			why = "draw"
		else:
			var ah = _head(world, defs, a)
			var n := 0
			var tot := 0.0
			for m in lived[b]:
				if m.id == world.pc or ah == null or m == ah:
					continue
				tot += Social.opinion(world, m.id, ah.id)
				n += 1
			if ah == null or (n > 0 and tot / float(n) < TURN_AT):
				why = "turned"
		if why == "":
			continue
		var grown: Array = (lived[b] as Array).filter(func(m): return Lazy.l("res://sim/systems/trouble.gd")._grown(world, defs, m))
		if grown.is_empty():
			grown = lived[b]
		var lead = null
		var ls := -INF
		for m in grown:
			var s := float(Groups.standing(world, m.id, grown))
			if s > ls:
				ls = s
				lead = m
		sb.erase("of")
		sb.erase("qt")
		sb.erase("ap")
		sb["bk"] = {"from": a, "t": world.time}
		if lead != null:
			pe.ai["head"] = lead.id
		if _pe(world, a) != null:
			_rest(world, a, b)
		world.record("broke_away", [lead.id] if lead != null else [], {"place": b, "from": a, "why": why}, _mine(world, a) or _mine(world, b))


static func _rebellions(world, defs, lived: Dictionary) -> void:
	var Pacts = Lazy.l("res://sim/systems/pacts.gd")
	for pl in world.map.places:
		var b := String(pl.id)
		var rb: Dictionary = state(world, b).get("rb", NONE)
		if rb.is_empty():
			continue
		var a := String(rb.get("on", ""))
		if not lived.has(a) or not lived.has(b):
			_end_rebellion(world, defs, b, "gone")
			continue
		if not Pacts.between(world, a, b).is_empty():
			_end_rebellion(world, defs, b, "pact")
			continue
		if float(draw(world, a)) < RATIO * float(draw(world, b)) or cover(world, a, b) < COVER:
			_end_rebellion(world, defs, b, "draw")
			continue
		var won := wins(world, a, b, int(rb.get("seen", rb.get("t", 0))))
		rb["seen"] = world.time
		if won <= 0:
			continue
		rb["w"] = int(rb.get("w", 0)) + won
		var bh = _head(world, defs, b)
		if bh == null:
			continue
		if bh.id == world.pc:
			if not _player_busy(world):
				var ah = _head(world, defs, a)
				Lazy.l("res://sim/systems/petitions.gd").arrive(world, defs, {"kind": "culture", "k": "yield", "need": "yield", "from": ah.id if ah != null else -1,
						"nm": ah.name if ah != null else "Someone", "place": b, "other": a, "far_name": Places.label(world, a), "hours": PETITION_HOURS, "beaten": 1})
			continue
		if bool(yield_weigh(world, defs, a, b).yes):
			_end_rebellion(world, defs, b, "won")
			absorb(world, defs, a, b)


## Fights A has won against B since `since`: A's people through at B, B's beaten off at A (the log's
## tail, read only while a rebellion stands).
static func wins(world, a: String, b: String, since: int) -> int:
	var n := 0
	var i: int = world.events.size() - 1
	while i >= 0:
		var ev: Dictionary = world.events[i]
		i -= 1
		if int(ev.t) < since:
			break
		var d: Dictionary = ev.data
		match String(ev.kind):
			"raided":
				if String(d.get("place", "")) == a and String(d.get("from", "")) == b:
					n += 1
			"clash":
				if String(d.get("place", "")) == a and bool(d.get("held", false)) and _any_of(world, ev.who, b):
					n += 1
			"raid_foiled":
				if String(d.get("place", "")) == a and _any_of(world, ev.who, b):
					n += 1
	return n


static func _any_of(world, who: Array, place: String) -> bool:
	for id in who:
		var e = world.entities.get(int(id))
		if e != null and Places.home_id(world, e) == place:
			return true
	return false


# --- the player's answers (Petitions) ------------------------------------------------------------------------

static func owns(kind: String) -> bool:
	return kind == "culture"


static func _ok(world, p: Dictionary) -> bool:
	var b := String(p.get("place", "")) if String(p.get("k", "")) != "eat" else String(p.get("other", ""))
	var a := String(p.get("other", "")) if String(p.get("k", "")) != "eat" else String(p.get("place", ""))
	return _lived(world, a) and _lived(world, b)


static func options(world, defs, p: Dictionary) -> Array:
	var k := String(p.get("k", ""))
	var ok := _ok(world, p)
	var out := []
	match k:
		"eat":
			var b := String(p.get("other", ""))
			var a := String(p.get("place", ""))
			var yw := yield_weigh(world, defs, a, b) if ok else {"yes": false}
			out.append({"id": "eat", "label": "Take them in", "can": ok,
					"sub": "%s becomes a quarter of %s if its head yields (%s); if not, a feud." % [Places.label(world, b), Places.mid(world, a), "likely" if bool(yw.yes) else "unlikely"]})
			out.append({"id": "let_be", "label": "Let them be", "can": true,
					"sub": "Their border stays tight round their own buildings, inside yours. You may be asked again in %d days." % LET_BE_DAYS})
		"yield":
			var a := String(p.get("other", ""))
			var b := String(p.get("place", ""))
			out.append({"id": "accept", "label": "Yield", "can": ok,
					"sub": "%s becomes a quarter of %s: houses and stores stay, %s's head leads. Each of you may stay or leave." % [Places.label(world, b), Places.mid(world, a), Places.mid(world, a)]})
			out.append({"id": "rebel", "label": "Rebel", "can": ok,
					"sub": "A feud with %s: raids both ways, no regard lost over them. It ends with a pact, a fight that makes you yield, or the draw shifting." % Places.mid(world, a)})
		"stay":
			var a := String(p.get("other", ""))
			var b := String(p.get("place", ""))
			var ah = _head(world, defs, a)
			out.append({"id": "stay", "label": "Stay", "can": true,
					"sub": "Home stays where it is, led by %s of %s." % [ah.name if ah != null else "the head", Places.mid(world, a)]})
			var to := leave_for(world, defs, world.pc_entity(), a, b)
			out.append({"id": "leave", "label": ("Leave for %s" % Places.mid(world, to)) if to != "" else "Leave", "can": to != "",
					"sub": ("Make %s your home: a bed there, and your things to carry." % Places.mid(world, to)) if to != "" else "No other village has a bed free."})
	return out


static func words(world, defs, p: Dictionary) -> String:
	var nm := String(p.get("nm", "Someone"))
	match String(p.get("k", "")):
		"eat":
			var a := String(p.get("place", ""))
			var b := String(p.get("other", ""))
			return "%s's border has closed round %s, and %s draws far more than it does. Take %s in as a quarter, or let it be?" % [Places.label(world, a), Places.mid(world, b), Places.mid(world, a), Places.mid(world, b)]
		"yield":
			var a := String(p.get("other", ""))
			var b := String(p.get("place", ""))
			if int(p.get("beaten", 0)) == 1:
				return "%s, who heads %s, has had the better of you. Yield now, and %s is a quarter of %s; or fight on." % [nm, Places.mid(world, a), Places.mid(world, b), Places.mid(world, a)]
			return "%s, who heads %s, says %s lies inside %s's border now. Yield and be a quarter of %s, or rebel?" % [nm, Places.mid(world, a), Places.mid(world, b), Places.mid(world, a), Places.mid(world, a)]
		"stay":
			var a := String(p.get("other", ""))
			var b := String(p.get("place", ""))
			return "%s is a quarter of %s now, led by %s. Stay, or leave for another village?" % [Places.label(world, b), Places.mid(world, a), nm]
	return "%s asks something of you." % nm


## What leaving it unanswered means, in words (the petition's sheet).
static func lapse_words(p: Dictionary) -> String:
	match String(p.get("k", "")):
		"eat":
			return "Leave it unanswered and they're let be."
		"yield":
			return "Leave it unanswered and that is yielding."
		"stay":
			return "Leave it unanswered and you stay."
	return ""


static func answered(world, defs, p: Dictionary, choice: String) -> void:
	if not _ok(world, p):
		return
	match String(p.get("k", "")):
		"eat":
			var a := String(p.get("place", ""))
			var b := String(p.get("other", ""))
			if quarter_of(world, b) != "" or rebelling(world, b) != "":
				return
			if choice == "eat":
				_demand(world, defs, a, b)
			else:
				_let_be(world, defs, a, b)
		"yield":
			var a := String(p.get("other", ""))
			var b := String(p.get("place", ""))
			if quarter_of(world, b) != "":
				return
			if choice == "rebel":
				if rebelling(world, b) != a:
					rebel(world, defs, a, b)
			else:
				if rebelling(world, b) != "":
					_end_rebellion(world, defs, b, "won")
				absorb(world, defs, a, b)
		"stay":
			var a := String(p.get("other", ""))
			var b := String(p.get("place", ""))
			var pc = world.pc_entity()
			if choice == "leave" and Places.home_id(world, pc) == b:
				var to := leave_for(world, defs, pc, a, b)
				if to != "":
					_leave(world, defs, pc, to, a)
					return
			world.record("stayed_quarter", [pc.id], {"place": b, "into": a}, true)


# --- benefits (read where they were) ----------------------------------------------------------------------

## Moving: what a place's draw adds to a person's ties there or its pull (0..PULL_MOST).
static func pull(world, pid: String) -> float:
	return PULL_MOST * clampf(float(draw(world, pid)) / DRAW_MOST, 0.0, 1.0)


## Chronicle's migrants: settlers from beyond the map come to a place x this.
static func settle_mult(world, pid: String) -> float:
	return lerpf(SETTLE_LEAST, SETTLE_MOST, clampf(float(draw(world, pid)) / DRAW_MOST, 0.0, 1.0))


## Far: a trader sets out x this (the player's home's draw: every trader calls there).
static func trader_mult(world) -> float:
	var pc = world.pc_entity()
	if pc == null:
		return 1.0
	var home := Places.home_id(world, pc)
	if home == "" or Places.is_group_home(home):
		return 1.0
	return 1.0 + TRADER_MOST * clampf(float(draw(world, home)) / DRAW_MOST, 0.0, 1.0)


## Far's migrants: `ids` (nearest first) with the most draw first; equal draw keeps the order.
static func by_draw(world, ids: Array) -> Array:
	var rows := []
	for i in ids.size():
		rows.append([-draw(world, String(ids[i])), i, ids[i]])
	rows.sort()
	return rows.map(func(r): return r[2])


## Whether one village lies within the other's border (any of its ground).
static func in_reach(world, a: String, b: String) -> bool:
	if a == "" or b == "" or a == b or not world.place_ids.has(a) or not world.place_ids.has(b):
		return false
	return cover(world, a, b) > 0.0 or cover(world, b, a) > 0.0


## Strain: how much faster a place's land heals (1 .. 1 + HEAL_MOST, by its reach).
static func heal_mult(world, pid: String) -> float:
	return 1.0 + HEAL_MOST * clampf(float(reach(world, pid)) / float(REACH_MOST), 0.0, 1.0)


## Worked ground inside a border rests: a day's extra fading (Land.rest_inside).
static func _rest_land(world, defs) -> void:
	var rects := []
	for pl in world.map.places:
		if reach(world, String(pl.id)) > 0:
			rects.append(border(world, String(pl.id)))
	if not rects.is_empty():
		Lazy.l("res://sim/systems/land.gd").rest_inside(world, defs, rects, LAND_REST)


# --- words (the Realm) ------------------------------------------------------------------------------------------

const FACTOR_WORDS := {"people": "people", "kinds": "kinds of building", "wealth": "wealth", "food": "food laid by", "plantings": "fields and plantings", "roads": "paths and roads"}


## The top three reasons for a place's draw, biggest first: [[word, points], ...].
static func reasons(world, pid: String, most := 3) -> Array:
	var f: Array = state(world, pid).get("f", [])
	var out := []
	for i in mini(f.size(), FACTORS.size()):
		if int(f[i]) > 0:
			out.append([FACTOR_WORDS[FACTORS[i]], int(f[i])])
	out.sort_custom(func(x, y): return int(x[1]) > int(y[1]))
	return out.slice(0, most)


## -1 falling, 0 steady, 1 rising (today's draw against its slow mean).
static func trend(world, pid: String) -> int:
	var st := state(world, pid)
	var d := int(st.get("d", 0))
	var w := int(st.get("w", d))
	return 1 if d >= w + 2 else (-1 if d <= w - 2 else 0)


## The village whose border most covers `pid`'s ground and draws more than it ("" for none).
static func drawn_toward(world, pid: String) -> String:
	var best := ""
	var bc := DRAWN_COVER
	var d := draw(world, pid)
	for pl in world.map.places:
		var a := String(pl.id)
		if a == pid or quarter_of(world, a) != "" or draw(world, a) <= d:
			continue
		var c := cover(world, a, pid)
		if c >= bc:
			bc = c
			best = a
	return best


## A place's status in words ("" for nothing to say).
static func status(world, pid: String) -> String:
	var st := state(world, pid)
	if String(st.get("of", "")) != "":
		return "A quarter of %s" % Places.mid(world, String(st.of))
	if st.has("rb"):
		return "Rebelling against %s" % Places.mid(world, String(st.rb.get("on", "")))
	if String(st.get("enc", "")) != "":
		return "Let be, inside %s's border" % Places.mid(world, String(st.enc))
	if st.has("bk"):
		return "Broke away from %s" % Places.mid(world, String(st.bk.get("from", "")))
	var t := drawn_toward(world, pid)
	if t != "" and cover(world, t, pid) >= COVER and not Lazy.l("res://sim/systems/pacts.gd").between(world, t, pid).is_empty():
		return "Inside %s's border, kept by a pact" % Places.mid(world, t)
	if t != "":
		return "Drawn toward %s" % Places.mid(world, t)
	return ""


## What would raise a place's draw most, in words (the player's own row).
static func raise_words(world, pid: String) -> String:
	var f: Array = state(world, pid).get("f", [0, 0, 0, 0, 0])
	var room := []
	var say := {"people": "more people (%d a head)" % int(PER_HEAD), "kinds": "new kinds of building (%.1f each)" % PER_KIND,
			"wealth": "more wealth (%s)" % wealth_steps(),   # 0.97 (the designer: what does "5 for each doubling" mean?)
			"food": "more food laid by (a point for every %d days a head)" % int(FOOD_DAYS_PER_POINT),   # 0.99: (it had slipped into the comment above: "<null>" on the screen)
			"plantings": "more fields and plantings (%.1f each)" % PER_PLANTING, "roads": "paths laid about it and a road to a neighbour"}
	for i in FACTORS.size():
		var left: float = float(MOSTS[i]) - float(f[i] if i < f.size() else 0)
		if left >= 1.0:
			room.append([FACTORS[i], left])
	if room.is_empty():
		return "Nothing: it draws all it can."
	room.sort_custom(func(x, y): return float(x[1]) > float(y[1]))
	var said: String = Lazy.l("res://sim/core/words.gd").and_list(PackedStringArray(room.slice(0, 3).map(func(r): return String(say.get(r[0], r[0])))))   # 0.99: the serial comma
	return said.left(1).to_upper() + said.substr(1) + "."
