extends RefCounted
## 1.0 (ask climate_rows; the designer, 2026-12-21 and 2026-12-23: "five row worlds. Top and bottom
## rows - cold. Middle row - equatorial. warmer than usual. droughts more common. The remaining two
## rows - temperate, recommended starting zone for new players"): a map's climate by its row of the
## world (sim/systems/atlas.gd's cylinder).
##
## **The bands.** The top and bottom rows are `cold`; in a world of five rows or more with a middle
## row, that row is `equatorial`; every other row is `temperate`. A world of four rows (made before
## 1.0, the designer's own) has no middle row, so no equator: rows 0 and 3 cold, 1 and 2 temperate.
## A world of one map (no `cell`, or no atlas: the checks' hand-made maps) is temperate.
##
## **The numbers are data** (`climate.bands` in data/config/world.json, Schema "climate_band"): per
## band a temperature offset a season (`temp_c`, added to both ends of `climate.temperature`), a
## multiplier on a season's wet-day chance (`wet_mult`), the fair days in a row that make a drought
## (`drought_days`) and the seasons a drought can come in (`drought_seasons`). **Temperate has no
## entry and must not have one**: it is the climate as it was before 1.0, the same table, the same
## chances and the same draws, so a temperate map runs bit for bit as before.
##
## One lookup a map: the band is worked out from the world's cell and row count and kept on the
## World while neither changes (`_climate_*`, not saved); the shifted temperature table is made
## once a band and kept. Nothing here draws on `world.rng`.

const COLD := "cold"
const TEMPERATE := "temperate"
const EQUATORIAL := "equatorial"
const OLD_ROWS := 4            # an atlas that does not say its rows is from before 1.0: four
const NONE := {}
const SUMMER_ONLY := ["summer"]

static var _temps := {}        # band -> [defs, the shifted table]


## The band of row `row` in a world `rows` deep.
static func band_of(row: int, rows: int) -> String:
	if rows < 3 or row < 0 or row >= rows:
		return TEMPERATE
	if row == 0 or row == rows - 1:
		return COLD
	if rows >= 5 and rows % 2 == 1 and row == rows / 2:
		return EQUATORIAL
	return TEMPERATE


## The rows of a world `rows` deep that are temperate (the recommended start), top first.
static func temperate_rows(rows: int) -> Array:
	var out := []
	for r in rows:
		if band_of(r, rows) == TEMPERATE:
			out.append(r)
	return out


static func rows_of(atlas: Dictionary) -> int:
	return int(atlas.get("rows", OLD_ROWS))


## The band of map `k` ("c,r") on `atlas`.
static func band_at(atlas: Dictionary, k: String) -> String:
	var i := k.find(",")
	if i <= 0 or atlas.is_empty():
		return TEMPERATE
	return band_of(k.substr(i + 1).to_int(), rows_of(atlas))


## The live map's band.
static func band(world) -> String:
	var k: String = world.cell
	if k == "" or world.atlas.is_empty():
		return TEMPERATE
	var rows := rows_of(world.atlas)
	if k != world._climate_cell or rows != world._climate_rows:
		world._climate_cell = k
		world._climate_rows = rows
		world._climate_band = band_at(world.atlas, k)
	return world._climate_band


## The live map's band's numbers ({} for temperate, or a band the data leaves out).
static func cfg(world, defs) -> Dictionary:
	var b := band(world)
	if b == TEMPERATE:
		return NONE
	return defs.config.climate.get("bands", NONE).get(b, NONE)


## season -> [coldest, warmest] for the live map: `climate.temperature` itself for temperate.
static func temperature(world, defs) -> Dictionary:
	var base: Dictionary = defs.config.climate.temperature
	var b := band(world)
	if b == TEMPERATE:
		return base
	var got = _temps.get(b)
	if got != null and got[0] == defs:
		return got[1]
	var off: Dictionary = defs.config.climate.get("bands", NONE).get(b, NONE).get("temp_c", NONE)
	if off.is_empty():
		return base
	var out := {}
	for s in base:
		var d := float(off.get(s, 0.0))
		out[s] = [float(base[s][0]) + d, float(base[s][1]) + d]
	_temps[b] = [defs, out]
	return out


## The wet-day chance's multiplier this season (1 for temperate).
static func wet_mult(world, defs, season: String) -> float:
	return float(cfg(world, defs).get("wet_mult", NONE).get(season, 1.0))


## The fair days in a row that make a drought on the live map.
static func drought_days(world, defs) -> int:
	var c := cfg(world, defs)
	if c.has("drought_days"):
		return int(c.drought_days)
	return int(defs.config.climate.get("weather", NONE).get("drought_days", 6))


## The seasons a drought can come in on the live map (summer alone for temperate).
static func drought_seasons(world, defs) -> Array:
	return cfg(world, defs).get("drought_seasons", SUMMER_ONLY)
