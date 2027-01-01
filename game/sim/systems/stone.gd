extends RefCounted
## 1.5: stone that runs out (rubble_runs_out; the designer, 2026-12-27: "what if rubble never
## regenerated? Quarry the stone, pick through the rubble, then it just becomes a normal tile. If you
## want more stone - you have to dig the land up"), and the stone left in a ruin (ruin_salvage: "it gets
## you a small amount of the original stone for new buildings").
##
##  - **Rubble** holds `uses` pickings (the data's `depletes_source.uses` of `pick_rubble`: 2), one after
##    the other, no waiting; the last leaves what the terrain's `worked_out_to` says (grass: ground like
##    any other, to build on, plant, or dig). `spend` is the one place a gathering uses its ground up:
##    Work's round, a band's (Groups), and the day step's (`take`). Rock is quarried once, then rubble.
##    An ore outcrop is not used up (its stone and ore come back, as before).
##  - **A ruin's stone** (`in_ruin`): a building's fallen ruin holds SHARE of the stone it was built with,
##    one of the map's plain ruins what its data says (`ruin_stone`). Picking it over is the same work
##    as rubble (`ruins` on the process), beside the ruin; what's left when it is cleared turns up in the
##    pile (Wear._cleared). Never a ruin on another living village's ground, nor a burned one its own
##    people may yet raise.
##  - **The day step** takes stone from the same ground: `supply` counts the rock, rubble, and ruins
##    really left within a village's reach, and `take` uses up a tile a round, nearest first, so a far
##    village runs out as the player's does.
##
## Driven by: the household's want of stone (a plan or a mend short of it, a craft), through the
## gatherings Supply already weighs (rock, then rubble, a ruin among it); no routine of its own. With no
## want open nobody touches a ruin. With none in reach they buy it (Rounds), and past that a village
## digs (Spoil.short_of_stone). Over-optimised: a village building in stone without limit eats its rock,
## its ruins, then its meadows, and strains its land.
## Ties and cost: Work, Supply, Spoil, Wear, Chronicle's supply. The tiles about a village are listed
## once a session, and counted again only when some ground has changed. State, whole numbers: the
## homestead entity's `ai.picked` {"x,y": pickings taken}; a ruin's `salv` (stone taken from it).

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const QUARRY := "quarry_stone"
const PICK := "pick_rubble"
const STONE := "stone"
const SHARE := 1.0 / 3.0     # of the stone a fallen building was built with, left in its ruin
const KEY := "picked"
const SALV := "salv"
const AROUND_R := 1
const NONE := {}
const NO_LIST := []


# --- ground used up -------------------------------------------------------------------------------

## The pickings a tile of `pid`'s ground holds in all (0: not that kind of ground, it grows back).
static func uses(d: Dictionary) -> int:
	return int(d.get("depletes_source", NONE).get("uses", 0))


## The pickings left in tile `p` for `d`.
static func uses_left(world, d: Dictionary, p: Vector2i) -> int:
	var h = world.entities.get(world.homestead)
	var had := 0 if h == null else int(h.ai.get(KEY, NONE).get("%d,%d" % [p.x, p.y], 0))
	return maxi(1, uses(d) - had)


## A round of a gathering that uses its ground up done at `p`: a ruin's stone taken, or a picking of
## the tile, the last one leaving plain ground. False when `d`'s ground is of the other kind (it rests
## and grows back: the caller's).
static func spend(world, defs, d: Dictionary, p: Vector2i) -> bool:
	if uses(d) <= 0:
		return false
	var s = world.structure_at(p)
	if s != null and bool(d.get("ruins", false)):
		s[SALV] = mini(in_ruin(defs, s), int(s.get(SALV, 0)) + a_round(d))
		return true
	var h = world.entities.get(world.homestead)
	if h == null:
		return true
	var key := "%d,%d" % [p.x, p.y]
	var n: int = int(h.ai.get(KEY, NONE).get(key, 0)) + 1
	var book: Dictionary = h.ai.get(KEY, NONE).duplicate()
	if n >= uses(d):
		book.erase(key)
	else:
		book[key] = n
	if book.is_empty():
		h.ai.erase(KEY)
	else:
		h.ai[KEY] = book
	if n >= uses(d):
		Lazy.l("res://sim/systems/work.gd").work_out(world, defs, p)
	return true


## 1.6 (rubble_ground; the designer: "When stone rubble is cleared it seems to default to forest floor
## instead of what it's on/surrounded by (fields)"): the open ground rubble at `p` lies in: the commonest
## of grass, meadow, and a wood's floor in the nearest ring that has any (`plain` when level, or when none
## within GROUND_LOOK tiles). Ties and cost: Work.work_out; up to 48 tiles looked at when a tile of rubble
## is used up.
const GROUND_LOOK := 3
const LIES_IN := {"grass": "grass", "meadow": "meadow", "fescue": "meadow", "forest": "forest_floor", "forest_floor": "forest_floor"}

static func ground_by(world, p: Vector2i, plain: String) -> String:
	for r in range(1, GROUND_LOOK + 1):
		var n := {}
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := p + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) == r and world.map.in_bounds(q):
					var g := String(LIES_IN.get(world.map.terrain_at(q), ""))
					if g != "":
						n[g] = int(n.get(g, 0)) + 1
		if n.is_empty():
			continue
		var best := plain
		for g in ["grass", "meadow", "forest_floor"]:
			if int(n.get(g, 0)) > int(n.get(best, 0)):
				best = g
		return best
	return plain


static func a_round(d: Dictionary) -> int:
	var n := 0
	for o in d.outputs:
		n += int(o.qty)
	return maxi(1, n)


# --- a ruin's stone -------------------------------------------------------------------------------

## The stone a ruin holds in all when it falls (0 for anything not a ruin that may be cleared).
static func in_ruin(defs, s: Dictionary) -> int:
	var d: Dictionary = defs.get_def("structures", String(s.type))
	if d.has("ruin_stone"):
		return int(d.ruin_stone)
	var was := String(s.get("was", ""))
	if not bool(d.get("fallen", false)) or was == "" or not defs.has("structures", was):
		return 0
	return int(floor(float(Lazy.l("res://sim/systems/supply.gd").stone_of(defs, was)) * SHARE))


static func left_in(defs, s: Dictionary) -> int:
	return maxi(0, in_ruin(defs, s) - int(s.get(SALV, 0)))


## Whether the people of `home` (a place id, "" for nobody's) may pick over ruin `s`: not another
## living village's, nor a burned building its own people may raise again.
static func may_pick(world, defs, s: Dictionary, home: String) -> bool:
	if left_in(defs, s) <= 0:
		return false
	var Wear = Lazy.l("res://sim/systems/wear.gd")
	var place: String = Wear.place_of(world, s)
	if place == "":
		return true
	var lived: bool = Places.members(world, place).any(func(m): return m.alive)
	return not lived or (place == home and not Wear.rebuildable(defs, s))


static var _ruin_kinds_defs = null
static var _ruin_kinds := {}

## The ruins with stone `home`'s people may pick over that touch `box`, in the structures' order.
static func ruins_in(world, defs, box: Rect2i, home: String) -> Array:
	if not is_same(_ruin_kinds_defs, defs):
		_ruin_kinds_defs = defs
		_ruin_kinds = {}
		for t in defs.ids("structures"):
			var sd: Dictionary = defs.get_def("structures", t)
			if bool(sd.get("fallen", false)) or sd.has("ruin_stone"):
				_ruin_kinds[t] = Vector2i(int(sd.footprint[0]), int(sd.footprint[1]))
	var out := []
	for s in world.structures:
		if _ruin_kinds.has(s.type) and box.intersects(Rect2i(Vector2i(int(s.pos[0]), int(s.pos[1])), _ruin_kinds[s.type])) and may_pick(world, defs, s, home):
			out.append(s)
	return out


## The ruin tile beside `e` that `d` may be worked at, or null.
static func ruin_beside(world, defs, e, p: Vector2i):
	var s = world.structure_at(p)
	return s if s != null and in_ruin(defs, s) > 0 and may_pick(world, defs, s, Places.home_id(world, e)) else null


## The spot beside the nearest ruin with stone for `home`'s people within `radius` of `from` (inside
## `bound` when it isn't empty), or (-1, -1).
static func ruin_spot(world, defs, from: Vector2i, home: String, radius: int, bound := Rect2i()) -> Vector2i:
	var box := bound if bound.size != Vector2i.ZERO else Rect2i(from - Vector2i(radius, radius), Vector2i(2 * radius + 1, 2 * radius + 1))
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for s in ruins_in(world, defs, box, home):
		var at: Vector2i = Places.free_beside(world, Rect2i(Vector2i(int(s.pos[0]), int(s.pos[1])), _ruin_kinds[s.type]), from, true)
		if at.x < 0:
			continue
		var gap := maxi(absi(at.x - from.x), absi(at.y - from.y))
		if gap < best_d:
			best = at
			best_d = gap
	return best


# --- a village's stone, for the day step ------------------------------------------------------------

static var _lists := {}    # map|rect -> every rock or rubble tile in it as first held, nearest its middle first
static var _left := {}     # map|rect -> [the ground's key, rock tiles, rubble pickings]

static func _tiles(world, box: Rect2i) -> Array:
	var key := "%s|%d|%s" % [world.map_id, world.map.get_instance_id(), box]
	if not _lists.has(key):
		if _lists.size() > 256:
			_lists = {}
		var m = world.map
		var rock: PackedByteArray = m.tag_mask("rock")
		var rub: PackedByteArray = m.tag_mask("rubble")
		var c := box.get_center()
		var got := []
		for y in range(maxi(0, box.position.y), mini(m.height, box.end.y)):
			for x in range(maxi(0, box.position.x), mini(m.width, box.end.x)):
				var i: int = y * m.width + x
				if rock[i] != 0 or rub[i] != 0:
					got.append([maxi(absi(x - c.x), absi(y - c.y)), y, x])
		got.sort()
		_lists[key] = got.map(func(g): return Vector2i(g[2], g[1]))
	return _lists[key]


static func _open(m, p: Vector2i) -> bool:
	for dy in range(-AROUND_R, AROUND_R + 1):
		for dx in range(-AROUND_R, AROUND_R + 1):
			var q := p + Vector2i(dx, dy)
			if m.in_bounds(q) and m.walkable(q):
				return true
	return false


static func _box(world, place: Dictionary) -> Rect2i:
	var r: Rect2i = Lazy.l("res://sim/systems/land.gd").reach_rect(world, String(place.id))
	if r.size == Vector2i.ZERO:
		var a: Rect2i = place.area
		r = a.grow(30)
	return r


## Chronicle._supply_for: `base` with the two gatherings of stone counted from what is really left in
## the village's reach (a copy).
static func supply(world, defs, place: Dictionary, base: Dictionary) -> Dictionary:
	if not base.has(QUARRY) and not base.has(PICK):
		return base
	var out := base.duplicate()
	var box := _box(world, place)
	var key := "%s|%s" % [world.map_id, box]
	var now: String = world.map.ground_key()
	var c = _left.get(key)
	if c == null or c[0] != now:
		if _left.size() > 256:
			_left = {}
		var rock := 0
		var rub := 0
		for p: Vector2i in _tiles(world, box):
			var is_rock: bool = world.map.has_tag(p, "rock")
			if (is_rock or world.map.has_tag(p, "rubble")) and _open(world.map, p):
				rock += 1 if is_rock else 0
				rub += 0 if is_rock else 1
		c = [now, rock, rub]
		_left[key] = c
	var ruins := 0
	if defs.has("processes", PICK) and bool(defs.get_def("processes", PICK).get("ruins", false)):
		for s in ruins_in(world, defs, box, String(place.id)):
			ruins += ceili(float(left_in(defs, s)) / float(a_round(defs.get_def("processes", PICK))))
	for pid in [QUARRY, PICK]:
		if not base.has(pid):
			continue
		var d: Dictionary = defs.get_def("processes", pid)
		var n: int = int(c[1]) if pid == QUARRY else int(c[2]) + ruins
		out[pid] = ceili(float(n * a_round(d)) / float(d.depletes_source.regrows_after_days))
	return out


## The day step's `rounds` of `pid` by a villager of `home`, each on real ground within the village's
## reach, nearest first (rubble, and the ruins after it): the tiles used up as a round in the bubble
## uses them. Returns the rounds there was ground for.
static func take(world, defs, home: String, pid: String, rounds: int) -> int:
	if not pid in [QUARRY, PICK] or rounds <= 0:
		return rounds
	var place := {}
	for p in world.map.places:
		if String(p.id) == home:
			place = p
	if place.is_empty():
		return rounds   # (a camp's rounds are Groups' own)
	var Work = Lazy.l("res://sim/systems/work.gd")
	var d: Dictionary = defs.get_def("processes", pid)
	var tag := String(d.requires.terrain_tag)
	var box := _box(world, place)
	var done := 0
	for p: Vector2i in _tiles(world, box):
		while done < rounds and world.map.has_tag(p, tag) and not Work.depleted(world, p, pid) and not world.built_over(p) and _open(world.map, p):
			if not spend(world, defs, d, p):
				if not world.depleted.has(pid):
					world.depleted[pid] = {}
				world.depleted[pid][p] = world.time + int(float(d.depletes_source.regrows_after_days) * 86400.0)
				Work.work_out(world, defs, p)
			done += 1
		if done >= rounds:
			return done
	if bool(d.get("ruins", false)):
		for s in ruins_in(world, defs, box, home):
			while done < rounds and left_in(defs, s) > 0:
				s[SALV] = mini(in_ruin(defs, s), int(s.get(SALV, 0)) + a_round(d))
				done += 1
	return done
