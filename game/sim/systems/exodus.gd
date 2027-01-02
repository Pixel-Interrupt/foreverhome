extends RefCounted
## Exodus (0.52; playtest: "groups leave crowded villages, either 'moving to the city' or 'founding
## their own village'. Families and partners stay together. What counts as 'too high' a population
## should come from performance limits").
##
## Once a day (Sim.step at 00:30 live; Chronicle.day after Moving in the day step), for each
## village of `min_people` or more:
##  - **The pressure** (`pressure`, 0..~2.5): crowded (past `soft_cap`, full at `full_at`: the
##    phone's measured limits, see data/config/exodus.json), and short of beds (beyond one without),
##    of food (under `food_days_ok` days a head in every store at home), of work (the land about it
##    worked out: Land.abstract_yield of `work_processes` under `work_ok`), each shortage scaled by
##    the village's size against the soft cap; and magic's strain on its land (Strain.severity).
##  - **The wish to leave** (needs and intents, bonds): each adult free to go adds the day's
##    pressure x (1 + `comfort_stage` x Comfort's stage reached) x (1 - `ties_hold` x Moving.ties)
##    to `ai.exodus` (thousandths, to 3000). Ties are regard for those they live with, the years
##    lived there and, at the player's home, regard for the player: the well-loved stay. It fades
##    `fade_per_day` while the village isn't pressed. Nothing is written for a village that never
##    is, and no draw is made unless someone has decided.
##  - **Deciding**: the one with the strongest wish past `decide_at` leads a group out, in a season
##    of `seasons`, with `leave_chance` a day, once a village in `rest_days`; one whose household
##    can't go whole, or that has nowhere to go, gives way to the next (LEAD_TRIES a day). A site
##    search that finds nothing isn't made again from that village for SITE_RETRY_DAYS.
##  - **The group** (`form_group`): the leader's unit (`_unit`: a partner who lives there, their
##    children still growing up (`world.pending`) and those children's other parents, closed over;
##    a unit goes whole or not at all), then grown children of the group under `young_adult_years`
##    and their units, then friends of the leader held `friend_regard` both ways whose own wish is
##    `follow_share` of deciding; `group_most` adults; never leaving fewer than `keep_at_least`.
##  - **Where to** (`destination`): under the world's ceiling, the nearest map place standing empty
##    (Newcomer.stands_empty), else, with `found_min` adults and fewer than `max_villages` places, a
##    new village on a site (`find_site`); else the city, but only from a village past its soft cap
##    or with the world at its ceiling (the city takes the surplus, not the struggling: a small
##    village short of food that finds nowhere stays and makes do, and its hungry may still leave
##    one by one as before).
##
## Never: the player, their partner, parents and children, anyone sleeping under the player's
## roof, an earlier character of the line, anyone held (a break, a fight, a raid, a call, an errand
## for someone, a band's, employed, with a companion animal or a thrall) (`stays`).
##
## **What goes with them.** Their packs (their own). Founders and settlers also take their
## head-count share of the food and seed in the stores at home, store to store (ledger unchanged).
## The animals are the village's (a kept animal's owner is the place) and stay; so do the houses:
## their beds are free for those who stay, for births, migrants and settlers. Children still
## growing up go with their parents (their `home` changes; to the city they go too).
##
## **Founding** (`found_village`): a place entity (kind place, named as the homestead is:
## Villages.generate_name, one draw) with its area on its `ai.founded_area` [x, y, w, h], a place id
## "v<x>_<y>" (from the site, so caches keyed by place id agree across worlds), a map place dict
## appended to `world.map.places` (and put back on load by `restore_places`, from Codec.from_dict),
## the leader its head. 0.53 (playtest: founders "should have to build" their first hut): they camp
## (`site.camp`, a lean-to over their bundles with a night's fuel, as a band's lean-to is: the
## land's poles and thatch and their first day's work, no item entering the ledger; a lean-to
## beside it for more than it sleeps) and the hut is a plan at the site's middle (`site.home`),
## raised by the ordinary build in every tier: its poles and thatch gathered, its hours worked.
## While it is a plan the place entity carries `ai.founding` {plan, camp, t}. When it is built
## (`built`, from Building.add_labour) the camp is struck into it and the history has
## `founded_home`; a founding nobody lives at any more, or whose hut isn't standing after
## `give_up_days` (the living go back where they came from), is given up (`abandon`: off the map,
## the land empty again; what lay in the camp and on the plan left in a pile; `founding_failed`).
## From the founding on it is a village like any other: the tiers, the day step, Moving, raids
## (but no settlers of an empty place come to a camp).
##
## **The world's ceiling slows births and arrivals** (0.53, `slow`): every birth (Fellowship.births
## live, Chronicle._births in the day step), migrant (Chronicle._migrants, Far._migrant), settler of
## an empty place (Chronicle.settlers) and far band (Far._maybe_band) has its chance multiplied by a
## factor that is 1 up to `slow_from` of `world_ceiling`, falls straight to `slow_least` at
## `slow_least_at` of it, and stays there: continuous, never a cutoff.
##
## **The city**: they leave the simulated world for good. Kept as entities that are not alive with
## `ai.left` {to: "city", city, from, t}, `cause` "left", no position and no home (nothing buries
## them, nobody counts them living; the stories still name them); their packs leave the ledger;
## opinions of and about them are let go. The city is the world's market town beyond the map (else
## its biggest far place), whose people grow by them while it has room.
##
## Event `exodus` (history) {place, to (a place id or "city"), city, names, children, why, founded,
## empty, name}: the chronicle, the skip's story, the away card and a notice at the player's home
## (view/main.gd `_mine`: only from or to the player's home).

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Entity := preload("res://sim/state/entity.gd")
const CHILDREN := "res://sim/systems/children.gd"   # 0.84: the children at home

const KEY := "exodus"           # a person's ai: the wish to leave, thousandths
const KEY_MOST := 3000
const REST := "exodus_at"       # a place entity's ai: the day a group last left it
const AREA := "founded_area"    # a founded place entity's ai: [x, y, w, h]
const FROM := "founded_from"    # ...the place its founders left
const LEFT := "left"            # a person's ai, once gone to the city: {to, city, from, t}
const CITY := "city"
const CAUSE := "left"           # `cause` on someone gone to the city (never a death: no `died` event, no obituary)
const HELD_BY := ["raid", "calling", "commit", "undead", "trader", "visit", "wandering", "cure", "promise", "come", LEFT]
const HOLDING_BONDS := ["leader_of", "member_of", "companion", "thrall"]
const WHY := ["crowded", "beds", "food", "work", "land", "world"]   # the pressure's parts, in the order a tie goes
const WHY_VIEW := "view"   # 0.54: a group led out by someone at odds with the village's ways (systems/bent.gd)
const SITE_MARGIN := 6
const SITE_TRIES := 4
const SITE_LOOK := 12      # 0.93: the nearest sites weighed by how they fit the founders' kind...
const FIT_TILES := 40.0    # ...a perfect fit as good as this many tiles nearer
const SITE_MISS := "site_missed"   # a place entity's ai: the day a search for a site from there found none
const SITE_RETRY_DAYS := 30
const WORLD_SPAN := 0.25         # past the ceiling, the world's part is full this share of it further on
const LEAD_TRIES := 3          # of those minded to go, how many may try to lead a group out on a day
const FOUNDING := "founding"   # a founded place entity's ai while its first hut is a plan: {plan, camp, t}
const GAVE_UP := "abandoned"   # ...once given up: the time (the place is off the map; its entity and id stay for its name)
const CAMP_EXTRA := "lean_to"  # a lean-to beside the camp for founders past what the camp sleeps
const NONE := {}

static var _sites := {}         # map id|site config -> [[area, home pos]]: what the terrain allows (no structures)


static func cfg(defs) -> Dictionary:
	return defs.config.get("exodus", NONE)


## The living who count against the world's ceiling: everyone but traders and the risen.
static func population(world) -> int:
	var n := 0
	for e in world.living_people():
		if not e.ai.has("trader") and not e.ai.has("undead"):
			n += 1
	return n


## 0.53 (playtest: "the world's 70-person ceiling also slows births and new arrivals"): what a birth's
## or an arrival's chance is multiplied by, for the world's population (`living`, -1 to count it):
## 1 up to `slow_from` x the ceiling, falling straight to `slow_least` at `slow_least_at` x it, and
## no lower past it. 1 when the config has none of it.
static func slow(world, defs, living := -1) -> float:
	var c := cfg(defs)
	if c.is_empty() or not c.has("slow_from"):
		return 1.0
	var ceiling := float(c.world_ceiling)
	# 0.53 (playtest: children count towards the world cap): the children being raised off the map
	# (world.pending, home when grown) count with the living.
	# 0.84: and the children at home (systems/children.gd), as they were when raised away.
	var n := float(living) if living >= 0 else float(population(world) + world.pending.size() + Lazy.l(CHILDREN).count(world))
	var from := float(c.slow_from) * ceiling
	var to := maxf(from + 1.0, float(c.get("slow_least_at", 1.0)) * ceiling)
	return lerpf(1.0, float(c.get("slow_least", 0.0)), clampf((n - from) / (to - from), 0.0, 1.0))


# --- the day -------------------------------------------------------------------------------

static func day(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	world._defs = defs
	var Night = Lazy.l("res://sim/systems/night.gd")   # 0.55: the night's parts: a part's own village (the camps in the rest's)
	if Night.whole():
		foundings(world, defs)   # 0.53: camps whose hut isn't built yet: lived in still, or given up
		camps(world, defs)       # 0.53: a camp kept past the first hut, struck once there's a roof for everyone
	var may_go: bool = Clock.season(world.time, defs.config.calendar) in c.seasons
	var total := population(world)
	var decide := roundi(float(c.decide_at) * 1000.0)
	var seen := {}   # Moving's weighing of places, shared by everyone's ties today
	var Bent = Lazy.l("res://sim/systems/bent.gd")
	for place in world.map.places.duplicate():   # (a founding appends to the list)
		var pid := String(place.id)
		if not Night.mine_place(pid):
			continue
		var people: Array = Places.members(world, pid).duplicate()
		var p := pressure(world, defs, place, people, total)
		# 0.54 (systems/bent.gd): in a village of min_people or more, someone at odds with its ways
		# wants to leave whether it is pressed or not (Bent.misfit), and goes where people think as
		# they do (destination: a like-minded village first)
		var misfits: bool = people.size() >= int(c.min_people) and people.any(func(e): return Bent.misfit(world, defs, e) > 0.0)
		if float(p.c) <= 0.0 and not misfits:
			_fade(defs, people)
			continue
		var decided := []   # [wish, id, person], past deciding
		var odd := {}       # id -> what not fitting in added today
		for e in people:
			if stays(world, e) != "":
				continue
			var mf: float = Bent.misfit(world, defs, e) if people.size() >= int(c.min_people) else 0.0
			var add: float = felt(world, defs, e, pid, float(p.c), seen) if float(p.c) > 0.0 else 0.0
			if add + mf <= 0.0:
				_fade(defs, [e])
				continue
			odd[e.id] = mf
			var v: int = clampi(int(e.ai.get(KEY, 0)) + roundi(1000.0 * (add + mf)), 0, KEY_MOST)
			if v > 0:
				e.ai[KEY] = v
			if v >= decide:
				decided.append([v, e.id, e])
		if decided.is_empty() or not may_go:
			continue
		var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
		if pe != null and Clock.day(world.time) - int(pe.ai.get(REST, -1000000)) < int(c.rest_days):
			continue
		if world.rng.randf() >= float(c.leave_chance):
			continue
		# the most minded to go first; one whose household can't go whole, or has nowhere, gives way to the next
		decided.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
		for i in mini(LEAD_TRIES, decided.size()):
			var group := form_group(world, defs, decided[i][2], people)
			if group.is_empty():
				continue
			var why := String(p.why)
			if float(odd.get(decided[i][2].id, 0.0)) > float(p.c):
				why = "view"   # 0.54: it was not sharing the village's ways that sent them
			var dest := destination(world, defs, place, group, total, bool(p.crowded))
			if dest.is_empty():
				continue
			go(world, defs, place, group, dest, why)
			seen.clear()   # (the places are not as they were)
			if String(dest.kind) == CITY:
				total -= group.people.size()
			break


## A village's pressure today: {c, why (its biggest part), crowded (past the soft cap), parts}.
## `living` (the world's population, Exodus.population; -1 to leave it out): past the world's
## ceiling every village of `min_people` feels it, by its size (so the world sheds to the city).
static func pressure(world, defs, place: Dictionary, people: Array, living := -1) -> Dictionary:
	var c := cfg(defs)
	var n := people.size()
	var out := {"c": 0.0, "why": "", "crowded": false, "parts": {}}
	if c.is_empty() or n < int(c.min_people):
		return out
	var soft := float(c.soft_cap)
	var parts := {}
	parts["crowded"] = clampf((float(n) - soft) / maxf(1.0, float(c.full_at) - soft), 0.0, 1.5)
	var size := clampf(float(n) / soft, 0.0, 1.5)   # a shortage presses a big village harder than a small one
	var bedless := 0
	for e in people:
		if e.bed == null:
			bedless += 1
	parts["beds"] = float(c.beds) * float(maxi(0, bedless - 1)) / float(n) * size
	var per_day: float = Lazy.l("res://sim/systems/raids.gd").per_day_food(defs)
	var food_days: float = Places.food_at(world, defs, place.area) / maxf(0.01, per_day * float(n))
	parts["food"] = float(c.food) * clampf(1.0 - food_days / float(c.food_days_ok), 0.0, 1.0) * size
	parts["work"] = 0.0
	if float(c.work) > 0.0:
		var Land = Lazy.l("res://sim/systems/land.gd")
		var sum := 0.0
		var k := 0
		for pid in c.work_processes:
			if defs.has("processes", String(pid)) and Land.wild(defs, String(pid)):
				sum += clampf(Land.abstract_yield(world, defs, String(place.id), String(pid)), 0.0, 1.0)
				k += 1
		if k > 0:
			var ok := float(c.work_ok)
			parts["work"] = float(c.work) * clampf((ok - sum / float(k)) / ok, 0.0, 1.0) * size
	parts["land"] = float(c.strain) * Lazy.l("res://sim/systems/strain.gd").severity(world, defs, String(place.id)) if float(c.strain) > 0.0 else 0.0
	var ceiling := float(c.world_ceiling)
	parts["world"] = float(c.get("world", 0.0)) * clampf((float(living) - ceiling) / maxf(1.0, WORLD_SPAN * ceiling), 0.0, 1.0) * size if living >= 0 else 0.0
	var total := 0.0
	var why := ""
	for k in WHY:
		total += float(parts[k])
		if why == "" or float(parts[k]) > float(parts[why]):
			why = k
	out.c = total
	out.why = why if total > 0.0 else ""
	out.crowded = float(parts.crowded) > 0.0
	out.parts = parts
	return out


## What a day's pressure `c` adds to `e`'s wish to leave: more for someone wanting more than home
## gives (Comfort), less for what holds them there (Moving.ties).
static func felt(world, defs, e, home: String, c_now: float, seen := {}) -> float:
	var c := cfg(defs)
	var Moving = Lazy.l("res://sim/systems/moving.gd")
	var Comfort = Lazy.l("res://sim/systems/comfort.gd")
	var hold: float = clampf(float(c.ties_hold) * Moving.ties(world, e, home, seen) + Lazy.l("res://sim/systems/bent.gd").content_hold(defs, e), 0.0, 1.0)   # (0.54: and being content with something there)
	var stages: float = Comfort.restless(defs, e) / Comfort.RESTLESS
	return c_now * (1.0 + float(c.comfort_stage) * stages) * (1.0 - hold)


static func _fade(defs, people: Array) -> void:
	var f := roundi(float(cfg(defs).fade_per_day) * 1000.0)
	for e in people:
		if e.ai.has(KEY):
			var v: int = int(e.ai[KEY]) - f
			if v > 0:
				e.ai[KEY] = v
			else:
				e.ai.erase(KEY)


## Why `e` can't be one of a group ("" if they can go).
static func stays(world, e) -> String:
	if e.id == world.pc:
		return "player"
	if not e.alive:
		return "gone"
	if e.in_break:
		return "break"
	if e.hostile or not e.combat.is_empty():
		return "fight"
	for k in HELD_BY:
		if e.ai.has(k):
			return k
	for l in world.lineage:
		if int(l.get("id", -1)) == e.id:
			return "line"   # an earlier character of the player's line stays with the line's village
	var pc = world.pc_entity()
	var pc_id: int = pc.id if pc != null else -1
	for b in Social.bonds_of(world, e.id):
		var t := String(b.type)
		var o_id: int = Social.other(b, e.id)
		if t in HOLDING_BONDS:
			return t
		if t == "employer":
			var o = world.entities.get(o_id)
			if o != null and o.kind == "person" and o.alive:
				return "employment"
		if o_id == pc_id and (t == "partner" or t == "parent"):
			return "household"   # the player's own: never leave without them
	if e.bed != null:
		var roof = player_roof(world)
		if roof != null and roof == world.dwelling_at(e.bed):
			return "household"   # under the player's roof
	return ""


## The dwelling the player sleeps in: their bed's, else (a player with no bed yet counts as
## sleeping in a free bed at home: Places.fires_in_use, 0.37) the one with that free bed. Or null.
static func player_roof(world):
	var pc = world.pc_entity()
	if pc == null or not pc.alive:
		return null
	if pc.bed != null:
		return world.dwelling_at(pc.bed)
	var home := Places.home_id(world, pc)
	if home == "" or Places.is_group_home(home) or world._defs == null:
		return null
	var bed := Places.free_bed(world, world._defs, Places.area(world, home), pc)   # 0.74: the bed settle_beds would give them
	if bed.x >= 0:
		return world.dwelling_at(bed)
	return world.dwelling_at(pc.pos) if pc.pos != null else null


# --- the group -----------------------------------------------------------------------------

## {people (adults, the leader first), children (world.pending entries), leader}, or {} if the
## leader's own unit can't go whole.
static func form_group(world, defs, leader, people: Array) -> Dictionary:
	var c := cfg(defs)
	world._defs = defs
	var home := Places.home_id(world, leader)
	var here := {}
	var free := {}
	for e in people:
		here[e.id] = e
		if stays(world, e) == "":
			free[e.id] = true
	var most := int(c.group_most)
	var unit := _unit(world, leader, home, here, free)
	if unit.is_empty() or unit.size() > most:
		return {}
	var group: Array = []
	var ids := {}
	_join(group, ids, unit)
	var year_s := float(Clock.year_seconds(defs.config.calendar))
	for e in people:   # grown children still young and unpartnered go with their parents
		if ids.has(e.id) or not free.has(e.id) or float(world.time - e.born) / year_s >= float(c.young_adult_years):
			continue
		if not _child_of(world, e, ids) or Lazy.l("res://sim/systems/fellowship.gd").partner_of(world, e) != null:
			continue
		var u := _unit(world, e, home, here, free)
		if not u.is_empty() and group.size() + u.size() <= most:
			_join(group, ids, u)
	var follow := roundi(float(c.follow_share) * float(c.decide_at) * 1000.0)
	for b in Social.bonds_of(world, leader.id, "friend"):   # close friends minded to go
		var o = here.get(Social.other(b, leader.id))
		if o == null or ids.has(o.id) or not free.has(o.id) or int(o.ai.get(KEY, 0)) < follow:
			continue
		if Social.opinion(world, o.id, leader.id) < float(c.friend_regard) or Social.opinion(world, leader.id, o.id) < float(c.friend_regard):
			continue
		var u := _unit(world, o, home, here, free)
		if not u.is_empty() and group.size() + u.size() <= most:
			_join(group, ids, u)
	if people.size() - group.size() < int(c.keep_at_least):
		return {}
	var kids := []
	var Children = Lazy.l(CHILDREN)
	for ch in Children.growing(world):   # 0.84: the children at home (entities), and any record raised away
		if Children.home_of(world, ch) != home:
			continue
		var any := false
		var all := true
		for p in Children.parents_of(ch):
			if ids.has(int(p)):
				any = true
			elif here.has(int(p)):
				all = false   # (a parent staying keeps the child: `_unit` closes over parents, so this is a guard)
		if any and all:
			kids.append(ch)
	return {"people": group, "children": kids, "leader": leader}


## `e` and whoever must go with them: a partner living there, and the other parents of their
## children still growing up, closed over. [] if any of those can't go.
static func _unit(world, e, home: String, here: Dictionary, free: Dictionary) -> Array:
	var Fellowship = Lazy.l("res://sim/systems/fellowship.gd")
	var out := [e]
	var have := {e.id: true}
	var i := 0
	while i < out.size():
		var m = out[i]
		i += 1
		var tied := []
		for p in Fellowship.partners_of(world, m):   # 0.85: every partner living there goes too
			if here.has(p.id):
				tied.append(p)
		var Children = Lazy.l(CHILDREN)
		for ch in Children.growing(world):   # 0.84: the children at home too
			if Children.home_of(world, ch) != home:
				continue
			var ps: Array = Children.parents_of(ch)
			if not ps.any(func(x): return int(x) == m.id):
				continue
			for x in ps:
				if here.has(int(x)):
					tied.append(here[int(x)])
		for o in tied:
			if have.has(o.id):
				continue
			if not free.has(o.id):
				return []
			have[o.id] = true
			out.append(o)
		if out.size() > 12:
			return []
	return out


static func _join(group: Array, ids: Dictionary, unit: Array) -> void:
	for e in unit:
		if not ids.has(e.id):
			ids[e.id] = true
			group.append(e)


static func _child_of(world, e, ids: Dictionary) -> bool:
	for b in Social.bonds_of(world, e.id, "parent"):
		if int(b.b) == e.id and ids.has(int(b.a)):
			return true
	return false


# --- where to ------------------------------------------------------------------------------

## {kind: "empty", place} | {kind: "found", site: {area, home}} | {kind: "city"} | {} (nowhere).
static func destination(world, defs, place: Dictionary, group: Dictionary, total: int, crowded: bool) -> Dictionary:
	var c := cfg(defs)
	var at_ceiling := total >= int(c.world_ceiling)
	# 0.54 (systems/bent.gd): a village that thinks as they do, with a bed for each, first
	var like: String = Lazy.l("res://sim/systems/bent.gd").like_minded(world, defs, place, group.people)
	if like != "":
		return {"kind": "join", "place": like}
	if not at_ceiling:
		var empty := empty_place(world, defs, place)
		if empty != "":
			return {"kind": "empty", "place": empty}
		if group.people.size() >= int(c.found_min) and world.map.places.size() < int(c.max_villages):
			# (a search that found nothing is not made again from that village for SITE_RETRY_DAYS:
			# the land changes slowly, and the search is the costliest thing here. Kept on the place
			# entity, so a reloaded world searches when this one would.)
			var pe = world.entities.get(int(world.place_ids.get(String(place.id), -1)))
			var missed: int = int(pe.ai.get(SITE_MISS, -1000000)) if pe != null else -1000000
			if Clock.day(world.time) - missed >= SITE_RETRY_DAYS:
				var site := find_site(world, defs, place, group.people)
				if not site.is_empty():
					return {"kind": "found", "site": site}
				if pe != null:
					pe.ai[SITE_MISS] = Clock.day(world.time)
	if crowded or at_ceiling:
		return {"kind": CITY}
	return {}


## The map place standing empty (nobody lives there, a bed free) nearest `from`, or "".
static func empty_place(world, defs, from: Dictionary) -> String:
	var Newcomer = Lazy.l("res://sim/systems/newcomer.gd")
	var best := ""
	var best_d := INF
	for p in world.map.places:
		var pid := String(p.id)
		if pid == String(from.id) or not Newcomer.stands_empty(world, defs, pid):
			continue
		var d := (Vector2(p.area.get_center()) - Vector2(from.area.get_center())).length()
		if d < best_d:
			best_d = d
			best = pid
	return best


## A site for a new village within reach of `from`: the nearest the terrain allows that is clear
## of every place, gate and building, and a walk from `from`. {area, home} or {}.
static func find_site(world, defs, from: Dictionary, people := []) -> Dictionary:
	var sc: Dictionary = cfg(defs).site
	var centre: Vector2i = from.area.get_center()
	var all: Array = site_candidates(world, defs)
	var ok := []
	for i in all.size():
		var a: Rect2i = all[i][0]
		var d := (Vector2(a.get_center()) - Vector2(centre)).length()
		if d <= float(sc.reach) and not _too_near(world, a, int(sc.gap)):
			ok.append([d, i])
	ok.sort_custom(func(x, y): return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
	# 0.93 (cute villages; the designer: "NPC founders pick a site fitting the kind they intend"):
	# the nearest SITE_LOOK are weighed again by how well each fits the village the founders would
	# make (Siting.intended: their skills and bent), a perfect fit worth FIT_TILES tiles of walking
	if not people.is_empty() and ok.size() > 1:
		var Siting = Lazy.l("res://sim/systems/siting.gd")
		var kind: String = Siting.intended(world, defs, people)
		var head := []
		for j in mini(SITE_LOOK, ok.size()):
			var cand: Array = all[int(ok[j][1])]
			var f: float = Siting.fit(world, defs, kind, (cand[0] as Rect2i).get_center())
			head.append([float(ok[j][0]) - FIT_TILES * f, int(ok[j][1])])
		head.sort_custom(func(x, y): return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
		ok = head + ok.slice(head.size())
	var start: Vector2i = Lazy.l("res://sim/systems/villages.gd").arrival_spot(world, String(from.id))
	var Pathing = Lazy.l("res://sim/systems/pathing.gd")
	var tries := 0
	for it in ok:   # nearest first; what's built on is passed over, and a few walks are tried at most
		var cand: Array = all[int(it[1])]
		if not _clear(world, defs, cand[0].grow(2)) or Lazy.l("res://sim/systems/salt.gd").salted_in(world, cand[0]):   # (0.77: never on salted ground)
			continue
		var door: Vector2i = cand[1] + Vector2i(1, 3)   # the walkable tile below the home's middle
		if not Pathing.find(world.map, start, door).is_empty():
			return {"area": cand[0], "home": cand[1]}
		tries += 1
		if tries >= SITE_TRIES:
			break
	return {}


## Rect distance (tiles between them, 0 if they touch or overlap) from `a` to every place's area
## under `gap`, or a gate within half of it.
static func _too_near(world, a: Rect2i, gap: int) -> bool:
	for p in world.map.places:
		var b: Rect2i = p.area
		var dx := maxi(0, maxi(b.position.x - a.end.x, a.position.x - b.end.x))
		var dy := maxi(0, maxi(b.position.y - a.end.y, a.position.y - b.end.y))
		if maxi(dx, dy) < gap:
			return true
	for gt in world.map.gates:
		var g: Vector2i = gt.pos
		if a.grow(gap / 2).has_point(g):
			return true
	return false


## Nothing built or planned in `r`.
static func _clear(world, defs, r: Rect2i) -> bool:
	for s in world.structures:
		var fp: Array = defs.get_def("structures", s.type).footprint
		if r.intersects(Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))):
			return false
	for pl in world.plans:
		var fp: Array = defs.get_def("structures", pl.type).footprint
		if r.intersects(Rect2i(int(pl.pos[0]), int(pl.pos[1]), int(fp[0]), int(fp[1]))):
			return false
	return true


## Every site the terrain allows, [area, home pos], top to bottom, left to right: `open_share` of
## the square walkable, the home's footprint and the row below it walkable and dry, water to drink
## and woods near its middle. Worked out once per map and site settings (the terrain is data).
## 0.56: the work is done a band of rows at a time (`warm_sites`, from the screen's idle frames:
## AI.prewarm), as the map four times the size made it seconds at once on the phone; asked before
## it is done, the rest is done there and then. The same list either way.
static func site_candidates(world, defs) -> Array:
	var key := _site_key(world, defs)
	if _sites.has(key):
		return _sites[key]
	while _site_step(world, defs, key, 1 << 30):
		pass
	return _sites[key]


## 0.56: `rows` more rows of the site candidates' work; false once they are known.
static func warm_sites(world, defs, rows: int) -> bool:
	var key := _site_key(world, defs)
	if _sites.has(key):
		return false
	return _site_step(world, defs, key, rows)


static func _site_key(world, defs) -> String:
	var sc: Dictionary = cfg(defs).site
	return "%s|%d|%d|%d|%d|%s|%s|%d" % [world.map_id, int(sc.size), int(sc.grid), int(sc.water_within), int(sc.wood_within), str(sc.open_share), String(sc.home), int(sc.get("materials_within", 0))]


static var _site_work := {}   # key -> the work so far (integral images by rows, then candidates by rows)

static func _site_step(world, defs, key: String, rows: int) -> bool:
	var sc: Dictionary = cfg(defs).site
	var m = world.map
	var w: int = m.width
	var h: int = m.height
	var W := w + 1
	var st: Dictionary = _site_work.get(key, NONE)
	if st.is_empty():
		var drink := []
		for tid in m.terrain_ids:
			drink.append(1 if float(defs.get_def("terrain", tid).get("properties", NONE).get("hydration", 0.0)) > 0.0 else 0)
		st = {"y": 0, "y0": SITE_MARGIN, "drink": drink, "out": []}
		for k in ["iw", "idr", "ifo"]:
			var im := PackedInt32Array()
			im.resize(W * (h + 1))
			st[k] = im
		# 0.53: the home's materials, each from some gathering of the land (the hut's thatch: reeds)
		var mats := []   # per material, [tag, its integral image] for each tag the land gives it from
		if int(sc.get("materials_within", 0)) > 0:
			for inp in defs.get_def("structures", String(sc.home)).get("build", NONE).get("inputs", []):
				var imgs := []
				for tag in _material_tags(defs, String(inp.item)):
					var im := PackedInt32Array()
					im.resize(W * (h + 1))
					imgs.append([tag, im])
				mats.append(imgs)
		st["mats"] = mats
		_site_work[key] = st
	var tw: Array = m.walkable_by_terrain()
	var forest: PackedByteArray = m.tag_mask("forest")
	var wet: PackedByteArray = m.tag_mask("water")
	var iw: PackedInt32Array = st.iw
	var idr: PackedInt32Array = st.idr
	var ifo: PackedInt32Array = st.ifo
	var mats: Array = st.mats
	if int(st.y) < h:
		var drink: Array = st.drink
		var to := mini(h, int(st.y) + rows)
		for y in range(int(st.y), to):
			var rw := 0
			var rd := 0
			var rf := 0
			for x in w:
				var i := y * w + x
				var t: int = m.cells[i]
				if tw[t]:
					rw += 1
				rd += int(drink[t])
				rf += forest[i]
				var j := (y + 1) * W + x + 1
				iw[j] = iw[j - W] + rw
				idr[j] = idr[j - W] + rd
				ifo[j] = ifo[j - W] + rf
		for imgs in mats:
			for pair in imgs:
				var mk: PackedByteArray = m.tag_mask(String(pair[0]))
				var im: PackedInt32Array = pair[1]
				for y in range(int(st.y), to):
					var rt := 0
					for x in w:
						rt += mk[y * w + x]
						im[(y + 1) * W + x + 1] = im[y * W + x + 1] + rt
		st.y = to
		return true
	var S: int = int(sc.size)
	var fp: Array = defs.get_def("structures", String(sc.home)).footprint
	var need := int(ceil(float(sc.open_share) * S * S))
	var out: Array = st.out
	var grid := int(sc.grid)
	var y_to := mini(h - S - SITE_MARGIN, int(st.y0) + maxi(grid, rows))
	for y0 in range(int(st.y0), y_to, grid):
		st.y0 = y0 + grid
		for x0 in range(SITE_MARGIN, w - S - SITE_MARGIN, grid):
			if _box(iw, W, w, h, x0, y0, x0 + S, y0 + S) < need:
				continue
			var mid := Vector2i(x0 + S / 2, y0 + S / 2)
			var home := mid - Vector2i(int(fp[0]) / 2, int(fp[1]) / 2)
			var dry := true
			for dy in int(fp[1]) + 1:
				for dx in int(fp[0]):
					var p := home + Vector2i(dx, dy)
					var i := p.y * w + p.x
					if not tw[m.cells[i]] or wet[i] != 0:
						dry = false
			if not dry:
				continue
			var r := int(sc.water_within)
			if _box(idr, W, w, h, mid.x - r, mid.y - r, mid.x + r + 1, mid.y + r + 1) <= 0:
				continue
			r = int(sc.wood_within)
			if _box(ifo, W, w, h, mid.x - r, mid.y - r, mid.x + r + 1, mid.y + r + 1) <= 0:
				continue
			r = int(sc.get("materials_within", 0))
			var has_all := true
			for imgs in mats:   # (a material no gathering gives: no site at all)
				var any := false
				for pair in imgs:
					if _box(pair[1], W, w, h, mid.x - r, mid.y - r, mid.x + r + 1, mid.y + r + 1) > 0:
						any = true
						break
				if not any:
					has_all = false
					break
			if not has_all:
				continue
			out.append([Rect2i(x0, y0, S, S), home])
	if int(st.y0) < h - S - SITE_MARGIN:
		return true
	_sites[key] = out
	_site_work.erase(key)
	return false


## The terrain tags the land gives `item` from (gatherings that want no tool), listed order.
static func _material_tags(defs, item: String) -> Array:
	var out := []
	for pid in defs.listed("processes"):
		var d: Dictionary = defs.get_def("processes", pid)
		var req: Dictionary = d.get("requires", NONE)
		if String(d.kind) == "gather" and req.has("terrain_tag") and not req.has("tool") and not req.has("tool_any") and not req.has("ranged") and d.outputs.any(func(o): return String(o.item) == item):
			if not String(req.terrain_tag) in out:
				out.append(String(req.terrain_tag))
	return out


## The sum of an integral image over [x0, x1) x [y0, y1), clamped to the map.
static func _box(img: PackedInt32Array, W: int, w: int, h: int, x0: int, y0: int, x1: int, y1: int) -> int:
	x0 = clampi(x0, 0, w)
	x1 = clampi(x1, 0, w)
	y0 = clampi(y0, 0, h)
	y1 = clampi(y1, 0, h)
	return img[y1 * W + x1] - img[y0 * W + x1] - img[y1 * W + x0] + img[y0 * W + x0]


# --- going ---------------------------------------------------------------------------------

## The group goes. Returns the event's data.
static func go(world, defs, place: Dictionary, group: Dictionary, dest: Dictionary, why: String) -> Dictionary:
	world._defs = defs
	var from := String(place.id)
	var people: Array = group.people
	var leader = group.leader
	var data := {"place": from, "why": why, "names": people.map(func(e): return String(e.name)),
			"children": group.children.map(func(ch): return Lazy.l(CHILDREN).name_of(ch))}
	for e in people:
		_out_of_tiers(world, defs, e)
	var to := ""
	match String(dest.kind):
		"empty":
			to = String(dest.place)
			data["to"] = to
			data["empty"] = true
		"join":   # 0.54: to a village that thinks as they do
			to = String(dest.place)
			data["to"] = to
			data["joined"] = true
		"found":
			to = found_village(world, defs, place, dest.site, leader, people.size())
			data["to"] = to
			data["founded"] = true
			data["name"] = Places.label(world, to)
			if founding(world, to):
				data["camp"] = true   # 0.53: they camp while they build their first hut
		_:
			data["to"] = CITY
			data["city"] = city_for(world, people.size() + group.children.size())
	if to != "":
		bring_share(world, defs, place.area, people.size(), Places.members(world, from).size(), Places.area(world, to))
		for e in people:
			rehome(world, defs, e, to)
		for ch in group.children:
			Lazy.l(CHILDREN).rehome(world, defs, ch, to)   # 0.84: a child at home goes with them
		var pe = world.entities.get(int(world.place_ids[to]))
		if pe != null and String(dest.kind) != "join":
			pe.ai["head"] = leader.id   # the one who led them heads it, as a founder does (not a village they join)
	else:
		for ch in group.children:
			Lazy.l(CHILDREN).leave(world, ch, String(data.city), from)
		var gone := {}
		for e in people:
			gone[e.id] = true
			leave_world(world, defs, e, String(data.city), from)
		for k in world.opinions.keys():
			if gone.has(int(k.x)) or gone.has(int(k.y)):
				world.opinions.erase(k)
	var pf = world.entities.get(int(world.place_ids.get(from, -1)))
	if pf != null:
		pf.ai[REST] = Clock.day(world.time)
	world._home_cache = {}
	Lazy.l("res://sim/systems/tier3.gd")._forget_households()
	world.record("exodus", people.map(func(e): return e.id), data, true)
	return data


## Out of tier 3 (their time lived at the old home) or the bubble, into tier 2.
static func _out_of_tiers(world, defs, e) -> void:
	if e.tier == 3:
		Lazy.l("res://sim/systems/tier3.gd").lift_one(world, defs, e)
	if e.tier == 1:
		Lazy.l("res://sim/systems/tiers.gd").demote(world, defs, e)
	Lazy.l("res://sim/systems/combat.gd").leave_combat(world, e)
	e.action = null


## Their head-count share (`k` of `n`) of the food and seed in the stores of `from_area`, moved
## store to store into those of `to_area` (the ledger unchanged).
static func bring_share(world, defs, from_area: Rect2i, k: int, n: int, to_area: Rect2i) -> void:
	if k <= 0 or n <= 0:
		return
	var into: Array = Places.stores(world, defs, to_area)
	if into.is_empty():
		return
	var nut: Dictionary = Places.item_property(defs, "nutrition")
	var share := float(k) / float(n)
	for s in Places.stores(world, defs, from_area).duplicate():
		if into.has(s):
			continue
		for st in s.storage.duplicate():
			var item := String(st.item)
			if float(nut.get(item, 0.0)) <= 0.0 and not "seed" in defs.get_def("items", item).get("tags", []):
				continue
			var q := floori(float(st.qty) * share)
			if q <= 0:
				continue
			for d in into:
				if Places.room_for(defs, d, item):
					Inventory.move(s.storage, d.storage, item, q)
					break


## `e` comes to live at `to`: the home bond, a bed if one is free, set down at home where it's
## warmest (Chronicle.come_home, as anyone arriving to live somewhere is).
static func rehome(world, defs, e, to: String) -> void:
	for b in Social.bonds_of(world, e.id, "home"):
		world.bonds.erase(b)
	world.touch_bonds()
	Social.form(world, "home", e.id, int(world.place_ids[to]), {}, true)
	var area := Places.area(world, to)
	var bed := Places.free_bed(world, defs, area, e)
	e.bed = bed if bed.x >= 0 else null
	for k in ["goal", "next_think", "idle_until", "farm_field", "claim", "visit", "wandering", KEY]:
		e.ai.erase(k)
	e.ai["moved_at"] = world.time   # (Moving leaves them be for a while)
	var t2 := {"activity": "idle"}
	for k in ["hungry_days", "fed"]:
		if e.t2.has(k):
			t2[k] = e.t2[k]
	e.t2 = t2
	e.action = null
	Lazy.l("res://sim/systems/chronicle.gd").come_home(world, defs, e, area)


## `e` leaves the simulated world for the city, for good.
static func leave_world(world, defs, e, city: String, from: String) -> void:
	Lazy.l("res://sim/systems/combat.gd").leave_combat(world, e)
	for s in e.inventory:
		world.ledger_change(String(s.item), -int(s.qty))
	e.inventory = []
	for b in Social.bonds_of(world, e.id, "home"):
		world.bonds.erase(b)
	world.touch_bonds()
	world._home_cache = {}
	for k in ["goal", "next_think", "idle_until", "farm_field", "claim", KEY]:
		e.ai.erase(k)
	e.ai[LEFT] = {"to": CITY, "city": city, "from": from, "t": world.time}
	e.action = null
	e.bed = null
	e.pos = null
	e.tier = 2
	e.t2 = {}
	e.died = world.time
	e.cause = CAUSE
	e.alive = false


## Someone who left for the city (not dead: gone).
static func gone(e) -> bool:
	return e != null and e.ai.has(LEFT)


## The city they go to: the world's market town beyond the map, else its biggest far place; its
## people grow by `n` while it is under twice its founding size. "" if the world has none.
static func city_for(world, n: int) -> String:
	var best = null
	for p in world.far.get("places", []):
		if int(p.get("people", 0)) <= 0:
			continue
		var market := String(p.get("kind", "")) == "market"
		var best_market: bool = best != null and String(best.get("kind", "")) == "market"
		if best == null or (market and not best_market) or (market == best_market and int(p.people) > int(best.people)):
			best = p
	if best == null:
		return ""
	if int(best.people) < 2 * int(best.get("size", best.people)):
		best["people"] = int(best.people) + n
	return String(best.name)


# --- founding ------------------------------------------------------------------------------

## A new village on `site` {area, home}, founded from `from` with `leader` at its head. Its map
## place id.
static func found_village(world, defs, from: Dictionary, site: Dictionary, leader, size := 1) -> String:
	var area: Rect2i = site.area
	var pid := make_place(world, defs, String(from.id), area, leader)
	make_camp(world, defs, pid, area, site.home, leader, size)
	world._home_cache = {}
	return pid


## The place itself, for a founding by a group (above) or by the player striking out alone (0.83,
## sim/systems/strikeout.gd): a place entity (`name`, else one drawn as the homestead's is), id
## `v<x>_<y>` from the area's corner, `ai.founded_area`, `founded_from` (`from_pid`, "" for none),
## `founded_on`, the leader its head; a map place appended to the map (and put back on load by
## `restore_places`). Its map place id.
static func make_place(world, defs, from_pid: String, area: Rect2i, leader, name := "") -> String:
	var pid := "v%d_%d" % [area.position.x, area.position.y]
	if world.place_ids.has(pid):   # (0.53: a founding given up here before: a new place, a new id)
		pid += "_%d" % world.next_id
	var Villages = Lazy.l("res://sim/systems/villages.gd")
	var pe := Entity.new()
	pe.id = world.new_id()
	pe.kind = "place"
	var tongue: String = Lazy.l("res://sim/systems/tongues.gd").of_folk(defs, [leader])   # 0.93: a founded village takes its founder's culture
	pe.ai["tongue"] = tongue
	pe.name = name if name != "" else Villages.generate_name(world, defs, pid, Villages.peoples_of([leader], defs), tongue)
	pe.ai[AREA] = [area.position.x, area.position.y, area.size.x, area.size.y]
	pe.ai[FROM] = from_pid
	pe.ai["founded_on"] = world.time
	pe.ai[Villages.NAMED] = 1
	pe.ai["head"] = leader.id
	world.add(pe)
	world.place_ids[pid] = pe.id
	world._defs = defs
	_map_place(world, pid, String(pe.name), area)
	Villages.sync_names(world)
	return pid


## 0.53: the founders' camp and the plan of their first hut. The hut's plan at the site's middle
## (else the first spot in the area it can stand), laid out by the leader; the camp (a night's
## fuel, as a band's lean-to has) at the open spot nearest the middle clear of the plan, and a
## lean-to beside it for every few more founders than it sleeps. `ai.founding` {plan, camp, t}.
## With no camp kind in the data (or no room for one), the hut stands at once, as before 0.53.
static func make_camp(world, defs, pid: String, area: Rect2i, at: Vector2i, leader, size := 1) -> void:
	var sc: Dictionary = cfg(defs).site
	var pe = world.entities.get(int(world.place_ids[pid]))
	var kind := String(sc.home)
	var fuel := float(defs.config.start.fire_fuel_hours)
	var ck := String(sc.get("camp", ""))
	var by: int = int(leader.id) if leader != null else -1
	var Building = Lazy.l("res://sim/systems/building.gd")
	var fp: Array = defs.get_def("structures", kind).footprint
	var keep := Rect2i(at, Vector2i(int(fp[0]), int(fp[1]))).grow(1)   # (the hut's ground and a tile about it)
	var spot := _open_spot(world, defs, area, ck, keep) if ck != "" and defs.has("structures", ck) else Vector2i(-1, -1)
	if spot.x < 0 or Building.place(world, defs, kind, at, by) != "":
		world.add_structure(defs, kind, at, fuel if defs.get_def("structures", kind).has("burns") else 0.0)
		return
	var plan: Dictionary = world.plans[-1]
	var camp: Dictionary = world.add_structure(defs, ck, spot, fuel if defs.get_def("structures", ck).has("burns") else 0.0)
	var more: int = size - int(defs.get_def("structures", ck).get("capacity", 0))
	while more > 0 and defs.has("structures", CAMP_EXTRA):
		var s2 := _open_spot(world, defs, area, CAMP_EXTRA, keep)
		if s2.x < 0:
			break
		world.add_structure(defs, CAMP_EXTRA, s2, fuel if defs.get_def("structures", CAMP_EXTRA).has("burns") else 0.0)
		more -= maxi(1, _beds(defs, CAMP_EXTRA))
	if pe != null:
		pe.ai[FOUNDING] = {"plan": int(plan.id), "camp": int(camp.id), "t": world.time}


## How many sleep in a `type`: its capacity, no more than its tiles (a bed a tile).
static func _beds(defs, type: String) -> int:
	var d: Dictionary = defs.get_def("structures", type)
	return mini(int(d.get("capacity", 0)), int(d.footprint[0]) * int(d.footprint[1]))


## The open spot in `area` nearest its middle where a `type` stands clear of everything and of
## `keep`, or (-1, -1).
static func _open_spot(world, defs, area: Rect2i, type: String, keep: Rect2i) -> Vector2i:
	var fp: Array = defs.get_def("structures", type).footprint
	var mid := area.get_center()
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	var Building = Lazy.l("res://sim/systems/building.gd")
	for y in range(area.position.y, area.end.y - int(fp[1]) + 1):
		for x in range(area.position.x, area.end.x - int(fp[0]) + 1):
			var r := Rect2i(x, y, int(fp[0]), int(fp[1]))
			var d2: int = (x - mid.x) * (x - mid.x) + (y - mid.y) * (y - mid.y)
			if d2 >= best_d or r.intersects(keep):
				continue
			var ok := true
			for dy in int(fp[1]):
				for dx in int(fp[0]):
					var p := Vector2i(x + dx, y + dy)
					if ok and (not world.map.walkable(p) or world.map.terrain_at(p) == "path" or world.structure_at(p) != null or Building.plan_at(world, defs, p) != null):
						ok = false
			if ok:
				best = Vector2i(x, y)
				best_d = d2
	return best


# --- 0.53: the founders' first hut ----------------------------------------------------------------

## Whether `place_id` is a founding whose first hut isn't built yet (its people camp).
static func founding(world, place_id: String) -> bool:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	return pe != null and pe.ai.has(FOUNDING)


## The place id whose founding `plan_id` is the hut of, or "".
static func _founding_of(world, plan_id: int) -> String:
	for pid in world.place_ids:
		var pe = world.entities.get(int(world.place_ids[pid]))
		if pe != null and pe.ai.has(FOUNDING) and int(pe.ai[FOUNDING].get("plan", -1)) == plan_id:
			return String(pid)
	return ""


## Building.add_labour, once a plan stands as `s` (`by` finished it): a founding's first hut, and
## the camp is struck into it (its bundles into the hut's store, its sleepers to the hut's beds);
## the history tells of it (`founded_home`).
static func built(world, defs, plan: Dictionary, s: Dictionary, by) -> void:
	var pid := _founding_of(world, int(plan.get("id", -1)))
	if pid == "":
		return
	var pe = world.entities[int(world.place_ids[pid])]
	var cid := int(pe.ai[FOUNDING].get("camp", -1))
	pe.ai.erase(FOUNDING)
	for st in world.structures:
		if int(st.id) == cid:
			# 0.53 (playtest: they keep the camp until there's a roof for everyone): struck now only
			# when the new hut (and any other roof) beds them all; else kept (`camp_kept`) and
			# struck the day there is (`camps`).
			if _beds_without(world, defs, pid, st) >= Places.members(world, pid).size():
				_strike(world, defs, pid, st, s)
			else:
				pe.ai[CAMP_KEPT] = cid
			break
	var who := []
	if by != null:
		who.append(int(by.id))
	for e in Places.members(world, pid):
		if not int(e.id) in who:
			who.append(int(e.id))
	world.record("founded_home", who, {"place": pid, "name": String(pe.name), "type": String(s.type),
			"days": (world.time - int(pe.ai.get("founded_on", world.time))) / Clock.DAY}, true)


const CAMP_KEPT := "camp_kept"   # 0.53: a founded village's camp, kept until every one of them has a roof


## Beds at a place's dwellings other than `camp`.
static func _beds_without(world, defs, pid: String, camp: Dictionary) -> int:
	var area := Places.area(world, pid)
	var n := 0
	for st in Places.in_area(world, area):
		if st == camp:
			continue
		n += int(defs.get_def("structures", String(st.type)).get("capacity", 0))
	return n


## The day's look at kept camps (Exodus.day, after `foundings`): once the roofs bed everyone, the
## camp is struck into the home's first store.
static func camps(world, defs) -> void:
	for pid in world.place_ids.keys():
		var pe = world.entities.get(int(world.place_ids[pid]))
		if pe == null or not pe.ai.has(CAMP_KEPT):
			continue
		var camp = null
		for st in world.structures:
			if int(st.id) == int(pe.ai[CAMP_KEPT]):
				camp = st
				break
		if camp == null:
			pe.ai.erase(CAMP_KEPT)
			continue
		if _beds_without(world, defs, String(pid), camp) < Places.members(world, String(pid)).size():
			continue
		var into = null
		for st in Places.in_area(world, Places.area(world, String(pid))):
			if st != camp and st.has("storage") and int(defs.get_def("structures", String(st.type)).get("capacity", 0)) > 0:
				into = st
				break
		if into == null:
			continue
		pe.ai.erase(CAMP_KEPT)
		_strike(world, defs, String(pid), camp, into)


## The camp comes down: what it holds is the new hut's store (the very list of stacks, so a day
## step part-way through the household, holding the camp's store, goes on with the hut's: the
## hut is new and empty, and keeps more kinds than the camp), its sleepers to free beds at home
## (the rest without, until another roof goes up).
static func _strike(world, defs, pid: String, camp: Dictionary, into: Dictionary) -> void:
	var cfp: Array = defs.get_def("structures", camp.type).footprint
	var cr := Rect2i(int(camp.pos[0]), int(camp.pos[1]), int(cfp[0]), int(cfp[1]))
	world.structures.erase(camp)
	if into.has("storage") and camp.has("storage"):
		var stacks: Array = camp.storage
		for st in into.storage:   # (nothing, as a rule: it has only just stood)
			Inventory.add(stacks, String(st.item), int(st.qty), float(st.get("spoil", 0.0)), int(st.get("q", 0)))
		into["storage"] = stacks
	elif camp.has("storage") and not camp.storage.is_empty():
		Lazy.l("res://sim/systems/wear.gd")._pile(world, defs, cr.position, camp.storage.duplicate())
		camp.storage.clear()
	world.index_structures(defs)
	world._home_cache = {}
	var people: Array = Places.members(world, pid)
	for e in people:
		if e.bed != null and cr.has_point(e.bed):
			e.bed = null
			if e.tier == 1 and e.action != null and String(e.action.type) == "sleep":
				e.action = null   # (woken: off to the new roof)
				e.ai["next_think"] = 0
	var area := Places.area(world, pid)
	for e in people:
		if e.bed == null:
			var bed := Places.free_bed(world, defs, area, e)
			if bed.x >= 0:
				e.bed = bed


## The day's look at every founding (Exodus.day): nobody living there, or the hut still not up
## after `give_up_days`, and it is given up (the living go back where they came from); a plan
## that went (dismantled, cancelled) is laid out again, unless a hut already stands there.
static func foundings(world, defs) -> void:
	var c := cfg(defs)
	var give_up := int(c.get("give_up_days", 0))
	for pid in world.place_ids.keys():
		var pe = world.entities.get(int(world.place_ids[pid]))
		if pe == null or not pe.ai.has(FOUNDING):
			continue
		var f: Dictionary = pe.ai[FOUNDING]
		var people: Array = Places.members(world, String(pid)).duplicate()
		if people.is_empty():
			abandon(world, defs, String(pid), "empty")
			continue
		if give_up > 0 and world.time - int(f.get("t", world.time)) >= give_up * Clock.DAY:
			var back := String(pe.ai.get(FROM, ""))
			if Places.area(world, back).size == Vector2i.ZERO or founding(world, back):
				back = _nearest_place(world, String(pid))
			for e in people:
				_out_of_tiers(world, defs, e)
				if back != "":
					rehome(world, defs, e, back)
			if back != "":   # 1.1 (playtest: Hale and Tamsin's Warin was left homed to the camp that came down)
				for ch in Lazy.l(CHILDREN).of_home(world, String(pid)).duplicate():
					Lazy.l(CHILDREN).rehome(world, defs, ch, back)
			abandon(world, defs, String(pid), "gave_up", people, back)
			continue
		var Building = Lazy.l("res://sim/systems/building.gd")
		if Building.get_plan(world, int(f.get("plan", -1))) != null:
			continue
		var area := Places.area(world, String(pid))
		var kind := String(c.site.home)
		var hut := false
		for s in world.structures:
			if String(s.type) == kind and area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1]))):
				hut = true
		if hut:
			pe.ai.erase(FOUNDING)   # (a roof of theirs stands: the camp is theirs to keep)
			continue
		var done := false
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				if not done and Building.place(world, defs, kind, Vector2i(x, y), int(people[0].id)) == "":
					f["plan"] = int(world.plans[-1].id)
					done = true


## The map place nearest `pid` that isn't a founding, or "".
static func _nearest_place(world, pid: String) -> String:
	var from := Places.area(world, pid).get_center()
	var best := ""
	var best_d := INF
	for p in world.map.places:
		if String(p.id) == pid or founding(world, String(p.id)):
			continue
		var d := (Vector2(p.area.get_center()) - Vector2(from)).length()
		if d < best_d:
			best_d = d
			best = String(p.id)
	return best


## A founding given up: its plan, its camp and any lean-to the founders put up come down, what
## they held and what had been brought to the plan left in a pile where the plan was (the ledger
## unchanged), and the place leaves the map (its entity and id kept for the history and its
## name, `abandoned` stamped and its area forgotten, so a reload doesn't put it back). `why`:
## "empty" (nobody lives there: dead, or moved away) or "gave_up" (`went` back to `to`). History
## `founding_failed`.
static func abandon(world, defs, pid: String, why: String, went := [], to := "") -> void:
	var pe = world.entities.get(int(world.place_ids.get(pid, -1)))
	if pe == null:
		return
	var area := Places.area(world, pid)
	var f: Dictionary = pe.ai.get(FOUNDING, NONE)
	var plan = Lazy.l("res://sim/systems/building.gd").get_plan(world, int(f.get("plan", -1)))
	var at := area.get_center()
	var left := []
	if plan != null:
		at = Vector2i(int(plan.pos[0]), int(plan.pos[1]))
		for item in plan.delivered.keys():
			if int(plan.delivered[item]) > 0:
				left.append({"item": String(item), "qty": int(plan.delivered[item]), "spoil": 0.0})
		world.plans.erase(plan)
	var cid := int(f.get("camp", -1))
	for s in world.structures.duplicate():
		if int(s.id) == cid or (String(s.type) == CAMP_EXTRA and area.has_point(Vector2i(int(s.pos[0]), int(s.pos[1])))):
			for st in s.get("storage", []):
				left.append(st)
			world.structures.erase(s)
	world.index_structures(defs)
	if not left.is_empty():
		Lazy.l("res://sim/systems/wear.gd")._pile(world, defs, at, left)
	for p in world.map.places.duplicate():
		if String(p.id) == pid:
			world.map.places.erase(p)
	world.map.places_sig += "-" + pid + ";"
	Places.grow_areas(world, defs)   # 0.72: the places' areas worked out again without it
	pe.ai.erase(FOUNDING)
	pe.ai.erase(AREA)
	pe.ai[GAVE_UP] = world.time
	world._home_cache = {}
	Lazy.l("res://sim/systems/tier3.gd")._forget_households()
	var data := {"place": pid, "name": String(pe.name), "why": why,
			"days": (world.time - int(f.get("t", pe.ai.get("founded_on", world.time)))) / Clock.DAY}
	if to != "":
		data["back"] = to
	world.record("founding_failed", went.map(func(e): return int(e.id)), data, true)


static func _map_place(world, pid: String, name: String, area: Rect2i) -> void:
	for p in world.map.places:
		if String(p.id) == pid:
			return
	world.map.places.append({"id": pid, "label": name, "map_label": name, "unnamed": false, "area": area, "base": area, "founded": true})
	world.map.places_sig += pid + ";"
	Places.grow_areas(world, world._defs)   # 0.72: the places' areas worked out again with it


## On load (Codec.from_dict, once the place ids are read): the villages this world founded go back
## on its map, in the order they were founded.
static func restore_places(world) -> void:
	var founded := []
	for pid in world.place_ids:
		var pe = world.entities.get(int(world.place_ids[pid]))
		if pe != null and pe.ai.has(AREA):
			founded.append([int(pe.id), String(pid), pe])
	founded.sort_custom(func(a, b): return a[0] < b[0])
	for f in founded:
		var a: Array = f[2].ai[AREA]
		_map_place(world, f[1], String(f[2].name), Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3])))


## Whether a map place was founded by its people (not the map's own).
static func founded(world, place_id: String) -> bool:
	var pe = world.entities.get(int(world.place_ids.get(place_id, -1)))
	return pe != null and pe.ai.has(AREA)
