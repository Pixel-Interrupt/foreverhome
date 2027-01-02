extends RefCounted
## The land feels its numbers (0.50, the margin; the player, a century on: "we have like 50 days of
## food for a million people and what i do is inconsequential"). Wild yields fall with how hard
## the land about is worked by everyone near it, and recover slowly: a continuous function of
## harvesting pressure per area, not only the per-tile regrowth timer (which stays: a bush
## picked clean is bare until it grows back).
##
## The map is cut into squares of `cell` tiles. For each gathering of the living land (a
## `gather` process with a terrain tag in `margin.land.tags` and a regrowth: berries, mushrooms,
## roots, game, fish, wood, thatch, hay; not stone or ore, which are worked out for good), each
## square remembers the rounds taken there, fading over `recovery_days`. What a square can
## bear is `half_take` rounds a day for each tile of its ground (the tiles a gatherer could
## stand to work it: walkable, on or beside the tag), times the year's abundance (Years). With `r` the
## rounds taken a day against that, a round there yields
##     abundance x max(floor, 1 / (1 + r^power))
## of what it would on untouched ground. Three people barely touch it; sixty draw it down and
## must range further (or farm harder).
##
## The same rule in every tier:
##  - the bubble and the hourly tier: a round's yield is its spot's square's (`mult_at`), and it
##    is taken from that square (`draw`, in Work._complete). Someone looking for a spot takes
##    the nearest while its ground gives `accept` of its best, else goes up to `range` tiles
##    for better ground (`better_ground`, from AI._nearest_tag_spot);
##  - bands (Groups._rounds): their camp's square;
##  - the day step and tier 3 (Chronicle._work): a household works the best ground about home
##    (`zone`: the squares within the day's reach, by ground x the time the walk costs) until
##    it bears the day's taking; its yield that day is that ground's (`abstract_yield`, kept on
##    the place entity so a reload mid-day goes on the same), and what was taken is laid on
##    that ground at the day's turn (`day`).
##
## State: the homestead entity's `ai.land` {process: {"cell index": [hundredths of rounds,
## the game hour last worked out]}}, and each place entity's `ai.land_day` {d: day, y: {process:
## thousandths}, n: {process: hundredths of rounds taken today}, last: {process: yesterday's}}:
## whole numbers only (no format change). The squares' ground is the map's (cached).

const Lazy := preload("res://sim/core/lazy.gd")   # 0.55
const Clock := preload("res://sim/core/clock.gd")
const Years := preload("res://sim/systems/years.gd")

const NONE := {}
const KEY := "land"          # the homestead entity: the book of worked ground
const DAY_KEY := "land_day"  # a place entity: the day's ground and taking (the homestead is a place too)

## Tools only (never read by the simulation): rounds and items by process, the yield's share
## summed, by tier ("live", "abstract", "band"). census tools read and clear it.
static var STATS := {}


static func cfg(defs) -> Dictionary:
	return defs.config.get("margin", NONE).get("land", NONE)


# --- which gatherings, and what the ground bears --------------------------------------------

static var _spec_defs = null
static var _specs := {}   # pid -> [tag, half_take per tile a day, recovery hours] or [] (not the land's)


## [tag, half-take, recovery hours] for a gathering of the living land, else [].
static func spec(defs, pid: String) -> Array:
	if _spec_defs != defs:
		_spec_defs = defs
		_specs = {}
	var got = _specs.get(pid)
	if got != null:
		return got
	var out := []
	var c := cfg(defs)
	var d: Dictionary = defs.get_def("processes", pid)
	var req: Dictionary = d.get("requires", NONE)
	if not c.is_empty() and String(d.get("kind", "")) == "gather" and req.has("terrain_tag") and d.has("depletes_source") \
			and String(req.terrain_tag) in c.tags and not req.has("wild_share"):   # (1.6: a wild fruit tree is a tree, not so much ground)
		var regrow: float = maxf(0.5, float(d.depletes_source.get("regrows_after_days", 1.0)))
		var h: float = float(c.get("half_take", NONE).get(pid, float(c.half_take_regrows) / regrow))
		var rec: float = float(c.get("recovery", NONE).get(pid, c.recovery_days))
		out = [String(req.terrain_tag), h, rec * 24.0, float(c.floor), float(c.power)]   # (+ the curve, kept with it: asked per square)
	_specs[pid] = out
	return out


static func wild(defs, pid: String) -> bool:
	return not spec(defs, pid).is_empty()


static func cell_size(defs) -> int:
	return int(cfg(defs).get("cell", 16))


## The squares across and down the map (for the loops over them).
static func cols(world, defs) -> int:
	var c := cell_size(defs)
	return (int(world.map.width) + c - 1) / c


## 0.56: a square's key is its row x STRIDE + its column, whatever the map's width (it was the
## row x the map's columns: a map grown wider would have read every saved square as another).
## Worlds saved before keep theirs through the format 15 migration (Migrate._v14_to_v15: the
## map was 384 wide, 24 squares of 16, until 0.56). Wide enough for any map of 65,536 tiles.
const STRIDE := 4096

static func cell_of(world, defs, p: Vector2i) -> int:
	var c := cell_size(defs)
	return (p.y / c) * STRIDE + p.x / c


static func cell_centre(world, defs, cell: int) -> Vector2i:
	var c := cell_size(defs)
	return Vector2i((cell % STRIDE) * c + c / 2, (cell / STRIDE) * c + c / 2)


## The ground of a square a gatherer could work for a tag: its walkable tiles on or beside the
## tag (the map's spot mask, where someone stands to gather). The map decides: cached.
static var _tiles := {}

static func tiles(world, defs, tag: String, cell: int) -> int:
	var per := tile_book(world, defs, tag)
	var got = per.get(cell)
	if got != null:
		return got
	return _count(world, defs, tag, cell, per)


## The cache of a tag's squares (cell -> tiles), for loops that ask many.
static func tile_book(world, defs, tag: String) -> Dictionary:
	var by_map = _tiles.get(world.map_id)   # (nested, not a formatted key: asked on every round and search)
	if by_map == null:
		by_map = {}
		_tiles[world.map_id] = by_map
	var per = by_map.get(tag)
	if per == null:
		per = {}
		by_map[tag] = per
	return per


static func _count(world, defs, tag: String, cell: int, per: Dictionary) -> int:
	# (speed) the walkable tiles beside the ground, where a gatherer stands to work it: the map's
	# own spot mask, so a square is 256 bytes read, not 2,300 (the far villages' first day was a
	# 20 s tick loaded). 0.55: only this square's blocks of it are made (it was the whole map)
	var m = world.map
	var w: int = m.width
	var h: int = m.height
	var c := cell_size(defs)
	var x0: int = (cell % STRIDE) * c
	var y0: int = (cell / STRIDE) * c
	var spots: PackedByteArray = m.spot_mask_in(tag, Rect2i(x0, y0, c, c))
	var count := 0
	for y in range(y0, mini(h, y0 + c)):
		var row := y * w
		for x in range(x0, mini(w, x0 + c)):
			if spots[row + x] != 0:
				count += 1
	per[cell] = count
	return count


# --- pressure ---------------------------------------------------------------------------------

static func _book(world) -> Dictionary:
	var home = world.entities.get(world.homestead)
	if home == null:
		return {}
	var b = home.ai.get(KEY)
	if b == null:
		b = {}
		home.ai[KEY] = b
	return b


## Rounds remembered on a square for a process, faded to this game hour.
static func pressure(world, defs, pid: String, cell: int) -> float:
	var home = world.entities.get(world.homestead)
	if home == null:
		return 0.0
	var per: Dictionary = home.ai.get(KEY, NONE).get(pid, NONE)
	var got = per.get(str(cell))
	if got == null:
		return 0.0
	var sp := spec(defs, pid)
	var hours: int = world.time / Clock.HOUR - int(got[1])
	return float(got[0]) / 100.0 * (exp(-float(hours) / float(sp[2])) if hours > 0 else 1.0)


## `rounds` taken from a square now.
static func draw(world, defs, pid: String, cell: int, rounds: float, home := "", who := -1) -> void:   # (1.6: whose taking: Wildlife.take)
	if rounds <= 0.0 or not wild(defs, pid):
		return
	var p := pressure(world, defs, pid, cell) + rounds
	var book := _book(world)
	if not book.has(pid):
		book[pid] = {}
	book[pid][str(cell)] = [roundi(p * 100.0), world.time / Clock.HOUR]
	_rev += 1
	Lazy.l("res://sim/systems/gone_wild.gd").drawn(world, defs, pid, cell, rounds)   # 1.6: the herbs and dyes seed themselves
	Lazy.l("res://sim/systems/wildlife.gd").drawn(world, defs, pid, cell, rounds, home, who)   # 0.57: the game snared there is gone


## (speed) What the ground gives and the best ground near a spot are asked many times a think
## and an hour; they are kept while nothing has been taken from any square (`_rev`, bumped by
## every draw and forgetting), in the same game hour (fading is worked out to the hour), at the
## same abundance and in the same world: exactly what working them out again would give.
static var _rev := 0
static var _memo := {}
static var _memo_key := []

static func _memo_now(world, a: float) -> Dictionary:
	var k := [world.get_instance_id(), world.time / Clock.HOUR, _rev, a]
	if k != _memo_key:
		_memo_key = k
		_memo = {}
	return _memo


## What a square bears a day at half its yield, in rounds, this season.
static func bears(world, defs, pid: String, cell: int) -> float:
	var sp := spec(defs, pid)
	return float(tiles(world, defs, String(sp[0]), cell)) * float(sp[1]) * Years.land_mult(world, defs)


## A round's yield on a square against untouched ground in an ordinary year (0 where it has
## none of the ground).
static func mult_cell(world, defs, pid: String, cell: int) -> float:
	var sp := spec(defs, pid)
	if sp.is_empty():
		return 1.0
	return _mult(world, defs, pid, sp, cell, tiles(world, defs, String(sp[0]), cell), Years.land_mult(world, defs))


## The same with the square's ground and the year's abundance in hand.
static func _mult(world, defs, pid: String, sp: Array, cell: int, ground: int, a: float) -> float:
	var memo := _memo_now(world, a)
	var per = memo.get(pid)
	if per == null:
		per = {}
		memo[pid] = per
	var got = per.get(cell)
	if got != null:
		return got
	var v := a
	var cap: float = float(ground) * float(sp[1]) * a
	if cap <= 0.0:
		v = 0.0
	else:
		var r: float = pressure(world, defs, pid, cell) / (float(sp[2]) / 24.0) / cap   # rounds a day (the memory's mean) / what it bears
		if r > 0.0:
			v = a * maxf(float(sp[3]), 1.0 / (1.0 + pow(r, float(sp[4]))))
		v *= Lazy.l("res://sim/systems/wildlife.gd").yield_mult(world, defs, pid, cell)   # 0.57: no rabbits, no meat; fewer of them, more berries
		if String(sp[0]) == "water":
			v *= 1.0 - Lazy.l("res://sim/systems/imprint.gd").fouls(world, defs, cell)   # 1.6 (pits_foul_water): muck off dug ground, fewer fish
		v *= Lazy.l("res://sim/systems/gone_wild.gd").mult(world, defs, pid, cell)   # 1.6 (land_shows_kind): what has seeded itself there, bare banks, strained ground
	per[cell] = v
	return v


static func mult_at(world, defs, pid: String, p: Vector2i) -> float:
	if not wild(defs, pid):
		return 1.0
	return mult_cell(world, defs, pid, cell_of(world, defs, p))


## The time a walk of `d` tiles from home leaves for the work: 1 within free_tiles, then
## 1 / (1 + (d - free) / travel_tiles).
static func travel(defs, d: float) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 1.0
	return 1.0 / (1.0 + maxf(0.0, d - float(c.free_tiles)) / float(c.travel_tiles))


## The bubble and the hourly tier: whether ground at `p` is poor enough to look further.
static func poor(world, defs, pid: String, p: Vector2i) -> bool:
	return wild(defs, pid) and mult_at(world, defs, pid, p) < float(cfg(defs).accept) * Years.land_mult(world, defs)


## The centre of the best square within `range` of `from` for a process, by its yield x the
## time the walk costs, when it beats `here` (the spot at hand's, the same way) by a tenth;
## else (-1, -1).
## 1.1 (reach_border): `inside` (when not empty), a villager's gathering reach (`reach_rect`): only
## squares whose centre lies in it, out to as far as it reaches; the land's `range` is for the free.
static func better_ground(world, defs, pid: String, from0: Vector2i, here: float, inside := Rect2i()) -> Vector2i:
	var sp := spec(defs, pid)
	if sp.is_empty():
		return Vector2i(-1, -1)
	# The best square from where they stand, to the nearest 4 tiles (kept while the land is
	# as it was: `_memo_now`), and whether it beats the spot at hand by a tenth.
	var from := Vector2i(from0.x / 4 * 4 + 2, from0.y / 4 * 4 + 2)
	var a := Years.land_mult(world, defs)
	var memo := _memo_now(world, a)
	var key := "bg|%s|%d|%d" % [pid, from.x, from.y]
	if inside.size != Vector2i.ZERO:
		key += "|%d,%d,%d,%d" % [inside.position.x, inside.position.y, inside.size.x, inside.size.y]
	var found = memo.get(key)
	if found == null:
		found = _best_ground(world, defs, pid, sp, from, a, inside)
		memo[key] = found
	return found[0] if float(found[1]) > here * 1.1 else Vector2i(-1, -1)


static func _best_ground(world, defs, pid: String, sp: Array, from: Vector2i, a: float, inside := Rect2i()) -> Array:
	var c := cell_size(defs)
	var rng: int = int(cfg(defs).range)
	var n := cols(world, defs)
	var rows: int = (int(world.map.height) + c - 1) / c
	var best := 0.0
	var at := Vector2i(-1, -1)
	var bound := inside.size != Vector2i.ZERO
	if bound:   # 1.1: the reach, wherever it reaches
		rng = maxi(maxi(absi(inside.position.x - from.x), absi(inside.end.x - from.x)), maxi(absi(inside.position.y - from.y), absi(inside.end.y - from.y))) * 2
	var cx0 := maxi(0, (from.x - rng) / c)
	var cx1 := mini(n - 1, (from.x + rng) / c)
	var cy0 := maxi(0, (from.y - rng) / c)
	var cy1 := mini(rows - 1, (from.y + rng) / c)
	if bound:
		cx0 = maxi(cx0, inside.position.x / c)
		cx1 = mini(cx1, (inside.end.x - 1) / c)
		cy0 = maxi(cy0, inside.position.y / c)
		cy1 = mini(cy1, (inside.end.y - 1) / c)
	var tag := String(sp[0])
	var book := tile_book(world, defs, tag)
	for cy in range(cy0, cy1 + 1):
		for cx in range(cx0, cx1 + 1):
			var cell := cy * STRIDE + cx
			var centre := Vector2i(cx * c + c / 2, cy * c + c / 2)
			var d := Vector2(centre - from).length()
			if bound and not inside.has_point(centre):
				continue
			if d > rng or a * travel(defs, d) <= best:
				continue   # (even untouched, it couldn't beat what's found)
			var got = book.get(cell)
			var ground: int = got if got != null else _count(world, defs, tag, cell, book)
			if ground <= 0:
				continue
			var s := _mult(world, defs, pid, sp, cell, ground, a) * travel(defs, d)
			if s > best:
				best = s
				at = centre
	return [at, best]


# --- 1.1 (reach_border): a village's gathering reach ------------------------------------------------
# The designer (2026-12-12, confirmed for 1.1): "gathering reach = at least 20 tiles from the
# village's ground, else the influence border where that's bigger (all gathering: food, water,
# firewood, materials)". It replaces the fixed reaches (the bubble's NEAR and FAR_NEAR, the land's
# `range`, the day step's SUPPLY_RADIUS and `zone`'s REACH) for a villager working from home: the
# village's grown area out by REACH_LEAST, merged with its influence border (Culture.border: the area
# out by its reach) where that is bigger; a quarter takes its owner's border. The player is free (no
# reach), bands keep their camp's rule (no village home), and someone away from their reach (a
# trader, a visitor, a raider) looks about where they stand as before. Drinking is not gathering:
# a thirsty person drinks at the nearest water, wherever it is.
# Ties and cost: Places.area and Culture's reach (a field read), the reach widened in steps of
# REACH_STEP so the caches it keys (the day step's supply, the land's best ground) are made again
# only when it crosses one; a few comparisons a search, nothing a tick.
const REACH_LEAST := 20
const REACH_STEP := 5

## A map place's gathering reach (an empty rect for anything else: a band's camp, nowhere).
static func reach_rect(world, pid: String) -> Rect2i:
	var Places = Lazy.l("res://sim/systems/places.gd")
	if pid == "" or Places.is_group_home(pid) or not world.place_ids.has(pid):
		return Rect2i()
	var a: Rect2i = Places.area(world, pid)
	if a.size == Vector2i.ZERO:
		return a
	var out := a.grow(REACH_LEAST)
	var C = Lazy.l("res://sim/systems/culture.gd")
	var by := pid
	var of: String = C.quarter_of(world, pid)
	if of != "" and world.place_ids.has(of):
		by = of   # a quarter works within its owner's border
	var r: int = C.reach(world, by)
	if r > 0:
		r = (r + REACH_STEP - 1) / REACH_STEP * REACH_STEP
		var ab: Rect2i = a if by == pid else Places.area(world, by)
		if ab.size != Vector2i.ZERO:
			out = out.merge(ab.grow(r))
	return out.intersection(Rect2i(0, 0, int(world.map.width), int(world.map.height)))


## 1.1: the reach bounds the living land's gatherings (`margin.land.tags`: berries, wood, meadow,
## water, reeds), not mining: a village's ore and stone lie where the hills are, often past its
## border (Brackenford's ore is; bounded, its smiths mined nothing), and are fetched from as far as
## a day's reach as before.
static func reach_holds(defs, tag: String) -> bool:
	return defs != null and tag in cfg(defs).get("tags", [])


## Whose reach bounds `e`'s gathering from `from`: their home village's, for a villager standing
## inside it; else an empty rect (the player, a band's people, someone away from home: free).
static func reach_of(world, e, from: Vector2i) -> Rect2i:
	if e == null or e.id == world.pc or String(e.kind) != "person":
		return Rect2i()
	var r := reach_rect(world, Lazy.l("res://sim/systems/places.gd").home_id(world, e))
	return r if r.has_point(from) else Rect2i()


## `zone`'s squares for a place, those whose centre lies in its gathering reach.
static func reach_zone(world, defs, place: Dictionary, tag: String) -> Array:
	var r := reach_rect(world, String(place.id))
	if r.size == Vector2i.ZERO:
		return zone(world, defs, place, tag)
	var c := cell_size(defs)
	var out := []
	for it in zone(world, defs, place, tag, REACH_ZONE):
		var cell: int = it[0]
		if r.has_point(Vector2i((cell % STRIDE) * c + c / 2, (cell / STRIDE) * c + c / 2)):
			out.append(it)
	return out


# --- 1.7: ground past the reach that the village's watchtower shows (Cartography.shown) ------------------

static var _tower_rows := {}

## The squares outside `place`'s gathering reach with ground for `tag` that its tower's maps show, as `zone` lists
## them (so within REACH_ZONE of its middle, a day's walk there and back), no other village's own ground among them.
static func tower_zone(world, defs, place: Dictionary, tag: String) -> Array:
	var pid := String(place.id)
	var m: Dictionary = Lazy.l("res://sim/systems/cartography.gd").shown(world, defs, pid)
	if m.is_empty() or not reach_holds(defs, tag):
		return []
	var r := reach_rect(world, pid)
	if r.size == Vector2i.ZERO:
		return []
	var key := "%s|%s|%s|%s|%d" % [world.map_id, pid, tag, r, int(m.stamp)]
	var got = _tower_rows.get(key)
	if got != null:
		return got
	if _tower_rows.size() > 256:
		_tower_rows = {}
	var M = Lazy.l("res://sim/systems/maps.gd")
	var Places = Lazy.l("res://sim/systems/places.gd")
	var out := []
	var wide := Rect2i((place.get("base", place.area) as Rect2i).get_center(), Vector2i.ONE).grow(REACH_ZONE + cell_size(defs))
	var others := []   # (the villages' grounds near enough to matter)
	for p in world.map.places:
		if String(p.id) != pid:
			var a: Rect2i = Places.area(world, String(p.id))
			if a.intersects(wide):
				others.append(a)
	for it in zone(world, defs, place, tag, REACH_ZONE):
		var c := cell_centre(world, defs, int(it[0]))
		if r.has_point(c) or not M.has_bit(m.bits, M.square_of(world.map, c)):
			continue
		if not others.any(func(a): return a.has_point(c)):
			out.append(it)
	_tower_rows[key] = out
	return out


## In sight: the middle of the best of those squares for someone of `home` setting out from `from`, by its yield x
## the time the walk leaves, when it beats `here` (the ground at hand, the same way) by a tenth; else (-1, -1).
static func tower_ground(world, defs, home: String, pid: String, from: Vector2i, here: float) -> Vector2i:
	var sp := spec(defs, pid)
	var place = _place_of(world, home) if not sp.is_empty() else null
	if place == null:
		return Vector2i(-1, -1)
	var rows := tower_zone(world, defs, place, String(sp[0]))
	var a := Years.land_mult(world, defs)
	var best := here * 1.1
	var at := Vector2i(-1, -1)
	for it in rows:
		var c := cell_centre(world, defs, int(it[0]))
		var s := travel(defs, Vector2(c - from).length())
		if a * s <= best:
			continue
		s *= _mult(world, defs, pid, sp, int(it[0]), int(it[1]), a)
		if s > best:
			best = s
			at = c
	return at


## Chronicle._supply_for: `base` with what those squares give a day, less the walk, in each gathering of the land.
static var _tower_supply := {}

static func tower_supply(world, defs, place: Dictionary, base: Dictionary) -> Dictionary:
	var m: Dictionary = Lazy.l("res://sim/systems/cartography.gd").shown(world, defs, String(place.id))
	if m.is_empty():
		return base
	var key := "%s|%s|%s|%d" % [world.map_id, place.id, reach_rect(world, String(place.id)), int(m.stamp)]
	var add = _tower_supply.get(key)
	if add == null:
		if _tower_supply.size() > 128:
			_tower_supply = {}
		add = {}
		for pid in defs.listed("processes"):
			var sp := spec(defs, pid)
			if sp.is_empty():
				continue
			var tiles_by := 0.0
			for it in tower_zone(world, defs, place, String(sp[0])):
				tiles_by += float(it[1]) * float(it[3])
			var d: Dictionary = defs.get_def("processes", pid)
			var per := 0
			for o in d.outputs:
				per += int(o.qty)
			var n := int(tiles_by * per / maxf(1.0, float(d.get("depletes_source", NONE).get("regrows_after_days", 1.0))))
			if n > 0:
				add[pid] = n
		_tower_supply[key] = add
	if add.is_empty():
		return base
	var out := base.duplicate()
	for pid in add:
		out[pid] = int(out.get(pid, 0)) + int(add[pid])
	return out


# --- the abstract tiers: a household's ground ---------------------------------------------------

## The squares within the day's reach of a place with ground for a tag: [[cell, tiles, tiles
## from the place's centre, the time the walk leaves], ...] in index order. The map decides: cached.
const REACH := 60   # Chronicle.SUPPLY_RADIUS: a day's reach of home (1.1: what wildlife's numbers read; a household's work reads `reach_rect`)
const REACH_ZONE := 90   # 1.1 (reach_border): the squares a household's reach can take in (REACH_LEAST to the widest border, from the centre)
static var _zones := {}

static func zone(world, defs, place: Dictionary, tag: String, radius := REACH) -> Array:
	var key := "%s|%s|%s|%d" % [world.map_id, place.id, tag, cell_size(defs)]
	if radius != REACH:
		key += "|%d" % radius
	var got = _zones.get(key)
	if got != null:
		return got
	var out := []
	var c := cell_size(defs)
	var n := cols(world, defs)
	var rows: int = (int(world.map.height) + c - 1) / c
	var centre: Vector2i = (place.get("base", place.area) as Rect2i).get_center()   # (0.72: the map's area: kept by place id, so the same whenever made)
	for cy in range(maxi(0, (centre.y - radius) / c), mini(rows - 1, (centre.y + radius) / c) + 1):
		for cx in range(maxi(0, (centre.x - radius) / c), mini(n - 1, (centre.x + radius) / c) + 1):
			var cell := cy * STRIDE + cx
			var d := Vector2(Vector2i(cx * c + c / 2, cy * c + c / 2) - centre).length()
			if d > radius + c / 2:
				continue
			var t := tiles(world, defs, tag, cell)
			if t > 0:
				out.append([cell, t, d, travel(defs, d)])
	_zones[key] = out
	return out


## 0.57 (perf057): the squares about every map place for every gathering of the land (`zone`:
## each square's ground counted, which wildlife's numbers read too), one place and ground a
## call, from AI.prewarm while time stands still. A far village's first day in a session
## counted them there and then: 12 ms a zone on the dev PC, 0.1-0.4 s of a tier-3 member's turn on
## the player's world (a frame each). The counts are read from the ground the session holds
## (Map.hold_ground), so they are the same whenever they are made. True while there was more.
static var _warmed := {}   # map id -> true once every place's zones are made
static var _warm_tags := []

static func warm(world, defs) -> bool:
	if cfg(defs).is_empty() or _warmed.has(world.map_id):
		return false
	if _warm_tags.is_empty():
		for pid in defs.ids("processes"):
			var sp := spec(defs, pid)
			if not sp.is_empty() and not String(sp[0]) in _warm_tags:
				_warm_tags.append(String(sp[0]))
		for kind in Lazy.l("res://sim/systems/wildlife.gd").kinds(defs):   # (what the wild's numbers stand on)
			for tag in defs.config.get("wildlife", NONE).kinds[kind].get("tags", []):
				if not String(tag) in _warm_tags:
					_warm_tags.append(String(tag))
	for place in world.map.places:
		for tag in _warm_tags:
			if not _zones.has("%s|%s|%s|%d" % [world.map_id, place.id, tag, cell_size(defs)]):
				zone(world, defs, place, tag)
				return true
			if not _zones.has("%s|%s|%s|%d|%d" % [world.map_id, place.id, tag, cell_size(defs), REACH_ZONE]):
				zone(world, defs, place, tag, REACH_ZONE)   # 1.1: and the wider squares a household's reach may take in
				return true
	_warmed[world.map_id] = true
	return false


## The ground a household works for `want` rounds a day: the best squares first (yield x the
## walk's time) until together they bear the rounds at `accept` (as the bubble takes ground
## while it gives that share). [[cell, its share of the rounds, its score], ...].
static func _ground(world, defs, place: Dictionary, pid: String, want: float) -> Array:
	var sp := spec(defs, pid)
	var z := reach_zone(world, defs, place, String(sp[0]))   # 1.1 (reach_border): the squares of its gathering reach
	var seen := tower_zone(world, defs, place, String(sp[0]))
	if not seen.is_empty():
		z = z + seen   # 1.7 (tower_maps_used): and what its watchtower's maps show further out, the walk in each row's last
	if z.is_empty() and pid in Lazy.l("res://sim/systems/ai.gd").FAR_FOR:
		z = zone(world, defs, place, String(sp[0]))   # 1.3 (fire_whole_village): no wood left in the reach: the day's reach for it, as the bubble's long walk
	if z.is_empty():
		return []
	var far := 1.0   # 0.95: a village keeping a covenant against felling works the woods outside its bounds (systems/covenant.gd)
	var Cov = Lazy.l("res://sim/systems/covenant.gd")
	var keep: Array = Cov.kept_squares(world, defs, String(place.id), pid, z, cell_size(defs))
	if not keep.is_empty():
		z = keep[0]
		far = 0.0
	var inf: Array = keep[1] if not keep.is_empty() else []
	var c := cfg(defs)
	var a := Years.land_mult(world, defs)
	var keys := PackedFloat64Array()
	var scores := PackedFloat64Array()
	var caps := PackedFloat64Array()
	for i in z.size():
		var cell: int = z[i][0]
		var s: float = _mult(world, defs, pid, sp, cell, int(z[i][1]), a) * float(z[i][3])
		if far == 0.0 and inf[i]:
			s *= Cov.INFLUENCE_SCORE   # (0.95: inside its influence: worked only when outside is poorer)
		scores.append(s)
		caps.append(float(z[i][1]) * float(sp[1]) * a)
		keys.append(floor((4.0 - s) * 100000.0) * 4096.0 + i)   # best first, ties by the zone's order
	keys.sort()
	# Rounds a day a square bears with its yield at `accept`: r = (1 / accept - 1)^(1 / power).
	# Two passes: first each square lightly (LIGHT of that: hardly felt), best first, so a small
	# household spreads its taking as the bubble's nearest-unpicked spots do; then each to
	# `accept`, as far as it takes.
	var fill: float = pow(maxf(0.0, 1.0 / maxf(0.05, float(c.accept)) - 1.0), 1.0 / float(c.power))
	var out := []
	var used := {}   # zone index -> place in out
	var left := maxf(want, 0.01)
	for pass_fill in [fill * LIGHT, fill]:
		for k in keys:
			var i := posmod(int(k), 4096)   # (1.7.2: a square worth over 4 has a key below nought, and a plain % gave a place below nought: that day's yield was none at all)
			var had: float = float(out[used[i]][1]) if used.has(i) else 0.0
			var take := minf(left, caps[i] * pass_fill - had)
			if take <= 1e-9:
				continue
			if used.has(i):
				out[used[i]][1] = had + take
			else:
				used[i] = out.size()
				out.append([int(z[i][0]), take, scores[i]])
			left -= take
			if left <= 1e-9:
				return out
	if left > 1e-9 and not out.is_empty():   # more than the whole reach bears: the rest falls on the best of it
		out[0][1] = float(out[0][1]) + left
	return out

const LIGHT := 0.4


static func _place_entity(world, place_id: String):
	return world.entities.get(int(world.place_ids.get(place_id, -1)))


static func _place_of(world, place_id: String):
	for p in world.map.places:
		if String(p.id) == place_id:
			return p
	return null


## The day step and tier 3: a round's yield today for someone of a place, worked out the first
## time it's asked each day and kept on the place entity (so a reload mid-day goes on the same).
static func abstract_yield(world, defs, home_id: String, pid: String) -> float:
	if not wild(defs, pid):
		return 1.0
	var pe = _place_entity(world, home_id)
	var place = _place_of(world, home_id)
	if pe == null or place == null:
		return 1.0
	var mem: Dictionary = _today(world, pe)
	var y: Dictionary = mem.y
	if y.has(pid):
		return float(y[pid]) / 1000.0
	var want: float = maxf(1.0, float(mem.get("last", NONE).get(pid, 100)) / 100.0)
	var g := _ground(world, defs, place, pid, want)
	var sum := 0.0
	var tot := 0.0
	for it in g:
		sum += float(it[1]) * float(it[2])
		tot += float(it[1])
	var v := sum / tot if tot > 0.0 else 0.0
	y[pid] = roundi(v * 1000.0)
	return float(y[pid]) / 1000.0


## The place entity's day's memory, begun afresh on a new day (yesterday's taking is laid on
## the ground at the day's turn, `day`, before anyone asks).
static func _today(world, pe) -> Dictionary:
	var day := Clock.day(world.time)
	var mem: Dictionary = pe.ai.get(DAY_KEY, NONE)
	if mem.is_empty():
		mem = {"d": day, "y": {}, "n": {}, "last": {}}
		pe.ai[DAY_KEY] = mem
	elif int(mem.get("d", -1)) != day:
		mem["d"] = day   # (`day` lays yesterday's taking down at the turn; this is a day it didn't see)
		mem["y"] = {}
	return mem


## The day step and tier 3: rounds taken today by someone of a place (laid on its ground at the
## day's turn).
static func draw_abstract(world, defs, home_id: String, pid: String, rounds: float) -> void:
	if rounds <= 0.0 or not wild(defs, pid):
		return
	var pe = _place_entity(world, home_id)
	if pe == null:
		return
	var mem: Dictionary = _today(world, pe)
	var n: Dictionary = mem.n
	n[pid] = int(n.get(pid, 0)) + roundi(rounds * 100.0)


## Once a day, before the day's work (Sim's day turn; Chronicle.day at its start): what each
## household took about home in the day step or tier 3 is laid on the ground it worked; and
## every so often the faded-out squares are forgotten.
static func day(world, defs) -> void:
	if cfg(defs).is_empty():
		return
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts (a part's own only)
	for p in world.map.places:
		if not Night.mine_place(String(p.id)):
			continue
		var pe = _place_entity(world, String(p.id))
		if pe == null:
			continue
		var mem: Dictionary = pe.ai.get(DAY_KEY, NONE)
		if mem.is_empty():
			continue
		var n: Dictionary = mem.get("n", NONE)
		var pids: Array = n.keys()
		pids.sort()
		for pid in pids:
			if not wild(defs, String(pid)):
				continue
			var rounds := float(n[pid]) / 100.0
			for it in _ground(world, defs, p, String(pid), rounds):
				draw(world, defs, String(pid), int(it[0]), float(it[1]), String(p.id))
		pe.ai[DAY_KEY] = {"d": Clock.day(world.time), "y": {}, "n": {}, "last": n.duplicate()}
	if Clock.day(world.time) % 10 == 0 and Night.whole():
		_forget(world, defs)


## 0.78: worked ground inside a village's border is looked after: each square whose centre lies in
## one of `rects` keeps `keep` of what it remembers, a day (systems/culture.gd, once a day).
static func rest_inside(world, defs, rects: Array, keep: float) -> void:
	if rects.is_empty() or cfg(defs).is_empty():
		return
	var c := cell_size(defs)
	var keys := {}   # (speed) the squares whose centre lies in a rect, as the book keys them
	for r in rects:
		var rr: Rect2i = r
		for cy in range(maxi(0, (rr.position.y - c / 2) / c), (rr.end.y - 1 - c / 2) / c + 1):
			var y := cy * c + c / 2
			if y < rr.position.y or y >= rr.end.y:
				continue
			for cx in range(maxi(0, (rr.position.x - c / 2) / c), (rr.end.x - 1 - c / 2) / c + 1):
				var x := cx * c + c / 2
				if x >= rr.position.x and x < rr.end.x:
					keys[str(cy * STRIDE + cx)] = true
	var book := _book(world)
	var changed := false
	for pid in book:
		var per: Dictionary = book[pid]
		for k in keys:
			var v = per.get(k)
			if v != null:
				v[0] = int(floor(float(v[0]) * keep))
				changed = true
	if changed:
		_rev += 1


## Squares faded below a hundredth of a round are dropped from the book.
static func _forget(world, defs) -> void:
	var book := _book(world)
	for pid in book.keys():
		var per: Dictionary = book[pid]
		if not wild(defs, String(pid)):
			book.erase(pid)
			continue
		for k in per.keys():
			if pressure(world, defs, String(pid), int(k)) < 0.01:
				per.erase(k)
	Lazy.l("res://sim/systems/gone_wild.gd").forget(world)
	_rev += 1


static func stat(kind: String, pid: String, rounds: float, items: float, mult: float) -> void:
	var key := "%s|%s" % [kind, pid]
	var s: Array = STATS.get(key, [0.0, 0.0, 0.0])
	s[0] += rounds
	s[1] += items
	s[2] += mult * rounds
	STATS[key] = s


# --- words ---------------------------------------------------------------------------------

## How the ground at `p` is for a process, in words, for the inspector and the Do sheet.
static func words(world, defs, pid: String, p: Vector2i) -> String:
	if not wild(defs, pid):
		return ""
	var m := mult_at(world, defs, pid, p)
	var a := Years.land_mult(world, defs)
	var worked := m / maxf(0.01, a)
	var w := ""
	if worked >= 0.9:
		w = "untouched"
	elif worked >= 0.6:
		w = "worked"
	elif worked >= 0.3:
		w = "hard worked: it gives little"
	else:
		w = "worked out: it gives almost nothing"
	return "%s (%d%%)" % [w, roundi(m * 100.0)]
