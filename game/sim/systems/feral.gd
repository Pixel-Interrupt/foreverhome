extends RefCounted
## Feral livestock (0.48; the player, playtesting 0.47: "All goats and chickens are dead so I have
## none to buy or repopulate, let's add some wild ones that randomly spawn across the map to
## encourage exploring"). Goats and hens gone wild live out on the land, far from any village:
## a few small herds the world over, each keeping to its own ground. They are nobody's, so the
## taming of 0.38 (Livestock.keeperless, `tame_<kind>`) works on them as it stands: won over,
## one is its tamer's household's and follows them home. So does a villager's `claim_strays`
## for a household with a pen near one (CLAIM_WITHIN), which herds set down FAR_FROM_PLACES
## out only reach when led or wandering.
##
## What one is: an animal entity of a kind whose livestock block has a `feral` block, `owner`
## -1 (no place), `persistent` (never purged, never cleared by a skip), `ai.range` = [x, y], the
## ground its herd keeps to, and `ai.herd` = its herd's id (the first one's entity id). Named
## "Feral goat" while it's wild; tamed (Livestock._lead_away) the range goes and it is a goat.
##
## Its time: in the bubble (tier 1) a minute at a time (`ai_tick`): it grazes and wanders its
## ground, and comes over to anyone carrying what it eats (its feed process's inputs), so hay
## in the pack brings a goat to hand (1.5: for so far, and then it goes back: FOLLOW); wolves hunt it as they hunt deer. Away (tier 2, tiered by
## distance like kept animals) it has no turn at all. Once a day, live (Livestock.day_change)
## and in the day step (Chronicle.day), `day`: it grazes in its seasons and goes hungry in the
## rest (never below WINTER_FLOOR: it browses), the winter takes some (`winter_loss_per_day`,
## doubled in snow or a storm), wolves take some while they're about and nobody's looking
## (`wolf_loss_per_day`, a herd's), young come in the kind's breeding seasons (`young_per_day`,
## a herd's, under `max_herd`), and while the world has fewer herds of a kind than `herds` a
## new one may turn up (`appears_per_day`) somewhere out of the player's sight. So a world
## whose livestock all died can always start again. Older worlds get their herds on load, once
## (`populate`, stamp `ferals` on the homestead entity), as they got the ruins.
##
## Every draw is world.rng's, in id order; nothing is drawn for a kind without a feral block.

const Clock := preload("res://sim/core/clock.gd")
const Lazy := preload("res://sim/core/lazy.gd")   # 0.96
const Features := preload("res://sim/core/features.gd")   # 0.79 (costs079): tools only, empty in play
const Animals := preload("res://sim/systems/animals.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Cattle := preload("res://sim/systems/cattle.gd")   # 0.70: litters
const Combat := preload("res://sim/systems/combat.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Herds := preload("res://sim/systems/herds.gd")       # 0.70: herds huddle, flee or stand; wolves choose
const Slumber := preload("res://sim/systems/slumber.gd")   # 0.70: they sleep at night

const FAR_FROM_PLACES := 45   # tiles from any place's area a herd is set down (CLAIM_WITHIN is 40)
const HERDS_APART := 24       # tiles between the grounds of two herds
const BESIDE_WITHIN := 3      # tiles to the `beside_tag` (rock for goats, meadow for hens)
const TRIES := 400            # random tiles looked at for a herd's ground
const WINTER_FLOOR := 25.0    # food never falls below this: out of season it browses
const WINTER_DROP := 15.0     # food lost a day it can't graze
const YOUNG_LOSS := 1.5       # the young are likelier lost to the winter
const HARD_SKY := ["snow", "storm"]
const TAME_WARY := 0.1        # a feral one is warier than a stray from a pen (Livestock.tame_chance)
const MARK := "ferals"        # on the homestead entity's ai: the herds were placed
const MARK_KINDS := "feral_kinds"   # 0.54: ...of these kinds (a list of words)
const KINDS_048 := ["goat", "hen"]  # the kinds a world marked before 0.54 had placed
const NONE := {}
const NO_LIST := []


# --- what is what ---------------------------------------------------------------------------

static func is_feral(e) -> bool:
	return e != null and e.kind == "animal" and int(e.owner) < 0 and e.persistent and e.ai.has("range")


## The feral block of a kind ({} if it has none).
static func block(defs, kind: String) -> Dictionary:
	return defs.get_def("animals", kind).get("livestock", NONE).get("feral", NONE)


## The kinds that go feral, in the data's order.
static func kinds(defs) -> Array:
	var out := []
	for id in defs.ids("animals"):
		if not block(defs, id).is_empty():
			out.append(id)
	return out


static func feral_name(defs, kind: String) -> String:
	return "Feral " + Livestock.label(defs, kind)


## Where its herd keeps to.
static func centre(e) -> Vector2i:
	var r: Array = e.ai.get("range", NO_LIST)
	return Vector2i(int(r[0]), int(r[1])) if r.size() == 2 else (e.pos if e.pos != null else Vector2i.ZERO)


## The living feral animals: kind -> herd id -> [animals], each list in id order.
static func herds(world) -> Dictionary:
	var out := {}
	for id in world.entity_ids():
		var e = world.entities[id]
		if not e.alive or not is_feral(e):
			continue
		if not out.has(e.animal):
			out[e.animal] = {}
		var h: int = int(e.ai.get("herd", e.id))
		if not out[e.animal].has(h):
			out[e.animal][h] = []
		out[e.animal][h].append(e)
	return out


## Living feral animals of every kind (the census, the tests).
static func count(world) -> int:
	var n := 0
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.alive and is_feral(e):
			n += 1
	return n


# --- placing herds -----------------------------------------------------------------------

## A world founded, or an older one loaded, gets each kind's herds, once.
static func populate(world, defs) -> void:
	var home = world.entities.get(world.homestead)
	if home == null:
		return
	# 0.54: the kinds placed, so a kind that goes feral later (sheep) still comes to an older
	# world once: a world marked before 0.54 had its goats' and hens' herds placed.
	var done: Array = home.ai.get(MARK_KINDS, KINDS_048) if home.ai.has(MARK) else NO_LIST
	# 0.70: in the data's order (goat, hen, sheep, then cow, pig), so a kind added later takes the
	# ground that is left and the older kinds' herds are placed as they always were
	var todo: Array = defs.listed("animals").filter(func(k): return not block(defs, k).is_empty() and not k in done)
	if home.ai.has(MARK) and todo.is_empty():
		return
	home.ai[MARK] = 1
	var placed: Array = done.duplicate()
	for k in todo:
		placed.append(k)
	placed.sort()
	home.ai[MARK_KINDS] = placed
	var all := herds(world)
	var count_new := 0
	for kind in todo:
		var have: int = all.get(kind, NONE).size()
		for i in maxi(0, herds_for(world, block(defs, kind)) - have):
			count_new += place_herd(world, defs, kind).size()
	if count_new > 0:
		world.record("ferals_came", [], {"count": count_new})


## 0.56: how many herds of a kind the land holds: the data's `herds` for every 384 x 320 tiles
## of map (the map they were sized on), so a map four times the size has four times the herds.
## An older world on the grown map is not given them at once: `appears_per_day` brings them, a
## herd now and then, as it brings back herds that die out.
const HERDS_PER_TILES := 122880

static func herds_for(world, fb: Dictionary) -> int:
	return roundi(float(fb.herds) * float(world.map.width * world.map.height) / HERDS_PER_TILES)


## A new herd of a kind on fresh ground: [animals] (none if no ground was found).
static func place_herd(world, defs, kind: String) -> Array:
	var fb := block(defs, kind)
	var spot := _ground(world, defs, kind, fb)
	if spot.x < 0:
		return []
	var n: int = world.rng.randi_range(int(fb.herd[0]), int(fb.herd[1]))
	var made := []
	var hid := -1
	for p in Animals._tiles_around(world, spot, n, String(fb.terrain_tag)):
		var e = _feral_at(world, defs, kind, p, spot, hid)
		hid = int(e.ai.herd)   # the first one's id names the herd
		made.append(e)
	return made


## One feral animal: `herd` -1 starts a herd of its own (its own id).
static func _feral_at(world, defs, kind: String, pos: Vector2i, ground: Vector2i, herd: int):
	var e = Animals.spawn_at(world, defs, kind, pos)
	e.persistent = true
	e.owner = -1
	e.name = feral_name(defs, kind)
	e.needs["food"] = 100.0
	e.ai["range"] = [ground.x, ground.y]
	e.ai["herd"] = e.id if herd < 0 else herd
	var pc = world.pc_entity()
	var r := float(defs.config.tiers.bubble_radius)
	e.tier = 1 if (pc != null and pc.pos != null and not world.skipping and (Vector2(pos) - Vector2(pc.pos)).length() <= r) else 2
	return e


## Ground for a herd: a walkable tile of the kind's terrain tag with nothing built on it, at
## least FAR_FROM_PLACES from every place, out of the player's sight (beyond the bubble), at
## least HERDS_APART from another herd's ground, within BESIDE_WITHIN of the beside tag (for
## the first two thirds of the tries), and reachable from the map's spawn. (-1, -1) if none.
static func _ground(world, defs, kind: String, fb: Dictionary) -> Vector2i:
	world._defs = defs
	var tag := String(fb.terrain_tag)
	var beside := String(fb.get("beside_tag", ""))
	var pc = world.pc_entity()
	var away: float = float(defs.config.tiers.bubble_radius) + float(defs.config.tiers.hysteresis)
	var others := []
	for k in herds(world).values():
		for h in k.values():
			others.append(centre(h[0]))
	var w: int = world.map.width
	var hgt: int = world.map.height
	for i in TRIES:
		var p := Vector2i(world.rng.randi_range(1, w - 2), world.rng.randi_range(1, hgt - 2))
		if not world.map.walkable(p) or not world.map.has_tag(p, tag) or world.structure_at(p) != null:
			continue
		if near_a_place(world, p, FAR_FROM_PLACES):
			continue
		if pc != null and pc.pos != null and (Vector2(p) - Vector2(pc.pos)).length() <= away:
			continue
		if others.any(func(o): return Combat.dist(o, p) < HERDS_APART):
			continue
		if beside != "" and i < TRIES * 2 / 3 and not _beside(world, p, beside):
			continue
		if not world.map.reached_from_spawn(p):
			continue   # (an island of meadow nobody could walk to; 0.56: the map's fill, not a route search a try)
		return p
	return Vector2i(-1, -1)


static func near_a_place(world, p: Vector2i, within: int) -> bool:
	for place in world.map.places:
		if Livestock._dist_to(place.area, p) < within:
			return true
	return false


static func _beside(world, p: Vector2i, tag: String) -> bool:
	for dy in range(-BESIDE_WITHIN, BESIDE_WITHIN + 1):
		for dx in range(-BESIDE_WITHIN, BESIDE_WITHIN + 1):
			var q := p + Vector2i(dx, dy)
			if world.map.in_bounds(q) and world.map.has_tag(q, tag):
				return true
	return false


# --- 1.6: one that strays (stray_walks_off) ---------------------------------------------------
## The designer, beside three cows: "if one of them is going to stray it would be nice if the game gave me an
## opportunity to do something about it - like have the cow physically wander off and have me tame it again...
## resources just vanishing". A loose animal out past its home's outskirts, with none of its household by it, may
## stray in the night (Livestock.day_change). It is nobody's then, and gone wild: it walks away from home to
## ground of its own (`ai.range`, by its own minute; a kind's herd with ground near there takes it in), keeps its
## name and age, and is tamed again as any stray is, no warier for a feral one's years (`ai.strayed`, the place it
## was kept at). Any household with a pen may claim it, its own too (Livestock.claim_strays).
##
## Driven by: company and grazing: nobody of its own by it, it goes where the grass and its kind are.
## Over-optimised: beasts left loose to save on pens go to whoever is near with one.
## Ties and cost: the ferals' minute and day, taming, claims, and word of herds; a few tiles looked at, once,
## for the one that strays, and the household looked over for one that is out loose at midnight.
const KEEPER_NEAR := 8        # tiles: with one of its household this near, it stays

static func kept_company(world, place_id: String, a) -> bool:
	for m in Lazy.l("res://sim/systems/places.gd").members(world, place_id):
		if m.kind == "person" and m.alive and m.pos != null and Combat.dist(m.pos, a.pos) <= KEEPER_NEAR:
			return true
	return false


## `a`, of `place_id`, goes wild from where it is; where to (its new ground).
static func wander_off(world, defs, a, place_id: String) -> Vector2i:
	Combat.leave_combat(world, a)
	var to := _stray_ground(world, defs, a, place_id)
	var keep := {}
	for k in ["yielded_day", "grown_at", "named"]:   # (as Livestock._lead_away)
		if a.ai.has(k):
			keep[k] = a.ai[k]
	var herd: int = a.id
	var all: Dictionary = herds(world).get(a.animal, NONE)
	var ids: Array = all.keys()
	ids.sort()
	for hid in ids:
		var c := centre(all[hid][0])
		if Combat.dist(c, a.pos) <= int(block(defs, a.animal).get("range", 6)) * 3 and all[hid].size() < int(block(defs, a.animal).get("max_herd", 1)):
			herd = int(hid)
			to = c
			break
	a.owner = -1
	a.persistent = true
	a.action = null
	a.t2 = {}
	a.ai = keep
	a.ai["range"] = [to.x, to.y]
	a.ai["herd"] = herd
	a.ai["strayed"] = place_id
	var wild: bool = not block(defs, a.animal).is_empty()
	if not wild:   # a cat: a stray one, as those that come for the mice (systems/vermin.gd)
		a.needs["food"] = 100.0   # (it feeds itself out there: a stray's food isn't counted)
		a.ai["stray_at"] = place_id
		a.ai["stray_until"] = world.time + int(defs.config.get("vermin", NONE).get("cat_leaves_days", 10)) * Clock.DAY
	if not a.ai.has("named"):
		a.name = feral_name(defs, a.animal) if wild else "Stray " + Livestock.label(defs, a.animal)
	return to


## Away from home, two ranges and a half off (within three, or its minute would settle it where it stands),
## on open ground outside any village; nearer in, or to one side, where there's none; else where it is.
static func _stray_ground(world, defs, a, place_id: String) -> Vector2i:
	var rng := int(block(defs, a.animal).get("range", 6))
	var area: Rect2i = Lazy.l("res://sim/systems/places.gd").area(world, place_id)
	var way := Vector2(a.pos - (area.position + area.size / 2))
	way = way.normalized() if way.length() > 0.5 else Vector2.UP
	for d in [2.5, 2.0, 1.5]:
		for turn in [0, 1, -1, 2, -2, 3, -3]:
			var t: Vector2i = a.pos + Vector2i((way.rotated(turn * PI / 6.0) * rng * float(d)).round())
			if world.map.in_bounds(t) and world.map.walkable(t) and world.structure_at(t) == null and not near_a_place(world, t, 1):
				return t
	return a.pos


# --- the minute (in the bubble) -------------------------------------------------------------

## Once a game minute in the bubble (Animals.ai_tick hands it over before any hunger: a feral
## one's food changes once a day). Out of a fight: to anyone within sight with its feed in
## their pack, stopping beside them; else back toward its ground when it has strayed past its
## range (or, led far off and left, it takes new ground where it is); else a wander.
static func ai_tick(world, defs, e) -> void:
	if not e.combat.is_empty() or e.pos == null:
		return
	var d: Dictionary = defs.get_def("animals", e.animal)
	var tiles: int = Animals.tiles_a_minute(d)   # (0.50.3: its pace going about)
	# 0.70 (systems/herds.gd, slumber.gd): it keeps close to its herd (closer at night, in the cold,
	# under threat), sleeps once huddled at night, and bolts from a hunting beast it sees.
	var hc: Vector2i = Herds.centre(world, e)
	var r: int = Herds.radius(world, defs, e)
	var huddled: bool = Combat.dist(e.pos, hc) <= r
	if Slumber.settle(world, defs, e, huddled):
		return   # asleep (or lying down): still
	var hunter = Herds.hunter_near(world, defs, e, int(d.sight))
	if hunter != null:
		Herds.alert(world, e)
		Animals._run_from(world, e, hunter.pos, tiles)
		return
	if e.ai.has(HAD_ENOUGH) and _going_back(world, defs, e, tiles):   # 1.5: it followed someone far enough
		return
	var lure = lured_by(world, defs, e, int(d.sight))
	if lure != null and Combat.dist(e.pos, centre(e)) >= int(block(defs, e.animal).get("range", 6)) + FOLLOW:
		e.ai[HAD_ENOUGH] = world.time + LEFT_ALONE
		_going_back(world, defs, e, tiles)
		return
	if lure != null:
		Livestock._toward(world, e, lure.pos, tiles, 1)
		return
	if e.ai.has("patch") and Lazy.l("res://sim/systems/strays.gd").tick(world, defs, e, tiles):   # 0.96: a fed stray cat keeps to where it was fed, and raids a store for meat or fish (systems/strays.gd)
		return
	if not huddled:
		_step_toward(world, e, hc, tiles)
		return
	var fb := block(defs, e.animal)
	var c := centre(e)
	var far := Combat.dist(e.pos, c)
	var rng: int = int(fb.get("range", 6))
	if far > rng * 3:
		e.ai["range"] = [e.pos.x, e.pos.y]   # led away and left: this is its ground now
	elif far > rng:
		_step_toward(world, e, c, tiles)
		return
	if r < DAY_WANDER_R:
		return   # 0.70: huddled close (the cold, the dark, a threat): it stays put
	Animals._wander(world, e, tiles)


const DAY_WANDER_R := 3   # 0.70: a herd kept tighter than this doesn't amble


## 1.5 (ferals_turn_back; the designer, with hay in the pack: "they never leave me alone, they follow me around
## forever, they need to follow me for a certain number of tiles and then go back to where they were
## grazing"): one follows its feed FOLLOW tiles past its ground, then goes back to it, and no feed draws it
## until it is home and LEFT_ALONE has passed (`ai.had_enough`, a time). Every kind gone wild, stray cats too.
const FOLLOW := 10
const LEFT_ALONE := 6 * 3600
const HAD_ENOUGH := "had_enough"

## Its minute while it has had enough: true while it is on its way back.
static func _going_back(world, defs, e, tiles: int) -> bool:
	var far := Combat.dist(e.pos, centre(e))
	var rng: int = int(block(defs, e.animal).get("range", 6))
	if far > rng * 3 or far <= rng:   # (dragged right off its ground, before 1.5: it settles where it is, as below)
		if world.time >= int(e.ai[HAD_ENOUGH]):
			e.ai.erase(HAD_ENOUGH)
		return false
	Livestock._toward(world, e, centre(e), tiles, 0)
	return true


## The nearest person in the bubble within `sight` carrying what this kind eats, or null.
static func lured_by(world, defs, e, sight: int):
	if e.ai.has(HAD_ENOUGH):
		return null
	var best = null
	var best_d := 1 << 30
	for o in world.living_people():
		if o.pos == null or o.tier != 1 or not o.alive:
			continue
		var dd := Combat.dist(o.pos, e.pos)
		if dd > sight or dd >= best_d:
			continue
		if Livestock.lure_process(defs, e.animal, [o.inventory]) == "":
			continue
		best = o
		best_d = dd
	return best


## A few steps straight toward a tile, as the ground allows (no route: cheap, and it is only
## ever a few tiles back to its ground).
static func _step_toward(world, e, to: Vector2i, tiles: int) -> void:
	for i in tiles:
		var best: Vector2i = e.pos
		var best_d := Combat.way_dist(e.pos, to)
		for s in Combat.WAYS:   # 0.91.1: four ways
			var p: Vector2i = e.pos + s
			if not world.map.walkable(p) or world.structure_at(p) != null:
				continue
			var dd := Combat.way_dist(p, to)
			if dd < best_d:
				best = p
				best_d = dd
		if best == e.pos:
			return
		Animals.go(e, best)   # 0.50.3: a step at a time (Animals.ai_tick spreads them over the minute)


# --- the day --------------------------------------------------------------------------------

## 1.2 (feral_wolves): how many the wolves have taken from herds out of sight since the start (the
## checks count it; not saved, not read by the sim).
static var wolf_kills := 0
const OFF_SEASON_WOLVES := 0.5

## Once a day for every feral animal, in either tier (see the head of the file).
static func day(world, defs) -> void:
	if Features.off.has("feral herds"):
		return
	var ks := kinds(defs)
	if ks.is_empty():
		return
	var cal: Dictionary = defs.config.calendar
	var season := Clock.season(world.time, cal)
	var hard: bool = Weather.sky(world, defs) in HARD_SKY
	var wolves := _wolves_about(defs, season)
	var all := herds(world)
	for kind in ks:
		var fb := block(defs, kind)
		var ld := Livestock.block_of(defs, kind)
		var grazes: bool = season in ld.get("grazes", NO_LIST)
		var breeds: bool = season in ld.get("breeds", NONE).get("seasons", ld.get("hatches", NONE).get("seasons", NO_LIST))
		var by_herd: Dictionary = all.get(kind, {})
		var ids: Array = by_herd.keys()
		ids.sort()
		var standing := 0
		for hid in ids:
			var herd: Array = by_herd[hid]
			for a in herd.duplicate():
				if world.skipping and a.tier == 1:   # the years pass with nobody about: away like the rest
					Combat.leave_combat(world, a)
					a.tier = 2
					a.action = null
					a.t2 = {}
				_grow(world, defs, a)
				if grazes:
					a.needs["food"] = 100.0
					continue
				a.needs["food"] = maxf(WINTER_FLOOR, float(a.needs.get("food", 100.0)) - WINTER_DROP)
				var loss: float = float(fb.winter_loss_per_day) * (2.0 if hard else 1.0) * (YOUNG_LOSS if Livestock.young(world, a) else 1.0)
				if world.rng.randf() < loss:
					_die(world, a, "cold")
					herd.erase(a)
			if not herd.is_empty() and herd.all(func(a): return a.tier == 2):
				# 0.70 (systems/herds.gd): a lone one is taken oftener than a big huddled herd, a kind
				# that stands at bay seldom; and the herd that lost one moves off to new ground.
				# 1.2 (feral_wolves): the packs are about all year out in the wilds, fewer out of their
				# season (OFF_SEASON_WOLVES), and a herd grown past its start draws them (Herds.CROWD_MULT).
				var wm: float = Herds.wolf_mult(world, defs, herd, int(fb.herd[1])) * (1.0 if wolves else OFF_SEASON_WOLVES)
				if world.rng.randf() < float(fb.wolf_loss_per_day) * wm:
					var prey = herd[herd.size() - 1]   # the youngest (the newest id)
					_die(world, prey, "wolves")
					herd.erase(prey)
					wolf_kills += 1
					if not herd.is_empty():
						_flee_ground(world, defs, kind, herd)
			if not herd.is_empty() and herd.all(func(a): return a.tier == 2):
				Herds.huddle_away(world, defs, herd, String(fb.terrain_tag), centre(herd[0]), int(fb.get("range", 6)))   # 0.70: out of sight, together
			if breeds and herd.size() >= 2 and herd.size() < int(fb.max_herd):
				var grown := herd.filter(func(a): return not Livestock.young(world, a))
				if grown.size() >= 2 and world.rng.randf() < float(fb.young_per_day):
					_young(world, defs, kind, herd, int(hid))
			if herd.size() > 1 or (not herd.is_empty() and not herd[0].ai.has("strayed")):   # (1.6: a strayed one alone is no herd: the kind may still come)
				standing += 1
		if standing < herds_for(world, fb) and world.rng.randf() < float(fb.appears_per_day):
			var made := place_herd(world, defs, kind)
			if not made.is_empty():
				world.record("ferals_came", [], {"animal": kind, "count": made.size(), "x": made[0].pos.x, "y": made[0].pos.y})


## 0.70: once a game hour (Sim), every herd out of sight: huddled about its first for the hour
## (close at night, closer in the cold), asleep or awake by the clock. No draws.
static func hour(world, defs) -> void:
	var left := hour_herds(world, defs)
	while not left.is_empty():
		hour_herd(world, defs, left)


## 0.72.1 (speed): the hour a herd at a time (Sim._phase, a frame's worth at a time, nothing else
## done in between): the herds as the hour finds them, in `hour`'s order, [kind, herd] each...
static func hour_herds(world, defs) -> Array:
	if Features.off.has("feral herds"):
		return []
	var out := []
	var all := herds(world)
	if all.is_empty():
		return out
	for kind in kinds(defs):
		var by_herd: Dictionary = all.get(kind, NONE)
		var ids: Array = by_herd.keys()
		ids.sort()
		for hid in ids:
			out.append([kind, by_herd[hid]])
	out.reverse()   # (taken from the back)
	return out


## ...and the next of them, taken off `left`: away, it huddles where it is.
static func hour_herd(world, defs, left: Array) -> void:
	var kh: Array = left.pop_back()
	var herd: Array = kh[1]
	if herd.all(func(a): return a.tier == 2):
		var fb := block(defs, String(kh[0]))
		Herds.huddle_away(world, defs, herd, String(fb.terrain_tag), centre(herd[0]), int(fb.get("range", 6)))


## 0.70: a herd that lost one to wolves out of sight moves off: its ground a range away, in a
## direction drawn, where the kind's ground is and no place is near; else it stays.
const FLEE_TRIES := 8

static func _flee_ground(world, defs, kind: String, herd: Array) -> void:
	var fb := block(defs, kind)
	var c := centre(herd[0])
	var r: int = int(fb.get("range", 6))
	var start: int = world.rng.randi_range(0, Combat.STEPS.size() - 1)
	for i in FLEE_TRIES:
		var s: Vector2i = Combat.STEPS[(start + i) % Combat.STEPS.size()]
		var p: Vector2i = c + s * r
		if not world.map.in_bounds(p) or not world.map.walkable(p) or not world.map.has_tag(p, String(fb.terrain_tag)) or world.structure_at(p) != null:
			continue
		if near_a_place(world, p, FAR_FROM_PLACES):
			continue
		for a in herd:
			a.ai["range"] = [p.x, p.y]
		Herds.huddle_away(world, defs, herd, String(fb.terrain_tag), p, 0)
		return


## Wolves are about this season (a hostile kind's spawn seasons include it).
static func _wolves_about(defs, season: String) -> bool:
	for id in defs.ids("animals"):
		var d: Dictionary = defs.get_def("animals", id)
		if bool(d.get("hostile", false)) and d.has("spawn") and season in d.spawn.get("seasons", NO_LIST):
			return true
	return false


## Grown up: its wild name back.
static func _grow(world, defs, a) -> void:
	if a.ai.has("grown_at") and not Livestock.young(world, a):
		a.ai.erase("grown_at")
		a.name = feral_name(defs, a.animal)


## A kid or a chick beside the first of the herd, on the herd's ground, in the herd's tier.
static func _young(world, defs, kind: String, herd: Array, hid: int) -> void:
	var parent = herd[0]
	var spot: Vector2i = parent.pos
	var tiles := Animals._tiles_around(world, parent.pos, 2, String(block(defs, kind).terrain_tag))
	if tiles.size() > 1:
		spot = tiles[1]
	var n: int = mini(Cattle.litter(world, Livestock.block_of(defs, kind)), int(block(defs, kind).max_herd) - herd.size())   # 0.70: a pig's litter
	for i in maxi(1, n):
		var kid = _feral_at(world, defs, kind, spot, centre(parent), hid)
		kid.tier = parent.tier
		Livestock._newborn(world, defs, kid)
		herd.append(kid)


## Dead of the winter or taken by wolves. Out of the player's sight (or while the years are
## skipped) it is simply gone; in sight it lies a day, like any carcass (Animals.purge).
static func _die(world, a, cause: String) -> void:
	Combat.leave_combat(world, a)
	if a.tier != 1 or world.skipping:
		Animals.remove(world, a)
		return
	a.alive = false
	a.action = null
	a.died = world.time
	a.cause = cause


# --- words (the screen) ---------------------------------------------------------------------

## What the screen says of a feral animal: nobody's, shy or come to hand, how to win it over.
static func words(world, defs, e, pc) -> String:
	var foods: String = Livestock.food_words(defs, e.animal)   # (0.64: "a, b or c")
	var bait := foods if foods != "" else "its food"
	var near: bool = pc != null and lured_by(world, defs, e, int(defs.get_def("animals", e.animal).sight)) == pc
	var first := "Gone wild: nobody's. It keeps to its own ground out here with its herd."
	if e.ai.has("strayed"):   # 1.6 (stray_walks_off)
		first = "Strayed from %s, and nobody's now." % Lazy.l("res://sim/systems/places.gd").label(world, String(e.ai.strayed))
	if e.ai.has(HAD_ENOUGH):
		return first + " It has followed the food as far as it will for now."
	if near:
		return first + " It has smelt the %s in your pack and comes to you." % bait
	return first + " Carry %s and it comes to you; tamed, it follows you home." % bait
