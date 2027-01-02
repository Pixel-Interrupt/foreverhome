extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## Livestock (Slice 5; design 4.5 Animal Handling, 4.2.2 "wolves take livestock"). A kept
## animal is an animal entity with an `owner`: the place entity that keeps it. It is
## persistent (never purged, never cleared by a skip), has no spawn table (its definition
## carries a `livestock` block instead: what it grazes on, its product, whether it breeds,
## how long it lasts unfed, its price), and is tiered with its place like the people there.
##
## Its day: in a grazing season it feeds itself wherever it stands (food 100); otherwise
## its food drains at 100 / food_need_hours an hour, at or below HUNGRY_BELOW it is hungry
## (gives nothing, wants its feed process's inputs: hay for a goat, barley for a hen), and
## after starves_after_days at nothing it dies (a pet walks off instead: `leaves_starving`). A fed animal gives its product once a day
## to whoever does its "yield" process within reach. In spring two fed goats may have a kid.
## Penned (standing on a pen tile) it wanders the pen and never strays; loose, it walks into
## its place's pen when one is near, follows someone of its place while away from home,
## potters about the home area, and may be lost at a day change spent outside that area.
##
## 0.79 (the designer: "Animals get fed, they graze, they make eggs and whatever. So villagers
## should be just getting eggs and milk really, or deciding to butcher an animal"): caring for
## animals (0.30's `nurture`) is gone, and so is feeding as a job. A kept animal that can't
## graze eats from its household's stores by itself when it is hungry (`_feed_itself`, from
## `_live`: every tier and the day step alike), one round of its feed processes, staple first,
## seed reserve kept, through the ledger; with none there it stays hungry and in time starves,
## as before. Products and young come at the plain rates PLAIN_YIELD and PLAIN_BIRTH (what a
## herd about half cared for gave). The feed processes are now only what a kind eats: nobody
## works them (`is_feed`).
##
## Three cadences do the same things to the same state: `ai_tick` (a minute, the bubble),
## `hour` (the settlement tier), `day` (the day step); the AI tends through `next_job` and
## the processes in the bubble, `tier2_tend` away, and `day` milks for a place at once.
## Every item made or eaten goes through the ledger; fights are Combat's.

const Prof := preload("res://sim/core/prof.gd")   # (tools only: a bool test when off)
const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Clock := preload("res://sim/core/clock.gd")
const Entity := preload("res://sim/state/entity.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Places := preload("res://sim/systems/places.gd")
const Why := preload("res://sim/core/why.gd")   # 1.3 (report_parity): the debug tally of work done
const Inventory := preload("res://sim/systems/inventory.gd")
const Work := preload("res://sim/systems/work.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Commands := preload("res://sim/core/commands.gd")
const Claims := preload("res://sim/systems/claims.gd")   # 0.43: sharing out the work
const Pens := preload("res://sim/systems/pens.gd")   # 0.57: room in a pen, a pen for each kind
const Cattle := preload("res://sim/systems/cattle.gd")   # 0.70: cows and pigs (forage, scraps, litters, culling)

const STATION := "pen"
## Food at or below this: hungry (wants feeding, gives nothing).
const HUNGRY_BELOW := 50.0
## Tiles: a loose animal this close to a pen of its place walks into it.
const PEN_PULL := 12
## Tiles: away from home, it follows someone of its place this close.
const FOLLOW_WITHIN := 8
const LED_WITHIN := 40   # 0.50.3: a led animal (bought, tamed) keeps after its keeper this far, then makes its own way home
## A day change spent loose and outside the home area: this chance of being lost.
const STRAY_CHANCE := 0.25
## Fodder in the pack before the AI carries it to the store.
const FODDER_CARRY := 8
## A place never sells its last one of a kind.
const MIN_KEPT := 2   # 0.54.2 (playtest: "villages should refuse to sell their last breeding pair of animals, not their last animal"): two grown of a kind are kept back
## The AI's scores, on ai.gd's scale: a hungry animal in winter is a winter's milk at stake
## (above gathering food, 0.3); the day's milk and eggs tie with putting food away; hay
## for winter sits under gathering food and above firewood (0.28).
# 0.37: weighed against the household's priorities (0.27 to 0.42): today's milk and eggs are
# food. (0.79: feeding and care are no jobs any more.)
const SCORE_YIELD := 0.35
const SCORE_FODDER := 0.29
const NONE := {}
const NO_LIST := []
const FEEDS_ITSELF := "They eat from the stores at home by themselves."   # 0.79: feeding is no job

# 0.79: care is gone; products and young come at the plain rate. Care gave x1.25 product and
# x lerp(0.5, 2.0, share cared for) young. The designer's world had 56% of its herds cared for at
# day 396 (78% of those giving milk or eggs): so x1.2 product (1 + 0.25 x 0.78) and x1.35 young
# (lerp at 0.56) keep the herd economy about where it was.
const PLAIN_YIELD := 1.2         # x the data's product a day
const PLAIN_BIRTH := 1.35        # x the data's chance of young a day


# --- what is what ---------------------------------------------------------------------------

static func is_kept(e) -> bool:
	return e.kind == "animal" and int(e.owner) >= 0


static func block(defs, e) -> Dictionary:
	return defs.get_def("animals", e.animal).get("livestock", NONE)


## 0.68 (playtest: "my cat is stuck in a pen"): a kept animal that roams free about the home, never
## penned nor held by a pen (a kind kept about the home: `unpenned`, the cat). A dog is a companion,
## not livestock, and no pen holds it either. Pen rules ask this first: the minute's pen step, the
## demotion's and the lift's `penned`, promotion, the day step, a newcomer's spot, leading, taming.
static func roams(defs, e) -> bool:
	return e != null and e.kind == "animal" and (bool(block(defs, e).get("unpenned", false)) or block(defs, e).is_empty())


## Whether a kept animal is in a pen as the tiers remember it (`t2.penned`): on a pen tile, and
## not one that roams.
static func penned_now(world, defs, e) -> bool:
	return not roams(defs, e) and e.pos != null and pen_at(world, defs, e.pos) != null


## 0.68, on load (Codec.from_dict): a kept animal that roams but stands in a pen (a cat born into
## one, or led there, before 0.68) is set down outside it, on the free tile beside the pen nearest
## the home's middle, and forgotten as penned. Returns how many. No draw; nothing else changes.
## The free tile beside `pen`'s joined pen nearest the home's middle (then `a`), for a cat to be
## out of it; else the home's open tile.
static func pen_exit(world, defs, a, pen) -> Vector2i:
	var out := Vector2i(-1, -1)
	var best := 1 << 30
	var area := place_area(world, a)
	var aim: Vector2i = area.get_center() if area.size != Vector2i.ZERO else a.pos
	for p in pen_group(world, defs, pen):
		var fp: Array = defs.get_def("structures", String(p.type)).footprint
		var r := Rect2i(int(p.pos[0]) - 1, int(p.pos[1]) - 1, int(fp[0]) + 2, int(fp[1]) + 2)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var t := Vector2i(x, y)
				if not world.map.walkable(t) or world.structure_at(t) != null or pen_at(world, defs, t) != null:
					continue
				var d := Combat.dist(t, aim) * 1000 + Combat.dist(t, a.pos)
				if d < best:
					best = d
					out = t
	if out.x < 0:
		out = _open_tile(world, area) if area.size != Vector2i.ZERO else world.map.spawn
	return out


static func free_roamers(world, defs) -> int:
	var n := 0
	for id in world.entity_ids():
		var a = world.entities[id]
		if a.kind != "animal" or not a.alive or not is_kept(a) or not roams(defs, a):
			continue
		if a.t2 is Dictionary and bool(a.t2.get("penned", false)):
			a.t2["penned"] = false
		if a.pos == null:
			continue
		var pen = pen_at(world, defs, a.pos)
		if pen == null:
			continue
		var out := pen_exit(world, defs, a, pen)
		a.pos = out
		a.action = null
		a.ai.erase("led_by")
		a.ai.erase("led_from")
		Lazy.l("res://sim/systems/pens.gd").forget(world, place_of(world, a))
		n += 1
	return n


## The map place id that keeps an animal ("brackenford"), or "".
static func place_of(world, e) -> String:
	for map_id in world.place_ids:
		if int(world.place_ids[map_id]) == int(e.owner):
			return map_id
	return ""


static func place_area(world, e) -> Rect2i:
	var id := place_of(world, e)
	return Rect2i() if id == "" else Places.area(world, id)


## The living animals a place keeps, in id order.
static func owned(world, place_id: String) -> Array:
	return kept_by(world, int(world.place_ids.get(place_id, -1)))


## The living animals of one owner, a place or (1.7, systems/rustle.gd) a band, in id order.
static func kept_by(world, owner_id: int) -> Array:
	if owner_id < 0:
		return []
	# 0.49 (speed: asked on every think at home, a scan of every entity): the living animals by
	# keeper, kept while no entity comes or goes (entity_ids is a new list then), none is born or
	# dies (Entity.roster_rev) and no keeper changes (Entity.keep_rev); a copy handed out.
	var ids: Array = world.entity_ids()
	var h: Dictionary = world._herds
	if h.is_empty() or not is_same(h.ids, ids) or int(h.roster) != Entity.roster_rev or int(h.keep) != Entity.keep_rev:
		var by := {}
		for id in ids:
			var a = world.entities[id]
			if a.kind == "animal" and a.alive:
				var o := int(a.owner)
				if not by.has(o):
					by[o] = []
				by[o].append(a)
		h = {"ids": ids, "roster": Entity.roster_rev, "keep": Entity.keep_rev, "by": by}
		world._herds = h
	return h.by.get(owner_id, NO_LIST).duplicate()


static func hungry(e) -> bool:
	return float(e.needs.get("food", 100.0)) <= HUNGRY_BELOW


static func grazing(world, defs, ld: Dictionary) -> bool:
	return Clock.season(world.time, defs.config.calendar) in ld.get("grazes", NO_LIST)


static func is_pen(defs, s: Dictionary) -> bool:
	return STATION in defs.get_def("structures", s.type).get("station_tags", NO_LIST)


## The pen standing on a tile, or null.
static func pen_at(world, defs, pos) -> Variant:
	if pos == null:
		return null
	var s = world.structure_at(pos)
	return s if s != null and is_pen(defs, s) else null


## The pen in an area nearest a tile, or null.
static func nearest_pen(world, defs, area: Rect2i, from: Vector2i) -> Variant:
	var best = null
	var best_d := 1 << 30
	if area.size == Vector2i.ZERO:
		return null
	for s in Places.in_area(world, area):   # 0.45 (speed): the home's structures, kept
		if not is_pen(defs, s):
			continue
		var d := Combat.dist(Vector2i(s.pos[0], s.pos[1]), from)
		if d < best_d:
			best = s
			best_d = d
	return best


## A tile of a pen's footprint for an animal: the least crowded, then the nearest `from`.
## 0.45: any tile of the joined pen (`pen_tiles`).
static func pen_tile(world, defs, pen: Dictionary, from: Vector2i) -> Vector2i:
	var crowd := {}
	for a in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone, as the test below keeps)
		if a.kind == "animal" and a.alive and a.pos != null and a.tier == 1:
			crowd[a.pos] = int(crowd.get(a.pos, 0)) + 1
	var best := Vector2i(-1, -1)
	var best_key := [1 << 30, 1 << 30]
	for p in pen_tiles(world, defs, pen):
		if not world.map.walkable(p):
			continue
		var key := [int(crowd.get(p, 0)), Combat.dist(p, from)]
		if key[0] < best_key[0] or (key[0] == best_key[0] and key[1] < best_key[1]):
			best = p
			best_key = key
	return best if best.x >= 0 else Vector2i(pen.pos[0], pen.pos[1])


# --- 0.45: pens side by side are one pen --------------------------------------------------
# (playtest: "Immediately adjacent pens should expand into one big pen, remove the fences
# between them so the animals can roam and graze more.") Pens whose footprints share an
# edge (not only a corner) are one joined pen: the animals of any of them wander all of it,
# a newcomer is set down in its least crowded tile, and the map leaves the hurdles between
# them out (`open_edges`). Nothing is saved: it is read off where the pens stand, so an
# older world's neighbouring pens are joined the moment it loads.

## The rectangle a structure stands on.
static func _rect(defs, s: Dictionary) -> Rect2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))


## Whether two rectangles share an edge (touch along a side, not only at a corner).
static func _share_edge(a: Rect2i, b: Rect2i) -> bool:
	var x_touch := a.end.x == b.position.x or b.end.x == a.position.x
	var y_touch := a.end.y == b.position.y or b.end.y == a.position.y
	var x_overlap := mini(a.end.x, b.end.x) > maxi(a.position.x, b.position.x)
	var y_overlap := mini(a.end.y, b.end.y) > maxi(a.position.y, b.position.y)
	return (x_touch and y_overlap) or (y_touch and x_overlap)


## The pens joined with `pen` (itself first, then by id): every pen reached edge to edge.
## 0.57 (perf057: a penned animal's step about its pen asked this of all 265 structures, ~2 ms
## a step on the dev PC, ~10 ms a game minute at the player's homestead): every pen is listed once and
## each pen's group kept (`world._pens`, `_pen_groups`) while the structures are as they were
## (`World.structures_gen`, bumped by every `index_structures`, and their number): the same pens
## in the same order as the scan. A pen that isn't one of the world's own is worked out each
## time against the list, as before. A copy is handed out.
static func pen_group(world, defs, pen: Dictionary) -> Array:
	var own := _own_pen(world, defs, pen)
	if own:
		var kept = world._pen_groups.get(int(pen.id))
		if kept != null:
			return kept.duplicate()
	var group := [pen]   # (the list holds every pen; `pen` is group[0], so never added again: the scan left it out)
	var i := 0
	while i < group.size():
		var r := _rect(defs, group[i])
		for s in world._pens:
			if not group.has(s) and _share_edge(r, _rect(defs, s)):
				group.append(s)
		i += 1
	if group.size() > 2:
		var rest := group.slice(1)
		rest.sort_custom(func(a, b): return int(a.id) < int(b.id))
		group = [pen] + rest
	if own:
		world._pen_groups[int(pen.id)] = group.duplicate()
	return group


## 1.5 (pasture_marker): every pen in the world, in its order (the kept list: not to be changed).
static func pens(world, defs) -> Array:
	_pens_fresh(world, defs)
	return world._pens


## Whether `pen` is one of the world's pens (the list made afresh whenever the structures changed).
static func _own_pen(world, defs, pen: Dictionary) -> bool:
	_pens_fresh(world, defs)
	for s in world._pens:
		if is_same(s, pen):
			return true
	return false


static func _pens_fresh(world, defs) -> void:
	var key := [world.structures_gen, world.structures.size()]
	if world._pens_key != key:
		world._pens_key = key
		world._pen_groups = {}
		var pens := []
		for s in world.structures:
			if is_pen(defs, s):
				pens.append(s)
		world._pens = pens


## Every tile of the joined pen, `pen`'s own first (row by row), then the others'. 0.57: kept
## with the group (above).
static func pen_tiles(world, defs, pen: Dictionary) -> Array:
	var key := "t%d" % int(pen.id)
	var own := _own_pen(world, defs, pen)
	if own and world._pen_groups.has(key):
		return world._pen_groups[key].duplicate()
	var out := []
	for s in pen_group(world, defs, pen):
		var r := _rect(defs, s)
		for dy in r.size.y:
			for dx in r.size.x:
				out.append(r.position + Vector2i(dx, dy))
	if own:
		world._pen_groups[key] = out.duplicate()
	return out


## The edges of `pen`'s border tiles that open onto another pen: [[side, i]] with side "n",
## "s", "w", "e" and i the tile along it (west to east, north to south). The map draws no
## hurdle there.
static func open_edges(world, defs, pen: Dictionary) -> Array:
	var r := _rect(defs, pen)
	var out := []
	for i in r.size.x:
		if _other_pen_at(world, defs, pen, Vector2i(r.position.x + i, r.position.y - 1)):
			out.append(["n", i])
		if _other_pen_at(world, defs, pen, Vector2i(r.position.x + i, r.end.y)):
			out.append(["s", i])
	for i in r.size.y:
		if _other_pen_at(world, defs, pen, Vector2i(r.position.x - 1, r.position.y + i)):
			out.append(["w", i])
		if _other_pen_at(world, defs, pen, Vector2i(r.end.x, r.position.y + i)):
			out.append(["e", i])
	return out


## 0.57 (playtest: "I can't lead goats to a new pen... I can settle them back in their original
## pen"): the joined pen's own id, the least id of its pens, whichever of them is asked about.
## The lead kept `pen_group(pen)[0]`, which is the pen asked about itself: a goat led out of
## the west half of two joined pens stepped into the east half on its way to the gate and was
## let go there as "in a new pen", so only the pen it came from ever kept a led animal.
static func group_id(world, defs, pen: Dictionary) -> int:
	var least := int(pen.id)
	for s in pen_group(world, defs, pen):
		least = mini(least, int(s.id))
	return least


static func _other_pen_at(world, defs, pen: Dictionary, p: Vector2i) -> bool:
	var o = pen_at(world, defs, p)
	return o != null and o != pen


## Whether a fed animal has today's product still to give.
static func yield_ready(world, defs, e) -> bool:
	if int(e.ai.get("yielded_day", -1)) == Clock.day(world.time):
		return false   # 0.79 (speed): given today (each way below says no then: yearly, taken this year)
	if not e.alive or hungry(e) or not block(defs, e).has("product") or young(world, e) or e.ai.has("sitting") or e.ai.has("hitched"):   # (1.5: nor one pulling a cart)
		return false   # (0.38 playtest: the young give nothing yet; a sitting hen lays nothing)
	if yearly(defs, e.animal):   # 0.54: a fleece, once a year in the shearing season
		return yield_season(world, defs, e.animal) and not yielded_this_year(world, defs, e)
	return int(e.ai.get("yielded_day", -1)) != Clock.day(world.time)


## 0.54 (textiles): a kind whose product comes once a year (a sheep's fleece), not daily.
static func yearly(defs, kind: String) -> bool:
	return bool(defs.get_def("animals", kind).get("livestock", NONE).get("product", NONE).get("yearly", false))


## 0.54: whether its yield process is in season now (a process with no seasons: always).
static func yield_season(world, defs, kind: String) -> bool:
	var pid := process_for(defs, kind, "yield")
	var seasons: Array = defs.get_def("processes", pid).get("requires", NONE).get("season", NO_LIST) if pid != "" else NO_LIST
	return seasons.is_empty() or Clock.season(world.time, defs.config.calendar) in seasons


## 0.54: a yearly product already taken this year (the fleece grows back by the next).
static func yielded_this_year(world, defs, e) -> bool:
	var d := int(e.ai.get("yielded_day", -1))
	if d < 0:
		return false
	var yd := Clock.year_days(defs.config.calendar)
	return d / yd == Clock.day(world.time) / yd


## 0.54: when a kind next has its product to give, once it has given this one: tomorrow for a
## daily product, the first day of its next shearing season for a yearly one (game seconds).
static func _yield_seasons(defs, kind: String) -> String:
	var pid := process_for(defs, kind, "yield")
	var seasons: Array = defs.get_def("processes", pid).get("requires", NONE).get("season", NO_LIST) if pid != "" else NO_LIST
	return Words.or_list(seasons) if not seasons.is_empty() else "year"


static func next_yield_at(world, defs, kind: String) -> int:
	var tomorrow: int = (Clock.day(world.time) + 1) * Clock.DAY
	if not yearly(defs, kind):
		return tomorrow
	var pid := process_for(defs, kind, "yield")
	var seasons: Array = defs.get_def("processes", pid).get("requires", NONE).get("season", NO_LIST) if pid != "" else NO_LIST
	var cal: Dictionary = defs.config.calendar
	var yd := Clock.year_days(cal)
	var year_start: int = (Clock.day(world.time) / yd) * yd
	var sd := int(cal.season_days)
	var order: Array = cal.seasons
	var best := -1
	for s in (seasons if not seasons.is_empty() else [order[0]]):
		var first: int = year_start + order.find(s) * sd
		if first * Clock.DAY <= world.time:
			first += yd   # (this year's is begun or past, and this year's fleece is taken: next year's)
		if best < 0 or first < best:
			best = first
	return best * Clock.DAY if best >= 0 else tomorrow


## The process doing a kind of animal work ("yield", "feed", "slaughter") on a kind, or "".
static func process_for(defs, kind: String, work: String) -> String:
	# 0.58 (speed: every kept animal's turn, the thinks' animal jobs, and the night's strays asked
	# it, each a walk over every process): the answer kept per kind and work while the data is the same
	var dk: int = defs.get_instance_id()
	if _pf_defs != dk:
		_pf_defs = dk
		_pf = {}
	var key := kind + "|" + work
	var got = _pf.get(key)
	if got != null:
		return got
	var out := ""
	for pid in defs.listed("processes"):
		var aw: Dictionary = defs.get_def("processes", pid).get("animal_work", NONE)
		if not aw.is_empty() and String(aw.animal) == kind and String(aw.work) == work:
			out = pid
			break
	_pf[key] = out
	return out

static var _pf_defs := -1
static var _pf := {}


## 0.35: every process that feeds a kind, its first (the staple) first. A hen eats barley,
## or seed corn when there's no barley.
static func feed_processes(defs, kind: String) -> Array:
	var out := []
	for pid in defs.listed("processes"):
		var aw: Dictionary = defs.get_def("processes", pid).get("animal_work", NONE)
		if not aw.is_empty() and String(aw.animal) == kind and String(aw.work) == "feed":
			out.append(pid)
	return out


## 0.79: whether a process is one of a kind's feed processes: what it eats from the stores by
## itself (`_feed_itself`), never work anyone does (Work.placed offers none, Work.check refuses).
static func is_feed(d: Dictionary) -> bool:
	return d.has("animal_work") and String(d.animal_work.work) == "feed"


## Seed a household keeps back for sowing: animals don't eat it below this.
const SEED_RESERVE := 8


## 0.87 (playtest: "Villagers shouldn't eat all the damn oats and barley if it's the only thing we
## have to feed the chickens and now they're all going to die"): {item: units} of people's food a
## household keeps back for its kept animals, the way SEED_RESERVE keeps seed: `feed_pools`' claim,
## the herd's share of people's food once the feed nobody eats (hay; seed past its reserve) is
## counted, so only grain that is their only feed, and only as much as the coming stretch without
## grazing needs (the whole winter's while it is still to come; what is left of it once under way).
## People eat other food first and touch it only when nothing else is left (Places.food_first,
## Chronicle._take_soonest), and no meal is cooked from it (Preserve.meal_job): every household,
## every tier, the player's housemates too. Ties and cost: needs and intents (hunger against the
## herd's food), the herd's feed pools as the store sheet counts them; once a game hour a place
## (memo), nothing for a place with no herd.
static var _keep := {}

static func herd_keep(world, defs, place_id: String) -> Dictionary:
	if place_id == "" or not world.place_ids.has(place_id) or Places.is_group_home(place_id):
		return NONE
	var hour: int = world.time / Clock.HOUR
	var k = _keep.get(place_id)
	if k != null and int(k[0]) == world.get_instance_id() and int(k[1]) == hour:
		return k[2]
	var out := {}
	if not owned(world, place_id).is_empty():
		for p in feed_pools(world, defs, place_id).pools:
			for i in p.claim:
				out[String(i)] = int(out.get(String(i), 0)) + int(p.claim[i])
	if _keep.size() > 256:
		_keep.clear()
	_keep[place_id] = [world.get_instance_id(), hour, out if not out.is_empty() else NONE]
	return _keep[place_id][2]


## Whether the containers hold a round of a feed process with the seed reserve kept back.
static func _spares(defs, pid: String, containers: Array) -> bool:
	for inp in defs.get_def("processes", pid).inputs:
		var have := 0
		for c in containers:
			have += Inventory.count(c, inp.item)
		var keep: int = SEED_RESERVE if "seed" in defs.get_def("items", inp.item).get("tags", []) else 0
		if have - keep < int(inp.qty):
			return false
	return true


## 0.64: everything a kind eats, in its feed processes' order, as words: "barley or barley seed",
## "fish, raw meat, cooked fish, ... or smoked meat" ("" if nothing).
static func food_words(defs, kind: String) -> String:
	var foods := PackedStringArray()
	for fp in feed_processes(defs, kind):
		for inp in defs.get_def("processes", fp).inputs:
			var l := String(defs.get_def("items", String(inp.item)).label).to_lower()
			if not l in foods:
				foods.append(l)
	if foods.size() <= 2:
		return Words.or_list(foods)
	return Words.or_list(foods)


## What a kind eats when it can't graze: its feed process's inputs ([{item, qty}]).
static func feed_of(defs, kind: String) -> Array:
	var pid := process_for(defs, kind, "feed")
	return defs.get_def("processes", pid).get("inputs", NO_LIST) if pid != "" else NO_LIST


## 0.54.2: the rounds of feed a kind eats a day when it can't graze. It is fed once its food
## has run down to HUNGRY_BELOW, back to full: a goat (48 hours) one hay a day, a hen (96) one
## barley every other day.
static func feed_per_day(defs, kind: String) -> float:
	var ad: Dictionary = defs.get_def("animals", kind)
	return (100.0 / float(ad.food_need_hours) * 24.0) / (100.0 - HUNGRY_BELOW)


## 0.54.2: a kind's next stretch without grazing, from today: [days until it begins (0 while in
## one), its length in days (today counted whole)]. [0, 0] for a kind that grazes all year; a
## kind that never grazes gets a year (0.57: the cat, which feed_pools counts as finding its own).
static func hungry_stretch(world, defs, kind: String) -> Array:
	var grazes: Array = defs.get_def("animals", kind).get("livestock", NONE).get("grazes", NO_LIST)
	var cal: Dictionary = defs.config.calendar
	var sd := int(cal.season_days)
	var n: int = cal.seasons.size()
	var today := Clock.day(world.time)
	var start := -1
	for d in range(today, today + sd * n):
		if not cal.seasons[(d / sd) % n] in grazes:
			start = d
			break
	if start < 0:
		return [0, 0]
	var end := start
	while end < start + sd * n and not cal.seasons[(end / sd) % n] in grazes:
		end += 1
	return [start - today, end - start]


## 0.54.2 (playtest: "an indicator of how much hay and barley I need to bring in for winter"): the
## feed of a place's herd, read for the screen (nothing changes). One entry a feed pool, kinds
## with the same staple together (goats and sheep share the hay), in kind order (0.70: by the
## staple, not any feed alike: oats, which goats, hens and pigs all eat, made one pool of every
## kind, and the goats' figure counted the hens' barley):
## {kinds: [kind], heads: {kind: n}, items: [item] (staple first), have (rounds of it in every
## store at home, `SEED_RESERVE` of a seed kept back as the villagers keep it), now (rounds a day
## eaten now: the kinds not grazing today), per_day (once none of them grazes), starts_in, days
## (the coming stretch without grazing, `hungry_stretch`; starts_in 0 while in it), cover (the
## days still to feed: all of them before it begins, the days after today once under way),
## season (the season it begins in, or is), want (rounds to see the stretch through: each kind's
## head count, grown and young as the day step feeds them, x feed_per_day x cover, + a round for
## each one hungry now while under way), short}.
## Kinds that graze all year, eat nothing from the store, or feed themselves from it (0.57:
## `self_feeds`, the cat) are in `finds_own` instead.
static func feed_pools(world, defs, place_id: String) -> Dictionary:
	var heads := {}
	for a in owned(world, place_id):
		if a.alive:
			heads[a.animal] = int(heads.get(a.animal, 0)) + 1
	var kinds: Array = heads.keys()
	kinds.sort()
	var pools := []
	var finds_own := []
	var cal: Dictionary = defs.config.calendar
	for kind in kinds:
		var items := []
		var qty := {}
		for fp in feed_processes(defs, kind):
			for inp in defs.get_def("processes", fp).inputs:
				if not items.has(inp.item):
					items.append(String(inp.item))
				qty[inp.item] = maxi(int(qty.get(inp.item, 1)), int(inp.qty))
		var st := hungry_stretch(world, defs, kind)
		# 0.57: a kind that `self_feeds` (the cat: grazes nothing now, and takes its fish or meat
		# from the stores itself all year) isn't the winter's fodder: it stays with those that
		# find their own, as it was when it grazed all year.
		if items.is_empty() or int(st[1]) == 0 or bool(defs.get_def("animals", kind).get("livestock", NONE).get("self_feeds", false)):
			finds_own.append(kind)
			continue
		var pool = null
		for p in pools:
			if String(p.items[0]) == String(items[0]):
				pool = p
				break
		if pool == null:
			pool = {"kinds": [], "heads": {}, "items": [], "qty": {}, "now": 0.0, "per_day": 0.0, "want_f": 0.0, "starts_in": int(st[0]), "days": int(st[1]), "cover": 0}
			pools.append(pool)
		pool.kinds.append(kind)
		pool.heads[kind] = int(heads[kind])
		for i in items:
			if not pool.items.has(i):
				pool.items.append(i)
			pool.qty[i] = maxi(int(pool.qty.get(i, 1)), int(qty[i]))
		var a_day: float = feed_per_day(defs, kind) * int(heads[kind])
		pool.per_day += a_day
		# The days to cover: the whole stretch still to come (as fodder_jobs counts it), else what
		# is left of it after today (today's round is given at the day's turn), with a round more
		# for each one hungry now.
		var cover: int = int(st[1]) if int(st[0]) > 0 else int(st[1]) - 1
		if int(st[0]) == 0:
			pool.now += a_day
			for a in owned(world, place_id):
				if a.alive and a.animal == kind and hungry(a):
					pool.want_f += float(qty[items[0]])
		pool.want_f += a_day * cover
		if int(st[0]) < int(pool.starts_in) or (int(st[0]) == int(pool.starts_in) and int(st[1]) > int(pool.days)) or pool.kinds.size() == 1:
			pool.starts_in = int(st[0])
			pool.days = int(st[1])
			pool.cover = cover
	var larders := feed_sources(world, defs, Places.area(world, place_id))
	var food: Dictionary = Places.item_property(defs, "nutrition")   # (as the people's food is counted: Places.food_at)
	# 0.70: a feed more than one pool eats (oats) is counted once: each pool, in turn, as far as
	# its want goes (as the people's food below), and what it took is gone for the next.
	var listed := {}
	for p in pools:
		for i in p.items:
			listed[i] = int(listed.get(i, 0)) + 1
	var left := {}
	for p in pools:
		# 0.57 (playtest: "Make sure things like barley aren't counted twice when estimating days of
		# people food and days of animal food"): what is people's food too (barley) is the herd's
		# only as far as its want goes, after the feed nobody eats (hay); the rest is the people's.
		# `claim` {item: units} is the herd's share of people's food, which the people's figure
		# leaves out (Places.food_days less_herd), and `have` counts no more of it than that.
		var want := ceili(float(p.want_f) - 0.000001)
		var rounds := {}
		var have_all := 0
		var have := 0
		for i in p.items:
			var n := 0
			for c in larders:
				n += Inventory.count(c, i)
			if "seed" in defs.get_def("items", i).get("tags", NO_LIST):
				n = maxi(0, n - SEED_RESERVE)
			var shared := int(listed[i]) > 1
			if shared:
				n = int(left.get(i, n))
				left[i] = n
			rounds[i] = n / int(p.qty[i])
			if shared:
				continue
			have_all += int(rounds[i])
			if float(food.get(i, 0.0)) <= 0.0:
				have += int(rounds[i])
		var claim := {}
		for i in p.items:
			var shared := int(listed[i]) > 1
			if shared or float(food.get(i, 0.0)) > 0.0:
				var k: int = mini(int(rounds[i]), maxi(0, want - have))
				have += k
				if shared:
					have_all += k
					left[i] = int(left[i]) - k * int(p.qty[i])
				if k > 0 and float(food.get(i, 0.0)) > 0.0:
					claim[i] = k * int(p.qty[i])
		p["have"] = have
		p["claim"] = claim
		p["want"] = want
		p["short"] = maxi(0, want - have_all)
		p["season"] = cal.seasons[((Clock.day(world.time) + int(p.starts_in)) / int(cal.season_days)) % cal.seasons.size()]
		p.erase("want_f")
		p.erase("qty")
	return {"pools": pools, "finds_own": finds_own}


## The kept animals of a kind that someone's own place keeps, within reach of them: next
## to them, or in a pen they stand in or beside. Only in the bubble (positions are real).
static func near(world, defs, e, kind: String) -> Array:
	var out := []
	var owner_id: int = int(world.place_ids.get(Places.home_id(world, e), -1))
	if owner_id < 0 or e.pos == null:
		return out
	for a in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone, as the test below keeps)
		if a.kind != "animal" or not a.alive or int(a.owner) != owner_id or a.animal != kind or a.pos == null or a.tier != 1 or a.ai.has("hitched"):   # (1.5: one pulling a cart is let be)
			continue
		if Combat.dist(a.pos, e.pos) <= 1:
			out.append(a)
			continue
		var pen = pen_at(world, defs, a.pos)
		if pen != null and touches_pen(world, defs, pen, e.pos):
			out.append(a)
	return out


## 0.45: whether `pos` is beside the pen or any pen joined with it (the work is done from
## beside the hurdles, wherever in the joined pen the animal has wandered).
static func touches_pen(world, defs, pen: Dictionary, pos: Vector2i) -> bool:
	if Places.touches(defs, pen, pos):
		return true
	for s in pen_group(world, defs, pen):
		if s != pen and Places.touches(defs, s, pos):
			return true
	return false


static func label(defs, kind: String) -> String:
	return String(defs.get_def("animals", kind).get("label", kind.replace("_", " "))).to_lower()


static func plural(defs, kind: String) -> String:
	var p := String(defs.get_def("animals", kind).get("plural", ""))   # 0.54: "sheep"
	return p.to_lower() if p != "" else label(defs, kind) + "s"


# --- keeping animals ------------------------------------------------------------------------

## One kept animal of a kind at a tile, owned by a map place. Fed, and in the tier given.
static func keep(world, defs, kind: String, place_id: String, pos: Vector2i, tier := 1) -> Entity:
	var e = Animals.spawn_at(world, defs, kind, pos)
	e.owner = int(world.place_ids[place_id])
	e.persistent = true
	e.needs["food"] = 100.0
	e.tier = tier
	if tier == 3:
		e.t2["t3"] = world.time   # 0.49: born to a herd living a day at a time
	return e


## The map's livestock (map.json `livestock`): at founding, each place's animals go into
## its pen (the pen is one of the map's structures, already standing). On load, a world
## saved before the map had them gets the pen and its animals the way it gained the
## hermitage: the map's pen is put up where nothing stands yet, and the animals come with
## it, once (a standing pen means they have been placed). A place whose pen spot has been
## built over keeps doing without; a map place with livestock but no pen gets them at
## founding only (nothing on load could tell "placed" from "slaughtered").
static func populate_map(world, defs, founding: bool) -> void:
	var meta: Dictionary = world.map_meta()
	var entries: Array = meta.get("livestock", NO_LIST)
	if entries.is_empty():
		return
	var fresh := {}
	if not founding:
		var put_up := false
		for s in meta.structures:
			if not is_pen(defs, {"type": s.type}):
				continue
			var pos := Vector2i(s.pos[0], s.pos[1])
			var pl: Dictionary = world.map.place_at(pos)
			if pl.is_empty() or not world.place_ids.has(pl.id) or not _footprint_free(world, defs, s.type, pos):
				continue
			if Lazy.l("res://sim/systems/dismantle.gd").was_taken_down(world, s.type, pos):
				continue  # 0.23: taken down on purpose: it stays down
			world.add_structure(defs, s.type, pos, 0.0, false)
			fresh[pl.id] = true
			put_up = true
		if put_up:
			world.index_structures(defs)
		if fresh.is_empty():
			_stock_new_kinds(world, defs, entries, false)   # 0.54
			return
	var count := 0
	for en in entries:
		if not world.place_ids.has(en.place) or (not founding and not fresh.has(en.place)):
			continue
		if not founding and owned(world, String(en.place)).any(func(a): return a.alive and a.animal == String(en.animal)):
			continue   # 0.54: a pen put up for a herd already there (a world from before people got it loose) brings no second one
		var area := Places.area(world, en.place)
		var pen = nearest_pen(world, defs, area, area.get_center())
		for i in int(en.qty):
			var spot: Vector2i = pen_tile(world, defs, pen, area.get_center()) if pen != null else _open_tile(world, area)
			keep(world, defs, String(en.animal), String(en.place), spot, 1)
			count += 1
	if count > 0:
		world.record("livestock_came", [], {"count": count})
	_stock_new_kinds(world, defs, entries, founding)


## 0.54 (textiles): a kind of the map's livestock a place gained since a world was founded
## (Eastmere's sheep) comes to it once on load, whether or not its pen stood already (a world
## that gained Eastmere before 0.54 has the pen and no flock): the kinds a place has been given
## are kept on its place entity's `ai.stocked`; a place with none of that kind gets the map's
## animals in its pen (else on open ground at home), with a history event `flock_came`. Absent,
## the stamp means the kinds the map gave before 0.54 (STOCKED_053): those are never put back,
## so a village whose goats all died keeps doing without, as it always did. At founding every
## place is stamped with what it was given.
const STOCKED := "stocked"
const STOCKED_053 := ["goat", "hen"]

static func _stock_new_kinds(world, defs, entries: Array, founding: bool) -> void:
	var by_place := {}
	for en in entries:
		if not by_place.has(String(en.place)):
			by_place[String(en.place)] = []
		by_place[String(en.place)].append(en)
	var places: Array = by_place.keys()
	places.sort()
	for pid in places:
		var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
		if pe == null:
			continue
		if not founding and not pe.ai.has(STOCKED) and not _lived_in(world, pid):
			continue   # (nobody there to keep a flock, or a world founded without its people: left as it is)
		var done: Array = pe.ai.get(STOCKED, NO_LIST if founding else STOCKED_053).duplicate()
		var changed := false
		for en in by_place[pid]:
			var kind := String(en.animal)
			if kind in done:
				continue
			done.append(kind)
			changed = true
			if founding or owned(world, pid).any(func(a): return a.alive and a.animal == kind):
				continue
			var area := Places.area(world, pid)
			var pen = nearest_pen(world, defs, area, area.get_center())
			var made := 0
			for i in int(en.qty):
				var spot: Vector2i = pen_tile(world, defs, pen, area.get_center()) if pen != null else _open_tile(world, area)
				keep(world, defs, kind, pid, spot, 1)
				made += 1
			if made > 0:
				world.record("flock_came", [], {"place": pid, "animal": kind, "count": made}, true)
		if changed:
			done.sort()
			pe.ai[STOCKED] = done


static func _footprint_free(world, defs, type: String, pos: Vector2i) -> bool:
	var fp: Array = defs.get_def("structures", type).footprint
	for dy in fp[1]:
		for dx in fp[0]:
			var p := pos + Vector2i(dx, dy)
			if not world.map.walkable(p) or world.structure_at(p) != null:
				return false
	for pl in world.plans:
		var pfp: Array = defs.get_def("structures", pl.type).footprint
		if Rect2i(pl.pos[0], pl.pos[1], pfp[0], pfp[1]).intersects(Rect2i(pos, Vector2i(fp[0], fp[1]))):
			return false
	return true


static func _open_tile(world, area: Rect2i) -> Vector2i:
	var c := area.get_center()
	if world.map.walkable(c) and world.structure_at(c) == null:
		return c
	var p := Places.free_beside(world, Rect2i(c, Vector2i.ONE), c)
	return p if p.x >= 0 else world.map.spawn


## Where a herd's newcomer (a kid, a bought animal set down) goes: the place's pen, else
## beside `from`.
static func herd_spot(world, defs, place_id: String, from: Vector2i, kind := "") -> Vector2i:
	if kind != "" and bool(block_of(defs, kind).get("unpenned", false)):   # 0.68: a kitten beside its mother, never in a pen
		var q := Places.free_beside(world, Rect2i(from, Vector2i.ONE), from)
		return q if q.x >= 0 and pen_at(world, defs, q) == null else (from if pen_at(world, defs, from) == null else _open_tile(world, Places.area(world, place_id)))
	var pen = nearest_pen(world, defs, Places.area(world, place_id), from) if kind == "" else Lazy.l("res://sim/systems/pens.gd").pen_for(world, defs, place_id, kind, from)   # 0.61: a newcomer of a kind, to its kind's pen
	if pen != null:
		return pen_tile(world, defs, pen, from)
	var p := Places.free_beside(world, Rect2i(from, Vector2i.ONE), from)
	return p if p.x >= 0 else from


# --- the animal's time: a minute in the bubble, an hour away, a day in the day step ---------

## Its food over `seconds`: full in a grazing season; else draining (unless the caller
## drained it already) and, at nothing for starves_after days, death, or for a pet its leaving. Returns whether it is still there, alive.
static func _live(world, defs, e, seconds: int, drained: bool) -> bool:
	var ld := block(defs, e)
	if e.ai.has("grown_at") and not young(world, e):   # 0.38 playtest: grown up
		e.ai.erase("grown_at")
		if not e.ai.has("named"):   # (0.57: a name given is kept)
			e.name = String(defs.get_def("animals", e.animal).label)
	var d: Dictionary = defs.get_def("animals", e.animal)
	var drain: float = 100.0 / float(d.food_need_hours) * seconds / float(Clock.HOUR)
	if grazing(world, defs, ld) and Cattle.forage_ok(world, defs, e, ld) and (not e.ai.has("hitched") or Lazy.l(OXCARTS).grass(world, e)):   # (0.70: a pig forages only near the woods; 1.5: a cow pulling a cart, only standing on grass)
		# 0.57 (systems/pens.gd): in a pen over its room it finds only room / used of its grass
		# (`ai.crowd`, set once a day); the rest it wants from the store, even in summer.
		var crowd := int(e.ai.get("crowd", 1000))
		if crowd >= 1000:
			e.needs["food"] = 100.0
			e.ai.erase("starving_since")
			return true
		var grass := drain * crowd / 1000.0
		e.needs["food"] = clampf(float(e.needs.get("food", 100.0)) + (grass if drained else grass - drain), 0.0, 100.0)
	elif not drained:
		e.needs["food"] = maxf(0.0, float(e.needs.get("food", 100.0)) - drain)
	if hungry(e) and int(e.owner) >= 0:   # 0.57: a cat takes its fish or meat from the stores at home; 0.79: every kept animal its feed
		_feed_itself(world, defs, e)
	if float(e.needs.food) > 0.0:
		e.ai.erase("starving_since")
		return true
	if not e.ai.has("starving_since"):
		e.ai["starving_since"] = world.time
	elif world.time - int(e.ai.starving_since) >= starves_after(defs, e) * Clock.DAY:
		if leaves_starving(defs, e):
			_stray(world, defs, e, true)   # 1.6 (starving_pets_leave): a cat fends for itself, a stray again
		else:
			_starve(world, defs, e)
		return false
	return true


## 0.57 (playtest: "cats should feed themselves from stores but eat only fish and meat"): a
## hungry one of a kind that `self_feeds` eats one round of its feed (its feed processes: fish,
## meat) from the stores at home, through the ledger. 0.79 (the designer: "Animals get fed, they
## graze"): every kept animal does, the same way: its feed processes in order, the staple first,
## seed kept back for sowing (`_spares`, as the day step fed), with nobody walking to it. Looked
## for at most once an hour (`ai.sought`, the hour), so a household with none costs nothing a
## minute; with none it stays hungry (the player's pet comes to them: systems/pets.gd) and, in
## time, starves. Only a `self_feeds` kind's meal is an event (the herd's would fill the log).
static func _feed_itself(world, defs, e) -> void:
	var hour: int = int(world.time) / Clock.HOUR
	if int(e.ai.get("sought", -1)) == hour:
		return
	e.ai["sought"] = hour
	if keeperless(world, defs, e):   # (a place nobody lives in any more feeds nobody's animals)
		return
	if e.ai.has("driven"):   # (1.5: on the road there is only the grass)
		return
	var larders: Array = feed_sources(world, defs, place_area(world, e)) if not e.ai.has("hitched") else Lazy.l(OXCARTS).larders(world, defs, e, place_area(world, e))   # (1.5: from the cart it pulls)
	if larders.is_empty():
		return
	for fpid in feed_processes(defs, e.animal):
		if _spares(defs, fpid, larders) and _take_feed(world, defs, fpid, larders):
			e.needs["food"] = 100.0
			e.ai.erase("starving_since")
			if bool(block(defs, e).get("self_feeds", false)):
				world.record("fed_itself", [e.id], {"animal": e.animal, "process": fpid})
			if Why.on:   # 1.3 (report_parity, debug builds only): a village's herd fed this way (not the player's)
				var pc = world.pc_entity()
				Why.done(fpid, pc == null or int(world.place_ids.get(Places.home_id(world, pc), -1)) != int(e.owner))
			return


## 1.6 (starving_pets_leave; the designer: "they should both just leave if they're starving and find their own food
## and become strays again"): whether a starving one of its kind walks off (a pet: a cat here, a dog in
## Companion.day), and the days at no food before it does, or dies.
static func leaves_starving(defs, e) -> bool:
	return defs.get_def("animals", e.animal).get("pet", NONE).has("leaves_after_days")


static func starves_after(defs, e) -> float:
	if leaves_starving(defs, e):
		return float(defs.get_def("animals", e.animal).pet.leaves_after_days)
	return float(block(defs, e).get("starves_after_days", 4.0))


static func _starve(world, _defs, e) -> void:
	Combat.leave_combat(world, e)
	e.alive = false
	e.action = null
	e.died = world.time
	e.cause = "hunger"
	var place := place_of(world, e)
	world.record("livestock_starved", [e.id], {"animal": e.animal, "place": place}, _is_home(world, place))


static func _is_home(world, place: String) -> bool:
	return place != "" and place == Places.home_id(world, world.pc_entity())


## Once a minute in the bubble (Animals.ai_tick drained its food first). Not in a fight:
## penned, it potters about the pen; loose, it makes for a pen of its place when one is
## near, follows someone of its place while away from home, comes back into the home
## area, or wanders.
static func ai_tick(world, defs, e) -> void:
	if not _live(world, defs, e, Clock.MINUTE, true):
		return
	if not e.combat.is_empty() or e.ai.has("sitting"):
		return   # (0.38 playtest: a hen sitting on a clutch stays put)
	if e.ai.has("hitched") and Lazy.l(OXCARTS).keep(world, e):   # 1.5: with the cart
		return
	if e.ai.has("driven") and Lazy.l("res://sim/systems/droving.gd").tick(world, defs, e):   # 1.5: on its way to market
		return
	var d: Dictionary = defs.get_def("animals", e.animal)
	var tiles: int = Animals.tiles_a_minute(d)   # (0.50.3: its pace going about)
	if e.ai.has("led_by") and not Lazy.l(RUSTLE).arrived(world, e) and _led(world, defs, e, tiles):   # 0.50.3: on a rope, ahead of the pen's rules
		return
	if e.ai.has("led"):   # 0.50.3: bought or tamed, after its new keeper (_led_by)
		var k = world.entities.get(int(e.ai.led))
		var mine := Places.area(world, place_of(world, e))
		if k == null or not k.alive or k.pos == null or k.tier != 1 or (mine.size != Vector2i.ZERO and mine.has_point(e.pos)) \
				or Combat.dist(k.pos, e.pos) > LED_WITHIN:
			e.ai.erase("led")
		else:
			if Combat.dist(k.pos, e.pos) > 1:
				_toward(world, e, k.pos, tiles, 1)
			return
	if Lazy.l(RUSTLE).tick(world, defs, e, tiles):   # 1.7: a band's, about its camp
		return
	# 0.72 (playtest: "I forgot to feed my cat and it died"): a hungry pet goes to its keeper and
	# round them (systems/pets.gd), ahead of the pen and the den.
	if Lazy.l("res://sim/systems/pets.gd").tick(world, defs, e, tiles):
		return
	var unpenned := roams(defs, e)   # 0.68: a cat roams; a pen never holds it (it was kept in one it wandered into)
	var pen = pen_at(world, defs, e.pos)
	if pen != null and unpenned:   # (and one that finds itself in one walks out: a wander never steps onto a structure)
		_toward(world, e, pen_exit(world, defs, e, pen), tiles, 0)
		return
	if pen != null:
		_wander_in(world, defs, e, pen)
		return
	var place := place_of(world, e)
	var area := Places.area(world, place)
	if unpenned and _to_den(world, defs, e, area, tiles):   # 0.57: a cat sleeps in a hut
		return
	var home_pen = null if unpenned else nearest_pen(world, defs, area, e.pos)   # 0.50: a cat keeps about the home
	# 0.57 (playtest: a sheep handed to an Eastmere villager "didn't lead it to a pen"): loose at
	# home (or on its outskirts), it makes for its kind's pen however far across home it is (it
	# only did within PEN_PULL tiles, and potterered about the village otherwise until the day
	# step put it in); away from home, a pen of home within PEN_PULL as before.
	if home_pen != null and Places.on_outskirts(world, area, e.pos):
		var mine = Lazy.l("res://sim/systems/pens.gd").kind_pen(world, defs, place, String(e.animal), e.pos)
		if mine != null:
			home_pen = mine
		_toward(world, e, pen_tile(world, defs, home_pen, e.pos), tiles, 0)
		return
	if home_pen != null and Combat.dist(Vector2i(home_pen.pos[0], home_pen.pos[1]), e.pos) <= PEN_PULL:
		_toward(world, e, pen_tile(world, defs, home_pen, e.pos), tiles, 0)
		return
	var at_home: bool = area.size != Vector2i.ZERO and area.has_point(e.pos)
	if not at_home:
		var keeper = _nearest_keeper(world, e, place)
		if keeper != null:
			if Combat.dist(keeper.pos, e.pos) > 2:
				_toward(world, e, keeper.pos, tiles, 1)
			return
		if area.size != Vector2i.ZERO:
			_toward(world, e, area.get_center(), tiles, 0)
			return
	Animals._wander(world, e, tiles)


## 0.57 (playtest: "Tame cats and dogs should sleep in huts"): from DEN_FROM to DEN_UNTIL a kept
## cat goes in to the dwelling at home nearest it (a tile of it, `ai.den`) and lies still there;
## by day it keeps about the home as before. True while that decided its minute.
const DEN_FROM := 21
const DEN_UNTIL := 6

static func night(world) -> bool:
	var h := Clock.hour(world.time)
	return h >= DEN_FROM or h < DEN_UNTIL


static func _to_den(world, defs, e, area: Rect2i, tiles: int) -> bool:
	if not night(world):
		e.ai.erase("den")
		return false
	if area.size == Vector2i.ZERO:
		return false
	var den = e.ai.get("den")
	var at := Vector2i(-1, -1)
	if den != null and world._dwelling_at.has(Vector2i(int(den[0]), int(den[1]))):
		at = Vector2i(int(den[0]), int(den[1]))
	else:
		at = den_tile(world, defs, area, e.pos)
		if at.x < 0:
			return false
		e.ai["den"] = [at.x, at.y]
	if e.pos != at:
		_toward(world, e, at, tiles, 0)
	return true


## A tile inside the dwelling at home nearest `from` (walkable), or (-1, -1).
static func den_tile(world, defs, area: Rect2i, from: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for row in Places._dwellings(world, defs, area):
		var s: Dictionary = row[0]
		var fp: Array = row[2]
		for dy in int(fp[1]):
			for dx in int(fp[0]):
				var p := Vector2i(int(s.pos[0]) + dx, int(s.pos[1]) + dy)
				var d := Combat.dist(p, from)
				if d < best_d and world.map.walkable(p):
					best = p
					best_d = d
	return best


## 0.57 (playtest: "I should be able to rename them once they're tame"): a name of one's own for a
## kept animal of one's household that keeps about the home (a cat), or one's companion (a
## dog). `ai.named` keeps it from then on: growing up or changing hands no longer renames it.
static func name_refusal(world, defs, e, a, raw: String) -> String:
	if a == null or a.kind != "animal" or not a.alive:
		return "There's no animal there."
	var Companion = Lazy.l("res://sim/systems/companion.gd")
	var yours: bool = Companion.keeper(world, a) == e
	if not yours and is_kept(a) and bool(block(defs, a).get("unpenned", false)):
		yours = place_of(world, a) != "" and place_of(world, a) == Places.home_id(world, e)
	if not yours:
		return "Only a cat of your household, or a dog that follows you, can be given a name."
	if Lazy.l("res://sim/systems/villages.gd").clean_name(raw) == "":
		return "A name is a few letters (and spaces, hyphens or apostrophes)."
	return ""


static func give_name(world, defs, e, a, raw: String) -> String:
	var why := name_refusal(world, defs, e, a, raw)
	if why != "":
		return why
	var was: String = a.name
	a.name = Lazy.l("res://sim/systems/villages.gd").clean_name(raw)
	a.ai["named"] = 1
	world.record("named_animal", [e.id, a.id], {"animal": String(a.animal), "from": was, "to": String(a.name)}, e.id == world.pc)
	return ""


## An hour in the settlement tier: its food, nothing else (it's in its pen, or where it was).
static func hour(world, defs, e) -> void:
	_live(world, defs, e, Clock.HOUR, false)
	if e.alive and int(e.owner) >= 0:
		Lazy.l(RUSTLE).hour(world, defs, e)   # 1.7: a band's, at its camp


## The day change in live play (Sim.step, both tiers): loose animals outside their home
## area may be lost; a herd in season may have young.
static func day_change(world, defs) -> void:
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own herds; the wild and the strays in the rest's)
	for place in world.map.places:
		if not Night.mine_place(String(place.id)):
			continue
		var herd := owned(world, place.id)
		if herd.is_empty():
			continue
		var area: Rect2i = place.area
		for a in herd.duplicate():
			# 0.57: a loose one beyond home and its outskirts (pens stand there too); one kept about the
			# home (a cat) only when it's hungry (playtest: "A cat strayed and was lost": a fed cat
			# that had pottered a tile past the area at midnight was lost a quarter of the time).
			var loose: bool = pen_at(world, defs, a.pos) == null and not Places.on_outskirts(world, area, a.pos) and not a.ai.has("led_by") and not (a.ai.has("driven") and Lazy.l("res://sim/systems/droving.gd").keep(world, a)) \
					and not (a.ai.has("hitched") and Lazy.l(OXCARTS).keep(world, a))   # 1.5 (harnessed_strays): one in the shafts isn't loose, wherever its cart stands
			if loose and bool(block(defs, a).get("unpenned", false)) and not hungry(a):
				loose = false
			if loose and Lazy.l("res://sim/systems/feral.gd").kept_company(world, String(place.id), a):
				loose = false   # 1.6 (stray_walks_off): not from beside its keeper
			if loose and world.rng.randf() < STRAY_CHANCE:
				_stray(world, defs, a)
				herd.erase(a)
		Lazy.l("res://sim/systems/pens.gd").crowd(world, defs, String(place.id))   # 0.57: a pen over its room, its grass shared out
		_births(world, defs, place, herd)
	if not Night.whole():
		return
	var pt := Prof.t()
	Lazy.l("res://sim/systems/feral.gd").day(world, defs)   # 0.48: the feral herds' day
	pt = Prof.lap("livestock feral", pt)
	claim_strays(world, defs, true)   # 0.38: a household with a pen claims an animal nobody keeps (out of sight)
	pt = Prof.lap("livestock claim_strays", pt)


## 1.6 (stray_walks_off): it walks off and is nobody's, and can be tamed again (Feral.wander_off). Which way it
## went is told, and where a herd of it was last known is on the land map, for its own household (HerdTales).
static func _stray(world, defs, e, unfed := false) -> void:   # (`unfed`: starving, off to find its own food)
	var place := place_of(world, e)
	var data := {"animal": e.animal, "place": place}
	if unfed:
		data["unfed"] = 1
	if e.ai.has("named"):
		data["nm"] = String(e.name)
	var from: Vector2i = e.pos
	var to: Vector2i = Lazy.l("res://sim/systems/feral.gd").wander_off(world, defs, e, place)
	data["way"] = Places.bearing(Rect2i(from, Vector2i.ONE), to)
	world.record("strayed", [e.id], data, _is_home(world, place))
	if _is_home(world, place):
		Lazy.l("res://sim/systems/herd_tales.gd").strayed(world, defs, e)


## Two fed animals of a kind that breeds, in season, under max_herd: a chance of one more.
static func _births(world, defs, place: Dictionary, herd: Array) -> void:
	var season := Clock.season(world.time, defs.config.calendar)
	var by_kind := {}
	for a in herd:
		if not by_kind.has(a.animal):
			by_kind[a.animal] = []
		by_kind[a.animal].append(a)
	var kinds: Array = by_kind.keys()
	kinds.sort()
	for kind in kinds:
		var ld: Dictionary = defs.get_def("animals", kind).get("livestock", NONE)
		if not ld.has("breeds") or not season in ld.breeds.seasons:
			continue
		var group: Array = by_kind[kind]
		var fed := 0
		for a in group:
			if not hungry(a) and not young(world, a):   # 0.38 playtest: grown parents
				fed += 1
		if fed < 2 or group.size() >= int(ld.breeds.max_herd):
			continue
		var room: float = Lazy.l("res://sim/systems/pens.gd").breed_room(world, defs, String(place.id), kind)   # 0.57: none while the pens are full
		if room <= 0.0:
			continue
		if world.rng.randf() >= float(ld.breeds.chance_per_day) * PLAIN_BIRTH * room:  # (0.79: the plain rate; care is gone)
			continue
		var parent = group[0]
		for a in group:   # (1.5: its mother: one of the grown and fed)
			if not hungry(a) and not young(world, a):
				parent = a
				break
		var n: int = mini(Cattle.litter(world, ld), int(ld.breeds.max_herd) - group.size())   # 0.70: a pig's litter
		for i in n:
			var kid := keep(world, defs, kind, place.id, birth_spot(world, defs, place.id, parent, kind), parent.tier)
			for key in ["led_by", "led_from", "led"]:   # (its mother on her way home: it follows whom she follows)
				if parent.ai.has(key):
					kid.ai[key] = int(parent.ai[key])
			_newborn(world, defs, kid)
			group.append(kid)
			world.record("born_animal", [kid.id], {"animal": kind, "place": place.id, "litter": n} if n > 1 else {"animal": kind, "place": place.id}, _is_home(world, place.id) and i == 0)


## Where a kid is born: beside its mother. One in a pen has hers in it (0.61: its kind's pen, whose room let it be
## born). 1.5 (born_beside_mother; the designer, bringing sheep home: "the new lamb magically appeared in the pen
## before i'd got the sheep home"): out of a pen, it is on the ground by her, wherever she is.
static func birth_spot(world, defs, place_id: String, mother, kind: String) -> Vector2i:
	if mother.pos == null or pen_at(world, defs, mother.pos) != null:
		return herd_spot(world, defs, place_id, mother.pos, kind)
	var p := Places.free_beside(world, Rect2i(mother.pos, Vector2i.ONE), mother.pos)
	return p if p.x >= 0 else mother.pos


## The day step (Chronicle._settlement_day): a place's whole day with its animals, from the
## same state the bubble uses. Carcasses a day old go; each animal grazes or eats from the
## stores by itself (0.79: `_live`) or starves; the fed give their product into the store, by
## the best handler's skill; then the births. Everyone is put in the
## pen (or the home area) and the settlement tier.
## 0.49 (systems/tier3.gd): `live` is a far village's day in tier 3: {herd: its animals in tier
## 3, chores: false for the catch-up as it comes back into tier 2 (food and feed only)}. Each
## animal's own time since its last (`t2.t3`); no births (the live day's turn has them).
static func day(world, defs, place: Dictionary, members: Array, store, live := {}) -> void:
	var home: Rect2i = place.area
	var owner_id: int = int(world.place_ids.get(place.id, -1))
	for id in world.entity_ids().duplicate():
		var a = world.entities[id]
		if a.kind == "animal" and int(a.owner) == owner_id and not a.alive and world.time - int(a.died) >= Clock.DAY:
			Animals.remove(world, a)
	var herd: Array = live.herd if live.has("herd") else owned(world, place.id)
	if herd.is_empty():
		return
	var chores: bool = bool(live.get("chores", true))
	if store == null:
		store = _store_in(world, home)
	var handler = _best_handler(members)
	var pen = nearest_pen(world, defs, home, home.get_center())
	var Pens = Lazy.l("res://sim/systems/pens.gd")
	for a in herd:
		Combat.leave_combat(world, a)
		var span := Clock.DAY
		if live.is_empty():
			a.tier = 2
		else:
			a.tier = 3
			span = maxi(0, world.time - int(a.t2.get("t3", world.time)))
			a.t2["t3"] = world.time
		a.action = null
		a.ai.erase("led_by")   # 0.50.3: nobody leads one through a day at once
		if (a.ai.has("hitched") and Lazy.l(OXCARTS).keep(world, a)) or (a.ai.has("driven") and Lazy.l("res://sim/systems/droving.gd").keep(world, a)):   # 1.5: with the cart, or its drover
			_live(world, defs, a, span, false)
			continue
		var own = pen_at(world, defs, a.pos)   # 0.50.3: one already in a pen of its own keeps to it (hens led to one pen, goats to another)
		if own != null and roams(defs, a):   # 0.68: a cat found in a pen at the day's turn goes out about the home
			a.pos = _open_tile(world, home)
			own = null
		var mine = Pens.kind_pen(world, defs, String(place.id), String(a.animal), a.pos) if pen != null else null   # 0.57: its kind's pen
		if own != null and not bool(block(defs, a).get("unpenned", false)) and (mine == null or not Pens.misplaced(world, defs, a)):
			pass
		elif pen != null and not bool(block(defs, a).get("unpenned", false)):   # (0.50: a cat keeps about the home)
			a.pos = pen_tile(world, defs, mine if mine != null else pen, a.pos)
		elif not home.has_point(a.pos):
			a.pos = _open_tile(world, home)
		_live(world, defs, a, span, false)   # (0.79: it eats from the stores by itself there)
	Pens.crowd(world, defs, String(place.id))   # 0.57: the day's grass in a pen over its room (before the next day's grazing)
	if not chores:
		return
	if handler != null and store != null:
		var kinds := {}
		for a in herd:
			if yield_ready(world, defs, a):
				kinds[a.animal] = true
		var ks: Array = kinds.keys()
		ks.sort()
		for kind in ks:
			var ypid := process_for(defs, kind, "yield")
			if ypid == "":
				continue
			var ready := herd.filter(func(a): return a.animal == kind and yield_ready(world, defs, a))
			var made := _yield_into(world, defs, handler, ypid, ready, store)
			world.record("made", [handler.id], {"process": ypid, "made": made})
	if handler != null and store != null:   # 0.38 playtest: eggs to spare set in the nest (the clutch is brooded in Chronicle's day, Livestock.brood)
		var job := egg_job(world, defs, handler, home, store)
		if not job.is_empty():
			var nest = structure(world, int(job.nest))
			if nest != null:
				_set_from(world, defs, handler, nest, String(job.item), int(job.qty), [handler.inventory, store.storage] + feed_sources(world, defs, home).filter(func(x): return not is_same(x, store.storage)))   # 0.58: the cellar's eggs too
	var hand = _best_handler(members.filter(func(m): return m.id != world.pc))
	if hand != null:   # 0.70, 1.6 (systems/cattle.gd): what won't get through the winter, and what is starving
		Cattle.cull_day(world, defs, hand, String(place.id), herd, home)
	if live.is_empty():
		_births(world, defs, place, owned(world, place.id))


static func _store_in(world, area: Rect2i) -> Variant:
	for s in Places.in_area(world, area):
		if s.has("storage") and (world._defs == null or (Places.is_store(world._defs, s) and Places.general(world._defs, s))):   # (0.58: nor a craft's)
			return s   # (0.40: never a granary or a cellar: milk and fodder go in here)
	return null


## 0.48 (the player's world: every goat at the homestead starved in the winter of day 1731, in
## the century skip): the storages of every store at home, in the world's order. The day step
## fed the herd from the first store in the area only, while the household cut and put away
## its hay by the store beside the bed of whoever was listed first; once that was someone who
## slept by another store (Hale had died), the herd went into winter with its hay out of reach.
## (Reproduced on his day-129 export: six goats dead on winter day 6 beside 105 hay.) The
## bubble and the hourly tier had the same fault (each looked in their own bed's store), and a
## granary's barley was never a hen's. Feed is looked for, counted and taken in all of them.
static func feed_sources(world, defs, home: Rect2i) -> Array:
	var out := []
	if home.size == Vector2i.ZERO:
		return out
	for s in Places.stores(world, defs, home):
		out.append(s.storage)
	return out


static func _best_handler(members: Array) -> Variant:
	var best = null
	for m in members:
		if m.alive and (best == null or float(m.skills.get("animal_handling", 0.0)) > float(best.skills.get("animal_handling", 0.0))):
			best = m
	return best


## Takes one round of a feed process's inputs from the sources (all or nothing), through
## the ledger. True if the animal was fed.
static func _take_feed(world, defs, fpid: String, sources: Array) -> bool:
	var inputs: Array = defs.get_def("processes", fpid).inputs
	for inp in inputs:
		var have := 0
		for src in sources:
			have += Inventory.count(src, inp.item)
		if have < int(inp.qty):
			return false
	for inp in inputs:
		var left := int(inp.qty)
		for src in sources:
			if left <= 0:
				break
			var got := Inventory.take(src, inp.item, left)
			left -= got.qty
		world.ledger_change(inp.item, -int(inp.qty))
	return true


static func _fed(world, defs, by, a, fpid: String) -> void:
	a.needs["food"] = 100.0
	a.ai.erase("starving_since")
	var d: Dictionary = defs.get_def("processes", fpid)
	Work.grow_skill(defs, by, d.get("skill", ""), float(d.labour_minutes) / 60.0)
	world.record("fed_animal", [by.id, a.id], {"animal": a.animal, "process": fpid})


## The product of each animal given, by the handler's skill (Work._yield), into a store
## (what it has no slot for goes into the handler's pack) or the handler's pack when
## `store` is null; the ledger entered; each animal marked as having given today.
## Returns what was made ({item: qty}).
static func _yield_into(world, defs, handler, pid: String, animals: Array, store) -> Dictionary:
	var d: Dictionary = defs.get_def("processes", pid)
	var made := {}
	var today := Clock.day(world.time)
	for a in animals:
		var product: Dictionary = block(defs, a).get("product", NONE)
		if product.is_empty():
			continue
		var n := Work.yield_of(world, defs, handler, d, float(product.qty) * PLAIN_YIELD)  # (0.79: the plain rate; care is gone)
		var dest: Array = handler.inventory
		if store != null:
			# 0.58: where it belongs (milk and eggs to a cellar, wool to the workshop), else the store
			var to = Places.store_for(world, defs, handler, Places.home_area(world, handler), String(product.item))
			var slots: int = defs.get_def("structures", store.type).storage.slots
			if to != null:
				dest = to.storage
			elif Inventory.count(store.storage, product.item) > 0 or store.storage.size() < slots:
				dest = store.storage
		Inventory.add(dest, product.item, n)
		world.ledger_change(product.item, n)
		a.ai["yielded_day"] = today
		made[product.item] = int(made.get(product.item, 0)) + n
	if store != null and not made.is_empty():  # the bubble's rounds grow skill in Work._complete
		Work.grow_skill(defs, handler, d.get("skill", ""), float(d.labour_minutes) / 60.0)
	return made


# --- moving (placed directly, like wild animals: no walk action, so idle time skips) --------

## Steps along the route to `to`, up to `tiles`, stopping `stop_at` tiles short.
static func _toward(world, e, to: Vector2i, tiles: int, stop_at: int) -> void:
	if Combat.dist(e.pos, to) <= stop_at:
		return
	var path := Pathing.find(world.map, e.pos, to)
	for i in mini(tiles, path.size()):
		if Combat.dist(e.pos, to) <= stop_at:
			return
		Animals.go(e, path[i])   # 0.50.3: a step at a time (Animals.ai_tick spreads them over the minute)


## Now and then a step toward another tile of the pen. 0.50.3 (playtest: penned hens and goats
## were "kind of manic... less often"): once in `pen_step_minutes` (the livestock block; 6 when
## not given) on average, a single step, glided at an unhurried walk (PEN_STEP_GLIDE x its walk
## a tile); the rest of the time it stands, grazes or pecks. The same draws as before.
const PEN_STEP_MINUTES := 6.0
const PEN_STEP_GLIDE := 1.5

static func _wander_in(world, defs, e, pen: Dictionary) -> void:
	if world.rng.randf() >= 1.0 / maxf(1.0, float(block(defs, e).get("pen_step_minutes", PEN_STEP_MINUTES))):
		return
	var tiles := pen_tiles(world, defs, pen)   # 0.45: the whole joined pen
	var fp: Array = defs.get_def("structures", pen.type).footprint
	var p := Vector2i(-1, -1)
	if tiles.size() <= int(fp[0]) * int(fp[1]):   # a pen on its own: as it always was (the same draws)
		p = Vector2i(pen.pos[0] + world.rng.randi_range(0, int(fp[0]) - 1), pen.pos[1] + world.rng.randi_range(0, int(fp[1]) - 1))
	else:
		p = tiles[world.rng.randi_range(0, tiles.size() - 1)]
	if world.map.walkable(p):
		_amble_to(world, e, p, 1)
		e.ai["step_hint"] = int(PEN_STEP_GLIDE * float(defs.get_def("animals", e.animal).walk_seconds))   # (Animals._spread: the step's glide)


## 0.50.3 (playtest: animals "magically appear several tiles away"): toward a tile a step at a
## time (at most `most`), straight there as the ground allows (Animals.go: the minute spreads them).
static func _amble_to(world, e, p: Vector2i, most := 12) -> void:
	for i in most:
		if e.pos == p:
			return
		# 0.91.1: four ways: along the longer side first, else the other
		var d: Vector2i = p - e.pos
		var along_x := absi(d.x) >= absi(d.y)
		var first := Vector2i(signi(d.x), 0) if along_x else Vector2i(0, signi(d.y))
		var other := Vector2i(0, signi(d.y)) if along_x else Vector2i(signi(d.x), 0)
		var next: Vector2i = e.pos + first
		if not world.map.walkable(next):
			next = e.pos + other
			if next == e.pos or not world.map.walkable(next):
				return
		Animals.go(e, next)


## The nearest living person of the animal's place within FOLLOW_WITHIN, in the bubble.
static func _nearest_keeper(world, e, place: String) -> Variant:
	var best = null
	var best_d := 1 << 30
	if place == "":
		return null
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.kind != "person" or not o.alive or o.pos == null or o.tier != 1 or Places.home_id(world, o) != place:
			continue
		var dd := Combat.dist(o.pos, e.pos)
		if dd <= FOLLOW_WITHIN and dd < best_d:
			best = o
			best_d = dd
	return best


# --- 0.50.3: leading an animal to another pen -----------------------------------------------
#
# Playtest: "is there a way to move animals between pens? just so I can have all the hens in one
# place, all the goats in one place". Someone of its household beside it (or beside the pen
# it is in) takes it on a rope (`lead_animal {animal, all?}`: `all` leads every grown one of
# that kind in the same pen): `ai.led_by` the leader's id, `ai.led_from` the pen it was in
# (-1 loose). Led, it follows one tile behind, out of its pen too, ahead of the pen rules;
# once the leader stands in or beside a pen of its home that isn't the one it left, it steps
# in and is let go there, and a penned animal keeps to its own pen from then on (the day step
# and promotion keep it there too). `let_go {animal}` ends it where it stands; so does the
# leader being gone, asleep, out of the bubble or more than LEAD_MOST tiles off. Events
# `led_animal`, `let_go_animal` {why}. Villagers don't, but the command is everyone's.

const LEAD_MOST := 12
const OXCARTS := "res://sim/systems/oxcarts.gd"
const RUSTLE := "res://sim/systems/rustle.gd"   # 1.7: animals robbers have taken

## Why `e` can't take `a` on a rope now ("" if they can).
static func lead_refusal(world, defs, e, a) -> String:
	if a == null or a.kind != "animal" or not a.alive or not is_kept(a):
		return "There's no animal of yours there to lead."
	var place := place_of(world, a)
	if place == "" or Places.home_id(world, e) != place:
		return "That %s isn't your household's to lead." % label(defs, a.animal)
	if a.ai.has("sitting"):
		return "She's sitting on a clutch: leave her be."
	if a.ai.has("driven"):   # 1.5 (systems/droving.gd)
		return "It's being taken to market."
	if a.ai.has("hitched"):   # 1.5 (systems/oxcarts.gd)
		return "She's hitched to a cart: unhitch her first."
	if a.tier != 1 or a.pos == null or e.pos == null or not _within_reach(world, defs, e, a):
		return "Go up to it first."
	if int(a.ai.get("led_by", -1)) == int(e.id):
		return "You're leading it already."
	return ""


static func _within_reach(world, defs, e, a) -> bool:
	if Combat.dist(a.pos, e.pos) <= 1:
		return true
	var pen = pen_at(world, defs, a.pos)
	return pen != null and touches_pen(world, defs, pen, e.pos)


## Takes `a` (and, with `all`, every grown one of its kind in the same pen that may be led) on
## a rope. Returns how many, or the refusal's words as a String.
static func lead(world, defs, e, a, all := false) -> Variant:
	var why := lead_refusal(world, defs, e, a)
	if why != "":
		return why
	var led := [a]
	var pen = pen_at(world, defs, a.pos)
	if all and pen != null:
		var group := pen_group(world, defs, pen)
		for o in owned(world, place_of(world, a)):
			if o != a and o.animal == a.animal and o.tier == 1 and not young(world, o) and lead_refusal(world, defs, e, o) == "":
				var op = pen_at(world, defs, o.pos)
				if op != null and group.has(op):
					led.append(o)
	for o in led:
		var from = pen_at(world, defs, o.pos)
		o.ai["led_by"] = int(e.id)
		o.ai["led_from"] = group_id(world, defs, from) if from != null else -1
	world.record("led_animal", [e.id, a.id], {"animal": String(a.animal), "n": led.size()})
	return led.size()


## Ends the lead on `a` where it stands. "" or why not.
static func let_go(world, defs, e, a) -> String:
	if a == null or a.kind != "animal" or not a.ai.has("led_by"):
		return "It isn't on a rope."
	if int(a.ai.led_by) != int(e.id):
		return "Someone else is leading it."
	_unlead(world, a, "let_go")
	return ""


static func _unlead(world, a, why: String) -> void:
	Pens.forget(world, place_of(world, a))   # 0.57: what's in each pen has changed
	var by: int = int(a.ai.get("led_by", -1))
	a.ai.erase("led_by")
	a.ai.erase("led_from")
	world.record("let_go_animal", [by, a.id], {"animal": String(a.animal), "why": why})


## A led animal's minute: true when the lead decided it (the pen rules wait), false when it
## has just ended (the usual rules go on from where it stands).
static func _led(world, defs, e, tiles: int) -> bool:
	var leader = world.entities.get(int(e.ai.led_by))
	var why := ""
	if leader == null or not leader.alive or leader.pos == null:
		why = "gone"
	elif leader.action != null and String(leader.action.type) == "sleep":
		why = "asleep"
	elif leader.tier != 1:
		why = "away"
	elif Combat.dist(leader.pos, e.pos) > LEAD_MOST:
		why = "too_far"
	if why != "":
		_unlead(world, e, why)
		return false
	var from: int = int(e.ai.get("led_from", -1))
	var area := place_area(world, e)
	if roams(defs, e):   # 0.68: a cat on a rope only follows: no pen takes it in
		if Combat.dist(leader.pos, e.pos) > 1:
			_toward(world, e, leader.pos, tiles, 1)
		return true
	var here = pen_at(world, defs, e.pos)
	if here != null and group_id(world, defs, here) != from and Places.on_outskirts(world, area, Vector2i(here.pos[0], here.pos[1])):
		_unlead(world, e, "penned")   # in a new pen of its home: it stays there
		return true
	# The leader at a pen of its home other than the one it left: in it goes.
	for s in Places.in_area(world, area):
		if is_pen(defs, s) and group_id(world, defs, s) != from and (touches_pen(world, defs, s, leader.pos) or pen_at(world, defs, leader.pos) == s):
			_toward(world, e, pen_tile(world, defs, s, e.pos), tiles, 0)
			return true
	if Combat.dist(leader.pos, e.pos) > 1:
		_toward(world, e, leader.pos, tiles, 1)
	return true


# --- tiers --------------------------------------------------------------------------------

## Where a promoted animal stands: its place's pen if it was penned when it left the
## bubble, else where the hours left it.
static func placement(world, defs, e) -> Vector2i:
	if (e.ai.has("hitched") and Lazy.l(OXCARTS).keep(world, e)) or (e.ai.has("driven") and Lazy.l("res://sim/systems/droving.gd").keep(world, e)):   # 1.5
		return e.pos
	var area := place_area(world, e)
	if e.t2.get("penned", false) and not roams(defs, e):   # (0.68: a cat is never put back in one)
		var pen = pen_at(world, defs, e.pos)   # 0.50.3: the pen it was in, before the nearest
		if pen == null:
			pen = nearest_pen(world, defs, area, e.pos)
		if pen != null:
			return pen_tile(world, defs, pen, e.pos)
	if e.pos != null and world.map.walkable(e.pos):
		return e.pos
	var p := Places.free_beside(world, Rect2i(e.pos, Vector2i.ONE), e.pos) if e.pos != null else Vector2i(-1, -1)
	return p if p.x >= 0 else _open_tile(world, area)


# --- the work, from the bubble (Work.check / Work._complete) --------------------------------

## Why animal work can't be done where the worker stands ("" if it can): no animal of the
## kind within reach; nothing hungry to feed; nothing to take today; no room in the pack.
static func check(world, defs, e, pid: String, d: Dictionary) -> String:
	if not d.has("animal_work"):
		return ""
	var aw: Dictionary = d.animal_work
	var kind := String(aw.animal)
	var name := label(defs, kind)
	if String(aw.work) == "tame":   # 0.38: an animal whose keepers are gone, not one of yours
		if strays_near(world, defs, e, kind).is_empty():
			return "No %s without a keeper within reach." % name
		return "" if keeps_animals(world, e) else NOWHERE
	if String(aw.work) == "feed":   # 0.79: they eat from the stores by themselves
		return FEEDS_ITSELF
	var herd := near(world, defs, e, kind)
	if herd.is_empty():
		return "No %s of yours within reach." % name
	var target = _target_of(e, pid, herd)
	match String(aw.work):
		"yield":
			var ready := herd.filter(func(a): return yield_ready(world, defs, a))
			if ready.is_empty():
				var product: Dictionary = block(defs, herd[0]).get("product", NONE)
				var what: String = defs.get_def("items", String(product.get("item", ""))).get("label", "product").to_lower()
				if herd.all(func(a): return hungry(a)):
					return "The %s are too hungry to give any %s: they want %s in the stores at home." % [plural(defs, kind), what, food_words(defs, kind)]
				if yearly(defs, kind):   # 0.54: a fleece
					if herd.all(func(a): return young(world, a)):
						return "The %s are too young to shear." % plural(defs, kind)
					return "The %s within reach are shorn this year: the %s grows back by next %s." % [plural(defs, kind), what, _yield_seasons(defs, kind)]
				return "The %s have given today's %s already." % [plural(defs, kind), what]
			var product: Dictionary = block(defs, ready[0]).get("product", NONE)
			var added: float = float(defs.get_def("items", String(product.item)).get("weight", 0.0)) * ceili(int(product.qty) * ready.size() * Work.yield_mult_for(defs, e, String(d.get("skill", ""))))
			if Inventory.weight(defs, e.inventory) + added > Inventory.carry_limit(defs, e) + 1e-6 and not Work.spills(world, defs, e):   # (0.72.1: under way, the rest goes on a pile)
				return Work.no_room(e)
		"slaughter":
			var a = target if target != null else Combat._nearest(e, herd)
			var added := 0.0
			for s in defs.get_def("animals", a.animal).get("drops", NO_LIST):
				added += float(defs.get_def("items", s.item).get("weight", 0.0)) * int(s.qty)
			if Inventory.weight(defs, e.inventory) + added > Inventory.carry_limit(defs, e) + 1e-6 and not Work.spills(world, defs, e):   # (0.72.1: under way, the rest goes on a pile)
				return Work.no_room(e)
	return ""


## Why a process can't be done on this particular animal ("" if it can): starting work
## on one tapped on the map (Work.start with a target).
static func target_problem(world, defs, e, pid: String, target: int) -> String:
	var d: Dictionary = defs.get_def("processes", pid)
	if not d.has("animal_work"):
		return ""
	var a = world.entities.get(target)
	if a == null or a.kind != "animal" or not a.alive:
		return "That animal is gone."
	if String(d.animal_work.work) == "tame":   # 0.38
		return tame_refusal(world, defs, e, a)
	var herd := near(world, defs, e, String(d.animal_work.animal))
	if not herd.has(a):
		return "Walk over to the %s first." % label(defs, a.animal)
	if String(d.animal_work.work) == "feed":   # 0.79
		return FEEDS_ITSELF
	return ""


## The animal the work action in progress was started on, if it's within reach.
static func _target_of(e, pid: String, herd: Array) -> Variant:
	if e.action == null or e.action.type != "work" or String(e.action.process) != pid or not e.action.has("target"):
		return null
	for a in herd:
		if a.id == int(e.action.target):
			return a
	return null


## Finishes animal work beside the worker (the inputs are already taken by Work._complete):
## takes today's product from every fed animal within reach into the pack, or slaughters one
## for its drops. Returns what was made.
static func complete(world, defs, e, pid: String, d: Dictionary) -> Dictionary:
	var aw: Dictionary = d.animal_work
	var kind := String(aw.animal)
	if String(aw.work) == "tame":   # 0.38: the one tapped, else the nearest without a keeper
		var strays := strays_near(world, defs, e, kind)
		if not strays.is_empty():
			var t = _target_of(e, pid, strays)
			tame(world, defs, e, t if t != null else Combat._nearest(e, strays))
		return {}
	var herd := near(world, defs, e, kind)
	if herd.is_empty():
		return {}
	var target = _target_of(e, pid, herd)
	match String(aw.work):
		"yield":
			var ready := herd.filter(func(a): return yield_ready(world, defs, a))
			return _yield_into(world, defs, e, pid, ready, null)
		"slaughter":
			var a = target if target != null else Combat._nearest(e, herd)
			return slaughter(world, defs, e, a)
	return {}


## An animal killed for its drops, which go into the pack through the ledger (as far as
## it has room; the rest is nothing). The carcass lies a day, like any kill's, and is
## cleared by Animals.purge (or the day step): nothing is erased from under Sim's loop.
static func slaughter(world, defs, e, a) -> Dictionary:
	var got := {}
	for s in defs.get_def("animals", a.animal).get("drops", NO_LIST):
		var n := Work.dressed(world, defs, e, int(s.qty))   # 0.43: a knife dresses it for more
		if not Work.under_way(world, defs, e):   # 0.72.1: work under way spills what won't fit onto a pile (Work._spill_over)
			n = mini(n, Inventory.room_for(defs, e, s.item))
		if n <= 0:
			continue
		Inventory.add(e.inventory, s.item, n)
		world.ledger_change(s.item, n)
		got[s.item] = n
	var place := place_of(world, a)
	var data := {"animal": a.animal, "drops": got, "place": place}
	var band = Lazy.l(RUSTLE).band_with(world, a)   # 1.7: robbers eat what they took
	if a.ai.has("starving_since"):
		data["starving"] = 1   # 1.6 (cull_for_winter): told so
	elif band != null:
		data["band"] = String(band.name)
	elif e.id != world.pc:
		data["winter"] = 1   # (a villager's killing is only ever these two: Cattle.cull_target)
	world.record("slaughtered", [e.id, a.id], data, e.id == world.pc)
	if place != "":
		Cattle.culled(world, place, String(a.animal))   # 0.70: one of a kind killed today is the day's cull
	Combat.leave_combat(world, a)
	a.alive = false
	a.action = null
	a.died = world.time
	a.cause = "slaughtered"
	return got


## The Do sheet's line under animal work that can start now.
static func describe(world, defs, pid: String, e) -> String:
	var d: Dictionary = defs.get_def("processes", pid)
	if not d.has("animal_work"):
		return ""
	var kind := String(d.animal_work.animal)
	if String(d.animal_work.work) == "tame":   # 0.38
		var strays := strays_near(world, defs, e, kind)
		return "" if strays.is_empty() else tame_words(world, defs, e, Combat._nearest(e, strays))
	var herd := near(world, defs, e, kind)
	if herd.is_empty():
		return ""
	var cfg: Dictionary = defs.config.skills
	var mult: float = cfg.yield_at_zero + Work.effective_level(defs, float(e.skills.get(d.get("skill", ""), 0.0))) * cfg.yield_per_level
	match String(d.animal_work.work):
		"yield":
			var ready := herd.filter(func(a): return yield_ready(world, defs, a))
			var product: Dictionary = block(defs, herd[0]).get("product", NONE)
			var what: String = defs.get_def("items", String(product.get("item", ""))).get("label", "").to_lower()
			if yearly(defs, kind):   # 0.54: the year's fleece
				return "Shears this year's %s from the %d %s within reach: about %d %s. It grows back by next %s." % [what, ready.size(),
						label(defs, kind) if ready.size() == 1 else plural(defs, kind), int(floor(int(product.get("qty", 1)) * ready.size() * mult)), what, _yield_seasons(defs, kind)]
			return "Takes today's %s from the %d %s within reach: about %d %s." % [what, ready.size(),
					label(defs, kind) if ready.size() == 1 else plural(defs, kind), int(floor(int(product.get("qty", 1)) * ready.size() * mult)), what]
		"slaughter":
			var drops := []
			for s in defs.get_def("animals", kind).get("drops", NO_LIST):
				drops.append(defs.count_words(String(s.item), int(s.qty)))
			return "Kills a %s for %s. It can't be undone." % [label(defs, kind), Work.list_words(drops)]
	return ""


# --- the AI ---------------------------------------------------------------------------------

## The animal work most worth doing for someone's place now: {kind: pen | yield | cull |
## fodder | set_eggs, pid, animal?, item?, tag?, score}, or {} when there is none. One out of
## its pen first; then any animal with today's product to give; the cull; then, in the season
## before winter, hay to cut while the store is short of what the herd will eat; eggs to set.
## (0.79: feeding, care and mucking out are no jobs: the animals eat from the stores.)
## `only` (0.43, a chore someone was asked to see to: systems/chore_list.gd) keeps to one kind
## of job: "yield:<kind>", "cull:<kind>", "fodder" or "eggs".
static func next_job(world, defs, e, home: Rect2i, store, board = null, only := "") -> Dictionary:
	var place := Places.home_id(world, e)
	if place == "":
		return {}
	var herd := owned(world, place).filter(func(a): return a.tier == e.tier)
	if herd.is_empty():
		return {}
	# 0.43 (playtest: "every morning they all go OMG MILK THE GOATS"): a chore someone else is on
	# (systems/claims.gd), with as many hands as its work takes, is passed over for the next.
	var b: Dictionary = Claims.for_choice(world, defs, e, board)
	var busy: Dictionary = b.targets
	var free := herd.filter(func(a): return not busy.has(a.id))
	# 0.57 (playtest: "That should be the first thing villagers do when they get new animals"):
	# one on a rope to them goes to its pen first; then any of the household's out of place
	# (loose at home, or penned with another kind while its own pen has room: systems/pens.gd).
	for a in herd:
		if int(a.ai.get("led_by", -1)) == int(e.id) and not Lazy.l("res://sim/systems/haulage.gd").on(e):   # (1.5: not one led to the cart)
			return {"kind": "pen", "animal": a.id, "score": Pens.SCORE_PEN}
	if (only == "" or only == "pen") and e.id != world.pc:
		for a in Pens.out_of_place(world, defs, place, e.tier):
			var pkey := "pen:%s:%d" % [place, int(a.id)]
			if not busy.has(a.id) and not Claims.full(b, pkey, 0.25):
				return {"kind": "pen", "animal": a.id, "score": Pens.SCORE_PEN, "claim": pkey}
	var tried := {}
	for a in herd:
		if tried.has(a.animal) or not yield_ready(world, defs, a):
			continue
		tried[a.animal] = true
		var pid := process_for(defs, a.animal, "yield")
		var ykey := "yield:%s:%s" % [place, a.animal]
		if pid != "" and (only == "" or only == "yield:" + a.animal) and not Claims.full(b, ykey, float(defs.get_def("processes", pid).labour_minutes) / 60.0):
			return {"kind": "yield", "pid": pid, "animal": a.id, "score": SCORE_YIELD, "claim": ykey}
	if only == "" or only.begins_with("cull"):   # 0.70, 1.6: the winter's killing
		var cj := Cattle.cull_job(world, defs, e, free, place)
		if not cj.is_empty():
			var ckey0 := "cull:%s:%s" % [place, String(world.entities[int(cj.animal)].animal)]
			if not Claims.full(b, ckey0, float(defs.get_def("processes", String(cj.pid)).labour_minutes) / 60.0, 1):
				cj["claim"] = ckey0
				return cj
	for j in (fodder_jobs(world, defs, e, home, store) if only == "" or only == "fodder" else []):
		var hkey := "fodder:%s:%s" % [place, String(j.item)]
		if not Claims.full(b, hkey, Claims.gather_hours(defs, String(j.item), int(j.short))):
			return {"kind": "fodder", "pid": j.pid, "item": j.item, "tag": j.tag, "short": j.short, "score": SCORE_FODDER, "claim": hkey}
	var eggs := egg_job(world, defs, e, home, store) if only == "" or only == "eggs" else {}   # 0.38 playtest: eggs set in the nest in spring and summer
	if not eggs.is_empty() and Claims.on(b, "eggs:" + place) == 0:
		eggs["claim"] = "eggs:" + place
		return eggs
	return {}


## Gathering worth doing for the herd's winter: in the season before winter, for each feed
## item some gathering process yields, how short the store (and the pack) is of a winter's
## worth: [{pid, item, short, tag}]. The AI, the settlement tier and the day step all use it.
static func fodder_jobs(world, defs, e, home: Rect2i, store) -> Array:
	var out := []
	var cal: Dictionary = defs.config.calendar
	var seasons: Array = cal.seasons
	var i := seasons.find(Clock.season(world.time, cal))
	if i < 0 or seasons[(i + 1) % seasons.size()] != "winter":
		return out
	var place := Places.home_id(world, e)
	if place == "":
		return out
	var needs := {}
	if _winter_feed_defs != defs:
		_winter_feed = {}
		_winter_feed_defs = defs
	for a in owned(world, place):
		# 0.79 (speed): a kind's winter terms, worked out once (the same products, added in the same order)
		var terms = _winter_feed.get(a.animal)
		if terms == null:
			terms = []
			# 0.54.2 (found by the feed indicators): a kind that grazes in winter (the cat) wants no
			# winter fodder; counting it sent villagers out for "the cat's fish" every autumn.
			# 0.57: the cat grazes nothing now but feeds itself from the stores all year (`self_feeds`):
			# still no winter fodder for it.
			var lv: Dictionary = defs.get_def("animals", a.animal).get("livestock", NONE)
			if not ("winter" in lv.get("grazes", NO_LIST) or bool(lv.get("self_feeds", false))):
				var per_day: float = feed_per_day(defs, a.animal)   # (0.54.2: the screen's figure too)
				for inp in feed_of(defs, a.animal):
					terms.append([inp.item, per_day * float(cal.season_days) * int(inp.qty)])
			_winter_feed[a.animal] = terms
		for tm in terms:
			needs[tm[0]] = float(needs.get(tm[0], 0.0)) + float(tm[1])
	var items: Array = needs.keys()
	items.sort()
	var larders := feed_sources(world, defs, home)   # 0.48: what every store at home holds
	if larders.is_empty() and store != null:
		larders = [store.storage]
	for item in items:
		var have := Inventory.count(e.inventory, item)
		for c in larders:
			have += Inventory.count(c, item)
		var short: int = ceili(float(needs[item])) - have
		if short <= 0:
			continue
		var gpid := _gather_for(defs, item)
		if gpid == "":
			continue
		var req: Dictionary = defs.get_def("processes", gpid).get("requires", NONE)
		if req.has("season") and not Clock.season(world.time, cal) in req.season or not req.has("terrain_tag"):
			continue
		out.append({"pid": gpid, "item": item, "short": short, "tag": String(req.terrain_tag)})
	return out


static var _winter_feed := {}   # 0.79: kind -> [[item, a season's rounds], ...] ([] wants none in winter)
static var _winter_feed_defs = null


static func _gather_for(defs, item: String) -> String:
	if _gather_for_defs != defs:   # 0.46 (speed): fixed by the data, so asked of it once an item
		_gather_for_cache = {}
		_gather_for_defs = defs
	var got = _gather_for_cache.get(item)
	if got != null:
		return got
	var found := ""
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.kind == "gather" and d.outputs.any(func(o): return o.item == item):
			found = pid
			break
	_gather_for_cache[item] = found
	return found

static var _gather_for_defs = null
static var _gather_for_cache := {}


## The items the herd eats (its kinds' feed), for putting away.
static func feed_items(world, defs, e) -> Array:
	var out := []
	for a in owned(world, Places.home_id(world, e)):
		for inp in feed_of(defs, a.animal):
			if not out.has(inp.item):
				out.append(inp.item)
	out.sort()
	return out


## The bubble: a yield or cull job: work beside the animal (or the pen it's in), walking
## there first. One step per think. (Fodder is ai.gd's: it knows where the meadows are.)
static func act(world, defs, e, job: Dictionary) -> void:
	if String(job.kind) == "set_eggs":
		_act_set_eggs(world, defs, e, job)
		return
	if String(job.kind) == "pen":
		_act_pen(world, defs, e, job)
		return
	var a = world.entities.get(int(job.get("animal", -1)))
	if a == null or not a.alive or a.pos == null:
		return
	var pid := String(job.get("pid", ""))
	var d: Dictionary = defs.get_def("processes", pid)
	if d.is_empty():
		return
	if near(world, defs, e, String(d.animal_work.animal)).has(a) and Work.check(world, defs, e, pid).why == "":
		_do(world, defs, e, {"type": "work", "process": pid, "repeat": false, "target": a.id})
		return
	var spot := beside_animal(world, defs, a, e.pos)
	if spot.x >= 0 and spot != e.pos:
		_walk(world, defs, e, spot)


## 0.57: seeing one into its pen in the bubble: up to it, on the rope (with the rest of its
## kind in the pen it stands in), then to beside its kind's pen; the rope's own rule
## (`_led`) takes it in and lets it go there.
static func _act_pen(world, defs, e, job: Dictionary) -> void:
	var a = world.entities.get(int(job.get("animal", -1)))
	if a == null or not a.alive or a.pos == null or a.tier != 1:
		return
	if int(a.ai.get("led_by", -1)) != int(e.id):
		if lead_refusal(world, defs, e, a) == "":
			lead(world, defs, e, a, pen_at(world, defs, a.pos) != null)
			return
		var spot := beside_animal(world, defs, a, e.pos)
		if spot.x >= 0 and spot != e.pos:
			_walk(world, defs, e, spot)
		return
	var to = Pens.kind_pen(world, defs, place_of(world, a), String(a.animal), e.pos)
	if to == null:
		to = nearest_pen(world, defs, place_area(world, a), e.pos)
	if to == null:
		_unlead(world, a, "let_go")
		return
	if touches_pen(world, defs, to, e.pos) or pen_at(world, defs, e.pos) != null and pen_group(world, defs, to).has(pen_at(world, defs, e.pos)):
		return   # (beside it: the animal steps in on its own minute)
	var at := Places.beside(world, defs, to, e.pos)
	if at.x >= 0 and at != e.pos:
		_walk(world, defs, e, at)


## A walkable tile beside an animal, or beside the pen it stands in.
static func beside_animal(world, defs, a, from: Vector2i) -> Vector2i:
	var pen = pen_at(world, defs, a.pos)
	if pen != null:
		return Places.beside(world, defs, pen, from)
	return Places.free_beside(world, Rect2i(a.pos, Vector2i.ONE), from)


## The settlement tier (Tiers.step): the hour's job done at once, in place: every animal of
## that kind with today's product gives it into the store; one culled; one penned. Skill grows
## as in the bubble.
static func tier2_tend(world, defs, e, job: Dictionary, home: Rect2i) -> void:
	if String(job.get("kind", "")) == "set_eggs":   # 0.38 playtest: from the pack and the store into the nest, at once
		var nest = structure(world, int(job.nest))
		if nest != null:
			_set_from(world, defs, e, nest, String(job.item), int(job.qty), [e.inventory] + feed_sources(world, defs, home))   # 0.58: every store at home (the cellar's eggs)
		return
	var a = world.entities.get(int(job.get("animal", -1)))
	if a == null or not a.alive:
		return
	if String(job.get("kind", "")) == "cull":   # 0.70: slaughtered at once, the meat and hide into the stores
		Cattle.cull_away(world, defs, e, a, home)
		return
	if String(job.get("kind", "")) == "pen":   # 0.57: away from the player, set down in its kind's pen at once
		var to = Pens.kind_pen(world, defs, place_of(world, a), String(a.animal), a.pos if a.pos != null else home.get_center())
		if to != null:
			a.ai.erase("led_by")
			a.ai.erase("led_from")
			a.pos = pen_tile(world, defs, to, a.pos if a.pos != null else home.get_center())
			Pens.forget(world, place_of(world, a))
		return
	var store = Places.store(world, defs, e, home)
	var pid := String(job.get("pid", ""))
	match String(job.get("kind", "")):
		"yield":
			var ready := owned(world, Places.home_id(world, e)).filter(func(x): return x.tier == 2 and x.animal == a.animal and yield_ready(world, defs, x))
			if ready.is_empty():
				return
			var made := _yield_into(world, defs, e, pid, ready, store)
			if store == null:  # into the pack: the skill is grown here (the store path does it in _yield_into)
				var d: Dictionary = defs.get_def("processes", pid)
				Work.grow_skill(defs, e, d.get("skill", ""), float(d.labour_minutes) / 60.0)
			world.record("made", [e.id], {"process": pid, "made": made})


## Fodder from the pack into the home store (a move, no ledger), as the store has slots.
## 0.58: into the store it belongs in (Places.store_for: the storehouse), else none.
static func deposit_fodder(world, defs, e, home: Rect2i) -> void:
	if Places.store(world, defs, e, home) == null:
		return
	for item in feed_items(world, defs, e):
		var n := Inventory.count(e.inventory, item)
		if n > 0:
			Places.put_away_from(world, defs, e, home, e.inventory, item, n)


# --- taming an animal nobody keeps (0.38 playtest) --------------------------------------------
#
# Playtest: "Brackenford has a goat but noone living there to buy it off. I need a way of using
# animal handling to tame it and lure it away." The test is theft's (Theft.owner): a place
# nobody lives in any more owns nothing, so its animals are nobody's. Such an animal can be
# won over by someone beside it (process `tame_<kind>`, animal work "tame"): a try takes the
# process's labour, and comes off with `tame_chance` (warier kinds less, animal handling
# more, its feed in the pack more again: it eats from the hand, the hungrier the more
# eagerly; the feed is eaten either way). Tamed, it is the tamer's household's exactly as a
# bought one is (`owner` = their place) and follows them home. Never theft: no event, no
# regard lost. An animal someone keeps is refused with words.
#
# Villagers do it too (`claim_strays`, the day's turn live and in the day step): a household
# with a pen, within CLAIM_WITHIN tiles, whose best handler has CLAIM_MIN_SKILL, tries once a
# day for each stray, by the same chance, luring with its store's feed (the seed reserve
# kept back). Only out of the player's sight (both in the settlement tier), so nothing is
# seen to jump into a pen; never for the player's household (that is the player's to do).

const TAME_BASE := 0.6           # the chance before the animal's wariness
const TAME_PER_WILL := 0.06      # less a point of the animal's willpower (goat 5: 0.3; hen 3: 0.42)
const TAME_PER_LEVEL := 0.03     # more a level of animal handling (Work.effective_level)
const TAME_LURE := 0.15          # more with its feed in the pack, fed or not
const TAME_LURE_HUNGRY := 0.35   # and up to this much more as its food runs out
const TAME_MIN := 0.05
const TAME_MAX := 0.95
const CLAIM_WITHIN := 40         # tiles from a household's area to a stray it may claim
const CLAIM_MIN_SKILL := 2.0     # its best handler's animal handling, at least
const NOWHERE := "Nowhere to keep it: it needs a home to go to."


## Whether a place has anyone living there (`lived`: place id -> true, when the caller has it).
static func _lived_in(world, place_id: String, lived = null) -> bool:
	if lived != null:
		return lived.has(place_id)
	return not Places.members(world, place_id).is_empty()   # 0.55 (speed): the roster's


## Whether an animal of a kept kind has nobody to keep it: no owner, an owner gone (dead, or
## no longer in the world), or a place nobody lives in any more (Theft.owner's rule).
static func keeperless(world, defs, a, lived = null, by_id = null) -> bool:   # (0.58: `by_id`, place entity id -> map place id, made once by a caller asking of many)
	if a == null or a.kind != "animal" or not a.alive or not defs.get_def("animals", a.animal).has("livestock"):
		return false
	var o = world.entities.get(int(a.owner)) if int(a.owner) >= 0 else null
	if o == null:
		return true
	if o.kind == "person":
		return not o.alive
	if o.kind != "place":
		return o.kind != "group" or not o.alive   # (1.7: a band's, while there is a band)
	var place: String = place_of(world, a) if by_id == null else String(by_id.get(int(a.owner), ""))
	return place == "" or not _lived_in(world, place, lived)


## Whether someone's household is a place that can keep an animal (a map place, not a camp).
static func keeps_animals(world, e) -> bool:
	return world.place_ids.has(Places.home_id(world, e))


## The animals of a kind with no keeper within reach of someone (next to them, or in a pen
## they stand in or beside), in the bubble.
static func strays_near(world, defs, e, kind: String) -> Array:
	var out := []
	if e.pos == null:
		return out
	for a in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone, as the test below keeps)
		if a.kind != "animal" or not a.alive or a.animal != kind or a.pos == null or a.tier != 1 or not _reachable(world, defs, e, a):
			continue
		if keeperless(world, defs, a):
			out.append(a)
	return out


static func _reachable(world, defs, e, a) -> bool:
	if Combat.dist(a.pos, e.pos) <= 1:
		return true
	var pen = pen_at(world, defs, a.pos)
	return pen != null and touches_pen(world, defs, pen, e.pos)


## The feed process whose inputs the containers hold for luring a kind, or "" (the staple
## first). `reserve`: villagers keep their seed back (`_spares`).
static func lure_process(defs, kind: String, containers: Array, reserve := false) -> String:
	for fpid in feed_processes(defs, kind):
		if reserve:
			if _spares(defs, fpid, containers):
				return fpid
			continue
		var all := true
		for inp in defs.get_def("processes", fpid).inputs:
			var have := 0
			for c in containers:
				have += Inventory.count(c, inp.item)
			if have < int(inp.qty):
				all = false
		if all:
			return fpid
	return ""


## The chance one try wins an animal over (TAME_MIN..TAME_MAX): wariness (its willpower),
## the tamer's animal handling, and whether it is lured with its feed (more as it hungers).
static func tame_chance(world, defs, e, a, lured: bool) -> float:
	var pid := process_for(defs, a.animal, "tame")
	var skill := String(defs.get_def("processes", pid).get("skill", "animal_handling")) if pid != "" else "animal_handling"
	var c: float = TAME_BASE - TAME_PER_WILL * float(defs.get_def("animals", a.animal).get("willpower", 5))
	c += TAME_PER_LEVEL * Work.effective_level(defs, float(e.skills.get(skill, 0.0)))
	if lured:
		c += TAME_LURE + TAME_LURE_HUNGRY * clampf(1.0 - float(a.needs.get("food", 100.0)) / 100.0, 0.0, 1.0)
	c += Lazy.l("res://sim/systems/magic.gd").calm_tame_bonus(world, a)   # 0.42: a Calm on it goes before
	var Feral = Lazy.l("res://sim/systems/feral.gd")
	if Feral.is_feral(a) and not a.ai.has("strayed"):   # (1.6: one that strayed knows people)
		c -= Feral.TAME_WARY   # 0.48: gone wild, it is warier than a stray from a pen
	return clampf(c, TAME_MIN, TAME_MAX)


## Why `e` can't tame this animal and lead it away ("" if they can).
static func tame_refusal(world, defs, e, a) -> String:
	if a == null or a.kind != "animal" or not a.alive:
		return "That animal is gone."
	var name := label(defs, a.animal)
	if process_for(defs, a.animal, "tame") == "":
		return "A %s can't be tamed and led home." % name
	var place := place_of(world, a)
	if place != "" and place == Places.home_id(world, e):
		return "This %s is yours already." % name
	if not keeperless(world, defs, a):
		if place == "":
			return "Someone keeps this %s: not yours to lead away." % name
		return "%s's %s: not yours to lead away. Someone of %s may sell one." % [_place_words(world, place), name, Places.mid(world, place)]
	if not keeps_animals(world, e):
		return NOWHERE
	if a.pos == null or a.tier != 1 or e.pos == null or not _reachable(world, defs, e, a):
		return "Walk over to the %s first." % name
	return ""


static func _place_words(world, place_id: String) -> String:
	return Places.label(world, place_id)   # 0.45


## 0.50.3 (playtest: "make sure 'no teleporting' applies to all animals"): a tamed or bought
## animal in the bubble is no longer set down beside its new keeper: it walks after them a step
## at a time (`ai.led`, Livestock.ai_tick), out of the pen it stood in, until it is home or
## they are gone. Away (a position the hours gave it) it is set down beside them as before.
static func _led_by(world, a, keeper) -> void:
	if a.tier == 1 and a.pos != null and keeper.pos != null:
		if keeper.id != world.pc and keeper.kind == "person":   # 0.57: a villager takes it on a rope and sees it into a pen first (next_job "pen")
			a.ai["led_by"] = int(keeper.id)
			a.ai["led_from"] = -1
			return
		a.ai["led"] = int(keeper.id)
		return
	var spot := Places.free_beside(world, Rect2i(keeper.pos, Vector2i.ONE), keeper.pos)
	if spot.x >= 0:
		a.pos = spot


## One try (the process's round is done): the lure, if carried, is eaten from the hand (the
## ledger), then the roll on `world.rng`. Won, the animal is the tamer's household's and is
## set down beside them to follow them home. Returns whether it was won.
static func tame(world, defs, e, a) -> bool:
	var lure := lure_process(defs, a.animal, [e.inventory])
	var chance := tame_chance(world, defs, e, a, lure != "")   # (its hunger before it eats)
	var lure_item := _eat_lure(world, defs, a, lure, [e.inventory])
	if world.rng.randf() >= chance:
		world.record("tame_failed", [e.id, a.id], {"animal": a.animal, "lure": lure_item})
		return false
	var home := Places.home_id(world, e)
	var from := _lead_away(world, a, home, defs)
	_led_by(world, a, e)
	world.record("tamed_animal", [e.id, a.id], {"animal": a.animal, "from": from, "place": home, "lure": lure_item}, e.id == world.pc)
	return true


## A feed process's inputs eaten by the animal from the containers (the ledger); the animal
## is fed. Returns the first input's item ("" when there was no lure).
static func _eat_lure(world, defs, a, fpid: String, containers: Array) -> String:
	if fpid == "":
		return ""
	var first := ""
	for inp in defs.get_def("processes", fpid).inputs:
		var short := int(inp.qty)
		for c in containers:
			if short <= 0:
				break
			var got := Inventory.take(c, inp.item, mini(short, Inventory.count(c, inp.item)))
			short -= int(got.qty)
			world.ledger_change(inp.item, -int(got.qty))
		if first == "":
			first = String(inp.item)
	a.needs["food"] = 100.0
	a.ai.erase("starving_since")
	if a.ai.has("stray_until") and containers.size() > 0:   # 0.96: a stray cat fed at a taming keeps to where it was fed, and stays on (systems/strays.gd)
		Lazy.l("res://sim/systems/strays.gd").fed(a, a.pos)
		if a.pos != null:
			a.ai["range"] = [a.pos.x, a.pos.y]   # (its ground is where it was fed)
		var cfg: Dictionary = defs.config.get("vermin", {})
		a.ai["stray_until"] = maxi(int(a.ai.stray_until), world.time + int(cfg.get("cat_leaves_days", 10)) * Clock.DAY)
	return first


## The animal becomes a place's (as a sale makes it: `sell`), out of any fight; what it
## remembers of today's product is kept. Returns the place it was of ("" if none).
static func _lead_away(world, a, place_id: String, defs = null) -> String:
	Combat.leave_combat(world, a)
	var from := place_of(world, a)
	a.owner = int(world.place_ids[place_id])
	a.persistent = true
	var keep_ai := {}
	for k in ["yielded_day", "grown_at", "named"]:   # (0.48: a kid tamed is still a kid; 0.57: a name given is kept)
		if a.ai.has(k):
			keep_ai[k] = a.ai[k]
	a.ai = keep_ai
	a.t2 = {}
	if defs == null:
		defs = world._defs
	var ld := block(defs, a) if defs != null else NONE
	if not ld.is_empty() and not a.ai.has("named"):   # 0.48: a feral one is "Feral goat" while it's wild; a goat (or a kid) now
		a.name = String(ld.get("young_label", "")) if young(world, a) and ld.has("young_label") else String(defs.get_def("animals", a.animal).label)
	return from


## 1.3 (tame_stray_stay; the designer: "they walk around while I'm taming them, and I get to the end
## of the action and it says no stray goat without a keeper nearby because it walked off"): a try was
## only for whichever stray stood beside the tamer at its end, and the stray kept its own minute
## meanwhile (a feral one wandered its ground, a goat of an emptied village made for home), so a
## two-hour try ended "Stopped: No goat without a keeper within reach." Now the try is for one animal
## from its start (`hold_for`, from Work.start: the one tapped, else the nearest stray within reach,
## set as the action's `target`), and that animal is held (`ai.held_by`, the tamer's id): its minute
## is a still one (Animals._think) while `held` says the tamer is still at that try beside it. The
## try over, broken off, or the tamer gone or moved off, the first look lets it go. Everyone's, through
## Work.start and the one minute: the player and villagers alike.
## Ties and cost: needs and intents (an animal's minute, a person's work), bonds (the tamed animal is
## the household's); one dictionary look a minute for an animal held, nothing for any other.
const HELD := "held_by"


static func hold_for(world, defs, e, pid: String) -> void:
	var d: Dictionary = defs.get_def("processes", pid)
	if e.action == null or String(d.get("animal_work", NONE).get("work", "")) != "tame":
		return
	var a = world.entities.get(int(e.action.get("target", -1)))
	if a == null or a.kind != "animal" or not a.alive:
		var strays := strays_near(world, defs, e, String(d.animal_work.animal))
		if strays.is_empty():
			return
		a = Combat._nearest(e, strays)
		e.action["target"] = int(a.id)
	a.ai[HELD] = int(e.id)


## Whether the animal is held still for a taming now (see `hold_for`); a hold that no longer stands
## is let go here.
static func held(world, defs, a) -> bool:
	var t = world.entities.get(int(a.ai.get(HELD, -1)))
	if t != null and t.alive and t.action != null and String(t.action.get("type", "")) == "work" \
			and int(t.action.get("target", -1)) == int(a.id) and a.pos != null and t.pos != null \
			and String(defs.get_def("processes", String(t.action.get("process", ""))).get("animal_work", NONE).get("work", "")) == "tame" \
			and _reachable(world, defs, t, a):
		return true
	a.ai.erase(HELD)
	return false


## The words under a try (the Do sheet, the animal's sheet): the chance, the time, the lure.
static func tame_words(world, defs, e, a) -> String:
	var pid := process_for(defs, a.animal, "tame")
	if pid == "":
		return ""
	var lure := lure_process(defs, a.animal, [e.inventory])
	var mins := int(defs.get_def("processes", pid).labour_minutes)
	var time: String = "an hour" if mins == 60 else ("%d hours" % (mins / 60) if mins % 60 == 0 else "%d minutes" % mins)
	var odds := "About %d%% a try, %s beside it" % [roundi(tame_chance(world, defs, e, a, lure != "") * 100.0), time]
	if lure != "":
		var inp: Dictionary = defs.get_def("processes", lure).inputs[0]
		return "%s; it eats the %s in your pack from your hand. Tamed, it follows you home." % [odds, String(defs.get_def("items", String(inp.item)).label).to_lower()]
	var foods := food_words(defs, a.animal)   # (0.64: a cat's eight, "a, b or c")
	if foods == "":
		return "%s. Tamed, it follows you home." % odds
	return "%s; %s in the pack would lure it (%d%%). Tamed, it follows you home." % [odds, foods, roundi(tame_chance(world, defs, e, a, true) * 100.0)]


## The animal sheet's row (0.38): {title, sub, ok, pid}, or {} for a kind that can't be tamed.
static func tame_row(world, defs, e, a) -> Dictionary:
	var pid := process_for(defs, a.animal, "tame")
	if pid == "":
		return {}
	var skill := String(defs.get_def("processes", pid).get("skill", "animal_handling"))
	var title := "Tame and lead away (%s %d)" % [String(defs.get_def("skills", skill).get("label", "animal handling")).to_lower(), int(float(e.skills.get(skill, 0.0)))]
	var why := tame_refusal(world, defs, e, a)
	if why == "":
		why = Work.check(world, defs, e, pid).why
	if why != "":
		return {"title": title, "sub": why, "ok": false, "pid": pid}
	return {"title": title, "sub": tame_words(world, defs, e, a), "ok": true, "pid": pid}


## Villagers claim strays (the day's turn: Sim.step via day_change, and the day step). See
## the head of this section. `live`: only animals and handlers out of the player's sight.
## Draws on `world.rng` only when there is a stray and a household to claim it.
## 0.98 (check_hatching's flock, nine hens against a cap of eight: a feral hen claimed into a full
## flock): a village doesn't claim a stray of a kind it already keeps as many of as that kind's cap
## (a hen's `hatches.max_flock`, a goat's `breeds.max_herd`); a kind with no cap, no limit here.
static func _below_cap(world, defs, place_id: String, kind: String) -> bool:
	var lv: Dictionary = defs.get_def("animals", kind).get("livestock", NONE)
	var cap := int(lv.get("hatches", NONE).get("max_flock", lv.get("breeds", NONE).get("max_herd", -1)))
	return cap < 0 or _flock(world, place_id, kind) < cap


static func claim_strays(world, defs, live: bool) -> void:
	var candidates := []
	for id in world.entity_ids():
		var a = world.entities[id]
		if a.kind == "animal" and a.alive and a.pos != null and (not live or a.tier >= 2) and defs.get_def("animals", a.animal).has("livestock") \
				and process_for(defs, a.animal, "tame") != "":
			candidates.append(a)
	if candidates.is_empty():
		return
	var lived := {}
	var members := {}
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.kind == "person" and o.alive:
			var h := Places.home_id(world, o)
			if h != "":
				lived[h] = true
				if not members.has(h):
					members[h] = []
				members[h].append(o)
	var pc = world.pc_entity()
	var pc_home := Places.home_id(world, pc) if pc != null else ""
	var by_id := {}   # (place_of's answer for every keeper at once: the first map id with that entity)
	for map_id in world.place_ids:
		if not by_id.has(int(world.place_ids[map_id])):
			by_id[int(world.place_ids[map_id])] = String(map_id)
	var Pens = Lazy.l("res://sim/systems/pens.gd")
	for a in candidates:
		if not keeperless(world, defs, a, lived, by_id):
			continue
		var unpenned := bool(block(defs, a).get("unpenned", false))   # 0.50: a cat wants no pen
		var best = null
		var best_d := CLAIM_WITHIN + 1
		for place in world.map.places:
			if place.id == pc_home or not lived.has(place.id) or not world.place_ids.has(place.id):
				continue
			var d := _dist_to(place.area, a.pos)
			if d < best_d and _below_cap(world, defs, String(place.id), String(a.animal)) and (unpenned or (nearest_pen(world, defs, place.area, place.area.get_center()) != null and Pens.room_left(world, defs, String(place.id), String(a.animal)) >= Pens.room_of(defs, String(a.animal)))):   # (0.61: and room in its kind's pen)
				best = place
				best_d = d
		if best == null:
			continue
		var handler = _best_handler(members[best.id])
		if handler == null or (live and handler.tier < 2) or float(handler.skills.get("animal_handling", 0.0)) < CLAIM_MIN_SKILL:
			continue
		var pid := process_for(defs, a.animal, "tame")
		var pd: Dictionary = defs.get_def("processes", pid)
		var stores := Places.stores(world, defs, best.area).map(func(s): return s.storage)
		var lure := lure_process(defs, a.animal, stores, true)
		var chance := tame_chance(world, defs, handler, a, lure != "")
		var lure_item := _eat_lure(world, defs, a, lure, stores)
		Work.grow_skill(defs, handler, String(pd.get("skill", "")), float(pd.labour_minutes) / 60.0)
		if world.rng.randf() >= chance:
			continue
		var from := _lead_away(world, a, best.id, defs)
		var pen = null if unpenned else Pens.pen_for(world, defs, String(best.id), String(a.animal), best.area.get_center())   # (0.61: its kind's pen)
		a.pos = pen_tile(world, defs, pen, a.pos) if pen != null else _open_tile(world, best.area)
		Pens.forget(world, String(best.id))
		a.tier = 2
		a.action = null
		a.t2 = {"penned": not unpenned}   # (0.68: a cat is never remembered as penned)
		world.record("tamed_animal", [handler.id, a.id], {"animal": a.animal, "from": from, "place": best.id, "lure": lure_item})


static func _dist_to(r: Rect2i, p: Vector2i) -> int:
	var dx := maxi(r.position.x - p.x, maxi(0, p.x - (r.end.x - 1)))
	var dy := maxi(r.position.y - p.y, maxi(0, p.y - (r.end.y - 1)))
	return maxi(dx, dy)


# --- buying and selling (0.50.3: on the trade sheet, Trade's `animal:<kind>` lines) ----------
#
# Playtest (0.50.2): "Can't buy animals in spring year 1 because they cost dried berries and I
# can't dry berries. Just make them tradeable rather than a set cost of specific items." An
# animal is bartered for like anything else (Trade.animal_worth: what it gives, to whoever
# gives it up or takes it in); the fixed `livestock.price` is gone. A village still keeps its
# last breeding pair of a kind (MIN_KEPT, two grown; 0.54.2: it was its last one) and sells no young and no sitting hen.

## The kinds someone will sell one of: their place keeps more than MIN_KEPT of it, grown and
## not sitting, in the bubble, and they're at home.
static func for_sale(world, defs, seller) -> Array:
	var out := []
	var counts := _sellable_counts(world, seller)
	var kinds: Array = counts.keys()
	kinds.sort()
	for kind in kinds:
		if counts[kind] > MIN_KEPT and defs.get_def("animals", kind).has("livestock"):
			out.append(kind)
	return out


## How many of a kind `seller` would part with: what their place keeps of it (grown, not
## sitting, in the bubble) less the MIN_KEPT it keeps back.
static func sellable_count(world, _defs, seller, kind: String) -> int:
	return maxi(0, int(_sellable_counts(world, seller).get(kind, 0)) - MIN_KEPT)


static func _sellable_counts(world, seller) -> Dictionary:
	var counts := {}
	var place := Places.home_id(world, seller)
	if place == "" or seller.pos == null:
		return counts
	var mine = Lazy.l("res://sim/systems/droving.gd").animal_of(world, seller)   # 1.5: the one they have brought to sell
	if mine != null and mine.tier == 1:
		return {String(mine.animal): MIN_KEPT + 1}
	if not Places.area(world, place).has_point(seller.pos):
		return counts
	for a in owned(world, place):
		if a.tier == 1 and _sellable(world, a):   # 0.38 playtest: grown, and not sitting on eggs
			counts[a.animal] = int(counts.get(a.animal, 0)) + 1
	return counts


## The rope handed over (Trade.offer, when a table with an animal on it is agreed): one of
## `from`'s place's animals of `kind` (`a` if given, else the first that may be sold) becomes
## `to`'s place's, is set down beside them out of any pen, and follows them home. `paid` is
## what the table gave for it, for the event. Returns the animal, or null.
static func hand_over(world, defs, from, to, kind: String, paid: Dictionary, a = null) -> Entity:
	if a == null:
		a = Lazy.l("res://sim/systems/droving.gd").animal_of(world, from)   # 1.5: the one they brought
		if a != null and (String(a.animal) != kind or a.tier != 1):
			a = null
	if a == null:
		var herd := owned(world, Places.home_id(world, from)).filter(func(o): return o.animal == kind and o.tier == 1 and _sellable(world, o))
		if herd.is_empty():
			return null
		a = herd[0]
	var to_home := Places.home_id(world, to)
	if not world.place_ids.has(to_home):
		return null
	Combat.leave_combat(world, a)
	var from_place := place_of(world, a)
	a.owner = int(world.place_ids[to_home])
	a.ai = {}
	a.t2 = {}
	_led_by(world, a, to)   # 0.50.3: it walks after its new keeper, a step at a time (screen half)
	world.record("bought_animal", [to.id, from.id, a.id], {"animal": kind, "from": from_place, "price": paid}, to.id == world.pc or from.id == world.pc)
	return a


# --- young, nests and hatching (0.38 playtest) -----------------------------------------------
#
# Playtest: "Make sure goats can have kids, pun intended (as well as all other animals), and
# chickens can hatch from eggs (maybe you need to do something other than put them in
# storage)". One born or hatched is young for its kind's `young_days` (`ai.grown_at`): it
# gives no product, doesn't breed, sit or sell. A hen's young come from eggs (`hatches` on
# its livestock block): set in a nest (a structure with storage and `nest`: never a home's
# store, so nobody stocks it, eats from it or raids it; the store/take commands reach it by
# `at`), they are sat on by a fed, grown hen within SIT_WITHIN tiles (any tile of a pen the
# nest touches). Only in the kind's seasons does a hen go broody, and only while her flock
# and the eggs her household's hens are sitting on number under `max_flock`; a clutch begun
# is sat to the end. While she sits (`hen` on the nest, `ai.sitting` on her) she lays
# nothing, holds still, and the eggs don't spoil (Spoilage.tick passes the nest by). The
# clutch's progress is whole hours (`brood`); left without a hen COLD_HOURS it has gone cold
# and starts again. At `days` the eggs are used up through the ledger and each hatches by
# `chance` (world.rng) into a chick of the sitting hen's household, up to the flock's room;
# event `born_animal {hatched}`. The hour (Sim.step) and the day step (Chronicle, 24 hours
# at once) both call `brood`. Villagers set eggs (`egg_job`: in season, a nest at home that
# a hen of theirs could sit on, eggs in the pack or store, SPARE_FOOD_DAYS of food at home
# a head) in the bubble, the hourly tier and the day step; a household with hens and a pen
# and no nest wants one built (Priorities "nest"; not at the player's home: the player's to
# build). No format change: `brood`, `hen`, `cold` ride on the structure through the codec.

const SIT_WITHIN := 3          # tiles from a nest a hen sits on it from
const COLD_HOURS := 12         # a clutch left this long without a hen has gone cold
const SCORE_SET := 0.34        # setting eggs: a short job, beside care
const SPARE_FOOD_DAYS := 4.0   # villagers set eggs only with this much food at home a head


## Whether one is young (born or hatched within its kind's young_days).
static func young(world, e) -> bool:
	return world.time < int(e.ai.get("grown_at", 0))


## Marks one just born or hatched as young, for its kind's young_days.
static func _newborn(world, defs, e) -> void:
	var ld := block(defs, e)
	var days := float(ld.get("young_days", 0.0))
	if days > 0.0:
		e.ai["grown_at"] = world.time + int(days * Clock.DAY)
		e.name = String(ld.get("young_label", e.name))


static func _sellable(world, a) -> bool:
	return not young(world, a) and not a.ai.has("sitting") and not a.ai.has("hitched")


## What one is called now: "chick" while young, else "hen".
static func name_of(world, defs, e) -> String:
	var ld := block(defs, e)
	if young(world, e) and ld.has("young_label"):
		return String(ld.young_label).to_lower()
	return label(defs, e.animal)


static func is_nest(defs, s: Dictionary) -> bool:
	return s.has("storage") and bool(defs.get_def("structures", s.type).get("nest", false))


## The kind whose eggs a nest of this type hatches ("hen"), or "".
static func nest_kind(defs, type: String) -> String:
	for kind in defs.ids("animals"):
		if String(defs.get_def("animals", kind).get("livestock", NONE).get("hatches", NONE).get("nest", "")) == type:
			return kind
	return ""


static func hatching(defs, kind: String) -> Dictionary:
	return defs.get_def("animals", kind).get("livestock", NONE).get("hatches", NONE)


static func structure(world, id: int) -> Variant:
	for s in world.structures:
		if int(s.id) == id:
			return s
	return null


static func _store_list(store) -> Array:
	return [store.storage] if store != null else []


static func nest_eggs(defs, s: Dictionary) -> int:
	var kind := nest_kind(defs, s.type)
	return Inventory.count(s.storage, String(hatching(defs, kind).item)) if kind != "" else 0


## Eggs a nest can still take (its kind's clutch less what's in it); a big number for a store.
static func nest_room(defs, s: Dictionary) -> int:
	var kind := nest_kind(defs, s.type)
	if kind == "":
		return 1 << 20
	return maxi(0, int(hatching(defs, kind).clutch) - nest_eggs(defs, s))


## Why an item can't go into this nest ("" if it can).
static func nest_refusal(world, defs, s: Dictionary, item: String) -> String:
	var kind := nest_kind(defs, s.type)
	if kind == "":
		return "Nothing hatches in that."
	var hb := hatching(defs, kind)
	if item != String(hb.item):
		return "Only %ss go in a nest." % String(defs.get_def("items", String(hb.item)).label).to_lower()
	if int(s.get("brood", 0)) > 0:
		if s.has("hen"):
			return "A %s is sitting on these: she won't take more until they hatch." % label(defs, kind)
		return "This clutch has been sat on: let it hatch or go cold first."
	if nest_room(defs, s) <= 0:
		return "The nest holds %d at most." % int(hb.clutch)
	return ""


## The living animals of a kind a map place keeps (young too).
static func _flock(world, place_id: String, kind: String) -> int:
	var n := 0
	for a in owned(world, place_id):
		if a.animal == kind:
			n += 1
	return n


## Eggs a place's hens are sitting on, in every nest but `except`.
static func _eggs_sat_for(world, defs, place_id: String, except = null) -> int:
	var n := 0
	for s in world.structures:
		if s == except or not s.has("hen") or not is_nest(defs, s):
			continue
		var h = world.entities.get(int(s.hen))
		if h != null and place_of(world, h) == place_id:
			n += nest_eggs(defs, s)
	return n


## Whether a hen could sit on this nest: kept, of the nest's kind, alive, grown, fed, close
## enough, and not on another nest.
static func _can_sit(world, defs, a, s: Dictionary, kind: String) -> bool:
	if a == null or a.kind != "animal" or not a.alive or a.animal != kind or not is_kept(a) or a.pos == null:
		return false
	if young(world, a) or hungry(a) or (a.ai.has("sitting") and int(a.ai.sitting) != int(s.id)):
		return false
	return Combat.dist(a.pos, Vector2i(s.pos[0], s.pos[1])) <= SIT_WITHIN and place_of(world, a) != ""


## The hen sitting on a nest this hour: the one already there if she still can, else (in
## season for a new clutch, with room in her flock) the nearest that can, or null.
static func _sitter(world, defs, s: Dictionary, kind: String, hb: Dictionary) -> Variant:
	if s.has("hen") and _can_sit(world, defs, world.entities.get(int(s.hen)), s, kind):
		return world.entities[int(s.hen)]
	var fresh: bool = int(s.get("brood", 0)) == 0
	if fresh and not Clock.season(world.time, defs.config.calendar) in hb.seasons:
		return null
	var best = null
	var best_d := 1 << 30
	var at := Vector2i(s.pos[0], s.pos[1])
	for id in world.entity_ids():
		var a = world.entities[id]
		if not _can_sit(world, defs, a, s, kind):
			continue
		var d := Combat.dist(a.pos, at)
		if d >= best_d:
			continue
		var place := place_of(world, a)
		if fresh and _flock(world, place, kind) + _eggs_sat_for(world, defs, place, s) >= int(hb.max_flock):
			continue   # a full flock: no hen goes broody
		best = a
		best_d = d
	return best


## The nests' hours (Sim.step once an hour, Chronicle's day step 24 at once): who sits on
## what, the clutches' progress, the hatching.
static func brood(world, defs, hours: int) -> void:
	var sitting := {}
	var any := false
	for s in world.structures.duplicate():
		if not is_nest(defs, s):
			continue
		any = true
		var kind := nest_kind(defs, s.type)
		if kind == "":
			continue
		var hb := hatching(defs, kind)
		if nest_eggs(defs, s) == 0:
			s.erase("hen")
			s.erase("brood")
			s.erase("cold")
			continue
		var hen = _sitter(world, defs, s, kind, hb)
		if hen == null:
			s.erase("hen")
			if int(s.get("brood", 0)) > 0:
				s["cold"] = int(s.get("cold", 0)) + hours
				if int(s.cold) >= COLD_HOURS:
					s.erase("brood")   # gone cold: the clutch starts again (the eggs keep their age)
					s.erase("cold")
				_in_save_order(s)
			continue
		s["hen"] = hen.id
		s.erase("cold")
		hen.ai["sitting"] = int(s.id)
		sitting[hen.id] = true
		s["brood"] = int(s.get("brood", 0)) + hours
		_in_save_order(s)
		if int(s.brood) >= int(float(hb.days) * 24.0):
			_hatch(world, defs, s, hen, kind, hb)
			sitting.erase(hen.id)
	if not any:
		return   # no nests: nobody can be sitting (a nest taken down was empty, its hen got up then)
	for id in world.entity_ids():   # a hen whose clutch is done, gone cold or taken away gets up
		var a = world.entities[id]
		if a.kind == "animal" and a.ai.has("sitting") and not sitting.has(a.id):
			a.ai.erase("sitting")


## The clutch's keys last on the structure, in the codec's order, so a world and its reload
## write the same form (the save keeps a dictionary's key order).
static func _in_save_order(s: Dictionary) -> void:
	for k in ["brood", "hen", "cold"]:
		if s.has(k):
			var v = s[k]
			s.erase(k)
			s[k] = v


static func _hatch(world, defs, s: Dictionary, hen, kind: String, hb: Dictionary) -> void:
	var place := place_of(world, hen)
	var n := nest_eggs(defs, s)
	var item := String(hb.item)
	Inventory.take(s.storage, item, n)
	world.ledger_change(item, -n)
	var room: int = maxi(0, int(hb.max_flock) - _flock(world, place, kind))
	var Pens = Lazy.l("res://sim/systems/pens.gd")
	var u: int = Pens.room_of(defs, kind)
	if u > 0:   # 0.61: and no more chicks than the flock's pen has room for
		room = mini(room, Pens.room_left(world, defs, place, kind) / u)
	var at := Vector2i(s.pos[0], s.pos[1])
	var chicks := 0
	for i in n:
		if chicks >= room:
			break
		if world.rng.randf() >= float(hb.chance):
			continue
		var chick := keep(world, defs, kind, place, herd_spot(world, defs, place, at, kind), hen.tier)
		_newborn(world, defs, chick)
		chicks += 1
		world.record("born_animal", [chick.id, hen.id], {"animal": kind, "place": place, "hatched": true}, _is_home(world, place))
	if chicks == 0:
		world.record("clutch_failed", [hen.id], {"animal": kind, "place": place, "eggs": n}, false)
	s.erase("hen")
	s.erase("brood")
	s.erase("cold")
	hen.ai.erase("sitting")


## A nest at home a hen of this place could sit on (one within reach), open to more eggs.
static func _home_nest(world, defs, place_id: String, home: Rect2i, kind: String, hb: Dictionary) -> Variant:
	var hens := owned(world, place_id).filter(func(a): return a.animal == kind and not young(world, a) and a.pos != null)
	if hens.is_empty():
		return null
	for s in world.structures:
		if s.type != String(hb.nest) or not home.has_point(Vector2i(s.pos[0], s.pos[1])) or not is_nest(defs, s):
			continue
		if int(s.get("brood", 0)) > 0 or nest_room(defs, s) <= 0:
			continue
		var at := Vector2i(s.pos[0], s.pos[1])
		if hens.any(func(a): return Combat.dist(a.pos, at) <= SIT_WITHIN):
			return s
	return null


## Villagers' eggs set to hatch: {kind: "set_eggs", nest, item, qty, score}, or {}.
static func egg_job(world, defs, e, home: Rect2i, store) -> Dictionary:
	var place := Places.home_id(world, e)
	if place == "" or home.size == Vector2i.ZERO:
		return {}
	var season := Clock.season(world.time, defs.config.calendar)
	for kind in defs.ids("animals"):
		var hb := hatching(defs, kind)
		if hb.is_empty() or not season in hb.seasons:
			continue
		var have := Inventory.count(e.inventory, String(hb.item)) + (Places.count_at(world, defs, home, String(hb.item)) if store != null else 0)   # 0.58: every store at home (the cellar's eggs)
		if have <= 0:
			continue
		var room: int = int(hb.max_flock) - _flock(world, place, kind) - _eggs_sat_for(world, defs, place)
		if room <= 0:
			continue
		var nest = _home_nest(world, defs, place, home, kind, hb)
		if nest == null:
			continue
		var per_day: float = Lazy.l("res://sim/systems/priorities.gd")._per_day(defs, "nutrition")
		if float(Places.food_days(world, defs, place, per_day).days) < SPARE_FOOD_DAYS:
			continue
		var qty: int = mini(mini(nest_room(defs, nest), room), have)
		return {"kind": "set_eggs", "nest": int(nest.id), "item": String(hb.item), "qty": qty, "score": SCORE_SET}
	return {}


## Eggs moved from the sources into a nest (a move: no ledger), up to `qty` and its room.
static func _set_from(world, defs, e, nest: Dictionary, item: String, qty: int, sources: Array) -> int:
	if nest_refusal(world, defs, nest, item) != "":
		return 0
	var left := mini(qty, nest_room(defs, nest))
	var moved := 0
	for src in sources:
		if left <= 0:
			break
		var n := mini(left, Inventory.count(src, item))
		if n <= 0:
			continue
		var got := Inventory.move(src, nest.storage, item, n)
		left -= int(got.qty)
		moved += int(got.qty)
	if moved > 0:
		world.record("stored", [e.id], {"item": item, "qty": moved, "in": nest.id})
	return moved


## The bubble: eggs from the home store if the pack has none, then to the nest and in.
static func _act_set_eggs(world, defs, e, job: Dictionary) -> void:
	var nest = structure(world, int(job.nest))
	if nest == null:
		return
	var item := String(job.item)
	if Inventory.count(e.inventory, item) == 0:
		var ehome: Rect2i = Places.home_area(world, e)
		var store = Places.store_with(world, defs, ehome, item, e.pos, Places.store(world, defs, e, ehome))   # 0.58: the store holding the eggs (the cellar)
		if store == null:
			return
		if not Places.touches(defs, store, e.pos):
			_walk(world, defs, e, Places.beside(world, defs, store, e.pos))
			return
		_do(world, defs, e, {"type": "take", "item": item, "qty": int(job.qty), "at": int(store.id)})
		return
	if not Places.touches(defs, nest, e.pos):
		_walk(world, defs, e, Places.beside(world, defs, nest, e.pos))
		return
	_do(world, defs, e, {"type": "store", "item": item, "qty": mini(int(job.qty), Inventory.count(e.inventory, item)), "at": int(nest.id)})


## What a nest's sheet says: the eggs, whether a hen is sitting, how long to hatching, or why not.
static func nest_words(world, defs, s: Dictionary) -> String:
	var kind := nest_kind(defs, s.type)
	if kind == "":
		return ""
	var hb := hatching(defs, kind)
	var egg := String(defs.get_def("items", String(hb.item)).label).to_lower()
	var n := nest_eggs(defs, s)
	var hen := label(defs, kind)
	var days := float(hb.days)
	var season := Clock.season(world.time, defs.config.calendar)
	if n == 0:
		return "Empty. Set up to %d %ss in it in %s, and a fed %s within %d tiles will sit on them: they hatch in %s days, each with a %d%% chance of a %s." % [
				int(hb.clutch), egg, Words.or_list(hb.seasons), hen, SIT_WITHIN, _trim(days), roundi(float(hb.chance) * 100.0),
				String(block_of(defs, kind).get("young_label", hen)).to_lower()]
	var held := "%d %s%s (of %d)." % [n, egg, "" if n == 1 else "s", int(hb.clutch)]
	if s.has("hen"):
		var left_h: int = maxi(0, int(days * 24.0) - int(s.get("brood", 0)))
		var left_d: int = ceili(left_h / 24.0)
		var when: String = "within the day" if left_h < 24 else "about %d day%s" % [left_d, "" if left_d == 1 else "s"]
		return "%s A %s is sitting on them: they hatch in %s, and keep fresh while she sits (she lays nothing meanwhile)." % [held, hen, when]
	var why := ""
	if int(s.get("brood", 0)) > 0:
		why = "The %s has left them: they go cold in %d hours unless one sits again." % [hen, maxi(1, COLD_HOURS - int(s.get("cold", 0)))]
	elif not season in hb.seasons:
		why = "No %s goes broody in %s: they keep no better than out in the open." % [hen, season]
	else:
		var near := false
		var full := false
		var at := Vector2i(s.pos[0], s.pos[1])
		for id in world.entity_ids():
			var a = world.entities[id]
			if a.kind == "animal" and a.alive and a.animal == kind and is_kept(a) and a.pos != null and not young(world, a) and Combat.dist(a.pos, at) <= SIT_WITHIN:
				near = true
				var pl := place_of(world, a)
				if _flock(world, pl, kind) + _eggs_sat_for(world, defs, pl, s) >= int(hb.max_flock):
					full = true
		if not near:
			why = "No grown %s is within %d tiles to sit on them: a nest wants to be beside the pen." % [hen, SIT_WITHIN]
		elif full:
			why = "The flock is full (%d): no %s will go broody." % [int(hb.max_flock), hen]
		else:
			why = "A %s will settle on them within the hour (once she's fed)." % hen
	return "%s %s" % [held, why]


static func block_of(defs, kind: String) -> Dictionary:
	return defs.get_def("animals", kind).get("livestock", NONE)


## Where a household's nest goes: a free tile touching a pen at home (nearest the pen's middle), or
## (-1, -1). 1.5 (pasture_ground): the pen its hens are kept in (`place_id` given), else the one nearest
## the middle of home: beside another kind's pen no hen may be near enough to sit.
static func nest_site(world, defs, home: Rect2i, type: String, place_id := "") -> Vector2i:
	for s in _hatching_pens(world, defs, place_id, type):
		var at := _beside_pen(world, defs, home, type, s)
		if at.x >= 0:
			return at
	var pen = nearest_pen(world, defs, home, home.get_center())
	return _beside_pen(world, defs, home, type, pen) if pen != null else Vector2i(-1, -1)


## The pens (one joined pen's) a place keeps the kind that sits on `type` in; [] with none.
static func _hatching_pens(world, defs, place_id: String, type: String) -> Array:
	if place_id == "":
		return []
	var p: Dictionary = Lazy.l("res://sim/systems/pens.gd").plan(world, defs, place_id)
	for kind in p.assign:
		if String(hatching(defs, kind).get("nest", "")) == type:
			return p.groups[p.assign[kind]].structs
	return []


## Whether a nest at `at` is one hens kept in `pens` could sit on (any tile of theirs near enough).
static func _nest_in_reach(defs, pens: Array, at: Vector2i) -> bool:
	return pens.any(func(s): return _rect(defs, s).grow(SIT_WITHIN).has_point(at))


static func _beside_pen(world, defs, home: Rect2i, type: String, pen: Dictionary) -> Vector2i:
	var Building = Lazy.l("res://sim/systems/building.gd")
	var fp: Array = defs.get_def("structures", pen.type).footprint
	var r := Rect2i(pen.pos[0], pen.pos[1], fp[0], fp[1])
	var mid := Vector2i(int(pen.pos[0]) + int(fp[0]) / 2, int(pen.pos[1]) + int(fp[1]) / 2)
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var p := Vector2i(x, y)
			if r.has_point(p) or not home.has_point(p):
				continue
			if Building.placement_problem(world, defs, type, p) != "" or world.map.terrain_at(p) == "path":
				continue
			var d := Combat.dist(p, mid) * 100 + absi(p.x - mid.x) + absi(p.y - mid.y)
			if d < best_d:
				best_d = d
				best = p
	return best


## A household's want of a nest (Priorities): hens it could hatch from (two grown), a pen
## at home with room for a nest beside it, none standing or planned. The nest's type, or "".
static func nest_wanted(world, defs, place_id: String, home: Rect2i) -> String:
	if place_id == "" or place_id == Places.home_id(world, world.pc_entity()):
		return ""   # the player's home: the player's to build
	for kind in defs.ids("animals"):
		var hb := hatching(defs, kind)
		if hb.is_empty():
			continue
		var grown := owned(world, place_id).filter(func(a): return a.animal == kind and not young(world, a))
		if grown.size() < 2:
			continue
		var type := String(hb.nest)
		var nests: Array = world.structures.filter(func(s): return s.type == type and home.has_point(Vector2i(s.pos[0], s.pos[1])))
		var site := Vector2i(-1, -1)
		if not nests.is_empty():   # 1.5 (pasture_ground): one no hen of theirs can reach from their pen is no nest to them
			var pens := _hatching_pens(world, defs, place_id, type)
			if pens.is_empty() or nests.any(func(s): return _nest_in_reach(defs, pens, Vector2i(s.pos[0], s.pos[1]))):
				continue
			site = nest_site(world, defs, home, type, place_id)
			if not _nest_in_reach(defs, pens, site):
				continue
		if world.plans.any(func(pl): return pl.type == type and home.has_point(Vector2i(pl.pos[0], pl.pos[1]))):
			continue
		if site.x < 0 and nest_site(world, defs, home, type, place_id).x < 0:
			continue
		return type
	return ""


# --- words (the screen) ---------------------------------------------------------------------

## How a kept animal is doing: fed or hungry (and what it wants), and whether today's
## product is ready, taken, or withheld.
static func state_words(world, defs, e) -> String:
	if not e.alive:
		return "Dead."
	var bits := PackedStringArray()
	var ld := block(defs, e)
	if hungry(e):
		var foods := food_words(defs, e.animal)   # 0.35: everything it eats
		var wants: String = (" It eats %s from the stores at home." % foods) if foods != "" else ""
		if e.ai.has("starving_since"):
			var days: int = (world.time - int(e.ai.starving_since)) / Clock.DAY
			bits.append("Starving: %s without feed, %s in %d more.%s" % [("a day" if days == 1 else "%d days" % days) if days > 0 else "not a day yet",
					"off to find its own food" if leaves_starving(defs, e) else "dead", maxi(0, int(starves_after(defs, e)) - days), wants])
		else:
			bits.append("Hungry.%s" % wants)
	else:
		var fw: String = Cattle.forage_words(world, defs, e) if grazing(world, defs, ld) else ""   # 0.70: a pig away from the woods
		bits.append(("Fed for now. " + fw) if fw != "" else ("Fed." if grazing(world, defs, ld) else "Fed for now; it can't graze in winter."))
	if young(world, e):   # 0.38 playtest
		var days_left: int = ceili(float(int(e.ai.grown_at) - world.time) / Clock.DAY)
		bits.append("Young: grown in %s%s." % ["a day" if days_left <= 1 else "%d days" % days_left,
				(", and no %s till then" % defs.get_def("items", String(ld.product.item)).get("label", "").to_lower()) if ld.has("product") else ""])
	elif e.ai.has("sitting"):
		bits.append("Sitting on eggs in the nest: she lays nothing until they hatch.")
	if ld.has("product") and not young(world, e) and not e.ai.has("sitting"):
		var what: String = defs.get_def("items", String(ld.product.item)).get("label", "").to_lower()
		if yield_ready(world, defs, e):
			bits.append(("Its %s has grown out: shear it this %s." % [what, _yield_seasons(defs, e.animal)]) if yearly(defs, e.animal) else ("Its %s is ready." % what))
		elif yearly(defs, e.animal):   # 0.54: a fleece
			bits.append(("Shorn this year: its %s grows back by next %s." if yielded_this_year(world, defs, e) else "Its %s is growing: shear it in %s.") % [what, _yield_seasons(defs, e.animal)])
		elif int(e.ai.get("yielded_day", -1)) == Clock.day(world.time):
			bits.append("Today's %s is taken." % what)
		elif hungry(e):
			bits.append("No %s while it's hungry." % what)
	return " ".join(bits)


static func _trim(x: float) -> String:
	return str(int(x)) if x == floorf(x) else "%.1f" % x


# --- older worlds (0.79) ----------------------------------------------------------------------

## Items no longer in the game (0.79: manure, with mucking out and spreading it).
const RETIRED_ITEMS := ["manure"]
## Claims (systems/claims.gd) on jobs that are gone: feeding, care, mucking out.
const RETIRED_CLAIMS := ["feed:", "nurture:", "muck:"]


## 0.79, on load (Codec.from_dict, before anything is read): an older world's document has what
## the simpler livestock took away taken out of it. Stacks of a retired item in every store, pile,
## pack and hold go (returned as {item: qty}, for the ledger: discarded); a pen's `muck` heap, an
## animal's `ai.cared`, a claim on a feeding, care or mucking-out job, and the almanac's page of a
## retired item are dropped. A field's heart keeps what it has: manure only ever raised `soil`,
## and nothing more will. Changes `d` in place; a world without any of it is untouched.
static func retire079(d: Dictionary) -> Dictionary:
	var gone := {}
	var drop := func(list) -> void:
		if not list is Array:
			return
		for i in range(list.size() - 1, -1, -1):
			var st = list[i]
			if st is Dictionary and String(st.get("item", "")) in RETIRED_ITEMS:
				gone[String(st.item)] = int(gone.get(String(st.item), 0)) + int(st.get("qty", 0))
				list.remove_at(i)
	if d.get("structures") is Array:
		for s in d.structures:
			if not s is Dictionary:
				continue
			drop.call(s.get("storage"))
			drop.call(s.get("left"))
			s.erase("muck")
	if d.get("entities") is Array:
		for e in d.entities:
			if not e is Dictionary:
				continue
			drop.call(e.get("inventory"))
			var ai = e.get("ai")
			if not ai is Dictionary:
				continue
			ai.erase("cared")
			if ai.get("raft") is Dictionary:
				drop.call(ai.raft.get("storage"))
			if ai.get("claim") is Dictionary and RETIRED_CLAIMS.any(func(p): return String(ai.claim.get("k", "")).begins_with(p)):
				ai.erase("claim")
			if ai.get("almanac") is Dictionary:
				for item in RETIRED_ITEMS:
					ai.almanac.erase("item:" + item)
	return gone


# --- commands -------------------------------------------------------------------------------

static func _do(world, defs, e, cmd: Dictionary) -> String:
	cmd["who"] = e.id
	cmd["ai"] = true
	return Commands.apply(world, defs, cmd)


static func _walk(world, defs, e, to: Vector2i) -> bool:
	return to.x >= 0 and _do(world, defs, e, {"type": "walk_to", "x": to.x, "y": to.y}) == ""
