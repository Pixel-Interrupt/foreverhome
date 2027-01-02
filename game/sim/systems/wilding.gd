extends RefCounted
## 0.95 (the designer, 2026-12-18/19: "Forests slowly expand; nature reclaims what man abandons",
## "a field or grass tile between two trees has a chance to become forest floor"). Once a day, a few
## of the land's squares (Land's 16-tile squares, SQUARES_A_DAY of them, in a hashed order that
## visits every square in turn) are looked over, and each tile in them may take one step back
## toward the wild, by a hash of the world's seed, the tile and the day (never world.rng):
##  - open ground (grass, meadow) with the woods about it (three of its eight neighbours wooded,
##    or wooded on two opposite sides: "between two trees") becomes forest floor (FLOOR_YEAR a
##    year, more the more woods about it);
##  - forest floor with the woods about it (three of eight, one of them beside it) is taken by
##    young trees: woods for good (WOOD_YEAR a year, likewise). A notch in the woods fills first;
##    a straight edge creeps a tile or so a decade;
##  - open ground beside a berry thicket may put up a young bush of its own (BUSH_YEAR): a wild
##    young planting (Saplings: `wild` on the structure; nobody's, never tended, a first winter's
##    frost can still take it), WILD_MOST on a land at most;
##  - the brown earth of a village nobody lives in goes back to grass (YARD_YEAR), and its laid
##    paths that take no materials (earth, forest) go under (LAID_YEAR); a trodden path fades by
##    itself (Paths.day) as soon as feet stop wearing it;
##  - a field with nothing growing in it for FIELD_DAYS, outside every lived-in village, goes
##    back to meadow (its `bare` day, kept on the structure, starts the count); then the rest.
## Never onto anything standing or planned, a path (laid, worn, or planned) outside a deserted
## village, the map's roads, salted ground, or anything inside a lived-in village's area (or a
## band's camp) and LIVED_MARGIN round it: the worked ground of the living stays theirs. Stumps
## grow back by themselves (the felling's regrowth), and ground grubbed out is grass to this.
##
## 1.6 (land_shows_kind; systems/imprint.gd): the woods come faster to a land much sung over, between the
## huts of its village too (clear of every building, field, pen, path, and way); slower to dug-out and
## smoked-over ground; and never into turf the beasts keep short.
##
## The ground changes as worked ground does (Map.set_terrain, kept in the homestead entity's
## `ai.worked`, Work.reapply_worked on load), so a reload goes on identically; the young bushes are
## structures like any planting. Live (Night's day jobs), in the day step and the skip (Chronicle.day)
## and the tools' day turn (Sim._day_turn), the same pass. Ties and cost: the land's squares, the
## worked-ground list, the plantings (Saplings.day grows them), Places' roster; SQUARES_A_DAY x 256
## tiles a day (a byte and its eight neighbours each, ~2-4 ms on the dev PC), nothing a tick.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")

const SQUARES_A_DAY := 8      # land squares looked over a day (a 768 x 640 land: every square each 240 days)
const FLOOR_YEAR := 0.012     # open ground with the woods about it: the chance a year it is forest floor (x the woods about it / WOODS_AT, at most x2)
const WOOD_YEAR := 0.012      # forest floor with the woods about it: the chance a year young trees take it (likewise)
const BUSH_YEAR := 0.01       # open ground beside a berry thicket: the chance a year a wild young bush comes up on it
const YARD_YEAR := 0.3        # a deserted village's brown earth: the chance a year it is grass again
const LAID_YEAR := 0.1        # ...and a laid earth or forest path of it gone under
const FIELD_DAYS := 180       # a bare field nobody's: this long and it is meadow again (three years)
const WOODS_AT := 3           # wooded neighbours (of eight) that make a tile "among the trees"
const LIVED_MARGIN := 4       # tiles round a lived-in village's area left alone
const WILD_MOST := 40         # wild young plantings on a land at most
const FIELDS_EVERY := 5       # days between the fields' count
const CREEP_DAYS := 7         # 1.7: days between a village's turns: its sung woods' square, and a field's hedge
const ROUND_DAYS := 21       # ...and the most days between a sung square's visits, about
const STRIDE := 7919          # the squares' visiting order (a prime: every square in turn)
const OPEN := ["grass", "meadow"]
const FLOOR := "forest_floor"
const WOODS := "forest"
const YARD := "village_ground"
const BACK_TO := "grass"
const FIELD_TO := "meadow"
const BUSH := "young_bush"
const NO_LIST := []

# what each terrain index is to the pass: 0 nothing, 1 open, 2 floor, 3 yard
static var _kinds_for = null
static var _kind := PackedByteArray()
static var _wooded := PackedByteArray()
static var _thicket := PackedByteArray()


static func _tables(world, defs) -> void:
	var m = world.map
	if is_same(_kinds_for, m):
		return
	_kinds_for = m
	var n: int = m.terrain_ids.size()
	_kind = PackedByteArray()
	_kind.resize(n)
	_wooded = PackedByteArray()
	_wooded.resize(n)
	_thicket = PackedByteArray()
	_thicket.resize(n)
	for t in n:
		var id := String(m.terrain_ids[t])
		_kind[t] = 1 if id in OPEN else (2 if id == FLOOR else (3 if id == YARD else 0))
		var tags: Array = defs.get_def("terrain", id).get("tags", NO_LIST)
		_wooded[t] = 1 if "forest" in tags else 0
		_thicket[t] = 1 if "berries" in tags else 0


## Whether the land can do any of it (the data has forest floor and woods).
static func ready(world, defs) -> bool:
	return world.map != null and defs.has("terrain", FLOOR) and defs.has("terrain", WOODS) and world.map.terrain_ids.find(FLOOR) >= 0


## A visit's chance for something with chance `per_year` a year, a square being visited every `every` days.
static func per_visit(per_year: float, every: float, year_days: int) -> float:
	return 1.0 - pow(1.0 - clampf(per_year, 0.0, 1.0), every / float(year_days))


## A roll in 0..1 for tile `i` on `day` (`salt` keeps the steps apart): a hash, not a draw.
static func roll(world, i: int, day: int, salt: int) -> float:
	var h: int = (i * 73856093) ^ (day * 83492791) ^ (salt * 19349663) ^ (int(world.world_seed) * 2654435761)
	h = absi(h ^ (h >> 13) ^ (h >> 29)) % 1000003
	return float(h) / 1000003.0


## The squares looked over on `day`: [square index, ...] of the land's squares (row x cols + column).
static func squares_on(n: int, day: int) -> Array:
	var out := []
	if n <= 0:
		return out
	var k := mini(SQUARES_A_DAY, n)
	var stride := STRIDE
	while n % stride == 0:
		stride += 2
	for j in k:
		out.append(((day * k + j) * stride) % n)
	return out


## The lived-in ground: the areas of the places someone lives at (a band's camp too), grown by
## LIVED_MARGIN; and the deserted places' areas (map places nobody lives at), as two lists of Rect2i.
static func grounds(world) -> Array:
	var Places = Lazy.l("res://sim/systems/places.gd")
	var lived := []
	var by_home: Dictionary = Places.roster(world).by_home
	var held := {}
	for h in by_home:
		if String(h) == "" or (by_home[h] as Array).is_empty():
			continue
		held[String(h)] = true
		var a: Rect2i = Places.area(world, String(h))
		if a.size != Vector2i.ZERO:
			lived.append(a.grow(LIVED_MARGIN))
	var dead := []
	for pl in world.map.places:
		if not held.has(String(pl.id)):
			dead.append(Rect2i(pl.area))
	return [lived, dead]


static func _in_any(rects: Array, p: Vector2i) -> bool:
	for r in rects:
		if (r as Rect2i).has_point(p):
			return true
	return false


## The day's turn (after Saplings.day): the day's squares looked over, the bare fields counted.
static func day(world, defs) -> void:
	Lazy.l("res://sim/systems/spoil.gd").day(world, defs)   # 1.2 (ground_wreck): spoil heals and strains, villages dig
	Lazy.l("res://sim/systems/seams.gd").day(world, defs)   # 1.2 (new_seams): a season's roll for a new seam of ore or silver
	var Imprint = Lazy.l("res://sim/systems/imprint.gd")   # 1.6 (land_shows_kind): what's sung, dug, smelted, and grazed there
	Imprint.day(world, defs)
	if not ready(world, defs):
		return
	var m = world.map
	var Land = Lazy.l("res://sim/systems/land.gd")
	var cs: int = Land.cell_size(defs)
	var cols: int = (int(m.width) + cs - 1) / cs
	var rows: int = (int(m.height) + cs - 1) / cs
	var n := cols * rows
	var today := Clock.day(world.time)
	var yd := Clock.year_days(defs.config.calendar)
	var every := float(n) / float(mini(SQUARES_A_DAY, n))
	var gr := grounds(world)
	var lived: Array = gr[0]
	var dead: Array = gr[1]
	var changes := []   # [Vector2i, terrain]
	if today % FIELDS_EVERY == 0:
		_fields(world, defs, lived, changes)
	_tables(world, defs)
	var p_floor := per_visit(FLOOR_YEAR, every, yd)
	var p_wood := per_visit(WOOD_YEAR, every, yd)
	var p_bush := per_visit(BUSH_YEAR, every, yd)
	var p_yard := per_visit(YARD_YEAR, every, yd)
	var p_laid := per_visit(LAID_YEAR, every, yd)
	var winter: bool = Clock.season(world.time, defs.config.calendar) == "winter"
	var wild_n := -1
	var plan_tiles := {}
	for pl in world.plans:
		var fp: Array = defs.get_def("structures", String(pl.type)).footprint
		for dy in int(fp[1]):
			for dx in int(fp[0]):
				plan_tiles[Vector2i(int(pl.pos[0]) + dx, int(pl.pos[1]) + dy)] = true
	var Salt = Lazy.l("res://sim/systems/salt.gd")
	var Paths = Lazy.l("res://sim/systems/paths.gd")
	var pc_: Dictionary = Paths.cfg(defs)
	var bushes := []
	var unlaid := []
	var w: int = m.width
	var h: int = m.height
	var cells: PackedByteArray = m.cells
	var kind := _kind
	var wooded := _wooded
	var thicket := _thicket
	var paths: Dictionary = world.paths
	var visits := squares_on(n, today).map(func(q): return [q, "", 0.0])
	for k in world.map.places.size():   # 1.6: a sung land's squares have turns of their own, oftener, the lived-in ground too
		if (today + k) % CREEP_DAYS != 0:
			continue   # 1.7 (village_stutter; the designer agreed): a village's once a week, each step as much likelier
		var pl: Dictionary = world.map.places[k]
		var sg: float = Imprint.sung(world, String(pl.id))
		if sg > 0.05:
			# (so many squares a turn that each comes round within ROUND_DAYS: a tile takes one step a visit at most)
			var turn: int = (today + k) / CREEP_DAYS
			var all: int = Imprint.sung_square(world, String(pl.id), cs, cols, 0)[1]
			var each: int = ceili(float(all * CREEP_DAYS) / float(ROUND_DAYS))
			for j in each:
				visits.append([int(Imprint.sung_square(world, String(pl.id), cs, cols, turn * each + j)[0]), String(pl.id),
						sg * Imprint.SUNG_RATE * float(all * CREEP_DAYS) / float(each * yd)])
	var scars: Dictionary = Imprint.scars(world, defs)
	for vis in visits:
		var sq: int = vis[0]
		var singer: String = vis[1]
		var steps: float = vis[2]   # (of a sung square: the steps a tile with three woods by it takes a visit)
		var keep := {}
		var own := Rect2i()
		if singer != "":
			own = Lazy.l("res://sim/systems/places.gd").area(world, singer).grow(LIVED_MARGIN)
		var slow: float = 1.0 - Imprint.BROWN * float(scars.get((sq / cols) * Land.STRIDE + sq % cols, 0.0)) if not scars.is_empty() else 1.0
		var box := Rect2i((sq % cols) * cs, (sq / cols) * cs, cs, cs).intersection(Rect2i(0, 0, w, h))
		var near_lived := lived.filter(func(r): return (r as Rect2i).intersects(box))
		if singer == "" and near_lived.any(func(r): return (r as Rect2i).encloses(box)):
			continue
		var near_dead := dead.filter(func(r): return (r as Rect2i).intersects(box))
		for y in range(box.position.y, box.end.y):
			var row := y * w
			for x in range(box.position.x, box.end.x):
				var i := row + x
				var k: int = kind[cells[i]]
				if k == 0:   # (only a deserted village's laid path, on ground that is nothing to the pass)
					if near_dead.is_empty() or paths.is_empty() or not paths.has(i):
						continue
				var n8 := 0
				var n4 := 0
				var th4 := 0
				var opp := false
				if (k == 1 or k == 2) and x > 0 and y > 0 and x < w - 1 and y < h - 1:
					var e: int = wooded[cells[i + 1]]
					var ww: int = wooded[cells[i - 1]]
					var s: int = wooded[cells[i + w]]
					var nn: int = wooded[cells[i - w]]
					n4 = e + ww + s + nn
					n8 = n4 + wooded[cells[i - w - 1]] + wooded[cells[i - w + 1]] + wooded[cells[i + w - 1]] + wooded[cells[i + w + 1]]
					opp = (e == 1 and ww == 1) or (s == 1 and nn == 1)
					if k == 1:
						th4 = thicket[cells[i + 1]] + thicket[cells[i - 1]] + thicket[cells[i + w]] + thicket[cells[i - w]]
				if (k == 1 or k == 2) and n8 == 0 and near_dead.is_empty():
					continue   # (open ground with no woods by it: most of it, nothing to do)
				var p := Vector2i(x, y)
				var among := false   # 1.6: in the sung village itself
				if not near_lived.is_empty():
					if singer != "" and own.has_point(p):
						among = true
						if near_lived.any(func(r): return r != own and (r as Rect2i).has_point(p)):
							continue
					elif _in_any(near_lived, p):
						continue
				var laid = paths.get(i) if not paths.is_empty() else null
				if laid != null:   # a path: only a deserted village's laid earth (or forest) path goes under
					if not near_dead.is_empty() and pc_.laid.has(String(laid)) and defs.get_def("paths", String(laid)).lay.inputs.is_empty() \
							and _in_any(near_dead, p) and roll(world, i, today, 5) < p_laid * slow:
						unlaid.append(p)
					continue
				if k == 0 or world.path_plans.has(i) or world.structure_at(p) != null or plan_tiles.has(p):
					continue
				if k == 3:   # a deserted village's earth
					if not near_dead.is_empty() and _in_any(near_dead, p) and roll(world, i, today, 4) < p_yard * slow:
						changes.append([p, BACK_TO])
					continue
				if n8 == 0:
					continue
				var more := minf(2.0, float(n8) / float(WOODS_AT))
				if singer != "":
					var takes: bool = (n8 >= WOODS_AT or opp) if k == 1 else (n8 >= WOODS_AT and n4 >= 1)
					if takes and roll(world, i, today, 6) < (1.0 - exp(-steps * more)) * slow and Salt.share_at(world, p) <= 0.0 \
							and int(world.footfall.get(i, 0)) < int(pc_.fade) and (not among or Imprint.leaves(world, defs, singer, p, keep)) \
							and Imprint.turf_at(world, defs, p) < 0.0:
						changes.append([p, FLOOR if k == 1 else WOODS])
					continue
				if k == 1:
					if th4 > 0 and not winter and roll(world, i, today, 3) < p_bush:
						if Salt.share_at(world, p) > 0.0:
							continue
						if wild_n < 0:
							wild_n = wild_count(world)
						if wild_n + bushes.size() < WILD_MOST:
							bushes.append(p)
							continue
					if (n8 >= WOODS_AT or opp) and roll(world, i, today, 1) < p_floor * more * slow and Salt.share_at(world, p) <= 0.0 and Imprint.turf_at(world, defs, p) < 0.0:
						changes.append([p, FLOOR])
				elif k == 2:
					if n8 >= WOODS_AT and n4 >= 1 and roll(world, i, today, 2) < p_wood * more * slow and Salt.share_at(world, p) <= 0.0 and Imprint.turf_at(world, defs, p) < 0.0:
						changes.append([p, WOODS])
	for p in unlaid:
		Paths.set_kind(world, defs, p, "")
		world.footfall.erase(Paths.index(world, p))
		world.trodden.erase(Paths.index(world, p))
	_change(world, defs, changes)
	if not winter:   # 1.6 (land_shows_kind): and along the edges of the fields people keep
		bushes.append_array(Lazy.l("res://sim/systems/gone_wild.gd").hedges(world, defs, today, WILD_MOST - (wild_count(world) if wild_n < 0 else wild_n) - bushes.size()))
	if not bushes.is_empty() and defs.has("structures", BUSH):
		for p in bushes:
			var s: Dictionary = world.add_structure(defs, BUSH, p, 0.0, false)
			s["planted"] = world.time
			s["wild"] = 1
		world.index_structures(defs)


## The land's wild young plantings standing.
static func wild_count(world) -> int:
	var n := 0
	for s in world.structures:
		if s.has("wild"):
			n += 1
	return n


## The fields' count: a field with nothing growing (or a dead crop), outside every lived-in village,
## carries the day it went bare; FIELD_DAYS after, it is gone and its ground meadow (`changes`).
static func _fields(world, defs, lived: Array, changes: Array) -> void:
	var Farming = Lazy.l("res://sim/systems/farming.gd")
	var gone := []
	for s in world.structures:
		if not Farming.is_field(defs, s):
			continue
		var crop = s.get("crop")
		var growing: bool = crop is Dictionary and not crop.is_empty() and String(crop.get("failed", "")) == ""
		var fp: Array = defs.get_def("structures", String(s.type)).footprint
		var r := Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))
		if growing or lived.any(func(a): return (a as Rect2i).intersects(r)):
			s.erase("bare")
			continue
		if not s.has("bare"):
			s["bare"] = world.time
			continue
		if world.time - int(s.bare) >= FIELD_DAYS * Clock.DAY:
			gone.append([s, r])
	if gone.is_empty():
		return
	for g in gone:
		world.structures.erase(g[0])
		var r: Rect2i = g[1]
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var p := Vector2i(x, y)
				if world.map.in_bounds(p) and world.map.terrain_at(p) in [BACK_TO, YARD]:
					changes.append([p, FIELD_TO])
	world.index_structures(defs)


## The ground changed as worked ground (Work.work_out's way, the route grid patched once for all):
## kept on the homestead's `ai.worked`, each tile's `worked_out` recorded (the map repaints it).
static func _change(world, defs, changes: Array) -> void:
	if changes.is_empty():
		return
	var m = world.map
	var old_key: String = m.route_key()
	var home = world.entities.get(world.homestead)
	var list: Array = home.ai.get("worked", []) if home != null else []
	var tiles := []
	for c in changes:
		var p: Vector2i = c[0]
		var to := String(c[1])
		if not defs.has("terrain", to) or m.terrain_at(p) == to:
			continue
		m.set_terrain(p, to)
		tiles.append(p)
		list.append("%d,%d,%s" % [p.x, p.y, to])
		world.record("worked_out", [], {"x": p.x, "y": p.y, "to": to}, false)
	if home != null and not tiles.is_empty():
		home.ai["worked"] = list
	if not tiles.is_empty():
		Lazy.l("res://sim/systems/pathing.gd").patch_tiles(m, tiles, old_key)
