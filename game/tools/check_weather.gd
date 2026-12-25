extends SceneTree
## Weather (0.31, systems/weather.gd): rain, storms, snow and summer droughts, and what they
## do: the cold out in them (a roof or a cape keeps it off), fields watered by rain and
## parched in a drought, things left out spoiling faster. tests/test_weather.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Clock := preload("res://sim/core/clock.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Codec := preload("res://sim/save/codec.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["a_year_has_its_weather", "the_same_seed_the_same_sky", "out_in_the_rain_is_colder",
			"rain_waters_the_fields_and_drought_parches_them", "the_sky_is_saved"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func _year(w: World) -> Dictionary:
	var by := {}
	var droughts := 0
	for d in 4 * Clock.year_days(defs.config.calendar):
		w.time += Clock.DAY
		Weather.update(w, defs)
		var key := "%s %s" % [Clock.season(w.time, defs.config.calendar), Weather.sky(w)]
		by[key] = int(by.get(key, 0)) + 1
		if Weather.drought(w, defs):
			droughts += 1
		var air := Weather.air_temp(w, defs, w.time)   # 0.61: snow only while the air is below snow_below_c, rain above
		if Weather.sky(w) == "snow" and air >= float(defs.config.climate.weather.snow_below_c):
			return {"bad": "snow at %.1f °C" % air}
		if Weather.sky(w) == "rain" and air < float(defs.config.climate.weather.snow_below_c):
			return {"bad": "rain at %.1f °C" % air}
	by["droughts"] = droughts
	return by


func a_year_has_its_weather() -> String:
	var by := _year(_world())
	if by.has("bad"):
		return by.bad
	print("  four years: %s" % [by])
	var wet := 0
	var all := 0
	for k in by:
		if k == "droughts":
			continue
		all += int(by[k])
		if not String(k).ends_with("fair"):
			wet += int(by[k])
	var share := float(wet) / float(all)
	if share < 0.15 or share > 0.5:
		return "about a quarter to a third of days should be wet, were %.2f" % share
	if int(by.get("winter snow", 0)) == 0:
		return "winter should see snow"
	if int(by.get("summer snow", 0)) > 0:
		return "no snow in summer"
	if int(by.get("summer storm", 0)) + int(by.get("spring storm", 0)) + int(by.get("autumn storm", 0)) == 0:
		return "storms come too"
	if int(by.droughts) == 0:
		return "four summers should see a drought day or two"
	return ""


func the_same_seed_the_same_sky() -> String:
	return "" if JSON.stringify(_year(_world(3))) == JSON.stringify(_year(_world(3))) else "the same seed should give the same weather"


func out_in_the_rain_is_colder() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.inventory = pc.inventory.filter(func(s): return float(defs.get_def("items", s.item).get("properties", {}).get("weatherproofing", 0.0)) <= 0.0)
	var spot := Vector2i(60, 140)
	while w.structure_at(spot) != null or not w.map.walkable(spot):
		spot += Vector2i(1, 0)
	pc.pos = spot
	w.weather["sky"] = "fair"
	var fair := Needs.felt_temperature(w, defs, pc)
	w.weather["sky"] = "rain"
	var rain := Needs.felt_temperature(w, defs, pc)
	if absf(fair - rain - float(defs.config.climate.weather.wet_c)) > 0.01:
		return "out in the rain with nothing to keep it off should feel %s colder: %s -> %s" % [defs.config.climate.weather.wet_c, fair, rain]
	w.weather["sky"] = "storm"
	if Needs.felt_temperature(w, defs, pc) >= rain:
		return "a storm is colder than rain"
	w.weather["sky"] = "rain"
	Inventory.add(pc.inventory, "reed_cape", 1)
	w.ledger_change("reed_cape", 1)
	var caped := Needs.felt_temperature(w, defs, pc)
	if caped <= rain or caped >= fair + float(defs.get_def("items", "reed_cape").properties.get("insulation", 0)) * 1.0:
		return "a reed cape keeps some of the rain off: %s (bare %s)" % [caped, rain]
	# Under the hut's roof the rain doesn't reach.
	var hut = null
	for s in w.structures:
		if s.type == "hut":
			hut = s
			break
	pc.pos = Vector2i(hut.pos[0], hut.pos[1]) + Vector2i(1, 1)
	w.weather["sky"] = "fair"
	var in_fair := Needs.felt_temperature(w, defs, pc)
	w.weather["sky"] = "storm"
	return "" if absf(Needs.felt_temperature(w, defs, pc) - in_fair) < 0.01 else "under a roof a storm makes no difference"


func rain_waters_the_fields_and_drought_parches_them() -> String:
	var w := _world()
	var field := {"id": w.new_id(), "type": "field", "pos": [70, 150]}
	w.structures.append(field)
	field["crop"] = {"id": "turnip", "sown": w.time, "progress": 2.0, "tended": w.time - 4 * Clock.DAY, "neglect": 0, "failed": ""}
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "rain", "dry": 0}
	var t0 := int(field.crop.tended)
	Farming.day(w, defs)
	# 0.45: the rain is a watering of its own (Farming.RAIN_DAYS without a hand), not a shift of the last tending
	if int(field.crop.get("watered", -1)) != w.time or int(field.crop.tended) != t0 or int(field.crop.neglect) != 0 \
			or Farming.due_at(w, defs, field.crop) != w.time + Farming.RAIN_DAYS * Clock.DAY:
		return "a wet day waters the field: %s" % [field.crop]
	# Summer, a dry spell: a field untended two days counts neglect.
	w.time = Clock.year_seconds(defs.config.calendar) / 4 + 5 * Clock.DAY
	if Clock.season(w.time, defs.config.calendar) != "summer":
		return "the test wants a summer day"
	field.crop.tended = w.time - 3 * Clock.DAY
	field.crop.neglect = 0
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": int(defs.config.climate.weather.drought_days)}
	Farming.day(w, defs)
	if int(field.crop.neglect) != 1:
		return "in a drought, three days untended is neglect: %s" % [field.crop]
	w.weather.dry = 0
	field.crop.neglect = 0
	Farming.day(w, defs)
	return "" if int(field.crop.neglect) == 0 else "without the drought, three days untended is fine"


func the_sky_is_saved() -> String:
	var w := _world()
	w.weather["sky"] = "storm"
	w.weather["dry"] = 0
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world
	return "" if Weather.sky(again) == "storm" else "the day's sky should survive a save: %s" % [again.weather]
