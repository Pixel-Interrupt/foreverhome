extends RefCounted
## Groups and leaders (Slice 6, piece G; design 4.6 "Groups and leaders", 4.2.2 "nature drives
## the people threat"). A group is an entity of kind "group" (data/groups gives its kind:
## succession rule, the leader's and members' bond types, the decisions its leader makes,
## whether it camps) joined to people by two bond types (data/bonds/groups.json): one leader,
## any number of members. A group's opinion of anyone is its leader's (Social.opinion), its
## people's belonging comes from the bond (Needs.belonging_target), its people defend each
## other (Combat's ally rule through Groups.defence).
##
## Bands: people starved out of a settlement (Chronicle._leave -> `leave`) wander; two or more
## within a season band together at a camp in the wild (a lean-to, `camp` on the group: its
## `pos`; Places.home_id answers "group:<id>" for them, so the tiers and the AI treat the camp
## as home). The strongest leads. A band lives by gathering and hunting around the camp, raids
## the fullest store within reach when hungry (the whole band, through Raids: bold when three
## or more, so engaged they fight rather than run), moves camp when the land is picked clean,
## and breaks up when down to one. A band's leader can be asked to bring the band in to settle
## (`join_us`). (0.79: the player's companies are gone.) Members whose opinion of the leader falls below
## LEAVE_BELOW leave; a member whose standing beats the leader's by OVERTHROW_MARGIN while
## thinking ill of them brings on the succession rule: `overthrown`.
##
## `day` is the day step's (one call from Chronicle.day); `hour` runs every game hour from
## Sim.step in live play (decisions at night, membership at midnight). Everything that shapes
## a decision is on entities and bonds, so a reloaded world goes on the same.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const WAYLAY := "res://sim/systems/waylay.gd"   # 1.6: robbed on the road
const Clock := preload("res://sim/core/clock.gd")
const Entity := preload("res://sim/state/entity.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Work := preload("res://sim/systems/work.gd")
const Fire := preload("res://sim/systems/fire.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Priorities := preload("res://sim/systems/priorities.gd")   # 0.46: food that won't keep
const AI := preload("res://sim/systems/ai.gd")
const Combat := preload("res://sim/systems/combat.gd")

const CAMP_STRUCTURE := "lean_to"
const WANDER_DAYS := 15          # a leaver alone this long (a season) moves on and is forgotten
const BAND_WITHIN_DAYS := 15     # leavers within a season of each other band together
const JOIN_REACH := 60           # tiles from a leaver's old home within which they join a band's camp
const CAMP_REACH := 25           # tiles from the camp a band gathers and hunts within
const CAMP_FROM_PLACES := 20     # a camp keeps this far from any settlement's map area (the candidates, map-derived)
# 0.72.1 (playtest: "Make sure bands camp a ways away from a village border - currently they park right
# on the doorstep and there's like four tiles between them and my palisades. I guess it could vary if
# the leader is aggressive or timid? Up to you."): a camp keeps its berth from every village's settled
# footprint as it stands now (`footprints`: the area as it has grown, and what is built out about it,
# Graves.village: palisades, fields, pens), measured from the camp's own ground: by the leader's
# nature, a bold one camps nearer, a timid one further off, anyone else between.
const BERTH := {"bold": 16, "timid": 35}
const BERTH_PLAIN := 25
const CAMP_FROM_CAMPS := 16
const CAMP_GRID := 4             # candidate camp spots are looked for on this grid of tiles
const MIN_MOVE_DAYS := 5
const BOLD_AT := 3               # a band this big fights back on a raid rather than running
const JOIN_OPINION := 20.0       # a band's leader must think this much of you to bring the band in
const LEAVE_BELOW := -10.0       # a member thinking less than this of the leader leaves
const OVERTHROW_MARGIN := 20.0   # a member's standing this far above the leader's, disliking them, is a coup
const WELCOME := 20.0            # what a band's people think of each other when they band together
const EXPELLED := -20.0
const AWAKE := 16 * Clock.HOUR
const ASLEEP := 8 * Clock.HOUR
const NONE := {}
const NO_LIST := []
const BANDS := "res://sim/systems/bands.gd"   # 0.77: bands grow teeth

static var _camp_candidates := {}   # map id -> candidate camp centres (map-derived, so shared)
static var _camp_spots := {}        # "map|x,y|tag" -> tagged tiles within CAMP_REACH of a camp


# --- reading groups -------------------------------------------------------------------------

static func kind_of(defs, g) -> Dictionary:
	return defs.get_def("groups", String(g.ai.get("type", "")))


## Living groups, in id order.
static func groups(world) -> Array:
	var out := []
	for id in world.entity_ids():
		var g = world.entities[id]
		if g.kind == "group" and g.alive:
			out.append(g)
	return out


static func leader_id(g) -> int:
	return int(g.ai.get("leader", -1))


static func leader(world, g):
	return world.entities.get(leader_id(g))


## Someone's bond to a group (any group bond type), or {}.
static func bond_of(world, e_id: int) -> Dictionary:
	# 0.49 (speed): their own bonds (World.bond_index: in the list's order), not every bond in the
	# world (637 in the player's; asked on every think through Requests.employment).
	for b in world.bond_index().get(e_id, NO_LIST):
		if b.a == e_id:
			var o = world.entities.get(b.b)
			if o != null and o.kind == "group":
				return b
	return NONE


## The living group someone leads or belongs to, or null.
## 1.1 (band_orphan_lookup; the designer: "I click bands, caravan, sedgeham, and then nothing
## happens"): the first LIVING group among their bonds. A band left behind as a stub on another map
## (Atlas._stub keeps its bonds) came first in the player's list and read as "no band", so every
## order made a new band of one that the Band menu never showed.
static func group_of(world, e):
	for b in world.bond_index().get(e.id, NO_LIST):
		if b.a == e.id:
			var g = world.entities.get(b.b)
			if g != null and g.kind == "group" and g.alive:
				return g
	return null


## 1.1 (band_orphan_lookup), on load: the player's bonds to groups that no longer live (a band left
## behind on another map) go, and anyone bound to more than one living group keeps the newest; a
## group so left with nobody ends quietly (no event: it was never shown). The designer's world had
## eight bands of one, each an order that seemed to do nothing. Returns how many groups ended.
static func repair_bonds(world, defs) -> int:
	var pc_id := int(world.pc)
	var changed := false
	for b in world.bonds.duplicate():
		var g = world.entities.get(b.b)
		if int(b.a) == pc_id and g != null and g.kind == "group" and not g.alive:
			world.bonds.erase(b)
			changed = true
	if changed:
		world.touch_bonds()
	var newest := {}   # person -> the newest living group they are bound to
	for b in world.bonds:
		var g = world.entities.get(b.b)
		if g == null or g.kind != "group" or not g.alive:
			continue
		var p = world.entities.get(b.a)
		if p == null or p.kind != "person":
			continue
		newest[int(b.a)] = maxi(int(newest.get(int(b.a), -1)), int(g.id))
	var ended := 0
	var dropped := {}
	for b in world.bonds.duplicate():
		var g = world.entities.get(b.b)
		if g == null or g.kind != "group" or not g.alive or not newest.has(int(b.a)):
			continue
		if int(g.id) != int(newest[int(b.a)]):
			world.bonds.erase(b)
			dropped[int(g.id)] = g
			changed = true
	if changed:
		world.touch_bonds()
	for gid in dropped:
		var g = dropped[gid]
		if not world.bonds.any(func(x): return int(x.b) == int(gid)):
			if g.ai.has("trip"):
				Lazy.l("res://sim/systems/trip.gd")._index(world, g, false)
			Lazy.l("res://sim/systems/rustle.gd").loose(world, defs, g)   # 1.7
			g.alive = false
			g.died = world.time
			g.ai["leader"] = -1
			ended += 1
	if ended > 0:
		world._home_cache = {}
	return ended


static func leads(world, e) -> bool:
	var g = group_of(world, e)
	return g != null and leader_id(g) == e.id


## A group's living people (the leader first, then by id).
static func members(world, g) -> Array:
	var out := []
	var lead = leader(world, g)
	if lead != null and lead.alive:
		out.append(lead)
	for b in world.bonds:
		if b.b != g.id:
			continue
		var e = world.entities.get(b.a)
		if e != null and e.kind == "person" and e.alive and e.id != leader_id(g) and not out.has(e):
			out.append(e)
	return out


## A member's bond to a group (not the leader's), or {}.
static func member_bond(world, g, e_id: int) -> Dictionary:
	for b in world.bonds:
		if b.a == e_id and b.b == g.id:
			return b
	return NONE


## Everyone's mean opinion of someone within the group (the leader's standing against a
## member's), 0 with no one else to ask.
static func standing(world, who: int, people: Array) -> float:
	var total := 0.0
	var n := 0
	for m in people:
		if m.id != who:
			total += Social.opinion(world, m.id, who)
			n += 1
	return total / n if n > 0 else 0.0


## The camp's rectangle (a camping group), else an empty one.
static func camp_rect(g) -> Rect2i:
	return Places.camp_rect(g)


## 1.5: a bed for `e` at the camp: in its own shelter (the one its fire is in) first, then any free one
## about it. A camp's outskirts count as its own (Places.in_area), so a band that had moved on a few
## tiles, or broken up and begun again, was bedded in the shelter it had left, its fire weeks out, and
## froze in the first storm of winter beside a camp with a fire lit.
static func camp_bed(world, defs, g, e) -> Vector2i:
	var s = camp_fire(world, g)
	if s != null:
		var fp: Array = defs.get_def("structures", s.type).footprint
		var taken: Dictionary = Places.roster(world).taken
		for dy in fp[1]:
			for dx in fp[0]:
				var p := Vector2i(int(s.pos[0]) + dx, int(s.pos[1]) + dy)
				if not taken.has(p) or e.bed == p:
					return p
	return Places.free_bed(world, defs, camp_rect(g), e)


## The camp's shelter (the lean-to inside the camp), or null.
static func camp_fire(world, g):
	if g.pos == null:
		return null
	var fid := int(g.ai.get("fire", -1))
	for s in world.structures:
		if int(s.id) == fid:
			return s
	return null


## Loyalty in a word, for the Lead sheet: how a member feels about the leader.
static func loyalty_words(world, member, lead) -> String:
	var v := Social.opinion(world, member.id, lead.id)
	if v >= 50.0:
		return "devoted"
	if v >= 20.0:
		return "loyal"
	if v >= 0.0:
		return "willing"
	if v > LEAVE_BELOW:
		return "wavering"
	return "about to leave"


# --- the ally rule (Combat._call_allies) ----------------------------------------------------

## Whether `p` is bound to defend `target` through a group they share: {} if not, else
## {"bond": p's group bond, "toward": whose opinion the honour roll reads} (a member fights by
## their loyalty to the leader; a leader by what they think of the one attacked). Someone whose
## stance is flight (a thief on a raid) defends no one.
static func defence(world, defs, p_id: int, target_id: int) -> Dictionary:
	var pb := bond_of(world, p_id)
	if pb.is_empty():
		return NONE
	var tb := bond_of(world, target_id)
	if tb.is_empty() or tb.b != pb.b:
		return NONE
	var g = world.entities.get(pb.b)
	var p = world.entities.get(p_id)
	if g == null or not g.alive or p == null or String(p.stance.get("intent", "")) == "flee":
		return NONE
	if not _role_has(defs, pb, "defend_from_aggressor"):
		return NONE
	return {"bond": pb, "toward": target_id if leader_id(g) == p_id else leader_id(g)}


## Whether the person side of a group bond carries an obligation.
static func _role_has(defs, bond: Dictionary, action: String) -> bool:
	var d: Dictionary = defs.get_def("bonds", bond.type)
	var roles: Array = d.roles.keys()
	if roles.is_empty():
		return false
	for ob in d.roles[roles[0]].get("obligations", NO_LIST):
		if ob.action == action:
			return true
	return false


# --- forming and ending -------------------------------------------------------------------------

static func _new_group(world, defs, type: String, name: String, pos) -> Entity:
	var g := Entity.new()
	g.id = world.new_id()
	g.kind = "group"
	g.name = name
	g.born = world.time
	g.pos = pos
	g.persistent = true
	g.ai = {"type": type, "leader": -1}
	world.add(g)
	return g


static func _bind(world, defs, e, g, as_leader: bool) -> Dictionary:
	var kd := kind_of(defs, g)
	var type: String = kd.leader.bond if as_leader else kd.member.bond
	var old := member_bond(world, g, e.id)
	if not old.is_empty():
		world.bonds.erase(old)
		world.touch_bonds()
	var b := Social.form(world, type, e.id, g.id, {}, true)
	if as_leader:
		g.ai["leader"] = e.id
	return b


static func _unbind(world, e, g) -> void:
	for b in world.bonds.duplicate():
		if b.a == e.id and b.b == g.id:
			world.bonds.erase(b)
			world.touch_bonds()
	world._home_cache = {}
	if leader_id(g) == e.id:
		g.ai["leader"] = -1


static func join(world, defs, e, g) -> void:
	_bind(world, defs, e, g, false)
	e.ai.erase("wandering")
	world.record("joined_group", [e.id, g.id], {"name": g.name}, true)


## Someone leaves a group ("left": by their own choice; "expelled": the leader's). A band's
## leaver wanders again; anyone else keeps their home.
static func _leave_group(world, defs, e, g, how: String) -> void:
	var lead = leader(world, g)
	surface(world, defs, e)
	var out: bool = g.ai.has("trip") and Lazy.l("res://sim/systems/trip.gd").out_with_band(world, e)
	_unbind(world, e, g)
	if out:
		Lazy.l("res://sim/systems/share.gd").way_home(world, defs, e)   # 1.7 (band_way_home)
	if how == "expelled":
		world.record("expelled", [lead.id if lead != null else -1, e.id], {"group": g.id, "name": g.name}, true)
		if lead != null:
			Social.shift(world, e.id, lead.id, EXPELLED)
	else:
		world.record("left_group", [e.id, g.id], {"name": g.name}, true)
	if kind_of(defs, g).camp:
		e.bed = null
		if Places.home_id(world, e) == "":
			_wander(world, e, Places.GROUP_HOME + str(g.id))


static func disband(world, defs, g, why: String) -> void:
	Lazy.l("res://sim/systems/rustle.gd").loose(world, defs, g)   # 1.7: animals it had taken go wild
	var people := members(world, g)
	for e in people:
		surface(world, defs, e)
		_unbind(world, e, g)
	for b in world.bonds.duplicate():  # the dead's bonds too
		if b.b == g.id:
			world.bonds.erase(b)
			world.touch_bonds()
	world._home_cache = {}
	g.alive = false
	g.died = world.time
	g.ai["leader"] = -1
	world.record("disbanded", [g.id], {"name": g.name, "why": why}, true)
	if kind_of(defs, g).camp:
		for e in people:
			e.bed = null
			if Places.home_id(world, e) == "":
				_wander(world, e, Places.GROUP_HOME + str(g.id))
	# The lean-to stays where it stood: a trace of them, and a roof for whoever finds it.


## 0.83.2 (guard0832, playtest: the Redbank band's last two killed at their camp at five in the
## morning, and Southdale still "had a band camped near" until midnight's membership pass): a group
## with nobody living left ends at once (live, from Needs.die; on load, `end_empty`, so an older
## world heals). A trip's band lives and ends with its trip, as in `_membership`. True if it ended.
static func end_if_empty(world, defs, g) -> bool:
	if g == null or g.kind != "group" or not g.alive:
		return false
	var kd := kind_of(defs, g)
	if kd.is_empty() or kd.get("trip", false) or not members(world, g).is_empty():
		return false
	disband(world, defs, g, "no one left")
	return true


## On load: every living group with nobody living left ends (`end_if_empty`). How many ended.
static func end_empty(world, defs) -> int:
	var n := 0
	for g in groups(world):
		if end_if_empty(world, defs, g):
			n += 1
	return n


## 0.77: out of tier 3 (a far band's member: systems/bands.gd) before anything changes who they are.
static func surface(world, defs, e) -> void:
	if e.tier == 3:
		Lazy.l("res://sim/systems/tier3.gd").lift_one(world, defs, e)


# --- leavers and wanderers -------------------------------------------------------------------------

## Chronicle._leave's body: someone hungry gives up on a place. They keep their things and
## go into the wild as a wanderer (ai.wandering), with no home; Groups' daily pass bands
## wanderers together, or forgets one left alone too long (the old behaviour).
static func leave(world, e, place_id: String) -> void:
	for b in Social.bonds_of(world, e.id, "home"):
		world.bonds.erase(b)
		world.touch_bonds()
	for b in Social.bonds_of(world, e.id, "employer"):
		world.bonds.erase(b)
		world.touch_bonds()
	world._home_cache = {}
	e.bed = null
	e.tier = 2
	e.action = null
	e.t2 = {}
	for k in ["goal", "next_think", "idle_until", "visit"]:  # the AI's memory of home; immunity (ai.immune) stays
		e.ai.erase(k)
	world.record("left", [e.id], {"name": e.name, "place": place_id}, true)
	Lazy.l("res://sim/systems/whereabouts.gd").been(world, [e], place_id)   # 1.6: they know the way back
	_wander(world, e, place_id)


static func _wander(world, e, from: String) -> void:
	e.ai["wandering"] = {"since": world.time, "from": from}
	e.ai.erase("raid")
	e.ai.erase("commit")
	e.hostile = false
	Combat.leave_combat(world, e)


## Living people with no home and no group who are wandering, in id order.
static func wanderers(world) -> Array:
	var out := []
	for e in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if e.kind == "person" and e.alive and e.id != world.pc and e.ai.has("wandering") and bond_of(world, e.id).is_empty() and Places.home_id(world, e) == "":
			out.append(e)
	return out


## Forgotten for good: the old leaving (their things, opinions and bonds go with them).
static func forget(world, e) -> void:
	Combat.leave_combat(world, e)
	for s in e.inventory:
		world.ledger_change(s.item, -int(s.qty))
	for k in world.opinions.keys():
		if k.x == e.id or k.y == e.id:
			world.opinions.erase(k)
	for b in Social.bonds_of(world, e.id):
		world.bonds.erase(b)
		world.touch_bonds()
	world._home_cache = {}
	world.entities.erase(e.id)
	world._ids_cache = []
	world.record("passed_on", [], {"name": e.name})


## Wanderers join a band camped within reach of where they came from; failing that, two or
## more who left within a season of each other found one; one alone too long moves on.
static func _wanderers(world, defs) -> void:
	var ws := wanderers(world)
	if ws.is_empty():
		return
	var bands := groups(world).filter(func(g): return kind_of(defs, g).camp and g.pos != null)
	var Bands = Lazy.l(BANDS)
	var waiting := []
	for w in ws:
		var from := _from_pos(world, w)
		var best = null
		var best_d := 1e9
		var left_from := String(w.ai.wandering.get("from", ""))
		for g in bands:
			if left_from == Places.GROUP_HOME + str(g.id) or Bands.full(world, defs, g):
				continue   # 0.77: not back to the band they left; a full band takes nobody more
			var d: float = (Vector2(g.pos) - Vector2(from)).length()
			if d <= JOIN_REACH and d < best_d:
				best = g
				best_d = d
		if best != null:
			var lead = leader(world, best)
			join(world, defs, w, best)
			if lead != null:
				Social.shift(world, w.id, lead.id, WELCOME)
				Social.shift(world, lead.id, w.id, WELCOME)
			w.pos = best.pos
			var bed := Places.free_bed(world, defs, camp_rect(best), w)
			w.bed = bed if bed.x >= 0 else null
		else:
			waiting.append(w)
	# Those still waiting band together: leavers within a season of each other from within
	# JOIN_REACH of the same place (bands are local; the map is big).
	var alone := []
	while waiting.size() >= 2:
		var first = waiting[0]
		var since: int = int(first.ai.wandering.since)
		var origin := _from_pos(world, first)
		var party := waiting.filter(func(w): return absi(int(w.ai.wandering.since) - since) <= BAND_WITHIN_DAYS * Clock.DAY \
				and (Vector2(_from_pos(world, w)) - Vector2(origin)).length() <= JOIN_REACH)
		if party.size() < 2:
			waiting.erase(first)
			alone.append(first)  # nobody to band with: still alone, still counted below
			continue
		if not Bands.room(world, defs) or not found_band(world, defs, party):   # 0.77: at most `bands.most` on the map
			break
		for w in party:
			waiting.erase(w)
	var food := _food_need(defs)
	for w in alone + waiting:
		if world.time - int(w.ai.wandering.since) >= WANDER_DAYS * Clock.DAY:
			forget(world, w)
		elif w.needs.get(food, 100.0) < LEAN_BELOW and (w.tier != 1 or world.skipping):
			# 0.63 (Doran, the last of the Blackmere band, starving alone at the east edge for days on
			# end, his band gone): a wanderer going hungry with nobody to band with is taken in where a
			# village can feed one more (`refuge_for`), as a lean band's hungriest is; nowhere, and they
			# wander on until the season is out, as before. Out of the player's sight.
			var place := refuge_for(world, defs, w.pos if w.pos != null else _from_pos(world, w))
			if place != "":
				_take_in(world, defs, w, place)
				world.record("took_refuge", [w.id], {"place": place, "name": ""}, true)


## Where a wanderer came from, as a tile: their old place's middle, or where they stand.
static func _from_pos(world, w) -> Vector2i:
	var from := String(w.ai.get("wandering", NONE).get("from", ""))
	var area := Places.area(world, from)
	if area.size != Vector2i.ZERO:
		return area.get_center()
	return w.pos if w.pos != null else world.map.spawn


## A band at a camp in the wild near where its people came from; the strongest leads. False
## when no camp can be found.
static func found_band(world, defs, party: Array, extra := {}) -> bool:   # 0.39: `extra` joins band_formed's data (the storyteller's bands)
	var kind := ""
	for id in defs.ids("groups"):
		if defs.get_def("groups", id).camp:
			kind = id
			break
	if kind == "":
		return false
	var lead = _strongest(world, party, null)
	var spot := camp_spot(world, defs, Lazy.l(WAYLAY).camp_near(world, _from_pos(world, lead), Lazy.l(WAYLAY).greed_of(defs, lead)), Vector2i(-1, -1), berth(defs, lead))   # 1.6: one of greed's by a road loads go down
	if spot.x < 0:
		return false
	var g := _new_group(world, defs, kind, _band_name(world, defs, kind, lead), spot)
	_place_camp(world, defs, g, spot)
	_bind(world, defs, lead, g, true)
	var who := [lead.id]
	for w in party:
		if w != lead:
			_bind(world, defs, w, g, false)
			who.append(w.id)
	for w in party:
		w.ai.erase("wandering")
		w.pos = spot
		w.tier = 2
		w.action = null
		var bed := camp_bed(world, defs, g, w)
		w.bed = bed if bed.x >= 0 else null
		for o in party:
			if o != w:
				Social.shift(world, w.id, o.id, WELCOME)
	g.ai["moved"] = world.time
	var data := {"group": g.id, "name": g.name, "from": String(lead.ai.get("wandering", NONE).get("from", ""))}
	data.merge(extra)
	world.record("band_formed", who, data, true)
	return true


static func _band_name(world, defs, kind: String, lead) -> String:
	var used := {}
	for id in world.entity_ids():
		used[world.entities[id].name] = true
	for n in defs.get_def("groups", kind).get("names", NO_LIST):
		if not used.has(n):
			return n
	return "%s's band" % lead.name


## The strongest of a party: Strength, then HP, then the lowest id. `old` (the leader being
## replaced) is passed over.
static func _strongest(world, party: Array, old):
	var best = null
	for e in party:
		if e == old:
			continue
		if best == null or _might(e) > _might(best) or (_might(e) == _might(best) and e.id < best.id):
			best = e
	return best


static func _might(e) -> int:
	return int(e.attributes.get("strength", 10)) * 100 + int(e.hp)


# --- the camp -------------------------------------------------------------------------------

## A camp centre in the wild nearest `near`: on the candidate grid, walkable with room for
## the lean-to beside it, forest close, well away from every settlement and other camp, and
## (when moving) at least CAMP_REACH from `avoid` so the land is fresh. One of the nearest few,
## by the world's RNG. (-1, -1) when there is none. `keep` (0.72.1): the berth from every village's
## footprint (`berth`); with nowhere that far on the map, the nearest that keeps the map's own
## CAMP_FROM_PLACES does (an old small map), unless `strict`.
static func camp_spot(world, defs, near: Vector2i, avoid: Vector2i, keep := BERTH_PLAIN, strict := false, kind := "") -> Vector2i:
	var cands := _candidates(world)
	var taken := []
	for g in groups(world):
		if g.pos != null:
			taken.append(g.pos)
	# 0.72.1 (speed: ~1 s on a loaded dev PC, one step at midnight: every candidate tested, then all
	# ~14,000 sorted by a script comparison, for the first sixteen at most): the candidates taken
	# nearest `near` first (by distance, then row, then column: the order the sort gave), each
	# tested as it comes, until as many open spots as are read below are found. The same spots.
	# 0.72.1 (bands): a spot short of the village berth (`keep`) is only a fallback (`loose`).
	var feet := footprints(world, defs)
	var CW = Lazy.l("res://sim/systems/culture.gd")
	var wanted := 16 if avoid.x >= 0 else 4
	var by_d := {}
	for c in cands:
		var p: Vector2i = c
		if avoid.x >= 0 and (Vector2(p) - Vector2(avoid)).length() < CAMP_REACH:
			continue
		var d: float = (Vector2(p) - Vector2(near)).length()
		var at = by_d.get(d)
		if at == null:
			by_d[d] = [p]
		else:
			at.append(p)
	var ds: Array = by_d.keys()
	ds.sort()
	var open := []
	var loose := []   # (clear of the map's areas, short of the berth: the fallback)
	var edge := []    # (0.87: outside every border but within BORDER_BERTH of one: before the fallback)
	for d in ds:
		var ring: Array = by_d[d]
		if ring.size() > 1:
			ring.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
		for p in ring:
			var near_camp := false
			for t in taken:
				if (Vector2(p) - Vector2(t)).length() < CAMP_FROM_CAMPS:
					near_camp = true
					break
			if near_camp or not _clear(world, defs, p):
				continue
			if too_near(feet, p, keep) or CW.inside(world, p):   # 0.78: nor inside a village's border
				loose.append(p)
				continue
			if _by_border(CW.borders(world), p):   # 0.87: short of the border's berth: second choice
				edge.append(p)
				continue
			open.append(p)
		if open.size() >= wanted:
			break
	if open.is_empty():
		open = edge
	if open.is_empty() and not strict:
		open = loose
	if open.is_empty():
		return Vector2i(-1, -1)
	if avoid.x >= 0:   # 0.63: a band moving on looks for water close by (to drink, and fish), among the nearer spots
		var wet := []
		for i in mini(16, open.size()):
			if _water_near(world, open[i], CAMP_WATER):
				wet.append(open[i])
		if not wet.is_empty():
			open = wet
		if kind != "":   # 0.93 (cute villages): the nearer spots that fit the village the band would make first (they may settle there)
			var Siting = Lazy.l("res://sim/systems/siting.gd")
			var ranked := []
			for i in mini(16, open.size()):
				ranked.append([-Siting.fit(world, defs, kind, open[i]), i, open[i]])
			ranked.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
			var front := []
			for it in ranked:
				front.append(it[2])
			open = front + open.slice(front.size())
	return open[world.rng.randi_range(0, mini(4, open.size()) - 1)]


## 0.87 (playtest: "maybe change it a little so bands move further away from village borders, still
## sounds like they're quite close"): a new camp keeps BORDER_BERTH tiles beyond every village's
## border as well as its berth from the village, so a border growing a little doesn't close round it
## at once. Only a new spot is judged by it: a camp already standing moves only once a border
## closes round it (`too_near_to_stay`), so no band is uprooted by this.
const BORDER_BERTH := 12

static func _by_border(borders: Array, c: Vector2i) -> bool:
	for r in borders:
		if (r as Rect2i).grow(BORDER_BERTH + Places.CAMP_SIZE / 2).has_point(c):
			return true
	return false


static func _water_near(world, c: Vector2i, r: int) -> bool:
	var m = world.map
	var mask: PackedByteArray = m.tag_mask("water")
	for y in range(maxi(0, c.y - r), mini(m.height, c.y + r + 1)):
		for x in range(maxi(0, c.x - r), mini(m.width, c.x + r + 1)):
			if mask[y * m.width + x] != 0:
				return true
	return false


## How far a band led by `lead` keeps its camp from a village's footprint (0.72.1): BERTH by nature.
static func berth(defs, lead) -> int:
	if lead == null:
		return BERTH_PLAIN
	var Traits = Lazy.l("res://sim/systems/traits.gd")
	for t in BERTH:
		if Traits.has(defs, lead, t):
			return int(BERTH[t])
	return BERTH_PLAIN


## Every village's settled footprint as it stands: its area as grown (Places.grow_areas) merged with
## what is built out about it (Graves.village: the palisade, fields and pens beyond the area).
static func footprints(world, defs) -> Array:
	var Graves = Lazy.l("res://sim/systems/graves.gd")
	var out := []
	for p in world.map.places:
		var a: Rect2i = Places.area(world, String(p.id))
		var v: Rect2i = Graves.village(world, defs, String(p.id))
		if v.size != Vector2i.ZERO:
			a = a.merge(v)
		if a.size != Vector2i.ZERO:
			out.append(a)
	return out


## Tiles between a footprint `r` and a camp centred on `c` (its CAMP_SIZE ground), straight across.
static func gap(r: Rect2i, c: Vector2i) -> float:
	var camp := Rect2i(c.x - Places.CAMP_SIZE / 2, c.y - Places.CAMP_SIZE / 2, Places.CAMP_SIZE, Places.CAMP_SIZE)
	var dx := maxi(0, maxi(r.position.x - camp.end.x, camp.position.x - r.end.x))
	var dy := maxi(0, maxi(r.position.y - camp.end.y, camp.position.y - r.end.y))
	return sqrt(float(dx * dx + dy * dy))


## Whether a camp at `c` would sit within `keep` of any of the footprints `feet`.
static func too_near(feet: Array, c: Vector2i, keep: int) -> bool:
	for r in feet:
		if (r as Rect2i).grow(keep + Places.CAMP_SIZE).has_point(c) and gap(r, c) < float(keep):
			return true
	return false


## The nearest village footprint's gap from `g`'s camp (a big number with no village or no camp).
static func camp_gap(world, defs, g) -> float:
	var best := 1.0e9
	if g == null or g.pos == null:
		return best
	for r in footprints(world, defs):
		best = minf(best, gap(r, g.pos))
	return best


## Camp centres the map allows (no structures considered): cached per map.
static func _candidates(world) -> Array:
	var key: String = world.map_id + world.map.places_sig   # (0.52: and the villages this world has founded)
	if not _camp_candidates.has(key):
		_candidate_rows(world, key, 1 << 30)
	return _camp_candidates[key]


## 0.72.1 (speed; the player's world on the phone: a band moving camp at midnight looked for its
## candidates for the first time, 5 s on a loaded dev PC, in one step): made a grid row a call in the
## screen's idle frames (AI.prewarm), the same list in the same order; whatever is left is made
## when first asked. True while there is more.
static func warm_candidates(world) -> bool:
	var key: String = world.map_id + world.map.places_sig
	if _camp_candidates.has(key):
		return false
	_candidate_rows(world, key, 1)
	return true


static var _candidate_work := {}   # key -> {y: the next grid row, out: the candidates so far}

static func _candidate_rows(world, key: String, rows: int) -> void:
	var m = world.map
	var forest: PackedByteArray = m.tag_mask("forest")
	var st: Dictionary = _candidate_work.get(key, {"y": CAMP_GRID, "out": []})
	var out: Array = st.out
	var kept := []
	for p in m.places:
		kept.append((p.get("base", p.area) as Rect2i).grow(CAMP_FROM_PLACES))   # (0.72: the map's area: kept by map, so the same whenever made)
	var y: int = int(st.y)
	var done := 0
	while y < m.height - CAMP_GRID and done < rows:
		for x in range(CAMP_GRID, m.width - CAMP_GRID, CAMP_GRID):
			var c := Vector2i(x, y)
			if not m.walkable(c) or kept.any(func(r: Rect2i): return r.has_point(c)):
				continue
			var ok := true
			for off in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(2, 1)]:
				if not m.walkable(c + off):
					ok = false
			if not ok:
				continue
			var woods := false
			for dy in range(-3, 4):
				for dx in range(-3, 4):
					var q := c + Vector2i(dx, dy)
					if q.x >= 0 and q.y >= 0 and q.x < m.width and q.y < m.height and forest[q.y * m.width + q.x] != 0:
						woods = true
			if woods:
				out.append(c)
		y += CAMP_GRID
		done += 1
	if y < m.height - CAMP_GRID:
		_candidate_work[key] = {"y": y, "out": out}
	else:
		_candidate_work.erase(key)
		_camp_candidates[key] = out


## Nothing stands where the camp and its lean-to would.
static func _clear(world, defs, c: Vector2i) -> bool:
	for off: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1), Vector2i(2, 1)]:
		var p: Vector2i = c + off
		if world.structure_at(p) != null or world.map.in_bounds(p) and world.map.terrain_at(p) == "path":   # (1.6: nor on the road)
			return false
		for pl in world.plans:
			var fp: Array = defs.get_def("structures", pl.type).footprint
			if Rect2i(pl.pos[0], pl.pos[1], fp[0], fp[1]).has_point(p):
				return false
	return true


## The lean-to goes up beside the camp's centre, with a night's fuel in it.
static func _place_camp(world, defs, g, spot: Vector2i) -> void:
	g.pos = spot
	var fuel := 0.0
	if defs.has("structures", CAMP_STRUCTURE) and defs.get_def("structures", CAMP_STRUCTURE).has("burns"):
		fuel = float(defs.config.start.fire_fuel_hours)
	var s: Dictionary = world.add_structure(defs, CAMP_STRUCTURE, spot + Vector2i(1, 0), fuel)
	g.ai["fire"] = s.id
	world._home_cache = {}


## The band moves camp: the old lean-to comes down, a new one goes up on fresh land (0.72.1: at its
## leader's berth from the villages; `strict`, only there).
static func move_camp(world, defs, g, strict := false) -> bool:
	var old: Vector2i = g.pos
	var kind: String = Lazy.l("res://sim/systems/siting.gd").intended(world, defs, members(world, g))   # 0.93: the village they'd make
	var spot := camp_spot(world, defs, Lazy.l(WAYLAY).camp_near(world, old, Lazy.l(WAYLAY).wanting(world, defs, g)), old, berth(defs, leader(world, g)), strict, kind)
	if spot.x < 0:
		return false
	relocate(world, defs, g, spot)
	return true


## 0.77: the band's camp to `spot` (move_camp's; a band come to a place to ask, systems/bands.gd).
## A far band's people come out of tier 3 if the new camp is within the player's reach.
static func relocate(world, defs, g, spot: Vector2i) -> void:
	var old: Vector2i = g.pos
	var s = camp_fire(world, g)
	if s != null:
		world.structures.erase(s)
	_place_camp(world, defs, g, spot)
	var was := {}
	for e in members(world, g):
		was[e.id] = e.pos
		e.bed = null
		e.pos = spot
		e.t2.erase("spot")
		e.t2.erase("work")
		if e.action != null and e.action.type != "sleep":
			e.action = null
	for e in members(world, g):
		var bed := camp_bed(world, defs, g, e)
		e.bed = bed if bed.x >= 0 else null
	g.ai["moved"] = world.time
	world.record("camp_moved", [g.id], {"name": g.name, "from": [old.x, old.y], "to": [spot.x, spot.y]})
	var Bands = Lazy.l(BANDS)
	var pc = world.entities.get(world.pc)
	for e in members(world, g):
		if e.tier == 3 and pc != null and pc.pos != null and Bands.far_ok(world, defs, e, Lazy.l("res://sim/systems/tier3.gd").pc_at(world, pc)) != "":
			surface(world, defs, e)
	# 0.79: away, a camp moved into the player's bubble is walked into from its edge (Tiers.arrive),
	# not appeared at (the designer: "they just kind of appeared").
	for e in members(world, g):
		if e.tier == 2 and was.get(e.id) != null:
			e.pos = was[e.id]
			Lazy.l("res://sim/systems/tiers.gd").arrive(world, defs, e, spot)


## Whether the land around the camp has anything left to gather in season.
static func land_left(world, defs, g) -> bool:
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		if d.kind != "gather" or not AI._makes_food(defs, d):
			continue
		if not _in_season(world, defs, pid):
			continue
		if not _spots(world, defs, g.pos, pid, 1).is_empty():
			return true
	return false


## Up to `n` tiles bearing a process's tag within CAMP_REACH of a camp, not picked clean,
## nearest first. The tagged tiles are the map's and cached; only the picked-clean check is live.
static func _spots(world, defs, centre: Vector2i, pid: String, n: int) -> Array:
	var req: Dictionary = defs.get_def("processes", pid).get("requires", NONE)
	if not req.has("terrain_tag"):
		return []
	var key := "%s|%d,%d|%s" % [world.map_id, centre.x, centre.y, req.terrain_tag]
	if not _camp_spots.has(key):
		var tiles := []
		var seen := {}
		for c in AI._list_tag_spots(world, centre, req.terrain_tag, CAMP_REACH):
			for q in c[1]:
				if not seen.has(q):
					seen[q] = true
					tiles.append(q)
		_camp_spots[key] = tiles
	var out := []
	var standing: Array = Work.standing_of(defs, pid)   # 0.63: game only where the trees still stand (Work.check)
	for q in _camp_spots[key]:
		if out.size() >= n:
			break
		if Work.wild_here(req, pid, q) and world.map.has_tag(q, String(req.terrain_tag)) and not Work.depleted(world, q, pid) and (standing.is_empty() or not Work.bare(world, standing, q)) and not world.built_over(q):   # (0.91.1: not under a building; 1.5: and still that ground)
			out.append(q)
	return out


static func _in_season(world, defs, pid: String) -> bool:
	var req: Dictionary = defs.get_def("processes", pid).get("requires", NONE)
	return not req.has("season") or Clock.season(world.time, defs.config.calendar) in req.season


# --- the day step ---------------------------------------------------------------------------

## Chronicle.day calls this once, after the settlements' days: every band's day at the camp
## (and every wanderer's), the leaders' decisions, then membership for every group and the
## wanderers banding together.
static func day(world, defs) -> void:
	world._defs = defs
	for g in groups(world):
		var kd := kind_of(defs, g)
		if kd.camp:
			_band_day(world, defs, g, kd)
	for w in wanderers(world):
		_person_day(world, defs, w, Rect2i(), null)
	for g in groups(world):
		_membership(world, defs, g)
	for g in groups(world):
		_camp_day(world, defs, g)
	Lazy.l("res://sim/systems/outlaws.gd").day(world, defs)   # 1.5: greed, jealousy, and a fed band's eye for riches
	_wanderers(world, defs)
	Lazy.l(BANDS).day(world, defs)   # 0.77: tribute, growing, spending, splitting
	Lazy.l("res://sim/systems/cure.gd").day(world, defs)   # 1.7: who would go to be healed


## `keep_tier` (0.77): a far band's day lived live, its people staying in tier 3 (systems/bands.gd).
static func _band_day(world, defs, g, kd: Dictionary, keep_tier := false) -> void:
	var people := members(world, g)
	if people.is_empty():
		return  # _membership disbands it
	var camp := camp_rect(g)
	var fire = camp_fire(world, g)
	for e in people:
		if e.bed != null and fire != null and not camp.has_point(e.bed):   # 1.5: bedded in a shelter they left (`camp_bed`)
			var bed := camp_bed(world, defs, g, e)
			if camp.has_point(bed):
				e.bed = bed
		_person_day(world, defs, e, camp, fire, keep_tier)
	people = members(world, g)
	if people.is_empty():
		return
	var lead = leader(world, g)
	if lead == null or not lead.alive:
		return
	if "raid" in kd.decisions:
		var Bands = Lazy.l(BANDS)
		if not Bands.off and defs.config.has("bands"):
			Bands.hunger_raid(world, defs, g, lead, people)   # 0.77: by the numbers, taking arms unwatched
		else:
			_band_raid_day(world, defs, g, lead, people)
	_hunger_wrongs(world, defs, g, lead, people)


## A day at the camp: in the lean-to, water from the stream, the pack's food; the fire kept
## with firewood from the packs, chopped when short; the day's needs; then the day's work:
## food gathered and hunted around the camp into the packs. `camp` empty and `fire` null for a
## wanderer: a day rough, where they stand.
static func _person_day(world, defs, e, camp: Rect2i, fire, keep_tier := false) -> void:
	if not keep_tier:
		e.tier = 2
	e.action = null
	if camp.size != Vector2i.ZERO:
		if e.bed == null:
			var bed := Places.free_bed(world, defs, camp, e)
			if bed.x >= 0:
				e.bed = bed
		e.pos = Places.warm_spot(world, defs, e, camp) if e.bed != null else camp.get_center()
		if not world.map.walkable(e.pos):
			e.pos = camp.get_center()
	for id in defs.ids("needs"):
		var d: Dictionary = defs.get_def("needs", id)
		var prop: String = d.get("satisfied_by", "")
		if prop == "hydration":
			e.needs[id] = 100.0
		elif prop == "nutrition":
			if fire != null and float(fire.get("fuel", 0.0)) > 0.0:
				Lazy.l("res://sim/systems/preserve.gd").cook_pack(world, defs, e)   # 0.57: raw meat cooked at the camp's fire first (nobody eats it raw)
			_eat(world, defs, e, id)
	var hours: float = defs.config.chronicle.work_hours_per_day
	if fire != null and Fire.hours_left(defs, fire) < 24.0:
		var out: bool = float(fire.get("fuel", 0.0)) <= 0.0
		hours -= _fuel(world, defs, e, fire, camp.get_center(), hours)
		if out and float(fire.get("fuel", 0.0)) > 0.0:   # 1.5: lit again: they sleep by it, not where they lay down while it was out
			e.pos = Places.warm_spot(world, defs, e, camp) if e.bed != null else camp.get_center()
			if not world.map.walkable(e.pos):
				e.pos = camp.get_center()
	Needs.felt_at = Needs.mean_hour(world)   # 1.5: the day's own mean (Chronicle.day has it so), not midnight's, or the hour the skip began
	Needs.tick(world, defs, e, AWAKE + ASLEEP, float(ASLEEP) / float(AWAKE + ASLEEP))
	Needs.felt_at = -1
	if not e.alive:
		return
	if _dies_of_old_age(world, defs, e):
		return
	hours *= Needs.capacity(defs, e)
	var centre: Vector2i = camp.get_center() if camp.size != Vector2i.ZERO else e.pos
	_gather(world, defs, e, centre, hours)
	# 1.5: a day counts as hungry when they are (the need's own Hungry stage), not for a meal a little short:
	# a band four fifths fed robbed the village beside it every other day, and broke up over it
	var short: bool = not e.t2.get("fed", true) and float(e.needs.get(_food_need(defs), 100.0)) <= _hungry_at(defs)
	e.t2["hungry_days"] = int(e.t2.get("hungry_days", 0)) + 1 if short else 0


## A day's food (the need's daily drain, and half the shortfall) from the pack, most
## perishable first.
static func _eat(world, defs, e, need: String) -> void:
	var d: Dictionary = defs.get_def("needs", need)
	var want: float = 100.0 / d.change.empty_after_hours * 24.0 + maxf(0.0, 100.0 - e.needs[need]) * 0.5
	var got := 0.0
	var order := []
	for s in e.inventory:
		if Places.food_value(defs, String(s.item), "nutrition") > 0.0:   # 0.57: not raw meat
			order.append(s.item)
	order.sort_custom(func(a, b):
		var fa: float = defs.get_def("items", a).get("spoilage", NONE).get("fresh_for_hours", 1e9)
		var fb: float = defs.get_def("items", b).get("spoilage", NONE).get("fresh_for_hours", 1e9)
		return fa < fb if fa != fb else a < b)
	for item in order:
		if got >= want:
			break
		var per: float = defs.get_def("items", item).properties.nutrition
		var n := mini(Inventory.count(e.inventory, item), int(ceil((want - got) / per)))
		if n <= 0:
			continue
		Inventory.take(e.inventory, item, n)
		world.ledger_change(item, -n)
		got += n * per
	e.needs[need] = minf(100.0, e.needs[need] + got)
	e.t2["fed"] = got >= want * 0.8


## Keeps the camp fire: a day's fuel from the pack, chopped first when the pack is short.
## Returns the hours spent chopping.
static func _fuel(world, defs, e, fire: Dictionary, centre: Vector2i, hours: float) -> float:
	var per_hour: float = defs.get_def("structures", fire.type).burns.fuel_per_hour
	var want := int(ceil(per_hour * 24.0))
	var used := 0.0
	var fuel_items := []
	for id in defs.ids("items"):
		if float(defs.get_def("items", id).get("properties", NONE).get("fuel", 0.0)) > 0.0:
			fuel_items.append(id)
	var have := 0
	for id in fuel_items:
		have += Inventory.count(e.inventory, id)
	if have < want and defs.has("processes", "chop_firewood"):
		# 1.5: their food waits at the camp while they chop (two with packs full of hazelnuts had no room for a log, and froze)
		var food: Array = e.inventory.filter(func(st): return float(defs.get_def("items", String(st.item)).get("properties", NONE).get("nutrition", 0.0)) > 0.0)
		for st in food:
			e.inventory.erase(st)
		used = _rounds(world, defs, e, "chop_firewood", centre, hours, want - have)
		e.inventory.append_array(food)
	var was_lit: bool = fire.get("fuel", 0.0) > 0.0
	for id in fuel_items:
		if want <= 0:
			break
		var per: float = defs.get_def("items", id).properties.fuel
		var got := Inventory.take(e.inventory, id, want)
		if got.qty > 0:
			world.ledger_change(id, -got.qty)
			fire.fuel = fire.get("fuel", 0.0) + got.qty * per
			want -= got.qty
	if not was_lit and fire.get("fuel", 0.0) > 0.0:
		world.index_structures(defs)
	return used


## The day's food into the pack: each gathering process in season around the camp, as many
## rounds as the hours and the land allow (tiles are picked clean as in the bubble).
static func _gather(world, defs, e, centre: Vector2i, hours: float) -> void:
	for pid in AI.food_processes(world, defs, e):
		if hours <= 0.0:
			break
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", NONE)
		if not req.has("terrain_tag") or req.has("station") or not _in_season(world, defs, pid):
			continue
		if Lazy.l("res://sim/systems/tools.gd").refusal(defs, e, d) != "":   # 0.54.2: tools in tiers
			continue
		# 0.46: food that won't keep, only as much as they'll eat before it turns (the skip's
		# bands were leaving twenty fish a day to rot in their packs).
		var want := 1 << 30
		for o in d.outputs:
			if Priorities.perishable(defs, String(o.item)):
				want = mini(want, Priorities.fresh_room(world, defs, Rect2i(), 1, String(o.item), e.inventory))
		if want <= 0:
			continue
		hours -= _rounds(world, defs, e, pid, centre, hours, want)


## Whole rounds of a gathering process around a point, each from its own tile, into the
## pack, up to `hours` and until `want` items are in hand. Returns the hours used.
static func _rounds(world, defs, e, pid: String, centre: Vector2i, hours: float, want: int) -> float:
	var d: Dictionary = defs.get_def("processes", pid)
	var per_round: float = d.labour_minutes / 60.0 / maxf(Needs.work_capacity(defs, e), 0.05)
	var per_round_items := 0
	for o in d.outputs:
		per_round_items += int(o.qty)
	var rounds := mini(int(floor(hours / per_round)), int(ceil(float(want) / maxi(per_round_items, 1))))
	if rounds <= 0:
		return 0.0
	var spots := _spots(world, defs, centre, pid, rounds)
	rounds = spots.size()
	if rounds <= 0:
		return 0.0
	var lm := 1.0   # 0.50: the land at the spots they work, as worked as it is, and each round taken from its square
	if Work.Land.wild(defs, pid):
		var sum := 0.0
		for q in spots:
			sum += Work.Land.mult_at(world, defs, pid, q)
		lm = sum / float(spots.size())
		for q in spots:
			Work.Land.draw(world, defs, pid, Work.Land.cell_of(world, defs, q), 1.0)
	for o in d.outputs:
		var n: int = Work.yield_of(world, defs, e, d, float(int(o.qty) * rounds) * lm, 1 if lm >= 1.0 else 0)
		if Work.Land.wild(defs, pid):
			Work.Land.stat("band", pid, float(rounds), n, lm)
		n = mini(n, Inventory.room_for(defs, e, o.item))
		if n > 0:
			Inventory.add(e.inventory, o.item, n)
			world.ledger_change(o.item, n)
	if d.has("depletes_source"):
		if not world.depleted.has(pid):
			world.depleted[pid] = {}
		for q in spots:
			if Lazy.l("res://sim/systems/stone.gd").spend(world, defs, d, q):
				continue   # 1.5: rubble is used up, a picking a round
			world.depleted[pid][q] = world.time + int(d.depletes_source.regrows_after_days * Clock.DAY)
			# 0.53 (playtest: "mined stone showing as stone, not-mined stone showing as rubble"): the
			# ground worked out for good, as the player's own round does (Work.finish): a band's
			# quarried rock was left rock, drawn as rubble for a month, then rock again.
			Work.work_out(world, defs, q)
	if d.has("clears_to"):
		for q in spots:
			Work.work_out(world, defs, q, String(d.clears_to))
	Work.finds_abstract(world, defs, e, d, rounds, e.inventory)   # 0.60: as everyone's rounds (a snarer's pelts)
	Lazy.l("res://sim/systems/tools.gd").wear_out(world, defs, e, d, rounds)   # 1.2 (tools_wear): the tool wears with the rounds
	Work.grow_skill(defs, e, d.get("skill", ""), per_round * rounds)
	return per_round * rounds


## As Chronicle's: nothing before `from`, then by the square of how far toward `to`.
static func _dies_of_old_age(world, defs, e) -> bool:
	var cfg: Array = defs.config.chronicle.old_age
	var age := float(world.time - e.born) / Clock.year_seconds(defs.config.calendar)
	if age < cfg[0]:
		return false
	var x: float = clampf((age - cfg[0]) / float(cfg[1] - cfg[0]), 0.0, 1.5)
	if world.rng.randf() >= x * x / 60.0:
		return false
	e.alive = false
	e.action = null
	e.died = world.time
	e.cause = "old_age"
	world.record("died", [e.id], {"cause": "old_age", "stage": ""}, true)
	world.obituaries.append({"id": e.id, "name": e.name, "born": e.born, "died": world.time, "cause": "old_age", "stage": ""})
	return true


## The leader's decision, in the day step: a band hungry for raids.after_hungry_days raids the
## fullest store within reach, at once, every member taking a day's food.
static func _band_raid_day(world, defs, g, lead, people: Array) -> void:
	var after: int = defs.config.raids.after_hungry_days
	var hungry := 0
	for e in people:
		if int(e.t2.get("hungry_days", 0)) >= after:
			hungry += 1
	var grudge := String(g.ai.get("grudge_place", ""))   # 0.50: a leader's grudge sends the band, hungry or not
	if hungry * 2 < people.size() and grudge == "":
		return
	g.ai.erase("grudge_place")
	var t := Raids.target_for(world, defs, lead)
	if t.is_empty():
		return
	# 0.50: the household meets them (Trouble.clash: a bold band) or a watch turns them back.
	var Trouble = Lazy.l("res://sim/systems/trouble.gd")
	if people.size() >= BOLD_AT:
		var rows := people.map(func(e): return {"worth": maxf(0.5, Lazy.l("res://sim/systems/threat.gd").fighter(world, defs, e)), "e": e})
		var res: Dictionary = Trouble.clash(world, defs, String(t.place), rows, {"by": String(g.name)})
		for r in rows:
			if r.has("dead"):
				Needs.die(world, defs, r.e, "wounds", String(r.get("by", "")))
		if bool(res.held):
			return
		people = people.filter(func(e): return e.alive)
	elif Trouble.keeps_watch(world, String(t.place)) and world.rng.randf() < float(defs.config.trouble.watch.catch):
		world.record("raid_foiled", [lead.id], {"place": t.place})
		return
	var taken := {}
	for e in people:
		var got := Raids._take(world, defs, t.store, e)
		for k in got:
			taken[k] = int(taken.get(k, 0)) + int(got[k])
	if taken.is_empty():
		return
	_robbed(world, defs, g, lead, people, String(t.place), taken, grudge != "")


## Whether half of them or more have gone hungry as long as sends a band raiding.
static func _hunger_sent(defs, people: Array) -> bool:
	var after: int = defs.config.raids.after_hungry_days
	return people.filter(func(e): return int(e.t2.get("hungry_days", 0)) >= after).size() * 2 >= people.size()


## One raid, by the band: recorded for the leader, resented for every raider.
static func _robbed(world, defs, g, lead, people: Array, place: String, taken: Dictionary, grudge := false) -> void:
	var data := {"place": Places.GROUP_HOME + str(g.id), "from": place, "taken": taken, "band": people.size()}
	if not _hunger_sent(defs, people):   # 1.7 (raids_by_kind): a band that wasn't hungry went for a grudge, or for what there was to take
		data["grudge" if grudge else "greed"] = 1
	world.record("raided", [lead.id], data, true)
	for o in Raids.members(world, place):
		for e in people:
			Social.shift(world, o.id, e.id, -Raids.RESENTMENT)


## A member left hungry is the leader's broken provide_food: every after_hungry_days of it.
static func _hunger_wrongs(world, defs, g, lead, people: Array) -> void:
	var after: int = defs.config.raids.after_hungry_days
	var lb := member_bond(world, g, lead.id)
	if lb.is_empty():
		return
	for e in people:
		if e == lead:
			continue
		var days := int(e.t2.get("hungry_days", 0))
		if days > 0 and days % after == 0:
			Social.broke(world, defs, lb, lead.id, "provide_food", e.id)


## 0.63 (findings 14 and 24: the Blackmere band, come from Wintercombe, starved for twenty days
## at a lean-to on the east edge with nobody leading them anywhere): a camping group's midnight,
## both paths (the day step's `day`, live play's `hour`). The days the band has gone lean are
## counted; a band lean LEAN_MOVE_DAYS running gives the camp up even with some land left about it
## (a few cut-over woods and a stream a long walk off had kept `land_left` true for good), and one
## still lean after REFUGE_DAYS sends its hungriest to a village that can take them in, one a day
## (`_seek_refuge`), until it is down to one and breaks up.
const LEAN_MOVE_DAYS := 3
const REFUGE_DAYS := 7
const NO_STAGES := []
const LEAN_BELOW := 50.0          # a member this hungry or worse counts toward a lean day
const REFUGE_FOOD_DAYS := 15.0    # a village takes someone in with this many days' food a head for one more
const CAMP_WATER := 10            # a camp moved is set within this many tiles of water if one can be
static func _camp_day(world, defs, g) -> void:
	var kd := kind_of(defs, g)
	if not kd.camp or not g.alive:
		return
	var people := members(world, g)
	var lean := _lean(world, defs, people)
	g.ai["lean"] = int(g.ai.get("lean", 0)) + 1 if lean else 0
	if "move_camp" in kd.decisions and (_wants_to_move(world, defs, g) or Lazy.l(WAYLAY).moves_to_road(world, defs, g)):
		move_camp(world, defs, g)
	elif "move_camp" in kd.decisions and too_near_to_stay(world, defs, g):
		move_camp(world, defs, g, true)   # 0.72.1: a camp on a village's doorstep (an older world's, or the village grew) moves off, once
	_shelter(world, defs, g, members(world, g))
	if lean and int(g.ai.lean) >= REFUGE_DAYS and people.size() >= 2 and not people.any(func(e): return e.tier == 1 and not world.skipping):
		_seek_refuge(world, defs, g, people)


## 0.63 (the Blackmere band: seven at a lean-to of four beds, three sleeping out on the ground,
## and the first winter night killed them): a band with someone bedless and no bed free in camp
## puts up another lean-to inside the camp, on clear ground, with a night's fuel, as its first
## went up (a camp's shelters are its own making, not the ledger's), and beds them there. One more
## at a time, between the player's visits; a camp moved leaves it standing.
static func _shelter(world, defs, g, people: Array) -> void:
	var bedless := people.filter(func(e): return e.bed == null)
	if bedless.is_empty() or g.pos == null or not defs.has("structures", CAMP_STRUCTURE):
		return
	if people.any(func(e): return e.tier == 1 and not world.skipping):
		return   # (as a move: put up between the player's visits)
	var camp := camp_rect(g)
	if not camp.has_point(camp_bed(world, defs, g, bedless[0])):   # (1.5: a bed in the camp: one left a few tiles off isn't)
		var fp: Array = defs.get_def("structures", CAMP_STRUCTURE).footprint
		var at := Vector2i(-1, -1)
		for y in range(camp.position.y, camp.end.y - int(fp[1]) + 1):
			for x in range(camp.position.x, camp.end.x - int(fp[0]) + 1):
				if at.x < 0 and _shelter_fits(world, defs, Vector2i(x, y), fp) and not Rect2i(x, y, int(fp[0]), int(fp[1])).has_point(g.pos):   # (the camp's middle stays open)
					at = Vector2i(x, y)
		if at.x < 0:
			return
		var fuel := float(defs.config.start.fire_fuel_hours) if defs.get_def("structures", CAMP_STRUCTURE).has("burns") else 0.0
		var s: Dictionary = world.add_structure(defs, CAMP_STRUCTURE, at, fuel)
		world._home_cache = {}
		var lead = leader(world, g)
		world.record("built", [lead.id if lead != null else bedless[0].id], {"structure": s.id, "type": CAMP_STRUCTURE, "camp": g.id})
	for e in bedless:
		var bed := camp_bed(world, defs, g, e)
		if bed.x < 0:
			break
		e.bed = bed


static func _shelter_fits(world, defs, at: Vector2i, fp: Array) -> bool:
	for dy in int(fp[1]):
		for dx in int(fp[0]):
			var p := at + Vector2i(dx, dy)
			if not world.map.walkable(p) or world.structure_at(p) != null or world.map.terrain_at(p) == "path":   # (1.6: nor on the road)
				return false
			for pl in world.plans:
				var pfp: Array = defs.get_def("structures", pl.type).footprint
				if Rect2i(pl.pos[0], pl.pos[1], pfp[0], pfp[1]).has_point(p):
					return false
	return true


## Half the band or more hungry past LEAN_BELOW.
static func _lean(world, defs, people: Array) -> bool:
	if people.is_empty():
		return false
	var food := _food_need(defs)
	var hungry := 0
	for e in people:
		if food != "" and e.needs.get(food, 100.0) < LEAN_BELOW:
			hungry += 1
	return hungry * 2 >= people.size()


## The level at which someone is Hungry (the food need's first stage).
static func _hungry_at(defs) -> float:
	var at := 0.0
	for st in defs.get_def("needs", _food_need(defs)).get("stages", NO_STAGES):
		at = maxf(at, float(st.at_or_below))
	return at


static func _food_need(defs) -> String:
	var food := ""
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).get("satisfied_by", "") == "nutrition":
			food = id
	return food


## The hungriest of a lean band goes to the nearest village that can take them in: one standing
## empty with a bed (they settle it, `Newcomer.settle_empty`), else one with a free bed and
## REFUGE_FOOD_DAYS of food a head for one more; never the player's own home (taking a band in
## there is the player's to do: Lead → join_us). Nowhere, and they stay. Event `took_refuge`.
static func _seek_refuge(world, defs, g, people: Array) -> void:
	var food := _food_need(defs)
	var who = null
	for e in people:
		if who == null or e.needs.get(food, 100.0) < who.needs.get(food, 100.0):
			who = e
	var best := refuge_for(world, defs, g.pos if g.pos != null else who.pos)
	if best == "":
		return
	var lead = leader(world, g)
	_unbind(world, who, g)
	if lead == who:   # the leader goes: the next leads by the band's rule at once
		var rest := members(world, g)
		if not rest.is_empty():
			_make_leader(world, defs, g, _pick(world, defs, kind_of(defs, g), rest, who), who, "left")
	_take_in(world, defs, who, best)
	world.record("took_refuge", [who.id, g.id], {"place": best, "name": g.name}, true)


## The nearest village that would take one more in, from `from`: one standing empty with a bed, else
## one with a free bed and REFUGE_FOOD_DAYS of food a head for one more; never the player's home.
## "" when there is none.
static func refuge_for(world, defs, from: Vector2i) -> String:
	var pc = world.pc_entity()
	var mine := Places.home_id(world, pc) if pc != null else ""
	var per_day := Raids.per_day_food(defs)
	var Newcomer = Lazy.l("res://sim/systems/newcomer.gd")
	var ids: Array = world.place_ids.keys()
	ids.sort()
	var best := ""
	var best_d := 1e9
	for pid in ids:
		if pid == mine:
			continue
		var area := Places.area(world, pid)
		if area.size == Vector2i.ZERO:
			continue
		var d: float = (Vector2(area.get_center()) - Vector2(from)).length()
		if d >= best_d:
			continue
		if not Newcomer.stands_empty(world, defs, pid):
			if Places.members(world, pid).is_empty() or Places.free_bed(world, defs, area).x < 0:
				continue
			var fd: Dictionary = Places.food_days(world, defs, pid, per_day)
			if float(fd.food) < per_day * (int(fd.people) + 1) * REFUGE_FOOD_DAYS:
				continue
		best = pid
		best_d = d
	return best


## Someone with no home and no group (just left a band, or wandering) taken in at `place`.
static func _take_in(world, defs, who, place: String) -> void:
	var Newcomer = Lazy.l("res://sim/systems/newcomer.gd")
	for k in ["wandering", "raid", "commit"]:
		who.ai.erase(k)
	who.hostile = false
	Combat.leave_combat(world, who)
	who.t2.erase("spot")
	who.t2.erase("work")
	who.t2["hungry_days"] = 0
	if Newcomer.stands_empty(world, defs, place):
		Newcomer.settle_empty(world, defs, who, place)
	else:
		Social.form(world, "home", who.id, world.place_ids[place])
		world._home_cache = {}
		var area := Places.area(world, place)
		var bed := Places.free_bed(world, defs, area, who)
		who.bed = bed if bed.x >= 0 else null
		who.persistent = true
		for k in ["goal", "next_think", "idle_until", "visit"]:
			who.ai.erase(k)
		if who.tier >= 2:
			who.pos = area.get_center()
			who.action = null
	world._home_cache = {}


## 0.72.1: a camp within its leader's berth of a village's footprint (made before the berth, or a
## village grown out toward it) moves at the band's next day between the player's visits, as any camp
## moves: not under the player's eyes (unless skipping), and not while any of them is out on a raid,
## following someone or in a fight. Every day it is too near and can move, whatever the hunger.
static func too_near_to_stay(world, defs, g) -> bool:
	if g.pos == null:
		return false
	var people := members(world, g)
	if people.is_empty():
		return false
	for e in people:
		if (e.tier == 1 and not world.skipping) or e.ai.has("raid") or e.ai.has("follow") or not e.combat.is_empty():
			return false
	return too_near(footprints(world, defs), g.pos, berth(defs, leader(world, g))) \
			or Lazy.l("res://sim/systems/culture.gd").inside(world, g.pos)   # 0.78: a border closing round a camp moves it on


static func _wants_to_move(world, defs, g) -> bool:
	if world.time - int(g.ai.get("moved", g.born)) < MIN_MOVE_DAYS * Clock.DAY:
		return false
	var people := members(world, g)
	if people.is_empty():
		return false
	var food := _food_need(defs)
	var hungry := 0
	for e in people:
		if e.tier == 1 and not world.skipping:
			return false  # not under the player's eyes: a camp moves between visits
		if food != "" and e.needs.get(food, 100.0) < LEAN_BELOW:
			hungry += 1
	if hungry * 2 < people.size():
		return false
	return int(g.ai.get("lean", 0)) >= LEAN_MOVE_DAYS or not land_left(world, defs, g)


# --- membership (daily, both tiers) -----------------------------------------------------------

## Who leads and who stays: a dead leader is succeeded by the group's rule; members who think
## less than LEAVE_BELOW of the leader leave; a member
## whose standing beats the leader's by OVERTHROW_MARGIN, disliking them, brings the rule on
## early (overthrown); a camping group down to one breaks up.
static func _membership(world, defs, g) -> void:
	var kd := kind_of(defs, g)
	if kd.get("trip", false):
		return   # 0.67: a trip's band lives and ends with its trip (systems/trip.gd)
	for b in world.bonds.duplicate():  # the dead's bonds go
		if b.b == g.id:
			var p = world.entities.get(b.a)
			if p == null or not p.alive:
				world.bonds.erase(b)
				world.touch_bonds()
				world._home_cache = {}
	var people := members(world, g)
	var lead = leader(world, g)
	if lead == null or not lead.alive or not people.has(lead):
		var rest := people.filter(func(e): return e != lead)
		if rest.is_empty():
			disband(world, defs, g, "no one left")
			return
		var heir = _pick(world, defs, kd, rest, lead)
		_make_leader(world, defs, g, heir, lead, "death")
		lead = heir
		people = members(world, g)
	for e in people:
		if e != lead and Social.opinion(world, e.id, lead.id) < LEAVE_BELOW:
			_leave_group(world, defs, e, g, "left")
	people = members(world, g)
	var CampBand = Lazy.l("res://sim/systems/camp_band.gd")   # 0.92: the player's own band
	if kd.camp and "disband" in kd.decisions and people.size() <= 1 and not CampBand.mine(world, defs, g):
		disband(world, defs, g, "down to one")
		return
	var ls := standing(world, lead.id, people)
	var rival = null
	var rival_s := -1e9
	for e in people:
		if e == lead or Social.opinion(world, e.id, lead.id) >= 0.0:
			continue
		var s := standing(world, e.id, people)
		if s >= ls + OVERTHROW_MARGIN and s > rival_s:
			rival = e
			rival_s = s
	if rival != null and CampBand.rival(world, defs, g, rival):
		return   # 0.92: the player's band is taken only by a challenge (CampBand.challenge)
	if rival != null:
		var chosen = _pick(world, defs, kd, people.filter(func(e): return e != lead), lead)
		if chosen != null and chosen != lead:
			_make_leader(world, defs, g, chosen, lead, "coup")


## The succession rule: the strongest, the best thought of (chosen), or a child of the old
## leader with the best standing (hereditary; chosen failing one).
static func _pick(world, defs, kd: Dictionary, candidates: Array, old):
	match String(kd.succession):
		"strongest":
			return _strongest(world, candidates, old)
		"hereditary":
			if old != null:
				var kids := []
				for b in Social.bonds_of(world, old.id, "parent"):
					if b.a == old.id:
						for e in candidates:
							if e.id == b.b:
								kids.append(e)
				if not kids.is_empty():
					return _best_standing(world, kids, candidates)
			return _best_standing(world, candidates, candidates)
	return _best_standing(world, candidates, candidates)


static func _best_standing(world, from: Array, among: Array):
	var best = null
	var best_s := -1e9
	for e in from:
		var s := standing(world, e.id, among)
		if best == null or s > best_s or (s == best_s and (_might(e) > _might(best) or (_might(e) == _might(best) and e.id < best.id))):
			best = e
			best_s = s
	return best


static func _make_leader(world, defs, g, heir, old, why: String) -> void:
	if old != null:
		_unbind(world, old, g)
		if old.alive:
			_bind(world, defs, old, g, false)
	_bind(world, defs, heir, g, true)
	if why == "coup" and old != null:
		Social.shift(world, old.id, heir.id, -20.0)
		world.record("overthrown", [old.id, heir.id], {"group": g.id, "name": g.name}, true)
	else:
		world.record("new_leader", [heir.id, old.id if old != null else -1], {"group": g.id, "name": g.name, "why": why}, true)


# --- live play (Sim.step, every game hour) -------------------------------------------------------

static func hour(world, defs) -> void:
	if world.skipping:
		return
	world._defs = defs
	var h := Clock.hour(world.time)
	if h == 0:
		for g in groups(world):
			_membership(world, defs, g)
		for g in groups(world):
			_camp_day(world, defs, g)
		Lazy.l("res://sim/systems/outlaws.gd").day(world, defs)   # 1.5: greed, jealousy, and a fed band's eye for riches
		_wanderers(world, defs)
		Lazy.l(BANDS).day(world, defs)   # 0.77: tribute, growing, spending, splitting; a far band's day
	Lazy.l("res://sim/systems/cure.gd").hour(world, defs)   # 1.7: the sick and hurt nobody at home can treat, and those gone to be healed
	Lazy.l(BANDS).revenge_hour(world, defs)   # 0.87: a revenge band away closes on the razer it follows
	if h in Raids.SET_OUT_HOURS and Clock.daylight(world.time, defs.config.calendar) == 0.0:
		for g in groups(world):
			var kd := kind_of(defs, g)
			if kd.camp and "raid" in kd.decisions:
				_band_raid_live(world, defs, g)


## The leader's decision, live: a hungry band sets out together (Raids does the rest, in
## either tier); three or more go boldly.
static func _band_raid_live(world, defs, g) -> void:
	var lead = leader(world, g)
	if lead == null or not lead.alive or lead.in_break or lead.ai.has("raid") or lead.id == world.pc:
		return   # (0.92: the player's band raids when the player says)
	var grudge := String(g.ai.get("grudge_place", ""))   # 0.50: a leader's grudge sends the band, hungry or not
	if not Raids.desperate(world, defs, lead) and grudge == "":
		return
	var people := members(world, g)
	if people.any(func(e): return e.tier == 3):
		return   # 0.77: a far band raids at its day (systems/bands.gd `hunger_raid`)
	var hungry := 0
	for e in people:
		if Raids.desperate(world, defs, e):
			hungry += 1
	if hungry * 2 < people.size() and grudge == "":
		return
	var t := Raids.target_for(world, defs, lead)
	if not t.is_empty() and hungry * 2 < people.size() and Lazy.l("res://sim/systems/scouts.gd").waits(world, defs, g, String(t.place)):
		return   # 1.6 (band_scouting): with food to eat, they look first
	g.ai.erase("grudge_place")
	if t.is_empty():
		return
	var bold: bool = people.size() >= BOLD_AT
	for e in people:
		if e.in_break or e.ai.has("raid"):
			continue
		Raids.start(world, defs, e, t, bold)


# --- the player in a group (Commands: lead; Requests: join_us) ----------------------------------

## A member's own decision (0.79: the leader's by hand went with the companies): {"do": "leave"}.
## "" or why not.
static func decide(world, defs, pc, cmd: Dictionary) -> String:
	var g = group_of(world, pc)
	if g == null:
		return "%s belongs to no one." % pc.name
	if String(cmd.get("do", "")) != "leave":
		return "lead: do should be leave"
	if leader_id(g) == pc.id:
		return "%s leads %s: there's no leaving it." % [pc.name, g.name]
	_leave_group(world, defs, pc, g, "left")
	return ""


## "Join us": anyone with a home asks a band's leader beside them to bring the whole band in to
## settle there as housemates, if the leader thinks JOIN_OPINION of them. {"ok", "text", "why"}:
## why is "" when it can be asked.
static func join_us(world, defs, asker, target, do_it: bool) -> Dictionary:
	var tg = group_of(world, target)
	# 0.72.1 (playtest: a band's leader at 52 regard and no way to ask): anyone with a home may
	# ask a band's leader to bring the band in to settle (0.79: a company's invitation is gone).
	if tg == null or leader_id(tg) != target.id or not kind_of(defs, tg).camp:
		if tg != null and kind_of(defs, tg).camp:
			return {"ok": false, "why": "%s follows %s; ask them." % [target.name, leader(world, tg).name if leader(world, tg) != null else "another"], "text": ""}
		return {"ok": false, "why": "%s leads no band." % target.name, "text": ""}
	var home := Places.home_id(world, asker)
	if home == "" or home.begins_with(Places.GROUP_HOME):
		return {"ok": false, "why": "You have no home to offer them.", "text": ""}
	if Places.free_bed(world, defs, Places.area(world, home)).x < 0:
		return {"ok": false, "why": "There's no bed free at home for them.", "text": ""}
	if not do_it:
		return {"ok": true, "why": "", "text": ""}
	if Social.opinion(world, target.id, asker.id) < JOIN_OPINION:
		return {"ok": false, "why": "", "text": "%s: \"We don't know you well enough for that.\"" % target.name}
	var people := members(world, tg)
	disband(world, defs, tg, "settled")
	var place_id: int = world.place_ids[home]
	var area := Places.area(world, home)
	for m in people:
		m.ai.erase("wandering")
		Social.form(world, "home", m.id, place_id)
		var bed := Places.free_bed(world, defs, area, m)
		m.bed = bed if bed.x >= 0 else null
		if m.tier >= 2:
			m.pos = area.get_center()
		Social.shift(world, m.id, asker.id, 10.0)
		world.record("taken_in", [m.id, asker.id], {"place": home}, true)
	return {"ok": true, "why": "", "text": "%s: \"We'll come in. %s is ours now, and we're yours.\"" % [target.name, _place_label(world, home)]}


static func _place_label(world, id: String) -> String:
	return Places.label(world, id)   # 0.45


# --- old worlds ---------------------------------------------------------------------------------

## 0.79 (playtest: "I think we rip out Companies... Let's just nuke it"): a world saved with a
## company has it dissolved on load, quietly (Codec.from_dict, before anything reads a group's
## kind). Its people keep their homes; its leader_of/member_of bonds go, and with them any task
## and wage set on a member's bond, dropped rather than broken (nobody's word is broken: no
## Social.broke, no event); the group entity goes, alive or long since broken up. A summons the
## leader gave (`ai.summon`, the "summoned" goal) is dropped too. Nothing to do once done.
## Returns how many companies went.
static func dissolve_companies(world) -> int:
	var gone := {}
	for id in world.entities.keys():
		var g = world.entities[id]
		if g.kind == "group" and String(g.ai.get("type", "")) == "company":
			gone[int(id)] = true
	for id in world.entities:
		var e = world.entities[id]
		e.ai.erase("summon")
		if String(e.ai.get("goal", "")) == "summoned":
			e.ai.erase("goal")
	if gone.is_empty():
		return 0
	var kept := []
	for b in world.bonds:
		if not gone.has(int(b.b)) and not gone.has(int(b.a)):
			kept.append(b)
	world.bonds = kept
	world.touch_bonds()
	for id in gone:
		world.entities.erase(id)
	world._ids_cache = []
	world._home_cache = {}
	return gone.size()


# --- invariants -----------------------------------------------------------------------------------

## What must hold of groups (Invariants.check): every group bond joins a person to a living
## group of a kind the data knows; a living group has one leader, bound by the leader's bond
## type and named in its ai; nobody is in two groups; a camping group has a walkable camp with
## its lean-to; a dead group has no bonds.
static func check(world, defs, out: PackedStringArray) -> void:
	var seen := {}
	var leaders := {}
	for b in world.bonds:
		var gb = world.entities.get(b.b)
		var pb = world.entities.get(b.a)
		if gb == null or gb.kind != "group":
			if pb != null and pb.kind == "group":
				out.append("a %s bond has a group (%s) on its person side" % [b.type, pb.name])
			continue
		if pb == null or pb.kind != "person":
			out.append("a %s bond to %s isn't from a person" % [b.type, gb.name])
			continue
		if not gb.alive:
			out.append("%s has broken up but %s is still bound to it" % [gb.name, pb.name])
		if seen.has(b.a) and seen[b.a] != b.b:
			out.append("%s is in two groups" % pb.name)
		seen[b.a] = b.b
		var kd := kind_of(defs, gb)
		if kd.is_empty():
			continue
		if b.type == kd.leader.bond:
			leaders[gb.id] = int(leaders.get(gb.id, 0)) + 1
			if leader_id(gb) != b.a:
				out.append("%s's leader bond is %s's but its ai names %d" % [gb.name, pb.name, leader_id(gb)])
		elif b.type != kd.member.bond:
			out.append("%s is bound to %s by a %s bond, which is neither its leader's nor its members'" % [pb.name, gb.name, b.type])
	for id in world.entity_ids():
		var g = world.entities[id]
		if g.kind != "group":
			continue
		var kd := kind_of(defs, g)
		if kd.is_empty():
			out.append("%s is a group of an unknown kind \"%s\"" % [g.name, g.ai.get("type", "")])
			continue
		if not g.alive:
			continue
		if int(leaders.get(g.id, 0)) != 1:
			out.append("%s has %d leaders" % [g.name, int(leaders.get(g.id, 0))])
		var lead = leader(world, g)
		# (A leader who has just died is replaced at midnight, in _membership: until then the
		# band is leaderless, which the census found a few hours after a raid went wrong.)
		if lead == null or lead.kind != "person" or (not lead.alive and world.time - int(lead.died) > Clock.DAY):
			out.append("%s's leader is dead or missing" % g.name)
		if kd.camp:
			if g.pos == null or not world.map.walkable(g.pos):
				out.append("%s camps at %s, which isn't walkable" % [g.name, g.pos])
			elif camp_fire(world, g) == null:
				out.append("%s's camp has no shelter" % g.name)
		elif g.pos != null:
			out.append("%s doesn't camp but has a position" % g.name)
