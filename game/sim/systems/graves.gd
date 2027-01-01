extends RefCounted
## Graves (0.45). Playtest: "Need to be able to turn corpses into headstones using stone. Then
## just move the text on their corpse onto the headstone and have that appear when you tap it"
## and, after a century's skip: "OH GOD SO MANY CORPSES... the gravestones need to be moveable
## otherwise all the gravestones will be in the houses."
##
## - Burying is a household chore (playtest: "make digging graves a chore and make sure by default
##   gravestones get moved outside and to roughly the same location somewhere a little bit away
##   from stuff"). At the day's turn after a death (`day`), the household it belonged to (else the
##   place it lies near) lays a plan for a grave (`grave: true` in the data: a headstone when its
##   stores hold the stone, delivered to the plan at once; else a wooden marker, which takes only
##   work) in its burial ground, carrying `of` (the body) and `home` (the place: it lies outside
##   the home's area). It is then a chore like the others: on the chore board ("Bury Maud",
##   ChoreList), claimed and built by the household (AI option `build` at BURY_SCORE, the claim
##   `plan:<id>`), and the player can work on it from Do beside it, or ask someone to see to it.
##   Finished (`Building.add_labour` -> `rest`), the structure carries `of`, the body leaves the
##   map (`pos` null, `ai.grave` = the grave's id) and what it carried goes home. Tapping the
##   grave tells what tapping the body did. Whoever held them dear is eased by it (a moodlet).
## - The burial ground: one per place (`ground_slot`, kept on the place's entity as `graves_at`,
##   `graves_rows`, `graves_dir`): a block of open ground (grass or meadow, or 0.97 plain woods:
##   not a path, a field, a pen, or water: `ground_fits`) clear of the village as it stands, CLEAR tiles from any building, near its
##   edge; graves in rows a tile apart. 0.48: chosen whole, kept clear of building, grown by more
##   blocks when full; older worlds' grounds that ran into the village moved (see below).
## - The player can lay someone to rest too (`lay_to_rest {body, marker}`, beside the body: their
##   stone goes onto the plan) or all the dead around a place at once (`see_to_dead`): the plans
##   go to the burial ground in the same way.
## - Skipping (the day step) has no chores: a household buries its dead at once, in the ground. A
##   plan unfinished STALE_DAYS after the death is finished by the household (nobody lies about).
##   A body nobody can see to is left to the wild after WILD_DAYS (never one lying at the
##   player's home: that is the player's to see to).
## - Moving (`pick_up {structure}` beside a movable structure; `set_down` where you stand): the
##   structure is carried whole in `ai.carrying` (whole numbers and words: no format change)
##   and walking is slower for it.
## Which dead are waiting is kept on the homestead entity (`graves_seen`: obituaries read so
## far; `unburied`: ids), so the day's work is a handful of ids, not every entity.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")

const LAY_AFTER_HOURS := 6     # a household lays a grave for its dead at the first day's turn at least this long after
const BURY_AFTER_DAYS := 3     # dead this long (in the day step: buried at once by then; live: the chore is late)
const STALE_DAYS := 5          # a grave still unfinished this long after the death is finished by the household
const BURY_SCORE := 0.36       # AI: laying the dead to rest (above the day's chores and a want, below a pressing need)
const CLEAR := 3               # tiles kept clear of any building around a burial ground
const WILD_DAYS := 20          # nobody near to see to them: the land takes them
const REACH := 16              # a body this far outside a place's area is that place's to see to
const COLS := 5                # a burial ground's rows: this many graves a row, a tile apart, a tile between rows (BLOCK_ROWS below)
const MOURN_REGARD := 15.0     # who held the dead at least this dear is eased by the burial
const REST_MOOD := 4.0
const REST_HOURS := 24.0
const CARRY_PACE := 1.6        # walking with a grave in your arms takes this much longer


static func is_grave(defs, s) -> bool:
	return s != null and bool(defs.get_def("structures", String(s.type)).get("grave", false))


static func movable(defs, s) -> bool:
	return s != null and bool(defs.get_def("structures", String(s.type)).get("movable", false))


## The grave kinds, headstone first (as listed in the data).
static func markers(defs) -> Array:
	return defs.listed("structures").filter(func(id): return bool(defs.get_def("structures", id).get("grave", false)))


## A body that is still lying where it fell.
static func lying(e) -> bool:
	return e != null and e.kind == "person" and not e.alive and e.pos != null and not e.ai.has("restless")


## Whoever lies under a grave (null if no one: a stone raised for someone since risen).
static func buried_in(world, s):
	if s == null or not s.has("of"):
		return null
	return world.entities.get(int(s.of))


## The grave someone lies in, or null.
static func grave_of(world, e):
	if e == null or not e.ai.has("grave"):
		return null
	var gid := int(e.ai.grave)
	for s in world.structures:
		if int(s.id) == gid:
			return s
	for id in world.entity_ids():   # being carried
		var c = world.entities[id].ai.get("carrying")
		if c is Dictionary and int(c.get("id", -1)) == gid:
			return c
	return null


## Bodies lying beside `e` (within a tile), nearest id first.
static func bodies_beside(world, e) -> Array:
	var out := []
	if e.pos == null:
		return out
	for id in world.entity_ids():
		var o = world.entities[id]
		if o != e and lying(o) and maxi(absi(o.pos.x - e.pos.x), absi(o.pos.y - e.pos.y)) <= 1:
			out.append(o)
	return out


## The plan being raised over `body_id`, or null.
static func plan_for(world, body_id: int):
	for pl in world.plans:
		if int(pl.get("of", -1)) == body_id:
			return pl
	return null


## How many of `item` `e` has to hand: carried, and in the stores and piles beside them (not
## another household's: Theft).
static func at_hand(world, defs, e, item: String) -> int:
	var n := Inventory.count(e.inventory, item)
	for s in world.structures:
		if not s.has("storage") or e.pos == null:
			continue
		var fp: Array = defs.get_def("structures", s.type).footprint
		if Rect2i(s.pos[0], s.pos[1], fp[0], fp[1]).grow(1).has_point(e.pos) and Lazy.l("res://sim/systems/theft.gd").owner(world, defs, s, e) == "":
			n += Inventory.count(s.storage, item)
	return n


## Why `e` can't lay `body` to rest under a `marker` ("" if they can).
static func lay_refusal(world, defs, e, body, marker: String, here := false) -> String:
	if body == null or body.kind != "person":
		return "Lay whom to rest?"
	if body.alive:
		return "%s is alive." % body.name
	if body.pos == null:
		return "%s is already laid to rest." % body.name
	if e.pos == null or maxi(absi(body.pos.x - e.pos.x), absi(body.pos.y - e.pos.y)) > 1:
		return "Stand beside %s first." % body.name
	var d: Dictionary = defs.get_def("structures", marker)
	if not bool(d.get("grave", false)):
		return "That isn't a grave marker."
	var begun = plan_for(world, body.id)
	if begun != null and not (here and not _beside_body(begun, body)):
		return ""   # already begun: carry on with it
	if here and begun != null:
		return "" if spot_near(world, defs, body.pos).x >= 0 else "There's no open ground here for a grave."   # (the one begun is moved here, its stone and work with it)
	for inp in d.build.inputs:
		var have := at_hand(world, defs, e, String(inp.item))
		if have < int(inp.qty):
			return "A %s takes %d %s: you have %d to hand." % [String(d.label).to_lower(), int(inp.qty),
					String(defs.get_def("items", String(inp.item)).label).to_lower(), have]
	if (spot_near(world, defs, body.pos) if here else default_spot(world, defs, place_near(world, body.pos), body.pos)).x < 0:
		return "There's no open ground here for a grave."
	return ""


## 0.83.3: a grave plan stands beside where the body lies (within a tile).
static func _beside_body(pl: Dictionary, body) -> bool:
	return body.pos != null and maxi(absi(int(pl.pos[0]) - body.pos.x), absi(int(pl.pos[1]) - body.pos.y)) <= 1


## The command: lays the plan (once) in the burial ground of the place the body lies near (beside
## the body out in the wild), what it takes from what `e` has to hand, and starts work on it if
## `e` stands beside it. "" on success: the work waits for them (or the household) there.
## 0.83.3 (playtest: "Corpse stuck in linden, headstone is started elsewhere. I should be able to bury
## where they lay and if I get there first it cancels the headstone."): `here`, the grave goes beside
## the body, out of any burial ground; one begun for them elsewhere is moved here, what was delivered
## to it and the work done with it (nothing lost, nothing made twice).
static func lay(world, defs, e, body, marker: String, here := false) -> String:
	var why := lay_refusal(world, defs, e, body, marker, here)
	if why != "":
		return why
	var Building = Lazy.l("res://sim/systems/building.gd")
	var pl = plan_for(world, body.id)
	if pl != null and here and not _beside_body(pl, body):
		var to := spot_near(world, defs, body.pos)
		if to.x < 0:
			return "There's no open ground here for a grave."
		pl.pos = [to.x, to.y]
		pl.erase("home")   # (its household's no longer: whoever stands by it, or the place it lies in)
		_off_plan(world, int(pl.id))
		world.record("grave_moved", [e.id, int(body.id)], {"plan": int(pl.id), "x": to.x, "y": to.y})
	if pl == null and here:
		var sources := [e.inventory]
		for st in world.structures:
			if st.has("storage") and e.pos != null and Rect2i(st.pos[0], st.pos[1], defs.get_def("structures", st.type).footprint[0], defs.get_def("structures", st.type).footprint[1]).grow(1).has_point(e.pos) \
					and Lazy.l("res://sim/systems/theft.gd").owner(world, defs, st, e) == "":
				sources.append(st.storage)
		pl = lay_plan(world, defs, body, marker, "", e.id, sources, true)
		if pl == null:
			return "There's no open ground here for a grave."
	if pl == null:
		var sources := [e.inventory]
		for st in world.structures:
			if st.has("storage") and e.pos != null and Rect2i(st.pos[0], st.pos[1], defs.get_def("structures", st.type).footprint[0], defs.get_def("structures", st.type).footprint[1]).grow(1).has_point(e.pos) \
					and Lazy.l("res://sim/systems/theft.gd").owner(world, defs, st, e) == "":
				sources.append(st.storage)
		pl = lay_plan(world, defs, body, marker, place_near(world, body.pos), e.id, sources)
		if pl == null:
			return "There's no open ground here for a grave."
	if not Building.beside_plan(defs, pl, e) or not Building.missing(defs, pl).is_empty():   # 0.63
		return ""
	return Building.start(world, defs, e, int(pl.id))


## Where a grave for someone lying at `near` goes by default: the burial ground of `place`, else
## open ground beside them. (-1, -1) if neither.
static func default_spot(world, defs, place: String, near: Vector2i) -> Vector2i:
	var at := ground_slot(world, defs, place) if place != "" else Vector2i(-1, -1)
	return at if at.x >= 0 else spot_near(world, defs, near)


## A plan for a `marker` over `body` at its default spot, laid for `place` (`home`, so the
## household builds it though it stands outside), what it takes delivered from `sources` (lists
## of stacks) as far as they go. The plan, or null.
static func lay_plan(world, defs, body, marker: String, place: String, by: int, sources: Array, here := false):
	var Building = Lazy.l("res://sim/systems/building.gd")
	var at := spot_near(world, defs, body.pos) if here else default_spot(world, defs, place, body.pos)
	if at.x < 0 or Building.place(world, defs, marker, at, by) != "":
		return null
	var pl: Dictionary = world.plans[-1]
	pl["of"] = int(body.id)
	if place != "":
		pl["home"] = place
	for inp in defs.get_def("structures", marker).build.inputs:
		var need := int(inp.qty)
		for stacks in sources:
			if need > 0:
				var got := int(Inventory.take(stacks, String(inp.item), need).qty)
				need -= got
				if got > 0:
					pl.delivered[String(inp.item)] = int(pl.delivered.get(String(inp.item), 0)) + got
	return pl


## Open ground for a grave at or near `p` (out of any building), nearest first; (-1, -1) if none
## within a few tiles.
static func spot_near(world, defs, p: Vector2i) -> Vector2i:
	for r in 5:
		var best := Vector2i(-1, -1)
		var best_d := 1 << 30
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q := p + Vector2i(dx, dy)
				if open_tile(world, defs, q):
					var d := dx * dx + dy * dy
					if d < best_d:
						best_d = d
						best = q
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## A tile a grave (or anything a tile square) may stand on: ground you can walk (not a bridge),
## nothing built or planned there.
static func open_tile(world, defs, q: Vector2i) -> bool:
	if not world.map.in_bounds(q) or not world.map.ground_walkable(q) or world.structure_at(q) != null:
		return false
	return Lazy.l("res://sim/systems/building.gd").plan_at(world, defs, q) == null


## Building.add_labour's last word on a grave: it stands over them now.
static func rest(world, defs, s: Dictionary, body_id: int, by: int) -> void:
	var body = world.entities.get(body_id)
	if not lying(body):
		return   # risen, or seen to another way: the stone stands with no name on it
	s["of"] = body_id
	var lay_at: Vector2i = body.pos
	body.pos = null
	body.ai["grave"] = int(s.id)
	var place := place_near(world, Vector2i(s.pos[0], s.pos[1]))
	if place == "":
		place = Places.home_id(world, body)
	_inherit(world, defs, body, lay_at)
	if body.ai.has("carrying"):
		_put_down_near(world, defs, body, lay_at)
	var pc = world.pc_entity()
	var ours: bool = by == world.pc or (pc != null and (place == Places.home_id(world, pc) or Places.home_id(world, body) == Places.home_id(world, pc)) and place != "")
	world.record("buried", ([by, body_id] if by >= 0 and by != body_id else [body_id]), {"marker": String(s.type), "grave": int(s.id), "place": place}, ours)
	for id in world.entity_ids():   # 0.45: whoever held them dear is eased by it
		var o = world.entities[id]
		if o.kind == "person" and o.alive and o.id != body_id and not o.ai.has("undead") \
				and (Social.opinion(world, o.id, body_id) >= MOURN_REGARD or (place != "" and Places.home_id(world, o) == Places.home_id(world, body) and Places.home_id(world, o) != "")):
			Social.add_moodlet(world, o, REST_MOOD, REST_HOURS, "%s laid to rest" % body.name)


## 0.69.1 (playtest: "bury without a headstone: like an animal, for bandits, hiding bodies, etc."):
## Do → Bury where they lie (`bury_body`, an hour's digging beside a body, `buries_body`). No
## plan, no marker, no burial ground: the body leaves the map where it lay (`pos` null, `ai.grave`
## -1 as the wild's taking, `ai.unmarked` 1), what it carried goes home as a grave's does (else a
## pile), and nobody is eased by it (nobody knows where). Event `buried_plain` [by, body] {place},
## not in the history. Not someone a grave is begun for (carry on with that). Villagers bury a
## band's dead this way (`_day`: a body whose home is a band's camp, lying by a village).
const UNMARKED := "unmarked"
const PLAIN_PROCESS := "bury_body"


## The bodies beside `e` that could be buried where they lie (0.83.3: a grave begun for them
## elsewhere too: burying them first gives it up, Graves.drop_plan; not one begun right beside them).
static func plain_bodies(world, e) -> Array:
	return bodies_beside(world, e).filter(func(b):
		var pl = plan_for(world, b.id)
		return pl == null or not _beside_body(pl, b))


## Why `e` can't bury a body where it lies ("" if they can).
static func plain_refusal(world, defs, e) -> String:
	if bodies_beside(world, e).is_empty():
		return "Nobody lies beside you."
	if plain_bodies(world, e).is_empty():
		return "A grave is begun for them here: carry on with it."
	return ""


## 0.83.3: a grave plan given up (the body was buried another way first, or nobody is left to finish
## it): what was delivered to it goes back to its household's stores (else a pile where it was
## laid), anyone at work on it stops, and it's gone. Recorded `plan_cancelled` {type, why}.
static func drop_plan(world, defs, pl: Dictionary, by: int, why: String) -> void:
	var at := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
	var home: Rect2i = Places.area(world, String(pl.get("home", ""))) if String(pl.get("home", "")) != "" else Rect2i()
	var Commands = Lazy.l("res://sim/core/commands.gd")
	var pile = null
	for item in pl.get("delivered", {}).keys():
		var n := int(pl.delivered[item])
		if n <= 0:
			continue
		var store = Places.store_for(world, defs, null, home, String(item)) if home.size != Vector2i.ZERO else null
		if store == null:
			if pile == null:
				pile = Commands.pile_at(world, defs, at)
				if pile == null and Commands.loose_kind(defs) != "":
					pile = world.add_structure(defs, Commands.loose_kind(defs), at)
			store = pile
		if store != null:
			Inventory.add(store.storage, String(item), n)   # (a move from the plan: the ledger stands)
	world.plans.erase(pl)
	_off_plan(world, int(pl.id))
	world.record("plan_cancelled", [by] if by >= 0 else [], {"type": String(pl.type), "why": why})


## Whoever is at work on plan `id` stops (it moved, or it's gone).
static func _off_plan(world, id: int) -> void:
	for eid in world.entity_ids():
		var o = world.entities[eid]
		if o.action != null and o.action is Dictionary and String(o.action.get("type", "")) == "build" and int(o.action.get("plan", -1)) == id:
			o.action = null


## Buries the body beside `e` (the one `target` names, if it is beside them) where it lies. Its id,
## or -1 if nobody was there.
static func bury_plain(world, defs, e, target := -1) -> int:
	var here := plain_bodies(world, e)
	if here.is_empty():
		return -1
	var b = here[0]
	for o in here:
		if int(o.id) == target:
			b = o
	_put_plain(world, defs, b, e.id)
	return int(b.id)


static func _put_plain(world, defs, b, by: int) -> void:
	var lay_at: Vector2i = b.pos
	var place := place_near(world, lay_at)
	var begun = plan_for(world, b.id)
	if begun != null:   # 0.83.3: buried first, the grave begun elsewhere is given up, its stone back
		drop_plan(world, defs, begun, by, "buried")
	b.pos = null
	b.ai["grave"] = -1
	b.ai[UNMARKED] = 1
	_inherit(world, defs, b, lay_at)
	if b.ai.has("carrying"):
		_put_down_near(world, defs, b, lay_at)
	world.record("buried_plain", ([by, int(b.id)] if by >= 0 and by != int(b.id) else [int(b.id)]), {"place": place})


## A band's dead (their home a band's camp) lying by a village: that village's people bury them
## where they lie, at the day's turn (no grave for an enemy). False when no village is near or
## nobody able lives there (then as before: a grave, or the wild in time).
static func _band_dead_buried(world, defs, b) -> bool:
	var home: String = Places.home_id(world, b)
	if not Places.is_group_home(home) and not (home == "" and _died_of_band(world, b)):
		return false
	var place := place_near(world, b.pos)
	if place == "" or not world.place_ids.has(place):
		return false
	var people := _able(world, Lazy.l("res://sim/systems/raids.gd").members(world, place))
	if people.is_empty():
		return false
	_put_plain(world, defs, b, int(people[0].id))
	return true


## Whether `b` died one of a band, by their `died` event (it names the band). 0.83.3: the last of a
## band to die ends it at once (Groups.end_if_empty, 0.83.2), and its ending takes the dead's bonds
## with it, so by the day's turn the band's dead have no home to read it from.
static func _died_of_band(world, b) -> bool:
	var t := int(b.died)
	var i: int = world.events.size() - 1
	while i >= 0:
		var x: Dictionary = world.events[i]
		if int(x.t) < t:
			break
		if String(x.kind) == "died" and not x.who.is_empty() and int(x.who[0]) == int(b.id):
			return String(x.data.get("band", "")) != ""
		i -= 1
	return false


## What the dead carried goes to their home's stores (else the burier's), else a pile where they
## lay, else it stays with them. Moved, so the ledger stands.
static func _inherit(world, defs, body, lay_at: Vector2i) -> void:
	if body.inventory.is_empty():
		return
	var home := Places.home_area(world, body)
	var Commands = Lazy.l("res://sim/core/commands.gd")
	var pile = null
	for st in body.inventory.duplicate():
		var item := String(st.item)
		var store = Places.store_for(world, defs, body, home, item) if home.size != Vector2i.ZERO else null
		if store == null:
			if pile == null:
				var at := lay_at if open_tile(world, defs, lay_at) else spot_near(world, defs, lay_at)
				pile = Commands.pile_at(world, defs, lay_at)
				if pile == null and at.x >= 0 and Commands.loose_kind(defs) != "":
					pile = world.add_structure(defs, Commands.loose_kind(defs), at)
			store = pile
		if store != null:
			Inventory.move(body.inventory, store.storage, item, int(st.qty))


## The place whose ground `p` is: the area it lies in, else the nearest area within REACH ("").
static func place_near(world, p: Vector2i) -> String:
	var best := ""
	var best_d := 1 << 30
	for pl in world.map.places:
		var a: Rect2i = pl.area
		if a.has_point(p):
			return String(pl.id)
		if a.grow(REACH).has_point(p):
			var c := a.get_center()
			var d: int = (c - p).length_squared()
			if d < best_d:
				best_d = d
				best = String(pl.id)
	return best


# --- a household sees to its dead --------------------------------------------------------------

## At the day's turn (Sim._life_day and Chronicle.day): newly dead noted, and those dead long
## enough seen to.
## 0.46 (speed): within one day's pass, a place with no room for a burial ground is looked over
## once, not once a body (a whole search of the land about it each time: seconds, after the
## century). Nothing laid in the pass can make room (plans and graves only take ground up).
static var _in_pass := false
static var _no_ground_in_pass := {}

static func day(world, defs) -> void:
	_no_ground_in_pass = {}
	_in_pass = true
	_day(world, defs)
	_in_pass = false
	_no_ground_in_pass = {}


static func _day(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	if home == null:
		return
	var seen := int(home.ai.get("graves_seen", 0))
	var obs: Array = world.obituaries
	var waiting: Array = home.ai.get("unburied", [])
	if seen < obs.size():
		for i in range(seen, obs.size()):
			var id := int(obs[i].get("id", -1))
			if not waiting.has(id):
				waiting.append(id)
		home.ai["graves_seen"] = obs.size()
	_carried_by_others(world, defs)
	if waiting.is_empty():
		home.ai.erase("unburied")
		return
	var keep := []
	for id in waiting:
		var b = world.entities.get(int(id))
		if not lying(b):
			continue
		var pl = plan_for(world, b.id)
		if pl != null:
			if world.time - int(b.died) >= STALE_DAYS * Clock.DAY:
				_finish(world, defs, b, pl)
				# 0.83.3 (the playtest's save: Hodge, a Foxham raider, lay by Lindenthorpe 14 days
				# under a grave marker plan at empty Foxham's burial ground, nobody left to raise
				# it, and a plan kept him from the wild): nobody to finish it, it's given up and the
				# body is seen to like any other below (the household near, else the wild in time).
				if lying(b) and _household(world, b).by == null:
					drop_plan(world, defs, pl, -1, "nobody")
					pl = null
			if pl != null:
				if lying(b):
					keep.append(int(id))
				continue
		if world.time - int(b.died) < LAY_AFTER_HOURS * Clock.HOUR:
			keep.append(int(id))
			continue
		if _band_dead_buried(world, defs, b):   # 0.69.1: a band's dead, where they lie
			continue
		var hh := _household(world, b)
		if not hh.people.is_empty():
			if world.skipping:
				if _raise(world, defs, b, hh.place, hh.by, []):
					continue
			elif _lay_household(world, defs, b, hh.place, hh.by) != null:
				keep.append(int(id))
				continue
		if world.time - int(b.died) >= WILD_DAYS * Clock.DAY and not _at_players_home(world, b):
			b.pos = null   # left to the wild: they go from the map; their story stays
			b.ai["grave"] = -1
			world.record("lost_to_wild", [b.id], {})
			continue
		keep.append(int(id))
	if keep.is_empty():
		home.ai.erase("unburied")
	else:
		home.ai["unburied"] = keep


static func _at_players_home(world, b) -> bool:
	var pc = world.pc_entity()
	if pc == null or not pc.alive:   # (0.93: a dead player sees to nobody, their own body least of all)
		return false
	var h := Places.home_id(world, pc)
	return h != "" and Places.area(world, h).grow(REACH).has_point(b.pos)


## Who sees to `b`: their household if it has anyone living (the player aside), else the place
## they lie near: {place, people, by} (`by`: whoever of them thought most of them).
static func _household(world, b) -> Dictionary:
	var place := Places.home_id(world, b)
	var Raids = Lazy.l("res://sim/systems/raids.gd")
	var people := _able(world, Raids.members(world, place)) if world.place_ids.has(place) else []
	if people.is_empty():
		place = place_near(world, b.pos)
		people = _able(world, Raids.members(world, place)) if place != "" else []
	var by = null
	var best := -1e9
	for m in people:
		var r: float = Social.opinion(world, m.id, b.id)
		if r > best:
			best = r
			by = m
	return {"place": place, "people": people, "by": by}


## The household's grave plan: a headstone when its stores hold the stone (it goes onto the plan
## now), else a wooden marker. The plan, or null.
static func _lay_household(world, defs, b, place: String, by):
	var area := Places.area(world, place)
	var from := []
	for st in (Places.stores(world, defs, area) if area.size != Vector2i.ZERO else []):
		from.append(st.storage)
	var marker := ""
	for kind in markers(defs):
		if _take_inputs(world, defs, kind, from, false):
			marker = kind
			break
	if marker == "":
		return null
	return lay_plan(world, defs, b, marker, place, by.id if by != null else -1, from)


## A grave plan left unfinished too long: the household finishes it (when it has its materials).
static func _finish(world, defs, b, pl: Dictionary) -> void:
	var Building = Lazy.l("res://sim/systems/building.gd")
	if not Building.missing(defs, pl).is_empty():
		return
	var hh := _household(world, b)
	if hh.by == null:
		return
	var cap: float = maxf(0.05, Lazy.l("res://sim/systems/needs.gd").capacity(defs, hh.by))
	Building.add_labour(world, defs, hh.by, pl, int(Building.hours_left(defs, pl) * Clock.HOUR / cap) + 60)


## A grave for `b` in `place`'s burial ground (failing that, beside them), raised by `by`: a
## headstone if `sources` (packs first) and the home's stores hold the stone, else a wooden
## marker, from the home's poles if any (else sticks from the woods: nothing taken).
static func _raise(world, defs, b, place: String, by, sources: Array) -> bool:
	var at := ground_slot(world, defs, place)
	if at.x < 0:
		at = spot_near(world, defs, b.pos)
	if at.x < 0:
		return false
	var area := Places.area(world, place)
	var from: Array = sources.duplicate()
	for st in (Places.stores(world, defs, area) if area.size != Vector2i.ZERO else []):
		from.append(st.storage)
	var marker := ""
	for kind in markers(defs):
		if _take_inputs(world, defs, kind, from, false):
			marker = kind
			break
	if marker == "":
		marker = markers(defs)[-1] if not markers(defs).is_empty() else ""
		if marker == "":
			return false
	else:
		_take_inputs(world, defs, marker, from, true)
	var s: Dictionary = world.add_structure(defs, marker, at)
	rest(world, defs, s, b.id, by.id if by != null else -1)
	return true


static func _able(world, members: Array) -> Array:
	return members.filter(func(m): return m.id != world.pc and m.alive and not m.ai.has("undead") and not m.ai.has("trader"))


## Whether `from` (lists of stacks) holds a grave kind's materials; with `take`, they become it.
static func _take_inputs(world, defs, kind: String, from: Array, take: bool) -> bool:
	for inp in defs.get_def("structures", kind).build.inputs:
		var need := int(inp.qty)
		var have := 0
		for stacks in from:
			have += Inventory.count(stacks, String(inp.item))
		if have < need:
			return false
		if take:
			for stacks in from:
				if need > 0:
					need -= int(Inventory.take(stacks, String(inp.item), need).qty)
			world.ledger_change(String(inp.item), -int(inp.qty))
	return true


# --- 0.45: the player sees to all the dead at once ----------------------------------------------

## 0.45: the household's grave plan for someone to work on now (AI.choose's `build` at
## BURY_SCORE): laid for this home, its materials in, with hands still wanted. Null if none.
static func chore_plan(world, defs, home: Rect2i, board):
	if world.plans.is_empty() or home.size == Vector2i.ZERO:
		return null
	var Building = Lazy.l("res://sim/systems/building.gd")
	var Claims = Lazy.l("res://sim/systems/claims.gd")
	for pl in world.plans:
		if pl.has("of") and Building.of_home(world, pl, home) and Building.missing(defs, pl).is_empty() \
				and not Claims.full(board, "plan:%d" % int(pl.id), Building.hours_left(defs, pl)) and lying(world.entities.get(int(pl.of))):
			return pl
	return null


## The household's dead whose grave isn't laid yet (it will be at the day's turn), for the board.
static func waiting_at(world, place_id: String) -> Array:
	var out := []
	var home = world.entities.get(world.homestead)
	if home == null:
		return out
	for id in home.ai.get("unburied", []):
		var b = world.entities.get(int(id))
		if lying(b) and plan_for(world, b.id) == null and Places.home_id(world, b) == place_id:
			out.append(b)
	return out


## The bodies `e` can see to at once (Do → See to the dead): those lying on the ground of the
## place `e` stands in (or near), none already being laid to rest. After a long skip, a home
## the household died out of is full of them; one tap and they're in the burial ground.
static func the_dead_here(world, e) -> Array:
	var out := []
	if e.pos == null:
		return out
	var here := place_near(world, e.pos)
	if here == "":
		return out
	for id in world.entity_ids():
		var o = world.entities[id]
		if o != e and lying(o) and plan_for(world, o.id) == null and place_near(world, o.pos) == here:
			out.append(o)
	return out


## Why `e` can't see to the dead here ("" if they can): another household's to see to, or none.
static func see_to_refusal(world, e) -> String:
	var dead := the_dead_here(world, e)
	if dead.is_empty():
		return "Nobody lies dead here."
	var here := place_near(world, e.pos)
	if here != Places.home_id(world, e) and not _able(world, Lazy.l("res://sim/systems/raids.gd").members(world, here)).is_empty():
		return "%s's people see to their own dead." % _place_label(world, here)
	return ""


## Lays a grave for every body here in the place's burial ground: headstones while the stone (the
## pack's first, then the home's) lasts, wooden markers after; the work is then the household's
## chores, and the player's. Returns how many were laid.
static func see_to_all(world, defs, e) -> int:
	if see_to_refusal(world, e) != "":
		return 0
	var here := place_near(world, e.pos)
	var home_area := Places.area(world, Places.home_id(world, e)) if Places.home_id(world, e) == here else Rect2i()
	var from := [e.inventory]
	for st in (Places.stores(world, defs, home_area) if home_area.size != Vector2i.ZERO else []):
		from.append(st.storage)
	var n := 0
	for b in the_dead_here(world, e):
		var marker := ""
		for kind in markers(defs):
			if _take_inputs(world, defs, kind, from, false):
				marker = kind
				break
		if marker != "" and lay_plan(world, defs, b, marker, here, e.id, from) != null:
			n += 1
	return n


## The next free place in `place_id`'s burial ground, (-1, -1) if it has none. The ground is a
## block of COLS graves a row and `graves_rows` rows (its corner `graves_at`, kept on the place's
## entity), chosen by `choose_ground`; its rows fill from the side nearest the village
## (`graves_dir`: 1 from the top, -1 from the bottom). 0.48: a full ground is extended by a new
## block, chosen by the same rule as near the last one as it allows.
static func ground_slot(world, defs, place_id: String) -> Vector2i:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	if pe == null:
		return Vector2i(-1, -1)
	if pe.ai.has("graves_at") and not pe.ai.has("graves_rows"):
		resite(world, defs, place_id)   # a ground chosen before 0.48 (seen to on load as a rule)
	if _no_ground_in_pass.has(place_id):
		return Vector2i(-1, -1)   # 0.46: looked for already in this day's pass (see day)
	# 0.46 (speed: after the century 77 bodies were laid at the first midnight, each slot checked
	# against every plan, ~6 s on the dev PC in one step): the planned tiles gathered once; the same
	# test as open_tile.
	var planned := planned_tiles(world, defs)
	var prev := Rect2i()
	if pe.ai.has("graves_at"):
		var at := _free_slot(world, pe, planned)
		if at.x >= 0:
			return at
		prev = ground_rect(pe)
	var g := choose_ground(world, defs, place_id, prev)
	if g.is_empty():
		if _in_pass:
			_no_ground_in_pass[place_id] = true
		return Vector2i(-1, -1)
	pe.ai["graves_at"] = [g.at.x, g.at.y]
	pe.ai["graves_rows"] = int(g.rows)
	pe.ai["graves_dir"] = int(g.dir)
	pe.ai.erase("graves_cols")   # (0.97: a new block is COLS wide)
	set_marker(world, defs, place_id)   # 0.96: the marker stands on the new block's middle
	return _free_slot(world, pe, planned)


## The tiles of a place's burial ground a grave goes on, in the order they are filled.
static func slots(pe) -> Array:
	var out := []
	if pe == null or not pe.ai.has("graves_at"):
		return out
	var o := Vector2i(int(pe.ai.graves_at[0]), int(pe.ai.graves_at[1]))
	var rows := int(pe.ai.get("graves_rows", OLD_ROWS))
	var up := int(pe.ai.get("graves_dir", 1)) < 0
	var cols := cols_of(pe)   # (0.97: a ground that took in older blocks may be wider)
	for r in rows:
		var row := rows - 1 - r if up else r
		for col in cols:
			out.append(o + Vector2i(col * 2, row * 2))
	return out


## 0.97: a ground's graves a row: COLS, or more for a ground that took in its older blocks in a move
## (`graves_cols`, only kept when it isn't COLS).
static func cols_of(pe) -> int:
	return int(pe.ai.get("graves_cols", COLS)) if pe != null else COLS


static func _free_slot(world, pe, planned: Dictionary) -> Vector2i:
	for p in slots(pe):
		if world.map.in_bounds(p) and world.map.ground_walkable(p) and world.structure_at(p) == null and not planned.has(p):
			return p
	return Vector2i(-1, -1)


## The block a place's burial ground takes (empty if it has none).
static func ground_rect(pe) -> Rect2i:
	if pe == null or not pe.ai.has("graves_at"):
		return Rect2i()
	return Rect2i(int(pe.ai.graves_at[0]), int(pe.ai.graves_at[1]), cols_of(pe) * 2 - 1, int(pe.ai.get("graves_rows", OLD_ROWS)) * 2 - 1)


## 0.48: whose burial ground `r` reaches into ("" if nobody's): the block is kept for the dead,
## and nothing else is built on it or against it (Building.placement_problem).
static func ground_in(world, r: Rect2i) -> String:
	for pl in world.map.places:
		var pe = world.entities.get(int(world.place_ids.get(String(pl.id), -1)))
		if pe != null and pe.ai.has("graves_rows") and ground_rect(pe).grow(1).intersects(r):
			return String(pl.id)
	for pl in world.plans:   # 0.97: and the ground a move will take, while it waits
		if pl.has(MOVE_KEY) and plan_block(pl).grow(1).intersects(r):
			return String(pl[MOVE_KEY])
	return ""


## "That ground is kept for Brackenford's dead." if `r` reaches into a burial ground, else "".
static func ground_refusal(world, r: Rect2i) -> String:
	var whose := ground_in(world, r)
	if whose == "":
		return ""
	var name := _place_label(world, whose)
	return "That ground is kept for %s dead." % (name + ("'" if name.ends_with("s") else "'s"))


## 0.46: every tile under a plan (what Building.plan_at finds a plan on).
static func planned_tiles(world, defs) -> Dictionary:
	var out := {}
	for pl in world.plans:
		var fp: Array = defs.get_def("structures", pl.type).footprint
		for y in int(fp[1]):
			for x in int(fp[0]):
				out[Vector2i(int(pl.pos[0]) + x, int(pl.pos[1]) + y)] = true
	return out


# --- 0.48: where the burial ground goes ---------------------------------------------------------
# The player, playtesting 0.47: "The graveyard for brackenford is more or less in the middle of the
# village, let's make sure that doesn't happen." The 0.45 rule chose a corner for two rows just
# outside the place's map area, but filled twelve rows down from it: after the century's first
# midnight Brackenford's 32 dead ran from four tiles north of the village to its middle. Now:
#
# - The village is the place's area and everything of it built or planned near it (`village`):
#   whatever stands within VILLAGE_GAP of what is already the village, out to VILLAGE_LOOK, in
#   no other place (not ruins, piles, a band's camp or graves). A home grows past its area (the
#   player builds where they like; plans and fields on the outskirts are the household's).
# - A ground is a whole block, BLOCK_ROWS rows of COLS (two rows where nothing bigger fits),
#   checked whole when chosen: open grass or woods (`ground_fits`), a tile clear round it, CLEAR from any building or
#   place, MARGIN outside the village. Of those, the nearest the village's edge, and, a tile for
#   a tile, away from roads (they are where a village grows) and from where it is built up;
#   a short walk from home's middle, not across a stream. Rows fill from the village side.
# - A full ground grows by another block chosen the same way, as near the last as it can be.
# - The block is kept: nothing else is built on it or beside it (`ground_in`).

const BLOCK_ROWS := 4          # a burial ground's rows (COLS graves each), chosen whole
const WOODS := "forest"        # 0.97: the one rough ground a burial ground may take (the graves stand among the trees)


## Whether a burial ground may take tile `p` (its block and the tile round it): open ground (as quick
## underfoot as grass: no path, ford, rubble, or reeds), or, 0.97 (the designer, 2026-12-21: "Allow
## burial grounds in forests"), plain woods. Nothing is felled for it: the graves stand among the
## trees, so no felling is done and no covenant against it is broken. A berry thicket, water, rock,
## and a path through the woods are still refused.
static func ground_fits(world, p: Vector2i) -> bool:
	if not world.map.ground_walkable(p):
		return false
	var c: float = world.map.move_cost(p)
	if c == 1.0:
		return true
	return world.map.terrain_at(p) == WOODS and c == float(world.map.cost_by_terrain()[world.map.terrain_index(p)])   # (woods with no path laid on them)
const OLD_ROWS := 12           # before 0.48: the rows a ground ran to from its corner
const MARGIN := 4              # tiles kept between a burial ground and the village
const SEARCH := 14             # how far beyond the margin a ground is looked for
const VILLAGE_GAP := 8         # a building this near the village is part of it...
const VILLAGE_LOOK := 30       # ...looked for this far from the place's area at most
const ROAD_NEAR := 3           # road tiles this near a ground count against it...
const ROAD_COST := 0.5         # ...this many tiles of distance each (to ROAD_CAP)
const ROAD_CAP := 12
const BUILT_NEAR := 10         # the village's buildings this near a ground count against it...
const BUILT_COST := 1.0        # ...a tile of distance each


## The settled footprint of a place: its area grown over everything of it built or planned near it.
static func village(world, defs, place_id: String) -> Rect2i:
	return _village(world, defs, place_id)[0]


## [footprint, the rects of what was built or planned in it]
static func _village(world, defs, place_id: String) -> Array:
	var area := Places.base_area(world, place_id)   # (0.72: from the map's area, as before the areas grew)
	if area.size == Vector2i.ZERO:
		return [area, []]
	var look := area.grow(VILLAGE_LOOK)
	var parts := []
	for s in world.structures:
		var at := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if look.has_point(at) and _of_village(world, defs, place_id, String(s.type), at):
			parts.append(_rect_of(defs, s))
	for pl in world.plans:
		var at := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
		if look.has_point(at) and not pl.has("of") and _of_village(world, defs, place_id, String(pl.type), at):
			parts.append(_rect_of(defs, pl))
	var r := area
	var built := []
	var grew := true
	while grew:
		grew = false
		var rest := []
		for p in parts:
			if r.grow(VILLAGE_GAP).intersects(p):
				r = r.merge(p)
				built.append(p)
				grew = true
			else:
				rest.append(p)
		parts = rest
	return [r, built]


static func _of_village(world, defs, place_id: String, type: String, at: Vector2i) -> bool:
	var d: Dictionary = defs.get_def("structures", type)
	if d.is_empty() or bool(d.get("grave", false)) or bool(d.get("ground_mark", false)) or d.has("finds") or bool(d.get("loose", false)) or bool(d.get("makeshift", false)) or d.has("grows") or d.has("raft"):
		return false   # a grave, a ruin in the wilds, a dropped pile, a band's camp (0.54: a young tree or bush; 0.62: a traveller's tent or raft; 1.1: any makeshift camp thing, Places.makeshift)
	var other: Dictionary = Places.base_place_at(world, at)   # (0.72: by the map areas, as before the areas grew)
	return other.is_empty() or String(other.id) == place_id


static func _rect_of(defs, s: Dictionary) -> Rect2i:
	var fp: Array = defs.get_def("structures", String(s.type)).get("footprint", [1, 1])
	return Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))


## A burial ground for a place (see above): {at (the block's corner), rows, dir}, or {} if there
## is no room. `prev`: the full ground it extends.
static func choose_ground(world, defs, place_id: String, prev := Rect2i()) -> Dictionary:
	var area := Places.area(world, place_id)
	if area.size == Vector2i.ZERO:
		return {}
	var v := _village(world, defs, place_id)
	# Within REACH of the place's area first, so its graves are the place's (place_near: who
	# tends them, whose dead lie there); further out only if a village has grown past that.
	for within in [area.grow(REACH), Rect2i()]:
		for rows in [BLOCK_ROWS, 2]:
			var g := _choose(world, defs, area, v[0], v[1], rows, prev, within)
			if not g.is_empty():
				return g
	return {}


static func _choose(world, defs, area: Rect2i, foot: Rect2i, built: Array, rows: int, prev: Rect2i, within: Rect2i) -> Dictionary:
	var size := Vector2i(COLS * 2 - 1, rows * 2 - 1)
	var look := foot.grow(MARGIN + SEARCH)   # the corners looked at
	look.position -= size
	look.size += size
	if prev.size != Vector2i.ZERO:
		look = look.merge(prev.grow(SEARCH))
	# Over every tile a test reads (blocks from those corners, grown by CLEAR): tiles a grave
	# can't go on or next to (not open grass, built or planned on), tiles that keep a ground off
	# (a building, not a grave; any place's area) and roads, as sums from the corner.
	var g := look.grow(CLEAR)
	g.size += size
	var w := g.size.x
	var h := g.size.y
	var planned := planned_tiles(world, defs)
	var areas := []
	for pl in world.map.places:
		areas.append(pl.area)
	var shut := PackedInt32Array()
	var kept := PackedInt32Array()
	var road := PackedInt32Array()
	shut.resize((w + 1) * (h + 1))
	kept.resize((w + 1) * (h + 1))
	road.resize((w + 1) * (h + 1))
	for y in h:
		for x in w:
			var p := g.position + Vector2i(x, y)
			var inside: bool = world.map.in_bounds(p)
			var s = world.structure_at(p) if inside else null
			var is_shut: bool = not inside or not ground_fits(world, p) or s != null or planned.has(p)
			var is_kept: bool = s != null and not is_grave(defs, s) and not is_marker(defs, s)   # (0.96: nor a ground's marker)
			if not is_kept:
				for a in areas:
					if a.has_point(p):
						is_kept = true
						break
			var is_road: bool = inside and world.map.terrain_at(p) in ["path", "village_ground"]
			var i := (y + 1) * (w + 1) + x + 1
			var up := y * (w + 1) + x + 1
			shut[i] = (1 if is_shut else 0) + shut[i - 1] + shut[up] - shut[up - 1]
			kept[i] = (1 if is_kept else 0) + kept[i - 1] + kept[up] - kept[up - 1]
			road[i] = (1 if is_road else 0) + road[i - 1] + road[up] - road[up - 1]
	var found := []   # [score, corner]
	var pc := Vector2(prev.get_center()) if prev.size != Vector2i.ZERO else Vector2.ZERO
	var waiting := []   # 0.97: the ground a move will take is kept for it
	for pl in world.plans:
		if pl.has(MOVE_KEY):
			waiting.append(plan_block(pl).grow(CLEAR))
	for y in range(look.position.y, look.end.y):
		for x in range(look.position.x, look.end.x):
			var block := Rect2i(Vector2i(x, y), size)
			if block.grow(MARGIN).intersects(foot):
				continue   # in the village, or too near it
			if within.size != Vector2i.ZERO and not within.encloses(block):
				continue
			if not waiting.is_empty() and waiting.any(func(wr): return wr.intersects(block)):
				continue
			if _sum(shut, w, block.grow(1), g) > 0 or _sum(kept, w, block.grow(CLEAR), g) > 0:
				continue
			var gap := maxi(maxi(foot.position.x - block.end.x, block.position.x - foot.end.x), maxi(foot.position.y - block.end.y, block.position.y - foot.end.y))
			var score := float(gap) + ROAD_COST * mini(ROAD_CAP, _sum(road, w, block.grow(ROAD_NEAR), g))
			var near := block.grow(BUILT_NEAR)
			for b in built:
				if near.intersects(b):
					score += BUILT_COST
			if prev.size != Vector2i.ZERO:
				var d := Vector2(block.get_center()) - pc
				score += maxf(absf(d.x), absf(d.y))
			found.append([score, Vector2i(x, y)])
	if found.is_empty():
		return {}
	found.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and (a[1].y < b[1].y or (a[1].y == b[1].y and a[1].x < b[1].x))))
	# Near by foot too, not just as the crow flies (not across a stream from home): the first of
	# the best a short walk from home's middle reaches.
	var c := area.get_center()
	var from := c if world.map.walkable(c) else Places.free_beside(world, Rect2i(c, Vector2i.ONE), c)
	var Pathing = Lazy.l("res://sim/systems/pathing.gd")
	var pick: Vector2i = found[0][1]
	for k in mini(found.size(), 16):
		var corner: Vector2i = found[k][1]
		var at := corner + Vector2i(COLS - 1, 1)
		var path: Array = Pathing.find(world.map, from, at) if from.x >= 0 else []
		if not path.is_empty() and path.size() <= int(2.0 * (Rect2i(corner, size).get_center() - c).length()) + 12:
			pick = corner
			break
	var dir := -1 if pick.y + size.y <= foot.position.y else 1   # north of the village: fill from the bottom
	return {"at": pick, "rows": rows, "dir": dir}


## The count in `r` of a corner-sum grid `w` wide laid over `g` (_choose).
static func _sum(sums: PackedInt32Array, w: int, r: Rect2i, g: Rect2i) -> int:
	var x0 := r.position.x - g.position.x
	var y0 := r.position.y - g.position.y
	var x1 := x0 + r.size.x
	var y1 := y0 + r.size.y
	var rw := w + 1
	return sums[y1 * rw + x1] - sums[y0 * rw + x1] - sums[y1 * rw + x0] + sums[y0 * rw + x0]


# --- 0.48: older worlds' grounds -----------------------------------------------------------------

## On load (Codec.from_dict), every place's ground chosen before 0.48 is seen to once (`resite`).
static func populate_map(world, defs) -> void:
	for pl in world.map.places:
		resite(world, defs, String(pl.id))
	shunt_playtest_ground(world, defs)


# --- 0.72.1: one world's burial ground, a tile east ------------------------------------------------
# The playtest (0.72): "I want to be able to build a palisade but it's telling me the ground is
# reserved for the cemetery, but I've built palisades all along that line up til that point...
# just do a one-off change for me and shunt it sideways to the right one tile." The player's
# world (founded 2026-11-22): Hearthfold's newest block of graves, corner (68, 137), touches the
# palisade line he was running down x 67 (a block refuses anything built on it or beside it:
# `ground_in`), so the next stretch, (67, 135) to (67, 137), was refused. Older blocks above it
# are no longer the place's ground and refuse nothing, which is why the line got that far.
# Once, on load, for that world only (matched by the place, its corner and the graves laid there
# by the time of the playtest, by id and tile): the block moves one tile east, every grave in it
# with its dead (the buried keep their grave id) and every plan on one of them, and the corner
# with it. Stamped `graves_shunt` on the place's entity; nothing is moved unless every tile it
# goes to is open, walkable and free, and nobody stands there (else it says so and waits).

const SHUNT_PLACE := "homestead"
const SHUNT_PLACE_ENTITY := 35
const SHUNT_NAME := "Hearthfold"
const SHUNT_FROM := Vector2i(68, 137)
const SHUNT_BY := Vector2i(1, 0)
## The graves in that block when the playtest's world was pulled (id -> tile): all must be there.
const SHUNT_GRAVES := {2826: Vector2i(68, 137), 2830: Vector2i(70, 137), 3170: Vector2i(72, 137),
		3168: Vector2i(74, 137), 3172: Vector2i(76, 137), 3173: Vector2i(68, 139),
		3178: Vector2i(70, 139), 3175: Vector2i(72, 139)}


## "" when the world is the playtest's and its block is as it was, else why not (for the checks).
static func shunt_match(world, defs) -> String:
	var pid := int(world.place_ids.get(SHUNT_PLACE, -1))
	var pe = world.entities.get(pid)
	if pid != SHUNT_PLACE_ENTITY or pe == null or String(pe.name) != SHUNT_NAME:
		return "not the playtest's Hearthfold"
	if pe.ai.has("graves_shunt"):
		return "moved already"
	if not pe.ai.has("graves_at") or Vector2i(int(pe.ai.graves_at[0]), int(pe.ai.graves_at[1])) != SHUNT_FROM \
			or int(pe.ai.get("graves_rows", 0)) != BLOCK_ROWS or int(pe.ai.get("graves_dir", 0)) != 1:
		return "its burial ground is elsewhere"
	var found := 0
	for s in world.structures:
		if SHUNT_GRAVES.has(int(s.id)):
			if not is_grave(defs, s) or Vector2i(int(s.pos[0]), int(s.pos[1])) != SHUNT_GRAVES[int(s.id)]:
				return "grave %d is not where it was" % int(s.id)
			found += 1
	if found != SHUNT_GRAVES.size():
		return "its graves are not all there"
	return ""


## The one-off move (see above). Returns how many graves moved (0: nothing done).
static func shunt_playtest_ground(world, defs) -> int:
	if shunt_match(world, defs) != "":
		return 0
	var pe = world.entities[SHUNT_PLACE_ENTITY]
	var r := ground_rect(pe)
	var graves := []
	var moving := {}
	for s in world.structures:
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if r.has_point(p) and not is_marker(defs, s):
			if not is_grave(defs, s):
				print("graves: %s's ground holds a %s at %s: left where it is" % [SHUNT_NAME, s.type, p])
				return 0
			graves.append(s)
			moving[int(s.id)] = true
	var plans := []
	for pl in world.plans:
		var p := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
		if moving.has(int(pl.get("on", -1))) or (pl.has("of") and r.has_point(p)):
			plans.append(pl)
		elif Rect2i(r.position + SHUNT_BY, r.size).grow(1).has_point(p):
			print("graves: a plan at %s is in the way of %s's ground: left where it is" % [p, SHUNT_NAME])
			return 0
	var to := Rect2i(r.position + SHUNT_BY, r.size)
	for y in range(to.position.y - 1, to.end.y + 1):   # the new block and the tile round it
		for x in range(to.position.x - 1, to.end.x + 1):
			var p := Vector2i(x, y)
			var s = world.structure_at(p)
			if s != null and not moving.has(int(s.id)) and to.has_point(p):
				print("graves: %s stands in the way of %s's ground at %s: left where it is" % [s.type, SHUNT_NAME, p])
				return 0
			if s != null and not moving.has(int(s.id)) and not is_grave(defs, s):
				print("graves: %s stands beside %s's new ground at %s: left where it is" % [s.type, SHUNT_NAME, p])
				return 0
	for s in graves:
		var q := Vector2i(int(s.pos[0]), int(s.pos[1])) + SHUNT_BY
		if not world.map.in_bounds(q) or not world.map.ground_walkable(q):
			print("graves: %s is not open ground: %s's ground left where it is" % [q, SHUNT_NAME])
			return 0
		for e in world.entities.values():
			if e.alive and e.pos != null and Vector2i(e.pos) == q:
				print("graves: %s stands at %s: %s's ground left where it is" % [e.name, q, SHUNT_NAME])
				return 0
	for s in graves:
		s.pos = [int(s.pos[0]) + SHUNT_BY.x, int(s.pos[1]) + SHUNT_BY.y]
	for pl in plans:
		pl.pos = [int(pl.pos[0]) + SHUNT_BY.x, int(pl.pos[1]) + SHUNT_BY.y]
	world.index_structures(defs)
	pe.ai["graves_at"] = [to.position.x, to.position.y]
	pe.ai["graves_shunt"] = 1
	set_marker(world, defs, SHUNT_PLACE)   # 0.96 (a marker there already goes with it)
	world.record("graves_moved", [], {"place": SHUNT_PLACE, "graves": graves.size(), "x": to.position.x, "y": to.position.y, "east": 1}, true)
	print("graves: %s's burial ground moved a tile east, %s -> %s (%d graves, %d plans)" % [SHUNT_NAME, r.position, to.position, graves.size(), plans.size()])
	return graves.size()


## A ground chosen by the 0.45 rule: its rows in use are kept as they are if they lie clear of
## the village; if they reach into it, the place's dead are moved, graves and all (those buried
## stay under their own stone: the body goes with the grave's id), and the plans for graves not
## yet raised there with them, to a ground chosen by the 0.48 rule. Once a place: the ground then
## carries `graves_rows`, and a move `graves_moved` (how many). A ground chosen but never used
## is chosen afresh when it's next wanted.
static func resite(world, defs, place_id: String) -> void:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	if pe == null or not pe.ai.has("graves_at") or pe.ai.has("graves_rows"):
		return
	var o := Vector2i(int(pe.ai.graves_at[0]), int(pe.ai.graves_at[1]))
	var row_of := {}
	for row in OLD_ROWS:
		for col in COLS:
			row_of[o + Vector2i(col * 2, row * 2)] = row
	var graves := []
	var plans := []
	var used := 0
	for s in world.structures:
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if is_grave(defs, s) and row_of.has(p):
			graves.append(s)
			used = maxi(used, int(row_of[p]) + 1)
	for pl in world.plans:
		var p := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
		if pl.has("of") and row_of.has(p):
			plans.append(pl)
			used = maxi(used, int(row_of[p]) + 1)
	if used == 0:
		pe.ai.erase("graves_at")
		set_marker(world, defs, place_id)   # (0.96: none to stand)
		return
	if not Rect2i(o, Vector2i(COLS * 2 - 1, used * 2 - 1)).intersects(village(world, defs, place_id).grow(1)):
		pe.ai["graves_rows"] = used   # clear of the village: it stays, and grows by the new rule
		pe.ai["graves_dir"] = 1
		set_marker(world, defs, place_id)   # 0.96
		return
	_move_ground(world, defs, place_id, pe, graves, plans, o, used)
	set_marker(world, defs, place_id)   # 0.96


static func _move_ground(world, defs, place_id: String, pe, graves: Array, plans: Array, o: Vector2i, used: int) -> void:
	var by_row := func(a, b): return int(a.pos[1]) < int(b.pos[1]) or (int(a.pos[1]) == int(b.pos[1]) and int(a.pos[0]) < int(b.pos[0]))
	graves.sort_custom(by_row)
	plans.sort_custom(by_row)
	for s in graves:
		world.structures.erase(s)
	world.index_structures(defs)
	for pl in plans:
		world.plans.erase(pl)
	pe.ai.erase("graves_at")
	var moved := 0
	var first := Vector2i(-1, -1)
	for s in graves:
		var at := ground_slot(world, defs, place_id)
		if at.x >= 0:
			moved += 1
			if first.x < 0:
				first = at
		else:
			at = Vector2i(int(s.pos[0]), int(s.pos[1]))   # no room anywhere: it stays where it was
		s.pos = [at.x, at.y]
		world.structures.append(s)
		world.index_structures(defs)
		for pl in world.plans:   # a headstone being raised over it, or a mend, goes with it
			if int(pl.get("on", -1)) == int(s.id):
				pl.pos = [at.x, at.y]
	for pl in plans:
		var at := ground_slot(world, defs, place_id)
		if at.x >= 0:
			pl.pos = [at.x, at.y]
			if first.x < 0:
				first = at
		world.plans.append(pl)
	if not pe.ai.has("graves_rows"):   # no room for a ground anywhere: the old one stands, as it was
		pe.ai["graves_at"] = [o.x, o.y]
		pe.ai["graves_rows"] = used
		pe.ai["graves_dir"] = 1
		return
	pe.ai["graves_moved"] = moved
	world.record("graves_moved", [], {"place": place_id, "graves": moved, "x": first.x, "y": first.y}, true)


# --- picking up and setting down ---------------------------------------------------------------

## Why `e` can't pick `s` up ("" if they can).
static func pick_up_refusal(world, defs, e, s) -> String:
	if s == null:
		return "There's nothing there to pick up."
	var d: Dictionary = defs.get_def("structures", String(s.type))
	var label := String(d.label).to_lower()
	if not bool(d.get("movable", false)):
		return "The %s can't be moved." % label
	if e.ai.has("carrying"):
		return "Your arms are full: set down what you carry first."
	if e.pos == null or not Rect2i(s.pos[0], s.pos[1], 1, 1).grow(1).has_point(e.pos):
		return "Stand beside the %s first." % label
	if Lazy.l("res://sim/systems/upgrades.gd").plan_on(world, int(s.id)) != null:
		return "A headstone is being raised over it: finish that, or give it up, first."   # 0.46
	var place := place_near(world, Vector2i(s.pos[0], s.pos[1]))
	if place != "" and place != Places.home_id(world, e):
		for m in Lazy.l("res://sim/systems/raids.gd").members(world, place):
			if m.id != e.id:
				return "That's %s's to tend, not yours to move." % _place_label(world, place)
	return ""


static func pick_up(world, defs, e, s) -> String:
	var why := pick_up_refusal(world, defs, e, s)
	if why != "":
		return why
	world.structures.erase(s)
	world.index_structures(defs)
	e.ai["carrying"] = s
	world.record("picked_up", [e.id], {"type": String(s.type), "structure": int(s.id)})
	return ""


## Why `e` can't set down what they carry where they stand ("" if they can).
static func set_down_refusal(world, defs, e) -> String:
	if not e.ai.has("carrying"):
		return "You aren't carrying anything to set down."
	if e.pos == null or not open_tile(world, defs, e.pos):
		return "Not here: it needs open ground, with nothing built there."
	return ""


static func set_down(world, defs, e) -> String:
	var why := set_down_refusal(world, defs, e)
	if why != "":
		return why
	_place(world, defs, e, e.pos)
	return ""


static func _place(world, defs, e, at: Vector2i) -> void:
	var s: Dictionary = e.ai.carrying
	e.ai.erase("carrying")
	s.pos = [at.x, at.y]
	world.structures.append(s)
	world.index_structures(defs)
	world.record("set_down", [e.id], {"type": String(s.type), "structure": int(s.id)})


## Someone (the dead, an heir's old character) carrying a grave sets it down near `p`.
static func _put_down_near(world, defs, e, p: Vector2i) -> void:
	var at := spot_near(world, defs, p)
	if at.x >= 0:
		_place(world, defs, e, at)


## Anyone carrying a grave but the player puts it down at once (a character handed on mid-carry).
static func _carried_by_others(world, defs) -> void:
	for l in world.lineage:
		var o = world.entities.get(int(l.get("id", -1)))
		if o != null and o.id != world.pc and o.ai.has("carrying") and o.pos != null:
			_put_down_near(world, defs, o, o.pos)


static func pace_mult(e) -> float:
	return CARRY_PACE if e.ai.has("carrying") else 1.0


static func _place_label(world, place: String) -> String:
	var pe = world.entities.get(int(world.place_ids.get(place, -1)))
	return pe.name if pe != null else place


# --- 0.96: the burial ground shown, and moved by the village's head --------------------------------
# The designer: "I need some sort of visual indicator for which tiles are reserved for the burial
# ground, and allow the leader to pick up and move the burial ground by moving the center tile. Maybe
# put a fancy headstone on the center tile that just denotes the burial ground that can be moved."
#
# - The marker (`burial_marker`, data `ground_mark`): one per place with a ground, on the block's
#   middle (`marker_tile`), carrying `place`. Set whenever a ground is chosen or changes
#   (`set_marker`: ground_slot, resite, the shunt, a move), at founding for any place with a ground,
#   and once on load for older worlds (`mark_all`, stamp `mark096` in Codec.to_dict and
#   snapshot._rest()). Its tile is never a grave's: the middle of a block of even rows lies between
#   two rows, and of odd rows (a ground kept from before 0.48) between two columns, so the fill
#   order is as it was. It is no building: not of the village (`_of_village`, Places.grows), not
#   rung, not burned, never taken down, picked up or raised (no `build`, no `movable`).
# - The reserved tiles (the block and the tile round it: `ground_in`) are drawn by the map view
#   (`MapView._draw_grounds`, from graves_at/rows, redrawn when they change).
# - Moving (`move_graves {place, x, y}`, the tile the marker goes to): only the place's head
#   (Places.head_of). The block it would take is held to the rules a chosen ground keeps
#   (`site_refusal`: open ground a tile round, CLEAR from any building and from other villages,
#   MARGIN outside the village, within REACH of its area, clear of another's ground). The block's
#   graves keep their places in it, the buried with them (they keep their grave's id), the plans on
#   them and the marker likewise. History `graves_moved`. 0.97: the move is a plan worked as building
#   is, and it takes every block (see "0.97" below).
# - NPC heads never move it: the ground they get is chosen by the same rules in the first place
#   (choose_ground), so there is nothing for them to put right.

const MARKER := "burial_marker"


static func is_marker(defs, s) -> bool:
	return s != null and bool(defs.get_def("structures", String(s.type)).get("ground_mark", false))


## The tile a place's marker stands on: the middle of its ground's block (between rows, or for odd
## rows between columns: never a grave's slot), or (-1, -1) with no ground.
static func marker_tile(pe) -> Vector2i:
	var r := ground_rect(pe)
	if r.size == Vector2i.ZERO:
		return Vector2i(-1, -1)
	return r.position + middle(cols_of(pe), int(pe.ai.get("graves_rows", OLD_ROWS)))


## The marker's tile from a block's corner, for a block `cols` graves a row and `rows` rows: between
## two rows, or between two columns (0.97: for any width; COLS wide it is as it was).
static func middle(cols: int, rows: int) -> Vector2i:
	return Vector2i(cols - 1 if cols % 2 == 0 or rows % 2 == 0 else cols - 2, rows - 1)


## A place's marker, or null.
static func marker_of(world, place_id: String):
	for s in world.structures:
		if String(s.get("place", "")) == place_id and String(s.type) == MARKER:
			return s
	return null


## The place whose marker `s` is ("" if it isn't one).
static func place_of_marker(defs, s) -> String:
	return String(s.get("place", "")) if is_marker(defs, s) else ""


## The marker of a place stood on its ground's middle: put there, moved there, or taken away with no
## ground (or nothing set when something else stands on the middle). The marker, or {}.
static func set_marker(world, defs, place_id: String) -> Dictionary:
	if not defs.has("structures", MARKER):
		return {}
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	var old = marker_of(world, place_id)
	var t := marker_tile(pe) if pe != null and pe.ai.has("graves_rows") else Vector2i(-1, -1)
	if t.x >= 0 and old != null and Vector2i(int(old.pos[0]), int(old.pos[1])) == t:
		return old
	var there = world.structure_at(t) if t.x >= 0 else null
	if t.x < 0 or not world.map.in_bounds(t) or (there != null and there != old):
		if old != null:
			world.structures.erase(old)
			world.index_structures(defs)
		return {}
	if old != null:
		old.pos = [t.x, t.y]
		world.index_structures(defs)
		return old
	var s: Dictionary = world.add_structure(defs, MARKER, t)
	s["place"] = place_id
	return s


## Every place's ground marked (at founding; once on load for a world from before markers). How many
## markers were set.
static func mark_all(world, defs) -> int:
	var n := 0
	for pl in world.map.places:
		var pe = world.entities.get(int(world.place_ids.get(String(pl.id), -1)))
		if pe == null or not pe.ai.has("graves_rows"):
			continue
		var had = marker_of(world, String(pl.id))
		if not set_marker(world, defs, String(pl.id)).is_empty() and had == null:
			n += 1
	return n


## [graves in the ground's block, free slots left in it] for a place (the marker's sheet).
static func ground_counts(world, defs, place_id: String) -> Array:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	if pe == null or not pe.ai.has("graves_rows"):
		return [0, 0]
	var planned := planned_tiles(world, defs)
	var used := 0
	var free := 0
	for p in slots(pe):
		var s = world.structure_at(p) if world.map.in_bounds(p) else null
		if (s != null and is_grave(defs, s)) or planned.has(p):
			used += 1
		elif world.map.in_bounds(p) and world.map.ground_walkable(p) and s == null:
			free += 1
	return [used, free]


## The block a place's ground would take with its marker at `centre` (its shape as it stands).
static func block_at(pe, centre: Vector2i) -> Rect2i:
	var r := ground_rect(pe)
	return Rect2i(centre - (marker_tile(pe) - r.position), r.size)


## Why `e` can't move `place_id`'s burial ground so its marker stands at `centre` ("" if they can).
static func move_refusal(world, defs, e, place_id: String, centre: Vector2i) -> String:
	var why := head_refusal(world, defs, e, place_id)
	if why != "":
		return why
	if move_plan_of(world, place_id) != null:
		return "A move of %s burial ground is planned already: call it off first." % _possessive(_place_label(world, place_id))
	return site_refusal(world, defs, place_id, centre)


## Why `e` can't move `place_id`'s burial ground at all ("" if they can): no ground, or not its head.
static func head_refusal(world, defs, e, place_id: String) -> String:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	if pe == null or not pe.ai.has("graves_rows"):
		return "%s has no burial ground yet." % _place_label(world, place_id)
	if e == null or not e.alive or Places.head_of(world, defs, place_id) != e:
		return "Only the head of %s can move it." % _place_label(world, place_id)
	return ""


static func _possessive(name: String) -> String:
	return name + ("'" if name.ends_with("s") else "'s")


## Why the ground can't go with its marker at `centre` ("" if it can): the rules a chosen ground
## keeps (_choose), the ground's own graves (every block's: 0.97), plans and marker not counted as in
## the way. The block is the one the move would make (`move_block`: wider or longer when it takes in
## older blocks).
static func site_refusal(world, defs, place_id: String, centre: Vector2i) -> String:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	if pe == null or not pe.ai.has("graves_rows"):
		return "%s has no burial ground yet." % _place_label(world, place_id)
	var info := move_info(world, defs, place_id)
	var r := ground_rect(pe)
	var to := move_block(world, defs, place_id, centre)
	if to == r:
		return "The burial ground is there already."
	if not Rect2i(Vector2i.ZERO, Vector2i(world.map.width, world.map.height)).encloses(to.grow(CLEAR)):
		return "Too near the edge of the land."
	var area := Places.area(world, place_id)
	if not area.grow(REACH).encloses(to):
		return "Too far from %s: keep it within %d tiles of the village." % [_place_label(world, place_id), REACH]
	if to.grow(MARGIN).intersects(village(world, defs, place_id)):
		return "Too near the village: leave %d tiles between it and anything of the village." % MARGIN
	var whose := ""
	for pl in world.map.places:
		var oid := String(pl.id)
		if oid == place_id:
			continue
		var ope = world.entities.get(int(world.place_ids.get(oid, -1)))
		if ope != null and ope.ai.has("graves_rows") and ground_rect(ope).grow(1).intersects(to.grow(1)):
			whose = oid
			break
		if (pl.area as Rect2i).intersects(to.grow(CLEAR)):
			return "Too near %s: keep it %d tiles clear of a village." % [String(pl.label), CLEAR]
	for pl in world.plans:   # 0.97: another village's ground being moved there
		if pl.has(MOVE_KEY) and String(pl[MOVE_KEY]) != place_id and plan_block(pl).grow(1).intersects(to.grow(1)):
			whose = String(pl[MOVE_KEY])
			break
	if whose != "":
		return "That ground is kept for %s dead." % _possessive(_place_label(world, whose))
	var moving: Dictionary = info.moving
	var planned := {}
	for pl in world.plans:
		var p := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
		if moving.has(int(pl.get("on", -1))) or (pl.has("of") and r.has_point(p)) or String(pl.get(MOVE_KEY, "")) == place_id:
			continue
		var fp: Array = defs.get_def("structures", pl.type).footprint
		for y in int(fp[1]):
			for x in int(fp[0]):
				planned[p + Vector2i(x, y)] = true
	var near := to.grow(1)
	var clear := to.grow(CLEAR)
	for y in range(clear.position.y, clear.end.y):
		for x in range(clear.position.x, clear.end.x):
			var p := Vector2i(x, y)
			var s = world.structure_at(p)
			if s != null and moving.has(int(s.id)):
				s = null
			if near.has_point(p):
				if s != null:
					return "The %s is in the way." % String(defs.get_def("structures", String(s.type)).get("label", s.type)).to_lower()
				if not ground_fits(world, p):
					return "It needs open ground or woods all round: no water, rock, paths, or fields."
				if planned.has(p):
					return "Something is planned there."
			elif s != null and not is_grave(defs, s):
				return "Too near the %s: a burial ground is kept %d tiles clear of buildings." % [String(defs.get_def("structures", String(s.type)).get("label", s.type)).to_lower(), CLEAR]
	return ""


# --- 0.97: a move takes labour, and every block -------------------------------------------------------
# The designer (2026-12-21): "Moving the burial ground takes labour" (a job like building, shown on the
# map like a plan, worked by whoever works on it, scaled with how many graves move, and it can be
# called off), and "A move takes EVERY block of the village's burial ground".
#
# - The head's `move_graves` (move_ground) lays a move plan (`plan_move`), not the move: a plan of the
#   marker's kind on the tile the marker will stand on (drawn as a plan is), carrying MOVE_KEY (the
#   place), `home` (so its household works it as any plan laid for home: AI's build, tier 2's home
#   plan, the day step's standing plan; the player through Do → Work on it, beside it; never given up
#   by Supply), `by`, `hours`, and the block it will take (`gat` its corner, `g_cols`, `g_rows`: whole
#   numbers). Nothing to deliver. Its hours: MOVE_BASE_HOURS (the new ground laid out and the cross
#   moved) and MOVE_GRAVE_HOURS a grave (lifted with its stone, carried, and laid again): a typical
#   ground of 8-12 graves is 12-16 hours, a day and a half to two days of one villager's work, half a
#   day for a household of four; a full block of 20 is a day; three blocks, a week for one.
# - The block it will take is kept as a ground is while it waits (`ground_in`: nothing built on it or
#   against it; `_choose` won't take it for the ground's next block) and drawn on the map, fainter.
# - Done (Building.add_labour → `move_labour` → `finish_move`): every grave of the ground goes, the
#   buried with them (they keep their grave's id): the current block's graves, the plans on them, and
#   the grave plans in it, and every older block's graves (`old_graves`: graves of this place outside
#   the current block lying in rows, a row's worth or more two tiles apart: a full block left behind
#   when the ground grew; and any grave in the block off its rows). With no older block it is the 0.96
#   move (translated, the layout kept). With older blocks, one block takes them all (`shape`): the
#   older graves first in the fill order (the oldest first), then the current block's in its order;
#   COLS wide up to 2 x BLOCK_ROWS rows, then wider in steps of COLS, about square. Anything since
#   come to stand on the new block (or the tile round it) stops it: the plan lapses with its labour
#   (`graves_move_failed`). The ground may have grown meanwhile: the move takes what it is when done.
# - Called off (`call_off`, the command `call_off_graves`, the marker's sheet; or Cancel this plan):
#   the plan goes, its labour with it.
# Ties and cost: Building's plans (labour, Do, the AI's build, tiers 2 and 3, the chore board), the
# 0.96 site rules, ground_in. Nothing a tick; the older blocks are found only when a move is asked
# about (a scan of the graves near the place, cached on the structures' generation).

const MOVE_KEY := "regrave"
const MOVE_BASE_HOURS := 4
const MOVE_GRAVE_HOURS := 1
const OLD_LOOK := 64   # older blocks are looked for this far round the place's area (VILLAGE_LOOK + SEARCH + REACH, about)


static func is_move_plan(pl) -> bool:
	return pl is Dictionary and pl.has(MOVE_KEY)


## The plan moving `place_id`'s burial ground, or null.
static func move_plan_of(world, place_id: String):
	for pl in world.plans:
		if String(pl.get(MOVE_KEY, "")) == place_id:
			return pl
	return null


## The block a move plan will take.
static func plan_block(pl: Dictionary) -> Rect2i:
	return Rect2i(int(pl.gat[0]), int(pl.gat[1]), int(pl.g_cols) * 2 - 1, int(pl.g_rows) * 2 - 1)


## The blocks every move plan will take, each with the tile round it (ground_in, the map).
static func move_blocks(world) -> Array:
	var out := []
	for pl in world.plans:
		if pl.has(MOVE_KEY):
			out.append(plan_block(pl))
	return out


## Graves of `place_id` outside its current block that lie in rows: groups of graves two tiles apart
## (a row's neighbour, or the next row's) COLS or more strong, the group's first grave the place's
## (place_near). The oldest (lowest id) first.
static func old_graves(world, defs, place_id: String, pe) -> Array:
	var r := ground_rect(pe)
	var look := Places.area(world, place_id).grow(OLD_LOOK)
	var at := {}
	for s in world.structures:
		if not is_grave(defs, s):
			continue
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if look.has_point(p) and not r.has_point(p):
			at[p] = s
	var out := []
	var seen := {}
	var keys: Array = at.keys()
	keys.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	for p0 in keys:
		if seen.has(p0):
			continue
		var group := [p0]
		seen[p0] = true
		var k := 0
		while k < group.size():
			var q: Vector2i = group[k]
			k += 1
			for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
				var n: Vector2i = q + d
				if at.has(n) and not seen.has(n):
					seen[n] = true
					group.append(n)
		if group.size() < COLS:
			continue
		var first = null
		for q in group:
			if first == null or int(at[q].id) < int(first.id):
				first = at[q]
		if place_near(world, Vector2i(int(first.pos[0]), int(first.pos[1]))) != place_id:
			continue
		for q in group:
			out.append(at[q])
	out.sort_custom(func(a, b): return int(a.id) < int(b.id))
	return out


static var _info_key := []
static var _info := {}

## What a move of `place_id`'s ground takes: {old: the graves that aren't in the current block's rows
## (older blocks', and any in the block off its rows), oldest first; shape: Vector2i(cols, rows) of the
## block it makes; moving: {structure id: true} for every grave of it and its marker; graves: how
## many}. Cached on the structures' generation.
static func move_info(world, defs, place_id: String) -> Dictionary:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	var key := [world.get_instance_id(), place_id, int(world.structures_gen), world.structures.size(), world.plans.size(),
			str(pe.ai.get("graves_at", [])) if pe != null else "", int(pe.ai.get("graves_rows", 0)) if pe != null else 0, cols_of(pe)]
	if key == _info_key:
		return _info
	var r := ground_rect(pe)
	var on_slot := {}
	for p in slots(pe):
		on_slot[p] = true
	var old := old_graves(world, defs, place_id, pe) if pe != null else []
	var moving := {}
	var cur := 0
	var off := []
	for s in world.structures:
		var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
		if not r.has_point(p):
			continue
		if is_grave(defs, s):
			moving[int(s.id)] = true
			if on_slot.has(p):
				cur += 1
			else:
				off.append(s)   # (set down in the block by hand, off its rows)
		elif place_of_marker(defs, s) == place_id:
			moving[int(s.id)] = true
	off.sort_custom(func(a, b): return int(a.id) < int(b.id))
	old.append_array(off)
	for s in old:
		moving[int(s.id)] = true
	_info_key = key
	_info = {"old": old, "shape": shape(pe, old.size()), "moving": moving, "graves": cur + old.size()}
	return _info


## The block (cols, rows) a ground makes when it takes in `n_old` more graves: as it is with none;
## else room for them and every slot of the current block, COLS wide up to 2 x BLOCK_ROWS rows, then
## wider in steps of COLS (about square).
static func shape(pe, n_old: int) -> Vector2i:
	var rows := int(pe.ai.get("graves_rows", OLD_ROWS)) if pe != null else BLOCK_ROWS
	if n_old <= 0:
		return Vector2i(cols_of(pe), rows)
	var needed := n_old + slots(pe).size()
	var k := maxi(1, ceili(sqrt(float(needed) / float(COLS * BLOCK_ROWS * 2))))
	var cols := COLS * k
	return Vector2i(cols, ceili(float(needed) / float(cols)))


## The block a move of `place_id`'s ground would make with its marker at `centre`.
static func move_block(world, defs, place_id: String, centre: Vector2i) -> Rect2i:
	var sh: Vector2i = move_info(world, defs, place_id).shape
	return Rect2i(centre - middle(sh.x, sh.y), Vector2i(sh.x * 2 - 1, sh.y * 2 - 1))


## The hours a move of `place_id`'s ground takes at full strength.
static func move_hours(world, defs, place_id: String) -> int:
	return MOVE_BASE_HOURS + MOVE_GRAVE_HOURS * int(move_info(world, defs, place_id).graves)


## `e` (its head) plans to move `place_id`'s burial ground so its marker stands at `centre` (see
## above): "" when the plan is laid, else why not. The command `move_graves`.
static func move_ground(world, defs, e, place_id: String, centre: Vector2i) -> String:
	var why := move_refusal(world, defs, e, place_id, centre)
	if why != "":
		return why
	var info := move_info(world, defs, place_id)
	var to := move_block(world, defs, place_id, centre)
	var plan := {"id": world.new_id(), "type": MARKER, "pos": [centre.x, centre.y], "delivered": {}, "labour": 0.0, "home": place_id, "by": int(e.id),
			MOVE_KEY: place_id, "hours": move_hours(world, defs, place_id), "gat": [to.position.x, to.position.y],
			"g_cols": int(info.shape.x), "g_rows": int(info.shape.y)}
	world.plans.append(plan)
	world.record("planned", [e.id], {"plan": int(plan.id), "type": MARKER, MOVE_KEY: place_id, "graves": int(info.graves), "hours": int(plan.hours)})
	return ""


## Why `e` can't call off the move of `place_id`'s ground ("" if they can): there's none, or they
## aren't its head (nor who planned it).
static func call_off_refusal(world, defs, e, place_id: String) -> String:
	var pl = move_plan_of(world, place_id)
	if pl == null:
		return "No move of the burial ground is planned."
	if e == null or not e.alive or (Places.head_of(world, defs, place_id) != e and int(pl.get("by", -1)) != int(e.id)):
		return "Only the head of %s can call it off." % _place_label(world, place_id)
	return ""


## The move called off: the plan gone, its labour with it, anyone at it stopped. The command
## `call_off_graves`.
static func call_off(world, defs, e, place_id: String) -> String:
	var why := call_off_refusal(world, defs, e, place_id)
	if why != "":
		return why
	var pl = move_plan_of(world, place_id)
	world.plans.erase(pl)
	for id in world.entity_ids():
		var o = world.entities[id]
		if o.action != null and o.action is Dictionary and String(o.action.get("type", "")) == "build" and int(o.action.get("plan", -1)) == int(pl.id):
			o.action = null
	world.record("plan_cancelled", [e.id], {"type": MARKER, MOVE_KEY: place_id}, true)
	return ""


## Labour on a move plan (Building.add_labour hands it here, from every tier); true when it finished it.
static func move_labour(world, defs, e, plan: Dictionary, seconds: int) -> bool:
	var Building = Lazy.l("res://sim/systems/building.gd")
	var Work = Lazy.l("res://sim/systems/work.gd")
	var did: float = seconds * Lazy.l("res://sim/systems/needs.gd").work_capacity(defs, e)
	Building.hand(plan, e, roundi(minf(did, maxf(0.0, float(plan.hours) * Clock.HOUR - float(plan.labour)))), 0)
	plan.labour = float(plan.labour) + did
	Work.Share.credit(world, defs, e, float(seconds) / Clock.HOUR)
	Work.grow_skill(defs, e, "construction", float(seconds) / Clock.HOUR)
	if float(plan.labour) < float(plan.hours) * Clock.HOUR:
		return false
	finish_move(world, defs, plan, e)
	return true


## Why the ground can't come down on `to` now ("" if it can): only what has come since the plan to
## stand on the block or the tile round it, or ground no longer open.
static func _landing_refusal(world, defs, to: Rect2i, moving: Dictionary) -> String:
	var near := to.grow(1)
	if not Rect2i(Vector2i.ZERO, Vector2i(world.map.width, world.map.height)).encloses(near):
		return "The ground runs off the land."
	for y in range(near.position.y, near.end.y):
		for x in range(near.position.x, near.end.x):
			var p := Vector2i(x, y)
			var s = world.structure_at(p)
			if s != null and not moving.has(int(s.id)):
				return "The %s stands on the new ground." % String(defs.get_def("structures", String(s.type)).get("label", s.type)).to_lower()
			if not world.map.ground_walkable(p):
				return "The new ground is no longer open."
	return ""


## The move done (the plan's labour all in): every grave of the ground to the new block (see above).
static func finish_move(world, defs, plan: Dictionary, e) -> void:
	world.plans.erase(plan)
	var place_id := String(plan[MOVE_KEY])
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	if pe == null or not pe.ai.has("graves_rows"):
		return
	var by := int(plan.get("by", e.id if e != null else -1))
	var who := [by] if world.entities.has(by) else ([e.id] if e != null else [])   # (the head who planned it: the work was everyone's)
	var pc = world.pc_entity()
	var ours: bool = by == world.pc or (pc != null and Places.home_id(world, pc) == place_id)
	var centre := Vector2i(int(plan.pos[0]), int(plan.pos[1]))
	var info := move_info(world, defs, place_id)
	var to := move_block(world, defs, place_id, centre)
	var why := _landing_refusal(world, defs, to, info.moving)
	if why != "":
		world.record("graves_move_failed", who, {"place": place_id, "why": why, "by": by}, ours)
		return
	var r := ground_rect(pe)
	var old: Array = info.old
	var count := 0
	var plans_of := []
	for pl in world.plans:
		var p := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
		if pl.has("of") and r.has_point(p):
			plans_of.append(pl)
	if old.is_empty() and to.size == r.size:   # the 0.96 move: the block translated, its layout kept
		var shift := to.position - r.position
		var moved := {}
		for s in world.structures:
			var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
			if r.has_point(p) and (is_grave(defs, s) or place_of_marker(defs, s) == place_id):
				s.pos = [p.x + shift.x, p.y + shift.y]
				moved[int(s.id)] = true
				if is_grave(defs, s):
					count += 1
		for pl in world.plans:
			var p := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
			if moved.has(int(pl.get("on", -1))) or plans_of.has(pl):
				pl.pos = [p.x + shift.x, p.y + shift.y]
		pe.ai["graves_at"] = [to.position.x, to.position.y]
		pe.ai["graves_dir"] = -1 if to.end.y <= village(world, defs, place_id).position.y else 1   # (as _choose: north of the village, filled from the bottom)
	else:   # older blocks too: one block, the older graves first, then the current block's in its order
		var index := {}
		var was := slots(pe)
		for i in was.size():
			index[was[i]] = i
		var cur := []   # [slot index, grave or plan]
		for s in world.structures:
			var p := Vector2i(int(s.pos[0]), int(s.pos[1]))
			if r.has_point(p) and is_grave(defs, s) and index.has(p):
				cur.append([int(index[p]), s])
		for pl in plans_of:
			var p := Vector2i(int(pl.pos[0]), int(pl.pos[1]))
			cur.append([int(index.get(p, was.size())), pl])
		var sh: Vector2i = info.shape
		pe.ai["graves_at"] = [to.position.x, to.position.y]
		pe.ai["graves_rows"] = sh.y
		if sh.x == COLS:
			pe.ai.erase("graves_cols")
		else:
			pe.ai["graves_cols"] = sh.x
		pe.ai["graves_dir"] = -1 if to.end.y <= village(world, defs, place_id).position.y else 1
		var now := slots(pe)
		var on := {}   # grave id -> its new tile (the plans on it follow)
		var used := {}
		for k in old.size():
			var at: Vector2i = now[k]
			on[int(old[k].id)] = at
			used[k] = true
		var spare := []
		for c in cur:
			var k: int = old.size() + int(c[0])
			if k < now.size() and not used.has(k):
				used[k] = true
				_put(c[1], now[k], on)
			else:
				spare.append(c[1])
		var k2 := 0
		for thing in spare:   # (a plan off the rows: the first free slots left)
			while k2 < now.size() and used.has(k2):
				k2 += 1
			if k2 < now.size():
				used[k2] = true
				_put(thing, now[k2], on)
		for s in old:
			var at: Vector2i = on[int(s.id)]
			s.pos = [at.x, at.y]
		for s in world.structures:
			if is_grave(defs, s) and on.has(int(s.id)):
				count += 1
		for pl in world.plans:   # a headstone being raised over a grave, or a mend, goes with it
			if on.has(int(pl.get("on", -1))):
				var at: Vector2i = on[int(pl.on)]
				pl.pos = [at.x, at.y]
	world.index_structures(defs)
	set_marker(world, defs, place_id)
	world.record("graves_moved", who, {"place": place_id, "graves": count, "x": to.position.x, "y": to.position.y, "by": by, "old": old.size()}, true)


static func _put(thing: Dictionary, at: Vector2i, on: Dictionary) -> void:
	thing.pos = [at.x, at.y]
	if not thing.has("delivered"):
		on[int(thing.id)] = at   # (a grave, not a plan: the plans on it follow)
