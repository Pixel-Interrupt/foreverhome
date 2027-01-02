extends RefCounted
## Bands for your own endeavours (0.67 "Bands"; the designer's decisions, rounds A to C). Anyone
## sets what they are going to do (a trip), gathers a band for it, and leads it out:
##   - RAID a village: the band goes for its stores (Raids, bold; away and in a skip Trouble.clash),
##     with the raided's resentment, the head's grudge (Grudges) and the name for it (Repute) as
##     today's raids have;
##   - TRADE, a caravan: to a village (each carrier's goods dealt with its stores by worth, as a far
##     trader deals: Far._deal_at, valued by the carrier's own needs), or out a gate to a far place
##     (they go beyond the map and come back days later with what it makes); carts carry more;
##   - HUNT: deer and rabbits about the ground gone after, small game snared (Work's `hunt_small_game`);
##   - FORAGE, FISH (0.91): the band's foraging (berries, mushrooms, roots) or fishing, the same way
##     as a hunt (`GATHERS`: the processes each is; at the ground for HUNT_HOURS, near the leader);
##   - PATROL: out to a band's camp and at them (sally.gd's fight), a site heard of (Explore), or
##     round home.
## A band is a group (data/groups kind `trip`: Groups.leader is its leader, so the formation piece's
## `Formations.leader_of` finds it), and the going out is sally.gd's: a leader and followers to a
## target, kept together, fighting together (`Sally.start` with target kind `trip`). Nothing in the
## follow logic knows the four trips: they are this file's `arrive`/`there`/`resolve`, so a later
## kind (a pilgrimage, a squad in an army, a levy) is one more word here.
##
## Joining (`answer`, `ask`): anyone may be asked, of any village. They weigh their regard for the
## leader, their nature for the trip (NATURE: the timid won't raid, the bold will) and what they are
## good at (a hunter to a hunt, a fighter to a raid). Deterministic: no draw. The keen come and offer
## of their own accord (Offers' `join`, by day, before the band sets out).
## Members gather to the leader before setting out (`muster`: AI goal, and an hour's walk away).
##
## The stand-in (`stand_in_*`): a village's head setting out with a band leaves someone of their
## household in charge (the game suggests the steadiest); while the band is out Trouble.decider
## answers with them, so demands and petitions are decided by THEIR nature (Trouble.choose, nature
## counted STAND_IN_NATURE times), and the leader hears what was decided as news (`decided`), when
## it reaches them. Alone, or with nobody to leave, decisions reach the head as before.
##
## State, whole numbers and words only (no format change: `ai` is free-form): the group's
## `ai.trip` {k, to, nm, x, y, set, stage (set/out/there/abroad), out, at, n, si, p, far, back,
## raiders, outcome}; the leader's `ai.sally` (sally.gd's, k "trip", g); followers' `ai.follow`;
## a carrier's `ai.trip_goods` {item: qty}; `ai.asked_join` {g, t} after a no; `ai.join_offered`
## (a group id); `ai.abroad` {g, far, back} beyond a gate; the place entity's `ai.stand_in` {id, by,
## g, t}; the leader's `ai.report` {si, t} once home; the homestead entity's `ai.trips` (group ids).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Social := preload("res://sim/systems/social.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

const SALLY := "res://sim/systems/sally.gd"
const GROUPS := "res://sim/systems/groups.gd"
const TROUBLE := "res://sim/systems/trouble.gd"
const COMBAT := "res://sim/systems/combat.gd"
const STORY := "res://sim/systems/story.gd"
const COMMANDS := "res://sim/core/commands.gd"
const TRAITS := "res://sim/systems/traits.gd"
const FAR := "res://sim/systems/far.gd"
const TRADE := "res://sim/systems/trade.gd"
const PRICING := "res://sim/systems/pricing.gd"   # 0.71: a lot priced unit by unit
const RAIDS := "res://sim/systems/raids.gd"
const AI := "res://sim/systems/ai.gd"
const NEEDS := "res://sim/systems/needs.gd"
const STAND_BY := "res://sim/systems/stand_by.gd"   # 1.6: a band there to defend, waiting like people
const DEFEND := "res://sim/systems/defend.gd"   # 0.69: a band sent to stand with a pact partner (kind "defend": not one you set in Talk)

const SHARE := "res://sim/systems/share.gd"
const KINDS := ["raid", "trade", "hunt", "forage", "fish", "patrol", "explore", "tend", "seek", "prospect", "quarry", "settle"]   # (1.7: settle, striking out for good, systems/settlers.gd) (1.2: quarry, a work party, systems/parties.gd) vocabulary: each one's doing is `arrive`, `_there` and `resolve_away` (0.92: explore in systems/explore_trip.gd, tend in systems/tend.gd; 0.96: seek, a teacher sought, in systems/seek.gd; prospect, an ore tale looked into, in systems/prospect.gd)
const SETTLERS := "res://sim/systems/settlers.gd"   # 1.7: a band that strikes out with an oxcart to found a village
const SEEK := "res://sim/systems/seek.gd"   # 0.96: the band that seeks a teacher for its leader
const WHERE := "res://sim/systems/whereabouts.gd"   # 1.6: who knows where the villages are
const PROSPECT := "res://sim/systems/prospect.gd"   # 0.96: an ore tale looked into
const EXPLORE_TRIP := "res://sim/systems/explore_trip.gd"   # 0.92: the exploring band (ruins searched, a land beyond a gate scouted)
const TRIP_KIT := "res://sim/systems/trip_kit.gd"           # 0.92: members draw kit for the trip as it sets out
const TRIP_END := "res://sim/systems/trip_end.gd"           # 1.2: the player's band never ends unseen (their word first)
## 0.91 (the designer: "Split out Foraging and Fishing band types. Hunting is deer, rabbits and
## snares only"): the gathering trips and the processes each is, in the order they're tried.
const GATHERS := {"hunt": ["hunt_small_game"], "forage": ["forage_berries", "forage_mushrooms", "dig_roots"], "fish": ["catch_fish"],
		"quarry": ["mine_silver", "mine_ore", "quarry_stone"]}   # (1.2: a work party digs, silver first: systems/parties.gd)
const PARTIES := "res://sim/systems/parties.gd"
const CROSSINGS := "res://sim/systems/crossings.gd"   # 1.5: a work party that builds a bridge
const GAME := ["deer", "rabbit"]   # what a hunting band goes after (no boar at bay, no wolves, no ferals)
## 0.91 (the designer: Hale, in a hunting band, "seemed to forage instead of following"): one of a
## gathering band works within this many tiles of the leader; further, they come back to them.
const STAY_NEAR := 10
const FIGHTS := ["raid", "patrol"]                   # the trips that are a fight: children and the old stay home
## A trip's pull on someone's nature (Traits): added to their will to come.
const NATURE := {
	"raid": {"bold": 1.5, "ambitious": 0.8, "timid": -3.0, "caring": -1.0, "steady": -0.3},
	"trade": {"curious": 0.8, "ambitious": 0.6, "steady": 0.4, "lazy": -0.8},
	"hunt": {"bold": 0.6, "curious": 0.4, "timid": -0.5, "lazy": -0.6},
	"forage": {"steady": 0.5, "curious": 0.4, "caring": 0.3, "lazy": -0.6},
	"fish": {"steady": 0.6, "curious": 0.3, "lazy": -0.4},
	"patrol": {"bold": 1.0, "caring": 0.6, "steady": 0.4, "timid": -1.5},
	"explore": {"curious": 1.5, "ambitious": 0.6, "bold": 0.4, "timid": -1.0, "lazy": -0.6},   # 0.92
	"tend": {"caring": 1.0, "steady": 0.4, "curious": 0.3, "lazy": -0.6},
	"seek": {"curious": 1.0, "caring": 0.4, "steady": 0.4, "lazy": -0.8},   # 0.96: days of work for another village
	"prospect": {"curious": 1.0, "ambitious": 0.8, "bold": 0.3, "lazy": -0.8},   # 0.96: ore to be had, maybe
	"quarry": {"steady": 0.8, "ambitious": 0.6, "lazy": -1.0},   # 1.2: days of hard digging (systems/parties.gd)
}
const TEND := "res://sim/systems/tend.gd"           # 0.92: a healer's trip
const CAMP_BAND := "res://sim/systems/camp_band.gd"  # 0.92: a permanent band's trips (the band stays when the trip ends)
const BAR := 1.0               # the will it takes to say yes
const KEEN := 0.8              # ...and this much more to come and offer unasked
const REGARD_PER := 25.0       # regard for the leader counts as regard / this
const ASK_REST := Clock.DAY    # a no stands this long
const SET_DAYS := 5            # a band gathered and never led out breaks up after this (1.2: 3 -> 5, band_disband_told: bands last longer)
const MUSTER_NEAR := 8         # tiles: members gather this near the leader before setting out
const MUSTER_SCORE := 0.45     # by day: above the wants, below pressing needs
const CALL_REACH := 24         # tiles: who sets out with the leader (Sally.CALL_REACH)
const LEFT_BY := 2              # tiles past a village's bounds the player's caravan has left it (1.7: a step over the border and back is no leaving)
const ARRIVE := {"raid": 12, "trade": 3, "hunt": 4, "forage": 4, "fish": 4, "patrol": 5, "defend": 8, "explore": 4, "tend": 3, "seek": 4, "prospect": 3, "quarry": 4}   # tiles from the target: there
const GATE_NEAR := 2           # tiles from a gate: through it
const HUNT_HOURS := 8          # at the hunting ground (1.2: 4 -> 8, a working day there)
const HUNT_SIGHT := 8          # tiles: game a hunter goes for
const PATROL_HOURS := 3        # at a spot with nobody to fight (1.2: 2 -> 3)
const RAID_HOURS := 4          # raiders given this long
const MOST_DAYS := 6           # out on the map longer than this: over (1.2: 4 -> 6; TripKit.MOST_DAYS)
const STAY_DAYS := 1           # a caravan's stay at a far place
const ROAD_FOOD_DAYS := 2.0    # a carrier keeps this much food for the road
const LOAD_NEAR := 12          # tiles round home a carrier packs from its stores
const FOOD_KEEP_DAYS := 20.0   # food beyond this many days a head at home may go with a caravan
const STAND_IN_NATURE := 2.0   # a stand-in leans on their own nature this much more (Trouble.choose)
const NONE := {}
const NO_LIST := []


# --- reading -----------------------------------------------------------------------------------

static func _home(world):
	return world.entities.get(world.homestead)


## The living trip bands, in id order (from the homestead entity's index: no walk of the world).
static func trips(world) -> Array:
	var out := []
	var h = _home(world)
	if h == null:
		return out
	for id in h.ai.get("trips", NO_LIST):
		var g = world.entities.get(int(id))
		if g != null and g.alive and g.kind == "group" and g.ai.has("trip"):
			out.append(g)
	return out


## 0.93 (playtest: "flags for bands with a destination"): where the bands the player knows the
## errand of are headed: their own (led or followed), and those set out from their home village.
## [{x, y, k, nm, g}], read from each trip's own target; gone when the trip is (nothing kept).
static func flags(world) -> Array:
	var out := []
	var pc = world.pc_entity() if world.entities.has(int(world.pc)) else null
	if pc == null:
		return out
	var Places = Lazy.l("res://sim/systems/places.gd")
	var home := String(Places.home_id(world, pc))
	var mine = Lazy.l(GROUPS).group_of(world, pc)
	for g in trips(world):
		var tr: Dictionary = g.ai.trip
		if String(tr.get("k", "")) == "settle":
			continue   # (1.7: bound for nowhere yet)
		if not tr.has("x") or ((String(tr.get("p", "")) != home or home == "") and mine != g):
			continue
		var at: Vector2i = Lazy.l(WHERE).spot(world, world._defs, place_of(tr), Vector2i(int(tr.x), int(tr.y)))   # 1.6: no nearer than what is known
		out.append({"x": at.x, "y": at.y, "k": String(tr.get("k", "")), "nm": String(tr.get("nm", "")), "g": int(g.id)})
	return out


## 1.6: the village a trip is headed for, "" for one that goes to no village.
static func place_of(tr: Dictionary) -> String:
	return String(tr.get("pl", tr.get("to", ""))) if String(tr.get("k", "")) in ["raid", "trade", "tend", "seek"] and not tr.has("far") else ""


static func _index(world, g, add: bool) -> void:
	var h = _home(world)
	if h == null:
		return
	var l: Array = h.ai.get("trips", []).duplicate()
	if add and not int(g.id) in l:
		l.append(int(g.id))
	elif not add:
		l.erase(int(g.id))
	if l.is_empty():
		h.ai.erase("trips")
	else:
		h.ai["trips"] = l


## 0.92: whether `g` is a camping band (a permanent band carrying a trip): its people stay of it.
static func _camp(defs, g) -> bool:
	return g != null and g.kind == "group" and bool(Lazy.l(GROUPS).kind_of(defs, g).get("camp", false))


static func is_trip(g) -> bool:
	return g != null and g.kind == "group" and g.ai.has("trip")


## The trip band `e` leads or belongs to, or null.
static func band_of(world, e):
	if e == null:
		return null
	var g = Lazy.l(GROUPS).group_of(world, e)
	return g if is_trip(g) else null


static func state(g) -> Dictionary:
	return g.ai.get("trip", NONE) if g != null else NONE


static func leader(world, g):
	return Lazy.l(GROUPS).leader(world, g)


static func leads(world, e) -> bool:
	var g = band_of(world, e)
	return g != null and Lazy.l(GROUPS).leader_id(g) == e.id


static func people(world, g) -> Array:
	return Lazy.l(GROUPS).members(world, g)


## Whether `e` is out with a band now (set out, not yet over): leading it or following.
static func out_with_band(world, e) -> bool:
	var g = band_of(world, e)
	if g == null:
		return false
	var st := String(state(g).get("stage", ""))
	if st == "set" or st == "":
		return false
	if Lazy.l(GROUPS).leader_id(g) == e.id:
		return e.ai.has("sally")
	return e.ai.has("follow") or e.ai.has("abroad") or e.ai.has("raid")


## Words for a trip's kind: "a raid", "a caravan"...
static func kind_words(k: String) -> String:
	return {"raid": "a raid", "trade": "a caravan", "hunt": "a hunt", "forage": "a foraging trip", "fish": "a fishing trip", "patrol": "a patrol", "defend": "a call to arms", "explore": "an exploring trip", "tend": "a healer's round", "seek": "a search for a teacher", "prospect": "a search for ore", "quarry": "a work party", "settle": "a journey to new land"}.get(k, "a trip")


## 1.6 (join_offer_told): the player's own trip and where it goes: "your caravan to Nylvenn", "your hunt (the woods
## nearby)".
static func yours_words(tr: Dictionary) -> String:
	var it := "your " + kind_words(String(tr.get("k", ""))).trim_prefix("an ").trim_prefix("a ")
	var nm := String(tr.get("nm", ""))
	if nm == "" or String(tr.get("k", "")) == "settle":
		return it
	return "%s to %s" % [it, nm] if place_of(tr) != "" and String(tr.get("k", "")) != "seek" else "%s (%s)" % [it, nm]


## 1.2: the hours a gathering trip works its ground: a work party camps a day and a night.
static func stay_hours(k: String) -> int:
	return int(Lazy.l(PARTIES).STAY_HOURS) if k == "quarry" else HUNT_HOURS


## 0.91: whether `k` is a gathering trip (hunt, forage, fish).
static func gathers(k: String) -> bool:
	return GATHERS.has(k)


## 0.91: the first of a gathering trip's processes in season now (else its first): the ground it goes to.
static func _lead_process(world, defs, k: String) -> String:
	var first := ""
	for pid in GATHERS.get(k, NO_LIST):
		if not defs.has("processes", pid):
			continue
		if first == "":
			first = pid
		var seas = defs.get_def("processes", pid).get("requires", NONE).get("season", null)
		if seas == null or Clock.season(world.time, defs.config.calendar) in seas:
			return pid
	return first


# --- where to ------------------------------------------------------------------------------------

## The places a trip of kind `k` set by `e` could go: [{to, nm, x, y, d, n?, days?}], nearest first.
static func targets(world, defs, e, k: String) -> Array:
	var out := []
	if e == null or e.pos == null:
		return out
	var home := Places.home_id(world, e)
	var C = Lazy.l(COMBAT)
	var known: Dictionary = Lazy.l(WHERE).reachable(world, defs, e) if k in ["raid", "trade", "tend"] else NONE   # 1.6: where the player's lot know the way
	match k:
		"raid", "trade":
			for p in world.map.places:
				var pid := String(p.id)
				if not known.has(pid) or pid == home or Places.members(world, pid).is_empty():
					continue
				var store = Places.fullest_store(world, defs, p.area)
				if store == null:
					continue
				var at := Places.beside(world, defs, store, p.area.get_center())
				if at.x < 0:
					continue
				out.append({"to": pid, "nm": Places.label(world, pid), "x": at.x, "y": at.y, "d": C.dist(e.pos, at), "n": Places.members(world, pid).size()})
			if k == "trade":
				var Far = Lazy.l(FAR)
				for fp in world.far.get("places", NO_LIST):
					if int(fp.get("people", 0)) <= 0:
						continue
					var gate: Vector2i = Far.gate_pos(world, defs, String(fp.gate))
					if gate.x < 0:
						continue
					out.append({"to": "far:%d" % int(fp.id), "nm": String(fp.name), "x": gate.x, "y": gate.y, "d": C.dist(e.pos, gate), "days": int(fp.days), "far": int(fp.id)})
		"hunt", "forage", "fish":
			var pid := _lead_process(world, defs, k)
			if pid != "":
				var tag: String = defs.get_def("processes", pid).get("requires", NONE).get("terrain_tag", "forest")
				var near: Vector2i = Lazy.l(AI)._nearest_tag_spot(world, defs, e.pos, tag, pid)
				var names: Array = GROUND_NAMES.get(k, GROUND_NAMES.hunt)
				if near.x >= 0:
					out.append({"to": "woods", "nm": String(names[0]), "x": near.x, "y": near.y, "d": C.dist(e.pos, near)})
				var deep: Vector2i = _deep_woods(world, defs, e, tag, pid, near)
				if deep.x >= 0:
					out.append({"to": "deep", "nm": String(names[1]), "x": deep.x, "y": deep.y, "d": C.dist(e.pos, deep)})
		"tend":
			out = Lazy.l(TEND).targets(world, defs, e).filter(func(t): return known.has(String(t.to)))
		"patrol":
			var Groups = Lazy.l(GROUPS)
			var own = Groups.group_of(world, e)
			for g in Groups.groups(world):
				if not Groups.kind_of(defs, g).get("camp", false) or g.pos == null or Groups.members(world, g).is_empty() or g == own:
					continue
				var at: Vector2i = Places.free_beside(world, Groups.camp_rect(g), e.pos)
				if at.x < 0:
					continue
				out.append({"to": "band:%d" % int(g.id), "nm": String(g.name), "x": at.x, "y": at.y, "d": C.dist(e.pos, at), "n": Groups.members(world, g).size()})
			var Explore = Lazy.l("res://sim/systems/explore.gd")
			for s in Explore.heard_unseen(world, defs):
				var sfp: Array = defs.get_def("structures", s.type).footprint
				var at: Vector2i = Places.free_beside(world, Rect2i(Vector2i(int(s.pos[0]), int(s.pos[1])), Vector2i(int(sfp[0]), int(sfp[1]))), e.pos)   # (1.7: beside it, not inside its walls)
				if at.x >= 0:
					out.append({"to": "site:%d" % int(s.id), "nm": String(defs.get_def("structures", s.type).get("label", "a site")).to_lower(), "x": at.x, "y": at.y, "d": C.dist(e.pos, at), "rumour": 1})
			if e.id == world.pc:
				out.append_array(Lazy.l(EXPLORE_TRIP).tale_rows(world, defs, e))   # 1.7: the false ones too, told apart from nothing
			var ha := Places.home_area(world, e)
			if ha.size != Vector2i.ZERO:
				# (east of it; 1.7: or south, west, or north of it, where that is rock or water: a village by a cliff had no patrol)
				for side in [Vector2i(ha.size.x + 10, ha.size.y / 2), Vector2i(ha.size.x / 2, ha.size.y + 10), Vector2i(-11, ha.size.y / 2), Vector2i(ha.size.x / 2, -11)]:
					var ring: Vector2i = Places.free_beside(world, Rect2i(ha.position + side, Vector2i.ONE), ha.get_center())
					if ring.x >= 0 and world.map.walkable(ring):
						out.append({"to": "home", "nm": "round home", "x": ring.x, "y": ring.y, "d": C.dist(e.pos, ring)})
						break
		"explore":   # 0.92: ruins and sites not picked over, and the lands beyond the gates
			out = Lazy.l(EXPLORE_TRIP).targets(world, defs, e)
		"seek":   # 0.96: a taught skill a row, the village first headed for (systems/seek.gd)
			out = Lazy.l(SEEK).targets(world, defs, e)
		"prospect":   # 0.96: an ore tale a row, its spot (systems/prospect.gd)
			out = Lazy.l(PROSPECT).targets(world, defs, e)
		"quarry":   # 1.2: far stone, known ore, a silver vein (systems/parties.gd)
			out = Lazy.l(PARTIES).targets(world, defs, e)
		"settle":   # 1.7: wherever the leader walks (systems/settlers.gd)
			out = Lazy.l(SETTLERS).targets(world, defs, e)
	out.sort_custom(func(a, b): return int(a.d) < int(b.d) if int(a.d) != int(b.d) else String(a.to) < String(b.to))
	return out


## 0.91: what a gathering trip's two grounds are called (the near one, the far one): keys `to` "woods", "deep".
const GROUND_NAMES := {"hunt": ["the woods nearby", "the deep woods"], "forage": ["the ground nearby", "further afield"], "fish": ["the water nearby", "further waters"]}


## Woods at least 25 tiles from home in the direction away from it: less hunted ground.
static func _deep_woods(world, defs, e, tag: String, pid: String, near: Vector2i) -> Vector2i:
	var ha := Places.home_area(world, e)
	var c: Vector2i = ha.get_center() if ha.size != Vector2i.ZERO else e.pos
	var dir := Vector2(near - c)
	if dir.length() < 1.0:
		dir = Vector2(1, 0)
	var from := c + Vector2i((dir.normalized() * 30.0).round())
	from = Vector2i(clampi(from.x, 0, world.map.width - 1), clampi(from.y, 0, world.map.height - 1))
	var spot: Vector2i = Lazy.l(AI)._nearest_tag_spot(world, defs, from, tag, pid)
	if spot.x < 0 or (near.x >= 0 and Lazy.l(COMBAT).dist(spot, near) < 12):
		return Vector2i(-1, -1)
	return spot


static func target_of(world, defs, e, k: String, to: String) -> Dictionary:
	if k == "seek" and to.begins_with(Lazy.l(SEEK).PLAN_KEY):   # 1.0: a village's project sends for a building's plan (not a listed row)
		return Lazy.l(SEEK).plan_target(world, defs, e, to)
	for t in targets(world, defs, e, k):
		if String(t.to) == to:
			return t
	return NONE


# --- setting it -----------------------------------------------------------------------------------

## Why `e` can't set a trip of kind `k` to `to` ("" if they can).
static func set_refusal(world, defs, e, k: String, to: String) -> String:
	if not k in KINDS:
		return "Set out to do what?"
	if not defs.has("groups", "trip"):
		return "There are no bands here."
	if e == null or not e.alive or e.kind != "person":
		return "Nobody to lead it."
	var g = Lazy.l(GROUPS).group_of(world, e)
	if g != null and _camp(defs, g) and Lazy.l(GROUPS).leader_id(g) == e.id and not g.ai.has("trip"):
		g = null   # 0.92: a permanent band's leader sets its trips from the camp (the band is the trip's band)
	if g != null:
		return ("You already have %s set: call it off first." % kind_words(String(state(g).get("k", "")))) if is_trip(g) and e.id == world.pc \
				else "%s already belongs to %s." % [e.name if e.id != world.pc else "You", g.name]
	if e.ai.has("sally"):
		return "Already out."
	if target_of(world, defs, e, k, to).is_empty():
		return "There's no such place to go."
	return ""


## Command `trip_set {k, to}`: `e` sets what they are going to do, and leads a band of one (themself).
static func set_trip(world, defs, e, k: String, to: String) -> String:
	var why := set_refusal(world, defs, e, k, to)
	if why != "":
		return why
	var t := target_of(world, defs, e, k, to)
	var Groups = Lazy.l(GROUPS)
	var g = Groups.group_of(world, e)
	if not _camp(defs, g):
		g = Groups._new_group(world, defs, "trip", "%s's band" % e.name, null)
		Groups._bind(world, defs, e, g, true)
	var tr := {"k": k, "to": to, "nm": String(t.nm), "x": int(t.x), "y": int(t.y), "set": world.time, "stage": "set", "p": Places.home_id(world, e)}
	if t.has("far"):
		tr["far"] = int(t.far)
	_seek_fields(tr, t)
	Lazy.l(WHERE).told_for(world, defs, e, String(tr.get("pl", to)))   # 1.6
	g.ai["trip"] = tr
	_index(world, g, true)
	world.record("trip_set", [e.id, g.id], {"k": k, "to": to, "nm": String(t.nm), "name": g.name}, e.id == world.pc)
	return ""


## 0.91 (the designer: the band's top row "does nothing when tapped"): while a band gathers, its
## leader may send it somewhere else of the same kind (`trip_where {to}`): the band kept. "" or why not.
static func where_refusal(world, defs, e, to: String) -> String:
	var g = band_of(world, e)
	if g == null or Lazy.l(GROUPS).leader_id(g) != e.id:
		return "You have no band of your own."
	if String(state(g).get("stage", "")) != "set":
		return "Already out."
	if target_of(world, defs, e, String(state(g).get("k", "")), to).is_empty():
		return "There's no such place to go."
	return ""


static func set_where(world, defs, e, to: String) -> String:
	var why := where_refusal(world, defs, e, to)
	if why != "":
		return why
	var tr := state(band_of(world, e))
	var t := target_of(world, defs, e, String(tr.k), to)
	tr["to"] = to
	tr["nm"] = String(t.nm)
	tr["x"] = int(t.x)
	tr["y"] = int(t.y)
	tr.erase("far")
	if t.has("far"):
		tr["far"] = int(t.far)
	_seek_fields(tr, t)
	Lazy.l(WHERE).told_for(world, defs, e, String(tr.get("pl", to)))   # 1.6
	return ""


## 0.96: a seeking trip's target carries the village headed for, its teacher if heard of, and whether.
static func _seek_fields(tr: Dictionary, t: Dictionary) -> void:
	for key in ["pl", "tch", "hd"]:
		tr.erase(key)
	if t.has("pl"):
		tr["pl"] = String(t.pl)
		tr["hd"] = int(t.get("hd", 0))
	if t.has("tch"):
		tr["tch"] = int(t.tch)


## How long a trip may be out: MOST_DAYS, a seeking band Seek.SEEK_DAYS (0.96); 1.2: and a day more
## for each time the player chose to stay on or go on (`ext`, TripEnd).
static func most_days(tr: Dictionary) -> int:
	return (int(Lazy.l(SETTLERS).MOST_DAYS) if String(tr.get("k", "")) == "settle" else Lazy.l(SEEK).SEEK_DAYS if String(tr.get("k", "")) == "seek" else MOST_DAYS) + int(tr.get("ext", 0))


# --- who comes --------------------------------------------------------------------------------------

## What `e` says to joining `leader`'s band: {yes, why (a few words), score}. No draw.
static func answer(world, defs, leader, e) -> Dictionary:
	var g = band_of(world, leader)
	if g == null:
		return {"yes": false, "why": "no band to join", "score": -99.0}
	var tr := state(g)
	var k := String(tr.get("k", ""))
	var hard := _cannot(world, defs, leader, e, g, k)
	if hard != "":
		return {"yes": false, "why": hard, "score": -99.0}
	if k == "settle":
		return Lazy.l(SETTLERS).answer(world, defs, leader, e, g)   # 1.7: leaving home for good
	var Traits = Lazy.l(TRAITS)
	var regard := Social.opinion(world, e.id, leader.id) / REGARD_PER
	var parts := [[regard, "thinks well of you" if regard > 0.0 else "doesn't think much of you"]]
	var nat: Dictionary = NATURE.get(k, NONE)
	for t in nat:
		if Traits.has(defs, e, t):
			var w: float = float(nat[t])
			parts.append([w, _nature_words(t, k, w)])
	var fit := _fit(world, defs, e, k)
	parts.append([fit, _fit_words(k, fit)])
	var ties := 0.0
	if Places.home_id(world, e) != "" and Places.home_id(world, e) == Places.home_id(world, leader):
		ties += 0.8
	if not Social.bonds_between(world, e.id, leader.id, "friend").is_empty():
		ties += 0.8
	if not Social.bonds_between(world, e.id, leader.id, "partner").is_empty():
		ties += 1.2
	if ties > 0.0:
		parts.append([ties, "one of yours"])
	if k == "raid":
		var against := _against(world, defs, e, String(tr.get("to", "")))
		if against != 0.0:
			parts.append([against, "friends there" if against < 0.0 else "has a score to settle"])
	var score := 0.0
	for p in parts:
		score += float(p[0])
	var yes := score >= BAR
	var why := ""
	var best := 0.0
	for p in parts:   # the reason: what weighed most on the side they came down on
		var w: float = float(p[0])
		if (yes and w > best) or (not yes and w < best):
			best = w
			why = String(p[1])
	if why == "":
		why = "glad to" if yes else "not for them"
	return {"yes": yes, "why": why, "score": snappedf(score, 0.001)}


static func _cannot(world, defs, leader, e, g, k: String) -> String:
	if e == null or e == leader or e.kind != "person" or not e.alive:
		return "can't"
	if e.ai.has("undead") or e.ai.has("trader") or e.hostile:
		return "won't"
	if e.id == world.pc:
		return "goes their own way"
	var eg = Lazy.l(GROUPS).group_of(world, e)
	if eg != null:
		return "already in %s" % eg.name if eg.id != g.id else "already with you"
	var years := float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))
	if years < float(defs.config.chronicle.get("come_of_age_years", 18)):
		return "too young"
	if k in FIGHTS and Threat.fighter(world, defs, e) <= 0.0:
		return "too old to fight"
	if e.in_break:
		return "not in their right mind"
	if Lazy.l("res://sim/systems/disease.gd").bedridden(defs, e):
		return "laid up"
	if Lazy.l(SALLY).badly_hurt(e):
		return "badly hurt"
	if e.ai.has("raid") or e.ai.has("follow") or e.ai.has("sally"):
		return "busy"
	if k == "raid" and Places.home_id(world, e) == String(state(g).get("to", "")):
		return "it's their own village"
	return ""


static func _fit(world, defs, e, k: String) -> float:
	match k:
		"raid", "patrol":
			return minf(1.8, Threat.fighter(world, defs, e) * 0.6)
		"trade":
			return minf(1.5, float(e.skills.get("social", 0.0)) / 4.0)
		"hunt":
			return minf(2.0, float(e.skills.get("hunting", 0.0)) / 3.0 + float(e.skills.get("ranged", 0.0)) / 6.0)
		"forage":
			return minf(2.0, float(e.skills.get("foraging", 0.0)) / 3.0)
		"fish":
			return minf(2.0, float(e.skills.get("fishing", 0.0)) / 3.0)
		"explore":   # 0.92: a fighter for what wakes, and someone who knows the land
			return minf(1.5, Threat.fighter(world, defs, e) * 0.3 + float(e.skills.get("foraging", 0.0)) / 6.0 + float(e.skills.get("hunting", 0.0)) / 6.0)
		"tend":
			return minf(2.0, float(e.skills.get("medicine", 0.0)) / 2.0)
		"seek":   # 0.96: they'll gather for the host while the leader learns
			return minf(1.5, float(e.skills.get("foraging", 0.0)) / 4.0 + float(e.skills.get("forestry", 0.0)) / 8.0)
		"prospect":   # 0.96: someone who knows rock and the wilds
			return minf(1.5, float(e.skills.get("mining", 0.0)) / 3.0 + float(e.skills.get("foraging", 0.0)) / 6.0)
		"quarry":   # 1.2: a strong back that knows rock
			return minf(1.5, float(e.skills.get("mining", 0.0)) / 2.0)
	return 0.0


## A raid on a village: friends or kin there weigh against it; a grudge against its people for it.
static func _against(world, defs, e, place: String) -> float:
	var w := 0.0
	var Grudges = Lazy.l("res://sim/systems/grudges.gd")
	for m in Places.members(world, place):
		if not Social.bonds_between(world, e.id, m.id, "friend").is_empty() or not Social.bonds_between(world, e.id, m.id, "partner").is_empty() \
				or not Social.bonds_between(world, e.id, m.id, "parent").is_empty():
			w = minf(w, -2.0)
		elif not Grudges.between(world, e.id, m.id).is_empty():
			w = maxf(w, 1.5) if w >= 0.0 else w
	return w


static func _nature_words(t: String, k: String, w: float) -> String:
	if w < 0.0:
		return {"timid": "too timid for %s" % kind_words(k), "caring": "won't hurt anyone", "lazy": "can't be bothered", "steady": "would rather not"}.get(t, "not their way")
	return {"bold": "bold", "ambitious": "sees a chance in it", "curious": "wants to see the road", "caring": "wants to keep folk safe", "steady": "a steady hand"}.get(t, "keen")


static func _fit_words(k: String, fit: float) -> String:
	if fit <= 0.2:
		return "no use at it"
	return {"raid": "a fighter", "patrol": "a fighter", "trade": "good at a bargain", "hunt": "a hunter", "forage": "a forager", "fish": "good with a line", "explore": "at home in the wilds", "seek": "a willing worker", "prospect": "knows rock", "quarry": "a strong back"}.get(k, "good at it")


## Why `leader` can't ask `e` now ("" if they can).
static func ask_refusal(world, defs, leader, e) -> String:
	var g = band_of(world, leader)
	if g == null or Lazy.l(GROUPS).leader_id(g) != leader.id:
		return "Set what you're going to do first (Talk → Band)."
	if String(state(g).get("stage", "")) != "set":
		return "Already out."
	if _camp(defs, g):
		return "Ask them to join the band itself (Talk → Join my band?)."
	if e == null or e.pos == null or leader.pos == null or Lazy.l(COMBAT).dist(e.pos, leader.pos) > 1:
		return "Walk over first."
	if band_of(world, e) == g:
		return "%s is with you." % e.name
	var a: Dictionary = e.ai.get("asked_join", NONE)
	if int(a.get("g", -1)) == int(g.id) and world.time - int(a.get("t", 0)) < ASK_REST:
		return "%s said no today." % e.name
	return ""


## Command `ask_join {of}`: `leader` asks `e`. Records `trip_asked` {k, yes, why}. "" or why it couldn't be asked.
static func ask(world, defs, leader, e) -> String:
	var why := ask_refusal(world, defs, leader, e)
	if why != "":
		return why
	var g = band_of(world, leader)
	var ans := answer(world, defs, leader, e)
	world.record("trip_asked", [leader.id, e.id], {"k": String(state(g).k), "yes": 1 if bool(ans.yes) else 0, "why": String(ans.why)}, false)
	if bool(ans.yes):
		add_member(world, defs, g, e)
	else:
		e.ai["asked_join"] = {"g": int(g.id), "t": world.time}
	return ""


static func add_member(world, defs, g, e) -> void:
	var Groups = Lazy.l(GROUPS)
	Groups._bind(world, defs, e, g, false)
	e.ai.erase("asked_join")
	e.ai.erase("wandering")
	e.ai["next_think"] = 0
	world.record("joined_group", [e.id, g.id], {"name": g.name, "trip": 1}, Groups.leader_id(g) == world.pc)


## Offers' `join`: someone keen, about the player while the player's band gathers, offers to come.
static func volunteer_offer(world, defs, e) -> Dictionary:
	var pc = world.pc_entity()
	var g = band_of(world, pc)
	if g == null or Lazy.l(GROUPS).leader_id(g) != pc.id or String(state(g).get("stage", "")) != "set":
		return NONE
	if int(e.ai.get("join_offered", -1)) == int(g.id):
		return NONE
	var ans := answer(world, defs, pc, e)
	if not bool(ans.yes) or float(ans.score) < BAR + KEEN:
		return NONE
	return {"what": "join", "g": int(g.id), "why": String(ans.why)}


## Offers.answer for a `join`.
static func offer_answered(world, defs, e, o: Dictionary, accept: bool) -> void:
	e.ai["join_offered"] = int(o.get("g", -1))
	var g = world.entities.get(int(o.get("g", -1)))
	if accept and is_trip(g) and g.alive and String(state(g).get("stage", "")) == "set" and band_of(world, e) == null:
		add_member(world, defs, g, e)


## Command `trip_drop {of}`: the leader lets someone go before setting out.
static func drop(world, defs, leader, e) -> String:
	var g = band_of(world, leader)
	if g == null or Lazy.l(GROUPS).leader_id(g) != leader.id or e == null or band_of(world, e) != g or e == leader:
		return "They aren't with you."
	if String(state(g).get("stage", "")) != "set":
		return "Not once you're out."
	if _camp(defs, g):
		return "%s is of the band: the trip takes whoever is about the camp." % e.name
	Lazy.l(GROUPS)._unbind(world, e, g)
	world.record("trip_left", [e.id, g.id], {"name": g.name, "why": "let go", "by": leader.id}, leader.id == world.pc)
	return ""


# --- gathering, before setting out ---------------------------------------------------------------

## AI.choose: a member of a band still gathering, by day, far from the leader: go to them.
static func muster_option(world, defs, e) -> Dictionary:
	var g = band_of(world, e)
	if g == null or String(state(g).get("stage", "")) != "set" or e.in_break or _camp(defs, g):
		return NONE   # (0.92: a permanent band's trips have no muster: whoever is about the camp goes)
	var l = leader(world, g)
	if l == null or l == e or not l.alive or l.pos == null or e.pos == null:
		return NONE
	if Clock.daylight(world.time, defs.config.calendar) <= 0.0:
		return NONE
	if Lazy.l(COMBAT).dist(e.pos, l.pos) <= MUSTER_NEAR:
		return NONE
	return {"name": "muster", "score": MUSTER_SCORE}


static func act_muster(world, defs, e) -> void:
	var g = band_of(world, e)
	var l = leader(world, g) if g != null else null
	if l == null or l.pos == null:
		return
	if not Lazy.l("res://sim/systems/march.gd").walk(world, defs, e, l):   # 0.80: to their own place about the leader (systems/march.gd)
		var to: Vector2i = Places.free_beside(world, Rect2i(l.pos, Vector2i.ONE), e.pos)
		Lazy.l(AI)._walk(world, defs, e, to if to.x >= 0 else l.pos)
	e.ai["next_think"] = world.time + 10 * 60


# --- setting out ------------------------------------------------------------------------------------

## Why `e` won't set out with `leader` now ("" if they will): for the card.
static func why_not(world, defs, e, leader) -> String:
	if e == null or not e.alive:
		return "gone"
	if e.in_break:
		return "not in their right mind"
	if Lazy.l("res://sim/systems/disease.gd").bedridden(defs, e):
		return "laid up"
	if Lazy.l(SALLY).badly_hurt(e):
		return "badly hurt"
	if not e.combat.is_empty():
		return "in a fight"
	if leader.tier == 1:
		if e.tier != 1 or e.pos == null or leader.pos == null or Lazy.l(COMBAT).dist(e.pos, leader.pos) > CALL_REACH:
			return "too far off"
	elif e.tier == 1 or e.pos == null or leader.pos == null or Lazy.l(COMBAT).dist(e.pos, leader.pos) > CALL_REACH:
		return "too far off"
	if e.ai.has("raid") or e.ai.has("follow"):
		return "busy"
	return ""


## The members who would set out with `leader` now, in id order (the leader left out).
static func who_comes(world, defs, leader) -> Array:
	var g = band_of(world, leader)
	var out := []
	if g == null:
		return out
	for m in people(world, g):
		if m != leader and why_not(world, defs, m, leader) == "":
			out.append(m)
	out.sort_custom(func(a, b): return a.id < b.id)
	return out


## Members who wouldn't, each [person, why].
static func who_stays(world, defs, leader) -> Array:
	var g = band_of(world, leader)
	var out := []
	if g == null:
		return out
	for m in people(world, g):
		if m != leader:
			var why := why_not(world, defs, m, leader)
			if why != "":
				out.append([m, why])
	return out


## Whether setting out leaves a village without its head: `leader` heads their home.
static func heads_home(world, defs, leader) -> bool:
	var home := Places.home_id(world, leader)
	if home == "" or Places.is_group_home(home) or not world.place_ids.has(home):
		return false
	var Trouble = Lazy.l(TROUBLE)
	var pe = Trouble.place_entity(world, home)
	if pe == null:
		return false
	return int(pe.ai.get("head", -1)) == leader.id or Trouble.decider(world, defs, home) == leader


## How steady someone is to be left in charge: the steady by nature, then Willpower, then years at home.
static func steadiness(world, defs, e) -> float:
	var Traits = Lazy.l(TRAITS)
	var s := float(e.attributes.get("willpower", 10)) * 0.3
	if Traits.has(defs, e, "steady"):
		s += 3.0
	if Traits.has(defs, e, "lazy"):
		s -= 1.0
	var home := Places.home_id(world, e)
	s += Lazy.l(TROUBLE).years_at(world, defs, e, home) / 10.0 if home != "" else 0.0
	return snappedf(s, 0.001)


## Whom `leader` could leave in charge (their household, grown, not going): steadiest first.
static func stand_in_choices(world, defs, leader, going: Array = []) -> Array:
	var home := Places.home_id(world, leader)
	var out := []
	if home == "" or Places.is_group_home(home):
		return out
	for m in Places.members(world, home):
		if m == leader or m in going or not m.alive or m.ai.has("undead") or m.ai.has("trader") or m.id == world.pc:
			continue
		if not Lazy.l(TROUBLE)._grown(world, defs, m):
			continue
		out.append(m)
	out.sort_custom(func(a, b):
		var sa := steadiness(world, defs, a)
		var sb := steadiness(world, defs, b)
		return sa > sb if sa != sb else a.id < b.id)
	return out


## Why `leader` can't set out now ("" if they can).
static func out_refusal(world, defs, leader) -> String:
	var g = band_of(world, leader)
	if g == null or Lazy.l(GROUPS).leader_id(g) != leader.id:
		return "Set what you're going to do first."
	if String(state(g).get("stage", "")) != "set":
		return "Already out."
	if leader.ai.has("sally"):
		return "Already out."
	if leader.pos == null:
		return "Nowhere to set out from."
	if not leader.combat.is_empty():
		return "Not in the middle of a fight."
	if leader.action != null and leader.action.type == "sleep":
		return "Asleep."
	return ""   # (0.83.1: the player may take a caravan beyond the gate alone: as far as the gate, `_through_the_gate`)


## Command `set_out {stand_in?}`: the leader and whoever comes set out. A head with a band leaves a
## stand-in (`stand_in` an id among `stand_in_choices`, else the steadiest).
static func set_out(world, defs, leader, stand_in := -1) -> String:
	var why := out_refusal(world, defs, leader)
	if why != "":
		return why
	var g = band_of(world, leader)
	var tr := state(g)
	var fs := who_comes(world, defs, leader)
	var Groups = Lazy.l(GROUPS)
	for r in who_stays(world, defs, leader):   # who can't come now isn't of the band
		if _camp(defs, g):
			continue   # (0.92: of a permanent band, they stay at the camp)
		Groups._unbind(world, r[0], g)
		world.record("trip_left", [r[0].id, g.id], {"name": g.name, "why": String(r[1]), "by": leader.id}, leader.id == world.pc)
	var k := String(tr.k)
	var at := Vector2i(int(tr.x), int(tr.y))
	if k in ["raid", "trade"] and not tr.has("far"):   # the stores as they stand now
		var t := target_of(world, defs, leader, k, String(tr.to))
		if not t.is_empty():
			at = Vector2i(int(t.x), int(t.y))
	tr["x"] = at.x
	tr["y"] = at.y
	var target := {"k": "trip", "tk": k, "g": int(g.id), "x": at.x, "y": at.y, "nm": String(tr.nm), "p": String(tr.get("p", ""))}
	var err: String = Lazy.l(SALLY).start(world, defs, leader, target, fs)
	if err != "":
		return err
	tr["stage"] = "out"
	tr["out"] = world.time
	tr["n"] = fs.size()
	if Lazy.l(CROSSINGS).is_bridge(String(tr.to)):
		Lazy.l(CROSSINGS).ready_trip(world, defs, tr, [leader] + fs)   # 1.5: what kind of bridge, and what of
	Lazy.l(TRIP_KIT).pack(world, defs, tr, [leader] + fs)   # 0.92: each draws kit from home for what the trip is
	if k == "trade":
		for m in [leader] + fs:
			if m.id != world.pc and not guards(m):
				load_goods(world, defs, m)
	var si = leave_stand_in(world, defs, leader, g, fs, stand_in)
	var who: Array = [leader.id]
	who.append_array(fs.map(func(f): return int(f.id)))
	world.record("trip_out", who, {"k": k, "nm": String(tr.nm), "n": fs.size(), "to": String(tr.to), "si": si.id if si != null else -1,
			"place": String(tr.get("p", ""))}, leader.id == world.pc)
	return ""


# --- the stand-in -------------------------------------------------------------------------------------

## A head setting out with followers leaves someone of their household in charge (`stand_in` an id
## among `stand_in_choices`, else the steadiest); the stand-in, or null. (0.69: a band sent to defend
## a pact partner, defend.gd, leaves one the same way.)
static func leave_stand_in(world, defs, leader, g, fs: Array, stand_in := -1):
	if (fs.is_empty() and not long_away(g)) or not heads_home(world, defs, leader):
		return null
	var si = null
	var choices := stand_in_choices(world, defs, leader, fs)
	for c in choices:
		if c.id == stand_in:
			si = c
	if si == null and not choices.is_empty():
		si = choices[0]
	if si != null:
		var home := Places.home_id(world, leader)
		var pe = Lazy.l(TROUBLE).place_entity(world, home)
		pe.ai["stand_in"] = {"id": si.id, "by": leader.id, "g": int(g.id), "t": world.time}
		state(g)["si"] = si.id
		world.record("stand_in", [si.id, leader.id], {"place": home, "g": int(g.id)}, leader.id == world.pc)
	return si


## 0.96: a trip long enough away that a head leaves someone in charge even going alone (a search for
## a teacher: up to Seek.SEEK_DAYS; the designer: "leave Mabel in charge").
static func long_away(g) -> bool:
	return String(state(g).get("k", "")) in ["seek", "settle"]


## The stand-in deciding for a place now (Trouble.decider), or null: alive, of the place, and the
## one who left them still out with the band.
static func stand_in_of(world, pe):
	var si: Dictionary = pe.ai.get("stand_in", NONE)
	if si.is_empty():
		return null
	var s = world.entities.get(int(si.get("id", -1)))
	var by = world.entities.get(int(si.get("by", -1)))
	var g = world.entities.get(int(si.get("g", -1)))
	var place := ""
	for pid in world.place_ids:
		if int(world.place_ids[pid]) == int(pe.id):
			place = String(pid)
	if s == null or not s.alive or Places.home_id(world, s) != place or by == null or not by.alive or not is_trip(g) or not g.alive \
			or not out_with_band(world, by):
		return null
	return s


## Whether `who` stands in for `place`'s head now.
static func stands_in(world, place: String, who) -> bool:
	if who == null:
		return false
	var pe = Lazy.l(TROUBLE).place_entity(world, place)
	return pe != null and pe.ai.has("stand_in") and stand_in_of(world, pe) == who


# --- on the way and there ----------------------------------------------------------------------------

## Sally.check for a trip: arrived, the doing there, the end. True while it goes on.
static func check(world, defs, leader) -> bool:
	var s: Dictionary = leader.ai.get("sally", NONE)
	var g = world.entities.get(int(s.get("g", -1)))
	if not is_trip(g) or not g.alive:
		Lazy.l(SALLY).end(world, defs, leader, "gone")
		return false
	var tr := state(g)
	if String(tr.get("map", "")) != "" and String(tr.map) != String(world.cell):
		return true   # 0.79: the band crossed onto another map with its leader (Atlas.depart): its errand waits on its own map; here it goes with them
	if leader.tier != 1 or leader.pos == null:
		return true   # (off the screen: the hour's turn, `hour_away`)
	var C = Lazy.l(COMBAT)
	match String(tr.get("stage", "")):
		"out":
			if world.time - int(tr.get("out", world.time)) > most_days(tr) * Clock.DAY and not tr.has(Lazy.l(TRIP_END).KEY):
				finish(world, defs, g, "long", {"sk": String(tr.to)} if String(tr.k) == "seek" else {})
				return false
			var at := Vector2i(int(tr.x), int(tr.y))
			var k := String(tr.k)
			if k == "settle":
				return true   # 1.7: there when the leader says so (Settlers.found)
			var near: int = GATE_NEAR if tr.has("far") else int(ARRIVE.get(k, 3))
			if k == "patrol" and String(tr.to).begins_with("band:"):
				var b = _band_near(world, g, leader.pos)
				if b != null and C.dist(b.pos, leader.pos) <= int(ARRIVE.patrol):
					arrive(world, defs, g, leader)
					return leader.ai.has("sally")
			if C.dist(leader.pos, at) <= near or at_market(world, leader, tr):
				arrive(world, defs, g, leader)
				return leader.ai.has("sally")
		"there":
			return _there(world, defs, g, leader)
		"home":   # 1.7 (caravan_waits_for_you)
			if Places.area(world, String(tr.get("p", ""))).has_point(leader.pos) or _following(world, leader).is_empty() \
					or world.time - int(tr.get("out", world.time)) > most_days(tr) * Clock.DAY:
				_homed(world, defs, g)
				return false
	return true


## 1.6 (caravan_ends_there; the designer: "I did actually do a caravan but assumed it would auto-close after I got to
## my destination and sold stuff"): the player's caravan is there once they are in the village, by its stores or not.
static func at_market(world, leader, tr: Dictionary) -> bool:
	return leader.id == world.pc and String(tr.k) == "trade" and not tr.has("far") and leader.pos != null \
			and Places.area(world, String(tr.to)).has_point(leader.pos)


## ...and one never told to set out, its leader walked there all the same: whoever is with them has set out, and it
## goes on as any; alone, it is over (whoever said they'd come and stayed at home is let go).
static func _walked_there(world, defs, g, l) -> void:
	if not at_market(world, l, state(g)) or not l.combat.is_empty() or _camp(defs, g):
		return
	if who_comes(world, defs, l).is_empty():
		arrive(world, defs, g, l)
	else:
		set_out(world, defs, l)


## The band's people of the band patrolled against nearest `from`, or null.
static func _band_near(world, g, from: Vector2i):
	var tr := state(g)
	var bid := int(String(tr.to).trim_prefix("band:")) if String(tr.to).begins_with("band:") else -1
	var band = world.entities.get(bid)
	if band == null or not band.alive:
		return null
	var best = null
	var bd := 1 << 30
	for m in Lazy.l(GROUPS).members(world, band):
		if m.pos != null and m.tier == 1 and m.alive:
			var d: int = Lazy.l(COMBAT).dist(m.pos, from)
			if d < bd:
				bd = d
				best = m
	return best


## The band is there (in the bubble): each trip's doing begins.
static func arrive(world, defs, g, leader) -> void:
	var tr := state(g)
	var k := String(tr.k)
	tr["stage"] = "there"
	tr["at"] = world.time
	var fs := _following(world, leader)
	Lazy.l(WHERE).been(world, [leader] + fs, String(tr.get("pl", tr.to)))   # 1.6: they know the way from now on
	Lazy.l("res://sim/systems/maps.gd").been(world, [leader] + fs, Vector2i(int(tr.x), int(tr.y)))   # 1.7: and have seen the ground
	match k:
		"raid":
			var place := String(tr.to)
			var store = Places.fullest_store(world, defs, Places.area(world, place))
			if store == null:
				finish(world, defs, g, "nothing_there")
				return
			var raiders := []
			var bold: bool = fs.size() + 1 >= Lazy.l(GROUPS).BOLD_AT
			for f in fs:
				_let_go(world, f)
				Lazy.l(RAIDS).start(world, defs, f, {"place": place, "store": store}, bold)
				if f.ai.has("raid"):
					f.ai.raid["trip"] = int(g.id)
					raiders.append(int(f.id))
			if leader.id != world.pc:
				Lazy.l(RAIDS).start(world, defs, leader, {"place": place, "store": store}, bold)
				if leader.ai.has("raid"):
					leader.ai.raid["trip"] = int(g.id)
					raiders.append(int(leader.id))
			tr["raiders"] = raiders
			world.record("trip_there", [leader.id] + raiders.filter(func(id): return id != leader.id), {"k": k, "nm": String(tr.nm), "n": raiders.size()}, leader.id == world.pc)
		"trade":
			if tr.has("far"):
				_through_the_gate(world, defs, g, leader, fs)
				return
			if leader.id == world.pc and not fs.is_empty():   # 1.7 (caravan_waits_for_you): the carriers deal as the player leaves (`_there`)
				world.record("trip_there", [leader.id] + fs.map(func(f): return int(f.id)), {"k": k, "nm": String(tr.nm), "n": fs.size()}, true)
				return
			var sold := {}
			var bought := {}
			for m in [leader] + fs:
				if m.id == world.pc or guards(m):
					continue   # (the player's own trading is theirs: Talk → Trade)
				var res := deal(world, defs, m, String(tr.to))
				_add_to(sold, res.get("sold", NONE))
				_add_to(bought, res.get("bought", NONE))
			# 1.3.2 (caravan_alone; the designer, walking in alone: "sold nothing, bought nothing... goods traded. All
			# I've done is walked in"): only carriers deal here; the player's own trading is Talk → Trade
			if fs.is_empty() and leader.id == world.pc:
				finish(world, defs, g, "arrived")
				return
			if sold.is_empty() and bought.is_empty():
				finish(world, defs, g, "no_deal")
				return
			world.record("caravan_dealt", [leader.id] + fs.map(func(f): return int(f.id)), {"place": String(tr.to), "nm": String(tr.nm), "sold": sold, "bought": bought},
					leader.id == world.pc)
			finish(world, defs, g, "traded", {"sold": sold, "bought": bought})
		"hunt", "forage", "fish", "tend", "quarry":
			if Lazy.l(CROSSINGS).is_bridge(String(tr.to)):   # 1.5: laid as they reach it
				if Lazy.l(CROSSINGS).lay(world, defs, tr, [leader] + fs) != "" and not Lazy.l(CROSSINGS).done(world, defs, Lazy.l(CROSSINGS).at_of(String(tr.to))):
					finish(world, defs, g, "unbridged")
					return
			world.record("trip_there", [leader.id] + fs.map(func(f): return int(f.id)), {"k": k, "nm": String(tr.nm), "n": fs.size()}, leader.id == world.pc)
		"explore":   # 0.92: a ruin searched (systems/explore_trip.gd), or on through the gate to scout the land beyond
			if tr.has("far"):
				_through_the_gate(world, defs, g, leader, fs)
				return
			Lazy.l(EXPLORE_TRIP).arrive(world, defs, g, leader, fs)
		"defend":   # 0.69: there to stand with them (defend.gd: they count from now)
			Lazy.l(DEFEND).arrived(world, defs, g)
		"seek":   # 0.96: a teacher here, the band stays; none, the village asked and on they go (systems/seek.gd)
			Lazy.l(SEEK).arrive(world, defs, g, leader)
		"prospect":   # 0.96: the tale's spot looked over, found or not (systems/prospect.gd)
			Lazy.l(PROSPECT).look(world, defs, g, leader)
		"patrol":
			var to := String(tr.to)
			if to.begins_with("site:"):
				Lazy.l("res://sim/systems/explore.gd").reveal(world, defs, Vector2i(int(tr.x), int(tr.y)), 14)
				finish(world, defs, g, "explored")
				return
			if to.begins_with("tale:"):
				Lazy.l(EXPLORE_TRIP).nothing(world, defs, g, leader)
				return
			world.record("trip_there", [leader.id] + fs.map(func(f): return int(f.id)), {"k": k, "nm": String(tr.nm), "n": fs.size()}, leader.id == world.pc)


## 1.7 (caravan_waits_for_you): hired to guard the band (Escort), not one of its carriers: they load and deal nothing.
static func guards(m) -> bool:
	return String(m.ai.get("escort", NONE).get("stage", "")) == "trip"


## 1.7 (caravan_waits_for_you; the designer, at the border: "Before I had a chance to trade anything, I got a notification
## that we sold nothing, and bought a bunch of stuff"): the player's caravan at its village. The player trades as they like;
## their carriers deal as the player leaves, and the trading is done. True while they are still there.
static func _trading(world, defs, g, leader) -> bool:
	var tr := state(g)
	if leader.id != world.pc or not leader.combat.is_empty() or leader.pos == null \
			or Places.area(world, String(tr.to)).grow(LEFT_BY).has_point(leader.pos):
		return true
	var sold := {}
	var bought := {}
	var fs := _following(world, leader)
	for m in fs:
		if m.id != world.pc and not guards(m):
			var res := deal(world, defs, m, String(tr.to))
			_add_to(sold, res.get("sold", NONE))
			_add_to(bought, res.get("bought", NONE))
	if not sold.is_empty() or not bought.is_empty():
		world.record("caravan_dealt", [leader.id] + fs.map(func(f): return int(f.id)), {"place": String(tr.to), "nm": String(tr.nm), "sold": sold, "bought": bought}, true)
	var any: bool = not sold.is_empty() or not bought.is_empty() or _pc_traded(world, int(tr.get("at", world.time)))
	finish(world, defs, g, "traded" if any else "no_deal", {"sold": sold, "bought": bought} if any else {})
	return false


## Whether the player has traded, or left goods to sell, since `since`.
static func _pc_traded(world, since: int) -> bool:
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if int(ev.t) < since:
			break
		if String(ev.kind) in ["traded", "left_to_sell"] and world.pc in ev.who:
			return true
	return false


## 1.7: the player's caravan turned for home together (TripEnd, "home"): the band, and its guards, keep with the player until
## they are in the village, and only then is it over, with what it had when the trading was done.
static func head_home(world, defs, g, outcome: String, data: Dictionary) -> bool:
	var tr := state(g)
	var l = leader(world, g)
	var home := Places.area(world, String(tr.get("p", "")))
	if String(tr.get("k", "")) != "trade" or l == null or l.id != world.pc or not l.ai.has("sally") or l.pos == null \
			or home.size == Vector2i.ZERO or home.has_point(l.pos) or _following(world, l).is_empty():
		return false
	tr["stage"] = "home"
	tr["done"] = {"o": outcome, "d": data.duplicate(true)}
	tr["x"] = home.get_center().x
	tr["y"] = home.get_center().y
	l.ai.sally["x"] = int(tr.x)
	l.ai.sally["y"] = int(tr.y)
	return true


## It is over, as it stood when they turned for home.
static func _homed(world, defs, g, more := {}) -> void:
	var tr := state(g)
	var done: Dictionary = tr.get("done", NONE)
	tr[Lazy.l(TRIP_END).GO] = 1
	finish(world, defs, g, String(done.get("o", "away")), (done.get("d", NONE) as Dictionary).merged(more))


static func _add_to(into: Dictionary, d: Dictionary) -> void:
	for item in d:
		into[item] = int(into.get(item, 0)) + int(d[item])


## Those following `leader` now (ai.follow on them), in id order.
static func _following(world, leader) -> Array:
	var s: Dictionary = leader.ai.get("sally", NONE)
	var out := []
	for id in s.get("f", NO_LIST):
		var f = world.entities.get(int(id))
		if f != null and f.alive and f.ai.has("follow") and int(f.ai.follow.get("l", -1)) == leader.id:
			out.append(f)
	return out


## Off the follow: on their own errand for the band (a raid), still of it.
static func _let_go(world, f) -> void:
	f.ai.erase("follow")
	f.ai.erase("homeward")
	f.ai["next_think"] = 0


## The doing there, a minute at a time. True while it goes on.
static func _there(world, defs, g, leader) -> bool:
	var tr := state(g)
	if tr.has(Lazy.l(TRIP_END).KEY):
		return true   # 1.2: done, waiting on the player's word (systems/trip_end.gd): nothing more to work out
	var since: int = world.time - int(tr.get("at", world.time))
	match String(tr.k):
		"trade":
			return _trading(world, defs, g, leader)
		"raid":
			var going := false
			for id in tr.get("raiders", NO_LIST):
				var r = world.entities.get(int(id))
				if r != null and r.alive and r.ai.has("raid") and String(r.ai.raid.get("stage", "")) == "going":
					going = true
			var C = Lazy.l(COMBAT)
			var left_alone: bool = tr.get("raiders", NO_LIST).is_empty() and leader.pos != null \
					and C.dist(leader.pos, Vector2i(int(tr.x), int(tr.y))) > int(ARRIVE.raid) + 8
			if (not going and not tr.get("raiders", NO_LIST).is_empty()) or left_alone or since > RAID_HOURS * Clock.HOUR:
				_raid_done(world, defs, g, leader)
				return false
		"hunt", "forage", "fish", "quarry":
			if Lazy.l(CROSSINGS).is_bridge(String(tr.to)):   # 1.5 (cart_bridges)
				var stands: bool = Lazy.l(CROSSINGS).done(world, defs, Lazy.l(CROSSINGS).at_of(String(tr.to)))
				if stands or since >= int(Lazy.l(CROSSINGS).STAY_HOURS) * Clock.HOUR:
					finish(world, defs, g, "bridged" if stands else "unbridged")
					return false
				if world.time - int(tr.get("lk", tr.at)) >= Clock.HOUR:
					tr["lk"] = world.time
					if Lazy.l(CROSSINGS).stuck(world, defs, [leader] + _following(world, leader), tr):   # (nothing more to be had for it: home, and back another day)
						finish(world, defs, g, "unbridged")
						return false
				return true
			if since >= stay_hours(String(tr.k)) * Clock.HOUR:
				finish(world, defs, g, "hunted", {"got": _hunted(world, g, int(tr.at))})
				return false
		"explore":   # 0.92
			return Lazy.l(EXPLORE_TRIP).there(world, defs, g, leader, since)
		"tend":   # 0.92: the band's healers see to the village's sick (systems/tend.gd)
			return Lazy.l(TEND).there(world, defs, g, leader)
		"seek":   # 0.96: the leader learns, the band works for the village (systems/seek.gd)
			return Lazy.l(SEEK).there(world, defs, g, leader)
		"defend":   # 0.69: they wait by the stores and fight when the band strikes; over when the call is
			if not Lazy.l(DEFEND).wanted(world, g):
				finish(world, defs, g, Lazy.l(DEFEND).outcome(world, g))
				return false
			if leader.id != world.pc and leader.combat.is_empty() and leader.pos != null and Lazy.l(DEFEND).commander_of(world, leader) == null:   # (0.80: under Follow me, the one they follow's fights)
				var foe = Lazy.l(DEFEND).foe_near(world, defs, g, leader.pos)
				if foe != null:
					Lazy.l(COMBAT).engage(world, defs, leader, foe)
		"patrol":
			var s: Dictionary = leader.ai.get("sally", NONE)
			var b = _band_near(world, g, leader.pos)
			if String(tr.to).begins_with("band:") and leader.id != world.pc and b != null and leader.combat.is_empty() \
					and Lazy.l(COMBAT).dist(b.pos, leader.pos) <= int(ARRIVE.patrol):
				Lazy.l(COMBAT).engage(world, defs, leader, b)
			if int(s.get("fought", 0)) == 1:
				var any: bool = not leader.combat.is_empty() or _following(world, leader).any(func(f): return not f.combat.is_empty())
				if any:
					s.erase("quiet")
				elif not s.has("quiet"):
					s["quiet"] = world.time
				elif world.time - int(s.quiet) >= Lazy.l(SALLY).QUIET_SECONDS:
					_patrol_done(world, defs, g, leader)
					return false
				if String(tr.to).begins_with("band:"):
					var band = world.entities.get(int(String(tr.to).trim_prefix("band:")))
					if band == null or not band.alive or Lazy.l(GROUPS).members(world, band).is_empty():
						_patrol_done(world, defs, g, leader)
						return false
			elif since >= PATROL_HOURS * Clock.HOUR:
				finish(world, defs, g, "quiet")
				return false
	return true


## What a band of the map's storyteller is, for the patrol's outcome ({} if not one).
static func _story_on(world, band) -> Dictionary:
	if band == null or not band.ai.has("story"):
		return NONE
	return Lazy.l(STORY)._on(world, String(band.ai.get("story_place", "")), int(band.ai.story))


static func _patrol_done(world, defs, g, leader) -> void:
	var tr := state(g)
	var band = world.entities.get(int(String(tr.to).trim_prefix("band:"))) if String(tr.to).begins_with("band:") else null
	var on := _story_on(world, band)
	var Sally = Lazy.l(SALLY)
	var outcome := "held"
	var dead := 0
	if not on.is_empty():
		var broke: String = Sally.band_broken(world, on, int(tr.get("out", 0)))
		if broke != "":
			outcome = broke
		if broke in ["beaten", "scattered"]:
			Lazy.l(STORY).broken_by_day(world, defs, String(on.get("place", "")), on, broke)
		dead = Sally._band_dead(world, on)
	elif band != null:
		var alive: int = Lazy.l(GROUPS).members(world, band).size()
		dead = _deaths_of_band(world, int(band.id), int(tr.get("out", 0)))
		outcome = "beaten" if alive == 0 else ("bloodied" if dead > 0 else "held")
	finish(world, defs, g, outcome, {"dead": dead})


static func _deaths_of_band(world, band_id: int, since: int) -> int:
	var n := 0
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if int(ev.t) < since:
			break
		if String(ev.kind) == "died" and String(ev.data.get("band", "")) != "":
			var g = world.entities.get(band_id)
			if g != null and String(ev.data.band) == String(g.name):
				n += 1
	return n


## What the hunt brought in since `since`: {item: qty} from the band's hunting rounds and kills
## (0.91: a foraging or fishing trip's rounds the same way).
static func _hunted(world, g, since: int) -> Dictionary:
	var pids: Array = GATHERS.get(String(state(g).get("k", "hunt")), GATHERS.hunt)
	var ids := {}
	for m in people(world, g):
		ids[int(m.id)] = true
	var lead = leader(world, g)
	if lead != null:
		ids[int(lead.id)] = true
	var got := {}
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if int(ev.t) < since:
			break
		if ev.who.is_empty() or not ids.has(int(ev.who[0])):
			continue
		if String(ev.kind) == "made" and String(ev.data.get("process", "")) in pids:
			_add_to(got, ev.data.get("made", NONE))
		elif String(ev.kind) == "killed" and String(ev.data.get("animal", "")) != "":
			got["kill:" + String(ev.data.animal)] = int(got.get("kill:" + String(ev.data.animal), 0)) + 1
	return got


## A raid in the bubble is over: what was taken, and what comes of it for whoever led it.
static func _raid_done(world, defs, g, leader) -> void:
	var tr := state(g)
	var ids := {}
	for id in tr.get("raiders", NO_LIST):
		ids[int(id)] = true
	var taken := {}
	var own := {}
	for i in range(world.events.size() - 1, -1, -1):
		var ev: Dictionary = world.events[i]
		if int(ev.t) < int(tr.get("at", 0)):
			break
		if String(ev.kind) == "raided" and not ev.who.is_empty() and ids.has(int(ev.who[0])) and String(ev.data.get("from", "")) == String(tr.to):
			_add_to(taken, ev.data.get("taken", NONE))
		elif String(ev.kind) == "theft" and not ev.who.is_empty() and int(ev.who[0]) == leader.id and String(ev.data.get("place", "")) == String(tr.to):
			_add_to(own, ev.data.get("items", NONE))   # (the leader's own hand in the stores: Theft has answered for it already)
	_led_raid(world, defs, g, leader, taken)
	var all := taken.duplicate()
	_add_to(all, own)
	finish(world, defs, g, "raided" if not all.is_empty() else "beaten_off", {"taken": all})


## The leader of a raid answers for it as a raider does (Raids._robbed's resentment, halved for
## not being at the store themselves when they weren't; the place's head holds it against them,
## Grudges' `robbed`), and it is to their name (event `raided` {led}: Repute's `thief`).
static func _led_raid(world, defs, g, leader, taken: Dictionary) -> void:
	if taken.is_empty() or leader == null:
		return
	var tr := state(g)
	var place := String(tr.to)
	if not leader.ai.has("raid"):
		world.record("raided", [leader.id], {"place": Places.home_id(world, leader), "from": place, "taken": taken, "led": 1,
				"n": tr.get("raiders", NO_LIST).size()}, true)
		for o in ([] if Lazy.l("res://sim/systems/culture.gd").feuding(world, Places.home_id(world, leader), place) else Places.members(world, place)):   # 0.78: not in a feud
			if o != leader:
				Social.shift(world, o.id, leader.id, -Lazy.l(RAIDS).RESENTMENT * 0.5)
	var d = Lazy.l(TROUBLE).decider(world, defs, place)
	if d != null and d != leader:
		var Grudges = Lazy.l("res://sim/systems/grudges.gd")
		Grudges.hold(world, defs, d, leader, "robbed", float(defs.config.trouble.grudge.robbed))


# --- a caravan --------------------------------------------------------------------------------------

## What a carrier keeps back from trading: everything but what they packed for it (`ai.trip_goods`).
static func kit_of(e) -> Dictionary:
	var goods: Dictionary = e.ai.get("trip_goods", NONE)
	var kit := {}
	for sk in e.inventory:
		kit[String(sk.item)] = int(kit.get(String(sk.item), 0)) + int(sk.qty)
	for item in goods:
		kit[item] = maxi(0, int(kit.get(item, 0)) - int(goods[item]))
	return kit


## A carrier packs for a caravan from home's stores (when at home): the household's cart if one
## stands there (carts carry more), what home holds beyond its own use (half of a material, gear
## beyond one a head, food beyond FOOD_KEEP_DAYS a head), and half its coin to buy with.
static func load_goods(world, defs, e) -> void:
	var home := Places.home_id(world, e)
	if home == "" or Places.is_group_home(home) or e.pos == null:
		return
	var area := Places.area(world, home)
	if area.size == Vector2i.ZERO or not area.grow(LOAD_NEAR).has_point(e.pos):
		return
	var goods := {}
	if defs.has("items", "handcart") and not Inventory.extra.has(int(e.id)) and Inventory.count(e.inventory, "handcart") == 0 and Places.count_at(world, defs, area, "handcart") > 0:   # (1.5: not beside an oxcart)
		Places.fetch_at(world, defs, area, "handcart", 1, e.inventory)
	var heads: int = maxi(1, Places.members(world, home).size())
	var per_day: float = Lazy.l(RAIDS).per_day_food(defs)
	var food_spare: float = Places.food_at(world, defs, area) - heads * per_day * FOOD_KEEP_DAYS
	var items := []
	for st in Places.stock_from(world, defs, area):
		if not String(st.item) in items:
			items.append(String(st.item))
	items.sort()
	for item in items:
		var n := mini(beyond_use(defs, item, Places.count_at(world, defs, area, item), heads, food_spare), Inventory.room_for(defs, e, item))
		if n <= 0:
			continue
		var got: int = Places.fetch_at(world, defs, area, item, n, e.inventory)
		if got > 0:
			goods[item] = got
			food_spare -= got * float(defs.get_def("items", item).get("properties", NONE).get("nutrition", 0.0))
	if not goods.is_empty():
		e.ai["trip_goods"] = goods


## How many of the `have` of `item` in its stores a home of `heads` has beyond its own use, for a
## caravan: half of a material, gear beyond one a head, food from `food_spare` (nutrition beyond
## FOOD_KEEP_DAYS a head), half its coin; never carts, seed, fuel, or water. (load_goods packs by it,
## and 1.3.2's Rounds.would_pack reckons by it.)
static func beyond_use(defs, item: String, have: int, heads: int, food_spare: float) -> int:
	var Trade = Lazy.l(TRADE)
	var d: Dictionary = defs.get_def("items", item)
	var props: Dictionary = d.get("properties", NONE)
	var tags: Array = d.get("tags", NO_LIST)
	if float(d.get("carry_mult", 1.0)) > 1.0 or "seed" in tags or item.ends_with("_seed") or float(props.get("fuel", 0.0)) > 0.0:
		return 0
	var nut := float(props.get("nutrition", 0.0))
	if float(props.get("hydration", 0.0)) > 0.0 and nut <= 0.0:
		return 0   # 0.88 (the trade measure: a village's round to buy food "sold only water"): water is drawn from any stream, not carried to market
	if Trade.COIN_TAG in tags:
		return have / 2
	if nut > 0.0:
		return mini(int(maxf(0.0, food_spare) / nut), have / 2)
	if Trade.is_kept_thing(defs, item):
		return maxi(0, have - heads)
	return have / 2


## A carrier deals with a village's stores as a far trader does (Far._deal_at), each side valuing by
## its own: the place by its first member's needs, the carrier by their own. {sold, bought}.
static func deal(world, defs, e, place: String) -> Dictionary:
	var Far = Lazy.l(FAR)
	var Trade = Lazy.l(TRADE)
	var kit := kit_of(e)
	Trade.memo = {}
	var res: Dictionary = Far._deal_at(world, defs, e.inventory, kit, Inventory.carry_limit(defs, e), NONE, place,
			func(item): return Trade.value(world, defs, e, item), e)
	Trade.memo = null
	e.ai.erase("trip_goods")
	if not res.is_empty():
		Lazy.l("res://sim/systems/mercantile.gd").dealt(world, defs, Places.home_id(world, e), place)   # 1.3 (trading_partners): a caravan's deal
	return res


## The band goes on through the gate (a far caravan): each carrier beyond the map until `back`. A
## player who led it there stays: the band goes on under the one best at a bargain.
static func _through_the_gate(world, defs, g, leader, fs: Array) -> void:
	var tr := state(g)
	var Far = Lazy.l(FAR)
	var fp: Variant = Far.place_by_id(world, int(tr.far))
	var carriers: Array = fs.filter(func(f): return f.id != world.pc)
	if leader.id != world.pc:
		carriers.append(leader)
	if fp == null:
		finish(world, defs, g, "turned_back")
		return
	if carriers.is_empty():   # 0.83.1: the player came alone: the trip ends at the gate, the land beyond theirs to walk on into
		finish(world, defs, g, "at_gate")
		return
	var back: int = world.time + (2 * int(fp.days) + STAY_DAYS) * Clock.DAY
	tr["stage"] = "abroad"
	if leader.id == world.pc:
		tr["by_pc"] = 1
	tr["back"] = back
	var Groups = Lazy.l(GROUPS)
	var Sally = Lazy.l(SALLY)
	var heir = leader
	if leader.id == world.pc:
		carriers.sort_custom(func(a, b):
			var sa := float(a.skills.get("social", 0.0))
			var sb := float(b.skills.get("social", 0.0))
			return sa > sb if sa != sb else a.id < b.id)
		heir = carriers[0]
	# The leader's sally is over at the gate (the rest of it is the trip's own, beyond the map).
	var s: Dictionary = leader.ai.get("sally", NONE)
	leader.ai.erase("sally")
	for f in fs:
		f.ai.erase("follow")
	if heir != leader:
		Groups._unbind(world, leader, g)
		Groups._bind(world, defs, heir, g, true)
		Lazy.l(SHARE).way_home(world, defs, leader)   # 1.7: seen off at the gate, and home again
		world.record("new_leader", [heir.id, leader.id], {"group": g.id, "name": g.name, "why": "sent"}, leader.id == world.pc)
	_end_stand_in(world, g, leader)
	for c in carriers:
		Lazy.l(COMBAT).leave_combat(world, c)
		c.action = null
		c.ai["abroad"] = {"g": int(g.id), "far": int(tr.far), "back": back}
		c.ai.erase("homeward")
		if c.tier == 1:
			Lazy.l("res://sim/systems/tiers.gd").demote(world, defs, c)
		c.t2["activity"] = "abroad"
	world.record("caravan_abroad", carriers.map(func(c): return int(c.id)), {"far": int(tr.far), "nm": String(fp.name), "back": back, "by": leader.id, "place": String(tr.get("p", "")), "k": String(tr.k)},
			leader.id == world.pc or carriers.any(func(c): return Places.home_id(world, c) == Places.home_id(world, world.pc_entity())))
	s.clear()


## A carrier's dealings beyond the gate: sells what they packed that the far place prizes more than
## they do (into its want, out of the ledger), and buys of what it makes what they prize more (into
## the ledger), for whole coin between the two worths. {sold, bought}.
static func deal_far(world, defs, e, fp: Dictionary) -> Dictionary:
	var Far = Lazy.l(FAR)
	var Trade = Lazy.l(TRADE)
	var coin: String = Far._coin(defs)
	var cv: float = Trade.coin_worth(world, defs)   # 0.97: less as coin is struck
	var margin: float = float(defs.config.far.trader.margin)
	var kind: Dictionary = defs.config.far.kinds.get(String(fp.kind), NONE)
	var sold := {}
	var bought := {}
	if coin == "" or kind.is_empty():
		return {"sold": sold, "bought": bought}
	var purse: int = mini(Far.purse(defs, fp), int(kind.get("coin", [10, 20])[1]) + Far.purse(defs, fp) / Far.PURSE_SPEND)   # 0.85: what the far place has to buy with, this visit, from its purse
	var purse0 := purse
	var goods: Dictionary = e.ai.get("trip_goods", NONE)
	var items: Array = goods.keys()
	items.sort()
	for item in items:
		if item == coin:
			continue
		var n: int = mini(int(goods[item]), Inventory.count(e.inventory, item))
		if n <= 0:
			continue
		# 0.71 (systems/pricing.gd): the carrier's worth of each they part with, the far place's of each
		var mine: Array = Lazy.l(PRICING).lot(world, defs, e, item, n, false, [e.inventory]).units
		var fw: Array = Lazy.l(PRICING).carried(defs, item, n, [e.inventory], Far.worth(defs, fp, item), 0.0)
		n = Far._worth_while(fw, mine, margin)
		if n <= 0:
			continue
		var pay: int = Far._lot_price(n, mine, fw, cv)
		if pay < 0:
			continue
		if pay > purse:
			n = n * purse / pay
			pay = Far._lot_price(n, mine, fw, cv)
		if pay < 0 or pay > purse or n <= 0:
			continue
		var gone: Dictionary = Inventory.take(e.inventory, item, n)
		world.ledger_change(item, -int(gone.qty))
		Inventory.add(e.inventory, coin, pay)
		world.ledger_change(coin, pay)
		purse -= pay
		sold[item] = int(gone.qty)
	for mk in kind.get("makes", NO_LIST):
		var item := String(mk.item)
		if not defs.has("items", item):
			continue
		var fw: float = Far.worth(defs, fp, item)
		var n: int = mini(int(mk.qty), Inventory.room_for(defs, e, item))
		var have: int = Inventory.count(e.inventory, coin)
		if n <= 0 or have <= 0:
			continue
		# 0.71 (systems/pricing.gd): the carrier's worth of each they'd take home, fresh from the far place
		var mine: Array = Lazy.l(PRICING).lot(world, defs, e, item, n, true, []).units
		var fws := []
		for i in n:
			fws.append(fw)
		n = Far._worth_while(mine, fws, margin)
		if n <= 0:
			continue
		var pay: int = Far._lot_price(n, fws, mine, cv)
		if pay > have:
			n = n * have / maxi(1, pay)
			pay = Far._lot_price(n, fws, mine, cv)
		if pay < 0 or pay > have or n <= 0:
			continue
		var paid: Dictionary = Inventory.take(e.inventory, coin, pay)
		world.ledger_change(coin, -int(paid.qty))
		Inventory.add(e.inventory, item, n)
		world.ledger_change(item, n)
		bought[item] = n
		fp["coin"] = mini(Far.PURSE_MOST, Far.purse(defs, fp) + pay)   # 0.85: paid into the far place's purse
	fp["coin"] = maxi(0, Far.purse(defs, fp) - (purse0 - purse))   # 0.85: and what it paid out of it
	e.ai.erase("trip_goods")
	return {"sold": sold, "bought": bought}


## Back through the gate: each carrier's dealings, then home they go.
static func _back_from_far(world, defs, g) -> void:
	var tr := state(g)
	if String(tr.get("k", "")) == "explore":   # 0.92: back from scouting the land beyond (systems/explore_trip.gd)
		Lazy.l(EXPLORE_TRIP).back_from_far(world, defs, g, people(world, g).filter(func(m): return m.ai.has("abroad")))
		return
	var fp: Variant = Lazy.l(FAR).place_by_id(world, int(tr.get("far", -1)))
	var sold := {}
	var bought := {}
	var gate := Vector2i(int(tr.x), int(tr.y))
	var back := []
	for m in people(world, g):
		if not m.ai.has("abroad"):
			continue
		if fp != null and m.alive:
			var res := deal_far(world, defs, m, fp)
			_add_to(sold, res.sold)
			_add_to(bought, res.bought)
		m.ai.erase("abroad")
		if m.alive:
			var spot: Vector2i = gate if world.map.walkable(gate) else Places.free_beside(world, Rect2i(gate, Vector2i.ONE), gate)
			if spot.x >= 0:
				m.pos = spot
			m.ai["homeward"] = world.time + Lazy.l(SALLY).HOME_HOURS * Clock.HOUR
			m.t2["activity"] = "travel"
			back.append(int(m.id))
	world.record("caravan_back", back, {"far": int(tr.get("far", -1)), "nm": String(tr.nm), "sold": sold, "bought": bought, "place": String(tr.get("p", ""))},
			back.any(func(id): return Places.home_id(world, world.entities[id]) == Places.home_id(world, world.pc_entity())))
	finish(world, defs, g, "traded_far", {"sold": sold, "bought": bought})


# --- followers' minutes on a long trip ----------------------------------------------------------------

## Sally.follow_tick for a trip's follower, before keeping near: sleep when the leader sleeps, eat
## and drink from the pack, leave the band rather than starve, and the hunt's own doing at the
## ground. True when it took the minute.
static func follower_minute(world, defs, e, leader, s: Dictionary) -> bool:
	var Commands = Lazy.l(COMMANDS)
	var g = world.entities.get(int(s.get("g", -1)))
	if e.action != null and e.action.type == "sleep":
		return false
	for need in ["water", "food"]:
		if not e.needs.has(need) or float(e.needs[need]) >= 55.0:
			continue
		if Commands.apply(world, defs, {"type": "satisfy", "need": need, "who": e.id, "ai": true}) == "":
			return true
		if float(e.needs[need]) < 25.0 and is_trip(g):
			_leave_band(world, defs, g, e, "hungry" if need == "food" else "thirsty")
			return true
	if String(state(g).get("k", "")) == "defend" and String(state(g).get("stage", "")) == "there" and Lazy.l("res://sim/systems/defend.gd").aid_commander(world, g) == null \
			and Lazy.l(STAND_BY).awake(world, e, leader, g):   # (told to follow somebody, they go: one stayed an hour at the berries they had begun on)
		return Lazy.l(STAND_BY).minute(world, defs, e, leader, g)   # 1.6 (defenders_wait_alive): the watch, a talk, the fire, a hand lent
	if leader.action != null and leader.action.type == "sleep" and float(e.needs.get("rest", 100.0)) < 90.0 and e.combat.is_empty():
		if leader.pos != null and Lazy.l("res://sim/systems/orders.gd").to_camp_bed(world, defs, e, leader, leader.pos) == 1:
			return true   # 0.83.2: a free bed about the leader (a band tent, a lean-to nobody's): systems/orders.gd
		if e.action != null and e.action.type == "walk":
			e.action = null
		if Commands.apply(world, defs, {"type": "sleep", "who": e.id, "ai": true}) == "":
			return true
	if not is_trip(g) or String(state(g).get("stage", "")) != "there":
		return false
	if gathers(String(state(g).k)) or String(state(g).k) == "seek":   # (0.96: a seeking band gathers for its host)
		return _hunt_minute(world, defs, e, leader, g)
	if String(state(g).k) == "explore":   # 0.92: searching the ruin beside the band
		return Lazy.l(EXPLORE_TRIP).search_minute(world, defs, e, leader, g)
	return false


## A hunter at the ground: game in sight is gone after; else a round of snaring near the leader.
## 0.91 (the designer: Hale, in a hunting band, "seemed to forage instead of following"): it was
## that any work at all, once begun, was kept for the rest of the trip (a foraging round begun under
## Feed yourselves or Free time went on at the ground for good), and that the ground was the band's
## and not the leader's (the leader walked on, the hunters stayed). Now only the trip's own work is
## kept (GATHERS), and only within STAY_NEAR of the leader: further off they come back to them first.
## A hunt goes only for deer and rabbits (GAME); a foraging or fishing band goes for no beast.
static func _hunt_minute(world, defs, e, leader, g) -> bool:
	if not e.combat.is_empty():
		return true
	var C = Lazy.l(COMBAT)
	var k := String(state(g).get("k", "hunt"))
	if k == "quarry" and Lazy.l(CROSSINGS).is_bridge(String(state(g).to)):   # 1.5
		return Lazy.l(CROSSINGS).minute(world, defs, e, state(g), [leader] + _following(world, leader))
	var pids: Array = GATHERS.get(k, Lazy.l(SEEK).WORK if k == "seek" else GATHERS.hunt)
	var near: int = Lazy.l(SEEK).WORK_NEAR if k == "seek" else STAY_NEAR   # (0.96: a seeking band works about the village it is at)
	if e != leader and leader.pos != null and e.pos != null and C.dist(e.pos, leader.pos) > near:
		if e.action != null and e.action.type == "work":
			e.action = null
		var going := Vector2i(-1, -1)
		if e.action != null and e.action.type == "walk" and not e.action.get("path", NO_LIST).is_empty():
			going = Lazy.l("res://sim/systems/roads.gd").dest(e.action)
		if going.x >= 0 and C.dist(going, leader.pos) <= near:
			return true
		var back: Vector2i = Places.free_beside(world, Rect2i(leader.pos, Vector2i.ONE), e.pos)
		Lazy.l(AI)._walk(world, defs, e, back if back.x >= 0 else leader.pos)
		return true
	if k == "hunt":
		var best = null
		var bd := HUNT_SIGHT + mini(STAY_NEAR, Lazy.l("res://sim/systems/tracks.gd").extra(defs, e)) + 1   # (1.1 hf_tracks: a good hunter reads the ground further, as the player's Look for tracks does)
		for id in world.entity_ids():
			var a = world.entities[id]
			if a.kind != "animal" or not a.alive or a.tier != 1 or a.pos == null or int(a.owner) >= 0 or a.ai.has("leaving") \
					or a.hostile or a.persistent or not String(a.animal) in GAME:
				continue
			var d: int = C.dist(a.pos, e.pos)
			if d < bd:
				bd = d
				best = a
		if best != null:
			C.engage(world, defs, e, best)
			return true
	if e.action != null and e.action.type == "work":
		if String(e.action.get("process", "")) in pids:
			return true
		e.action = null   # (their own work, begun under another order: the band's is this)
	if e.action != null and e.action.type == "walk":
		return true
	var Commands = Lazy.l(COMMANDS)
	var lead := ""
	for pid in pids:
		if not defs.has("processes", pid):
			continue
		if Commands.apply(world, defs, {"type": "work", "process": pid, "repeat": true, "who": e.id, "ai": true}) == "":
			return true
		if lead == "" and Lazy.l(AI).could_do(world, defs, e, pid):
			lead = pid
	if lead == "" or leader.pos == null:
		return false
	for pid in ([lead] if k != "seek" else pids):   # (0.96: a seeking band tries each of its works' ground about the village, not only the first's)
		if pid != lead and (not defs.has("processes", pid) or not Lazy.l(AI).could_do(world, defs, e, pid)):
			continue
		var tag: String = defs.get_def("processes", pid).get("requires", NONE).get("terrain_tag", "forest")
		var spot: Vector2i = Lazy.l(AI)._nearest_tag_spot(world, defs, e.pos, tag, pid, e if k == "seek" else null)
		if spot.x >= 0 and C.dist(spot, leader.pos) <= near:
			Lazy.l(AI)._walk(world, defs, e, spot)
			return true
	return false


static func _leave_band(world, defs, g, e, why: String) -> void:
	var l = leader(world, g)
	if l != null and l.ai.has("sally"):
		l.ai.sally.get("f", []).erase(int(e.id))
	Lazy.l(SALLY).release(world, e)
	if not _camp(defs, g):   # (0.92: of a permanent band, they leave the trip, not the band)
		Lazy.l(GROUPS)._unbind(world, e, g)
	Lazy.l(SHARE).way_home(world, defs, e)   # 1.7
	world.record("trip_left", [e.id, g.id], {"name": g.name, "why": why, "by": l.id if l != null else -1}, l != null and l.id == world.pc)


## An NPC leader's minute on a trip (Sally.act_lead): to the target, and at it.
static func act_lead(world, defs, e) -> void:
	if not check(world, defs, e):
		return
	if Lazy.l("res://sim/systems/orders.gd").lead_minute(world, defs, e):
		return   # 0.79: camped for the night, or breaking camp (systems/orders.gd)
	var s: Dictionary = e.ai.get("sally", NONE)
	if s.is_empty():
		return
	var g = world.entities.get(int(s.get("g", -1)))
	var tr := state(g)
	if String(tr.get("stage", "")) == "there":
		if gathers(String(tr.k)):
			_hunt_minute(world, defs, e, e, g)
		elif String(tr.k) == "explore":   # 0.92
			Lazy.l(EXPLORE_TRIP).search_minute(world, defs, e, e, g)
		elif String(tr.k) == "defend" and not Lazy.l(STAND_BY).minute(world, defs, e, e, g) \
				and e.pos != null and Lazy.l(COMBAT).dist(e.pos, Vector2i(int(tr.x), int(tr.y))) > int(ARRIVE.defend):   # 1.6 (defenders_wait_alive): about the village like the rest
			var back: Vector2i = Places.free_beside(world, Rect2i(Vector2i(int(tr.x), int(tr.y)), Vector2i.ONE), e.pos)
			Lazy.l(AI)._walk(world, defs, e, back if back.x >= 0 else Vector2i(int(tr.x), int(tr.y)))   # (back to the stores: a chase over, or the band come)
		e.ai["next_think"] = world.time + 2 * 60
		return
	var to := Vector2i(int(tr.x), int(tr.y))
	var spot: Vector2i = Places.free_beside(world, Rect2i(to, Vector2i.ONE), e.pos)
	Lazy.l(AI)._walk(world, defs, e, spot if spot.x >= 0 else to)
	e.ai["next_think"] = world.time + 2 * 60


# --- away from the player: an hour at a time ----------------------------------------------------------

## Tiers.step: a member of a band away from the player's eyes. True when the hour was the band's.
static func hour_away(world, defs, e) -> bool:
	if e.ai.has("abroad"):
		for need in ["food", "water", "rest", "warmth"]:   # beyond the gate, the far place puts a caravan up as it does a trader: fed, a bed, a fire
			if e.needs.has(need):
				e.needs[need] = maxf(float(e.needs[need]), 70.0)
		if e.action != null and e.action.type == "sleep":
			e.action = null
		e.t2["activity"] = "abroad"
		return true
	if e.ai.has("sally") and String(e.ai.sally.get("k", "")) == "trip":
		return _leader_hour(world, defs, e)
	if e.ai.has("follow"):
		var l = world.entities.get(int(e.ai.follow.get("l", -1)))
		if l == null or not l.alive or not l.ai.has("sally") or String(l.ai.sally.get("k", "")) != "trip":
			return false
		_sleep_hour(world, defs, e, l)
		if l.pos != null:
			e.pos = l.pos if l.tier != 1 else _beside(world, l.pos, e.pos)
		if e.action == null or e.action.type != "sleep":
			e.t2["activity"] = "travel"
			var tg = world.entities.get(int(l.ai.sally.get("g", -1)))
			if String(state(tg).get("k", "")) == "defend" and String(state(tg).get("stage", "")) == "there":
				Lazy.l(STAND_BY).hour(world, defs, e, tg)   # 1.6 (defenders_wait_alive)
		return true
	var g = band_of(world, e)
	if g != null and String(state(g).get("stage", "")) == "set" and Clock.daylight(world.time, defs.config.calendar) > 0.0 and not e.in_break:
		var l = leader(world, g)
		if l != null and l != e and l.alive and l.pos != null and e.pos != null and Lazy.l(COMBAT).dist(e.pos, l.pos) > MUSTER_NEAR:
			if e.action != null and e.action.type == "sleep":
				return false
			e.pos = Lazy.l(RAIDS)._toward(world, e.pos, _beside(world, l.pos, e.pos), Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e), defs)
			e.t2["activity"] = "travel"
			return true
	return false


static func _beside(world, at: Vector2i, from: Vector2i) -> Vector2i:
	var b: Vector2i = Places.free_beside(world, Rect2i(at, Vector2i.ONE), from)
	return b if b.x >= 0 else at


static func _sleep_hour(world, defs, e, l) -> void:
	var Sleep = Lazy.l("res://sim/systems/sleep.gd")
	Sleep.collapse_if_spent(world, defs, e)
	if e.action != null and e.action.type == "sleep":
		Sleep.maybe_wake(world, defs, e)
		if e.action != null:
			e.t2["activity"] = "sleep"
		return
	var Commands = Lazy.l(COMMANDS)
	for need in ["water", "food"]:
		if e.needs.has(need) and float(e.needs[need]) < 55.0:
			Commands.apply(world, defs, {"type": "satisfy", "need": need, "who": e.id, "ai": true})
	var asleep: bool = l.action != null and l.action.type == "sleep"
	if float(e.needs.get("rest", 100.0)) < 40.0 or (asleep and float(e.needs.get("rest", 100.0)) < 90.0) \
			or (Clock.daylight(world.time, defs.config.calendar) <= 0.0 and float(e.needs.get("rest", 100.0)) < 70.0):
		Sleep.start(world, e, false)
		e.t2["activity"] = "sleep"


## An NPC leader's hour away: on the road to the target; there, it is settled by the numbers.
static func _leader_hour(world, defs, e) -> bool:
	var s: Dictionary = e.ai.sally
	var g = world.entities.get(int(s.get("g", -1)))
	if not is_trip(g) or not g.alive:
		Lazy.l(SALLY).end(world, defs, e, "gone")
		return false
	var tr := state(g)
	if world.time - int(tr.get("out", world.time)) > most_days(tr) * Clock.DAY:
		finish(world, defs, g, "long", {"sk": String(tr.to)} if String(tr.k) == "seek" else {})
		return true
	var Sleep = Lazy.l("res://sim/systems/sleep.gd")
	if e.action != null and e.action.type == "sleep":
		Sleep.maybe_wake(world, defs, e)
		if e.action != null:
			e.t2["activity"] = "sleep"
			return true
	if Clock.daylight(world.time, defs.config.calendar) <= 0.0 and float(e.needs.get("rest", 100.0)) < 70.0:
		Sleep.start(world, e, false)
		e.t2["activity"] = "sleep"
		return true
	for need in ["water", "food"]:
		if e.needs.has(need) and float(e.needs[need]) < 55.0:
			Lazy.l(COMMANDS).apply(world, defs, {"type": "satisfy", "need": need, "who": e.id, "ai": true})
	if String(tr.k) == "defend" and String(tr.get("stage", "")) == "there":   # 0.69: waiting there for the band
		if not Lazy.l(DEFEND).wanted(world, g):
			finish(world, defs, g, Lazy.l(DEFEND).outcome(world, g))
		elif not Lazy.l(DEFEND).aid_hour(world, defs, e):   # (0.80: under Follow me, toward the one they follow)
			e.t2["activity"] = "travel"
			Lazy.l(STAND_BY).hour(world, defs, e, g)   # 1.6 (defenders_wait_alive)
		return true
	if String(tr.k) == "seek" and String(tr.get("stage", "")) == "there":   # 0.96: at the teacher's village (Seek.day does its days)
		e.t2["activity"] = "visit"
		return true
	var to := Vector2i(int(tr.x), int(tr.y))
	e.pos = Lazy.l(RAIDS)._toward(world, e.pos, to, Lazy.l("res://sim/systems/movement.gd").tiles_an_hour(defs, e), defs)
	e.t2["activity"] = "travel"
	var near: int = GATE_NEAR if tr.has("far") else int(ARRIVE.get(String(tr.k), 3))
	if Lazy.l(COMBAT).dist(e.pos, to) <= near:
		resolve_away(world, defs, g)
	return true


## Settled by the numbers where nobody sees it (away from the player, and in a skip): each trip's
## doing at once. The band's people are its leader and those following.
static func resolve_away(world, defs, g, now := false) -> void:
	var tr := state(g)
	if now:
		tr[Lazy.l(TRIP_END).GO] = 1   # 1.2: settled at once (a skip) asks nobody (systems/trip_end.gd)
	var l = leader(world, g)
	if l == null:
		finish(world, defs, g, "fell")
		return
	var band: Array = [l] + _following(world, l)
	tr["at"] = world.time
	match String(tr.k):
		"settle":   # 1.7: nowhere chosen while the years pass
			finish(world, defs, g, "called_off", {"away": 1})
		"defend":   # 0.69: there (by the hours): they wait, and count in the clash (defend.gd, Trouble.clash)
			tr["stage"] = "there"
			Lazy.l(DEFEND).arrived(world, defs, g)
		"raid":
			var place := String(tr.to)
			var rows: Array = band.map(func(m): return {"worth": maxf(0.5, Threat.fighter(world, defs, m)), "e": m})
			var Trouble = Lazy.l(TROUBLE)
			var res: Dictionary = Trouble.clash(world, defs, place, rows, {"by": String(g.name)})
			var Needs = Lazy.l(NEEDS)
			for r in rows:
				if r.has("dead") and r.e.alive:
					Lazy.l(COMBAT).leave_combat(world, r.e)
					Needs.die(world, defs, r.e, "wounds", String(r.get("by", "")))
			var taken := {}
			if not bool(res.held):
				for m in band:
					if m.alive:
						var got: Dictionary = Trouble.plunder(world, defs, place, float(defs.config.trouble.clash.take_per_raider), m.inventory, m)
						_add_to(taken, got)
						if not got.is_empty() and not Lazy.l("res://sim/systems/culture.gd").feuding(world, Places.home_id(world, m), place):   # 0.78: not in a feud
							for o in Places.members(world, place):
								Social.shift(world, o.id, m.id, -Lazy.l(RAIDS).RESENTMENT)
			if not taken.is_empty():
				world.record("raided", [l.id], {"place": Places.home_id(world, l), "from": place, "taken": taken, "led": 1, "n": band.size()}, true)
				var d = Trouble.decider(world, defs, place)
				if d != null and d != l:
					Lazy.l("res://sim/systems/grudges.gd").hold(world, defs, d, l, "robbed", float(defs.config.trouble.grudge.robbed))
			finish(world, defs, g, "raided" if not taken.is_empty() else "beaten_off", {"taken": taken, "away": 1})
		"trade":
			if tr.has("far"):
				if band.all(func(m): return m.id == world.pc):   # 0.83.1: the player alone goes no further than the gate
					finish(world, defs, g, "at_gate", {"away": 1})
				elif world.skipping or now:
					var fp: Variant = Lazy.l(FAR).place_by_id(world, int(tr.far))
					var sold := {}
					var bought := {}
					for m in band:
						if fp != null:
							var res := deal_far(world, defs, m, fp)
							_add_to(sold, res.sold)
							_add_to(bought, res.bought)
					finish(world, defs, g, "traded_far", {"sold": sold, "bought": bought, "away": 1})
				else:
					_through_the_gate(world, defs, g, l, _following(world, l))
				return
			var sold := {}
			var bought := {}
			for m in band:
				if guards(m):
					continue
				var res := deal(world, defs, m, String(tr.to))
				_add_to(sold, res.get("sold", NONE))
				_add_to(bought, res.get("bought", NONE))
			finish(world, defs, g, "traded", {"sold": sold, "bought": bought, "away": 1})
		"hunt", "forage", "fish", "quarry":
			if Lazy.l(CROSSINGS).is_bridge(String(tr.to)):   # 1.5
				finish(world, defs, g, "bridged" if Lazy.l(CROSSINGS).toil(world, defs, band, tr, Lazy.l(CROSSINGS).STAY_HOURS) else "unbridged", {"away": 1})
				return
			var spot := Vector2i(int(tr.x), int(tr.y))
			var Tiers = Lazy.l("res://sim/systems/tiers.gd")
			for m in band:
				if not m.alive:
					continue
				var pid := ""
				for p in GATHERS[String(tr.k)]:   # 0.91: the first of the trip's that they could do (a snare carried for a hunt)
					if defs.has("processes", p) and Lazy.l(AI).could_do(world, defs, m, p) and (String(tr.k) != "quarry" or Lazy.l(PARTIES)._can_at(world, defs, m, p, spot)):   # (1.2: a work party's ground is silver, ore, or rock: what is there)
						pid = p
						break
				if pid != "":
					var was = m.pos
					for h in stay_hours(String(tr.k)):
						Tiers._work_hour(world, defs, m, pid, spot, String(tr.k) != "quarry")   # (1.2: a work party camps at its ground: no walk from home an hour)
					m.pos = was
					m.t2.erase("work")
					m.t2.erase("spot")
			finish(world, defs, g, "hunted", {"got": _hunted(world, g, int(tr.at)), "away": 1})
		"explore":   # 0.92 (systems/explore_trip.gd): the ruin searched by the numbers; a far land as a far caravan goes
			if tr.has("far"):
				if band.all(func(m): return m.id == world.pc):
					finish(world, defs, g, "at_gate", {"away": 1})
				elif world.skipping or now:
					Lazy.l(EXPLORE_TRIP).back_from_far(world, defs, g, band)
				else:
					_through_the_gate(world, defs, g, l, _following(world, l))
				return
			Lazy.l(EXPLORE_TRIP).resolve_away(world, defs, g, band)
		"tend":
			Lazy.l(TEND).resolve_away(world, defs, g)
		"seek":   # 0.96 (systems/seek.gd)
			Lazy.l(SEEK).resolve_away(world, defs, g, now or world.skipping)
		"prospect":   # 0.96 (systems/prospect.gd): looked over by the numbers, as in the bubble
			Lazy.l(PROSPECT).look(world, defs, g, l)
		"patrol":
			var to := String(tr.to)
			if to.begins_with("site:"):
				Lazy.l("res://sim/systems/explore.gd").reveal(world, defs, Vector2i(int(tr.x), int(tr.y)), 14)
				finish(world, defs, g, "explored", {"away": 1})
				return
			if to.begins_with("tale:"):
				Lazy.l(EXPLORE_TRIP).nothing(world, defs, g, l, true)
				return
			var bnd = world.entities.get(int(to.trim_prefix("band:"))) if to.begins_with("band:") else null
			if bnd == null or not bnd.alive or Lazy.l(GROUPS).members(world, bnd).is_empty():
				finish(world, defs, g, "quiet", {"away": 1})
				return
			var rows: Array = Lazy.l(GROUPS).members(world, bnd).filter(func(m): return m.tier != 1 and m.id != world.pc) \
					.map(func(m): return {"worth": Threat.fighter(world, defs, m), "e": m})   # (0.92: those in the player's sight fight it out on the map)
			if rows.is_empty():
				finish(world, defs, g, "quiet", {"away": 1})
				return
			var res: Dictionary = Lazy.l(SALLY).clash_by_day(world, defs, String(tr.get("p", "")), l, band, rows)
			var dead := 0
			for r in rows:
				if r.has("dead"):
					dead += 1
			var outcome := ("beaten" if dead * 2 >= rows.size() else "scattered") if bool(res.won) else ("bloodied" if dead > 0 else "held")
			var on := _story_on(world, bnd)
			if not on.is_empty() and bool(res.won):
				Lazy.l(STORY).broken_by_day(world, defs, String(on.get("place", "")), on, outcome)
			finish(world, defs, g, outcome, {"dead": dead, "away": 1})


# --- the end ---------------------------------------------------------------------------------------------

## The trip is over (`outcome`, and what came of it in `data`): the leader's sally ends (followers
## go home), the stand-in steps down, the band is done.
static func finish(world, defs, g, outcome: String, data := {}) -> void:
	if not is_trip(g) or not g.alive:
		return
	if Lazy.l(TRIP_END).hold(world, defs, g, outcome, data):
		return   # 1.2 (band_disband_told): the player's band waits for their word (systems/trip_end.gd)
	var tr := state(g)
	tr["outcome"] = outcome
	tr["data"] = data.duplicate(true)
	var l = leader(world, g)
	if l != null and l.ai.has("sally") and int(l.ai.sally.get("g", -1)) == int(g.id):
		Lazy.l(SALLY).end(world, defs, l, "done")   # (calls `on_end`)
	else:
		on_end(world, defs, g, "done")


## Sally.end for a trip (or `finish` with nobody out): what came of it, the stand-in, the band disbanded.
static func on_end(world, defs, g, why: String) -> void:
	if not is_trip(g) or not g.alive:
		return
	var tr := state(g)
	var outcome := String(tr.get("outcome", ""))
	if outcome == "":
		outcome = {"recalled": "called_off", "fell": "fell", "gone": "gone", "long": "long", "away": "away"}.get(why, why)
	var l = leader(world, g)
	var who: Array = [l.id] if l != null else []
	var lost := 0
	for m in people(world, g):
		if m != l:
			who.append(int(m.id))
	for b in world.bonds:   # the band's dead since it set out
		if int(b.b) == int(g.id):
			var p = world.entities.get(int(b.a))
			if p != null and not p.alive and int(p.died) >= int(tr.get("out", 1 << 40)):
				lost += 1
	var data: Dictionary = tr.get("data", NONE).duplicate(true)
	data["k"] = String(tr.k)
	data["nm"] = String(tr.nm)
	data["outcome"] = outcome
	data["n"] = int(tr.get("n", 0))
	data["lost"] = lost
	data["place"] = String(tr.get("p", ""))
	if String(tr.k) == "seek":   # 0.96: what was sought
		data["sk"] = String(tr.to)
	var mine: bool = (l != null and l.id == world.pc) or int(tr.get("by_pc", 0)) == 1
	if String(tr.k) == "defend":
		Lazy.l(DEFEND).trip_over(world, g)   # 0.69: they no longer stand there
	if l != null:
		_end_stand_in(world, g, l, outcome == "settled")
	if outcome != "settled":   # 1.7: a village founded is its own word
		world.record("trip_over", who, data, true)   # 1.2 (band_disband_told): a line in the history for every band of the player's village, theirs or not (History.AT_HOME keeps it by `place`)
	_index(world, g, false)
	for m in people(world, g):
		Lazy.l("res://sim/systems/escort.gd").trip_over(world, defs, l, m, tr.has("out"))   # 1.6: hired for it: paid the rest
		if tr.has("out") and outcome != "settled":
			Lazy.l(SHARE).way_home(world, defs, m)   # 1.7 (band_way_home): the walk home is no idling
		m.ai.erase("trip_goods")
		m.ai.erase("trip_kit")   # 0.92 (systems/trip_kit.gd)
	if _camp(defs, g):   # 0.92: a permanent band's trip ends; the band goes on (systems/camp_band.gd)
		g.ai.erase("trip")
		Lazy.l(CAMP_BAND).trip_over(world, defs, g, data.merged({"to": String(tr.get("to", ""))}))
		return
	Lazy.l("res://sim/systems/rustle.gd").brought_home(world, defs, g, String(tr.get("p", "")))   # 1.7: an animal they took
	# Over with the trip: the band's bonds go and the group with them (quietly: the trip's end is its word).
	for b in world.bonds.duplicate():
		if int(b.b) == int(g.id):
			world.bonds.erase(b)
	world.touch_bonds()
	world._home_cache = {}
	g.alive = false
	g.died = world.time
	g.ai["leader"] = -1


## The stand-in steps down; the one who left them will hear from them what they decided (`report`).
## 1.7: `for_good`, the leader isn't coming back to hear it.
static func _end_stand_in(world, g, l, for_good := false) -> void:
	var si := int(state(g).get("si", -1))
	if si < 0:
		return
	state(g).erase("si")
	var home := String(state(g).get("p", ""))
	var pe = Lazy.l(TROUBLE).place_entity(world, home) if home != "" else null
	if pe != null and int(pe.ai.get("stand_in", NONE).get("id", -1)) == si:
		pe.ai.erase("stand_in")
	if for_good:
		return
	if l.alive:
		l.ai["report"] = {"si": si, "t": world.time}
	world.record("stand_in_over", [si, l.id], {"place": home}, l.id == world.pc)


## Command `trip_cancel`: before setting out, the band breaks up; out, everyone goes home.
static func cancel(world, defs, leader) -> String:
	var g = band_of(world, leader)
	if g == null or Lazy.l(GROUPS).leader_id(g) != leader.id:
		return "You have no band."
	if String(state(g).get("stage", "")) == "home":   # 1.7: the trading was done
		_homed(world, defs, g)
		return ""
	if leader.ai.has("sally"):
		Lazy.l(SALLY).end(world, defs, leader, "recalled")
		return ""
	finish(world, defs, g, "called_off")
	return ""


# --- the clock ------------------------------------------------------------------------------------------

## Once a game minute (Sim.step): every trip whose leader is in the bubble is looked at (a follower's
## minute does the same; a leader alone has none).
static func minute(world, defs) -> void:
	var h = _home(world)
	if h == null or not h.ai.has("trips"):
		return
	for g in trips(world):
		var l = leader(world, g)
		if l != null and l.alive and l.tier == 1 and l.ai.has("sally") and int(l.ai.sally.get("g", -1)) == int(g.id):
			Lazy.l(SALLY).check(world, defs, l)
		elif l != null and l.alive and l.id == world.pc and l.tier == 1 and String(state(g).get("stage", "")) == "set":
			_walked_there(world, defs, g, l)


## Once a game hour: a band never led out breaks up; a caravan beyond the gate comes back; the one
## who left a stand-in hears from them when they meet.
static func hour(world, defs) -> void:
	var pc = world.pc_entity()
	if pc != null and pc.ai.has("report"):
		_report(world, defs, pc)
	Lazy.l(EXPLORE_TRIP).hour(world, defs)   # 0.92: a curious head may send an exploring band (a rare roll, once a day)
	var h = _home(world)
	if h == null or not h.ai.has("trips"):
		return
	for g in trips(world):
		var tr := state(g)
		var l = leader(world, g)
		if tr.has(Lazy.l(TRIP_END).KEY) and l != null and l.alive:
			Lazy.l(TRIP_END).hour(world, defs, g)   # 1.2: a band waiting on the player's word: asked when no other petition waits; let go if they've left it
			continue
		if l == null or not l.alive:
			if l != null and l.ai.has("sally"):
				Lazy.l(SALLY).end(world, defs, l, "fell")
			else:
				finish(world, defs, g, "fell")
			continue
		match String(tr.get("stage", "")):
			"set":
				if world.time - int(tr.get("set", world.time)) > SET_DAYS * Clock.DAY:
					finish(world, defs, g, "never_out")
			"abroad":
				if world.time >= int(tr.get("back", 0)):
					_back_from_far(world, defs, g)
			"there":
				if String(tr.get("k", "")) == "seek":   # 0.96: the gathering handed to the host (systems/seek.gd)
					Lazy.l(SEEK).hour(world, defs, g)


## The stand-in tells the one back from the band all they know that they don't (what they decided
## first among it: News), when the two are within a few tiles, awake.
static func _report(world, defs, pc) -> void:
	var r: Dictionary = pc.ai.report
	var si = world.entities.get(int(r.get("si", -1)))
	if si == null or not si.alive or world.time - int(r.get("t", 0)) > 10 * Clock.DAY:
		pc.ai.erase("report")
		return
	if out_with_band(world, pc) or si.pos == null or pc.pos == null or si.tier != 1 or Lazy.l(COMBAT).dist(si.pos, pc.pos) > 3:
		return
	if (si.action != null and si.action.type == "sleep") or (pc.action != null and pc.action.type == "sleep"):
		return
	var News = Lazy.l("res://sim/systems/news.gd")
	News.tell(world, defs, si, pc, News.MAX_CARRIED)
	pc.ai.erase("report")


## Skip.begin: every trip at once (a band gathering breaks up; one out is settled by the numbers; a
## caravan beyond the gate comes back with its dealings).
static func settle_all(world, defs) -> void:
	var TE = Lazy.l(TRIP_END)
	for g in trips(world):
		var tr := state(g)
		if tr.has(TE.KEY):   # 1.2: waiting on the player's word: a skip ends it as it would have (systems/trip_end.gd)
			TE.release(world, defs, g)
			continue
		tr[TE.GO] = 1   # (a skip asks nobody)
		match String(tr.get("stage", "")):
			"set":
				finish(world, defs, g, "never_out")
			"abroad":
				_back_from_far(world, defs, g)
			"home":
				_homed(world, defs, g, {"away": 1})
			_:
				resolve_away(world, defs, g, true)
	for g in trips(world):   # (anything left: over)
		finish(world, defs, g, "away")
