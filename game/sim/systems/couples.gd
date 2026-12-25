extends RefCounted
## A couple in every village (0.70; the designer: "when a world is generated, every village gets at
## least one couple (partners of parent age, 18-65) so each has its own source of new people").
##
## Children come of partners who live together (Fellowship.births, live; the day step pairs two
## free parents on the spot, Chronicle._births): a village with no couple has no children in live
## play and empties as its people age. So:
##  - **At founding** (`populate(world, defs, true)`, World.found after the map's people): every
##    map place but those config `couples.skip_places` names (the hermitage: one hermit, by design)
##    is given a couple if it has none. The made map already lays one in each village (Mapgen's
##    first two of a village, and the homestead's two, are partners); this covers the data maps
##    and anything the map left without one. Bonds there are as old as the cast's (a year).
##  - **On load, once** (`populate(world, defs, false)` from Codec.from_dict; stamped `ai.couples`
##    on the world's entity 1, like the other populate passes): an old world's villages likewise.
## How a village gets its couple (`give`), by the partner rule (Fellowship: both of an age to have
## children, `chronicle.parent_age_years`; neither with a partner, here or away beyond the map):
##  1. Two free adults who live there are paired: the two who think best of each other (the lower
##     of the two regards), then the nearer in age, then the lower ids. Never the player (their
##     partner is theirs to ask), a trader, the risen dead, or kin (a parent and child, or two
##     with a parent in common). Each comes to think at least `regard` of the other.
##  2. One free adult there: a partner comes to them from away (a settler, of their age).
##  3. None: a couple comes from away as settlers (`settler_age_years`), of one people.
##  Settlers come as the day step's migrants do (Chronicle._new_adult: the newcomers' kit, a home
##  bond, a bed, set down warm), each needing a bed free there; with none free, nobody comes and
##  the place is left as it is.
## A founders' camp (Exodus) and a place off the map are not villages for this. Everything is
## drawn on `world.rng` and its state put back after (as Villages.name_places does): a seed's
## world, and a loaded one, draw on as they would have. Words: `bond_formed` (partners) and, for
## settlers, `couple_settled` [a, b] {place, came: 1 or 2, empty} in the history.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Social := preload("res://sim/systems/social.gd")
const Places := preload("res://sim/systems/places.gd")
const Peoples := preload("res://sim/systems/peoples.gd")

const STAMP := "couples"   # world.homestead's ai: 1 once the villages were each given a couple


static func cfg(defs) -> Dictionary:
	return defs.config.get("couples", {})


static func _age(world, defs, e) -> float:
	return float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))


## Of an age to have children (the chronicle's parent ages).
static func of_age(world, defs, e) -> bool:
	var span: Array = defs.config.chronicle.parent_age_years
	var a := _age(world, defs, e)
	return a >= float(span[0]) and a <= float(span[1])


## The living of a place who count as its people here (not traders, not the risen dead).
static func _folk(world, pid: String) -> Array:
	return Places.members(world, pid).filter(func(e): return e.kind == "person" and e.alive and not e.ai.has("trader") and not e.ai.has("undead"))


## A partner of `e` who is alive and lives at `pid`, else null.
static func _partner_here(world, e, pid: String):
	for b in Social.bonds_of(world, e.id, "partner"):
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and o.alive and Places.home_id(world, o) == pid:
			return o
	return null


## True when two of a place's people are partners and both of an age to have children (the
## player counts: a couple is a couple).
static func has_couple(world, defs, pid: String) -> bool:
	for e in _folk(world, pid):
		if not of_age(world, defs, e):
			continue
		var o = _partner_here(world, e, pid)
		if o != null and of_age(world, defs, o):
			return true
	return false


## Free to be paired: of an age, no living partner anywhere (nor one away beyond the map), not the
## player.
static func free_to_pair(world, defs, e) -> bool:
	if e.id == world.pc or not of_age(world, defs, e):
		return false
	for b in Social.bonds_of(world, e.id, "partner"):
		var o = world.entities.get(Social.other(b, e.id))
		if o != null and (o.alive or Lazy.l("res://sim/systems/settling.gd").abroad(o)):
			return false
	return true


## A parent and their child, or two with a parent in common.
static func kin(world, a, b) -> bool:
	var Kin = Lazy.l("res://sim/systems/kin.gd")
	var pa: Array = Kin.parent_ids(world, a.id)
	var pb: Array = Kin.parent_ids(world, b.id)
	if pa.has(b.id) or pb.has(a.id):
		return true
	for p in pa:
		if pb.has(p):
			return true
	return false


## The places a couple is given to: the map's places, less the skipped, a founders' camp, and any
## not in the world.
static func villages(world, defs) -> Array:
	var skip: Array = cfg(defs).get("skip_places", [])
	var Exodus = Lazy.l("res://sim/systems/exodus.gd")
	var out := []
	for p in world.map.places:
		var pid := String(p.id)
		if skip.has(pid) or not world.place_ids.has(pid) or Exodus.founding(world, pid):
			continue
		out.append(pid)
	return out


## Every village with no couple is given one (founding: as the map's cast; else on load, once).
## Returns what was done: [{place, how: "paired" | "settlers" | "partner_came" | "no_bed", who: [ids]}].
static func populate(world, defs, founding := false, stamp_only := false) -> Array:
	var hs = world.entities.get(world.homestead)
	var done := []
	if hs == null or int(hs.ai.get(STAMP, 0)) > 0 or not defs.has("bonds", "partner"):
		return done
	hs.ai[STAMP] = 1
	if stamp_only:
		return done
	world._defs = defs
	var dice = world.rng.state
	for pid in villages(world, defs):
		if has_couple(world, defs, pid):
			continue
		var got := give(world, defs, pid, founding)
		if not got.is_empty():
			done.append(got)
	world.rng.state = dice
	world._home_cache = {}
	return done


## `pid` is given a couple, as the header says. Returns {place, how, who} ({} if it has one).
static func give(world, defs, pid: String, founding := false) -> Dictionary:
	if has_couple(world, defs, pid):
		return {}
	var folk: Array = _folk(world, pid).filter(func(e): return free_to_pair(world, defs, e))
	var best := []
	var best_key := []
	for i in folk.size():
		for j in range(i + 1, folk.size()):
			var a = folk[i]
			var b = folk[j]
			if kin(world, a, b):
				continue
			var regard := minf(float(world.opinions.get(Vector2i(a.id, b.id), 0.0)), float(world.opinions.get(Vector2i(b.id, a.id), 0.0)))
			var key := [regard, -absf(_age(world, defs, a) - _age(world, defs, b)), -mini(a.id, b.id), -maxi(a.id, b.id)]
			if best.is_empty() or _above(key, best_key):
				best = [a, b]
				best_key = key
	if not best.is_empty():
		_pair(world, defs, best[0], best[1], founding)
		return {"place": pid, "how": "paired", "who": [best[0].id, best[1].id]}
	var area := Places.area(world, pid)
	var local = null
	if not folk.is_empty():   # (free, but kin to each other, or alone): the eldest waits for a partner
		local = folk[0]
	var need := 1 if local != null else 2
	if int(Lazy.l("res://sim/systems/bent.gd").free_beds(world, defs, area)) < need:
		return {"place": pid, "how": "no_bed", "who": []}
	var was_empty := _folk(world, pid).is_empty()
	var c: Dictionary = cfg(defs)
	var span: Array = c.get("settler_age_years", [20, 40])
	var parent: Array = defs.config.chronicle.parent_age_years
	var year := Clock.year_seconds(defs.config.calendar)
	var folk_id := ""
	var came := []
	for k in need:
		var age: int
		if local != null:
			var la := roundi(_age(world, defs, local))
			age = clampi(la + world.rng.randi_range(-8, 8), int(parent[0]) + 1, int(parent[1]) - 5)
		else:
			age = world.rng.randi_range(int(span[0]), int(span[1]))
		if folk_id == "":
			folk_id = Peoples.pick(world, defs)
		var avoid: Array = came.map(func(o): return o.name)
		var e = Lazy.l("res://sim/systems/chronicle.gd")._new_adult(world, defs, Peoples.name_for(world, defs, folk_id, defs.config.newcomers.names, avoid, Lazy.l("res://sim/systems/tongues.gd").of_place(world, defs, pid)), world.time - age * year, pid, folk_id)
		e.persistent = true
		came.append(e)
	var other = local if local != null else came[1]
	_pair(world, defs, came[0], other, founding, true)   # (couple_settled says it)
	for e in came:
		if founding:   # (as the cast: settled a year)
			for b in Social.bonds_of(world, e.id, "home"):
				b.since = world.time - year
	var who := [came[0].id, other.id]
	if not founding:
		world.record("couple_settled", who, {"place": pid, "came": came.size(), "empty": 1 if was_empty else 0}, true)
	return {"place": pid, "how": "settlers" if local == null else "partner_came", "who": who}


static func _above(a: Array, b: Array) -> bool:
	for i in a.size():
		if float(a[i]) != float(b[i]):
			return float(a[i]) > float(b[i])
	return false


## Partners, each thinking at least `regard` of the other (no draw).
static func _pair(world, defs, a, b, founding: bool, quiet := false) -> void:
	var least := float(cfg(defs).get("regard", 65))
	for k in [Vector2i(a.id, b.id), Vector2i(b.id, a.id)]:
		world.opinions[k] = maxf(float(world.opinions.get(k, 0.0)), least)
	var bond: Dictionary = Social.form(world, "partner", a.id, b.id, {}, founding or quiet)
	if founding:   # (as the map's cast's bonds: a year old, in the log only)
		bond.since = world.time - Clock.year_seconds(defs.config.calendar)
		world.record("bond_formed", [a.id, b.id], {"type": "partner"}, false)
	elif quiet:
		world.record("bond_formed", [a.id, b.id], {"type": "partner"}, false)
