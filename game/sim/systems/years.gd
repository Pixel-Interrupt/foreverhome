extends RefCounted
## Lean and good years (0.50, the margin; the player, a century on: "every year is much like the
## last"). One number for the whole region, `z`, drawn a season ahead from world.rng: a
## smooth random walk (an autocorrelated normal draw per season, `margin.years.persist`), so
## good and lean seasons come in runs and a year's stores cover one bad year but not three.
##
## What it moves (each a continuous function of z, sizes in data/config/margin.json):
##  - wild yields and how much the land can bear (Land: x clamp(1 + land x z));
##  - harvests (Farming: x clamp(1 + crops x z));
##  - the air (Weather: `cold_c[season]` x z degrees on each day's swing: a lean winter bites).
## The coming season's z is known a season ahead: the signs (News `year`, the season card),
## and households put more by when a lean one is foretold (Priorities, the day step's target).
##
## State: the homestead entity's `ai.years` {"s": the season's index since the world began,
## "z": [this season's, the next's], in thousandths}: whole numbers, so a save goes on exactly.
## Advanced by Weather.update at the first day of each season (live and in the day step alike).

const Clock := preload("res://sim/core/clock.gd")

const NONE := {}
const KEY := "years"
const LIMIT := 2.2   # the most a season strays from the ordinary, in its own spreads


static func cfg(defs) -> Dictionary:
	return defs.config.get("margin", NONE).get("years", NONE)


static func _state(world) -> Dictionary:
	var home = world.entities.get(world.homestead)
	if home == null:
		return NONE
	return home.ai.get(KEY, NONE)


## The season index since the world's first day.
static func season_index(world, defs) -> int:
	return Clock.day(world.time) / int(defs.config.calendar.season_days)


## This season's z (0 in a world that hasn't drawn one yet).
static func z_now(world) -> float:
	var z: Array = _state(world).get("z", [])
	return float(z[0]) / 1000.0 if z.size() == 2 else 0.0


## The coming season's z, as the signs foretell it.
static func z_next(world) -> float:
	var z: Array = _state(world).get("z", [])
	return float(z[1]) / 1000.0 if z.size() == 2 else 0.0


## This season's and the next's as felt: a new world's luck runs small at first, growing to its
## full size over its first `ramp_days` (a new player's first winter is hard enough).
static func now(world, defs) -> float:
	return z_now(world) * _ramp(world, defs)


static func next(world, defs) -> float:
	return z_next(world) * _ramp(world, defs)


static func _ramp(world, defs) -> float:
	var r := float(cfg(defs).get("ramp_days", 0.0))
	if r <= 0.0:
		return 1.0
	return clampf(float(Clock.day(world.time)) / r, 0.0, 1.0)


## Once a day (from Weather.update's day change, before the day's swing is drawn): at a new
## season the foretold one comes, and the one after it is drawn.
static func advance(world, defs) -> void:
	var c := cfg(defs)
	if c.is_empty():
		return
	var home = world.entities.get(world.homestead)
	if home == null:
		return
	var s := season_index(world, defs)
	var st: Dictionary = home.ai.get(KEY, NONE)
	if not st.is_empty() and int(st.get("s", -1)) == s:
		return
	var rho: float = float(c.persist)
	var now := 0.0
	var prev := 0.0
	if st.has("z") and Array(st.z).size() == 2:
		now = float(st.z[1]) / 1000.0   # (a first draw in an older world: this season is an ordinary one)
		prev = now
	var nxt: float = rho * prev + sqrt(maxf(0.0, 1.0 - rho * rho)) * world.rng.randfn(0.0, 1.0)
	nxt = clampf(nxt, -LIMIT, LIMIT)
	home.ai[KEY] = {"s": s, "z": [roundi(now * 1000.0), roundi(nxt * 1000.0)]}


static func _mult(defs, k: String, z: float) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 1.0
	return clampf(1.0 + float(c.get(k, 0.0)) * z, float(c.get("least", 0.3)), float(c.get("most", 1.5)))


## The land's abundance this season (wild yields and what it can bear).
static func land_mult(world, defs) -> float:
	return _mult(defs, "land", now(world, defs))


## A harvest's, this season.
static func crop_mult(world, defs) -> float:
	return _mult(defs, "crops", now(world, defs))


## Degrees on the day's swing this season (negative when lean).
static func cold_c(world, defs) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 0.0
	var season := Clock.season(world.time, defs.config.calendar)
	return float(c.get("cold_c", NONE).get(season, 0.0)) * now(world, defs)


## "lean", "good" or "" for a z.
static func word(defs, z: float) -> String:
	var c := cfg(defs)
	if c.is_empty():
		return ""
	if z <= float(c.lean_at):
		return "lean"
	if z >= float(c.good_at):
		return "good"
	return ""


## How much more food a household wants put by now: 1 + store_more x how lean the worse of
## this season and the next is foretold, past lean_at (1 in an ordinary run of seasons).
static func store_mult(world, defs) -> float:
	var c := cfg(defs)
	if c.is_empty():
		return 1.0
	var z := minf(now(world, defs), next(world, defs))
	if z > float(c.lean_at):
		return 1.0
	return 1.0 + float(c.store_more) * absf(z)
