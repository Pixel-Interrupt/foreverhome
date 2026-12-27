extends RefCounted
## 0.70 (the designer: "more interactions between wild predators and feral animals: wolves
## hunting feral herds, herds defending or fleeing"; "feral animals huddle together: herds keep
## close, more so at night and in the cold or under threat"): herds, and the hunters after them.
## Generic over kinds: nothing here names one. A kind is told by its data alone: `at_bay` (it
## turns and gores: a boar) makes it one that stands for its herd; anything else runs.
##
## A herd is the animals sharing `ai.herd` (the first one's id): a feral herd (systems/feral.gd),
## or a pack of wild prey that came together (Animals.spawn_pack marks a pack of two or more).
##
## In the bubble:
##  - Alarm (`alarm`, from Combat.engage): one of a herd set upon, by a beast or a person, rouses
##    its herd within ALARM_TILES: a sleeper wakes a round late (Slumber), each is alarmed for
##    ALARM_SECONDS (huddles at its closest), and then the grown of a kind that stands at bay come
##    for the attacker (`combat.defending`: Combat._animal_round charges it), the rest run from it
##    (`combat.flight`; Combat._nearest_danger counts a hunting beast within sight).
##  - Out of a fight, an awake beast of the hunted kinds bolts from a hunting beast within its sight
##    (`hunter_near`: a hostile beast awake, not driven off, hungry or at someone) as it bolts from
##    people, and alarms its herd.
##  - Huddling (feral herds, Feral.ai_tick): each keeps within `radius` of the herd's middle:
##    DAY_R by day, COLD_R in the cold (air under COLD_C, or snow or a storm), NIGHT_R once its
##    night is due, THREAT_R while alarmed or a hunter is within THREAT_SIGHTS of its sight; only
##    huddled does a feral one lie down to sleep.
##  - Wolves choose (`prey_mult`, Animals._nearest_prey): a sleeper looks half as far, the young
##    nearer, a beast that stands at bay twice as far, and one huddled with others of its kind that
##    stand (GUARD_TILES) is let be unless the pack is big (BIG_PACK). A wolf set upon by two or more
##    of a herd at once checks its nerve (`mobbed`, once a fight).
## Away (the hourly tier and the day step): `huddle_away` sets a herd down about its first, within
## the radius of the hour, nobody to see it; Feral.day's wolves weigh the herd (`wolf_mult`).
##
## State on `ai` and `combat`, whole numbers: `ai.alarm_until`, `combat.defending`, `combat.mobbed`.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Slumber := preload("res://sim/systems/slumber.gd")

const ALARM_TILES := 12      # herd mates this near the one set upon are roused
const ALARM_SECONDS := 1800  # alarmed this long after: huddled at the closest
const DAY_R := 4             # tiles from the herd's middle by day
const COLD_R := 2            # in the cold
const NIGHT_R := 1           # its night due (asleep, or settling)
const THREAT_R := 1          # alarmed, or a hunter about
const COLD_C := 2.0          # the air under this is cold for a herd
const HARD_SKY := ["snow", "storm"]
const THREAT_SIGHTS := 2     # a hunter within this many of its sights makes a herd close up
const SLEEPER_MULT := 0.5    # a wolf's choice: a sleeper counts as this much nearer
const YOUNG_MULT := 0.75
const STANDS_MULT := 2.0     # a beast that stands at bay counts as this much further
const GUARD_TILES := 2       # one of its herd that stands, awake, this near guards it
const BIG_PACK := 3          # a pack this big takes on a guarded herd
const MOBBED_BY := 2         # a hunter set upon by this many of a herd checks its nerve
## Away, the wolves' daily take from a herd (Feral.day) x these: a lone beast has nobody to keep
## watch; a big huddled herd has many; a kind that stands at bay is a hard meal.
const LONE_MULT := 2.0
const PAIR_MULT := 1.3
const BIG_HERD := 5
const BIG_HERD_MULT := 0.7
const STANDS_LOSS_MULT := 0.4
const HARD_SKY_LOSS_MULT := 1.25   # snow or a storm: the hunters hungrier, the herd weaker
## 1.2 (feral_wolves; the designer: "Some feral herds are getting pretty big: see that wolves hunt them"):
## a herd grown past the most it began with draws the wolves, this much more a head past it (and the
## big herd's safety in numbers no longer holds for it): so herds sit below their most.
const CROWD_MULT := 1.5
const NONE := {}
const NO_LIST := []

## Per minute: herd id -> [ids] and the hunting beasts in the bubble (rebuilt when the world, its
## clock or its number of entities moves on; positions are always read live).
static var _key := []
static var _members := {}
static var _hostiles := []


static func _memo(world) -> void:
	var k := [world.get_instance_id(), world.time, world.entities.size()]
	if k == _key:
		return
	_key = k
	_members = {}
	_hostiles = []
	for id in world.entity_ids():
		var e = world.entities[id]
		if e.kind != "animal" or not e.alive:
			continue
		if e.hostile:
			_hostiles.append(id)
		var h := int(e.ai.get("herd", -1))
		if h >= 0:
			if not _members.has(h):
				_members[h] = []
			_members[h].append(id)


static func herd_of(e) -> int:
	return int(e.ai.get("herd", -1)) if e != null and e.kind == "animal" else -1


## The living others of its herd (any tier), in id order.
static func mates(world, e) -> Array:
	var h := herd_of(e)
	if h < 0:
		return []
	_memo(world)
	var out := []
	for id in _members.get(h, NO_LIST):
		var o = world.entities.get(id)
		if o != null and o != e and o.alive and o.pos != null and herd_of(o) == h:
			out.append(o)
	return out


## The middle of its herd in the bubble (itself included), as a tile.
static func centre(world, e) -> Vector2i:
	var sx: int = e.pos.x
	var sy: int = e.pos.y
	var n := 1
	for o in mates(world, e):
		if o.tier == 1:
			sx += o.pos.x
			sy += o.pos.y
			n += 1
	return Vector2i(roundi(float(sx) / n), roundi(float(sy) / n))


## A hunting beast: hostile, awake, not driven off, and hungry or at someone.
static func hunting(defs, o) -> bool:
	if o == null or not o.alive or not o.hostile or o.pos == null or o.tier != 1 or o.ai.has("leaving") or Slumber.asleep(o):
		return false
	if o.combat.has("target"):
		return true
	if not o.combat.is_empty():
		return false   # (running, or holding: not after anyone)
	return float(o.needs.get("food", 100.0)) < float(defs.get_def("animals", o.animal).get("hunts_when_hungry_below", 0.0))


## The nearest hunting beast within `within` tiles of `e` (never one of its own kind's side), or null.
static func hunter_near(world, defs, e, within: int):
	if e.hostile or e.pos == null:
		return null
	_memo(world)
	var best = null
	var best_d := 1 << 30
	for id in _hostiles:
		var o = world.entities.get(id)
		if o == null or o == e or not hunting(defs, o):
			continue
		var dd := Combat.dist(o.pos, e.pos)
		if dd <= within and dd < best_d:
			best = o
			best_d = dd
	return best


## Tiles from its herd's middle it keeps to now.
static func radius(world, defs, e) -> int:
	if alarmed(world, e):
		return THREAT_R
	var sight := int(defs.get_def("animals", e.animal).sight)
	if hunter_near(world, defs, e, sight * THREAT_SIGHTS) != null:
		return THREAT_R
	if Slumber.due(world, defs, e):
		return NIGHT_R
	if cold(world, defs):
		return COLD_R
	return DAY_R


static func cold(world, defs) -> bool:
	return Weather.sky(world, defs) in HARD_SKY or Weather.air_temp(world, defs, world.time) < COLD_C


static func alarmed(world, e) -> bool:
	return int(e.ai.get("alarm_until", 0)) > world.time


## A kind that turns and stands (data `at_bay`), grown.
static func stands(world, defs, e) -> bool:
	return bool(defs.get_def("animals", e.animal).get("at_bay", false)) and not Lazy.l("res://sim/systems/livestock.gd").young(world, e)


## Its herd alarmed (and sleepers woken): out of a fight, a beast that saw a hunter coming.
static func alert(world, e) -> void:
	e.ai["alarm_until"] = world.time + ALARM_SECONDS
	Slumber.wake(world, e)
	for o in mates(world, e):
		if o.tier == 1 and Combat.dist(o.pos, e.pos) <= ALARM_TILES:
			o.ai["alarm_until"] = world.time + ALARM_SECONDS
			Slumber.wake(world, o)


## Combat.engage: `victim` set upon by `attacker`: its herd is roused, the ones that stand come
## for the attacker, the rest run.
static func alarm(world, defs, victim, attacker) -> void:
	if victim == null or attacker == null or victim.kind != "animal" or herd_of(victim) < 0 or victim.hostile:
		return
	victim.ai["alarm_until"] = world.time + ALARM_SECONDS
	for o in mates(world, victim):
		if o.tier != 1 or o == attacker or Combat.dist(o.pos, victim.pos) > ALARM_TILES:
			continue
		o.ai["alarm_until"] = world.time + ALARM_SECONDS
		if o.combat.has("target") or o.combat.has("defending"):
			continue   # already at it
		if o.combat.is_empty():
			Combat._enter(world, o)
			Slumber.caught(world, defs, o)   # a sleeper rises a round late
		var c: Dictionary = o.combat
		if stands(world, defs, o) and attacker.alive:
			c["defending"] = attacker.id
			c.erase("flight")
		else:
			c["flight"] = true
	world.record("herd_roused", [victim.id, attacker.id], {"animal": String(victim.animal), "by": String(attacker.animal)}, false)


## Combat._animal_round: whom a defender is standing against, while that one is still after its
## herd within reach of its anger; null (and it lets go) once not.
static func defended_against(world, defs, e):
	var c: Dictionary = e.combat
	if not c.has("defending"):
		return null
	var x = world.entities.get(int(c.defending))
	var d: Dictionary = defs.get_def("animals", e.animal)
	var ok: bool = x != null and x.alive and x.pos != null and x.tier == 1 and not x.combat.get("flight", false) \
			and Combat.dist(x.pos, e.pos) <= int(ceil(float(d.sight) * Combat.ALERT_SIGHTS))
	if ok:
		var t = world.entities.get(int(x.combat.get("target", -1)))
		ok = t != null and (t == e or (herd_of(t) >= 0 and herd_of(t) == herd_of(e)))
	if not ok:
		c.erase("defending")
		return null
	return x


## How many of a herd are standing against `e` within two tiles of it.
static func mobbed(world, e) -> int:
	var n := 0
	for id in e.combat.get("engaged_by", NO_LIST):
		var x = world.entities.get(int(id))
		if x != null and x.alive and x.kind == "animal" and x.pos != null and int(x.combat.get("defending", -1)) == e.id and Combat.dist(x.pos, e.pos) <= 2:
			n += 1
	return n


## A hunter's choice (Animals._nearest_prey): its distance x this; < 0 lets it be.
static func prey_mult(world, defs, o, pack := 0) -> float:
	var m := 1.0
	if o.kind == "animal":
		if Slumber.asleep(o):
			m *= SLEEPER_MULT
		if Lazy.l("res://sim/systems/livestock.gd").young(world, o):
			m *= YOUNG_MULT
		if stands(world, defs, o) and not Slumber.asleep(o):
			m *= STANDS_MULT
		if pack < BIG_PACK and guarded(world, defs, o):
			return -1.0
	elif o.kind == "person" and o.action != null and o.action.type == "sleep":
		m *= SLEEPER_MULT
	return m


## One of its herd that stands, grown and awake, is within GUARD_TILES of it.
static func guarded(world, defs, o) -> bool:
	for m in mates(world, o):
		if m.tier == 1 and Combat.dist(m.pos, o.pos) <= GUARD_TILES and stands(world, defs, m) and not Slumber.asleep(m):
			return true
	return false


# --- away -----------------------------------------------------------------------------------

## The hourly tier and the day step: a herd out of sight set down about its first one (on its
## ground when that has strayed), each within the radius of the hour, sleeping by the clock.
static func huddle_away(world, defs, herd: Array, tag: String, ground: Vector2i, rng: int) -> void:
	if herd.is_empty():
		return
	var first = herd[0]
	var r := DAY_R
	if Slumber.due(world, defs, first):
		r = NIGHT_R
	elif cold(world, defs):
		r = COLD_R
	var anchor: Vector2i = first.pos
	if Combat.dist(anchor, ground) > rng and world.map.walkable(ground) and world.structure_at(ground) == null:
		anchor = ground
	var Animals = Lazy.l("res://sim/systems/animals.gd")
	var spots: Array = Animals._tiles_around(world, anchor, herd.size(), tag)
	var taken := {}
	var out := []
	for a in herd:
		Slumber.settle_away(world, defs, a)
		if a.pos != null and Combat.dist(a.pos, anchor) <= r and not taken.has(a.pos):
			taken[a.pos] = true
		else:
			out.append(a)
	var k := 0
	for a in out:
		while k < spots.size() and taken.has(spots[k]):
			k += 1
		if k < spots.size():
			a.pos = spots[k]
			taken[spots[k]] = true
			k += 1


## Feral.day: the wolves' daily take from a herd out of sight x this. `began` is the most a herd of
## its kind begins with (1.2: past it, CROWD_MULT a head).
static func wolf_mult(world, defs, herd: Array, began := 0) -> float:
	var n := herd.size()
	var m := 1.0
	if n <= 1:
		m = LONE_MULT
	elif n == 2:
		m = PAIR_MULT
	elif began > 0 and n > began:
		m = 1.0 + CROWD_MULT * (n - began)
	elif n >= BIG_HERD:
		m = BIG_HERD_MULT
	var grown_standing := herd.filter(func(a): return stands(world, defs, a))
	if not grown_standing.is_empty():
		m *= STANDS_LOSS_MULT
	if Weather.sky(world, defs) in HARD_SKY:
		m *= HARD_SKY_LOSS_MULT
	return m


## Words for a feral one's sheet ("" when nothing to say).
static func words(world, defs, e) -> String:
	if not e.alive or e.pos == null:
		return ""
	if alarmed(world, e) or hunter_near(world, defs, e, int(defs.get_def("animals", e.animal).sight) * THREAT_SIGHTS) != null:
		return "Wary: the herd has closed up."
	if Slumber.asleep(e):
		return "Asleep, huddled with its herd."
	if herd_of(e) >= 0 and cold(world, defs):
		return "Huddled close against the cold."
	return ""
