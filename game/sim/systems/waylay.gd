extends RefCounted
## 1.6 (caravan_guards, the first part of docs/ROAD_160_PLAN.md): robbed on the road. Bandits robbed
## villages and never travellers: a carrier with a laden cart walked past a hungry band's camp untouched.
##
##  - **Watching the road** (`watch`). A band that is hungry, or whose leader wants goods, looks each morning for the road
##    in reach that the most goods go down (they can see how worn it is, and what goes by), and by day all but one of them wait beside it.
##    With none in reach they move camp to one, and a greedy or a hungry band makes its first camp by one (`camp_near`).
##    So a quiet road is safe, and a busy one is where they are. Loads sent are tallied, and fade (`sent`).
##  - **What they see.** A load passing within sight of the camp, or of those by the road, is weighed once each way
##    (`weigh`): a pack is seen CAMP_SIGHT tiles off, a cart half as far again.
##  - **Whether they go** (`weigh`). What the load is worth to them: its food by how hungry the camp is, its
##    other goods by their leader's greed and how little they have already. Against it, what a fight with whoever
##    walks beside it would cost, by the odds and the leader's nerve. No chance is drawn: they go when it is worth it.
##  - **They want the goods, not a killing.** They step out and ask for it (`answer`): by nature, the odds, and how
##    much of what they carry is asked, a carrier gives it up, runs if they are the quicker, or fights.
##  - **An animal on a rope** (1.7, systems/rustle.gd) counts in all of it: in what the load is worth to them and to the
##    village, in who can run, and in what they go off with.
##  - **What is taken** (`take`): what the band can carry, food first when they are hungry. The rest, the
##    carrier's own things, and the cart stay with the carrier. With little left to deal with, they turn for home.
##  - **Word of it** (`danger`): a village knows a road is dangerous from its own robbed people and from news of others
##    (`heard`), and it fades. Its rounds go there less and carry less.
##
## Driven by: the robbers' hunger, and greed; the carrier's nature and the odds; the villages' want of goods against
## what they have heard of the road.
## Over-optimised: a rich load down the same road is seen each time it passes; a band that robs one road
## too often finds nobody on it.
## Ties and cost: Rounds, Haulage (the hold), Outlaws.greed, Raids' nerve, Sally.clash_by_day, Bands' memory and
## renown, News. Once an hour, those out on a round against the camps on the map (a few of each).
## **Near the player** (`send_out`, `option`, `act`): the band walks out to them. The player is asked by a card (a petition of
## kind `waylay`): hand it over, fight, or run if they are the quicker. A fight is Combat's own.
## State, whole numbers: `ai.lay` on the band and on those out; `ai.round.eyed` [camps that have weighed this leg], `lx`, `ly` (where they were an hour
## ago), on `ai.road` for a trading band and the player; a place entity's `ai.ill_roads` [[x, y, day], ...].

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Social := preload("res://sim/systems/social.gd")

const BANDS := "res://sim/systems/bands.gd"
const GROUPS := "res://sim/systems/groups.gd"
const HAUL := "res://sim/systems/haulage.gd"
const TRADE := "res://sim/systems/trade.gd"
const SALLY := "res://sim/systems/sally.gd"
const THREAT := "res://sim/systems/threat.gd"
const TRIP := "res://sim/systems/trip.gd"
const ESCORT := "res://sim/systems/escort.gd"
const COMBAT := "res://sim/systems/combat.gd"
const RUSTLE := "res://sim/systems/rustle.gd"   # 1.7: an animal driven with the load
const PETITIONS := "res://sim/systems/petitions.gd"

const CAMP_SIGHT := 30.0      # tiles from the camp a pack on the road is seen
const CART_SEEN := 1.5        # ...x this for a cart
const FED_DAYS := 6.0         # food a head at the camp from which nobody robs for food
const FOOD_WORTH := 3.0       # what food is worth to the starving, x what it is to anyone
const PLENTY := 60.0          # goods a head at the camp from which their leader wants no more
const TROUBLE := 12.0         # what it takes each of them to get up and go, in a load's worth
const BY_THE_ROAD := 1.5      # ...for those already waiting beside it
const FEAR := 60.0            # what losing a fight would cost each of them, the same
const ALONE := 0.3            # ...x this against somebody alone, who mostly hands it over
const MOST_EACH := 1.0        # of what one of them can carry, all told: it is only to the camp
const STUBBORN := 1.2         # a carrier asked for all they have, against one asked for little
const LEFT_LEAST := 0.35      # under this share of the load left, there's nothing to go on for
const WATCH_REACH := 90.0     # tiles from the camp they'll go to watch a road
const WATCH_WANT := 0.3       # how hungry they are, or how much their leader wants goods, to bother
const CAMP_REACH := 200.0      # ...and the furthest they'd move camp to be by one
const BETTER := 2.0            # x what goes down the road they watch: worth moving for
const MOVE_REST := 10          # days between moves for it
const MOVED := "road_moved"
const WATCH_FROM := 7         # the hours they wait there
const WATCH_TO := 18
const LOADS := "loads"        # on the homestead entity: {"a|b": [what went down it, in tenths of worth, day]}
const PICKINGS := 20000.0     # tenths of worth, fading, both ways: a road as tempting as a village can be
const BROUGHT := "brings_home" # on a village: what its loads bring home, in tenths of worth, the late ones counting most
const LEARNS := 0.3           # ...how much of it the last one is
const LOADS_HALF := 20.0      # days: a road's tally halves
const ROAD := "watch_road"    # on the band: {d, [x, y]}
const NIGHT_SIGHT := 0.4      # ...and by night
const LAY := "lay"            # on the band {e, t, who, [asked]}, and on each of those out {g, e, stage}
const WAIT_ABOUT := 40        # tiles from the load: of those waiting, who can get to it
const LADEN_SLOWS := 0.4      # a full pack takes this much off a run
const REACHED := 2            # tiles: near enough to speak to
const ABOUT := 8              # tiles: those of the gang who count as there
const GIVE_UP := 45           # tiles from where they first saw it: too far to follow a load
const LAY_HOURS := 6
const ASK_HOURS := 1          # the player's answer is waited for so long
const PETITION := "waylay"
const SCORE := 1.4
const REMEMBER := 6           # robberies a village keeps in mind
const FADE_DAYS := 20.0       # a robbery weighs half as much on a road this long after
const ROAD_WIDE := 30.0       # tiles from the road: on it
const CAMP_WIDE := 60.0       # tiles from the road a band camped is a danger to it
const CAMP_ILL := 0.7         # ...and how much of one, against a robbery there today
const SHY := 0.6              # how much less a road wholly dangerous draws a round
const LESS := 0.4             # ...and how much less goes down it
const ILL := "ill_roads"
const NONE := {}

static var off := false       # tools: the before
static var _camps := {}
static var _camps_at := []
static var book = null        # tools: an Array, given each weighing


# --- the look ------------------------------------------------------------------------------------------

## Live, once an hour (Rounds.hour): everyone on the road with a load, over the ground they covered in the hour.
static func hour(world, defs) -> void:
	if off or world.skipping:
		return
	Lazy.l(ESCORT).player_hour(world)
	_stale(world, defs)
	_watchers(world, defs)
	for e in _travellers(world):
		var w := _way(world, e)
		var here := Vector2(e.pos)
		var was := Vector2(int(w.get("lx", e.pos.x)), int(w.get("ly", e.pos.y)))
		w["lx"] = e.pos.x
		w["ly"] = e.pos.y
		passing(world, defs, e, was, here, beside(world, e).any(func(p): return p.tier == 1))


## Those on the road: villages' carriers, trading bands (by their leader), and the player out of any village.
static func _travellers(world) -> Array:
	var out := []
	var T = Lazy.l(TRIP)
	var pc = world.pc_entity()
	for e in world.living_people():
		if e.id != world.pc and e.ai.has("round") and e.pos != null and String(e.ai.round.get("stage", "")) != "staying":
			out.append(e)
	for g in T.trips(world):
		var tr: Dictionary = T.state(g)
		var l = T.leader(world, g)
		if String(tr.get("k", "")) == "trade" and String(tr.get("stage", "")) == "out" and l != null and l.alive and l.pos != null and l.id != world.pc:
			out.append(l)
	if pc != null and pc.alive and pc.pos != null and pc.combat.is_empty() and not pc.ai.has("abroad") and world.arena.is_empty() \
			and String(world.map.place_at(pc.pos).get("id", "")) == "" and not out.any(func(l): return beside(world, l).has(pc)):
		out.append(pc)
	return out


## Where what is remembered of someone's way is kept: their round, else `ai.road`, new each day.
static func _way(world, e) -> Dictionary:
	if e.ai.has("round"):
		return e.ai.round
	var today := Clock.day(world.time)
	if int(e.ai.get("road", NONE).get("d", -1)) != today:
		e.ai["road"] = {"d": today}
	return e.ai.road


## A round lived at once (Rounds._finish), a leg of it, from village to village.
static func leg(world, defs, e, from: String, to: String) -> void:
	if off or not world.place_ids.has(from) or not world.place_ids.has(to):
		return
	passing(world, defs, e, Vector2(Places.area(world, from).get_center()), Vector2(Places.area(world, to).get_center()))


## `e` goes from `a` to `b`: the camps that see them, nearest their start first, each weigh what they carry.
## `live`: near the player, where the band has to walk out to them (`send_out`).
static func passing(world, defs, e, a: Vector2, b: Vector2, live := false) -> void:
	var r := _way(world, e)
	var carted: bool = r.has("cart") or beside(world, e).any(func(p): return Lazy.l(HAUL).Cart.driving(p) or Inventory.count(p.inventory, "handcart") > 0)
	var sight := CAMP_SIGHT * (CART_SEEN if carted else 1.0)
	if not world.skipping and Clock.daylight(world.time, defs.config.calendar) <= 0.0:
		sight *= NIGHT_SIGHT
	var seen := []
	for g in Lazy.l(BANDS).bands(world, defs):
		if g.pos == null or String(r.get("stage", "")) + str(g.id) in r.get("eyed", []):
			continue
		var from := [[Vector2(g.pos), false]]
		var road := watch(world, defs, g)
		if road.x >= 0:
			from.push_front([Vector2(road), true])
		for f in from:
			var at := Geometry2D.get_closest_point_to_segment(f[0], a, b)
			if at.distance_to(f[0]) <= sight:
				seen.append([at.distance_to(a), int(g.id), g, at, f[1]])
				break
	seen.sort_custom(func(x, y): return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	for s in seen:
		if not r.has("eyed"):
			r["eyed"] = []
		r.eyed.append(String(r.get("stage", "")) + str(s[1]))
		var gang := gang_of(world, defs, s[2], live, s[4], Vector2i(s[3]))
		if gang.is_empty():
			continue
		var w := weigh(world, defs, s[2], gang, e, s[4])
		if book != null:
			book.append({"v": snappedf(w.v, 0.1), "got": snappedf(w.got, 0.1), "h": snappedf(w.h, 0.01), "w": snappedf(w.w, 0.01), "odds": snappedf(w.odds, 0.01), "n": gang.size(),
					"all": snappedf(w.whole, 1.0)})
		if float(w.v) > 0.0:
			if live:
				send_out(world, defs, s[2], gang, e)
				return
			meet(world, defs, s[2], gang, e, Vector2i(s[3]), w)
			if not e.alive:
				return


## Who of the band `g` would go out for a load: grown, able, and not in a fight or off on another errand; where
## nobody sees (not `live`), nobody the player can see. Not the player's own band, nor one about something already.
## `road`: seen by those watching it, near `at`: whoever is there (a band far off, or in a skip, all of it that can go).
static func gang_of(world, defs, g, live := false, road := false, at := Vector2i.ZERO) -> Array:
	if Lazy.l(BANDS).engaged(g) or g.ai.has(LAY):
		return []
	var out := []
	var far: bool = world.skipping or Lazy.l(GROUPS).members(world, g).all(func(m): return m.tier == 3)
	for m in Lazy.l(GROUPS).members(world, g):
		if m.id == world.pc:
			return []
		if not far and (m.pos == null or _off(m.pos, at) > (WAIT_ABOUT if road else GIVE_UP) or (m.ai.has(LAY) != road)):
			continue
		if m.alive and not m.in_break and m.combat.is_empty() and (m.tier != 1 or world.skipping or live) and not m.ai.has("raid") and not m.ai.has("scout") and not m.ai.has("follow") \
				and float(Lazy.l(THREAT).fighter(world, defs, m)) > 0.0:
			out.append(m)
	return out if out.size() >= 2 else []


# --- watching the road --------------------------------------------------------------------------------------------

## Home with `goods` (Rounds, at the stores): the village remembers what its loads bring, and an unguarded one is talked of.
static func came_home(world, defs, from: String, to: String, goods: Dictionary, guarded: bool) -> void:
	var pe = world.entities.get(int(world.place_ids.get(from, -1)))
	if off or pe == null:
		return
	var v := worth_of(defs, goods)
	pe.ai[BROUGHT] = roundi(lerpf(float(pe.ai.get(BROUGHT, 0)), v * 10.0, LEARNS))
	if not guarded:
		sent(world, from, to, v)


## What a load of `goods` from `pid` puts at stake on the road: what it carries, or what they usually come home with,
## whichever is more. A cart goes out with a few coins and comes back full.
static func at_stake(world, defs, pid: String, goods: Dictionary) -> float:
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	return maxf(worth_of(defs, goods), float(pe.ai.get(BROUGHT, 0)) / 10.0 if pe != null else 0.0)


## A load worth `v` goes from `a` to `b` (Rounds._set_out), or home again (`came_home`).
static func sent(world, a: String, b: String, v: float) -> void:
	var home = world.entities.get(world.homestead)
	if off or home == null:
		return
	var k := "%s|%s" % ([a, b] if a < b else [b, a])
	var all: Dictionary = home.ai.get(LOADS, {})
	all[k] = [roundi(_tally(world, all.get(k, []))) + roundi(v * 10.0), Clock.day(world.time)]
	home.ai[LOADS] = all


## What goes by `pid` on the road, 0..1, as somebody greedy there sees it: the worth of the loads to and from it these
## last weeks: a load with guards isn't counted.
static func pickings(world, pid: String) -> float:
	var home = world.entities.get(world.homestead)
	if off or home == null:
		return 0.0
	var sum := 0.0
	var all: Dictionary = home.ai.get(LOADS, NONE)
	for k in all:
		if pid in String(k).split("|"):
			sum += _tally(world, all[k])
	return clampf(sum / PICKINGS, 0.0, 1.0)


static func _tally(world, row: Array) -> float:
	return 0.0 if row.is_empty() else float(row[0]) * pow(0.5, float(Clock.day(world.time) - int(row[1])) / LOADS_HALF)


## Where `g` watches the road today, (-1, -1) for nowhere: the road in reach that most loads go down, the nearer the
## better, where it comes nearest the camp. Settled once a day.
static func watch(world, defs, g) -> Vector2i:
	var today := Clock.day(world.time)
	var had: Dictionary = g.ai.get(ROAD, NONE)
	if int(had.get("d", -1)) == today:
		return Vector2i(int(had.get("x", -1)), int(had.get("y", -1)))
	var out := Vector2i(-1, -1)
	if not Lazy.l(BANDS).engaged(g) and wanting(world, defs, g) >= WATCH_WANT:
		out = busiest(world, g.pos, WATCH_REACH)[1]
	g.ai[ROAD] = {"d": today, "x": out.x, "y": out.y}
	return out


## How much a band wants what goes down the road, 0..1: for food, or for goods.
static func wanting(world, defs, g) -> float:
	return maxf(hunger(world, defs, g), wants_goods(world, defs, g, Lazy.l(GROUPS).members(world, g)))


## The spot by the road the most goods go down, within `reach` of `from` (a nearer one before one a little busier), where it
## comes nearest, out of sight of the villages at its ends: [how much goes down it, the spot, (-1, -1) for none].
static func busiest(world, from: Vector2i, reach: float) -> Array:
	var out := [0.0, Vector2i(-1, -1)]
	var home = world.entities.get(world.homestead)
	if home == null:
		return out
	var best := 0.0
	var all: Dictionary = home.ai.get(LOADS, NONE)
	for k in all:
		var ends: PackedStringArray = String(k).split("|")
		if not world.place_ids.has(ends[0]) or not world.place_ids.has(ends[1]):
			continue
		var a := Vector2(Places.area(world, ends[0]).get_center())
		var b := Vector2(Places.area(world, ends[1]).get_center())
		var long := a.distance_to(b)
		var room := minf(CAMP_SIGHT, long / 3.0)
		var at := a + (b - a).normalized() * clampf(Geometry2D.get_closest_point_to_segment(Vector2(from), a, b).distance_to(a), room, long - room)
		var d := at.distance_to(Vector2(from))
		var v := _tally(world, all[k]) / (1.0 + d / WATCH_REACH)
		if d <= reach and v > best:
			best = v
			out = [_tally(world, all[k]), Vector2i(at)]
	return out


## Where a band that wants for something makes its camp: by the busiest road in reach of `from`, else where it is.
static func camp_near(world, from: Vector2i, want: float) -> Vector2i:
	if off or want < WATCH_WANT:
		return from
	var at: Vector2i = busiest(world, from, CAMP_REACH)[1]
	return at if at.x >= 0 else from


## Groups._camp_day: a band that wants for something, camped where no road is in reach, or one with much less going
## down it than another further off, gives the camp up for that.
static func moves_to_road(world, defs, g) -> bool:
	if off or Lazy.l(BANDS).engaged(g) or g.ai.has(LAY) or world.time < int(g.ai.get(MOVED, 0)):
		return false
	if wanting(world, defs, g) < WATCH_WANT:
		return false
	var far := busiest(world, g.pos, CAMP_REACH)
	if far[1].x < 0 or float(far[0]) <= BETTER * float(busiest(world, g.pos, WATCH_REACH)[0]):
		return false
	g.ai[MOVED] = world.time + MOVE_REST * Clock.DAY
	return true


## Live, by the hour: bands in tier 1 or 2 with a road to watch go out to it in the morning, all but one, and home by dark.
static func _watchers(world, defs) -> void:
	var h := Clock.hour(world.time)
	for g in Lazy.l(BANDS).bands(world, defs):
		if g.pos == null or g.ai.has(LAY):
			continue
		var there: Array = Lazy.l(GROUPS).members(world, g).filter(func(m): return String(m.ai.get(LAY, NONE).get("stage", "")) == "wait")
		if not there.is_empty():
			if h >= WATCH_TO or h < WATCH_FROM:
				for m in there:
					_homeward(m)
			continue
		if h != WATCH_FROM:
			continue
		var at := watch(world, defs, g)
		if at.x < 0:
			continue
		var go := gang_of(world, defs, g, true, false, g.pos)
		var all: int = Lazy.l(GROUPS).members(world, g).size()
		if go.size() == all and go.size() > 2:   # (one stays by the fire: the worst in a fight)
			go.sort_custom(func(x, y): return _might(world, defs, x) > _might(world, defs, y))
			go.pop_back()
		for m in go:
			if m.tier != 3:
				m.ai[LAY] = {"g": int(g.id), "e": -1, "stage": "wait", "x": at.x, "y": at.y}
				m.ai["next_think"] = 0


static func _might(world, defs, m) -> float:
	return float(Lazy.l(THREAT).fighter(world, defs, m))


# --- the weighing -------------------------------------------------------------------------------------------

## What `p` carries that is asked for: a carrier's, beyond their own kit; a trading band's member's, what they
## packed to trade; the player's, all but their gear and their food for the day.
static func load_of(world, defs, p) -> Dictionary:
	var out := {}
	if p.id != world.pc and not p.ai.has("round"):
		for item in p.ai.get("trip_goods", NONE):
			out[item] = mini(int(p.ai.trip_goods[item]), Inventory.count(p.inventory, item))
		return out
	for sk in p.inventory:
		out[String(sk.item)] = int(out.get(String(sk.item), 0)) + int(sk.qty)
	if p.id != world.pc:
		var kit: Dictionary = p.ai.round.get("kit", NONE)
		for item in out.keys():
			out[item] = int(out[item]) - int(kit.get(item, 0))
	else:
		var little: bool = Lazy.l("res://sim/systems/ai.gd").food_in(defs, p.inventory) <= Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
		for item in out.keys():
			var d: Dictionary = defs.get_def("items", item)
			if Lazy.l(TRADE).is_kept_thing(defs, item) or float(d.get("carry_mult", 1.0)) > 1.0:
				out[item] = int(out[item]) - 1
			elif little and _is_food(defs, item):
				out[item] = 0
	for item in out.keys():
		var props: Dictionary = defs.get_def("items", item).get("properties", NONE)
		if int(out[item]) <= 0 or (float(props.get("hydration", 0.0)) > 0.0 and not _is_food(defs, item)):   # (nobody robs for water)
			out.erase(item)
	return out


## A party's loads to hand, the holds of the carts they drive among them, until `shut`: {who: [[person, goods]], holds}.
static func open(world, defs, e) -> Dictionary:
	var out := {"who": [], "holds": []}
	for p in beside(world, e):
		var hold: Dictionary = Lazy.l(HAUL).open(world, defs, p, p.ai.round) if p.ai.has("round") else Lazy.l(HAUL).Cart.open(world, defs, p) if Lazy.l(HAUL).Cart.driving(p) else NONE
		out.holds.append([p, hold])
		out.who.append([p, load_of(world, defs, p)])
	return out


static func shut(world, defs, o: Dictionary) -> void:
	for h in o.holds:
		Lazy.l(HAUL).shut(world, defs, h[0], h[1])


## All of it together: {item: n}.
static func all_of(o: Dictionary) -> Dictionary:
	var out := {}
	for row in o.who:
		for item in row[1]:
			out[item] = int(out.get(item, 0)) + int(row[1][item])
	return out


## How hungry the camp is, 0..1: by the days of food a head in its stores and packs.
static func hunger(world, defs, g) -> float:
	return clampf(1.0 - float(Lazy.l("res://sim/systems/scouts.gd").food_days(world, defs, g)) / FED_DAYS, 0.0, 1.0)


## How much their leader wants of goods, 0..1: greed, less by what the camp has already.
static func wants_goods(world, defs, g, people: Array) -> float:
	var lead = Lazy.l(GROUPS).leader(world, g)
	if lead == null:
		return 0.0
	var held := 0.0
	for m in people:
		for sk in m.inventory:
			if not _is_food(defs, String(sk.item)):
				held += int(sk.qty) * float(Lazy.l(TRADE).base_worth(defs, String(sk.item)))
	return greed_of(defs, lead) * clampf(1.0 - held / PLENTY / maxi(1, people.size()), 0.0, 1.0)


## A leader's greed for goods, 0..1: none in an ordinary one.
static func greed_of(defs, lead) -> float:
	var Out = Lazy.l("res://sim/systems/outlaws.gd")
	return clampf((float(Out.greed(defs, lead)) - Out.NATURE_BASE) / (1.0 - Out.NATURE_BASE), 0.0, 1.0)


static func _is_food(defs, item: String) -> bool:
	return float(defs.get_def("items", item).get("properties", NONE).get("nutrition", 0.0)) > 0.0


## The worth of a load of {item: n} to them, as much of it as `gang` could carry off, by their `h` (hunger)
## and `w` (want of goods).
static func worth(defs, gang: Array, goods: Dictionary, h: float, w: float) -> float:
	var room := 0.0
	for m in gang:
		room += maxf(0.0, Inventory.carry_limit(defs, m) * MOST_EACH - Inventory.weight(defs, m.inventory))
	var rows := []
	for item in goods:
		var each: float = float(Lazy.l(TRADE).base_worth(defs, item)) * (maxf(FOOD_WORTH * h, w) if _is_food(defs, item) else w)   # (food they don't need is goods like any other)
		var kg := maxf(0.01, float(defs.get_def("items", item).get("weight", 0.0)))
		if each > 0.0:
			rows.append([each / kg, String(item), each, kg])
	rows.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
	var out := 0.0
	for row in rows:
		var n := mini(int(goods[row[1]]), int(room / float(row[3])))
		out += n * float(row[2])
		room -= n * float(row[3])
	return out


## The camp's reckoning of `e`'s load: {v (over nothing: they go), h, w, odds, load, whole (its worth to anyone, animals and all)}.
static func weigh(world, defs, g, gang: Array, e, road := false) -> Dictionary:
	var people: Array = Lazy.l(GROUPS).members(world, g)
	var lead = Lazy.l(GROUPS).leader(world, g)
	var h := hunger(world, defs, g)
	var w := wants_goods(world, defs, g, people)
	var o := open(world, defs, e)
	var goods := all_of(o)
	shut(world, defs, o)
	var S = Lazy.l(SALLY)
	var odds: float = S.odds(S.strength(world, defs, gang), S.strength(world, defs, beside(world, e)))
	var nerve: float = Lazy.l("res://sim/systems/raids.gd")._nerve(defs, lead) if lead != null else 1.0
	var beasts: Array = Lazy.l(RUSTLE).of_party(world, beside(world, e))
	var got: float = worth(defs, gang, goods, h, w) + float(Lazy.l(RUSTLE).worth(defs, beasts, h, w))
	var fear := FEAR * (ALONE if beside(world, e).size() == 1 else 1.0)
	return {"v": got * odds - (BY_THE_ROAD if road else TROUBLE) * gang.size() - fear * gang.size() * (1.0 - odds) / maxf(0.1, nerve), "got": got, "h": h, "w": w, "odds": odds, "load": goods, "whole": worth_of(defs, goods) + float(Lazy.l(RUSTLE).value(defs, beasts))}


## Who walks with a load: the carrier, and whoever goes along.
static func beside(world, e) -> Array:
	var out := [e]
	if e.ai.has("sally"):
		out.append_array(Lazy.l(TRIP)._following(world, e))
	out.append_array(Lazy.l(ESCORT).of(world, e))
	return out


# --- the asking ----------------------------------------------------------------------------------------------

## What a carrier does, asked for the load: "gave", "ran", or "fought". `odds`: the robbers'. `share`: of what
## they carry, asked for.
static func answer(world, defs, e, gang: Array, odds: float, share: float) -> String:
	var d: Dictionary = defs.config.trouble.decide
	var nature := 0.0
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	for t in ["bold", "timid", "caring", "ambitious"]:
		if Traits.has(defs, e, t):
			nature += float(d.get(t, 0.0))
	var ratio := (1.0 - odds) / maxf(0.01, odds)   # (the squares' ratio: its root is the strengths')
	if float(d.odds) * 0.5 * log(maxf(0.0025, ratio)) + nature + STUBBORN * (share - 0.5) > 0.0:
		return "fought"
	return "ran" if quicker(world, defs, e, gang) else "gave"


## Whether everyone with the load is quicker at a run than the quickest of the gang. Nobody is, with an oxcart, or an animal on a rope.
static func quicker(world, defs, e, gang: Array) -> bool:
	if not Lazy.l(RUSTLE).of_party(world, beside(world, e)).is_empty():
		return false
	var quick := 0.0
	for m in gang:
		quick = maxf(quick, _dash(defs, m))
	return beside(world, e).all(func(p): return not p.ai.get("round", NONE).has("cart") and not Lazy.l(HAUL).Cart.driving(p) and _dash(defs, p) > quick)


## Someone's pace at a run, tiles an hour: less for a limp, and for how near all they can carry they have on their back.
static func _dash(defs, p) -> float:
	var full := clampf(Inventory.weight(defs, p.inventory) / maxf(1.0, Inventory.carry_limit(defs, p)), 0.0, 1.0)
	return float(Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, p)) * float(Lazy.l("res://sim/systems/injuries.gd").walk_mult(defs, p)) * (1.0 - LADEN_SLOWS * full)


## The band steps out at `at` and asks for the load, where nobody of the player's sees.
static func meet(world, defs, g, gang: Array, e, at: Vector2i, w: Dictionary) -> void:
	var n := gang.size()
	var how := asked(world, defs, e, gang, w)
	var won := how == "gave"
	if how == "fought":
		var rows := gang.map(func(m): return {"worth": maxf(0.5, Lazy.l(THREAT).fighter(world, defs, m)), "e": m})
		var res: Dictionary = Lazy.l(SALLY).clash_by_day(world, defs, Places.GROUP_HOME + str(g.id), e, beside(world, e), rows)
		won = not bool(res.won)
		gang = gang.filter(func(m): return m.alive)
	settle(world, defs, g, gang if won else [], e, at, how, float(w.h), n)


static func asked(world, defs, e, gang: Array, w: Dictionary) -> String:
	return answer(world, defs, e, gang, float(w.odds), clampf(float(w.got) / maxf(1.0, float(w.whole)), 0.0, 1.0))


## What comes of it: `gang` take what they can ([]: nothing), it is told, and with little left the carrier turns for home.
static func settle(world, defs, g, gang: Array, e, at: Vector2i, how: String, h: float, n := 0) -> void:
	n = maxi(n, gang.size())
	var taken := {}
	var o := open(world, defs, e)
	var beasts: Array = Lazy.l(RUSTLE).of_party(world, beside(world, e))
	var all: float = worth_of(defs, all_of(o)) + float(Lazy.l(RUSTLE).value(defs, beasts))
	if not gang.is_empty():
		taken = take(defs, o, gang, h)
		beasts = Lazy.l(RUSTLE).take(world, defs, g, gang, beasts)
	else:
		beasts = []
	shut(world, defs, o)
	if gang.is_empty() and e.alive and how == "fought":
		Lazy.l(ESCORT).thank(world, e)
	told(world, defs, g, Lazy.l(GROUPS).leader(world, g), e, at, how, taken, n, Lazy.l(RUSTLE).counted(beasts))
	if e.alive and (not taken.is_empty() or not beasts.is_empty()) and all - worth_of(defs, taken) - float(Lazy.l(RUSTLE).value(defs, beasts)) < all * LEFT_LEAST:
		turn_home(world, defs, e)


static func worth_of(defs, goods: Dictionary) -> float:
	var out := 0.0
	for item in goods:
		out += int(goods[item]) * float(Lazy.l(TRADE).base_worth(defs, String(item)))
	return out


## The goods into the gang's packs: food first when they are hungry, then what is worth most for its weight.
## `dry`: only what it would be, nothing moved.
static func take(defs, o: Dictionary, gang: Array, h: float, dry := false) -> Dictionary:
	var goods := all_of(o)
	var rows := []
	for item in goods:
		var kg := maxf(0.01, float(defs.get_def("items", String(item)).get("weight", 0.0)))
		var each: float = float(Lazy.l(TRADE).base_worth(defs, String(item))) * (1.0 + FOOD_WORTH * h if _is_food(defs, String(item)) else 1.0)
		rows.append([each / kg, String(item), kg])
	rows.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
	var out := {}
	for m in gang:
		var over: float = Inventory.carry_limit(defs, m) * MOST_EACH - Inventory.weight(defs, m.inventory)
		for row in rows:
			var item: String = row[1]
			var n := mini(int(goods[item]) - int(out.get(item, 0)), int(over / float(row[2])))
			if n <= 0:
				continue
			var moved := n if dry else _hand(o, m, item, n)
			over -= moved * float(row[2])
			out[item] = int(out.get(item, 0)) + moved
	for item in out.keys():
		if int(out[item]) <= 0:
			out.erase(item)
	return out


## `n` of `item` from whoever has it to hand to `m`.
static func _hand(o: Dictionary, m, item: String, n: int) -> int:
	var moved := 0
	for row in o.who:
		var k := mini(n - moved, int(row[1].get(item, 0)))
		if k <= 0:
			continue
		var got := Inventory.take(row[0].inventory, item, k)
		var q := int(got.get("qty", 0))
		if q <= 0:
			continue
		Inventory.give(m.inventory, item, got)
		row[1][item] = int(row[1][item]) - q
		var tg: Dictionary = row[0].ai.get("trip_goods", NONE)
		if tg.has(item):
			tg[item] = maxi(0, int(tg[item]) - q)
		moved += q
	return moved


## With little left to deal with, or badly beaten: home.
static func turn_home(world, defs, e) -> void:
	var r: Dictionary = e.ai.get("round", NONE)
	if r.is_empty() or String(r.stage) == "back":
		return
	r.stage = "back"
	r.erase("then")
	var spot: Vector2i = Lazy.l("res://sim/systems/rounds.gd")._store_spot(world, defs, String(r.from), e.pos)
	r.x = spot.x
	r.y = spot.y


# --- after --------------------------------------------------------------------------------------------------

## What came of it, on the record, in the band's memory, in how the robbed think of them, and in what is
## known of the road.
static func told(world, defs, g, lead, e, at: Vector2i, how: String, taken: Dictionary, n: int, beasts := {}) -> void:
	var from := String(e.ai.get("round", NONE).get("from", Places.home_id(world, e)))
	var who := [lead.id if lead != null else -1]
	who.append_array(beside(world, e).map(func(p): return p.id))
	var near: String = Lazy.l("res://sim/systems/news.gd")._nearest_place(world, at)
	var data := {"g": int(g.id), "nm": String(g.name), "from": from, "to": String(e.ai.get("round", NONE).get("to", "")), "near": near, "x": at.x, "y": at.y,
			"how": how, "taken": taken, "n": n}
	if not beasts.is_empty():
		data["beasts"] = beasts
	if not e.alive:
		data["dead"] = 1
	world.record("waylaid", who, data, who.has(world.pc))
	if not taken.is_empty():
		Lazy.l(BANDS).share_gear(world, defs, Lazy.l(GROUPS).members(world, g))
	name_for_it(world, defs, g, lead, not taken.is_empty() or not beasts.is_empty(), how == "fought")
	if e.alive and lead != null and lead.alive:
		Social.shift(world, e.id, lead.id, -Lazy.l("res://sim/systems/raids.gd").RESENTMENT)
	if world.skipping:   # (no news there: who should hear of it does)
		ill(world, from, at, int(data.n))
		ill(world, String(data.to), at, int(data.n))


## The band's name for it, as a raid's (Bands.note, without a village robbed): up by a load taken, down beaten off.
static func name_for_it(world, defs, g, lead, took: bool, fought: bool) -> void:
	if not took and not fought:
		return
	var st: Dictionary = Lazy.l(BANDS).state(g)
	var r: Dictionary = Lazy.l(BANDS).cfg(defs).renown
	st["w"] = 1 if took else -1
	if not took:
		st["lt"] = world.time
	if lead != null and lead.alive:
		lead.ai["renown"] = clampi(int(lead.ai.get("renown", 0)) + (int(r.paid) if took else -int(r.lost)), 0, int(r.most))


## A village keeps in mind that somebody was robbed at `at`, by `n` of them.
static func ill(world, pid: String, at: Vector2i, n := 2) -> void:
	if not world.place_ids.has(pid):
		return
	var pe = world.entities.get(int(world.place_ids[pid]))
	if pe == null:
		return
	var list: Array = pe.ai.get(ILL, [])
	var today := Clock.day(world.time)
	for row in list:
		if int(row[0]) == at.x and int(row[1]) == at.y and int(row[2]) == today:
			return
	list.append([at.x, at.y, today, n])
	pe.ai[ILL] = list.slice(-REMEMBER)


## News.learn: somebody hears of it, and so does their village.
static func heard(world, e, it: Dictionary) -> void:
	if e.ai.has("round"):
		return   # (still on the road: their household hears of it the evening they're home)
	ill(world, Places.home_id(world, e), Vector2i(int(it.get("x", -1)), int(it.get("y", -1))), int(it.get("c", 2)))


## How dangerous the road from `pid` to `to` is as `pid` knows it, 0..1.
static func danger(world, pid: String, to: String) -> float:
	if off or not world.place_ids.has(pid) or not world.place_ids.has(to):
		return 0.0
	var pe = world.entities.get(int(world.place_ids[pid]))
	var camped := camps(world, pid)
	if pe == null or (not pe.ai.has(ILL) and camped.is_empty()):
		return 0.0
	var a := Vector2(Places.area(world, pid).get_center())
	var b := Vector2(Places.area(world, to).get_center())
	var sum := 0.0
	for row in camped:
		if Geometry2D.get_closest_point_to_segment(row[0], a, b).distance_to(row[0]) <= CAMP_WIDE:
			sum += CAMP_ILL
	for row in pe.ai.get(ILL, []):
		var p := Vector2(int(row[0]), int(row[1]))
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) <= ROAD_WIDE:
			sum += pow(0.5, float(Clock.day(world.time) - int(row[2])) / FADE_DAYS)
	return 1.0 - exp(-sum)


## The bands `pid`'s people have heard are camped somewhere, [[where, how many]]: by the news they carry; in skipped days,
## which have no news, by what is so (as Outlaws.heard). Kept for the moment, so a reload finds the same.
static func camps(world, pid: String) -> Array:
	var stamp := [world.get_instance_id(), int(world.time), world.skipping]
	if _camps_at != stamp:
		_camps_at = stamp
		_camps = {}
	if _camps.has(pid):
		return _camps[pid]
	var out := []
	if world.skipping:
		for g in Lazy.l("res://sim/systems/bands.gd").bands(world, world._defs):
			if g.pos != null:
				out.append([Vector2(g.pos), Lazy.l(GROUPS).members(world, g).size()])
	else:
		var News = Lazy.l("res://sim/systems/news.gd")
		var got := {}
		for e in Places.members(world, pid):
			for it in e.ai.get("news", []):
				if String(it.k) == "band" and News.fresh(world, it):
					var at: Vector2i = News.where(world, it)
					if at.x >= 0:
						got[int(it.get("a", -1))] = [Vector2(at), maxi(2, int(it.get("n", 2)))]
		out = got.values()
	_camps[pid] = out
	return out


## How many robbers `pid` has heard of on the road to `to`, the most of any it still minds.
static func robbers(world, pid: String, to: String) -> int:
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	var out := 0
	if pe != null:
		var a := Vector2(Places.area(world, pid).get_center())
		var b := Vector2(Places.area(world, to).get_center())
		for row in pe.ai.get(ILL, []):
			var p := Vector2(int(row[0]), int(row[1]))
			if Clock.day(world.time) - int(row[2]) <= FADE_DAYS and Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) <= ROAD_WIDE:
				out = maxi(out, int(row[3]))
		for row in camps(world, pid):
			if Geometry2D.get_closest_point_to_segment(row[0], a, b).distance_to(row[0]) <= CAMP_WIDE:
				out = maxi(out, int(row[1]))
	return maxi(2, out)


# --- near the player -------------------------------------------------------------------------------------------

static func send_out(world, defs, g, gang: Array, e) -> void:
	g.ai[LAY] = {"e": int(e.id), "t": world.time, "x": e.pos.x, "y": e.pos.y, "who": gang.map(func(m): return int(m.id))}
	for m in gang:
		if m.tier == 3:
			Lazy.l("res://sim/systems/tier3.gd").lift_one(world, defs, m)
		if m.action != null:
			m.action = null
		m.ai[LAY] = {"g": int(g.id), "e": int(e.id), "stage": "going"}
		m.ai["next_think"] = 0
		m.ai["idle_until"] = 0


## Those out for a load too long, or whose band or load is gone, go home.
static func _stale(world, defs) -> void:
	for g in Lazy.l(GROUPS).groups(world):
		if g.ai.has(LAY) and _out(world, g).is_empty():   # (none of them left standing)
			var e = world.entities.get(int(g.ai[LAY].e))
			if g.ai[LAY].has("fight") and e != null and e.pos != null:
				settle(world, defs, g, [], e, e.pos, "fought", 0.0, g.ai[LAY].get("who", []).size())
			g.ai.erase(LAY)
		if g.ai.has(LAY) and world.time - int(g.ai[LAY].t) > LAY_HOURS * Clock.HOUR:
			call_off(world, g)
	for e in world.living_people():
		if e.ai.has(LAY) and String(e.ai[LAY].stage) == "going":
			var g = world.entities.get(int(e.ai[LAY].g))
			if g == null or not g.alive or not g.ai.has(LAY):
				_homeward(e)


static func call_off(world, g) -> void:
	for m in _out(world, g):
		_homeward(m)
	g.ai.erase(LAY)


static func _homeward(m) -> void:
	m.hostile = false
	m.ai[LAY]["stage"] = "home"
	m.ai["next_think"] = 0


static func _out(world, g) -> Array:
	var out := []
	for id in g.ai.get(LAY, NONE).get("who", []):
		var m = world.entities.get(int(id))
		if m != null and m.alive and m.pos != null and m.ai.has(LAY):
			out.append(m)
	return out


static func _off(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## The AI's option for one out for a load (AI._choose).
static func option(e) -> Dictionary:
	return NONE if e.in_break else {"name": "waylay", "score": SCORE}


static func act(world, defs, m) -> void:
	var to = _mind(world, defs, m)
	if to == null:
		m.ai["next_think"] = world.time + 60
		return
	var spot: Vector2i = Places.free_beside(world, Rect2i(to, Vector2i.ONE), m.pos)
	if not Lazy.l("res://sim/systems/ai.gd")._walk(world, defs, m, spot if spot.x >= 0 else to):
		if String(m.ai.get(LAY, NONE).get("stage", "")) == "home":
			m.ai.erase(LAY)
	m.ai["next_think"] = world.time + 2 * 60   # (who they are after is on the move)


## An hour of it away from the player's eyes (Tiers.step). True when the hour went on it.
static func hour_away(world, defs, m) -> bool:
	if not m.ai.has(LAY) or m.pos == null:
		return false
	var to = _mind(world, defs, m)
	if to != null:
		m.pos = Lazy.l("res://sim/systems/raids.gd")._toward(world, m.pos, to, Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, m), defs)
		m.t2["activity"] = "travel"
	return true


## What one of them does now: the spot to walk to, or null to stay where they are.
static func _mind(world, defs, m) -> Variant:
	var s: Dictionary = m.ai[LAY]
	var g = world.entities.get(int(s.g))
	if g == null or not g.alive or g.pos == null:
		m.ai.erase(LAY)
		m.hostile = false
		return null
	if String(s.stage) == "home":
		if _off(m.pos, g.pos) <= 4:
			m.ai.erase(LAY)
			return null
		return g.pos
	if String(s.stage) == "wait":
		var at := Vector2i(int(s.x), int(s.y))
		return at if _off(m.pos, at) > 3 else null
	if not g.ai.has(LAY):
		_homeward(m)
		return g.pos
	var e = world.entities.get(int(s.e))
	var lay: Dictionary = g.ai[LAY]
	if e == null or e.pos == null:
		call_off(world, g)
		return g.pos
	if lay.has("fight"):
		return _after_a_fight(world, defs, g, e)
	if not e.alive or _off(e.pos, Vector2i(int(lay.x), int(lay.y))) > GIVE_UP or not e.combat.is_empty() \
			or (String(world.map.place_at(e.pos).get("id", "")) != "" and not lay.has("asked")):
		call_off(world, g)
		return g.pos
	if lay.has("asked"):
		if _off(e.pos, m.pos) > ABOUT and _out(world, g).all(func(o): return _off(e.pos, o.pos) > ABOUT):
			_drop_petition(world)
			reply(world, defs, g, e, "run")   # (walked away from them)
		return null
	if _off(e.pos, m.pos) > REACHED:
		return e.pos
	_step_out(world, defs, g, m, e)
	return null


## `m` has come up to `e`: the asking.
static func _step_out(world, defs, g, m, e) -> void:
	var here := _here(world, g, e)
	var w := weigh(world, defs, g, here, e)
	if beside(world, e).any(func(p): return p.id == world.pc):
		if not Lazy.l(PETITIONS).pending(world).is_empty():
			return   # (they wait their turn)
		if Lazy.l(PETITIONS).arrive(world, defs, {"kind": PETITION, "from": int(m.id), "nm": String(m.name), "g": int(g.id), "e": int(e.id), "group": String(g.name), "hours": ASK_HOURS}):
			g.ai[LAY]["asked"] = 1
		return
	reply(world, defs, g, e, {"gave": "give", "ran": "run", "fought": "fight"}[asked(world, defs, e, here, w)])


static func _here(world, g, e) -> Array:
	return _out(world, g).filter(func(o): return _off(o.pos, e.pos) <= ABOUT)


## The answer given: "give", "run", or "fight".
static func reply(world, defs, g, e, choice: String) -> void:
	var here := _here(world, g, e)
	if choice == "run" and (here.is_empty() or quicker(world, defs, e, here)):
		settle(world, defs, g, [], e, e.pos, "ran", 0.0, here.size())
		call_off(world, g)
	elif choice == "give":
		settle(world, defs, g, here, e, e.pos, "gave", hunger(world, defs, g))
		call_off(world, g)
	elif here.is_empty():
		call_off(world, g)
	else:
		g.ai[LAY]["fight"] = 1
		for o in here:
			o.hostile = true
			Lazy.l(COMBAT).engage(world, defs, o, e)


## The fighting over: with the load's people down, they take it; else they go home with nothing.
static func _after_a_fight(world, defs, g, e) -> Variant:
	var out := _out(world, g)
	if out.any(func(o): return not o.combat.is_empty()):
		return null
	var down: bool = not e.alive or beside(world, e).all(func(p): return not p.alive)
	settle(world, defs, g, _here(world, g, e) if down else [], e, e.pos, "fought", hunger(world, defs, g), g.ai[LAY].get("who", []).size())
	call_off(world, g)
	return null


static func _drop_petition(world) -> void:
	var pc = world.pc_entity()
	if pc != null and String(pc.ai.get("petition", NONE).get("kind", "")) == PETITION:
		pc.ai.erase("petition")


# --- the card (systems/petitions.gd) -----------------------------------------------------------------------------

static func owns(kind: String) -> bool:
	return kind == PETITION


static func _both(world, p: Dictionary) -> Array:
	return [world.entities.get(int(p.get("g", -1))), world.entities.get(int(p.get("e", -1)))]


static func stale(world, _defs, p: Dictionary) -> String:
	var b := _both(world, p)
	if b[0] == null or b[1] == null or not b[1].alive or not b[0].ai.has(LAY) or b[0].ai[LAY].has("fight") or _here(world, b[0], b[1]).is_empty():
		return "They've gone."
	return ""


static func options(world, defs, p: Dictionary) -> Array:
	var b := _both(world, p)
	var here := _here(world, b[0], b[1])
	var o := open(world, defs, b[1])
	var plan := take(defs, o, here, hunger(world, defs, b[0]), true)
	var beasts: Dictionary = Lazy.l(RUSTLE).counted(Lazy.l(RUSTLE).of_party(world, beside(world, b[1])).slice(0, here.size()))
	shut(world, defs, o)
	var fast := quicker(world, defs, b[1], here)
	var mine := beside(world, b[1]).size()
	return [
		{"id": "give", "label": "Hand it over", "can": true, "pic": "pack", "items": plan, "animals": beasts, "sub": "" if not plan.is_empty() or not beasts.is_empty() else "They'd find nothing they can carry."},
		{"id": "fight", "label": "Fight", "can": true, "pic": "intent_aggressive", "chips": [{"id": "band", "text": str(here.size())}, {"id": "people", "text": str(mine)}],
				"note": "", "sub": "%d of them, %d of you." % [here.size(), mine]},
		{"id": "run", "label": "Run", "can": fast, "pic": "intent_flee", "sub": "You're quicker than they are." if fast else "Not with an animal on a rope." if not beasts.is_empty() else "They're quicker than you, laden as you are."}]


static func words(world, _defs, p: Dictionary) -> String:
	var b := _both(world, p)
	return "%s of %s steps out into the road%s. \"Leave the load, and nobody's hurt.\"" % [String(p.get("nm", "Someone")), String(p.get("group", "a band")),
			", %d more behind" % (_here(world, b[0], b[1]).size() - 1) if b[0] != null and b[1] != null and _here(world, b[0], b[1]).size() > 1 else ""]


static func lapse_words(_p: Dictionary) -> String:
	return "Say nothing, and they'll come and take it."


static func answered(world, defs, p: Dictionary, choice: String) -> void:
	var b := _both(world, p)
	if b[0] != null and b[1] != null and b[0].ai.has(LAY):
		reply(world, defs, b[0], b[1], "fight" if choice == "lapse" else choice)
