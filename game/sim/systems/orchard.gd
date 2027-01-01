extends RefCounted
## Fruit trees (1.5, fruit_trees; the designer: "Fruit trees: apples and plums, grafts, orchards").
##
## A fruit tree is a planting like any other (systems/saplings.gd: laid out, tended, frosted, grown):
## a graft set in the ground in spring, a tree of its own ground (`apple_tree`, `plum_tree`, tagged
## "fruit" and with its fruit) in two years or so. Here is what is only a fruit tree's:
##
##  - the first graft comes of a wild tree in standing woods, on `requires.wild_share` of the ground,
##    by a hash of the place (`wild_at`: always the same trees, and the map shows them in spring);
##    after that, off any grown tree, two at a time;
##  - an orchard is set out in rows, a tile between the trees (`rows`, Saplings._site);
##  - it bears once a year, all at once (`supply`: the day step's share of the crop each day of its season);
##  - in the last `blossom.days` of spring it flowers, and each night then colder than `below_c` takes the
##    year's crop off some of the trees (`day`), the plum's sooner than the apple's;
##  - a wild tree bears too (1.6, wild_fruit_bears; the designer: "wild fruit trees should bear fruit you can
##    pick - that was kind of the point of them"): half a planted one's crop, anybody's, where its woods still
##    stand (`requires.wild_as`: the same trees as its grafts');
##  - it belongs to the village it stands by (Saplings.owner): anyone may pick it, and what someone from
##    elsewhere picks goes into that village's store, as a harvest does (`picked`).
##
## Driven by: hunger. A household wants trees for a share of its eating (the planting's `grows.want`,
## Saplings.target), more of them the more its people farm (`want.ways`), and sets them out in spring's
## spare hours, against the berries and the woods it is short of.
## Over-optimised: fruit comes in a week or two and is gone for the year, plums turn in days, one cold
## night can take the lot, and the ground is a tree's for good: a village that eats nothing else starves
## in the year the frost comes late. Wild trees are few and far apart: a walk each, once a year.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SAPLINGS := "res://sim/systems/saplings.gd"
const TAG := "fruit"
const APART := 2          # tiles from one tree of a row to the next
const FARMS := ["farmers"]   # the kinds of village a new world gives an orchard (config mapgen `kinds`)
const FOUND_MOST := 12    # a new world's farming village starts with this many grown trees at most, of all kinds
const NOWHERE := Vector2i(-1, -1)
const NO := {}
const NO_LIST := []


# --- the data -----------------------------------------------------------------------------------

static var _cfg_for = null
static var _cfg := {}

## {kinds: {kind (the fruit's own ground tag): {type, into, pick, blossom}}, of: {terrain: kind},
## picks: {process: kind}, wild: {process: true}, tags: {a ground tag whose tiles are looked for as they grow: true}}.
static func cfg(defs) -> Dictionary:
	if _cfg_for == defs:
		return _cfg
	var out := {"kinds": {}, "of": {}, "picks": {}, "wild": {}, "tags": {}}
	var c: Dictionary = Lazy.l(SAPLINGS).cfg(defs)
	for kind in c.kinds:
		var g: Dictionary = defs.get_def("structures", String(c.kinds[kind].type)).grows
		var tags: Array = defs.get_def("terrain", String(g.into)).get("tags", NO_LIST)
		if not g.has("bears"):
			continue
		out.tags[String(kind)] = true   # (berry thickets too: one grown since the map was read is found the same way)
		out.of[String(g.into)] = String(kind)
		if TAG in tags:
			out.kinds[String(kind)] = {"type": String(c.kinds[kind].type), "into": String(g.into), "pick": String(g.bears.process), "blossom": g.get("blossom", NO)}
			out.picks[String(g.bears.process)] = String(kind)
	for pid in defs.ids("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if String(d.get("kind", "")) == "gather" and d.get("requires", NO).has("wild_share"):
			out.wild[String(pid)] = true
	_cfg = out
	_cfg_for = defs
	return out


static func is_fruit(defs, kind: String) -> bool:
	return cfg(defs).kinds.has(kind)


# --- where they stand ----------------------------------------------------------------------------

static var _trees_key := []
static var _trees := {}

## {kind: [tiles]}: every tile grown to one of the bearing plantings' grounds, in order, off the ground
## worked since the map was made (homestead `ai.worked`, as Sward.tiles) and as it stands now.
static func trees(world, defs) -> Dictionary:
	var home = world.entities.get(world.homestead)
	if home == null:
		return NO
	var worked: Array = home.ai.get("worked", NO_LIST)
	var key := [world.get_instance_id(), worked.size(), world.map.worked_sig.length()]
	if key == _trees_key:
		return _trees
	var of: Dictionary = cfg(defs).of
	var seen := {}
	var out := {}
	for w in worked:
		var bits := String(w).split(",")
		if bits.size() != 3 or not of.has(bits[2]):
			continue
		var p := Vector2i(int(bits[0]), int(bits[1]))
		if seen.has(p) or not world.map.in_bounds(p) or not of.has(world.map.terrain_at(p)):
			continue
		seen[p] = true
		var k := String(of[world.map.terrain_at(p)])
		if not out.has(k):
			out[k] = []
		out[k].append(p)
	for k in out:
		out[k].sort()
	_trees_key = key
	_trees = out
	return out


## The trees of `kind` inside a rect.
static func within(world, defs, kind: String, r: Rect2i) -> Array:
	return trees(world, defs).get(kind, NO_LIST).filter(func(p): return r.has_point(p))


## The AI's spot (AI._nearest_tag_spot, Saplings.source_near) on the nearest grown one bearing `tag` that
## `pid` hasn't been done at, within `radius` of `from` and inside `bound` when there is one: the map's own
## spot lists are of the ground as the session found it. A villager with a home (`who`) goes to its own
## fruit trees, wherever about it they stand, and to nobody else's.
static func spot_near(world, defs, from: Vector2i, tag: String, pid: String, radius: int, bound := Rect2i(), who = null) -> Vector2i:
	if defs == null or not cfg(defs).tags.has(tag):
		return NOWHERE
	var home := ""
	if who != null and who.id != world.pc and is_fruit(defs, tag):
		home = Places.home_id(world, who)
		if Places.is_group_home(home):
			home = ""
	if home != "":
		bound = Places.area(world, home).grow(int(Lazy.l(SAPLINGS).REACH))
		radius = maxi(bound.size.x, bound.size.y)
		if not bound.has_point(from):
			return NOWHERE   # (away from home: what grows there is another day's work)
	var Work = Lazy.l("res://sim/systems/work.gd")
	var standing: Array = Work.standing_of(defs, pid)
	var best := NOWHERE
	var best_d := radius + 1
	for p: Vector2i in trees(world, defs).get(tag, NO_LIST):
		var d: int = maxi(absi(p.x - from.x), absi(p.y - from.y))
		if d < best_d and (bound.size == Vector2i.ZERO or bound.has_point(p)) and world.map.walkable(p) \
				and not Work.depleted(world, p, pid) and not Work.bare(world, standing, p):
			best = p
			best_d = d
	return best


# --- wild trees in the woods ----------------------------------------------------------------------

## Whether the woods at `p` have a tree `pid` wants (its `requires.wild_share`; true for work with none).
static func wild_at(defs, pid: String, p: Vector2i) -> bool:
	return Lazy.l("res://sim/systems/work.gd").wild_here(defs.get_def("processes", pid).get("requires", NO), pid, p)


## Whether `pid` picks the fruit of wild trees.
static func is_wild(defs, pid: String) -> bool:
	return cfg(defs).wild.has(pid)


const BLOCK := 16
static var _wild_of = null
static var _wild := {}

## The tiles of the block of ground at `b` (BLOCK a side) where `pid`'s wild trees would stand, woods or not: a
## hash of the place, so worked out once a map.
static func _wild_block(world, defs, pid: String, b: Vector2i) -> Array:
	var size := Vector2i(world.map.width, world.map.height)
	if _wild_of != size:
		_wild_of = size
		_wild = {}
	if not _wild.has(pid):
		_wild[pid] = {}
	var got = _wild[pid].get(b)
	if got == null:
		got = []
		for i in BLOCK * BLOCK:
			var p := b * BLOCK + Vector2i(i % BLOCK, i / BLOCK)
			if world.map.in_bounds(p) and wild_at(defs, pid, p):
				got.append(p)
		_wild[pid][b] = got
	return got


## The wild trees inside `r` with a crop on them for `pid` to pick now.
static func wild_ripe(world, defs, pid: String, r: Rect2i) -> Array:
	var out := []
	var req: Dictionary = defs.get_def("processes", pid).requires
	if r.size == Vector2i.ZERO or not Lazy.l("res://sim/systems/farming.gd").in_season(world, defs, pid):
		return out
	var Work = Lazy.l("res://sim/systems/work.gd")
	var last := r.end - Vector2i.ONE
	for by in range(floori(float(r.position.y) / BLOCK), floori(float(last.y) / BLOCK) + 1):
		for bx in range(floori(float(r.position.x) / BLOCK), floori(float(last.x) / BLOCK) + 1):
			for p: Vector2i in _wild_block(world, defs, pid, Vector2i(bx, by)):
				if r.has_point(p) and Work.source_ok(world, req, p, pid):
					out.append(p)
	return out


## The AI's spot (AI._nearest_tag_spot) for picking wild fruit: beside the nearest wild tree in fruit within
## `radius` of `from`, and inside `bound` when there is one.
static func wild_spot(world, defs, from: Vector2i, pid: String, radius: int, bound := Rect2i()) -> Vector2i:
	var r := Rect2i(from, Vector2i.ONE).grow(radius)
	if bound.size != Vector2i.ZERO:
		r = r.intersection(bound)
	var best := NOWHERE
	var best_d := radius + 1
	for p: Vector2i in wild_ripe(world, defs, pid, r):
		var d: int = maxi(absi(p.x - from.x), absi(p.y - from.y))
		if d >= best_d:
			continue
		for off in Lazy.l("res://sim/systems/work.gd").AROUND:
			var at: Vector2i = p + off
			if world.map.in_bounds(at) and world.map.walkable(at) and world.structure_at(at) == null:
				best = at
				best_d = d
				break
	return best


## The ground a village's people gather on (Land.reach_rect).
static func _reach(world, home: String) -> Rect2i:
	return Lazy.l("res://sim/systems/land.gd").reach_rect(world, home)


## Whether there is a graft of `kind` to be had within `r`: a grown tree, or a wild one in woods still standing.
static func source_in(world, defs, kind: String, r: Rect2i) -> bool:
	if not within(world, defs, kind, r).is_empty():
		return true
	var wild := ""
	for pid in Lazy.l(SAPLINGS).cfg(defs).kinds[kind].takes:
		if defs.get_def("processes", String(pid)).requires.has("wild_share"):
			wild = String(pid)
	if wild == "":
		return false
	var Work = Lazy.l("res://sim/systems/work.gd")
	var req: Dictionary = defs.get_def("processes", wild).requires
	var standing: Array = Work.standing_of(defs, wild)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if wild_at(defs, wild, p) and world.map.has_tag(p, String(req.terrain_tag)) and not Work.bare(world, standing, p):
				return true
	return false


# --- the year -------------------------------------------------------------------------------------

## Whether a kind is in flower today: the last `blossom.days` of spring.
static func in_blossom(world, defs, kind: String) -> bool:
	var b: Dictionary = cfg(defs).kinds.get(kind, NO).get("blossom", NO)
	var cal: Dictionary = defs.config.calendar
	return not b.is_empty() and Clock.season(world.time, cal) == "spring" and Clock.day(world.time) % int(cal.season_days) >= int(cal.season_days) - int(b.days)


## The day's turn (Saplings.day): the night's cold on trees in flower. Continuous in the cold, a tree at a
## time; one that loses its blossom bears nothing till next year (its picking waits, World.depleted).
static func day(world, defs) -> void:
	var c := cfg(defs)
	var cold := INF
	for kind in c.kinds:
		var all: Array = trees(world, defs).get(kind, NO_LIST)
		if all.is_empty() or not in_blossom(world, defs, String(kind)):
			continue
		if cold == INF:
			cold = Lazy.l("res://sim/systems/farming.gd").coldest_today(world, defs)
		var k: Dictionary = c.kinds[kind]
		var chance := clampf(float(k.blossom.per_degree) * (float(k.blossom.below_c) - cold), 0.0, 1.0)
		if chance <= 0.0:
			continue
		var pid := String(k.pick)
		var till := _season_over(world, defs, pid)
		var lost := {}
		for p: Vector2i in all:
			if int(world.depleted.get(pid, NO).get(p, 0)) >= till or world.rng.randf() >= chance:
				continue
			if not world.depleted.has(pid):
				world.depleted[pid] = {}
			world.depleted[pid][p] = till
			var o: String = Lazy.l(SAPLINGS).owner(world, {"pos": [p.x, p.y]})
			lost[o] = int(lost.get(o, 0)) + 1
		for o in lost:
			world.record("blossom_lost", [], {"kind": String(kind), "n": int(lost[o]), "place": String(o), "c": roundi(cold)}, false)


## When the season a picking is done in is next over.
static func _season_over(world, defs, pid: String) -> int:
	var seasons: Array = defs.get_def("processes", pid).requires.season
	return Lazy.l(SAPLINGS).next_season_start(world, defs, String(seasons[seasons.size() - 1])) + int(defs.config.calendar.season_days) * Clock.DAY


## Whether the tree at `p` lost its blossom this year (it stands with nothing on it in its season).
static func bare_at(world, defs, p: Vector2i) -> bool:
	var kind := String(cfg(defs).of.get(world.map.terrain_at(p), ""))
	return is_fruit(defs, kind) and Lazy.l("res://sim/systems/work.gd").depleted(world, p, String(cfg(defs).kinds[kind].pick))


## Chronicle._supply_for: `base` with the pickings counted off the trees standing in the village's reach
## (a copy): the whole crop, over the days of its season.
static func supply(world, defs, place: Dictionary, base: Dictionary) -> Dictionary:
	var c := cfg(defs)
	if c.picks.is_empty() or not base.has(String(c.picks.keys()[0])):
		return base
	var all := trees(world, defs)
	var out := base.duplicate()
	var Work = Lazy.l("res://sim/systems/work.gd")
	var box: Rect2i = (place.area as Rect2i).grow(int(Lazy.l(SAPLINGS).REACH))
	for pid in c.picks:
		var d: Dictionary = defs.get_def("processes", pid)
		var n := 0
		for p: Vector2i in all.get(c.picks[pid], NO_LIST):
			if box.has_point(p) and not Work.depleted(world, p, String(pid)):
				n += 1
		var per := 0
		for o in d.outputs:
			per += int(o.qty)
		out[pid] = ceili(float(n * per) / float(int(defs.config.calendar.season_days) * d.requires.season.size()))
	for pid in c.wild:   # 1.6: and off the wild trees in its people's reach
		var d: Dictionary = defs.get_def("processes", pid)
		out[pid] = ceili(float(wild_ripe(world, defs, String(pid), _reach(world, String(place.id))).size() * int(d.outputs[0].qty)) / float(int(defs.config.calendar.season_days) * d.requires.season.size()))
	return out


## How much of a day's work picking `pid` has in it for `home`: the ripe trees in its reach by the time each
## takes, to 1; none, 0. 1 for any work but picking fruit.
static func day_share(world, defs, home: String, pid: String) -> float:
	var kind := String(cfg(defs).picks.get(pid, ""))
	var hours := float(defs.get_def("processes", pid).labour_minutes) / 60.0 / float(defs.config.chronicle.work_hours_per_day)
	if is_wild(defs, pid):
		return clampf(wild_ripe(world, defs, pid, _reach(world, home)).size() * hours, 0.0, 1.0)
	if kind == "":
		return 1.0
	var Work = Lazy.l("res://sim/systems/work.gd")
	var box: Rect2i = Places.area(world, home).grow(int(Lazy.l(SAPLINGS).REACH))
	var ripe := within(world, defs, kind, box).filter(func(p): return not Work.depleted(world, p, pid)).size()
	return clampf(ripe * hours, 0.0, 1.0)


# --- whose it is ------------------------------------------------------------------------------------

## The village whose tree at `p` it is, to `e`: "" for their own, or nobody's.
static func others_tree(world, e, p: Vector2i) -> String:
	var o: String = Lazy.l(SAPLINGS).owner(world, {"pos": [p.x, p.y]})
	if o == "" or o == Places.home_id(world, e) or not Places.members(world, o).any(func(m): return m.alive and m.id != e.id):
		return ""
	return o


## Fruit just picked at `p` (Work._complete: `made`, in the picker's pack): off another village's tree it
## goes to their store, and they think the better of the hand (Farming.complete's rule for a field). True
## when it went to them.
static func picked(world, defs, e, d: Dictionary, p: Vector2i, made: Dictionary) -> bool:
	if made.is_empty() or not cfg(defs).picks.has(String(d.get("id", ""))):
		return false
	var theirs := others_tree(world, e, p)
	if theirs == "":
		return false
	var area := Places.area(world, theirs)
	var given := {}
	for item in made:
		var store = Places.store_for(world, defs, null, area, String(item))
		if store != null:
			var n: int = int(Inventory.move(e.inventory, store.storage, String(item), int(made[item])).qty)
			if n > 0:
				given[item] = n
	if given.is_empty():
		return false
	Lazy.l("res://sim/systems/kindness.gd").lent_a_hand(world, e, theirs, true)
	world.record("made", [e.id], {"process": String(d.id), "made": given, "for": theirs})
	return given.size() == made.size()


## What a look at the fruit tree on `p` says of it: whose it is, and its blossom.
static func words(world, defs, p: Vector2i) -> Array:
	var out := []
	for kind in cfg(defs).kinds:
		if not world.map.has_tag(p, String(kind)):
			continue
		var pid := String(cfg(defs).kinds[kind].pick)
		var o: String = Lazy.l(SAPLINGS).owner(world, {"pos": [p.x, p.y]})
		if o != "":
			out.append("It belongs to %s." % Places.label(world, o))
		if int(world.depleted.get(pid, NO).get(p, 0)) > world.time and not Lazy.l("res://sim/systems/farming.gd").in_season(world, defs, pid):
			out.append("The frost took its blossom: no fruit this year.")
		elif in_blossom(world, defs, String(kind)):
			out.append("It is in blossom. A frost now would take its fruit for the year.")
	return out


# --- a new world -------------------------------------------------------------------------------------

## A made map's farming villages (Mapgen's kind of them) start with an orchard: as many grown trees as they
## want (Saplings.target), FOUND_MOST at most, set out in rows from the first place that would take one. No
## draw on world.rng.
static func populate(world, defs) -> int:
	var c := cfg(defs)
	var S = Lazy.l(SAPLINGS)
	var laid := 0
	if c.kinds.is_empty():
		return 0
	for pl in world.map.places:
		var id := String(pl.id)
		if not String(world.made_kinds.get(id, "")) in FARMS or Places.members(world, id).is_empty():
			continue
		var wants := []
		for i in FOUND_MOST:   # (turn about, so there are some of each)
			for kind in c.kinds:
				if i < S.target(world, defs, id, String(kind)):
					wants.append(String(kind))
		wants = wants.slice(0, FOUND_MOST)
		if wants.is_empty():
			continue
		var type := String(c.kinds[wants[0]].type)
		var first: Vector2i = S._site(world, defs, id, wants[0], type)
		var next := [first] if first.x >= 0 else []
		var seen := {first: true}
		while not next.is_empty() and not wants.is_empty():
			var p: Vector2i = next.pop_front()
			if not S.orchard_ground(world, defs, id, type, p):
				continue
			Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p, String(c.kinds[wants.pop_front()].into))
			laid += 1
			for off in [Vector2i(APART, 0), Vector2i(0, APART), Vector2i(-APART, 0), Vector2i(0, -APART)]:
				if not seen.has(p + off):
					seen[p + off] = true
					next.append(p + off)
	return laid
