extends RefCounted
## Threat (0.46; the player, a century on, sixty-odd people in three villages: "There's a billion
## people in the homestead now, the challenges are going to need to scale accordingly. If two
## bandits turn up they're going to get ganked"). RimWorld's threat points: what comes against
## a home is sized by what it could put up against it, and by what it has worth taking.
##
## `strength(place)`: each of its people of fighting age (grown, not risen dead; 0.72: the old for
## less, a year at a time: systems/elders.gd) counts as a fighter worth the weapon they'd fight with (its die's
## average over a club's, unarmed a d4) plus ARMOUR_WORTH a point of armour.
## `mult(place)`: that strength over FIGHTERS_BASE (about six grown people with spears and
## cloaks: the player's homestead of six on the eve of its century, at 7.4, meets the bands it always
## did) and, for a home stronger than that, a little
## more for each prosperity band past comfortable (PER_BAND; Prosperity.of); never below 1 (a
## small home meets trouble as it always did) nor above MULT_MOST.
##
## Read by the storyteller's bands (greedy, enforcers, pursuers: more of them, better armed:
## Story._fire_greedy), a far place's band onto the map (Far._maybe_band), and wolves (bigger
## packs, more of them about, a pack hunting company it outnumbers: Animals.spawn_pack,
## Combat.safe_from_animals). Live only: nothing in a skip reads it. No draw on world.rng.
## `near_player(world)`: the home the trouble is for: the player's, else the village nearest them.

const Lazy := preload("res://sim/core/lazy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Places := preload("res://sim/systems/places.gd")
const Needs := preload("res://sim/systems/needs.gd")

const FIGHTERS_BASE := 7.0
const MULT_MOST := 4.0
const PER_BAND := 0.1            # each prosperity band past comfortable (2)
const BASE_DIE := 3.5            # a club's d6: a fighter worth one
const UNARMED := 2.5             # a d4
const ARMOUR_WORTH := 0.2
const BAND_MOST := 14            # the most in one band of the storyteller's
const ARMED_MULT := 1.5          # a home this strong is come against with clubs at least...
const SPEARS_MULT := 2.5         # ...and this strong, every other one with a spear


## How much one person counts for in a fight at home (0 for a child or the risen). 0.72 (the
## designer: "yes, sliding age penalty"): the old count too, for less a year past old age
## (Elders.worth: slower blows, fewer HP), where they had counted for nothing.
static func fighter(world, defs, e) -> float:
	if e.kind != "person" or not e.alive or e.ai.has("undead"):
		return 0.0
	var cfg: Dictionary = defs.config.chronicle
	var years := float(world.time - int(e.born)) / float(Clock.year_seconds(defs.config.calendar))
	if years < float(cfg.get("come_of_age_years", 18)):
		return 0.0
	var die := UNARMED
	for kind in ["melee", "ranged"]:
		var w: Dictionary = Needs.carried_weapon(defs, e, kind)
		if not w.is_empty() and w.has("weapon"):
			die = maxf(die, _avg(String(w.weapon.damage)))
	var bolt: Dictionary = Lazy.l("res://sim/systems/magic.gd").best_bolt(defs, e)   # 0.50: a caster fights with their best bolt
	if not bolt.is_empty():
		die = maxf(die, _avg(String(bolt.effect.get("damage", "1d4"))))
	return (die / BASE_DIE + ARMOUR_WORTH * float(Needs.carried_armour(defs, e))) * Lazy.l("res://sim/systems/elders.gd").worth(world, defs, e)


static func strength(world, defs, place_id: String) -> float:
	var s := 0.0   # (worked out when asked: rare, and a memo could differ in a world reloaded mid-hour)
	for m in Lazy.l("res://sim/systems/raids.gd").members(world, place_id):
		s += fighter(world, defs, m)
	return s


## The threat multiplier for a home: 1 for a small one, up to MULT_MOST.
static func mult(world, defs, place_id: String) -> float:
	if place_id == "":
		return 1.0
	var m := strength(world, defs, place_id) / FIGHTERS_BASE
	if m <= 1.0:
		return 1.0   # (a small home, however well off: as it always was)
	var band: int = int(Lazy.l("res://sim/systems/prosperity.gd").of(world, defs, place_id).get("band", 0))
	m *= 1.0 + PER_BAND * float(maxi(0, band - 2))
	return clampf(m, 1.0, MULT_MOST)


## `n` scaled by a multiplier: never fewer than `n`, never more than `most`.
static func scaled(n: int, m: float, most: int) -> int:
	if m <= 1.0:
		return n
	return maxi(n, mini(most, roundi(float(n) * m)))


## The home trouble near the player is for: theirs, else the village (with people) nearest them.
static func near_player(world) -> String:
	var pc = world.pc_entity()
	if pc == null or not pc.alive:
		return ""
	var id := Places.home_id(world, pc)
	if id != "" and not Places.is_group_home(id) and world.place_ids.has(id):
		return id
	if pc.pos == null:
		return ""
	var best := ""
	var best_d := 1 << 30
	for p in world.map.places:
		var c: Vector2i = p.area.get_center()
		var d: int = absi(c.x - pc.pos.x) + absi(c.y - pc.pos.y)
		if d < best_d and not Lazy.l("res://sim/systems/raids.gd").members(world, String(p.id)).is_empty():
			best = String(p.id)
			best_d = d
	return best


static func _avg(dice: String) -> float:
	var parts := dice.split("d")
	if parts.size() != 2:
		return UNARMED
	var n := maxi(1, parts[0].to_int()) if parts[0] != "" else 1
	return float(n) * (float(maxi(1, parts[1].to_int())) + 1.0) / 2.0
