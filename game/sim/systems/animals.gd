extends RefCounted
## Wild animals (design 4.2.2: nature is the dominant threat). Animals are ephemeral
## entities (kind "animal", persistent false) that appear in the bubble by their
## definition's spawn table, live by a small AI (wander; prey runs from people; hunters
## hunt when hungry) and are forgotten when they're left behind, wander off, or have been
## dead a day. Fighting them is Combat's.
##
## Only hunger is simulated (needs.food): it drains over food_need_hours, a kill fills it.
## Out of a fight an animal thinks once a minute and goes up to 60 / roam_seconds tiles (no
## walk action, so idle time stays skippable). 0.50.3 (playtest: "rabbits and deer teleport"):
## those tiles are taken a step at a time over the minute (`ai.trail`, `step_tick`), never
## more than one a step, and the map draws each step (`ai.step_from`, `step_at`, `step_pace`). In a
## fight Combat moves it a step at a time at its walk_seconds.

const Lazy := preload("res://sim/core/lazy.gd")   # 0.32+: cached script lookups
const Features := preload("res://sim/core/features.gd")   # 0.79 (costs079): tools only, empty in play
const Clock := preload("res://sim/core/clock.gd")
const Entity := preload("res://sim/state/entity.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Livestock := preload("res://sim/systems/livestock.gd")   # kept animals (slice 5): owned by a place, their own minute

## At most this many wild animals alive at once (kept ones don't count). 0.48 (playtest: "the
## map is pretty dead"): hunters and prey have a cap each, so a wolf pack no longer keeps the
## deer away (the six were shared); a kind's `spawn.max_alive` caps it within its side.
## Companions and feral livestock (systems/feral.gd) are persistent and count in neither.
const MAX_HOSTILE := 6
const MAX_PREY := 8
const MAX_ALIVE := MAX_HOSTILE + MAX_PREY
## A living animal this long in the world, out of a fight and this far (x its sight) from
## the player, has wandered out of the story.
const WANDERS_OFF_AFTER := Clock.DAY
const WANDERS_OFF_BEYOND_SIGHTS := 2
## Hungry hunters smell prey this far (x sight) and prowl toward it; they attack within sight.
const SCENT_SIGHTS := 3
const WANDER_CHANCE := 0.3
## 0.50.3 (playtest: "no teleporting"): animals come into the world out of the player's sight: not
## within this many tiles across and up or down of them (a portrait phone's view at the usual
## zoom, about 13 x 28 tiles, and a margin), whatever the kind's min_distance allows.
const UNSEEN_DX := 9
const UNSEEN_DY := 17
const NO_LIST := []


# --- the hour -----------------------------------------------------------------------------

## Once a game hour (Sim): the forgotten go, then new animals may come.
static func hour_tick(world, defs) -> void:
	purge(world, defs)
	spawn_tick(world, defs)
	Lazy.l("res://sim/systems/wildlife.gd").browsers_hour(world, defs)   # 0.94: rabbits and deer come to the young plantings


## 0.72.1 (speed): the threat multiplier spawn_tick asks for (9-10 ms, the player's home's strength
## and prosperity), worked out a frame ahead of it, after `purge` (Sim._phase: nothing else done in
## between), when spawn_tick will ask. What it reads (people, their gear, the home's stores and
## buildings, its kept animals) no pack spawn_tick makes first can change, so it is the same answer.
static var _held_mult := -1.0


static func spawn_ahead(world, defs) -> void:
	_held_mult = -1.0
	if world.skipping or Features.off.has("wild animals"):
		return
	var pc = world.pc_entity()
	if not pc.alive or pc.pos == null:
		return
	var season := Clock.season(world.time, defs.config.calendar)
	for aid in defs.ids("animals"):
		var d: Dictionary = defs.get_def("animals", aid)
		if d.has("spawn") and season in d.spawn.seasons and bool(d.get("hostile", false)):
			_held_mult = threat_mult(world, defs)
			return


## Dead a day, left outside the bubble, or wandered off: removed. Nothing they carry (they
## carry nothing); combat references to them are cleared.
static func purge(world, defs) -> void:
	var pc = world.pc_entity()
	var reach: int = int(defs.config.tiers.bubble_radius) + int(defs.config.tiers.hysteresis)
	for id in world.entity_ids().duplicate():
		var e = world.entities[id]
		if e.kind != "animal":
			continue
		if e.ai.has("snared"):   # 0.96: a rabbit a snare took (systems/snares.gd: the snare holds it)
			remove(world, e)
			continue
		if not e.alive and e.ai.has(BURY):   # 0.91.1: a kill its hunter buries (left over from a turn not had)
			bury_kill(world, defs, e)
			continue
		if Livestock.is_kept(e):  # livestock (slice 5): kept for good; only a carcass goes (0.91.1: as it rots, by its size)
			if not e.alive and world.time - int(e.died) >= rots_after(defs, e):
				remove(world, e)
			continue
		var gone := false
		if not e.alive:
			gone = world.time - int(e.died) >= rots_after(defs, e)   # (0.91.1: a rabbit in hours, a cow within the day)
		elif e.persistent:
			gone = false   # 0.31: a companion stays while the bond lasts
		elif pc.pos == null or Combat.dist(e.pos, pc.pos) > reach:
			gone = true
		elif e.combat.is_empty() and e.ai.has("leaving"):   # 0.35: driven off, and out of everyone's sight
			gone = _nearest_person(world, e, int(defs.get_def("animals", e.animal).sight), false) == null
		elif e.combat.is_empty() and world.time - int(e.born) >= WANDERS_OFF_AFTER:
			var sight := int(defs.get_def("animals", e.animal).sight)
			gone = Combat.dist(e.pos, pc.pos) > sight * WANDERS_OFF_BEYOND_SIGHTS
		if gone:
			remove(world, e)


# --- 0.91.1: carcasses rot, and some hunters bury their kill ------------------------------------
# The designer: carcasses lay about for a whole day whatever they were. A carcass goes as it rots,
# by the beast's size (its `strength`): small game (strength SMALL_GAME or less: a rabbit, a hen, a
# cat) in SMALL_HOURS, anything bigger ROT_HOURS_A_POINT an hour a point of strength, at least
# ROT_LEAST and within the day (a deer ~10 h, a wolf 18, a cow 22). Purge runs hourly, as before.
# A hunter of a village whose ways are the woods (Bent's theme `hunting` among its shown ways) or
# one who follows the Quiet (the dead and the land) or the Green (the wild) buries what they kill
# at once, no labour: the kill is marked (`BURY`, the hunter's id) at the drops, and buried at the
# carcass's next turn in the step (or the hour's purge), so nothing is taken out from under a
# fight's loop. Event `buried_animal` as a burial by hand records it, with `at_once`.
const SMALL_GAME := 3
const SMALL_HOURS := 3
const ROT_HOURS_A_POINT := 1.5
const ROT_LEAST := 6
const BURY := "bury_by"
const BURIERS_GODS := ["quiet", "green"]
const BURIERS_WAYS := "hunting"

## Seconds a carcass of `e`'s kind lies before it has rotted away.
static func rots_after(defs, e) -> int:
	var st := int(defs.get_def("animals", String(e.animal)).get("strength", 10))
	if st <= SMALL_GAME:
		return SMALL_HOURS * Clock.HOUR
	return int(clampf(float(st) * ROT_HOURS_A_POINT, float(ROT_LEAST), 24.0) * Clock.HOUR)


## Whether `who` buries their kill at once: the woods' ways at home, or the Quiet or the Green.
static func buries_kills(world, defs, who) -> bool:
	if who == null or who.kind != "person":
		return false
	if Lazy.l("res://sim/systems/gods.gd").of(who) in BURIERS_GODS:
		return true
	var home: String = Lazy.l("res://sim/systems/places.gd").home_id(world, who)
	return home != "" and BURIERS_WAYS in Lazy.l("res://sim/systems/bent.gd").top(world, defs, home)


## At the kill (Combat.drops): marks the carcass for its hunter to bury, if they're one who does.
static func mark_kill(world, defs, victim, killer) -> void:
	if victim.kind == "animal" and not Livestock.is_kept(victim) and buries_kills(world, defs, killer):
		victim.ai[BURY] = int(killer.id)


## The marked carcass buried by its hunter: event `buried_animal` (as Animals.bury), and gone.
static func bury_kill(world, defs, e) -> void:
	var by := int(e.ai.get(BURY, -1))
	world.record("buried_animal", [by] if world.entities.has(by) else [], {"animal": String(e.animal), "id": int(e.id), "kept": int(e.owner) >= 0, "at_once": true})
	remove(world, e)


## 0.50.3 (playtest: "should be able to bury animal corpses just to keep the screen tidy"): the
## dead animals on or beside `e`'s tile, in the bubble, nearest first (then by id).
static func carcasses_near(world, e) -> Array:
	var out := []
	if e == null or e.pos == null:
		return out
	for a in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone, as the test below keeps)
		if a.kind == "animal" and not a.alive and a.pos != null and a.tier == 1 and Combat.dist(a.pos, e.pos) <= 1:
			out.append(a)
	out.sort_custom(func(x, y):
		var dx: int = Combat.dist(x.pos, e.pos)
		var dy: int = Combat.dist(y.pos, e.pos)
		return dx < dy or (dx == dy and int(x.id) < int(y.id)))
	return out


## Why `e` can't bury anything here ("" if they can).
static func bury_refusal(world, _defs, e) -> String:
	if carcasses_near(world, e).is_empty():
		return "Nothing dead beside %s to bury." % e.name
	return ""


## The burial: the carcass (`target` if it lies within reach, else the nearest) is gone at
## once. A carcass holds nothing (its drops went to whoever killed it, at the kill, or there
## were none); whatever it was carrying is written off through the ledger (`remove`). Event
## `buried_animal`. Returns the id buried, or -1.
static func bury(world, defs, e, target := -1) -> int:
	var here := carcasses_near(world, e)
	if here.is_empty():
		return -1
	var a = here[0]
	for c in here:
		if int(c.id) == target:
			a = c
	var id: int = int(a.id)
	world.record("buried_animal", [e.id], {"animal": String(a.animal), "id": id, "kept": int(a.owner) >= 0})
	remove(world, a)
	return id


static func remove(world, e) -> void:
	Combat.leave_combat(world, e)
	for s in e.inventory:
		world.ledger_change(s.item, -int(s.qty))
	# 0.31: a stray that was fed, or a companion, holds opinions and bonds: they go with it.
	for k in world.opinions.keys():
		if k.x == e.id or k.y == e.id:
			world.opinions.erase(k)
	for b in world.bonds.duplicate():
		if int(b.a) == e.id or int(b.b) == e.id:
			world.bonds.erase(b)
			world.touch_bonds()
	world.entities.erase(e.id)
	world._ids_cache = []


## Every wild animal goes (the years are skipped: whatever was about is long gone). Kept
## animals (livestock, slice 5) stay: they live through the day step with their place.
static func clear(world) -> void:
	for id in world.entity_ids().duplicate():
		var e = world.entities[id]
		if e.kind == "animal" and not Livestock.is_kept(e) and not Lazy.l("res://sim/systems/feral.gd").is_feral(e):   # (0.48: feral herds live on)
			remove(world, e)


## Wild animals alive (the spawn cap): `side` "hostile" or "prey" counts one side only, `kind`
## one kind; kept ones, companions and feral livestock (persistent) aren't counted.
static func alive_count(world, side := "", kind := "") -> int:
	var n := 0
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind == "animal" and e.alive and not Livestock.is_kept(e) and not e.persistent:
			if side != "" and e.hostile != (side == "hostile"):
				continue
			if kind != "" and e.animal != kind:
				continue
			n += 1
	return n


## One roll per animal definition per hour at chance_per_day / 24, in season only, never
## while the years are being skipped, never past the caps. The roll is always made, so the
## RNG's stream doesn't depend on how many are about.
static func spawn_tick(world, defs) -> void:
	var held := _held_mult
	_held_mult = -1.0
	if world.skipping or Features.off.has("wild animals"):
		return
	var pc = world.pc_entity()
	if not pc.alive or pc.pos == null:
		return
	var season := Clock.season(world.time, defs.config.calendar)
	var tm := -1.0
	for aid in defs.ids("animals"):
		if not defs.get_def("animals", aid).has("spawn"):
			continue  # kept animals (livestock) are bought and bred, never found
		var sp: Dictionary = defs.get_def("animals", aid).spawn
		if not season in sp.seasons:
			continue
		var chance: float = float(sp.chance_per_day) / 24.0
		if bool(defs.get_def("animals", aid).get("hostile", false)):
			if tm < 0.0:
				tm = held if held >= 0.0 else threat_mult(world, defs)   # (0.72.1: spawn_ahead's)
			chance *= sqrt(tm)   # 0.46: packs come oftener near a strong home (the roll is made all the same)
		if world.rng.randf() >= chance:
			continue
		spawn_pack(world, defs, aid)


## 0.46: Threat.mult of the home the player is at (theirs, else the nearest village): wolves
## come in bigger packs and more of them about near a strong home (1 for a small one).
static func threat_mult(world, defs) -> float:
	var Threat = Lazy.l("res://sim/systems/threat.gd")
	return Threat.mult(world, defs, Threat.near_player(world))


## A pack (pack[0]..pack[1] of them, capped by its side's cap and its kind's) on a tile with the spawn's terrain
## tag inside the bubble and at least min_distance from the player character. Returns the
## animals made (none if no spot was found in a few dozen tries).
static func spawn_pack(world, defs, aid: String) -> Array:
	var d: Dictionary = defs.get_def("animals", aid)
	var sp: Dictionary = d.spawn
	var pc = world.pc_entity()
	var radius: int = int(defs.config.tiers.bubble_radius)
	var hostile := bool(d.get("hostile", false))
	var room: int = (MAX_HOSTILE if hostile else MAX_PREY) - alive_count(world, "hostile" if hostile else "prey")   # 0.48: a cap a side
	var n: int = world.rng.randi_range(int(d.pack[0]), int(d.pack[1]))
	if hostile:   # 0.46: a pack sized against the home it prowls near (systems/threat.gd)
		var tm := threat_mult(world, defs)
		if tm > 1.0:
			room += int(ceil(MAX_HOSTILE * (tm - 1.0)))
			n = Lazy.l("res://sim/systems/threat.gd").scaled(n, tm, int(d.pack[1]) * int(ceil(tm)))
	if sp.has("max_alive"):   # 0.48: and a cap a kind
		room = mini(room, int(sp.max_alive) - alive_count(world, "", aid))
	n = mini(n, room)
	if n <= 0:
		return []
	var spot := Vector2i(-1, -1)
	for i in 48:
		var p := Vector2i(pc.pos.x + world.rng.randi_range(-radius, radius), pc.pos.y + world.rng.randi_range(-radius, radius))
		if not world.map.walkable(p) or not world.map.has_tag(p, sp.terrain_tag) or world.structure_at(p) != null:
			continue
		var dd := Combat.dist(p, pc.pos)
		if dd < int(sp.min_distance) or dd > radius:
			continue
		if absi(p.x - pc.pos.x) < UNSEEN_DX and absi(p.y - pc.pos.y) < UNSEEN_DY:
			continue   # 0.50.3: not where the player would see it appear
		if hostile and Lazy.l("res://sim/systems/culture.gd").hunters_kept(world, p):
			continue   # 0.78: hunters don't come up in the inner half of a village's border (systems/culture.gd)
		spot = p
		break
	if spot.x < 0:
		return []
	n = Lazy.l("res://sim/systems/wildlife.gd").thin(world, defs, aid, spot, n)   # 0.57: as many as the land there holds
	if n <= 0:
		return []
	var made := []
	var tiles := _tiles_around(world, spot, n, sp.terrain_tag)
	for i in tiles.size():
		made.append(spawn_at(world, defs, aid, tiles[i]))
	if made.size() > 3 and bool(d.get("hostile", false)):
		for a in made:
			a.ai["pack"] = made.size()   # 0.46: a big pack hunts company it outnumbers (Combat.safe_from_animals)
	if made.size() > 1 and bool(d.get("hostile", false)):
		var ids := []
		for a in made:
			ids.append(int(a.id))
		for a in made:
			a.ai["mates"] = ids.duplicate()   # 0.92: a pack moves as one (`_with_pack`)
	if made.size() > 1 and not bool(d.get("hostile", false)) and not d.has("tames"):
		for a in made:
			a.ai["herd"] = made[0].id   # 0.70: prey that came together keeps together (systems/herds.gd)
	world.record("animals_came", [], {"animal": aid, "count": made.size(), "x": spot.x, "y": spot.y})
	return made


## Up to n walkable tiles with the tag at and around a spot (the spot first), in a fixed order.
static func _tiles_around(world, spot: Vector2i, n: int, tag: String) -> Array:
	var out := [spot]
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if out.size() >= n:
					return out
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = spot + Vector2i(dx, dy)
				if world.map.walkable(p) and world.map.has_tag(p, tag) and world.structure_at(p) == null:
					out.append(p)
	return out.slice(0, n)


## One animal of a kind at a tile (spawning, and the tools). Hunters arrive hungry-ish:
## food between 20 below and 30 above their hunting threshold, so some hunt at once and some
## in a few hours; prey arrive fed.
static func spawn_at(world, defs, aid: String, pos: Vector2i) -> Entity:
	var d: Dictionary = defs.get_def("animals", aid)
	var e := Entity.new()
	e.id = world.new_id()
	e.kind = "animal"
	e.name = String(d.get("stray_name", d.label))
	e.persistent = false
	e.born = world.time
	e.pos = pos
	e.animal = aid
	e.hostile = bool(d.hostile)
	e.colour = d.get("colour", "")
	e.hp = int(d.hp)
	e.hp_max = int(d.hp)
	e.attributes = {"strength": int(d.strength), "dexterity": int(d.dexterity), "willpower": int(d.willpower)}
	var below := float(d.hunts_when_hungry_below)
	if e.hostile and below > 0.0:
		e.needs["food"] = clampf(world.rng.randf_range(below - 20.0, below + 30.0), 1.0, 100.0)
	else:
		e.needs["food"] = 100.0
	e.tier = 1
	world.add(e)
	return e


# --- the minute ---------------------------------------------------------------------------

## Once a game minute for each living animal in the bubble. Hunger first; then, unless
## Combat has it, its own business: prey runs from people, hunters hunt or prowl when
## hungry, and otherwise it wanders.
static func ai_tick(world, defs, e) -> void:
	# 0.50.3: the minute's moving is worked out at once, as before, then taken a step at a time
	var start = begin_moves(e)
	_think(world, defs, e)
	end_moves(world, e, start)


## 0.50.3: a minute's going begins (every mover's tiles then go through `go`); returns where it
## stood. Also the risen dead's minute (Undead.tick), who move by the same steps.
static func begin_moves(e):
	e.ai.erase("step_from")
	e.ai.erase("step_at")
	e.ai.erase("step_pace")
	e.ai["trail"] = []
	return e.pos


static func end_moves(world, e, start) -> void:
	_spread(world, e, start)


## Out of a fight, the tiles of a minute's going (60 / roam_seconds; a wander may take fewer).
## 0.50.3: `roam_seconds` (data) is the pace it goes about at; walk_seconds stays its pace in a
## fight. Without it, walk_seconds as before.
static func tiles_a_minute(d: Dictionary, e = null) -> int:
	return maxi(1, int(floor(60.0 / (float(d.get("roam_seconds", d.walk_seconds)) * wound_slow(e)))))


## 0.99 (wounded_game_slow; the designer: "For hunting - wounded animals should move slower"): a
## beast's time a tile x this, by the share of its HP lost: up to 1 + WOUND_SLOW (half pace near death).
const WOUND_SLOW := 1.0

static func wound_slow(e) -> float:
	if e == null or e.kind != "animal" or int(e.hp_max) <= 0:
		return 1.0
	return 1.0 + WOUND_SLOW * clampf(1.0 - float(e.hp) / float(e.hp_max), 0.0, 1.0)


## A step of a minute's going (every mover out of a fight takes its tiles through here): the
## tile is listed when the minute's trail is being kept, and the animal stands on it meanwhile,
## so the rest of the minute's thinking goes on from there as it always did.
static func go(e, p: Vector2i) -> void:
	e.pos = p
	var t = e.ai.get("trail")
	if t is Array:
		t.append([p.x, p.y])


## After the minute's thinking: the animal stands on the first tile of its going (from where
## it stood), the rest wait in `ai.trail` for their ticks, spread evenly over the minute.
static func _spread(world, e, start) -> void:
	var t = e.ai.get("trail")
	e.ai.erase("trail")
	var hint := int(e.ai.get("step_hint", 0))   # a mover's own glide for a lone step (a penned animal's unhurried one)
	e.ai.erase("step_hint")
	if not (t is Array) or t.is_empty() or start == null or e.pos == null or not e.alive:
		return
	e.pos = Vector2i(int(t[0][0]), int(t[0][1]))
	var pace: int = maxi(TICK, int(Clock.MINUTE / t.size()) / TICK * TICK)
	if hint > 0 and t.size() == 1:
		pace = clampi(hint / TICK * TICK, TICK, Clock.MINUTE)
	e.ai["step_from"] = [start.x, start.y]
	e.ai["step_at"] = world.time
	e.ai["step_pace"] = pace
	if t.size() > 1:
		e.ai["trail"] = t.slice(1)
		if world._trails != null:
			world._trails[e.id] = true   # 0.72.1: for catch_up


const TICK := 5   # (Sim.TICK: the steps of a minute's going fall on ticks)


## Between minutes (Sim): the next step of the minute's going once its pace has passed. A
## step that no longer joins on (a fight, a tier move, the ground built on) ends the going.
static func step_tick(world, e) -> void:
	var t = e.ai.get("trail")
	if not (t is Array) or t.is_empty() or not e.alive or e.pos == null or not e.combat.is_empty() or e.tier != 1:
		e.ai.erase("trail")
		return
	if world.time < int(e.ai.get("step_at", 0)) + int(e.ai.get("step_pace", Clock.MINUTE)):
		return
	_take_step(world, e, t)


## The minute's start (Sim.step_begin), before anyone's turn: steps of the last minute's going
## that ticks skipped (nobody was ticking) are taken now, all of them, so every run, skipped or
## ticked, has each animal where its minute took it. A ticked run has taken them all already.
static func catch_up(world) -> void:
	# 0.72.1 (speed: every minute it looked at all ~340 entities for the few with a trail): the
	# entities that may have one are kept on the world (`_trails`: every trail is laid by _spread,
	# which notes it; the first look after a load finds those the save brought), taken in id order
	# as before, and forgotten once their trail is gone.
	if world._trails == null:
		world._trails = {}
		for id in world.entity_ids():
			if world.entities[id].ai.has("trail"):
				world._trails[id] = true
	if world._trails.is_empty():
		return
	var ids: Array = world._trails.keys()
	ids.sort()
	for id in ids:
		var e = world.entities.get(id)
		if e == null or not e.ai.has("trail"):
			world._trails.erase(id)
			continue
		var t = e.ai.trail
		if not (t is Array) or not e.alive or e.pos == null or not e.combat.is_empty() or e.tier != 1:
			e.ai.erase("trail")
			continue
		while e.ai.has("trail"):
			_take_step(world, e, t)
		world._trails.erase(id)


static func _take_step(world, e, t: Array) -> void:
	var p := Vector2i(int(t[0][0]), int(t[0][1]))
	if Combat.dist(p, e.pos) > 1 or not world.map.walkable(p) or ((world.map.walled(p) or world.gate_at(p) != null) and Lazy.l("res://sim/systems/doors.gd").wall_refusal(world, null, e, e.pos, p) != ""):   # 0.95: walls, and a gate to a hostile beast
		e.ai.erase("trail")
		return
	e.ai["step_from"] = [e.pos.x, e.pos.y]
	e.ai["step_at"] = world.time
	e.pos = p
	t.remove_at(0)
	if t.is_empty():
		e.ai.erase("trail")
	if String(e.animal) == "rabbit" and not e.ai.has("restless"):
		Lazy.l("res://sim/systems/snares.gd").stepped(world, world._defs, e)   # 0.96: a set snare about the tile may have it


## Whether an animal (or one of the risen dead) has steps of its minute still to take.
static func going(e) -> bool:
	return e.ai.has("trail")


static func _think(world, defs, e) -> void:
	var d: Dictionary = defs.get_def("animals", e.animal)
	if e.ai.has("restless"):
		Lazy.l("res://sim/systems/restless.gd").minute(world, defs, e, tiles_a_minute(d, e))   # 1.6 (dead_game): dead game after who hunted it
		return
	var held: bool = e.ai.has(Livestock.HELD) and Livestock.held(world, defs, e)   # 1.3 (tame_stray_stay): held still for a taming
	if int(e.owner) < 0 and e.persistent and e.ai.has("range"):   # 0.48: feral livestock (Feral.is_feral): its own minute, its food by the day
		if not held:
			Lazy.l("res://sim/systems/feral.gd").ai_tick(world, defs, e)
		return
	e.needs["food"] = maxf(0.0, float(e.needs.get("food", 100.0)) - 100.0 / float(d.food_need_hours) / 60.0)
	if held:
		return
	if Livestock.is_kept(e):  # livestock (slice 5): grazes, keeps to its pen or its people; never hunts or bolts
		Livestock.ai_tick(world, defs, e)
		return
	if e.ai.has("lap") and Lazy.l("res://sim/systems/rafts.gd").lap_tick(world, defs, e):
		return   # 1.0.2: aboard in its keeper's lap (systems/rafts.gd)
	if not e.combat.is_empty():
		return
	if Lazy.l(SLUMBER).settle(world, defs, e):
		return   # 0.70: asleep (systems/slumber.gd): it lies still until someone comes too near
	var tiles: int = tiles_a_minute(d, e)
	var sight := int(d.sight)
	if e.hostile and e.ai.has("leaving"):   # 0.35: driven off: away from people, out of the story
		var near = _nearest_person(world, e, sight * SCENT_SIGHTS, false)
		if near != null:
			_run_from(world, e, near.pos, tiles)
		else:
			_wander(world, e, tiles)
		return
	if e.hostile:
		var hungry: bool = float(e.needs.food) < float(d.hunts_when_hungry_below)
		if hungry and world.time >= int(e.ai.get("fled_until", 0)) and world.time >= int(e.ai.get("gave_up_until", 0)):
			var prey = _nearest_prey(world, defs, e, sight * SCENT_SIGHTS)
			if prey != null:
				if Combat.dist(prey.pos, e.pos) <= sight:
					Combat.engage(world, defs, e, prey)
				else:
					_move_toward(world, e, prey.pos, tiles)
				return
		if world.time < int(e.ai.get("fled_until", 0)):
			var danger = _nearest_person(world, e, sight * 2, false)
			if danger != null:
				_run_from(world, e, danger.pos, tiles)
				return
		if e.ai.has("mates") and _with_pack(world, defs, e, tiles, sight):
			return
		_wander(world, e, tiles)
		return
	# 0.31: a companion keeps to its person's heel (systems/companion.gd).
	var Companion = Lazy.l("res://sim/systems/companion.gd")
	if Companion.tick(world, defs, e, tiles):
		return
	# Prey: a person walking (or fighting) within sight, or standing within half of it, and it bolts
	# (not from someone it has come to trust).
	var threat = _nearest_person(world, e, sight, true, defs)
	if threat != null and Companion.trusts(world, defs, e, threat):
		threat = null
	if threat != null:
		# 1.3 (tame_stray_flee): a stray being tamed backs off only a short way, and slowly (Companion.shy_reach)
		var shy: int = Companion.shy_reach(world, defs, e, threat) if d.has("tames") else -1
		if shy < 0 or Combat.dist(threat.pos, e.pos) <= shy:
			e.ai.erase(WILD_BROWSE)   # 0.94: a browser startled off its planting: spared (Wildlife.browsers_hour)
			if shy < 0:
				_run_from(world, e, threat.pos, tiles)
			else:
				_back_off(world, e, threat.pos, mini(tiles, Companion.SHY_TILES))
			return
	var hunter = Lazy.l(HERDS).hunter_near(world, defs, e, sight)   # 0.70: and from a hunting beast it sees
	if hunter != null:
		e.ai.erase(WILD_BROWSE)
		Lazy.l(HERDS).alert(world, e)
		_run_from(world, e, hunter.pos, tiles)
		return
	if e.ai.has("patch") and Lazy.l("res://sim/systems/strays.gd").tick(world, defs, e, tiles):   # 0.96: a fed stray keeps to where it was fed, and raids a store for meat (systems/strays.gd)
		return
	if e.ai.has(WILD_BROWSE) and e.ai.has("browse_at"):   # 0.94: a browser makes for its young planting, and stays beside it eating
		var to := Vector2i(int(e.ai.browse_at[0]), int(e.ai.browse_at[1]))
		if Combat.dist(e.pos, to) > 1:
			var path := Pathing.find(world.map, e.pos, to)
			for i in mini(tiles, path.size()):
				if Combat.dist(e.pos, to) <= 1 or path[i] == to:
					break
				go(e, path[i])
		return
	_wander(world, e, tiles)


const WILD_BROWSE := "browse"   # (Wildlife.BROWSE: the young planting a browser has come for)


const SLUMBER := "res://sim/systems/slumber.gd"   # 0.70: wild and feral beasts sleep
const HERDS := "res://sim/systems/herds.gd"       # 0.70: herds, and the hunters after them


## The nearest living person or non-hostile animal within reach (prey for a hunter). 0.70: by
## distance x Herds.prey_mult: a sleeper first, the young, and not a herd guarded by its own that
## stand at bay (unless the pack is big).
static func _nearest_prey(world, defs, e, within: int):
	var best = null
	var best_s := INF
	for o in world.bubble():   # 0.79 (speed): the bubble's, in id order (the tier-1 of everyone, as the test below keeps)
		if o == e or not o.alive or o.pos == null or o.tier != 1:
			continue
		if o.kind != "person" and not (o.kind == "animal" and not o.hostile):
			continue
		if o.kind == "person" and Combat.safe_from_animals(world, defs, o, int(e.ai.get("pack", 0))):
			continue  # indoors, by a fire, or in company: not prey
		if o.kind == "animal" and Combat.safe_livestock(world, defs, o):
			continue  # a kept animal behind its pen's hurdles (slice 5); one in the open is fair game
		var dd := Combat.dist(o.pos, e.pos)
		if dd > within:
			continue
		var m: float = Lazy.l(HERDS).prey_mult(world, defs, o, int(e.ai.get("pack", 0)))
		if m < 0.0:
			continue
		var score := float(dd) * m
		if score < best_s:
			best = o
			best_s = score
	return best


## The nearest person within `within`; `startling` only counts one that is moving or
## fighting, or standing within half that distance. 0.54.2: startling, `within` is the
## animal's sight and each person's reach is `startle_reach` (a hunter gets nearer).
static func _nearest_person(world, e, within: int, startling: bool, defs = null):
	var best = null
	var best_d := 1 << 30
	for o in world.living_people():   # 0.46: the living, in id order (World.living_people)
		if o.kind != "person" or not o.alive or o.pos == null or o.tier != 1:
			continue
		var dd := Combat.dist(o.pos, e.pos)
		if dd > within or dd >= best_d:
			continue
		if startling:
			var moving: bool = (o.action != null and o.action.type == "walk") or not o.combat.is_empty()
			if dd > startle_reach(defs, within, o, moving):
				continue
		best = o
		best_d = dd
	return best


## 0.54.2 (playtest: "high hunting skill means animals flee later, so you can get closer to them.
## like stalking except no 'stalk' button"): how near a person comes before a beast that bolts
## from people (prey: deer, rabbits, the boar, a stray) startles. Its sight for someone walking
## (half of it standing still, as before) x `startle_mult` of the person's hunting; never under
## STARTLE_LEAST_TILES walking, a tile standing. Hunters of people (wolves) come on regardless.
const STARTLE_PER_LEVEL := 0.02
const STARTLE_LEAST := 0.4
const STARTLE_LEAST_TILES := 2

static func startle_mult(defs, person) -> float:
	if defs == null or person == null:
		return 1.0
	var level := Combat.Work.effective_level(defs, float(person.skills.get("hunting", 0.0)))
	return maxf(STARTLE_LEAST, 1.0 - STARTLE_PER_LEVEL * level)


static func startle_reach(defs, sight: int, person, moving: bool) -> int:
	var r := float(sight) * startle_mult(defs, person)
	if moving:
		return maxi(STARTLE_LEAST_TILES, int(floor(r + 1e-9)))
	return maxi(1, int(floor(r / 2.0 + 1e-9)))


static func _move_toward(world, e, to: Vector2i, tiles: int) -> void:
	var path := Pathing.find(world.map, e.pos, to)
	for i in mini(tiles, path.size()):
		go(e, path[i])


static func _run_from(world, e, from: Vector2i, tiles: int) -> void:
	for i in tiles:
		var next := Combat.flee_step_tile(world, e, from)
		if next.x < 0:
			return
		go(e, next)


## 1.3 (tame_stray_flee): a few steps straight away from `from` (each the way that most widens the gap,
## as the reach counts it, then as the crow flies), as far as the ground allows: a stray backing off.
static func _back_off(world, e, from: Vector2i, tiles: int) -> void:
	for i in tiles:
		var best: Vector2i = e.pos
		var best_d := Combat.dist(e.pos, from)
		var best_f := (Vector2(e.pos) - Vector2(from)).length()
		for s in Combat.WAYS:
			var p: Vector2i = e.pos + s
			if not world.map.walkable(p) or world.structure_at(p) != null:
				continue
			var dd := Combat.dist(p, from)
			var ff := (Vector2(p) - Vector2(from)).length()
			if dd > best_d or (dd == best_d and ff > best_f + 1e-6):
				best = p
				best_d = dd
				best_f = ff
		if best == e.pos:
			return
		go(e, best)


## Now and then a few steps in a random direction, as far as the ground allows.
static func _wander(world, e, tiles: int) -> void:
	if world.rng.randf() >= WANDER_CHANCE:
		return
	var s: Vector2i = Combat.WAYS[world.rng.randi_range(0, Combat.WAYS.size() - 1)]   # 0.91.1: four ways
	var n: int = mini(world.rng.randi_range(1, tiles), 1)   # 0.50.3: an amble is a tile (the draw is kept); going somewhere takes more
	for i in n:
		var p: Vector2i = e.pos + s
		if not world.map.walkable(p) or world.structure_at(p) != null:
			return
		if e.ai.has("mates") and _mate_on(world, e, p):
			return   # 0.92: never onto a packmate
		if not e.hostile and Lazy.l("res://sim/systems/imprint.gd").turns_back(world, world._defs, e.pos, p):
			return   # 1.6 (game_shuns_scars): not toward the digging or the smoke
		go(e, p)


## 0.92 (playtest: "boids for wolf packs"): a pack that came together (`ai.mates`, its ids, set
## by spawn_pack) moves as one. Its leader is the first of them still about (alive, in the bubble,
## not driven off); it goes as a lone beast would. The rest, out of a fight and not hunting or
## running on their own: when the leader is fighting, they go for its foe if it's within their
## sight (a pack hunts together); else each makes for its own place in a loose wedge behind the
## leader, turned the way the leader last went (cohesion and alignment), a tile at a time along
## the four ways, never onto a tile a packmate stands on or is going to (separation). Only the
## pack's own list is looked at: no scan of the animals about.
const PACK_SLOTS := [[1, 1], [1, -1], [2, 0], [2, 2], [2, -2], [3, 1], [3, -1], [4, 0], [4, 2], [4, -2]]

static func pack_leader(world, e):
	for id in e.ai.get("mates", []):
		var m = world.entities.get(int(id))
		if m != null and m.alive and m.pos != null and m.tier == 1 and m.hostile and not m.ai.has("leaving"):
			return m
	return null


## Where a packmate will stand once its minute's going is done (its trail's end, else where it is).
static func _end_of(m) -> Vector2i:
	var t = m.ai.get("trail")
	if t is Array and not t.is_empty():
		return Vector2i(int(t[-1][0]), int(t[-1][1]))
	return m.pos


static func _mate_on(world, e, p: Vector2i) -> bool:
	for id in e.ai.get("mates", []):
		if int(id) == int(e.id):
			continue
		var m = world.entities.get(int(id))
		if m != null and m.alive and m.pos != null and (m.pos == p or _end_of(m) == p):
			return true
	return false


static func _with_pack(world, defs, e, tiles: int, sight: int) -> bool:
	var lead = pack_leader(world, e)
	if lead == null or lead == e:
		return false
	if lead.combat.has("target"):
		var t = world.entities.get(int(lead.combat.target))
		if t != null and t.alive and t.pos != null and Combat.dist(t.pos, e.pos) <= sight:
			Combat.engage(world, defs, e, t)
			return true
	var at := _end_of(lead)
	var h := Vector2i(0, 1)
	var hv = lead.ai.get("ph")
	if hv is Array:
		h = Vector2i(int(hv[0]), int(hv[1]))
	var from = lead.ai.get("step_from")
	if from is Array and Vector2i(int(from[0]), int(from[1])) != at:
		var d: Vector2i = at - Vector2i(int(from[0]), int(from[1]))
		h = Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))
		lead.ai["ph"] = [h.x, h.y]
	var side := Vector2i(-h.y, h.x)
	var k := 0
	for id in e.ai.mates:
		if int(id) == int(e.id):
			break
		var m = world.entities.get(int(id))
		if m != null and m.alive and m != lead:
			k += 1
	var slot := Vector2i(-1, -1)
	for j in PACK_SLOTS.size():
		var o: Array = PACK_SLOTS[(k + j) % PACK_SLOTS.size()]
		var p: Vector2i = at - h * int(o[0]) + side * int(o[1])
		if world.map.walkable(p) and world.structure_at(p) == null and not _mate_on(world, e, p) and p != at:
			slot = p
			break
	if slot.x < 0 or e.pos == slot:
		return true   # (in its place, or none free: it holds where it is)
	for i in tiles:
		var best := Vector2i(-1, -1)
		var best_d := absi(slot.x - e.pos.x) + absi(slot.y - e.pos.y)
		for w in Combat.WAYS:
			var p: Vector2i = e.pos + w
			var dd := absi(slot.x - p.x) + absi(slot.y - p.y)
			if dd >= best_d or not world.map.walkable(p) or world.structure_at(p) != null or p == at or _mate_on(world, e, p):
				continue
			best = p
			best_d = dd
		if best.x < 0:
			break
		go(e, best)
		if best == slot:
			break
	return true


## A killed animal's drops (Combat does the work; kept here for the contract's callers).
static func drops(world, defs, e, killer) -> void:
	Combat.drops(world, defs, e, killer)
