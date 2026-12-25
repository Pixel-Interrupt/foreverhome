extends RefCounted
## 0.92: the permanent band (designer-approved 2026-12-13). "Make it permanent" on the Band sheet
## turns the player's trip band, while it gathers, into a camping band of the kind wildling bands are
## (data/groups `band`, groups.gd / bands.gd): the player leads it and its camp is home ("group:<id>",
## Places.home_id), for everyone of it. Purpose (the designer): play as a trade caravan, thieves, or a
## healer with an entourage.
##
##  - Leaving home: everyone, the player too, leaves their village (home and employer bonds end, a
##    bed at the camp). A member's partner and grown children living with them come only if they say
##    yes (`kin_answer`: Settling's partner/friend pull, their regard for the member and the leader,
##    their nature, against Settling.hold_there: Moving's provision and ties at home). Young children
##    stay (a camp can't raise a child: Children.can_raise_at); with no parent left at home, the
##    village takes them in as Children's orphans rule has it.
##  - The camp: Groups' (a lean-to at its middle; more lean-tos so everyone has a bed). The band's day
##    is an NPC band's (Groups' camp day, Bands' day: scatter, spend, recruit) but the player decides
##    what an NPC leader would: no hunger raids, no tribute asked by itself, no camp moved by itself,
##    no splitting, no settling by itself (`mine`). Its influence is its camp's ground (Places.band_ground,
##    Borders.bands_shown) and moves with it.
##  - Trips from camp (trip.gd): the band's own people, no asking, no muster beyond the leader's call;
##    the trip lives on the band (`ai.trip`) and ends without ending the band (Trip.on_end -> `trip_over`).
##  - Camp actions: Move camp here (`move_here`; members grumble at bare land), Found a village here
##    (`found`: Strike Out's draw at the camp, as a band settling reckons it), Join <village> (`join_village`:
##    the village's head takes the band in), Ask tribute (`demand`: a Viking band's demand, the head's
##    answer by Trouble.choose at once).
##  - Members: asked to join (`ask`: the discontented and the band's renown weigh), leave when their
##    regard for the leader falls below Groups.LEAVE_BELOW (Groups._membership, as ever), grumble
##    (`GRUMBLE`) at a bare or hungry camp, and may challenge the leader (`challenge`: a test of
##    wisdom by the band, Covenant's; never an overthrow out of hand). The player, a member of a band
##    led by another, may challenge its leader the same way (`band_challenge`).
##  - The player's death: the band goes on under a new leader by its rule (`pc_died`), as NPC bands do;
##    an heir may come from the band (Succession.heirs).
##  - Patrols (`patrol_day`): a village a camping band raided sends a patrol of its fighters at the camp
##    (an NPC-led trip, `patrol` to `band:<id>`), when it dares.
##
## State, whole numbers and words only (no format change): the group's `ai.camp` {by, at, gr (the day
## last grumbled), pt {place: day a patrol was sent}, seen {place: raids seen}}; a person's `ai.asked_band`
## {g, t} after a no. Ties and cost: CLAUDE.md "0.92 (the permanent band)".

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const GROUPS := "res://sim/systems/groups.gd"
const BANDS := "res://sim/systems/bands.gd"
const TRIP := "res://sim/systems/trip.gd"
const TROUBLE := "res://sim/systems/trouble.gd"
const TRAITS := "res://sim/systems/traits.gd"
const COVENANT := "res://sim/systems/covenant.gd"
const STRIKE := "res://sim/systems/strikeout.gd"
const THREAT := "res://sim/systems/threat.gd"
const COMBAT := "res://sim/systems/combat.gd"

const KEY := "camp"
const GRUMBLE := 3.0            # a day at a bare or hungry camp: each member thinks this much less of the leader
const GRUMBLE_MOVE := 4.0       # moving camp onto bare land: at once
const ASK_BAR := 1.0            # the will it takes to leave home for the band
const ASK_REST := Clock.DAY     # a no stands this long
const RENOWN_PULL := 0.05       # a point of the leader's renown
const DISCONTENT_MOOD := 1.0    # mood under Bands' recruit.mood_below
const DISCONTENT_BELONG := 0.8  # belonging under recruit.belonging_below
const NATURE := {"bold": 0.5, "ambitious": 0.5, "curious": 0.3, "timid": -1.0, "steady": -0.6, "caring": -0.3}
const PARTNER_STAYS := 0.5      # a partner at home weighs against going (they'll be asked too)
const YOUNG_CHILD := 1.0        # a young child at home weighs against going
const HEADS_HOME := 1.5         # a village's head leaving it
const KIN_BASE := 0.4           # a partner's or grown child's will to follow, before the weighing
const KIN_NATURE := {"bold": 0.2, "curious": 0.15, "timid": -0.3, "steady": -0.2}
const JOIN_OPINION := 20.0      # the head of a village the band would join thinks this much of the leader
const DEMAND_AFFRONT := 10.0   # asking a village for tribute: its head thinks this much less of the leader, paid or not
const PATROL_REACH := 60        # tiles from a raided village's ground to the camp a patrol goes
const PATROL_REST_DAYS := 15    # one patrol a village a camp in this long
const PATROL_LEAST := 2         # fighters it takes, the leader among them
const PATROL_DARE := 0.7        # its strength against the band's it takes to set out
const PATROL_CHANCE := 0.5      # a day, once a fresh raid is noted (a hash)
const PATROL_MOST := 4          # the patrol's people, the leader among them
const NONE := {}
const NO_LIST := []


# --- reading -------------------------------------------------------------------------------------

## Whether `g` is a living camping group (a band with a camp), not a trip's.
static func is_camp(defs, g) -> bool:
	return g != null and g.kind == "group" and g.alive and g.pos != null and bool(Lazy.l(GROUPS).kind_of(defs, g).get("camp", false))


## Whether `g` is the player's own permanent band: a camping band the player leads (never in a skip,
## where the player's old character steps back and the band lives as any band).
static func mine(world, defs, g) -> bool:
	return not world.skipping and is_camp(defs, g) and Lazy.l(GROUPS).leader_id(g) == int(world.pc)


## The camping band `e` belongs to (leads or follows), or null.
static func band_of(world, defs, e):
	if e == null:
		return null
	var g = Lazy.l(GROUPS).group_of(world, e)
	return g if is_camp(defs, g) else null


## The camping band `e` leads, or null.
static func led_by(world, defs, e):
	var g = band_of(world, defs, e)
	return g if g != null and Lazy.l(GROUPS).leader_id(g) == e.id else null


static func state(g) -> Dictionary:
	if not g.ai.has(KEY):
		g.ai[KEY] = {}
	return g.ai[KEY]


## Food in the band's packs, in days a head (Raids.per_day_food).
static func food_days(world, defs, people: Array) -> float:
	var AI = Lazy.l("res://sim/systems/ai.gd")
	var food := 0.0
	for e in people:
		food += float(AI.food_in(defs, e.inventory))
	return food / (float(Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)) * maxi(1, people.size()))


## Whether the land about the camp has food to gather in season (Groups.land_left).
static func land_left(world, defs, g) -> bool:
	return Lazy.l(GROUPS).land_left(world, defs, g)


# --- making it permanent ----------------------------------------------------------------------------

## Why `pc` can't make their band permanent now ("" if they can).
static func permanent_refusal(world, defs, pc) -> String:
	if pc == null or not pc.alive:
		return "Nobody to lead it."
	var Trip = Lazy.l(TRIP)
	var g = Trip.band_of(world, pc)
	if g == null or Lazy.l(GROUPS).leader_id(g) != pc.id or not bool(Lazy.l(GROUPS).kind_of(defs, g).get("trip", false)):
		return "Gather a band of your own first."
	if String(Trip.state(g).get("stage", "")) != "set" or pc.ai.has("sally"):
		return "Not while the band is out."
	if not pc.combat.is_empty():
		return "Not in the middle of a fight."
	if world.skipping or world.map == null or String(world.map.id).begins_with("arena") or not world.dreaming.is_empty():
		return "Not here."
	if _camp_spot(world, defs, pc).x < 0:
		return "There's nowhere in the wild near here to camp."
	return ""


## Where the camp goes when the band is made permanent: where the player stands, or the nearest ground
## outside every village's border (`player_spot`).
static func _camp_spot(world, defs, pc) -> Vector2i:
	if pc.pos == null:
		return Vector2i(-1, -1)
	var g = Lazy.l(TRIP).band_of(world, pc)
	return player_spot(world, defs, g if g != null else led_by(world, defs, pc), pc.pos)


# 0.92.1 (the designer: "the player's camp may sit anywhere outside a village border, where they
# stand"): the player's band camps where the player stands when that tile is outside every village
# (`site_refusal`: its ground and outskirts, Culture's influence border, another band's ground) and
# has room for the lean-to; else the nearest tile that is: a ring search out to NEAR_REACH, then (a
# crowded land: the designer's had no such tile within 40) the nearest corners of the ground kept off
# (every village's border and outskirts, other bands' ground, as rectangles: the nearest point outside
# a union of rectangles lies on a line of their edges), each looked about within LOCAL_REACH. NPC bands
# keep their berth from the villages (Groups.camp_spot, Groups.berth). Cost: only when asked (a
# command, or the Band sheet's refusal), the cheap tests first; kept for the minute.
const NEAR_REACH := 24
const LOCAL_REACH := 6
static var _spot_key := []
static var _spot := Vector2i(-1, -1)

static func player_spot(world, defs, g, from: Vector2i) -> Vector2i:
	var key := [world.get_instance_id(), from, int(g.id) if g != null else -1, world.time / 60, world.structures_gen, world.structures.size(), world.plans.size(), world.map.places.size()]
	if key == _spot_key:
		return _spot
	var kept := _kept_off(world, defs, g)
	var best := _ring_spot(world, defs, g, from, from, NEAR_REACH, kept)
	if best.x < 0:
		best = _far_spot(world, defs, g, from, kept)
	_spot_key = key
	_spot = best
	return best


## The nearest tile to `from` within `reach` of `about` the camp fits on, or (-1, -1).
static func _ring_spot(world, defs, g, from: Vector2i, about: Vector2i, reach: int, kept: Array) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bd := INF
	var r := 0
	while r <= reach:   # (about `from`: ring by ring, done once no nearer ring is left; about a corner: the square)
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p := about + Vector2i(dx, dy)
				var d := (Vector2(p) - Vector2(from)).length()
				if d > bd or (d == bd and (p.y > best.y or (p.y == best.y and p.x >= best.x))):
					continue
				if _camp_fits(world, defs, g, p, kept):
					best = p
					bd = d
		if about == from and best.x >= 0 and float(r) >= bd:
			break
		r += 1
	return best


## A crowded land: the points on the lines of the kept-off rectangles' edges (and `from`'s own row and
## column) that lie outside them all, nearest first, each looked about (`_ring_spot`, LOCAL_REACH).
static func _far_spot(world, defs, g, from: Vector2i, kept: Array) -> Vector2i:
	var xs := {from.x: true}
	var ys := {from.y: true}
	for r: Rect2i in kept:
		if r.size == Vector2i.ZERO:
			continue
		xs[r.position.x - 1] = true
		xs[r.end.x] = true
		ys[r.position.y - 1] = true
		ys[r.end.y] = true
	var cands := []
	for x in xs:
		for y in ys:
			var p := Vector2i(int(x), int(y))
			if not world.map.in_bounds(p):
				continue
			var out := true
			for r: Rect2i in kept:
				if r.has_point(p):
					out = false
					break
			if out:
				cands.append([(Vector2(p) - Vector2(from)).length_squared(), p.y, p.x, p])
	cands.sort()
	for c in cands:
		var got := _ring_spot(world, defs, g, from, c[3], LOCAL_REACH, kept)
		if got.x >= 0:
			return got
	return Vector2i(-1, -1)


## The ground a camp's middle is kept off, as rectangles: every village's border (Culture.borders),
## its outskirts as `site_refusal` reads them (grown by half a camp), other bands' ground likewise.
static func _kept_off(world, defs, g) -> Array:
	var half := Places.CAMP_SIZE / 2
	var kept: Array = []
	for r in Lazy.l("res://sim/systems/culture.gd").borders(world):
		kept.append(r)
	for pl in world.map.places:
		kept.append((pl.area as Rect2i).grow(Places.OUTSKIRTS + half))
	for o in Lazy.l(BANDS).bands(world, defs):
		if o != g and o.pos != null:
			kept.append(Places.band_ground(o).grow(half))
	return kept


## Whether the player's band could camp at `p`: room for the lean-to, outside every village (`kept`
## the rectangles of `_kept_off`, the quick test; `site_refusal` the exact one).
static func _camp_fits(world, defs, g, p: Vector2i, kept := []) -> bool:
	if not world.map.in_bounds(p) or not world.map.in_bounds(p + Vector2i(2, 1)):
		return false
	if kept.is_empty():
		kept = _kept_off(world, defs, g)
	for r: Rect2i in kept:
		if r.has_point(p):
			return false
	if not world.map.walkable(p) or not world.map.walkable(p + Vector2i(1, 0)) or not world.map.walkable(p + Vector2i(2, 1)):
		return false
	return Lazy.l(GROUPS)._clear(world, defs, p) and site_refusal(world, defs, g, p) == ""


## Command `band_permanent`: the trip band becomes a camping band the player leads; everyone leaves
## home for its camp (their partners and grown children if they say yes). "" or why not.
static func make_permanent(world, defs, pc) -> String:
	var why := permanent_refusal(world, defs, pc)
	if why != "":
		return why
	var Groups = Lazy.l(GROUPS)
	var Trip = Lazy.l(TRIP)
	var g = Trip.band_of(world, pc)
	var spot := _camp_spot(world, defs, pc)
	var people: Array = Groups.members(world, g)
	g.ai.erase("trip")
	Trip._index(world, g, false)
	var kind := "band"
	for id in defs.ids("groups"):
		if bool(defs.get_def("groups", id).get("camp", false)):
			kind = id
			break
	g.ai["type"] = kind
	g.name = Groups._band_name(world, defs, kind, pc)
	Groups._place_camp(world, defs, g, spot)
	g.ai["moved"] = world.time
	state(g).merge({"by": int(pc.id), "at": world.time})
	var came := []
	var stayed := []
	for e in people:
		var from := Places.home_id(world, e)
		var kin := kin_of(world, defs, e)
		_leave_home(world, defs, e, from)
		for k in kin:
			if k in people or Groups.group_of(world, k) != null:
				continue
			var ans := kin_answer(world, defs, k, e, pc)
			if bool(ans.yes):
				_leave_home(world, defs, k, Places.home_id(world, k))
				Groups._bind(world, defs, k, g, false)
				Social.shift(world, k.id, pc.id, Groups.WELCOME / 2.0)
				came.append(int(k.id))
				people.append(k)
			else:
				stayed.append(int(k.id))
			world.record("band_kin", [k.id, e.id, g.id], {"yes": 1 if bool(ans.yes) else 0, "why": String(ans.why), "name": g.name}, pc.id == world.pc)
	world._home_cache = {}
	_shelter(world, defs, g)
	for e in Groups.members(world, g):
		if e.id != pc.id:
			e.ai["next_think"] = 0
			e.ai.erase("goal")
	world.record("band_permanent", [pc.id, g.id], {"name": g.name, "n": Groups.members(world, g).size(), "came": came, "stayed": stayed,
			"x": spot.x, "y": spot.y}, true)
	return ""


## `e` leaves their village for the band: home and employer bonds end, no bed there; the village
## chooses its head again if they headed it. (Not Groups.leave: they don't wander, they're of a band.)
static func _leave_home(world, defs, e, from: String) -> void:
	for t in ["home", "employer"]:
		for b in Social.bonds_of(world, e.id, t):
			world.bonds.erase(b)
	world.touch_bonds()
	world._home_cache = {}
	e.bed = null
	for k in ["goal", "visit", "farm_field", "claim", "wandering", "moved_at"]:
		e.ai.erase(k)
	if e.id == world.pc and world.atlas.has("home"):
		world.atlas["home"] = ""
	if from != "" and world.place_ids.has(from):
		var Trouble = Lazy.l(TROUBLE)
		var pe = Trouble.place_entity(world, from)
		if pe != null and int(pe.ai.get("head", -1)) == e.id:
			pe.ai.erase("head")
		if not Places.members(world, from).is_empty():
			Trouble.decider(world, defs, from)
		world.record("left_home", [e.id], {"place": from, "band": 1}, e.id == world.pc)


## Those of `e`'s household who would be asked to come too: partners and grown children living at
## the same village (young children stay: a camp can't raise one).
static func kin_of(world, defs, e) -> Array:
	var out := []
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home):
		return out
	var Trouble = Lazy.l(TROUBLE)
	for b in Social.bonds_of(world, e.id):
		if not String(b.type) in ["partner", "parent"]:
			continue
		if String(b.type) == "parent" and int(b.a) != e.id:
			continue   # (their own parents stay)
		var k = world.entities.get(Social.other(b, e.id))
		if k == null or not k.alive or k.kind != "person" or k.id == world.pc or Places.home_id(world, k) != home:
			continue
		if String(b.type) == "parent" and not Trouble._grown(world, defs, k):
			continue
		if not out.has(k):
			out.append(k)
	out.sort_custom(func(a, b): return a.id < b.id)
	return out


## Whether a partner or grown child `k` follows `e` into the band led by `lead`: {yes, why, will}. No draw.
static func kin_answer(world, defs, k, e, lead) -> Dictionary:
	var Settling = Lazy.l("res://sim/systems/settling.gd")
	var partner: bool = not Social.bonds_between(world, k.id, e.id, "partner").is_empty()
	var pull: float = Settling._f(defs, "partner_pull" if partner else "friend_pull")
	var w: float = KIN_BASE + pull + Social.opinion(world, k.id, e.id) / 100.0
	if lead != null and lead.id != e.id:
		w += Social.opinion(world, k.id, lead.id) / 200.0
	var Traits = Lazy.l(TRAITS)
	var nat := 0.0
	for t in KIN_NATURE:
		if Traits.has(defs, k, t):
			nat += float(KIN_NATURE[t])
	w += nat
	var hold: float = float(Settling.hold_there(world, defs, k))
	w -= hold
	var why := "follows %s" % ("their partner" if partner else "their parent")
	if w <= 0.0:
		why = "too settled at home" if hold > 1.0 else ("too timid for the road" if nat < 0.0 else "won't leave home")
	return {"yes": w > 0.0, "why": why, "will": snappedf(w, 0.001)}


## More lean-tos inside the camp until everyone has a bed (Groups' shelter, at once: the player's band
## is always under the player's eyes, where Groups puts one up only between visits).
static func _shelter(world, defs, g) -> void:
	var Groups = Lazy.l(GROUPS)
	if not defs.has("structures", Groups.CAMP_STRUCTURE):
		return
	var camp: Rect2i = Groups.camp_rect(g)
	var fp: Array = defs.get_def("structures", Groups.CAMP_STRUCTURE).footprint
	for e in Groups.members(world, g):
		if e.bed != null and camp.has_point(e.bed):
			continue
		var bed := Places.free_bed(world, defs, camp, e)
		if bed.x < 0:
			var at := Vector2i(-1, -1)
			for y in range(camp.position.y, camp.end.y - int(fp[1]) + 1):
				for x in range(camp.position.x, camp.end.x - int(fp[0]) + 1):
					if at.x < 0 and Groups._shelter_fits(world, defs, Vector2i(x, y), fp) and not Rect2i(x, y, int(fp[0]), int(fp[1])).has_point(g.pos):
						at = Vector2i(x, y)
			if at.x < 0:
				e.bed = null
				continue
			var fuel := float(defs.config.start.fire_fuel_hours) if defs.get_def("structures", Groups.CAMP_STRUCTURE).has("burns") else 0.0
			world.add_structure(defs, Groups.CAMP_STRUCTURE, at, fuel)
			world._home_cache = {}
			bed = Places.free_bed(world, defs, camp, e)
		e.bed = bed if bed.x >= 0 else null


# --- asking people to join ----------------------------------------------------------------------------

## Why `lead` can't ask `e` to join their band ("" if they can).
static func ask_refusal(world, defs, lead, e) -> String:
	var g = led_by(world, defs, lead)
	if g == null:
		return "You lead no band of your own."
	if e == null or not e.alive or e.kind != "person" or e == lead:
		return "Nobody to ask."
	if e.ai.has("undead") or e.ai.has("trader") or e.hostile or not e.combat.is_empty() or e.in_break:
		return "Not now."
	if not Lazy.l(TROUBLE)._grown(world, defs, e):
		return "Not until they're grown."
	if Lazy.l(GROUPS).group_of(world, e) != null:
		return "%s already belongs to %s." % [e.name, Lazy.l(GROUPS).group_of(world, e).name]
	if Lazy.l(BANDS).full(world, defs, g):
		return "The band is as big as it can be."
	if lead.pos == null or e.pos == null or Lazy.l(COMBAT).dist(lead.pos, e.pos) > 2:
		return "Walk over first."
	var a: Dictionary = e.ai.get("asked_band", NONE)
	if int(a.get("g", -1)) == int(g.id) and world.time - int(a.get("t", 0)) < ASK_REST:
		return "%s said no today." % e.name
	return ""


## What `e` says to leaving home for `lead`'s band: {yes, why, score}. No draw.
static func answer(world, defs, lead, e) -> Dictionary:
	var g = led_by(world, defs, lead)
	var Bands = Lazy.l(BANDS)
	var Traits = Lazy.l(TRAITS)
	var c: Dictionary = Bands.cfg(defs).recruit if defs.config.has("bands") else {"mood_below": 30, "belonging_below": 25}
	var parts := {}
	parts["regard"] = Social.opinion(world, e.id, lead.id) / 25.0
	parts["renown"] = RENOWN_PULL * float(Bands.renown(world, g)) if g != null else 0.0
	var disc := 0.0
	if Lazy.l("res://sim/systems/needs.gd").mood(defs, e) < float(c.mood_below):
		disc += DISCONTENT_MOOD
	if float(e.needs.get("belonging", 100.0)) < float(c.belonging_below):
		disc += DISCONTENT_BELONG
	parts["unhappy"] = disc
	var nat := 0.0
	for t in NATURE:
		if Traits.has(defs, e, t):
			nat += float(NATURE[t])
	parts["nature"] = nat
	var ties := 0.0
	if not Social.bonds_of(world, e.id, "partner").is_empty():
		ties -= PARTNER_STAYS
	for b in Social.bonds_of(world, e.id, "parent"):
		if int(b.a) == e.id:
			var k = world.entities.get(int(b.b))
			if k != null and k.alive and not Lazy.l(TROUBLE)._grown(world, defs, k):
				ties -= YOUNG_CHILD
				break
	var home := Places.home_id(world, e)
	if home != "" and world.place_ids.has(home) and Lazy.l(TROUBLE).decider(world, defs, home) == e:
		ties -= HEADS_HOME
	parts["ties"] = ties
	var score := 0.0
	for k in parts:
		score += float(parts[k])
	var yes: bool = score >= ASK_BAR
	var why := ""
	if yes:
		why = "unhappy at home" if disc > 0.0 and disc >= parts.regard else ("for your name" if parts.renown >= 0.5 and parts.renown >= parts.regard else ("bold" if nat > 0.0 and nat >= parts.regard else "they think well of you"))
	else:
		var worst := ""
		var worst_v := 0.0
		for k in ["regard", "nature", "ties"]:
			if float(parts[k]) < worst_v:
				worst_v = float(parts[k])
				worst = k
		why = {"regard": "they don't think well enough of you", "nature": "too timid for the road", "ties": "too much keeps them at home"}.get(worst, "they'd rather stay")
	return {"yes": yes, "why": why, "score": snappedf(score, 0.001), "parts": parts}


## Command `band_ask {of}`: `lead` asks `e` to leave home and join the band. "" or why it couldn't be asked
## (the answer is the event `band_asked` {yes, why}).
static func ask(world, defs, lead, e) -> String:
	var why := ask_refusal(world, defs, lead, e)
	if why != "":
		return why
	var g = led_by(world, defs, lead)
	var ans := answer(world, defs, lead, e)
	world.record("band_asked", [lead.id, e.id, g.id], {"yes": 1 if bool(ans.yes) else 0, "why": String(ans.why), "name": g.name}, lead.id == world.pc)
	if not bool(ans.yes):
		e.ai["asked_band"] = {"g": int(g.id), "t": world.time}
		return ""
	take(world, defs, g, e, lead)
	return ""


## `e` comes into the band: leaves home (and their kin who say yes with them), a bed at the camp.
static func take(world, defs, g, e, lead) -> void:
	var Groups = Lazy.l(GROUPS)
	var kin := kin_of(world, defs, e)
	_leave_home(world, defs, e, Places.home_id(world, e))
	Groups.join(world, defs, e, g)
	e.ai.erase("asked_band")
	if lead != null:
		Social.shift(world, e.id, lead.id, Groups.WELCOME / 2.0)
	for k in kin:
		if Groups.group_of(world, k) != null:
			continue
		var ans := kin_answer(world, defs, k, e, lead)
		world.record("band_kin", [k.id, e.id, g.id], {"yes": 1 if bool(ans.yes) else 0, "why": String(ans.why), "name": g.name}, lead != null and lead.id == world.pc)
		if bool(ans.yes):
			_leave_home(world, defs, k, Places.home_id(world, k))
			Groups.join(world, defs, k, g)
	_shelter(world, defs, g)
	e.ai["next_think"] = 0


# --- camp actions ------------------------------------------------------------------------------------

## Why the player can't move the band's camp to where they stand ("" if they can).
static func move_refusal(world, defs, pc) -> String:
	var g = led_by(world, defs, pc)
	if g == null:
		return "You lead no band of your own."
	if pc.ai.has("sally") or g.ai.has("trip"):
		return "Not while the band has a trip set."
	if not pc.combat.is_empty():
		return "Not in the middle of a fight."
	if pc.pos == null:
		return "Nowhere to camp."
	var spot := player_spot(world, defs, g, pc.pos)   # 0.92.1: here, or the nearest ground outside every village
	if spot.x < 0:
		return "Nowhere outside the villages' borders near here."
	if Lazy.l(COMBAT).dist(spot, g.pos) < 3:
		return "The camp is here already."
	return ""


## Why a camp can't stand at `at` ("" if it can): not on a village's ground or inside its border, not on
## another band's ground.
static func site_refusal(world, defs, g, at: Vector2i) -> String:
	var r := Rect2i(at.x - Places.CAMP_SIZE / 2, at.y - Places.CAMP_SIZE / 2, Places.CAMP_SIZE, Places.CAMP_SIZE)
	for p in world.map.places:
		if (p.area as Rect2i).grow(Places.OUTSKIRTS).intersects(r):
			return "This is %s's ground." % Places.label(world, String(p.id))
	var Culture = Lazy.l("res://sim/systems/culture.gd")
	if Culture.inside(world, at):
		return "This lies inside a village's border."
	for o in Lazy.l(BANDS).bands(world, defs):
		if o != g and o.pos != null and Places.band_ground(o).intersects(r):
			return "This is %s's ground." % o.name
	return ""


## Command `camp_move`: the camp to where the player stands (0.92.1: or the nearest ground outside every
## village, `player_spot`). Members not in sight walk there; those in
## sight find it. Bare land (nothing to gather in season) and they grumble at once. "" or why not.
static func move_here(world, defs, pc) -> String:
	var why := move_refusal(world, defs, pc)
	if why != "":
		return why
	var Groups = Lazy.l(GROUPS)
	var g = led_by(world, defs, pc)
	var old: Vector2i = g.pos
	var spot := player_spot(world, defs, g, pc.pos)
	var s = Groups.camp_fire(world, g)
	if s != null:
		world.structures.erase(s)
		world.index_structures(defs)
	Groups._place_camp(world, defs, g, spot)
	g.ai["moved"] = world.time
	for e in Groups.members(world, g):
		e.bed = null
		e.t2.erase("spot")
		e.t2.erase("work")
		if e.tier == 2 and e.pos != null:
			Lazy.l("res://sim/systems/tiers.gd").arrive(world, defs, e, g.pos)
		e.ai["next_think"] = 0
	_shelter(world, defs, g)
	var bare: bool = not land_left(world, defs, g)
	if bare:
		_grumble(world, defs, g, GRUMBLE_MOVE, "bare")
	world.record("camp_moved", [g.id], {"name": g.name, "from": [old.x, old.y], "to": [g.pos.x, g.pos.y], "bare": 1 if bare else 0})
	return ""


## Each member but the leader thinks `by` less of the leader; event `band_grumbled` {why}.
static func _grumble(world, defs, g, by: float, why: String) -> void:
	var Groups = Lazy.l(GROUPS)
	var lead = Groups.leader(world, g)
	if lead == null:
		return
	var who := [int(lead.id)]
	for e in Groups.members(world, g):
		if e != lead:
			Social.shift(world, e.id, lead.id, -by)
			who.append(int(e.id))
	if who.size() > 1:
		state(g)["gr"] = Clock.day(world.time)
		world.record("band_grumbled", who, {"why": why, "name": g.name, "group": int(g.id)}, lead.id == world.pc)


## The band's day, the player leading (Bands.day, in place of an NPC band's choices): grumbling at a
## bare or hungry camp, everyone bedded, the band's coin spent on food from members' packs (never the
## player's), the discontented taken in by renown, patrols at the camp of a raided village.
static func day(world, defs, g, people: Array) -> void:
	var Groups = Lazy.l(GROUPS)
	var Bands = Lazy.l(BANDS)
	var lean: bool = int(g.ai.get("lean", 0)) > 0
	if not land_left(world, defs, g):
		_grumble(world, defs, g, GRUMBLE, "bare")
	elif lean:
		_grumble(world, defs, g, GRUMBLE, "hungry")
	var others := people.filter(func(e): return e.id != world.pc)
	if not others.is_empty():
		Bands.spend(world, defs, g, others)
	Bands.recruit(world, defs, g, Groups.members(world, g), Bands.state(g))
	_shelter(world, defs, g)


## Trip.on_end for a camping band's trip: the band goes on; a raid is noted in the band's memory (as a
## Viking band's raid is: Bands.note), so the raided may send a patrol.
static func trip_over(world, defs, g, data: Dictionary) -> void:
	var Bands = Lazy.l(BANDS)
	var place := String(data.get("to", ""))
	if String(data.get("k", "")) == "raid" and place != "" and world.place_ids.has(place):
		Bands.note(world, defs, g, place, "raid")
		Bands.note(world, defs, g, place, "won" if String(data.get("outcome", "")) == "raided" else "lost")
	for m in Lazy.l(GROUPS).members(world, g):
		m.ai["next_think"] = 0


# --- founding, joining, tribute ----------------------------------------------------------------------

## The camp reckoned as a village would be (Strikeout.reckon_band: the camp's ground, the band's
## people; 0.92.1: the food in the camp's own stores, never the packs): {at, ground, rect, parts, draw, food_days}.
static func reckon(world, defs, g) -> Dictionary:
	return Lazy.l(STRIKE).reckon_band(world, defs, g, Lazy.l(GROUPS).members(world, g), true)


## Why the player can't found a village at the camp ("" if they can).
static func found_refusal(world, defs, pc, r := NONE) -> String:
	var g = led_by(world, defs, pc)
	if g == null:
		return "You lead no band of your own."
	if pc.ai.has("sally") or g.ai.has("trip"):
		return "Not while the band has a trip set."
	if not pc.combat.is_empty():
		return "Not in the middle of a fight."
	if pc.pos == null or not Places.camp_rect(g).grow(2).has_point(pc.pos):
		return "Go to the camp first."
	var Strike = Lazy.l(STRIKE)
	if r.is_empty():
		r = reckon(world, defs, g)
	var why: String = Strike.site_refusal(world, defs, r.rect)
	if why != "":
		return why
	# 0.92.1 (the designer: "the band must settle and stock up first"): food stored at the camp, its own
	# stores only, BAND_FOOD_DAYS a head (as a wildling band needs to settle), said in days for them all
	var heads: int = maxi(1, Lazy.l(GROUPS).members(world, g).size())
	if float(r.food_days) < Strike.BAND_FOOD_DAYS:
		return "Food stored here: %d of %d days." % [floori(float(r.food_days) * heads), ceili(Strike.BAND_FOOD_DAYS * heads)]
	if int(r.draw) < Strike.FOUND_DRAW:
		return "Not enough here yet to draw people: %d of %d. Buildings about the camp, days of food in its stores and a field would do it." % [int(r.draw), Strike.FOUND_DRAW]
	return ""


## Command `band_found {name}`: the band founds a village at its camp, the player its head (Strike Out
## at the camp: the place made as Exodus makes one, everyone settled there in the beds they have, the
## band ended "settled"). "" or why not.
static func found(world, defs, pc, raw: String) -> String:
	var g = led_by(world, defs, pc)
	var r := reckon(world, defs, g) if g != null else NONE
	var why := found_refusal(world, defs, pc, r)
	if why != "":
		return why
	var Strike = Lazy.l(STRIKE)
	why = Strike.name_refusal(world, defs, raw)
	if why != "":
		return why
	var Villages = Lazy.l("res://sim/systems/villages.gd")
	var Groups = Lazy.l(GROUPS)
	var Exodus = Lazy.l("res://sim/systems/exodus.gd")
	var people: Array = Strike.band_folk(world, g)
	var band_name := String(g.name)
	var slept := {}
	for e in people:
		slept[e.id] = e.bed if e.bed != null else Vector2i(-1, -1)
	world._defs = defs
	Groups.disband(world, defs, g, "settled")
	var pid: String = Exodus.make_place(world, defs, "", r.rect, pc, Villages.clean_name(raw))
	var area := Places.area(world, pid)
	var who := [int(pc.id)]
	for e in people:
		if e.alive:
			Strike._settle(world, defs, e, pid, area, slept.get(e.id, Vector2i(-1, -1)))
			if e.id != pc.id:
				who.append(int(e.id))
	var pe = Strike._open(world, defs, pid)
	world.record("founded_village", who, {"place": pid, "name": String(pe.name), "from": "", "draw": int(r.draw), "band": band_name}, true)
	return pid


## Suggested names for the camp's village (no draw on world.rng).
static func suggest(world, defs, g, k := 0) -> String:
	var Villages = Lazy.l("res://sim/systems/villages.gd")
	var lead = Lazy.l(GROUPS).leader(world, g)
	return Villages.suggest_name(world, defs, absi(hash([int(g.pos.x), int(g.pos.y), int(world.world_seed)])) + k * 97, Villages.peoples_of([lead] if lead != null else [], defs), Lazy.l("res://sim/systems/tongues.gd").of_folk(defs, [lead]))


## The village the player stands at (its ground and outskirts), "" for none.
static func place_at(world, at) -> String:
	if at == null:
		return ""
	for p in world.map.places:
		var pid := String(p.id)
		if world.place_ids.has(pid) and Places.area(world, pid).grow(Places.OUTSKIRTS).has_point(at) and not Places.members(world, pid).is_empty():
			return pid
	return ""


## Why the band can't join `place` ("" if it can): standing there, its head thinking JOIN_OPINION of the
## player, a bed free there.
static func join_refusal(world, defs, pc, place: String) -> String:
	var g = led_by(world, defs, pc)
	if g == null:
		return "You lead no band of your own."
	if pc.ai.has("sally") or g.ai.has("trip"):
		return "Not while the band has a trip set."
	if place == "" or not world.place_ids.has(place) or place_at(world, pc.pos) != place:
		return "Go to the village first."
	var head = Lazy.l(TROUBLE).decider(world, defs, place)
	if head == null:
		return "There's nobody there to ask."
	if Social.opinion(world, head.id, pc.id) < JOIN_OPINION:
		return "%s doesn't think well enough of you to take the band in." % head.name
	if Places.free_bed(world, defs, Places.area(world, place)).x < 0:
		return "There's no bed free there."
	return ""


## Command `band_join {place}`: the band gives up the road and joins `place`: everyone's home there, a
## bed where one is free; the band ended "settled". "" or why not.
static func join_village(world, defs, pc, place: String) -> String:
	var why := join_refusal(world, defs, pc, place)
	if why != "":
		return why
	var Groups = Lazy.l(GROUPS)
	var g = led_by(world, defs, pc)
	var people: Array = Groups.members(world, g)
	var head = Lazy.l(TROUBLE).decider(world, defs, place)
	var band_name := String(g.name)
	Groups.disband(world, defs, g, "settled")
	var area := Places.area(world, place)
	var Strike = Lazy.l(STRIKE)
	var who := [int(pc.id)]
	for e in people:
		if not e.alive:
			continue
		Strike._settle(world, defs, e, place, area, Vector2i(-1, -1))
		if e.id != pc.id:
			who.append(int(e.id))
			if head != null:
				Social.shift(world, e.id, head.id, 10.0)
	world._home_cache = {}
	Lazy.l("res://sim/systems/tier3.gd")._forget_households()
	world.record("band_joined", who, {"place": place, "name": Places.label(world, place), "band": band_name, "by": head.id if head != null else -1}, true)
	return ""


## Why the band can't ask `place` for tribute now ("" if it can): standing at it with the band, not
## asked lately (Bands' rest_days), a village with something to give.
static func demand_refusal(world, defs, pc, place: String) -> String:
	var g = led_by(world, defs, pc)
	if g == null:
		return "You lead no band of your own."
	if place == "" or place_at(world, pc.pos) != place:
		return "Go to the village first."
	if not pc.combat.is_empty():
		return "Not in the middle of a fight."
	if not defs.config.has("bands"):
		return "Not here."
	var Bands = Lazy.l(BANDS)
	var c: Dictionary = Bands.cfg(defs).demand
	if world.time - int(Bands.state(g).get("dm", NONE).get(place, -(1 << 40))) < int(c.rest_days) * Clock.DAY:
		return "You asked %s lately." % Places.mid(world, place)
	var Trouble = Lazy.l(TROUBLE)
	if Trouble.decider(world, defs, place) == null:
		return "There's nobody there to ask."
	if Trouble.store_goods(world, defs, place) < float(defs.config.trouble.demand_least) / float(defs.config.trouble.demand_share):
		return "%s has nothing worth asking for." % Places.label(world, place)
	return ""


## Command `band_demand {place}`: the band asks `place` for goods, as a Viking band does: its head
## answers at once by Trouble.choose (the band's real strength, the leader's renown and the head's
## regard: Bands.sway). Paid: the goods into the player's pack. Refused: the village keeps a watch;
## the raid is the player's to make (a Raid from the Band sheet). Asking is an affront: the head thinks
## less of the player either way. "" or why not; the answer is the event `band_demand`.
static func demand(world, defs, pc, place: String) -> String:
	var why := demand_refusal(world, defs, pc, place)
	if why != "":
		return why
	var Bands = Lazy.l(BANDS)
	var Trouble = Lazy.l(TROUBLE)
	var Story = Lazy.l("res://sim/systems/story.gd")
	var g = led_by(world, defs, pc)
	var st: Dictionary = Bands.state(g)
	if not st.has("dm"):
		st["dm"] = {}
	st.dm[place] = world.time
	var people: Array = Lazy.l(GROUPS).members(world, g)
	var want: int = Trouble.demand(world, defs, place)
	var who = Trouble.decider(world, defs, place)
	var p := {"kind": "greedy", "want": want, "n": people.size(), "str": snappedf(Bands.strength(world, defs, people), 0.01), "rb": g.id, "lead": pc.id, "place": place}
	var choice: String = Trouble.choose(world, defs, place, p, who)
	Social.shift(world, who.id, pc.id, -DEMAND_AFFRONT)
	if choice == "pay":
		var got: Dictionary = Story._hand_over(world, defs, Places.area(world, place), want, pc.inventory)
		if not got.is_empty():
			Bands.note(world, defs, g, place, "paid")
			world.record("band_demand", [who.id, pc.id], {"place": place, "rb": g.id, "name": g.name, "want": want, "choice": "paid", "items": got}, true)
			Bands.share_gear(world, defs, people)
			return ""
	Bands.note(world, defs, g, place, "refused")
	Trouble.set_watch(world, defs, place)
	world.record("band_demand", [who.id, pc.id], {"place": place, "rb": g.id, "name": g.name, "want": want, "choice": "refused"}, true)
	return ""


# --- challenges --------------------------------------------------------------------------------------

## Why `e` can't challenge the leader of their band now ("" if they can).
static func challenge_refusal(world, defs, e, walk := true) -> String:
	var g = band_of(world, defs, e)
	if g == null:
		return "You belong to no band."
	var Groups = Lazy.l(GROUPS)
	var lead = Groups.leader(world, g)
	if lead == null or not lead.alive:
		return "There's nobody to challenge."
	if lead == e:
		return "You lead it already."
	if not Lazy.l(TROUBLE)._grown(world, defs, e):
		return "Not until you're grown."
	if e.in_break or not e.combat.is_empty() or not lead.combat.is_empty() or e.ai.has("sally") or e.ai.has("follow"):
		return "Not now."
	var Covenant = Lazy.l(COVENANT)
	var last := int(e.ai.get(Covenant.CHALLENGED, -Covenant.REST_DAYS * 2))
	if Clock.day(world.time) - last < Covenant.REST_DAYS:
		return "You challenged them lately: give it %d days." % (Covenant.REST_DAYS - (Clock.day(world.time) - last))
	if walk and e.tier == 1 and lead.tier == 1 and e.pos != null and lead.pos != null and Lazy.l(COMBAT).dist(e.pos, lead.pos) > 1:
		return "Walk over first."
	return ""


## `e` challenges their band's leader: a test of wisdom by the band (Covenant's: each of the band but
## the two stands with whichever they think better of, the leader Covenant.INCUMBENT ahead, a hashed
## doubt each); won, `e` leads; lost, the band thinks less of them. "" or why not. Event `band_challenged`.
static func challenge(world, defs, e, walk := true) -> String:
	var why := challenge_refusal(world, defs, e, walk)
	if why != "":
		return why
	var Groups = Lazy.l(GROUPS)
	var Covenant = Lazy.l(COVENANT)
	var g = band_of(world, defs, e)
	var lead = Groups.leader(world, g)
	e.ai[Covenant.CHALLENGED] = Clock.day(world.time)
	var r := _wisdom(world, defs, g, e, lead)
	var data := {"group": int(g.id), "name": g.name, "won": bool(r.won), "for": int(r["for"]), "against": int(r.against)}
	if bool(r.won):
		Groups._unbind(world, lead, g)
		Groups._bind(world, defs, lead, g, false)
		Groups._bind(world, defs, e, g, true)
		Social.shift(world, lead.id, e.id, -Covenant.HEAD_REGARD)
	else:
		for o in Groups.members(world, g):
			if o != e:
				Social.shift(world, o.id, e.id, -(Covenant.HEAD_REGARD if o == lead else Covenant.LOSE_REGARD))
	world.record("band_challenged", [e.id, lead.id], data, e.id == world.pc or lead.id == world.pc)
	return ""


static func _wisdom(world, defs, g, a, h) -> Dictionary:
	var Covenant = Lazy.l(COVENANT)
	var pro := 0
	var con := 0
	var social := 0.5 * (float(a.skills.get("social", 0.0)) - float(h.skills.get("social", 0.0)))
	var d := Clock.day(world.time)
	for o in Lazy.l(GROUPS).members(world, g):
		if o == a or o == h or not Lazy.l(TROUBLE)._grown(world, defs, o):
			continue
		var doubt: int = posmod(hash([int(world.world_seed), int(o.id), int(a.id), d, "band"]), 2 * Covenant.DOUBT + 1) - Covenant.DOUBT
		var lean: float = Social.opinion(world, o.id, a.id) - Social.opinion(world, o.id, h.id) - Covenant.INCUMBENT + social + float(doubt)
		if lean > 0.0:
			pro += 1
		else:
			con += 1
	if pro + con == 0:
		var doubt: int = posmod(hash([int(world.world_seed), int(a.id), d, "band"]), 2 * Covenant.DOUBT + 1) - Covenant.DOUBT
		return {"won": social + float(doubt) > Covenant.INCUMBENT, "for": 0, "against": 0}
	return {"won": pro > con, "for": pro, "against": con}


## Groups._membership, when a member of the player's band would have overthrown them: they challenge
## instead (rested: Covenant.REST_DAYS between one's challenges). True when the rule was this one's.
static func rival(world, defs, g, e) -> bool:
	if not mine(world, defs, g):
		return false
	if challenge_refusal(world, defs, e, false) == "":
		challenge(world, defs, e, false)
	return true


# --- the player's death --------------------------------------------------------------------------------

## Needs.die, for the player: a band they led goes on at once under a new leader by its rule (the
## succession Groups._membership would make at midnight), as an NPC band's does.
static func pc_died(world, defs, pc) -> void:
	var Groups = Lazy.l(GROUPS)
	var g = Groups.group_of(world, pc)
	if not is_camp(defs, g) or Groups.leader_id(g) != pc.id:
		return
	pc.ai["camp_was"] = int(g.id)   # (Succession's heirs: the band, once the bond is gone)
	var rest: Array = Groups.members(world, g).filter(func(e): return e != pc and e.alive)
	if rest.is_empty():
		return
	if g.ai.has("trip"):
		Lazy.l(TRIP).finish(world, defs, g, "fell")
	var order := heirs(world, defs, pc)
	var heir = order[0] if not order.is_empty() else Groups._pick(world, defs, Groups.kind_of(defs, g), rest, pc)
	if heir != null:
		Groups._make_leader(world, defs, g, heir, pc, "death")


## Succession.heirs: the living grown of the player's band (the one they led when they died), its leader
## first, then by standing among it (a camp is a household of the road).
static func heirs(world, defs, pc) -> Array:
	var Groups = Lazy.l(GROUPS)
	var g = band_of(world, defs, pc)
	if g == null and pc.ai.has("camp_was"):
		g = world.entities.get(int(pc.ai.camp_was))
		if not is_camp(defs, g):
			g = null
	if g == null:
		return []
	var people: Array = Groups.members(world, g)
	var lead: int = Groups.leader_id(g)
	var out := people.filter(func(e): return e.id != pc.id and e.alive and e.kind == "person" and Lazy.l(TROUBLE)._grown(world, defs, e))
	out.sort_custom(func(a, b):
		if (a.id == lead) != (b.id == lead):
			return a.id == lead
		var sa: float = Groups.standing(world, a.id, people)
		var sb: float = Groups.standing(world, b.id, people)
		return sa > sb if sa != sb else a.id < b.id)
	return out


# --- patrols at raiding camps ----------------------------------------------------------------------------

## Once a day (Bands.day's end): a village a camping band raided since it last looked sends a patrol of
## its fighters at the camp (a trip, `patrol` to `band:<id>`, led by its best fighter), within
## PATROL_REACH, once in PATROL_REST_DAYS, when the patrol's strength is PATROL_DARE of the band's, on a
## day's hashed chance. Its people are of the village; the trip's own code takes it there and fights.
static func patrol_day(world, defs) -> void:
	if world.skipping or not defs.has("groups", "trip"):
		return
	var Bands = Lazy.l(BANDS)
	var day := Clock.day(world.time)
	for g in Bands.bands(world, defs):
		if g.pos == null or g.ai.has("story") or not g.ai.has("rb"):
			continue
		var h: Dictionary = g.ai.rb.get("h", NONE)
		if h.is_empty():
			continue
		var st := state(g)
		var seen: Dictionary = st.get("seen", {})
		for place in h.keys():
			var raids := int((h[place] as Array)[Bands.H_RAID])
			if raids <= int(seen.get(place, 0)):
				continue
			if world.time - int(st.get("pt", NONE).get(place, -(1 << 40))) < PATROL_REST_DAYS * Clock.DAY:
				seen[place] = raids
				continue
			if absi(hash([int(g.id), String(place), day, "patrol"])) % 1000 >= roundi(PATROL_CHANCE * 1000.0):
				continue   # (not today: looked at again tomorrow)
			seen[place] = raids
			if send_patrol(world, defs, String(place), g):
				if not st.has("pt"):
					st["pt"] = {}
				st.pt[place] = world.time
		st["seen"] = seen


## `place` sends a patrol at the band `g`'s camp: true if it set out.
static func send_patrol(world, defs, place: String, g) -> bool:
	if not world.place_ids.has(place) or Lazy.l("res://sim/systems/tier3.gd").reach(Places.area(world, place), g.pos) > float(PATROL_REACH):
		return false
	var Trip = Lazy.l(TRIP)
	var Threat = Lazy.l(THREAT)
	var Bands = Lazy.l(BANDS)
	var fighters := []
	for m in Places.members(world, place):
		if m.id == world.pc or m.kind != "person" or not m.alive or m.tier == 3 or m.in_break or m.hostile or not m.combat.is_empty():
			continue
		if Lazy.l(GROUPS).group_of(world, m) != null or m.ai.has("sally") or m.ai.has("raid") or m.ai.has("follow"):
			continue
		if not Lazy.l(TROUBLE)._grown(world, defs, m) or Lazy.l("res://sim/systems/sally.gd").badly_hurt(m):
			continue
		if float(Threat.fighter(world, defs, m)) <= 0.0:
			continue
		fighters.append(m)
	if fighters.size() < PATROL_LEAST:
		return false
	fighters.sort_custom(func(a, b):
		var fa: float = Threat.fighter(world, defs, a)
		var fb: float = Threat.fighter(world, defs, b)
		return fa > fb if fa != fb else a.id < b.id)
	var lead = fighters[0]
	var to := "band:%d" % int(g.id)
	if Trip.set_trip(world, defs, lead, "patrol", to) != "":
		return false
	var tg = Trip.band_of(world, lead)
	for m in fighters.slice(1):
		if Lazy.l(GROUPS).members(world, tg).size() >= PATROL_MOST:
			break
		if Lazy.l(COMBAT).dist(m.pos, lead.pos) > Trip.CALL_REACH or m.tier != lead.tier:
			continue
		if bool(Trip.answer(world, defs, lead, m).yes):
			Trip.add_member(world, defs, tg, m)
	var going: Array = [lead] + Trip.who_comes(world, defs, lead)
	if going.size() < PATROL_LEAST or Bands.strength(world, defs, going) < PATROL_DARE * Bands.strength(world, defs, Lazy.l(GROUPS).members(world, g)):
		Trip.finish(world, defs, tg, "called_off")
		return false
	if Trip.set_out(world, defs, lead) != "":
		Trip.finish(world, defs, tg, "called_off")
		return false
	world.record("patrol_sent", [lead.id, g.id], {"place": place, "name": g.name, "n": going.size()}, mine(world, defs, g) or Places.home_id(world, world.pc_entity()) == place)
	return true
