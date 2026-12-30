extends RefCounted
## 1.5 Farming (cart_bridges; the designer: "let's also prevent oxcarts from crossing fords. If you want
## to trade with villages across fords, build a bridge - and make sure NPC villages build bridges if they
## need them"): a village bridges the stream that keeps its carts from somewhere worth trading with.
##
## Driven by: a surplus too big for a handcart (goods nobody at home needs, `spare_kg`) and a village
## worth dealing with that no cart can reach for a stream (Ways' `stop` ford or water, and where).
## Over-optimised: every bridge is hands away from the fields for days, and what is felled, cut, and
## quarried for it comes off the ground beside it (Land's rounds).
##
##  - **Where**: Ways' own spot, open water beside the ford (`Ways._wet_way`): the ford stays as it is
##    for walkers, and nothing has to be broken up. A bridge begun and left is taken up again.
##  - **Who**: a work party (systems/parties.gd, the same trip, `to` "bridge:x,y"), led by someone who
##    can lay one (Plans.place_refusal). The player's band has the same row (Talk → Band → Work party)
##    for a stream between home and anywhere, and needs one among it who can lay a bridge.
##  - **What of**: the best the layer can build whose materials are at home or to be had by the spot
##    (`type_for`). What is at home goes along as kit (`kit`), carts and all; the rest is cut and
##    quarried on the spot, then each section is supplied and built from the bank out.
##  - **How long**: until it stands, or STAY_HOURS; off the screen by the numbers (`toil`), the same
##    work an hour at a time.
##
## State, whole numbers and words: the trip's `br` (the kind) and `mat` {item: still to bring from home};
## the plans are Bridges' own. Ties and cost: Ways (nothing is searched for here: it reads the rows
## measured in the night), Bridges, Building, Supply's gatherers, bands. A look at a few rows for a
## village whose turn it is (Parties.npc_day).

const Lazy := preload("res://sim/core/lazy.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Building := preload("res://sim/systems/building.gd")

const BRIDGES := "res://sim/systems/bridges.gd"
const AI := "res://sim/systems/ai.gd"
const PRE := "bridge:"
const WHAT := "bridge"
const STAY_HOURS := 60        # at the spot at most: then home, and another party may finish it
const NEAR := 60              # tiles from the spot its materials are gathered within
const LOAD := 8               # of a material, cut before it's carried to the bridge...
const AT_HAND := 8            # ...with more this near
const LOOK := 8               # tiles along a stream from where a way meets it that a bridge is thought of
const NONE := {}
const NO_LIST := []


static func is_bridge(to: String) -> bool:
	return to.begins_with(PRE)


static func at_of(to: String) -> Vector2i:
	var xy := to.trim_prefix(PRE).split(",")
	return Vector2i(int(xy[0]), int(xy[1])) if xy.size() == 2 else Vector2i(-1, -1)


# --- where ---------------------------------------------------------------------------------------

## The bridge plan under way at `at`, or, that tile of it built, the next still to build of the same
## bridge; null when there's none.
static func begun(world, defs, at: Vector2i):
	var pl = _plan(world, defs, at)
	if pl != null or not world._bridge_at.has(at):
		return pl
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var q: Vector2i = at + d
		while world._bridge_at.has(q):
			q += d
		pl = _plan(world, defs, q)
		if pl != null:
			return pl
	return null


static func _plan(world, defs, at: Vector2i):
	var pl = Building.plan_at(world, defs, at)
	return pl if pl != null and Lazy.l(BRIDGES).is_bridge(defs, String(pl.type)) else null


## Whether a bridge can stand at `at`: one begun, or room for one.
static func can_stand(world, defs, at: Vector2i) -> bool:
	if begun(world, defs, at) != null:
		return true
	var B = Lazy.l(BRIDGES)
	return B.kinds(defs).any(func(k): return B.problem(world, defs, k, at) == "")


## Where on a stream a bridge would take a cart over: `run` the water a way crosses it by, `near` and `far`
## the ground either side. The nearest tile to it, within LOOK, whose bridge ends on ground a cart can come
## to it by and leave it by; (-1, -1) none.
static func spot(world, defs, run: Array, near: Vector2i, far: Vector2i) -> Vector2i:
	for q: Vector2i in run:
		if begun(world, defs, q) != null:
			return q
	var B = Lazy.l(BRIDGES)
	var sides := [_round_about(world, near), _round_about(world, far)]
	var tries := []
	var c: Vector2i = run[0]
	for dy in range(-LOOK, LOOK + 1):
		for dx in range(-LOOK, LOOK + 1):
			var q := c + Vector2i(dx, dy)
			if B.water(world, q):
				tries.append(q)
	tries.sort_custom(func(p, q):
		var dp: int = absi(p.x - c.x) + absi(p.y - c.y)
		var dq: int = absi(q.x - c.x) + absi(q.y - c.y)
		return dp < dq or (dp == dq and (p.y < q.y or (p.y == q.y and p.x < q.x))))
	for q: Vector2i in tries:
		for k in B.kinds(defs):
			var sp: Dictionary = B.span(world, defs, k, q)
			if not sp.has("tiles"):
				continue
			var d := Vector2i(1, 0) if String(sp.axis) == "x" else Vector2i(0, 1)
			var lo: Vector2i = sp.tiles[0]
			var hi: Vector2i = sp.tiles[0]
			for t: Vector2i in sp.tiles:
				lo = Vector2i(mini(lo.x, t.x), mini(lo.y, t.y))
				hi = Vector2i(maxi(hi.x, t.x), maxi(hi.y, t.y))
			if (sides[0].has(lo - d) and sides[1].has(hi + d)) or (sides[1].has(lo - d) and sides[0].has(hi + d)):
				return q
	return Vector2i(-1, -1)


## The ground a cart can get to from `from` without going far: {tile: true}.
static func _round_about(world, from: Vector2i) -> Dictionary:
	var Ways = Lazy.l("res://sim/systems/ways.gd")
	var out := {from: true}
	var queue := [from]
	var i := 0
	while i < queue.size():
		var p: Vector2i = queue[i]
		i += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if out.has(q) or absi(q.x - from.x) > 2 * LOOK or absi(q.y - from.y) > 2 * LOOK or Ways.cart_bar(world, q) != "":
				continue
			out[q] = true
			queue.append(q)
	return out


## The streams between `home` and other villages a cart can't cross: [{at, bank, to: [ids]}], as
## measured (Ways), `bank` the ground to work it from.
static func barred(world, defs, home: String) -> Array:
	var Ways = Lazy.l("res://sim/systems/ways.gd")
	var out := []
	var by := {}
	if home == "" or not world.place_ids.has(home):
		return out
	for p in world.map.places:
		var o := String(p.id)
		if o == home or not world.place_ids.has(o):
			continue
		var w: Array = Ways.way(world, home, o)
		if w.size() < 6 or int(w[1]) >= 0 or not String(w[3]) in ["ford", "water"]:
			continue
		var at := Vector2i(int(w[4]), int(w[5]))
		if by.has(at):
			by[at].to.append(o)
			continue
		if not can_stand(world, defs, at):
			continue
		var bank := bank_of(world, defs, home, at)
		if bank.x < 0:
			continue
		by[at] = {"at": at, "bank": bank, "to": [o]}
		out.append(by[at])
	return out


## The bank a bridge at `at` is worked from: the end of its span nearer home.
static func bank_of(world, defs, home: String, at: Vector2i) -> Vector2i:
	var mid: Vector2i = Places.area(world, home).get_center()
	var pl = begun(world, defs, at)
	var tiles := []
	if pl != null:
		tiles = sections(world, pl).map(func(s): return Vector2i(int(s.pos[0]), int(s.pos[1])))
	else:
		var B = Lazy.l(BRIDGES)
		for k in B.kinds(defs):
			var sp: Dictionary = B.span(world, defs, k, at, mid)
			if sp.has("tiles"):
				tiles = sp.tiles
				break
	var best := Vector2i(-1, -1)
	for t: Vector2i in tiles:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = t + d
			if world.map.walkable(q) and world.structure_at(q) == null and (best.x < 0 or (q - mid).length_squared() < (best - mid).length_squared()):
				best = q
	return best


static func sections(world, pl) -> Array:
	if pl == null:
		return NO_LIST
	return Lazy.l(BRIDGES).sections_left(world, int(pl.get("span", -1))) if pl.has("span") else [pl]


## Parties.targets' rows: the streams between home and other villages, for someone whose household has
## anyone who can lay a bridge.
static func targets(world, defs, e, home: String) -> Array:
	var out := []
	var C = Lazy.l("res://sim/systems/combat.gd")
	var rows := barred(world, defs, home)
	if rows.is_empty():
		return out
	var folk: Array = Places.members(world, home)
	for r in rows:
		if begun(world, defs, r.at) == null and layer(world, defs, folk) == null:
			continue
		if C.dist(Places.area(world, home).get_center(), r.at) > Lazy.l("res://sim/systems/parties.gd").REACH:
			continue
		out.append({"to": "%s%d,%d" % [PRE, r.at.x, r.at.y], "nm": "the crossing on the way to %s" % Places.label(world, String(r.to[0])),
				"x": r.bank.x, "y": r.bank.y, "d": C.dist(e.pos, r.bank), "what": WHAT, "for": r.to})
	return out


# --- who -----------------------------------------------------------------------------------------

## The best at building among `folk` who can lay a bridge of any kind, or null.
static func layer(_world, defs, folk: Array):
	var Plans = Lazy.l("res://sim/systems/plans.gd")
	var kinds: Array = Lazy.l(BRIDGES).kinds(defs)
	var best = null
	for m in folk:
		if m == null or not m.alive or not kinds.any(func(k): return Plans.place_refusal(defs, m, k) == ""):
			continue
		if best == null or float(m.skills.get("construction", 0.0)) > float(best.skills.get("construction", 0.0)):
			best = m
	return best


## The goods at `pid` nobody there needs, in kg.
static func spare_kg(world, defs, pid: String) -> float:
	var Trip = Lazy.l("res://sim/systems/trip.gd")
	var area: Rect2i = Places.area(world, pid)
	var heads: int = Places.members(world, pid).size()
	var spare: float = Places.food_at(world, defs, area) - heads * Lazy.l("res://sim/systems/raids.gd").per_day_food(defs) * Trip.FOOD_KEEP_DAYS
	var have := {}
	for st in Places.stock_from(world, defs, area):
		have[String(st.item)] = int(have.get(String(st.item), 0)) + int(st.qty)
	var kg := 0.0
	for item in have:
		kg += Trip.beyond_use(defs, item, int(have[item]), heads, spare) * float(defs.get_def("items", item).weight)
	return kg


## What a handcart takes to market, in kg.
static func handcart_kg(defs) -> float:
	return float(defs.config.person.carry_weight) * float(defs.get_def("items", "handcart").get("carry_mult", 1.0) if defs.has("items", "handcart") else 1.0)


## The stream `pid` would bridge, as a target's `to` ("" none): the nearest that keeps a cart from a
## village it could trade with, while it has more to sell than a handcart takes.
static func want(world, defs, pid: String, l) -> String:
	var rows := targets(world, defs, l, pid).filter(func(t): return t.for.any(func(o): return _worth(world, pid, String(o))))
	if rows.is_empty() or spare_kg(world, defs, pid) <= handcart_kg(defs):
		return ""
	rows.sort_custom(func(a, b): return int(a.d) < int(b.d) or (int(a.d) == int(b.d) and String(a.to) < String(b.to)))
	for t in rows:
		if type_for(world, defs, l, Vector2i(int(t.x), int(t.y)), at_of(String(t.to)), Places.area(world, pid)) != "":
			return String(t.to)
	return ""


static func _worth(world, pid: String, o: String) -> bool:
	if Places.members(world, o).is_empty() or Lazy.l("res://sim/systems/culture.gd").feuding(world, pid, o):
		return false
	return Lazy.l("res://sim/systems/ways.gd").between(world, pid, o) <= Lazy.l("res://sim/systems/rounds.gd").REACH


# --- what of -------------------------------------------------------------------------------------

## The kind `l` would lay at `at`: the one begun there, else the best they can whose every material is at
## home or to be had by the spot; "" none.
static func type_for(world, defs, l, bank: Vector2i, at: Vector2i, area: Rect2i) -> String:
	var pl = begun(world, defs, at)
	if pl != null:
		return String(pl.type)
	var B = Lazy.l(BRIDGES)
	for k in B.kinds(defs):
		if l == null or Lazy.l("res://sim/systems/plans.gd").place_refusal(defs, l, k) != "":
			continue
		var sp: Dictionary = B.span(world, defs, k, at)
		if not sp.has("tiles"):
			continue
		var ok := true
		for inp in defs.get_def("structures", k).build.inputs:
			if Places.count_at(world, defs, area, String(inp.item)) < int(inp.qty) * sp.tiles.size() and source(world, defs, l, String(inp.item), bank).is_empty():
				ok = false
				break
		if ok:
			return k
	return ""


## Where `e` would gather `item` near `bank`: {pid, spot}, {} nowhere.
static func source(world, defs, e, item: String, bank: Vector2i) -> Dictionary:
	var ai = Lazy.l(AI)
	for pid in Lazy.l("res://sim/systems/supply.gd").gatherers(defs, item):
		if not ai.could_do(world, defs, e, String(pid)):
			continue
		var tag := String(defs.get_def("processes", pid).get("requires", NONE).get("terrain_tag", ""))
		if tag == "" or tag == "ford":   # (never the ford itself)
			continue
		var spot: Vector2i = ai._nearest_tag_spot(world, defs, bank, tag, String(pid))
		if spot.x < 0:   # (they came for this: further than anyone goes from home for a few poles)
			spot = ai._search_tag_spot(world, bank, tag, String(pid), NEAR)
		if spot.x >= 0 and Lazy.l("res://sim/systems/combat.gd").dist(spot, bank) <= NEAR:
			return {"pid": String(pid), "spot": spot}
	return NONE


## The party's word as it sets out: what kind, and what of its materials home could give.
static func ready_trip(world, defs, tr: Dictionary, people: Array) -> void:
	var at := at_of(String(tr.to))
	var l = layer(world, defs, people)
	var k := type_for(world, defs, l, Vector2i(int(tr.x), int(tr.y)), at, Places.area(world, String(tr.get("p", ""))) if world.place_ids.has(String(tr.get("p", ""))) else Rect2i())
	if k == "":
		return
	tr["br"] = k
	tr["mat"] = missing(world, defs, at, k)


## What a bridge of `k` at `at` still wants, whole: {item: n}.
static func missing(world, defs, at: Vector2i, k: String) -> Dictionary:
	var out := {}
	var pl = begun(world, defs, at)
	if pl != null:
		for s in sections(world, pl):
			var m: Dictionary = Building.missing(defs, s)
			for item in m:
				out[item] = int(out.get(item, 0)) + int(m[item])
		return out
	var n: int = Lazy.l(BRIDGES).span(world, defs, k, at).get("tiles", NO_LIST).size()
	for inp in defs.get_def("structures", k).build.inputs:
		out[String(inp.item)] = int(inp.qty) * n
	return out


## TripKit: what `e` takes of it from the stores at home (`take` moves up to n into their pack).
static func kit(tr: Dictionary, take: Callable) -> void:
	var mat: Dictionary = tr.get("mat", NONE)
	for item in mat.keys():
		var t := int(take.call(String(item), int(mat[item])))
		if t > 0:
			mat[item] = int(mat[item]) - t
		if int(mat[item]) <= 0:
			mat.erase(item)


# --- there ---------------------------------------------------------------------------------------

## Laid by the best builder of the band, from the bank they work. "" or why not.
static func lay(world, defs, tr: Dictionary, people: Array) -> String:
	var at := at_of(String(tr.to))
	if begun(world, defs, at) != null:
		return ""
	var l = layer(world, defs, people)
	if l == null:
		return "Nobody here can lay a bridge."
	var k := String(tr.get("br", ""))
	if k == "" or Lazy.l("res://sim/systems/plans.gd").place_refusal(defs, l, k) != "":
		k = type_for(world, defs, l, Vector2i(int(tr.x), int(tr.y)), at, Rect2i())
	if k == "":
		return "There's nothing here to build one of."
	return Lazy.l(BRIDGES).place(world, defs, k, at, int(l.id), Vector2i(int(tr.x), int(tr.y)))


static func done(world, defs, at: Vector2i) -> bool:
	return world._bridge_at.has(at) and begun(world, defs, at) == null


## The section to work now (from the bank out), or null.
static func section(world, defs, at: Vector2i):
	var B = Lazy.l(BRIDGES)
	for s in sections(world, begun(world, defs, at)):
		if B.workable(world, defs, s):
			return s
	return null


## Whether nothing more can be done there: something wanted that none of them carries and none can get.
static func stuck(world, defs, people: Array, tr: Dictionary) -> bool:
	var s = section(world, defs, at_of(String(tr.to)))
	if s == null:
		return true
	var miss: Dictionary = Building.missing(defs, s)
	var bank := Vector2i(int(tr.x), int(tr.y))
	for item in miss:
		if not people.any(func(m): return m.alive and (Inventory.count(m.inventory, String(item)) > 0 or not source(world, defs, m, String(item), bank).is_empty())):
			return true
	return false


## The bubble: a minute of one of the band's there. True while they're at it.
static func minute(world, defs, e, tr: Dictionary, band: Array = []) -> bool:
	var s = section(world, defs, at_of(String(tr.to)))
	if s == null:
		return false
	var Commands = Lazy.l("res://sim/core/commands.gd")
	var ai = Lazy.l(AI)
	var miss: Dictionary = Building.missing(defs, s)
	if e.action != null and e.action.type == "build":
		return true
	if e.action != null and e.action.type == "work":
		var outs: Array = defs.get_def("processes", String(e.action.get("process", ""))).get("outputs", NO_LIST)
		if outs.any(func(o): return Inventory.count(e.inventory, String(o.item)) < int(miss.get(String(o.item), 0))):
			return true
		e.action = null   # (enough of it, or none wanted now)
	if e.action != null and e.action.type == "walk":
		return true
	var got := false
	for item in miss:
		got = got or Inventory.count(e.inventory, String(item)) > 0
	var bank := Vector2i(int(tr.x), int(tr.y))
	if got:   # (a load before the walk back, while there's more of it at hand)
		for item in miss:
			var n := Inventory.count(e.inventory, String(item))
			var all: int = band.reduce(func(sum, m): return sum + Inventory.count(m.inventory, String(item)), 0)
			if n <= 0 or n >= mini(int(miss[item]), LOAD) or all >= int(miss[item]):   # (enough between them)
				continue
			var more := source(world, defs, e, String(item), e.pos)
			if not more.is_empty() and Lazy.l("res://sim/systems/combat.gd").dist(more.spot, e.pos) <= AT_HAND:
				if Commands.apply(world, defs, {"type": "work", "process": more.pid, "repeat": true, "who": e.id, "ai": true}) != "":
					ai._walk(world, defs, e, more.spot)
				if e.action != null:   # (none to be got to, over the water: with what they have, then)
					return true
	if not got and not miss.is_empty():
		for item in miss:
			var src := source(world, defs, e, String(item), bank)
			if src.is_empty():
				continue
			if Commands.apply(world, defs, {"type": "work", "process": src.pid, "repeat": true, "who": e.id, "ai": true}) != "":
				ai._walk(world, defs, e, src.spot)
			return true
		return false
	if Building.beside_plan(defs, s, e):
		Commands.apply(world, defs, {"type": "build", "plan": int(s.id), "who": e.id, "ai": true})   # (brings what they carry; builds once it is all there)
	else:
		var to: Vector2i = Places.free_beside(world, Rect2i(int(s.pos[0]), int(s.pos[1]), 1, 1), e.pos, true)
		ai._walk(world, defs, e, to if to.x >= 0 else bank)
	return true


## By the numbers: up to `hours` of the band's work there, an hour at a time, `stores` the stacks at home
## they may draw on too. True when the bridge stands.
static func toil(world, defs, party: Array, tr: Dictionary, hours: int, stores: Array = []) -> bool:
	var at := at_of(String(tr.to))
	if not done(world, defs, at) and lay(world, defs, tr, party) != "":
		return false
	var Tiers = Lazy.l("res://sim/systems/tiers.gd")
	var bank := Vector2i(int(tr.x), int(tr.y))
	for h in hours:
		var any := false
		for m in party:
			var s = section(world, defs, at)
			if s == null:
				return done(world, defs, at)
			if not m.alive:
				continue
			m.pos = bank
			var miss: Dictionary = Building.missing(defs, s)
			if not miss.is_empty():
				Building.deliver(world, defs, m, s, stores)
				miss = Building.missing(defs, s)
			if miss.is_empty():
				Tiers._labour(world, defs, m, int(s.id))
				any = true
				continue
			for item in miss:
				var src := source(world, defs, m, String(item), bank)
				if src.is_empty():
					continue
				Tiers._work_hour(world, defs, m, String(src.pid), src.spot, false)
				any = true
				break
		if not any:
			break
	return done(world, defs, at)
