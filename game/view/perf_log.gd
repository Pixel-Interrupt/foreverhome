extends RefCounted
## 0.79 (designer: "turn off the profiler, add it as a toggle in the main menu"): the PERF log
## (main's slow-frame, second and view lines, Sim.PROF's laps and the Prof parts of the map, the
## HUD and the effects) is the menu's "Performance log" switch, off unless turned on. Off, nothing
## of it runs (main reads `on` once a frame); on, everything as it was. The choice is the screen's,
## not the world's: kept in user://settings.cfg beside the sound's and the realm's (section
## "debug", key "perf_log"); `settings_path` is for the checks.

static var settings_path := "user://settings.cfg"
static var on := false
static var _loaded := false


## 0.79.2 (designer, walking the village: "jerky as hell"; the log showed frames 37-46 ms apart
## while the game's own work was ~13 ms: the rest is drawing). Speed tests, view only, each a
## switch in Settings beside the log, kept with it: `low_res` draws the whole screen at the
## game's own 411 x 888 and stretches it (a seventh of the pixels), `no_lights` leaves the fires'
## lights off, `no_fx` leaves the map's life, weather and smoke undrawn, `no_idle_sleep` turns off
## the engine's low-processor sleep between frames. Nothing of the world changes with them.
const TESTS := ["low_res", "no_lights", "no_fx", "no_idle_sleep", "real_lights"]   # 0.79.3: real_lights, the old PointLight2Ds instead of the lightmap
static var tests := {}


static func load_setting() -> void:
	var cfg := ConfigFile.new()
	var ok := cfg.load(settings_path) == OK
	on = bool(cfg.get_value("debug", "perf_log", false)) if ok else false
	tests = {}
	for k in TESTS:
		if ok and bool(cfg.get_value("debug", k, false)):
			tests[k] = true
	_loaded = true


static func test_on(k: String) -> bool:
	if not _loaded:
		load_setting()
	return tests.has(k)


static func set_test(k: String, v: bool) -> void:
	if not _loaded:
		load_setting()
	if v:
		tests[k] = true
	else:
		tests.erase(k)
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("debug", k, v)
	cfg.save(settings_path)


static func is_on() -> bool:
	if not _loaded:
		load_setting()
	return on


static func set_on(v: bool) -> void:
	on = v
	_loaded = true
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("debug", "perf_log", v)
	cfg.save(settings_path)
