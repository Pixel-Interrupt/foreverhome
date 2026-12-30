extends RefCounted
## Cover in a live fight (0.66, the Arena release; playtest: "Palisades: COVER. Ranged from
## outside misses more (~+25% miss); melee attackers must go round or through. Not armour, so
## the cap of 5 is untouched"; and "ranged NPCs take places on palisades").
##
## A structure with `cover` (data: the palisade, either way it runs) is a stretch of wall: a band
## of tiles along a line. Out of a fight nothing about it changes (it is walked through as it
## always was: Pathing's grid is the land's, shared, and doors are its only closures). In a fight:
##  - its **outer side** is the side away from its place's middle (the place whose area it stands
##    in, else the nearest within PLACE_LOOK); the Arena (or any caller) may say which with
##    `inner` (+1 / -1: along the axis across the wall) on the structure. With no place and no
##    `inner`, both sides are outside: it is a wall both ways.
##  - a **shot** (a bow's, a sling's, a bolt) from someone on its outer side at someone on it, or
##    just behind it (a tile from it, on the other side), crossing it, misses `cover` more often
##    (Combat.hit_chance: off the chance to hit, 0.25 for the palisade).
##  - a **blow in hand** (a blade, a bite, a gore) is never struck across it: not between its two
##    sides, nor between someone on it and someone on its outer side (Combat.walled). Attackers
##    go round its ends (Combat._step_toward: `strike_spot`).
##  - someone on its outer side never **steps up onto it** in a fight (`closed_to`): the stakes face
##    them. From the inner side it is the firing step. 0.77: they may **climb** it (`climb_rounds`,
##    a palisade short, a stone wall long) when the way round is longer: Combat._step_toward starts
##    the climb (`combat.climb`), and while it lasts they neither strike nor shoot and are easy to hit.
## Ranged fighters whose side has a stretch take places on it or behind it (Combat._cover_round),
## the player's housemates and a band's archers alike (whoever isn't on its outer side).
## Nothing is saved: the stretches are worked out from the structures and kept on the world
## (meta, against `structures_gen`) until a structure is raised or taken down.

const NONE := []
const PLACE_LOOK := 12   # a stretch further than this from every place's area has no inner side (unless told)
const NEAR := 16         # the stretches looked at around a fighter


## Every stretch of cover: {tiles (Vector2i -> true), axis (0: runs east-west), p0, p1 (the band
## across the axis), lo, hi (its span along it), inner (-1, 0, +1), cover, place (map place id or "")}.
static func stretches(world, defs) -> Array:
	var key := [int(world.structures_gen), world.structures.size()]
	if world.has_meta("cover_key") and world.get_meta("cover_key") == key:
		return world.get_meta("cover")
	var out := []
	var walls := {}   # 1.5 (wall_end_caps): the tiles of the stretches so far: a post on a wall adds nothing to it (a wall always comes before the post on it)
	for s in world.structures:
		var d: Dictionary = defs.get_def("structures", String(s.type))
		var cv := float(d.get("cover", 0.0))
		if cv <= 0.0 or (d.has("caps") and walls.has(Vector2i(int(s.pos[0]), int(s.pos[1])))):
			continue
		var fp: Array = d.footprint
		var x0 := int(s.pos[0])
		var y0 := int(s.pos[1])
		var w := int(fp[0])
		var h := int(fp[1])
		var axis := 0 if w >= h else 1
		if w == 1 and h == 1 and (_cover_at(world, defs, Vector2i(x0, y0 - 1)) or _cover_at(world, defs, Vector2i(x0, y0 + 1))) \
				and not (_cover_at(world, defs, Vector2i(x0 - 1, y0)) or _cover_at(world, defs, Vector2i(x0 + 1, y0))):
			axis = 1   # 1.1 (thornwall): a wall a tile long runs the way its neighbours in the wall do
		var st := {"tiles": {}, "axis": axis, "cover": cv, "place": "", "inner": 0, "climb": int(d.get("climb_rounds", 0)),
				"p0": y0 if axis == 0 else x0, "p1": (y0 + h - 1) if axis == 0 else (x0 + w - 1),
				"lo": x0 if axis == 0 else y0, "hi": (x0 + w - 1) if axis == 0 else (y0 + h - 1)}
		for dy in h:
			for dx in w:
				st.tiles[Vector2i(x0 + dx, y0 + dy)] = true
				walls[Vector2i(x0 + dx, y0 + dy)] = true
		var mid := Vector2i(x0 + w / 2, y0 + h / 2)
		var best := PLACE_LOOK + 1
		var centre := Vector2i(-1, -1)
		for p in world.map.places:
			var r: Rect2i = p.area
			var dd := _rect_dist(r, mid)
			if dd < best:
				best = dd
				st.place = String(p.id)
				centre = r.get_center()
		if s.has("inner"):
			st.inner = signi(int(s.inner))
		elif centre.x >= 0:
			var c := float(centre.y if axis == 0 else centre.x)
			var m := (float(st.p0) + float(st.p1)) / 2.0
			st.inner = 1 if c > m + 0.01 else (-1 if c < m - 0.01 else 0)
		out.append(st)
	world.set_meta("cover_key", key)
	world.set_meta("cover", out)
	return out


## 1.1: whether a wall (a structure with cover) stands at `p`.
static func _cover_at(world, defs, p: Vector2i) -> bool:
	var s = world.structure_at(p)
	return s != null and float(defs.get_def("structures", String(s.type)).get("cover", 0.0)) > 0.0


## 0.77: the rounds a climb onto the stretch tile `p` takes from outside (0: it isn't climbed).
static func climb_rounds(world, defs, p: Vector2i) -> int:
	for st in stretches(world, defs):
		if on(st, p):
			return int(st.climb)
	return 0


static func any(world, defs) -> bool:
	return not stretches(world, defs).is_empty()


static func _rect_dist(r: Rect2i, p: Vector2i) -> int:
	var dx := maxi(r.position.x - p.x, maxi(0, p.x - (r.end.x - 1)))
	var dy := maxi(r.position.y - p.y, maxi(0, p.y - (r.end.y - 1)))
	return maxi(dx, dy)


static func _perp(st: Dictionary, p: Vector2i) -> int:
	return p.y if int(st.axis) == 0 else p.x


static func _along(st: Dictionary, p: Vector2i) -> int:
	return p.x if int(st.axis) == 0 else p.y


## -1 / +1: which side of the band `p` is on; 0: in line with it (on it, or beyond its ends).
static func side(st: Dictionary, p: Vector2i) -> int:
	var c := _perp(st, p)
	return -1 if c < int(st.p0) else (1 if c > int(st.p1) else 0)


static func on(st: Dictionary, p: Vector2i) -> bool:
	return st.tiles.has(p)


static func outer(st: Dictionary, p: Vector2i) -> bool:
	var s := side(st, p)
	return s != 0 and (int(st.inner) == 0 or s != int(st.inner))


## Within `n` tiles of the stretch.
static func _by(st: Dictionary, p: Vector2i, n: int) -> bool:
	var c := _perp(st, p)
	var a := _along(st, p)
	return c >= int(st.p0) - n and c <= int(st.p1) + n and a >= int(st.lo) - n and a <= int(st.hi) + n


## The line from a to b passes the stretch within its span (or ends on it).
static func _crosses(st: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var pa := _perp(st, a)
	var pb := _perp(st, b)
	var at := 0.0
	if pb >= int(st.p0) and pb <= int(st.p1):
		at = float(_along(st, b))
	elif pa >= int(st.p0) and pa <= int(st.p1):
		at = float(_along(st, a))
	elif side(st, a) == side(st, b):
		return false
	else:
		var mid := (float(st.p0) + float(st.p1)) / 2.0
		at = float(_along(st, a)) + float(_along(st, b) - _along(st, a)) * (mid - float(pa)) / float(pb - pa)
	return at >= float(st.lo) - 0.5 and at <= float(st.hi) + 0.5


static func _near(world, defs, a: Vector2i, b: Vector2i, n := 0) -> Array:
	var out := []
	for st in stretches(world, defs):
		if _by(st, a, NEAR + n) or _by(st, b, NEAR + n):
			out.append(st)
	return out


## How much more a shot from `from` at someone at `to` misses for cover (0: none; the most of the
## stretches it crosses).
static func shot_cover(world, defs, from: Vector2i, to: Vector2i) -> float:
	var best := 0.0
	for st in _near(world, defs, from, to):
		if on(st, from) or not outer(st, from) or not _crosses(st, from, to):
			continue
		var ts := side(st, to)
		if on(st, to) or (ts != 0 and ts != side(st, from) and _by(st, to, 1)):
			best = maxf(best, float(st.cover))
	return best


## A blow in hand from `a` at `b` (neighbours, or a spear's reach) would be struck across a stretch.
static func melee_blocked(world, defs, a: Vector2i, b: Vector2i) -> bool:
	for st in stretches(world, defs):
		if not (_by(st, a, 3) and _by(st, b, 3)) or not _crosses(st, a, b):
			continue
		var sa := side(st, a)
		var sb := side(st, b)
		if sa != 0 and sb != 0 and sa != sb:
			return true
		if (on(st, a) and outer(st, b)) or (on(st, b) and outer(st, a)):
			return true
	return false


## The stretch tiles a fighter standing at `p` may not step onto (those whose outer side they are on).
static func closed_to(world, defs, p: Vector2i) -> Array:
	var out := []
	for st in stretches(world, defs):
		if _by(st, p, NEAR) and outer(st, p):
			out.append_array(st.tiles.keys())
	return out


## Where `e` should stand to strike someone at `to` in hand: `to` itself (the way there ends beside
## it) when nothing stands across; else the nearest open tile beside `to` that a blow can be struck
## from and `e` may step onto, round the wall's end or behind it. `to` when there is none.
static func strike_spot(world, defs, e, to: Vector2i) -> Vector2i:
	if not any(world, defs) or (not melee_blocked(world, defs, e.pos, to) and closed_to(world, defs, e.pos).is_empty()):
		return to
	var closed := closed_to(world, defs, e.pos)
	var best := to
	var best_key := []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var p := to + Vector2i(dx, dy)
			if p == to or not world.map.in_bounds(p) or not world.map.walkable(p) or closed.has(p) or melee_blocked(world, defs, p, to):
				continue
			if p != e.pos and _taken(world, p, e):
				continue
			var key := [float(absi(p.x - e.pos.x) + absi(p.y - e.pos.y)), float(p.y), float(p.x)]   # (0.91.1: the four-way nearest)
			if best_key.is_empty() or _less(key, best_key):
				best = p
				best_key = key
	return best


## A place for a shooter `e` against the foe at `foe` (standing at `f_pos`): a tile on a stretch
## their side holds, or a tile behind it, within `look` of them, open (no one else on it), from
## which a shot at them from where the foe stands has cover; one within `range` of the foe first,
## then the nearest. (-1, -1): none.
static func post_for(world, defs, e, f_pos: Vector2i, range: int, look: int) -> Vector2i:
	var here: Vector2i = e.pos
	var best := Vector2i(-1, -1)
	var best_key := []
	for st in stretches(world, defs):
		if not _by(st, here, look) or outer(st, here) or not outer(st, f_pos):
			continue   # theirs: not one whose outer side they are on, the foe outside it
		for dy in range(-look, look + 1):
			for dx in range(-look, look + 1):
				var p := here + Vector2i(dx, dy)
				if not _by(st, p, 1) or not world.map.in_bounds(p) or not world.map.walkable(p) or world.map.walled(p) or outer(st, p):   # (0.95: walls block walking: behind it, not on it)
					continue
				if p != here and _taken(world, p, e):
					continue
				if not on(st, p) and world.structure_at(p) != null:
					continue
				if shot_cover(world, defs, f_pos, p) <= 0.0:
					continue
				var df := maxi(absi(p.x - f_pos.x), absi(p.y - f_pos.y))
				var key := [0.0 if df <= range else 1.0, float(maxi(absi(dx), absi(dy))), float(p.y), float(p.x)]
				if best_key.is_empty() or _less(key, best_key):
					best = p
					best_key = key
	return best


static func _taken(world, p: Vector2i, e) -> bool:
	for id in world.entity_ids():
		var o = world.entities[id]
		if o != e and o.alive and o.pos == p and o.tier == 1:
			return true
	return false


static func _less(a: Array, b: Array) -> bool:
	for i in mini(a.size(), b.size()):
		if a[i] < b[i]:
			return true
		if a[i] > b[i]:
			return false
	return a.size() < b.size()
