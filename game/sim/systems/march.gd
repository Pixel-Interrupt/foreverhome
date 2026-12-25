extends RefCounted
## A band's loose marching order (0.80; the designer, after leading the household out: "everyone I was
## leading stacked onto a single tile... see if you can get them to move loosely in formation... just
## make that the default for band movements - melee up front with the leader, ranged behind. then when
## the fight starts they can move into formation").
##
## Every band on the move keeps a loose order about whoever heads it, instead of each making for the
## free tile beside the leader nearest themselves (one tile for everyone coming from one side):
##   - **who heads it** (`head_of`): the one they follow (a sally's, a trip's, a defence's leader); an
##     aid band under Follow me (systems/defend.gd) marches in its commander's column; a band's raiders on
##     the road (`raid_minute`) follow the band's leader, or the first of them by id.
##   - **the column** (`column`): those following the head, the aid bands following them (each band's
##     leader and its followers), a trip's band still gathering to it; a raid's party is handed in.
##   - **the places** (`slots`): about the head, turned to the way the head walks
##     (`heading`, kept on the head's `ai.mh` once they stop). Those who fight hand to hand
##     (Formations.role guard and attack) beside and just behind the head, a column COLS wide; shooters
##     and casters (ranged, caster) from the next row back; the weak and anyone who would run at the
##     back. Each by id within their kind. Each on a tile of their own: one that can't be stood on
##     (water, a building, a tent) or is already given moves to the nearest free one within SNAP; none
##     left: (-1, -1), and the caller does as before (beside the head).
##   - **cheap**: worked out once a game minute a head (kept on [world, minute, anchor, heading, the
##     column]: a tile walked is a minute), not per follower; nothing for anyone not in a band; away from
##     the player (tiers 2 and 3, the day step) positions are abstract and nothing here runs. Nothing is
##     kept but the heading (whole numbers on `ai`), so a world reloaded mid-march goes on the same.
## A fight is the fight's: once it begins Formations takes them into its places (untouched here).

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")

const FORMATIONS := "res://sim/systems/formations.gd"
const ORDERS := "res://sim/systems/orders.gd"
const DEFEND := "res://sim/systems/defend.gd"
const COMBAT := "res://sim/systems/combat.gd"
const ROADS := "res://sim/systems/roads.gd"
const COMMANDS := "res://sim/core/commands.gd"
const TRIP := "res://sim/systems/trip.gd"
const GROUPS := "res://sim/systems/groups.gd"
const RAIDS := "res://sim/systems/raids.gd"

const COLS := [0, -1, 1]       # a row of the column, from the middle out: three wide (roads are narrow)
const LOOK := 3                # the way the head walks: toward the tile this many on along their route
const SNAP := 2                # a place on ground that can't be stood on moves this far at most
const FRONT := ["guard", "attack"]   # Formations.role: hand to hand, up front with the head
const BACK := ["ranged", "caster"]   # ...shooters and casters, a row behind them
const NO := Vector2i(-1, -1)
const NO_LIST := []

static var _kept := {}     # head id -> [key, {member id: Vector2i}]
static var _parties := {}  # [world, minute, store, place, group] -> [head, members...]


## Forget what is kept (a check that moves people by hand at one time).
static func forget() -> void:
	_kept = {}
	_parties = {}


# --- who, and where --------------------------------------------------------------------------------

## The one whose column `e`'s leader `lead` marches in: the commander an aid band follows (defend.gd),
## else `lead` themselves.
static func head_of(world, lead):
	var c = Lazy.l(DEFEND).commander_of(world, lead)
	return c if c != null else lead


## Everyone marching with `head` (not `head`): those following them, the aid bands following them
## (leader, then followers), a trip's band still gathering to them. In the order they were taken on.
static func column(world, defs, head) -> Array:
	var out := []
	if head.ai.has("sally"):
		out.append_array(Lazy.l(ORDERS).following(world, head))
	out.append_array(Lazy.l(DEFEND).aid_column(world, head))
	var Trip = Lazy.l(TRIP)
	var g = Trip.band_of(world, head)
	if g != null and String(Trip.state(g).get("stage", "")) == "set" and Lazy.l(GROUPS).leader_id(g) == head.id:
		for m in Trip.people(world, g):
			if m != head and m.alive and not out.has(m):
				out.append(m)
	return out


## Where `head`'s column is about: where they stand. (Laid about a tile or two on along their route,
## to keep it level with them, the middle of the rows behind lay on the head's own way, and the one
## there walked onto the head whenever the head was slowed: the column trails a little instead.)
static func anchor_of(head) -> Vector2i:
	return head.pos


## The way `head` faces: the way they walk (kept on `ai.mh`), else the way they last walked, else away
## from where the column stands (they came from behind).
static func heading(world, head, members: Array) -> Vector2i:
	var F = Lazy.l(FORMATIONS)
	var la = head.action
	var f := Vector2i.ZERO
	if la != null and String(la.type) == "walk":
		if la.has("dir"):
			f = Vector2i(int(la.dir[0]), int(la.dir[1]))
		elif not la.get("path", NO_LIST).is_empty():
			var p0 = la.path[mini(LOOK, la.path.size()) - 1]   # (a few tiles on: a zigzag route doesn't turn the column every step)
			f = Vector2i(int(p0[0]), int(p0[1])) - head.pos
			if f == Vector2i.ZERO:
				f = Lazy.l(ROADS).dest(la) - head.pos
	if f == Vector2i.ZERO:
		var kept = head.ai.get("mh", null)
		if kept is Array and kept.size() == 2:
			return Vector2i(int(kept[0]), int(kept[1]))
		var sum := Vector2i.ZERO
		var n := 0
		for m in members:
			if m.pos != null:
				sum += m.pos
				n += 1
		f = head.pos * n - sum if n > 0 else Vector2i(0, 1)
		if f == Vector2i.ZERO:
			f = Vector2i(0, 1)
	f = F.dir8(f)
	var was = head.ai.get("mh", null)
	if not (was is Array and was.size() == 2 and int(was[0]) == f.x and int(was[1]) == f.y):
		head.ai["mh"] = [f.x, f.y]
	return f


## The places of `members` about `at`, facing `f`: {id: tile} (NO for none to be had). Within a kind,
## rows by id, and each row's places go left to right as its people stand, so a column that turns
## doesn't walk through itself.
static func slots(world, defs, members: Array, at: Vector2i, f: Vector2i) -> Dictionary:
	var F = Lazy.l(FORMATIONS)
	var kinds := [[], [], []]
	for m in members:
		var r := String(F.role(world, defs, m))
		kinds[0 if r in FRONT else (1 if r in BACK else 2)].append(m)
	var side := Vector2i(-f.y, f.x)
	var out := {}
	var used := {at: true}
	var row := 0
	var col := 1   # (row 0's middle is the head's own)
	for i in kinds.size():
		var them: Array = kinds[i]
		if them.is_empty():
			continue
		if i > 0:   # a row of their own, behind those before them (and never beside the head)
			row = mini(row - (1 if col > 0 else 0), -1)
			col = 0
		var rows := {}   # row -> [the columns given in it]
		var order := []
		for k in them.size():
			if not rows.has(row):
				rows[row] = []
				order.append(row)
			rows[row].append(int(COLS[col]))
			col += 1
			if col >= COLS.size():
				col = 0
				row -= 1
		them.sort_custom(func(a, b): return a.id < b.id)   # (rows by id: a row by where they stand would swap back and forth on the march)
		var n := 0
		for r in order:
			var cs: Array = rows[r].duplicate()
			cs.sort_custom(func(a, b): return _lateral(F.tile(at, f, Vector2i(r, a)) - at, side) < _lateral(F.tile(at, f, Vector2i(r, b)) - at, side))
			var those: Array = them.slice(n, n + cs.size())
			n += cs.size()
			those.sort_custom(func(a, b):
				var la := _along(a, at, side)
				var lb := _along(b, at, side)
				return la < lb or (la == lb and a.id < b.id))
			for k in those.size():
				var p := _stand(world, F.tile(at, f, Vector2i(r, int(cs[k]))), used)
				if p.x >= 0:
					used[p] = true
				out[int(those[k].id)] = p
	return out


## How far `m` stands from `at` along `d` (a whole number: no float ties).
static func _along(m, at: Vector2i, d: Vector2i) -> int:
	return _lateral((m.pos if m.pos != null else at) - at, d)


static func _lateral(v: Vector2i, d: Vector2i) -> int:
	return v.x * d.x + v.y * d.y


## `want` if it can be stood on and isn't given, else the nearest such within SNAP (NO: none).
static func _stand(world, want: Vector2i, used: Dictionary) -> Vector2i:
	if _open(world, want) and not used.has(want):
		return want
	var best := NO
	var bd := 1 << 20
	for r in range(1, SNAP + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := want + Vector2i(dx, dy)
				var d := dx * dx + dy * dy
				if d < bd and not used.has(p) and _open(world, p):
					best = p
					bd = d
		if best.x >= 0:
			return best
	return NO


static func _open(world, p: Vector2i) -> bool:
	return world.map.walkable(p) and world.structure_at(p) == null


## `e`'s place in `head`'s column (`members`: the column, else worked out; `at`: the anchor, else
## where the head is going). Kept a game minute a head.
static func slot(world, defs, head, e, members: Array = NO_LIST, at := NO) -> Vector2i:
	if head == null or head.pos == null or e == null:
		return NO
	var them: Array = members if not members.is_empty() else column(world, defs, head)
	if not them.has(e):
		return NO
	var anchor: Vector2i = at if at.x >= 0 else anchor_of(head)
	var f: Vector2i = heading(world, head, them) if at.x < 0 else Vector2i(0, -1)   # (about a spot of their own, a wait's: still as they stand, whichever way the head goes)
	var ids := them.map(func(m): return int(m.id))
	var key := [world.get_instance_id(), int(world.time) / 60, anchor, f, ids]
	var k = _kept.get(int(head.id))
	if k == null or k[0] != key:
		k = [key, slots(world, defs, them, anchor, f)]
		_kept[int(head.id)] = k
	return k[1].get(int(e.id), NO)


## `e` walks to their place in `head`'s column: true while that takes their minute (on the way, or
## there); false when there's no place for them (the caller does as before).
static func walk(world, defs, e, head, members: Array = NO_LIST, at := NO) -> bool:
	var to := slot(world, defs, head, e, members, at)
	if to.x < 0 or e.pos == null:
		return false
	if e.pos == to:
		if e.action != null and String(e.action.type) == "walk":
			e.action = null
		return true
	var a = e.action
	if a != null and String(a.type) == "walk" and not a.get("path", NO_LIST).is_empty() and not a.has("dir") and Lazy.l(ROADS).dest(a) == to:
		return true
	var banked: int = int(a.get("progress", 0)) if a != null and String(a.type) == "walk" and not a.has("dir") else 0
	if Lazy.l(COMMANDS).apply(world, defs, {"type": "walk_to", "x": to.x, "y": to.y, "who": e.id, "ai": true}) != "":
		e.action = null
		return false
	if banked > 0 and e.action != null and String(e.action.type) == "walk":   # (a place moved on: the step under way isn't lost)
		e.action.progress = banked
	return true


# --- raiders on the road ---------------------------------------------------------------------------

## AI.tick_begin, a raider's minute (the bubble): one of a band's raid party, on the road and not yet
## near the store, keeps its place in the party's column; near it (Raids.HOSTILE_WITHIN), or alone, the
## raid is its own again (Raids.act at their next think, which this brings forward). True when it took
## the minute.
static func raid_minute(world, defs, e) -> bool:
	var raid: Dictionary = e.ai.raid
	if e.id == world.pc or e.tier != 1 or e.pos == null or e.hostile or String(raid.get("stage", "")) != "going" or raid.has("sea"):
		return _unmarch(e)
	if e.action != null and String(e.action.type) == "sleep":
		return false
	var C = Lazy.l(COMBAT)
	var near: int = Lazy.l(RAIDS).HOSTILE_WITHIN
	var spot := _spot(raid)
	if C.dist(e.pos, spot) <= near:
		return _unmarch(e)
	var party := raid_party(world, e)
	if party.size() < 2 or party[0] == e:
		return _unmarch(e)
	var head = party[0]
	if head.pos == null or C.dist(head.pos, _spot(head.ai.raid)) <= near:
		return _unmarch(e)
	if world.time >= int(e.ai.get("next_think", 0)):
		return false   # (their think: Raids.act looks at turning back; the next minute they fall in again)
	if not walk(world, defs, e, head, party.slice(1)):
		return _unmarch(e)
	raid["mk"] = 1
	return true


static func _spot(raid: Dictionary) -> Vector2i:
	var s = raid.get("spot", NO_LIST)
	return Vector2i(int(s[0]), int(s[1])) if s is Array and s.size() == 2 else NO


## Out of the column: their own way to the store at once.
static func _unmarch(e) -> bool:
	if e.ai.has("raid") and e.ai.raid.has("mk"):
		e.ai.raid.erase("mk")
		e.ai["next_think"] = 0
	return false


## The raid party `e` is of, in the bubble: the band's people going for the same store of the same
## place, on foot, not yet hostile; the band's leader first if among them, else the lowest id; [e] for a
## raider alone (a village's thief). Worked out once a game minute a party.
static func raid_party(world, e) -> Array:
	var g = Lazy.l(GROUPS).group_of(world, e)
	if g == null:
		return [e]
	var raid: Dictionary = e.ai.raid
	var key := [world.get_instance_id(), int(world.time) / 60, int(raid.get("store", -1)), String(raid.get("place", "")), int(g.id)]
	var kept = _parties.get(key)
	if kept == null:
		if _parties.size() > 64:
			_parties = {}
		var them := []
		for o in world.bubble():
			if o.kind != "person" or not o.alive or o.pos == null or o.hostile or not o.ai.has("raid"):
				continue
			var r: Dictionary = o.ai.raid
			if String(r.get("stage", "")) != "going" or r.has("sea") or int(r.get("store", -1)) != int(raid.get("store", -1)) \
					or String(r.get("place", "")) != String(raid.get("place", "")) or Lazy.l(GROUPS).group_of(world, o) != g:
				continue
			them.append(o)
		them.sort_custom(func(a, b): return a.id < b.id)
		var lead = Lazy.l(GROUPS).leader(world, g)
		if lead != null and them.has(lead):
			them.erase(lead)
			them.push_front(lead)
		kept = them
		_parties[key] = kept
	return kept if kept.has(e) else [e]
