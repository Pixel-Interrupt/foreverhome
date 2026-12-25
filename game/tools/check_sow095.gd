extends SceneTree
## 0.95 (playtest: "Mabel replanted all our fields in autumn and now they'll get killed by frost and
## we won't have any seeds for spring, no wonder I keep seeing dead fields in other villages in
## winter"): villagers sow only what is likely to ripen before frost (Farming.ripens_in_time, in
## every tier through Farming.next_job); the player is told on the sowing's words, not stopped.
##   godot --headless --path game --script res://tools/check_sow095.gd [-- --playtest /abs/world.json]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n". tests/test_sow095.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Clock := preload("res://sim/core/clock.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Places := preload("res://sim/systems/places.gd")
const Inventory := preload("res://sim/systems/inventory.gd")

var defs
var playtest := ""


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var args := OS.get_cmdline_user_args()
	var i := args.find("--playtest")
	if i >= 0 and i + 1 < args.size():
		playtest = args[i + 1]
	for name in ["early_sowings_ripen_in_time", "late_summer_sowings_are_too_late", "every_crop_has_a_window",
			"a_villager_sows_in_spring_not_late_summer", "the_player_is_told", "the_designers_world"]:
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(season: int, day: int) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	_at(w, season, day)
	return w


func _at(w: World, season: int, day: int) -> void:
	w.time = (4 * int(defs.config.calendar.season_days) + season * int(defs.config.calendar.season_days) + day - 1) * Clock.DAY + 9 * Clock.HOUR


func _sow_of(crop: String) -> String:
	for pid in Farming.sow_processes(defs):
		if String(defs.get_def("processes", pid).plants) == crop:
			return pid
	return ""


func early_sowings_ripen_in_time() -> String:
	var w := _world(0, 2)
	for crop in ["barley", "rye", "turnip", "cabbage", "carrot"]:
		var pid := _sow_of(crop)
		if pid == "":
			continue
		if not Farming.ripens_in_time(w, defs, pid):
			return "%s on spring day 2 counted too late (frost in %d days)" % [crop, Farming.frost_in_days(w, defs, crop)]
	return ""


func late_summer_sowings_are_too_late() -> String:
	# Mabel's sowings: rye on summer day 10, cabbage and carrot on summer day 11
	var w := _world(1, 10)
	if Farming.ripens_in_time(w, defs, _sow_of("rye")):
		return "rye on summer day 10 counted in time (frost in %d days, grows %d)" % [Farming.frost_in_days(w, defs, "rye"), int(defs.get_def("crops", "rye").grow_days)]
	_at(w, 1, 11)
	for crop in ["cabbage", "carrot"]:
		if Farming.ripens_in_time(w, defs, _sow_of(crop)):
			return "%s on summer day 11 counted in time" % crop
	return ""


## Each crop sown in spring or summer has a stretch of days it may be sown, and the last of them
## ripens before the climate's coldest hour (less the worst swing) reaches its frost.
func every_crop_has_a_window() -> String:
	var w := _world(0, 1)
	var sd := int(defs.config.calendar.season_days)
	var out := []
	for pid in Farming.sow_processes(defs):
		var crop := String(defs.get_def("processes", pid).plants)
		var last := -1
		var n := 0
		for d in range(0, 2 * sd):
			_at(w, d / sd, d % sd + 1)
			if Farming.in_season(w, defs, pid) and Farming.ripens_in_time(w, defs, pid):
				last = d
				n += 1
		var seasons: Array = defs.get_def("processes", pid).get("requires", {}).get("season", [])
		if (seasons.has("spring") or seasons.has("summer")) and n == 0:
			return "%s can never be sown" % crop
		out.append("%s %s" % [crop, ("to %s day %d" % [["spring", "summer"][last / sd], last % sd + 1]) if last >= 0 else "none"])
	print("  last sowing days: " + ", ".join(out))
	return ""


func _bare_field_village(w: World) -> Array:
	for e in w.living_people():
		if e.id == w.pc or Places.home_id(w, e) == "":
			continue
		var home: Rect2i = Places.home_area(w, e)
		var fields: Array = Farming.fields_in(w, defs, home)
		if fields.is_empty():
			continue
		return [e, home, fields]
	return []


func a_villager_sows_in_spring_not_late_summer() -> String:
	var w := _world(0, 3)
	var got: Array = _bare_field_village(w)
	if got.is_empty():
		return "no village with fields"
	var e = got[0]
	var home: Rect2i = got[1]
	for f in got[2]:
		f.erase("crop")
	# only rye seed to hand
	e.inventory.append({"item": "rye_seed", "qty": 20, "spoil": 0.0})
	w.ledger_change("rye_seed", 20)
	var store = Places.store(w, defs, e, home)
	var spring := Farming.next_job(w, defs, e, home, store)
	_at(w, 1, 10)
	var late := Farming.next_job(w, defs, e, home, store)
	var sowing := func(j: Dictionary) -> bool:
		return not j.is_empty() and defs.get_def("processes", String(j.get("pid", ""))).has("plants")
	if not sowing.call(spring):
		return "no sowing in spring: %s" % [spring]
	if sowing.call(late) and String(defs.get_def("processes", String(late.pid)).plants) == "rye":
		return "rye sown on summer day 10: %s" % [late]
	return ""


func the_player_is_told() -> String:
	var w := _world(1, 10)
	var words := Farming.ripen_words(w, defs, _sow_of("rye"))
	if not words.begins_with("Too late in the year"):
		return "no word: '%s'" % words
	_at(w, 0, 2)
	if Farming.ripen_words(w, defs, _sow_of("rye")) != "":
		return "a word in spring"
	return ""


func the_designers_world() -> String:
	if playtest == "":
		print("  (no --playtest world given: skipped)")
		return ""
	var f := FileAccess.open(playtest, FileAccess.READ)
	if f == null:
		return "can't read " + playtest
	var r := Codec.from_dict(JSON.parse_string(f.get_as_text()), defs)
	if r.world == null:
		return "didn't load: %s" % [r.error]
	var w: World = r.world
	w._defs = defs
	var now := w.time
	w.time = 64317055   # when Mabel sowed rye at Isolation (summer day 10 of year 13)
	var late := Farming.ripens_in_time(w, defs, _sow_of("rye"))
	w.time = now
	if late:
		return "Mabel's rye counted in time"
	return ""
