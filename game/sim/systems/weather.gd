extends RefCounted
## Air temperature: each season's average day (config climate.temperature: coldest at
## 05:00, warmest at 15:00), held for the first two-thirds of the season and blended into
## the next season's over the last third, plus a day-to-day swing drawn from the world's
## RNG when each day begins. A season starts at its own temperatures.

const Clock := preload("res://sim/core/clock.gd")
const Years := preload("res://sim/systems/years.gd")   # 0.50: lean and good years
const Climate := preload("res://sim/systems/climate.gd")   # 1.0: the map's band of the world (cold, temperate, equatorial)

const COLDEST_HOUR := 5.0
const WARMEST_HOUR := 15.0
const COLDEST_HOUR_SECONDS := 5 * 3600   # (COLDEST_HOUR in seconds: Farming.frost_in_days)


## Called every tick: draws the day's swing when a new day begins, and (0.31) the sky:
## "fair", "rain" or "storm", from the season's wet chance (likelier after a wet day: weather
## comes in spells), and `dry`, the fair days in a row (a summer drought).
## 0.61 (playtest: snow fell at 9-12 °C in early spring: the day's sky was snow when its 05:00
## low was under snow_below_c, all day long): what falls is the air's say, moment by moment.
## A wet day keeps "rain" (older worlds may hold "snow": the same); `sky` reads it as snow
## while the air is below `snow_below_c` (1 °C) and as rain above, so a cold spring dawn's snow
## turns to rain as the day warms and back at dusk. A storm stays a storm (a snowstorm in the
## cold, as before). One function of the world's time and the day's swing: every tier and the
## day step read it alike, and nothing is drawn for it.
static func update(world, defs) -> void:
	var day := Clock.day(world.time)
	if world.weather.get("day", -1) != day:
		var swing: float = defs.config.climate.day_to_day_c
		var was_wet := wet(world)
		var dry: int = int(world.weather.get("dry", 0))
		Years.advance(world, defs)   # 0.50: at a season's turn, the foretold season comes and the next is drawn
		world.weather = {"day": day, "offset": (world.rng.randf_range(-swing, swing) if swing > 0.0 else 0.0) + Years.cold_c(world, defs)}   # 0.50: a lean season's cold
		var cfg: Dictionary = defs.config.climate.get("weather", {})
		if cfg.is_empty():
			return
		var season := Clock.season(world.time, defs.config.calendar)
		var chance: float = float(cfg.wet_chance.get(season, 0.0)) * (float(cfg.persist) if was_wet else 1.0)
		if Climate.band(world) != Climate.TEMPERATE:   # 1.0: a cold land's winter wetter (more snow), an equatorial summer drier
			chance *= Climate.wet_mult(world, defs, season)
		var sky := "fair"
		if world.rng.randf() < minf(0.9, chance):
			sky = "storm" if world.rng.randf() < float(cfg.storm_share) else "rain"
		world.weather["sky"] = sky
		world.weather["dry"] = 0 if sky != "fair" else dry + 1


## The sky now: "fair", "rain", "storm" or "snow" (a wet day's rain while the air is below
## snow_below_c). `defs` may be left out where the world has its own (`world._defs`).
static func sky(world, defs = null) -> String:
	var s := String(world.weather.get("sky", "fair"))
	if s != "rain" and s != "snow":
		return s
	var d = defs if defs != null else world._defs
	if d == null:
		return s
	return "snow" if freezing(world, d) else "rain"


## 0.61: cold enough now for what falls to fall as snow (the air below snow_below_c).
static func freezing(world, defs) -> bool:
	return air_temp(world, defs, world.time) < float(defs.config.climate.get("weather", {}).get("snow_below_c", 1.0))


static func wet(world) -> bool:
	return String(world.weather.get("sky", "fair")) != "fair"


## A summer drought: the fair days in a row reach the config's drought_days.
## 1.0: the map's band may ask fewer or more of them, and allow other seasons (Climate).
static func drought(world, defs) -> bool:
	var cfg: Dictionary = defs.config.climate.get("weather", {})
	return not cfg.is_empty() and int(world.weather.get("dry", 0)) >= Climate.drought_days(world, defs) \
			and Clock.season(world.time, defs.config.calendar) in Climate.drought_seasons(world, defs)


## 1.0: the fair days in a row that make a drought on this map (the climate's drought_days in a
## temperate land).
static func drought_days(world, defs) -> int:
	return Climate.drought_days(world, defs)


## How much colder it feels out in today's weather with no protection, C.
static func exposure_c(world, defs) -> float:
	var cfg: Dictionary = defs.config.climate.get("weather", {})
	match sky(world, defs):
		"rain":
			return float(cfg.get("wet_c", 0.0))
		"storm":
			return float(cfg.get("storm_c", 0.0))
		"snow":
			return float(cfg.get("snow_c", 0.0))
	return 0.0


## The words for today's sky ("" when fair), for the screen.
static func words(world, defs) -> String:
	match sky(world, defs):
		"rain":
			return "Rain"
		"storm":
			return "Snowstorm" if freezing(world, defs) else "Storm"
		"snow":
			return "Snow"
	return "Drought" if drought(world, defs) else ""


## The air temperature, C, at time t (today's swing included when t is today). The value
## for the current moment is remembered: every person asks for it every minute.
static func air_temp(world, defs, t: int) -> float:
	if t == world._air_at and world.weather.get("offset", 0.0) == world._air_offset:
		return world._air
	var v := _air_temp(world, defs, t)
	if t == world.time:
		world._air_at = t
		world._air_offset = world.weather.get("offset", 0.0)
		world._air = v
	return v


static func _air_temp(world, defs, t: int) -> float:
	var cal: Dictionary = defs.config.calendar
	var range := _season_range(t, cal, Climate.temperature(world, defs))   # 1.0: the map's band shifts the seasons
	var h := float(t % Clock.DAY) / Clock.HOUR
	# A day's curve: coldest before dawn, warmest mid-afternoon, a cosine between.
	var x: float
	if h >= COLDEST_HOUR and h <= WARMEST_HOUR:
		x = (h - COLDEST_HOUR) / (WARMEST_HOUR - COLDEST_HOUR)
	else:
		var since := h - WARMEST_HOUR if h > WARMEST_HOUR else h + 24.0 - WARMEST_HOUR
		x = 1.0 - since / (24.0 - (WARMEST_HOUR - COLDEST_HOUR))
	var warmth := 0.5 - 0.5 * cos(PI * x)
	var offset: float = world.weather.get("offset", 0.0) if world.weather.get("day", -1) == Clock.day(t) else 0.0
	return lerpf(range.x, range.y, warmth) + offset


## [coldest, warmest] for the moment: the season's own for its first two-thirds, then
## moving linearly toward the next season's, which it reaches as that season begins.
const HOLD := 2.0 / 3.0


## (public for Farming.frost_in_days: the climate's curve with no day's weather on it)
static func season_range(t: int, cal: Dictionary, temps: Dictionary) -> Vector2:
	return _season_range(t, cal, temps)


static func _season_range(t: int, cal: Dictionary, temps: Dictionary) -> Vector2:
	var sd: int = cal.season_days
	var n: int = cal.seasons.size()
	var pos := float(Clock.day(t) % (sd * n)) + float(t % Clock.DAY) / Clock.DAY  # days into the year
	var i := int(pos / sd)
	var into := (pos - i * sd) / sd                                               # 0..1 through the season
	var f := 0.0 if into < HOLD else (into - HOLD) / (1.0 - HOLD)
	var a: Array = temps[cal.seasons[i % n]]
	var b: Array = temps[cal.seasons[(i + 1) % n]]
	return Vector2(lerpf(a[0], b[0], f), lerpf(a[1], b[1], f))
