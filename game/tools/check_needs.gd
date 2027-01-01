extends SceneTree
## Needs (M2) against the design's deprivation table (design 4.3), plus eating, drinking,
## warmth, sleep, health and death. tests/test_needs.py runs it.
##   godot --headless --path game --script res://tools/check_needs.gd
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	defs.config.hardening["per_day"] = 0.0  # these are the base timelines; hardening (0.12) has its own check
	var failed := 0
	for name in ["food_timeline", "water_timeline", "rest_timeline", "cold_kills_in_about_a_day",
			"clothes_walls_and_fire_warm", "weak_walks_slower", "mood_from_stages", "eat_from_the_pack",
			"drink_at_the_stream", "drinks_not_berries", "nothing_to_eat", "sleep_until_rested", "a_hut_rests_faster",
			"woken_by_cold", "death_ends_the_world", "belonging_from_the_home_bond", "weather_is_smooth_and_seeded",
			"health_recovers", "v2_world_gains_health"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", false)
	return w


## Runs hour by hour, keeping every need but `keep` topped up, until stop(w, hours) is
## true or `limit` hours pass. Returns the hours run.
func _run_hours(w: World, keep: String, limit: int, stop: Callable) -> int:
	var pc := w.pc_entity()
	for h in range(1, limit + 1):
		Sim.run(w, defs, Clock.HOUR)
		for id in defs.ids("needs"):
			if id != keep and pc.alive:
				pc.needs[id] = 100.0
		if stop.call(w, h):
			return h
	return limit


func _stage(w: World, need: String) -> String:
	return Needs.stage_of(defs, w.pc_entity(), need).get("id", "")


## Hours until each stage appears, then until death: compared with the design's table.
func _timeline(need: String, expect: Dictionary, death_h) -> String:
	var w := _world()
	# 0.24: a passer-by with food to spare now feeds someone weak with hunger who carries
	# none (it happened in this very test: a stranger fished and fed the subject at 128 h).
	# These timelines are the need left alone, so the subject carries one of what it lacks
	# (nobody brings food to someone holding their own), and, not being the AI, never has it.
	var prop: String = defs.get_def("needs", need).get("satisfied_by", "")
	var keeps := ""   # the one that keeps longest: it mustn't rot away before the end
	var keeps_h := -1.0
	for item in defs.listed("items"):
		var idef: Dictionary = defs.get_def("items", item)
		if prop != "" and float(idef.get("properties", {}).get(prop, 0.0)) > 0.0:
			var fresh: float = float(idef.get("spoilage", {}).get("fresh_for_hours", 1e9))
			if fresh > keeps_h:
				keeps = item
				keeps_h = fresh
	if keeps != "":
		w.pc_entity().inventory.append({"item": keeps, "qty": 1, "spoil": 0.0})
		w.ledger_change(keeps, 1)
	var seen := {}
	# 0.35: a break would hand the subject to the AI, which eats (with hunger from 70 one fell
	# at 382 h, a few hours before the end). The timeline is the need left alone: no breaks.
	var chance = defs.config.person.break_chance_per_hour
	defs.config.person.break_chance_per_hour = 0.0
	var hours := _run_hours(w, need, 600, func(ww, h):
		ww.pc_entity().conditions.clear()   # 0.60: the need alone: no chill caught along the way (when one comes hangs on the world's dice, which any change moves)
		var s := _stage(ww, need)
		if s != "" and not seen.has(s):
			seen[s] = h
		return not ww.pc_entity().alive)
	defs.config.person.break_chance_per_hour = chance
	for s in expect:
		if not seen.has(s) or absi(seen[s] - expect[s]) > 3:  # hardening (0.12) slows a need a little after days in its first stage
			return "%s reached at %s h, design says ~%d h" % [s, seen.get(s, "never"), expect[s]]
	if death_h != null and (w.pc_entity().alive or absi(hours - death_h) > 1):
		return "death at %d h, design says ~%d h (%s)" % [hours, death_h, w.pc_entity().cause]
	if death_h != null and w.pc_entity().cause != need:
		return "died of %s, not %s" % [w.pc_entity().cause, need]
	return ""


func food_timeline() -> String:
	# 0.60: the design's own timeline: a village's ways off for it (a village of the woods lives on
	# less: Bent's `frugal`, check_pious060's), back after.
	var themes0 = defs.config.get("themes", {})
	defs.config.themes = {}
	var why := _timeline("food", {"hungry": 58, "weak": 96, "starving": 192}, 384)  # 0.35: hungry from 70
	defs.config.themes = themes0
	return why


func water_timeline() -> String:
	return _timeline("water", {"thirsty": 24, "weak": 36, "dehydrating": 60}, 84)  # 0.35: thirsty from 60


func rest_timeline() -> String:
	var w := _world()
	var seen := {}
	var got := {"collapsed": -1}  # a Dictionary: lambdas capture plain locals by value
	_run_hours(w, "rest", 80, func(ww, h):
		var s := _stage(ww, "rest")
		if s != "" and not seen.has(s):
			seen[s] = h
		var a = ww.pc_entity().action
		if a != null and a.type == "sleep":
			got.collapsed = h
			return true
		return false)
	var collapsed: int = got.collapsed
	# 0.43 (sleep cycles): rest falls faster at night and slower by day, so when each stage
	# comes depends on the hour the vigil began: each within an hour of what the data's clock
	# gives from this start, and that within four hours of the design's 18, 36 and 60 (up from
	# dawn, the day's slower hours put each about three hours later; from dusk, sooner).
	var c: Dictionary = defs.get_def("needs", "rest").change
	var expect := {}
	var level := 100.0
	var start: int = Clock.hour(w.time - collapsed * Clock.HOUR)
	for h in range(1, 80):
		level -= 100.0 / float(c.empty_after_hours) * Needs.hour_mult(c, (start + h - 1) % 24)
		for pair in [["tired", 70.0], ["exhausted", 40.0], ["collapsed", 0.0]]:
			if level <= float(pair[1]) and not expect.has(pair[0]):
				expect[pair[0]] = h
	var got_at := {"tired": int(seen.get("tired", -99)), "exhausted": int(seen.get("exhausted", -99)), "collapsed": collapsed}
	for k in [["tired", 18], ["exhausted", 36], ["collapsed", 60]]:
		if absi(int(got_at[k[0]]) - int(expect.get(k[0], -99))) > 1 or absi(int(expect.get(k[0], -99)) - int(k[1])) > 4:
			return "%s at %d h (the clock says %s h from %02d:00); design says ~%d" % [k[0], int(got_at[k[0]]), expect.get(k[0], "?"), start, int(k[1])]
	return "" if w.events.any(func(e): return e.kind == "collapsed") else "no 'collapsed' event"


## Severe unsheltered cold (design: about -10 C, no clothes) kills within about a day.
func cold_kills_in_about_a_day() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.inventory = []
	pc.pos = _open_ground(w)
	w.time = 52 * Clock.DAY  # deep winter
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	var hours := _run_hours(w, "warmth", 72, func(ww, h): return not ww.pc_entity().alive)
	if pc.alive or hours < 16 or hours > 32 or pc.cause != "warmth":
		return "died after %d h of %s (alive: %s); the design says within about a day" % [hours, pc.cause, pc.alive]
	return ""


func clothes_walls_and_fire_warm() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.pos = _open_ground(w)
	var bare_inv: Array = pc.inventory
	var clothed := Needs.felt_temperature(w, defs, pc)
	pc.inventory = []
	var bare := Needs.felt_temperature(w, defs, pc)
	if absf(clothed - bare - 6.0) > 0.01:
		return "peasant clothes should add 6 C, added %.1f" % (clothed - bare)
	pc.inventory = bare_inv
	var hut: Dictionary = w.structures.filter(func(s): return s.type == "hut")[0]
	pc.pos = Vector2i(hut.pos[0] + 1, hut.pos[1] + 1)
	if absf(Needs.felt_temperature(w, defs, pc) - clothed - 24.0) > 0.01:
		return "the hut should add 24 C: 12 for its walls, 12 for its hearth"
	var fire: Dictionary = w.structures.filter(func(s): return s.type == "campfire")[0]
	pc.pos = Vector2i(fire.pos[0] + 1, fire.pos[1])
	return "" if absf(Needs.felt_temperature(w, defs, pc) - clothed - 12.0) < 0.01 else "the campfire should add 12 C"


func weak_walks_slower() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var p: Vector2i = _open_ground(w)
	pc.needs["food"] = 45.0  # weak: capacity 0.7
	var s := Movement.step_seconds(w, defs, p, p + Vector2i(1, 0), Needs.capacity(defs, pc))
	var want := roundi(defs.config.clock.tile_walk_seconds / 0.7)
	return "" if s == want else "a weak step took %d s, expected %d (a step / 0.7)" % [s, want]


func mood_from_stages() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var base: float = defs.config.person.base_mood
	# 0.88 changed it: every need starts at 100, so the upper needs' `well` lifts are in the starting mood
	for id in defs.ids("needs"):
		if defs.get_def("needs", id).has("well"):
			base += float(defs.get_def("needs", id).well.mood)
	if Needs.mood(defs, pc) != base:
		return "mood should start at the base and the well-met lifts: %s, want %s" % [Needs.mood(defs, pc), base]
	pc.needs["food"] = 65.0  # hungry (from 70 since 0.35): -6
	pc.needs["water"] = 30.0  # weak: -14
	return "" if Needs.mood(defs, pc) == base - 20.0 else "mood %s, expected %s" % [Needs.mood(defs, pc), base - 20.0]


func eat_from_the_pack() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.needs["food"] = 92.0
	if Commands.apply(w, defs, {"type": "satisfy", "need": "food"}) != "":
		return "couldn't eat"
	var berries: int = pc.inventory.filter(func(s): return s.item == "berries").reduce(func(a, s): return a + s.qty, 0)
	if berries != 1 or pc.needs.food > 100.0:
		return "ate down to %d berries, food %.1f (expected 5 eaten, 99.5)" % [berries, pc.needs.food]
	return ""


func drink_at_the_stream() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.needs["water"] = 30.0
	var carried := _count(pc, "water")
	Commands.apply(w, defs, {"type": "satisfy", "need": "water"})
	if _count(pc, "water") >= carried:
		return "away from water, carried water should be drunk"
	pc.needs["water"] = 30.0
	pc.pos = _next_to(w, "stream")
	carried = _count(pc, "water")
	if Commands.apply(w, defs, {"type": "satisfy", "need": "water"}) != "" or pc.needs.water < 100.0:
		return "drinking at the stream should quench thirst"
	return "" if _count(pc, "water") == carried else "drank from the pack beside a stream"


## 0.35 (playtest: "Wren drinks 28 berries... especially not if the hut store has water"):
## berries aren't a drink, and water goes before a stew when thirsty.
func drinks_not_berries() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.inventory = [{"item": "berries", "qty": 30, "spoil": 0.0}, {"item": "mushroom_stew", "qty": 2, "spoil": 0.0}, {"item": "water", "qty": 8, "spoil": 0.0}]
	pc.needs["water"] = 50.0
	if Commands.apply(w, defs, {"type": "satisfy", "need": "water"}) != "":
		return "should drink"
	if _count(pc, "berries") != 30 or _count(pc, "mushroom_stew") != 2 or _count(pc, "water") >= 8:
		return "thirsty, water is drunk, not berries or stew: %s" % [pc.inventory]
	pc.inventory = [{"item": "berries", "qty": 30, "spoil": 0.0}]
	pc.needs["water"] = 50.0
	Commands.apply(w, defs, {"type": "satisfy", "need": "water"})
	return "" if _count(pc, "berries") == 30 else "berries are never drunk"


func nothing_to_eat() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.inventory = []
	pc.needs["food"] = 50.0
	var msg := Commands.apply(w, defs, {"type": "satisfy", "need": "food"})
	return "" if msg.contains("nothing to eat") else "expected 'nothing to eat', got '%s'" % msg


func sleep_until_rested() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.pos = _open_ground(w)
	pc.needs["rest"] = 25.0
	var t := w.time
	Commands.apply(w, defs, {"type": "sleep"})
	var slept := w.time - t
	var rate: float = defs.get_def("needs", "rest").change.sleep_restores_per_hour
	var expect := int(maxf(75.0 / rate, float(defs.config.person.min_sleep_hours)) * Clock.HOUR)  # a night is a night (0.12)
	if pc.action != null or absi(slept - expect) > Needs.EVERY:  # needs update once a game minute
		return "slept %d s, expected ~%d s (75 rest at %s an hour)" % [slept, expect, str(rate)]
	return ""


func a_hut_rests_faster() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var hut: Dictionary = w.structures.filter(func(s): return s.type == "hut")[0]
	pc.pos = Vector2i(hut.pos[0] + 1, hut.pos[1] + 1)
	pc.needs["rest"] = 25.0
	var t := w.time
	Commands.apply(w, defs, {"type": "sleep"})
	var outdoors := int(75.0 / float(defs.get_def("needs", "rest").change.sleep_restores_per_hour) * Clock.HOUR)
	return "" if w.time - t < outdoors else "slept %d s in the hut, no quicker than outdoors" % (w.time - t)


func woken_by_cold() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.inventory = []
	pc.pos = _open_ground(w)
	w.time = 52 * Clock.DAY + 20 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	pc.needs["rest"] = 5.0
	pc.needs["warmth"] = 20.0
	Commands.apply(w, defs, {"type": "sleep"})
	var woke: Array = w.events.filter(func(e): return e.kind == "woke")
	if woke.is_empty() or woke[-1].data.reason != "warmth":
		return "expected to wake from the cold, got %s" % (woke[-1].data if not woke.is_empty() else "no waking")
	return "" if pc.needs.rest < 100.0 else "woke rested, so the cold didn't wake them"


func death_ends_the_world() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.needs["water"] = 0.0
	pc.health = 1.0
	Sim.run(w, defs, Clock.HOUR)
	if pc.alive:
		return "should have died"
	if not w.events.any(func(e): return e.kind == "died" and e.data.cause == "water"):
		return "no 'died' event naming thirst"
	if w.obituaries.size() != 1 or w.homestead_history.filter(func(e): return e.kind == "died").size() != 1:
		return "death not in the obituaries and the homestead's history"
	if Commands.apply(w, defs, {"type": "advance", "seconds": 60}) == "" or Commands.apply(w, defs, {"type": "walk_to", "x": 60, "y": 128}) == "":
		return "the world should accept nothing once the character is dead"
	var t := w.time
	Sim.run(w, defs, Clock.HOUR)  # time can still be run headlessly; the dead stay dead
	return "" if not pc.alive and pc.died < t else "the dead changed"


func belonging_from_the_home_bond() -> String:
	# 0.54: belonging from bonds alone; a shared view and the land (Bent's fit terms) are
	# check_themes054's, and a lone player fits their own village: themes off for it, back after.
	var themes0 = defs.config.get("themes", {})
	defs.config.themes = {}
	var why := _belonging_from_the_home_bond()
	defs.config.themes = themes0
	return why


func _belonging_from_the_home_bond() -> String:
	var w := _world()
	var pc := w.pc_entity()
	_run_hours(w, "belonging", 90, func(ww, h): return false)
	var target: float = defs.get_def("needs", "belonging").change.per_home   # (1.6, home_is_people: an empty house)
	if absf(pc.needs.belonging - target) > 0.01:
		return "with only the home bond belonging should settle at %s, is %.1f" % [target, pc.needs.belonging]
	w.bonds = []
	pc.needs["belonging"] = 40.0
	var lonely := _run_hours(w, "belonging", 90, func(ww, h): return _stage(ww, "belonging") == "lonely")
	return "" if absi(lonely - 10) <= 1 else "without bonds, lonely after %d h (expected ~10: 40 -> 30 at 1 an hour)" % lonely


func weather_is_smooth_and_seeded() -> String:
	var a := _world(5)
	var b := _world(5)
	var last := NAN
	# (0.48) The most an hour can change: the day's swing redrawn at midnight (2 x day_to_day_c at
	# worst) and the hour's own share of the daily curve (well under 1.5). It was 9.0, which a
	# midnight on seed 5 reached by a hair once ferals were placed at founding and moved the draws.
	var most: float = 2.0 * float(defs.config.climate.day_to_day_c) + 1.5
	for h in 24 * 60:  # a year, an hour at a time: the weather alone, not the whole world
		for w in [a, b]:
			w.time += Clock.HOUR
			Weather.update(w, defs)
		var ta := Weather.air_temp(a, defs, a.time)
		if ta != Weather.air_temp(b, defs, b.time):
			return "the same seed gave different weather"
		if not is_nan(last) and absf(ta - last) > most:
			return "temperature jumped %.1f C in an hour at %s" % [ta - last, Clock.describe(a.time, defs.config.calendar)]
		last = ta
	return ""


func health_recovers() -> String:
	var w := _world()
	var pc := w.pc_entity()
	pc.health = 50.0
	_run_hours(w, "", 10, func(ww, h): return false)
	var rate: float = defs.config.person.health_recover_per_hour
	return "" if absf(pc.health - (50.0 + 10 * rate)) < 0.01 else "health %.2f after 10 h, expected %.1f" % [pc.health, 50.0 + 10 * rate]


func v2_world_gains_health() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v2_walking_to_the_ford.json"), defs)
	if r.world == null:
		return r.error
	var pc = r.world.pc_entity()
	if pc.health != 100.0 or not pc.alive or r.world.weather.is_empty():
		return "a v2 world should load healthy, with weather"
	Sim.run(r.world, defs, Clock.HOUR)
	return ""


# --- helpers --------------------------------------------------------------------------

func _count(pc, item: String) -> int:
	return pc.inventory.filter(func(s): return s.item == item).reduce(func(a, s): return a + s.qty, 0)


## Open grass near the spawn, away from structures and fires.
func _open_ground(w: World) -> Vector2i:
	for r in range(6, 60):
		for dx in range(-r, r + 1):
			var p: Vector2i = w.map.spawn + Vector2i(dx, r)
			if w.map.in_bounds(p) and w.map.terrain_at(p) == "grass" and Needs.structure_at(w, defs, p) == null \
					and Needs.fire_warmth(w, defs, p) == 0.0:
				return p
	return w.map.spawn


func _next_to(w: World, terrain: String) -> Vector2i:
	for r in range(1, 60):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p: Vector2i = w.map.spawn + Vector2i(dx, dy)
				if w.map.walkable(p) and w.map.terrain_at(p + Vector2i(1, 0)) == terrain:
					return p
	return w.map.spawn
