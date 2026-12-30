extends RefCounted
const Words := preload("res://sim/core/words.gd")   # 0.93: lists take the serial comma
## 0.57: room in a pen, a pen for each kind, and villagers who see their animals into them.
## (playtest: "Brackenford has an absolute mess of goats and chickens in one tiny pen"; "put a
## limit on how many animals can live in one single-square pen... Adjacent pens must count as
## one pen"; "Encourage villagers to build new pens, and expand existing ones, when they have
## more than one animal type"; "That should be the first thing villagers do when they get new
## animals".)
##
## Room. 1.5 (pasture_units; the designer: "each type of animal consumes X unit of pasture"): pasture,
## in whole numbers. A pen gives `pen_room` (a 3 x 3 pen of plain grass: 16, two cows; 24 at first) and each kind takes its
## livestock `room` (a hen 1, a goat, a sheep, or a pig 4, a cow 8). Pens side by side are one pen
## (Livestock.pen_group), so what they give adds up.
## 1.5 (pasture_ground): better ground gives more: a terrain's `pasture` is what a tile of it gives in
## hundredths of plain grass (meadow 125, a fescue meadow 150); ground that says nothing (grass, trodden,
## or bare) gives a plain tile's, so no pen gives less than it did (`pasture_of`, kept till the ground
## changes). A household laying out a new pen goes a little further for better ground (`site`).
## What is in a pen is what stands on its tiles. Over its room, a crowded pen is a continuous
## squeeze, worked out once a day (`crowd`, from the day's turn in live play and the day step): each animal in it grazes room / used of a day's grass (`ai.crowd`, thousandths;
## the rest of its food it wants from the feed store, so a crowded pen goes hungry even in
## summer and its keepers feed it), and a kind breeds only while its home's pens have room for
## another of it (Livestock._births x `breed_room`).
##
## A pen for each kind (`plan`, kept a game hour a place): every joined pen of a place, what is
## in it, and which pen each penned kind keeps to: kinds by how much room they take, most
## first, each to the unclaimed pen holding most of it (then the roomiest); when every pen is
## claimed, the one holding most of it. An animal of the place loose at home, or penned with
## another kind while its own pen has room for it, is "out of place" (`misplaced`): left alone
## it walks into its pen (Livestock.ai_tick); a villager of the household sees to it first
## (Livestock.next_job "pen", SCORE_PEN: above feeding): leads it on a rope to its pen in the
## bubble, puts it there at once away from the player (tier 2, the day step).
##
## Building. A household (never the player's: theirs to build, as the nest) whose pen is over
## its room, or that keeps two kinds in one pen with no pen to spare, wants another (`want`):
## joined to the crowded one to make it bigger, else apart for the second kind (`site`).
## Priorities "pen" -> AI plan_build, the chore board, the day step's _hut_plan.
##
## Nothing saved but `ai.crowd` on animals (a whole number); the plan is read off where the pens
## stand and who is in them.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Combat := preload("res://sim/systems/combat.gd")

const PEN_ROOM := 16         # what a pen of plain grass gives when its data doesn't say
const ANIMAL_ROOM := 4       # ...and what an animal takes
const NO_LIMIT := 1 << 30    # the room left where there is no pen at all (loose about the home)
const CROWDED_AT := 0.9      # a household wants more room once a pen is this full
const SCORE_PEN := 0.45      # seeing an animal into its pen: before feeding (0.4)
const SITE_LOOK := 10        # tiles round the pens a new one is looked for in
const SITE_LEAN := 3         # 1.5 (pasture_ground): this much more pasture is worth a tile further off
const NONE := {}


static func _L():
	return Lazy.l("res://sim/systems/livestock.gd")


## The pasture one of a kind takes (0 for a kind kept about the home: a cat).
static func room_of(defs, kind: String) -> int:
	var ld: Dictionary = defs.get_def("animals", kind).get("livestock", NONE)
	if bool(ld.get("unpenned", false)):
		return 0
	return int(ld.get("room", ANIMAL_ROOM))


## What a pen gives on plain grass.
static func pen_room(defs, s: Dictionary) -> int:
	return int(defs.get_def("structures", String(s.type)).get("pen_room", PEN_ROOM))


## 1.5 (pasture_ground): what a pen gives on the ground it stands on (a joined pen's is the sum of its
## pens'), kept until the ground changes.
static func pasture_of(world, defs, s: Dictionary) -> int:
	var key: String = world.map.ground_key()
	if world._pen_given.get("key", "") != key:
		world._pen_given = {"key": key}
	var got = world._pen_given.get(int(s.id))
	if got != null:
		return got
	var out := pasture_on(world, defs, String(s.type), Vector2i(int(s.pos[0]), int(s.pos[1])))
	world._pen_given[int(s.id)] = out
	return out


## ...and what one of `type` would give standing at `at`: the plain pasture, and the share more its
## better tiles give, rounded down.
static func pasture_on(world, defs, type: String, at: Vector2i) -> int:
	var fp: Array = defs.get_def("structures", type).footprint
	var more := 0
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			var p := at + Vector2i(dx, dy)
			if world.map.in_bounds(p):
				more += ground_gives(defs, world.map.terrain_at(p)) - 100
	var plain := pen_room(defs, {"type": type})
	return plain + plain * more / (100 * int(fp[0]) * int(fp[1]))


## What a tile of a ground gives, in hundredths of plain grass (never less).
static func ground_gives(defs, terrain: String) -> int:
	return maxi(100, int(defs.get_def("terrain", terrain).get("pasture", 100)))


## Every joined pen of a place and what's in it, and the pen each kind keeps to, kept a game
## hour (and while no structure comes or goes): {groups: [{id, pens: [ids], rect_tiles,
## room, used, kinds: {kind: count}, units: {kind: room taken}}], of: {pen id: group index},
## assign: {kind: group index}}.
static func plan(world, defs, place_id: String) -> Dictionary:
	var hour: int = int(world.time) / Clock.HOUR
	var memo: Dictionary = world._pen_plan
	var key := [hour, world.structures.size(), world.entity_ids().size()]
	var got = memo.get(place_id)
	if got != null and got.key == key:
		return got.plan
	var p := _make(world, defs, place_id)
	memo[place_id] = {"key": key, "plan": p}
	return p


static func _make(world, defs, place_id: String) -> Dictionary:
	var L = _L()
	var area := Places.area(world, place_id)
	var groups := []
	var of := {}
	if area.size == Vector2i.ZERO:
		return {"groups": groups, "of": of, "assign": {}}
	var tile_of := {}
	for s in Places.in_area(world, area):
		if not L.is_pen(defs, s) or of.has(int(s.id)):
			continue
		var g := {"id": L.group_id(world, defs, s), "pens": [], "structs": [], "room": 0, "used": 0, "kinds": {}, "units": {}}
		var gi := groups.size()
		for ps in L.pen_group(world, defs, s):
			of[int(ps.id)] = gi
			g.pens.append(int(ps.id))
			g.structs.append(ps)
			g.room += pasture_of(world, defs, ps)
			var r: Rect2i = L._rect(defs, ps)
			for dy in r.size.y:
				for dx in r.size.x:
					tile_of[r.position + Vector2i(dx, dy)] = gi
		groups.append(g)
	if groups.is_empty():
		return {"groups": groups, "of": of, "assign": {}}
	var totals := {}
	for a in L.owned(world, place_id):
		if a.pos == null:
			continue
		var u := room_of(defs, String(a.animal))
		if u <= 0:
			continue
		totals[a.animal] = int(totals.get(a.animal, 0)) + u
		var gi = tile_of.get(a.pos)
		if gi == null:
			continue
		var g: Dictionary = groups[gi]
		g.used += u
		g.kinds[a.animal] = int(g.kinds.get(a.animal, 0)) + 1
		g.units[a.animal] = int(g.units.get(a.animal, 0)) + u
	# Which pen each kind keeps to: most room taken first (ties by name).
	var kinds: Array = totals.keys()
	kinds.sort_custom(func(x, y): return int(totals[x]) > int(totals[y]) or (int(totals[x]) == int(totals[y]) and String(x) < String(y)))
	var assign := {}
	var claimed := {}
	for k in kinds:
		var best := -1
		var best_key := []
		for gi in groups.size():
			if claimed.has(gi):
				continue
			var g: Dictionary = groups[gi]
			var kk := [int(g.units.get(k, 0)), int(g.room), -gi]
			if best < 0 or kk > best_key:
				best = gi
				best_key = kk
		if best < 0:   # every pen claimed: the one holding most of it
			for gi in groups.size():
				var g: Dictionary = groups[gi]
				var kk := [int(g.units.get(k, 0)), int(g.room) - int(g.used), -gi]
				if best < 0 or kk > best_key:
					best = gi
					best_key = kk
		assign[k] = best
		claimed[best] = true
	return {"groups": groups, "of": of, "assign": assign}


## The joined pen (its plan entry) a pen structure belongs to, or {}.
static func group_of(world, defs, pen: Dictionary) -> Dictionary:
	var place := String(world.map.place_at(Vector2i(int(pen.pos[0]), int(pen.pos[1]))).get("id", ""))
	if place == "":
		place = _place_near(world, pen)
	if place == "":
		return {}
	var p := plan(world, defs, place)
	var gi = p.of.get(int(pen.id))
	return p.groups[gi] if gi != null else {}


static func _place_near(world, pen: Dictionary) -> String:
	var at := Vector2i(int(pen.pos[0]), int(pen.pos[1]))
	for pl in world.map.places:
		if Places.on_outskirts(world, pl.area, at):
			return String(pl.id)
	return ""


## The pen structure a kind of a place keeps to (the first of its joined pen nearest `from`), or null.
static func kind_pen(world, defs, place_id: String, kind: String, from: Vector2i):
	var p := plan(world, defs, place_id)
	var gi = p.assign.get(kind)
	if gi == null:
		return null
	var best = null
	var best_d := 1 << 30
	for s in p.groups[gi].structs:   # (the plan's own dicts: no scan of the world's structures a minute)
		var d := Combat.dist(Vector2i(int(s.pos[0]), int(s.pos[1])), from)
		if d < best_d:
			best = s
			best_d = d
	return best


## Whether a kept animal is out of place: loose at home while its kind has a pen there, or penned
## with another kind while its own pen has room for it. (Not a led one, a sitting hen, one in a
## fight, a kind kept about the home.)
static func misplaced(world, defs, a, ctx = null) -> bool:
	if a.pos == null or not a.alive or a.ai.has("led_by") or a.ai.has("led") or a.ai.has("sitting") or a.ai.has("hitched") or not a.combat.is_empty():
		return false
	var u := room_of(defs, String(a.animal))
	if u <= 0:
		return false
	# 0.79 (speed): `ctx` (out_of_place's, one herd: one keeper) holds what is the same for each of
	# it, each worked out where the first of them reaches it, as for that one alone (the plan is a
	# memo: made no earlier than it was)
	var place: String
	if ctx != null and ctx.has("place"):
		place = ctx.place
	else:
		place = _L().place_of(world, a)
		if ctx != null:
			ctx["place"] = place
	if place == "":
		return false
	var area: Rect2i
	var p: Dictionary
	if ctx != null and ctx.has("plan"):
		area = ctx.area
		p = ctx.plan
	else:
		area = Places.area(world, place)
		p = plan(world, defs, place)
		if ctx != null:
			ctx["area"] = area
			ctx["plan"] = p
	var gi = p.assign.get(a.animal)
	if gi == null:
		return false
	var here = _L().pen_at(world, defs, a.pos)
	if here == null:
		return Places.on_outskirts(world, area, a.pos)
	var pc_home: String
	if ctx != null and ctx.has("pc_home"):
		pc_home = ctx.pc_home
	else:
		pc_home = Places.home_id(world, world.pc_entity())
		if ctx != null:
			ctx["pc_home"] = pc_home
	if place == pc_home:
		return false   # (the player's home: how its pens are shared out is the player's to say; loose ones are still seen in)
	var hgi = p.of.get(int(here.id))
	if hgi == null or hgi == gi:
		return false
	var g: Dictionary = p.groups[gi]
	var h: Dictionary = p.groups[hgi]
	if h.kinds.size() < 2 and h.kinds.has(a.animal):
		return false   # (a pen of its own kind's: it isn't out of place, only not the first choice)
	return int(g.used) + u <= int(g.room)


## The plan is worked out afresh next time it's asked (an animal led into a pen, set down in one).
static func forget(world, place_id: String) -> void:
	world._pen_plan.erase(place_id)
	world._pen_rev += 1   # 1.5 (pasture_marker): the map's marks look again


## A place's animals out of place (in id order), for `e`'s tier.
static func out_of_place(world, defs, place_id: String, tier: int) -> Array:
	var out := []
	var ctx := {}   # 0.79 (speed): one keeper's herd (see misplaced)
	for a in _L().owned(world, place_id):
		if a.tier == tier and not a.ai.has("driven") and misplaced(world, defs, a, ctx):
			out.append(a)
	return out


## How full a joined pen is, 0.. (used / room; 0 for a pen with no room).
static func fullness(g: Dictionary) -> float:
	return float(g.used) / float(g.room) if int(g.room) > 0 else 0.0


## Once a day for a place (the day's turn live, the day step): each animal in a pen over its
## room grazes room / used of its grass (`ai.crowd` thousandths); the rest have none.
static func crowd(world, defs, place_id: String) -> void:
	var L = _L()
	forget(world, place_id)   # (worked out afresh: the day step has just set them down)
	var p := plan(world, defs, place_id)
	for a in L.owned(world, place_id):
		var share := 1.0
		if a.pos != null:
			var here = L.pen_at(world, defs, a.pos)
			var gi = p.of.get(int(here.id)) if here != null else null
			if gi != null:
				var g: Dictionary = p.groups[gi]
				if int(g.used) > int(g.room):
					share = float(g.room) / float(g.used)
		if share < 1.0:
			a.ai["crowd"] = clampi(roundi(share * 1000.0), 0, 999)
		else:
			a.ai.erase("crowd")


## A kind's chance of young x this (0..1): the room left in its own pen over what one of it takes.
## 0.61: its own pen (the joined pen the kind keeps to, `plan`'s assign, where the young are set
## down), not every pen at home: a sheep pen full to its hurdles bred on while the goats' pen
## beside had room, and the lambs stood in the sheep's.
static func breed_room(world, defs, place_id: String, kind: String) -> float:
	var u := room_of(defs, kind)
	if u <= 0:
		return 1.0
	return clampf(float(room_left(world, defs, place_id, kind)) / u, 0.0, 1.0)


## 0.61: the room left for one more of `kind` at a place: in the joined pen the kind keeps to,
## or (none of it kept there yet) the roomiest; NO_LIMIT with no pen at all (loose about the home).
static func room_left(world, defs, place_id: String, kind: String) -> int:
	var p := plan(world, defs, place_id)
	if p.groups.is_empty():
		return NO_LIMIT
	var gi = p.assign.get(kind)
	if gi != null:
		var g: Dictionary = p.groups[gi]
		return maxi(0, int(g.room) - int(g.used))
	var most := 0
	for g in p.groups:
		most = maxi(most, int(g.room) - int(g.used))
	return most


## 0.61: the pen structure a newcomer of `kind` is set down in: its kind's pen; none of it kept
## yet, the roomiest (room_left's), its pen nearest `from`; null with no pen at home.
static func pen_for(world, defs, place_id: String, kind: String, from: Vector2i):
	var mine = kind_pen(world, defs, place_id, kind, from)
	if mine != null:
		return mine
	var p := plan(world, defs, place_id)
	var best := -1
	var most := -NO_LIMIT
	for gi in p.groups.size():
		var left: int = int(p.groups[gi].room) - int(p.groups[gi].used)
		if left > most:
			best = gi
			most = left
	if best < 0:
		return _L().nearest_pen(world, defs, Places.area(world, place_id), from)
	var out = null
	var bd := 1 << 30
	for s in p.groups[best].structs:
		var d := Combat.dist(Vector2i(int(s.pos[0]), int(s.pos[1])), from)
		if d < bd:
			out = s
			bd = d
	return out


# --- wanting another pen ---------------------------------------------------------------------

## A household's want of another pen: {u, type, at, why ("crowded"|"kinds"), group} or {}.
## Never at the player's home (the player's to build), nor while a pen is planned at home.
static func want(world, defs, place_id: String, home: Rect2i) -> Dictionary:
	if place_id == "" or place_id == Places.home_id(world, world.pc_entity()) or home.size == Vector2i.ZERO:
		return {}
	var p := plan(world, defs, place_id)
	if p.groups.is_empty():
		return {}
	for pl in world.plans:
		if _L().is_pen(defs, pl) and Places.on_outskirts(world, home, Vector2i(int(pl.pos[0]), int(pl.pos[1]))):
			return {}
	var type := "pen"
	for gi in p.groups.size():
		var g: Dictionary = p.groups[gi]
		if fullness(g) >= CROWDED_AT:
			var at := site(world, defs, home, p, gi, true)
			if at.x >= 0:
				return {"u": clampf(0.3 + 0.3 * (fullness(g) - CROWDED_AT), 0.3, 0.6), "type": type, "at": [at.x, at.y], "why": "crowded", "group": gi}
	var spare: bool = p.groups.any(func(g): return g.kinds.is_empty())
	if not spare:
		for gi in p.groups.size():
			if p.groups[gi].kinds.size() >= 2:
				var at := site(world, defs, home, p, gi, false)
				if at.x >= 0:
					return {"u": 0.35, "type": type, "at": [at.x, at.y], "why": "kinds", "group": gi}
	return {}


## Where a new pen goes: sharing an edge with the joined pen `gi` (`join`: the room adds to
## it), else apart from every pen (a pen of its own), nearest the pens; at home or on its
## outskirts, where a pen may stand. (-1, -1) if nowhere. 1.5 (pasture_ground): better ground draws it,
## SITE_LEAN more pasture for each tile further off (a meadow two tiles on over plain grass at hand).
static func site(world, defs, home: Rect2i, p: Dictionary, gi: int, join: bool) -> Vector2i:
	var L = _L()
	var Building = Lazy.l("res://sim/systems/building.gd")
	var fp: Array = defs.get_def("structures", "pen").footprint
	var size := Vector2i(int(fp[0]), int(fp[1]))
	var mine := []
	var all := []
	for g in p.groups:
		for s in g.structs:
			all.append(L._rect(defs, s))
			if g == p.groups[gi]:
				mine.append(L._rect(defs, s))
	var cands := []
	if join:
		for r in mine:
			for off in [Vector2i(-size.x, 0), Vector2i(r.size.x, 0), Vector2i(0, -size.y), Vector2i(0, r.size.y)]:
				cands.append(r.position + off)
	else:
		var look := Rect2i(mine[0].position - Vector2i(SITE_LOOK, SITE_LOOK), mine[0].size + Vector2i(2 * SITE_LOOK, 2 * SITE_LOOK))
		for y in range(look.position.y, look.end.y):
			for x in range(look.position.x, look.end.x):
				cands.append(Vector2i(x, y))
	var mid: Vector2i = mine[0].get_center()
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	var most := 0   # (the best any ground could give: a site too far off for even that isn't looked at)
	for t in defs.ids("terrain"):
		most = maxi(most, ground_gives(defs, t))
	most = pen_room(defs, {"type": "pen"}) * most / 100
	for at in cands:
		var r := Rect2i(at, size)
		if not Places.on_outskirts(world, home, at) or not Places.on_outskirts(world, home, r.end - Vector2i.ONE):
			continue
		if not join and all.any(func(o): return L._share_edge(r, o) or o.intersects(r.grow(1))):
			continue   # (apart: not joined to, nor hard against, another pen)
		var d := Combat.dist(r.get_center(), mid) * SITE_LEAN
		if d - most >= best_d:
			continue
		d -= pasture_on(world, defs, "pen", at)   # (all plain grass: the nearest, as before)
		if d >= best_d:
			continue
		if Building.placement_problem(world, defs, "pen", at) != "" or _on_path(world, r) or _on_meeting(world, r, Lazy.l("res://sim/systems/priorities.gd").meet_mid(world, home)):
			continue
		best = at
		best_d = d
	return best


## 0.93: a pen keeps off the village's meeting place too (Priorities.MEET_KEEP).
static func _on_meeting(world, r: Rect2i, mid: Vector2i) -> bool:
	var Pri = Lazy.l("res://sim/systems/priorities.gd")
	for dy in r.size.y:
		for dx in r.size.x:
			if Pri._meeting(world, r.position + Vector2i(dx, dy), mid):
				return true
	return false


static func _on_path(world, r: Rect2i) -> bool:
	for dy in r.size.y:
		for dx in r.size.x:
			if world.map.terrain_at(r.position + Vector2i(dx, dy)) == "path":
				return true
	return false


# --- 1.5 (pasture_marker): a pen read, for the screen ------------------------------------------

## A joined pen as it stands now: {used, given, plain (what it would give on plain grass), kinds: {kind:
## count}, pens: how many, structs}. Read afresh and kept nowhere, so looking at a pen never changes
## when a household next takes stock of its own (`plan`).
static func reading(world, defs, pen: Dictionary) -> Dictionary:
	var place := String(world.map.place_at(Vector2i(int(pen.pos[0]), int(pen.pos[1]))).get("id", ""))
	if place == "":
		place = _place_near(world, pen)
	if place != "":
		var p := _make(world, defs, place)
		var gi = p.of.get(int(pen.id))
		if gi != null:
			return _read(defs, p.groups[gi])
	var structs: Array = _L().pen_group(world, defs, pen)   # (a pen of no village's: only what it gives)
	var g := {"structs": structs, "pens": structs.map(func(s): return int(s.id)), "room": 0, "used": 0, "kinds": {}}
	for s in structs:
		g.room += pasture_of(world, defs, s)
	return _read(defs, g)


static func _read(defs, g: Dictionary) -> Dictionary:
	var plain := 0
	for s in g.structs:
		plain += pen_room(defs, s)
	return {"used": int(g.used), "given": int(g.room), "plain": plain, "kinds": g.kinds, "pens": g.pens.size(), "structs": g.structs}


## Every joined pen with a pen of it in `area`: [{at: its middle (in tiles), used, given, id}], in the
## world's order: one for pens side by side. Each village's pens are read once.
static func marks(world, defs, area: Rect2i) -> Array:
	var L = _L()
	var out := []
	var seen := {}
	var read := {}   # place -> its pens as they stand
	for s in L.pens(world, defs):
		if seen.has(int(s.id)) or not L._rect(defs, s).intersects(area):
			continue
		var place := String(world.map.place_at(Vector2i(int(s.pos[0]), int(s.pos[1]))).get("id", ""))
		if place == "":
			place = _place_near(world, s)
		if place != "" and not read.has(place):
			read[place] = _make(world, defs, place)
		var gi = read[place].of.get(int(s.id)) if place != "" else null
		var r: Dictionary = _read(defs, read[place].groups[gi]) if gi != null else reading(world, defs, s)
		for ps in r.structs:
			seen[int(ps.id)] = true
		out.append({"at": middle(defs, r.structs), "used": r.used, "given": r.given, "id": L.group_id(world, defs, s)})
	return out


## The middle of a joined pen, in tiles: of all its ground, or (pens round a corner, whose middle lies
## outside them) of the tile of it nearest that.
static func middle(defs, structs: Array) -> Vector2:
	var L = _L()
	var sum := Vector2.ZERO
	var n := 0
	for s in structs:
		var r: Rect2i = L._rect(defs, s)
		sum += (Vector2(r.position) + Vector2(r.size) * 0.5) * r.get_area()
		n += r.get_area()
	var mid := sum / maxi(1, n)
	var best := mid
	var best_d := INF
	for s in structs:
		var r: Rect2i = L._rect(defs, s)
		if Rect2(r).grow(0.01).has_point(mid):
			return mid
		for dy in r.size.y:
			for dx in r.size.x:
				var c := Vector2(r.position + Vector2i(dx, dy)) + Vector2(0.5, 0.5)
				if c.distance_squared_to(mid) < best_d:
					best = c
					best_d = c.distance_squared_to(mid)
	return best


# --- words --------------------------------------------------------------------------------

## A pen in a line or two (an animal's sheet).
static func words(world, defs, pen: Dictionary) -> String:
	var r := reading(world, defs, pen)
	var bits := PackedStringArray([used_words(r), held_words(defs, r), state_words(r)])
	var out := PackedStringArray()
	for b in bits:
		if b != "":
			out.append(b)
	return " ".join(out)


## "18 of 24 pasture used."
static func used_words(r: Dictionary) -> String:
	return "%d of %d pasture used." % [int(r.used), int(r.given)]


## "In it: 3 goats and 6 hens."
static func held_words(defs, r: Dictionary) -> String:
	var held := PackedStringArray()
	var ks: Array = r.kinds.keys()
	ks.sort()
	for k in ks:
		var n := int(r.kinds[k])
		held.append("%d %s" % [n, _L().label(defs, k).to_lower() if n == 1 else _L().plural(defs, k).to_lower()])
	return "In it: %s." % Words.and_list(held) if not held.is_empty() else "Empty."


static func over(r: Dictionary) -> bool:
	return int(r.used) > int(r.given)


## What a pen over its pasture, or at it, means for what's in it ("" with some to spare).
static func state_words(r: Dictionary) -> String:
	if over(r):
		return "Over its pasture: they share the grass, eat hay and grain for the rest, and have no young."
	if int(r.used) == int(r.given):
		return "Full: no young until there's more pasture."
	return ""


## "A hen takes 1, a goat, pig, or sheep 4, and a cow 8."
static func takes_words(defs) -> String:
	var by := {}
	for k in kinds(defs):
		var u := room_of(defs, k)
		by[u] = by.get(u, []) + [_L().label(defs, k).to_lower()]
	var us: Array = by.keys()
	us.sort()
	var parts := PackedStringArray()
	for u in us:
		parts.append("a %s %s%d" % [Words.or_list(by[u]), "takes " if parts.is_empty() else "", u])
	var out := Words.and_list(parts)
	return out.substr(0, 1).to_upper() + out.substr(1) + "."


## The kinds kept in pens, by what each takes, least first.
static func kinds(defs) -> Array:
	var out: Array = defs.ids("animals").filter(func(k): return defs.get_def("animals", k).has("livestock") and room_of(defs, k) > 0)
	out.sort_custom(func(a, b): return room_of(defs, a) < room_of(defs, b) or (room_of(defs, a) == room_of(defs, b) and String(a) < String(b)))
	return out


## Which ground gives more: "more on meadow, and most on fescue meadow".
static func rich_words(defs) -> String:
	var ids: Array = defs.ids("terrain").filter(func(t): return ground_gives(defs, t) > 100)
	ids.sort_custom(func(a, b): return ground_gives(defs, a) < ground_gives(defs, b))
	var names: Array = ids.map(func(t): return String(defs.get_def("terrain", t).label).to_lower())
	if names.size() < 2:
		return "more on %s" % names[0] if not names.is_empty() else "the same on any other"
	return "more on %s, and most on %s" % [Words.and_list(names.slice(0, -1)), names[-1]]
