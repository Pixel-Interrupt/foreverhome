extends SceneTree
## 1.0 (ask climate_rows): climate by world-map row (sim/systems/climate.gd, sim/systems/weather.gd).
##   godot --headless --path game --script res://tools/check_climate100.gd [-- --only NAME]
## - a_new_world_is_five_rows_and_starts_temperate: a new world's cylinder is five rows deep, the
##   new-world screen's default land is on a temperate row for every seed, and a world begun there
##   is temperate.
## - bands_for_five_and_four_rows: five rows are cold, temperate, equatorial, temperate, cold; four
##   (a world made before 1.0) cold, temperate, temperate, cold, with no equator; the picker's words
##   for both.
## - a_temperate_map_runs_as_before: a temperate map's year of weather (every 3 h: the air, the sky,
##   drought) is the same, value for value and draw for draw, as a world of one map's (no band at
##   all: the feature off), and its frost forecast too.
## - a_cold_map_is_colder_with_rarer_drought: over twenty simulated years, colder in every season,
##   more snow, and fewer drought days; its frost comes sooner; the cold reaches the player's warmth.
## - an_equatorial_map_is_warmer_with_more_drought: over twenty years, warmer in every season, a mild
##   winter, and more drought days, in spring too.
## - a_four_row_world_works_without_an_equator: a world whose atlas is four rows deep (made before
##   1.0) keeps four through a save and a load, reads its bands from them (its row 2 temperate, row 3
##   cold), runs temperate weather as before, and its south edge ends below row 3.
## - save_and_reload_holds: a world begun on a cold row saves and loads with five rows and its band,
##   and its weather goes on the same after the load.
## - the_cost_is_a_lookup: what a band costs the air's reading, and making a five-row atlas (printed).

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Atlas := preload("res://sim/systems/atlas.gd")
const Climate := preload("res://sim/systems/climate.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Years := preload("res://sim/systems/years.gd")
const NewWorld := preload("res://view/new_world_screen.gd")
const OldMap := preload("res://view/old_map.gd")
const Args := preload("res://tools/args.gd")

const UTC := "2026-12-23T00:00:00Z"
const V := "1.0.0-check"
const SEED := 4242
const YEARS := 20

var defs: Defs
var out_dir := ""
var _base: World = null
var _snap := {}


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	out_dir = ProjectSettings.globalize_path("user://check_climate100")
	var args := Args.parse()
	var names := ["a_new_world_is_five_rows_and_starts_temperate", "bands_for_five_and_four_rows", "a_temperate_map_runs_as_before",
			"a_cold_map_is_colder_with_rarer_drought", "an_equatorial_map_is_warmer_with_more_drought",
			"a_four_row_world_works_without_an_equator", "save_and_reload_holds", "the_cost_is_a_lookup"]
	var only := String(args.get("only", ""))
	if only != "":
		names = names.filter(func(n): return n == only)
	var failed := 0
	for name in names:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ----------------------------------------------------------------------------------------

## A new world begun on map `k` of its cylinder, as the new-world screen begins one.
func begun(k: String) -> World:
	var w := World.new()
	w.found(defs, SEED, UTC, true, {"map": "made", "map_seed": Atlas.cell_seed(SEED, k)})
	Atlas.begin_world(w, defs, k)
	w._defs = defs
	return w


## One founded world, its weather state kept to be put back before each year of weather.
func base() -> World:
	if _base == null:
		_base = begun("0,1")
		var home = _base.entities[_base.homestead]
		_snap = {"time": _base.time, "weather": _base.weather.duplicate(true), "seed": _base.rng.seed, "state": _base.rng.state,
				"years": home.ai.get(Years.KEY, {}).duplicate(true), "cell": _base.cell, "atlas": _base.atlas.duplicate(true)}
	return _base


## A cylinder `rows` deep (four: as a world made before 1.0 has).
func atlas_of(rows: int) -> Dictionary:
	var a: Dictionary = _snap.atlas.duplicate(true)
	if rows == 4:
		for k in a.maps.keys():
			if Atlas.cell_of(String(k)).y >= 4:
				a.maps.erase(k)
		a["rows"] = 4
	return a


## The base world's weather lived `days` days from the same start and the same draws, on map `cell`
## of a cylinder `rows` deep ("" a world of one map: no band at all). Every 3 h: the air, the sky,
## and whether it is a drought.
func weather_run(cell: String, rows: int, days: int) -> Dictionary:
	var w := base()
	var home = w.entities[w.homestead]
	w.rng.seed = int(_snap.seed)
	w.rng.state = int(_snap.state)
	w.weather = _snap.weather.duplicate(true)
	home.ai[Years.KEY] = _snap.years.duplicate(true)
	w.cell = cell
	w.atlas = atlas_of(rows) if cell != "" else {}
	w._air_at = -1
	var t0 := int(_snap.time)
	var cal: Dictionary = defs.config.calendar
	var temps := PackedFloat64Array()
	var skies := PackedStringArray()
	var by := {}
	var drought := {}
	var snow := 0
	var frost := PackedInt32Array()
	for d in days:
		for h in range(0, 24, 3):
			w.time = t0 + d * Clock.DAY + h * Clock.HOUR
			Weather.update(w, defs)
			var a := Weather.air_temp(w, defs, w.time)
			var sky := Weather.sky(w, defs)
			temps.append(a)
			skies.append(sky)
			var s := Clock.season(w.time, cal)
			var m: Array = by.get(s, [0.0, 0])
			by[s] = [float(m[0]) + a, int(m[1]) + 1]
			if sky == "snow" or (sky == "storm" and Weather.freezing(w, defs)):
				snow += 1
			if h == 12 and Weather.drought(w, defs):
				drought[s] = int(drought.get(s, 0)) + 1
		if d % 15 == 7:
			frost.append(Farming.frost_in_days(w, defs, "barley"))
	var means := {}
	for s in by:
		means[s] = float(by[s][0]) / maxf(1.0, float(by[s][1]))
	var dsum := 0
	for s in drought:
		dsum += int(drought[s])
	w.time = t0
	w.cell = String(_snap.cell)
	w.atlas = _snap.atlas.duplicate(true)
	return {"temps": temps, "skies": skies, "means": means, "drought": drought, "drought_days": dsum, "snow": snow, "frost": frost}


func _means_words(r: Dictionary) -> String:
	var bits := []
	for s in defs.config.calendar.seasons:
		bits.append("%s %.1f" % [s, float(r.means.get(s, 0.0))])
	return ", ".join(bits)


func _rm(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for sub in DirAccess.get_directories_at(d):
		_rm(d.path_join(sub))
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	DirAccess.remove_absolute(d)


func store(name: String) -> Store:
	var d := out_dir.path_join(name)
	_rm(d)
	DirAccess.make_dir_recursive_absolute(d)
	return Store.new(d)


# --- scenarios --------------------------------------------------------------------------------------

func a_new_world_is_five_rows_and_starts_temperate() -> String:
	if Atlas.ROWS != 5:
		return "Atlas.ROWS is %d" % Atlas.ROWS
	for s in [0, 1, 7, 10, 11, 25, 99, 12345, 987654321]:
		var k := NewWorld.default_cell(s)
		var at := Atlas.cell_of(k)
		if Climate.band_of(at.y, Atlas.ROWS) != Climate.TEMPERATE:
			return "seed %d starts on %s, %s" % [s, k, Climate.band_of(at.y, Atlas.ROWS)]
	var w := base()
	var a: Dictionary = w.atlas
	if int(a.get("rows", 0)) != 5 or a.maps.size() != Atlas.COLS * 5:
		return "a new atlas: %s rows, %d maps" % [a.get("rows"), a.maps.size()]
	for c in Atlas.COLS:
		if not a.maps.has(Atlas.key(c, 4)):
			return "no map at row 4"
	if Atlas.neighbour(a, "0,3", Atlas.SOUTH) != "0,4" or Atlas.neighbour(a, "0,4", Atlas.SOUTH) != "":
		return "the fifth row's edges: %s / %s" % [Atlas.neighbour(a, "0,3", Atlas.SOUTH), Atlas.neighbour(a, "0,4", Atlas.SOUTH)]
	if Climate.band(w) != Climate.TEMPERATE:
		return "begun on %s: %s" % [w.cell, Climate.band(w)]
	return ""


func bands_for_five_and_four_rows() -> String:
	var five := []
	var four := []
	for r in 5:
		five.append(Climate.band_of(r, 5))
	for r in 4:
		four.append(Climate.band_of(r, 4))
	if five != ["cold", "temperate", "equatorial", "temperate", "cold"]:
		return "five rows: %s" % [five]
	if four != ["cold", "temperate", "temperate", "cold"] or four.has("equatorial"):
		return "four rows: %s" % [four]
	if Climate.temperate_rows(5) != [1, 3] or Climate.temperate_rows(4) != [1, 2]:
		return "temperate rows %s / %s" % [Climate.temperate_rows(5), Climate.temperate_rows(4)]
	# the picker's words and seasons, for both
	var words5 := []
	var seasons5 := []
	for r in 5:
		words5.append(OldMap.row_words(r, 5) + "; " + OldMap.climate_words(r, 5))
		seasons5.append(OldMap.season_of_row(r, 5))
	var words4 := []
	for r in 4:
		words4.append(OldMap.row_words(r, 4))
	if words4 != ["far north, at the world's end", "north", "south", "far south, at the world's end"]:
		return "four rows' words: %s" % [words4]
	if seasons5 != ["winter", "summer", "dry", "summer", "winter"]:
		return "five rows' seasons: %s" % [seasons5]
	if not String(words5[2]).begins_with("middle of the world") or not String(words5[2]).contains("droughts are common"):
		return "the equator's words: %s" % words5[2]
	if not String(words5[1]).contains("recommended for a first world") or not String(words5[3]).contains("recommended") or String(words5[0]).contains("recommended"):
		return "the recommended start's words: %s" % [words5]
	for r in 5:
		if OldMap.recommended_row(r, 5) != (r == 1 or r == 3):
			return "row %d marked %s" % [r, OldMap.recommended_row(r, 5)]
	return ""


func a_temperate_map_runs_as_before() -> String:
	var days := 2 * Clock.year_days(defs.config.calendar)
	var off := weather_run("", 5, days)
	var on5 := weather_run("0,1", 5, days)
	var on5b := weather_run("3,3", 5, days)
	if off.temps.is_empty() or off.temps != on5.temps or off.temps != on5b.temps:
		return "the air differs on a temperate map"
	if off.skies != on5.skies or off.skies != on5b.skies:
		return "the sky differs on a temperate map"
	if off.drought != on5.drought or off.frost != on5.frost:
		return "drought %s / %s, frost %s / %s" % [off.drought, on5.drought, off.frost, on5.frost]
	if Climate.temperature(base(), defs) != defs.config.climate.temperature:
		return "the temperate table is not the climate's own"
	print("  temperate, %d days: %s; drought days %s; snow samples %d" % [days, _means_words(on5), on5.drought, on5.snow])
	return ""


func a_cold_map_is_colder_with_rarer_drought() -> String:
	var days := YEARS * Clock.year_days(defs.config.calendar)
	var t := weather_run("0,1", 5, days)
	var c := weather_run("0,0", 5, days)
	var c4 := weather_run("0,4", 5, days)
	print("  temperate: %s; drought days %d; snow %d" % [_means_words(t), t.drought_days, t.snow])
	print("  cold:      %s; drought days %d; snow %d" % [_means_words(c), c.drought_days, c.snow])
	for s in defs.config.calendar.seasons:
		if float(c.means[s]) > float(t.means[s]) - 2.0:
			return "%s not colder: %.1f against %.1f" % [s, c.means[s], t.means[s]]
	if c.snow <= t.snow * 1.2:
		return "no more snow: %d against %d" % [c.snow, t.snow]
	if c.drought_days * 2 > t.drought_days:
		return "drought not rarer: %d against %d days" % [c.drought_days, t.drought_days]
	if c4.drought_days * 2 > t.drought_days or float(c4.means.winter) > float(t.means.winter) - 2.0:
		return "the bottom row isn't cold too"
	# a cold land's frost comes sooner (Farming's forecast reads the band)
	var later := 0
	for i in mini(t.frost.size(), c.frost.size()):
		if c.frost[i] > t.frost[i]:
			later += 1
	if later > 0 or c.frost == t.frost:
		return "frost forecast: cold %s, temperate %s" % [c.frost.slice(0, 8), t.frost.slice(0, 8)]
	# ...and the cold reaches the player: what they feel out of doors at the same moment
	var w := base()
	w.cell = "0,1"
	w._air_at = -1
	var pc = w.pc_entity()
	var felt_t := Needs.felt_temperature(w, defs, pc)
	w.cell = "0,0"
	w._air_at = -1
	var felt_c := Needs.felt_temperature(w, defs, pc)
	w.cell = String(_snap.cell)
	w._air_at = -1
	if felt_c > felt_t - 2.0:
		return "the player feels %.1f on a cold map, %.1f on a temperate one" % [felt_c, felt_t]
	return ""


func an_equatorial_map_is_warmer_with_more_drought() -> String:
	var days := YEARS * Clock.year_days(defs.config.calendar)
	var t := weather_run("0,1", 5, days)
	var e := weather_run("0,2", 5, days)
	print("  equatorial: %s; drought days %s (temperate %s); snow %d" % [_means_words(e), e.drought, t.drought, e.snow])
	for s in defs.config.calendar.seasons:
		if float(e.means[s]) < float(t.means[s]) + 2.0:
			return "%s not warmer: %.1f against %.1f" % [s, e.means[s], t.means[s]]
	if float(e.means.winter) < -2.0 or float(e.means.winter) < float(t.means.winter) + 7.0:
		return "the winter isn't mild: %.1f" % e.means.winter
	if e.drought_days < t.drought_days * 1.5:
		return "drought not commoner: %d against %d days" % [e.drought_days, t.drought_days]
	if int(e.drought.get("spring", 0)) <= 0 or int(t.drought.get("spring", 0)) != 0:
		return "spring droughts: %s / %s" % [e.drought.get("spring", 0), t.drought.get("spring", 0)]
	if e.snow >= t.snow:
		return "as much snow: %d against %d" % [e.snow, t.snow]
	return ""


func a_four_row_world_works_without_an_equator() -> String:
	var w := begun("0,2")
	var a: Dictionary = w.atlas
	for k in a.maps.keys():
		if Atlas.cell_of(String(k)).y >= 4:
			a.maps.erase(k)
	a["rows"] = 4
	if Climate.band(w) != Climate.TEMPERATE:
		return "row 2 of four: %s" % Climate.band(w)
	var st := store("four")
	if st.save(w, defs, V) != OK:
		return "the save"
	st.flush()
	var l := st.load_world(defs)
	var w2 = l.world
	if w2 == null:
		return "the load: %s" % [l.get("problems")]
	if int(w2.atlas.get("rows", 0)) != 4 or w2.atlas.maps.size() != Atlas.COLS * 4:
		return "loaded: %s rows, %d maps" % [w2.atlas.get("rows"), w2.atlas.maps.size()]
	if Climate.band(w2) != Climate.TEMPERATE or Climate.band_at(w2.atlas, "0,3") != Climate.COLD or Climate.band_at(w2.atlas, "0,1") != Climate.TEMPERATE:
		return "bands: %s %s %s" % [Climate.band(w2), Climate.band_at(w2.atlas, "0,3"), Climate.band_at(w2.atlas, "0,1")]
	for k in w2.atlas.maps:
		if Climate.band_at(w2.atlas, String(k)) == Climate.EQUATORIAL:
			return "an equator in a world of four: %s" % k
	if Atlas.neighbour(w2.atlas, "0,3", Atlas.SOUTH) != "" or Atlas.neighbour(w2.atlas, "0,2", Atlas.SOUTH) != "0,3":
		return "the south edge: %s" % Atlas.neighbour(w2.atlas, "0,3", Atlas.SOUTH)
	# its weather is temperate's, as before (the base world's draws on a four-row cylinder)
	base()
	var days := Clock.year_days(defs.config.calendar)
	var off := weather_run("", 4, days)
	var on4 := weather_run("0,2", 4, days)
	var cold4 := weather_run("0,3", 4, days)
	if off.temps != on4.temps or off.skies != on4.skies:
		return "row 2 of four is not temperate's weather"
	if float(cold4.means.winter) > float(on4.means.winter) - 2.0:
		return "row 3 of four is not cold"
	# and the screen's words for it
	var line := "in the %s; %s" % [OldMap.row_words(3, 4), OldMap.climate_words(3, 4)]
	if not line.contains("far south") or not line.contains("cold"):
		return line
	return ""


func save_and_reload_holds() -> String:
	var w := begun("0,0")
	if Climate.band(w) != Climate.COLD or int(w.atlas.rows) != 5:
		return "begun on 0,0: %s, %s rows" % [Climate.band(w), w.atlas.get("rows")]
	var st := store("cold")
	if st.save(w, defs, V) != OK:
		return "the save"
	st.flush()
	var l := st.load_world(defs)
	var w2 = l.world
	if w2 == null:
		return "the load: %s" % [l.get("problems")]
	w2._defs = defs
	if int(w2.atlas.get("rows", 0)) != 5 or String(w2.cell) != "0,0" or Climate.band(w2) != Climate.COLD:
		return "loaded: %s rows, %s, %s" % [w2.atlas.get("rows"), w2.cell, Climate.band(w2)]
	if Climate.temperature(w2, defs) == defs.config.climate.temperature:
		return "the loaded cold land has temperate's seasons"
	# its weather goes on the same, loaded or not
	var t0 := int(w.time)
	for d in 40:
		for h in [5, 15]:
			w.time = t0 + d * Clock.DAY + h * Clock.HOUR
			w2.time = w.time
			Weather.update(w, defs)
			Weather.update(w2, defs)
			var a := Weather.air_temp(w, defs, w.time)
			var b := Weather.air_temp(w2, defs, w2.time)
			if absf(a - b) > 1e-6 or Weather.sky(w, defs) != Weather.sky(w2, defs) or Weather.drought(w, defs) != Weather.drought(w2, defs):
				return "day %d %d:00: %.6f %s against %.6f %s" % [d, h, a, Weather.sky(w, defs), b, Weather.sky(w2, defs)]
	return ""


func the_cost_is_a_lookup() -> String:
	var w := base()
	var n := 50000
	var out := []
	for cell in ["", "0,1", "0,0", "0,2"]:
		w.cell = cell
		w.atlas = _snap.atlas.duplicate(true) if cell != "" else {}
		var t0 := Time.get_ticks_usec()
		var x := 0.0
		for i in n:
			x += Weather._air_temp(w, defs, int(_snap.time) + i * 60)
		out.append("%s %.2f µs" % [cell if cell != "" else "one map", float(Time.get_ticks_usec() - t0) / n])
	w.cell = String(_snap.cell)
	w.atlas = _snap.atlas.duplicate(true)
	print("  an air reading (Weather._air_temp): %s" % ", ".join(out))
	var t1 := Time.get_ticks_usec()
	for i in 5:
		Atlas.new_atlas(defs, SEED + i, "0,1")
	var five := float(Time.get_ticks_usec() - t1) / 5000.0
	print("  a five-row atlas (the new-world screen's, once a seed): %.1f ms for %d maps" % [five, Atlas.COLS * Atlas.ROWS])
	return ""
