extends SceneTree
## The world and time rules (M1) against the design's numbers. tests/test_sim.py runs it.
##   godot --headless --path game --script res://tools/check_sim.gd
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Movement := preload("res://sim/systems/movement.gd")
const Pathing := preload("res://sim/systems/pathing.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in ["calendar", "daylight_by_season", "time_moves_in_ticks", "open_ground_step_is_30s",
			"forest_step_is_slower", "diagonal_step", "walking_waits_for_time", "route_avoids_water_and_rock",
			"trip_to_the_village", "held_time_equals_one_jump", "sleep_jumps_the_clock", "sleep_stops_walking",
			"bad_destinations_refused", "short_seasons_for_testing", "walk_to_where_you_stand"]:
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


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## The nearest tile to the spawn whose terrain is `here` with a `there` neighbour at `dir`.
func _find(w: World, here: String, there: String, dir: Vector2i) -> Vector2i:
	for r in range(0, 120):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var p: Vector2i = w.map.spawn + Vector2i(dx, dy)
				var q := p + dir
				if w.map.in_bounds(p) and w.map.in_bounds(q) and w.map.terrain_at(p) == here and w.map.terrain_at(q) == there:
					if dir.x == 0 or dir.y == 0 or (w.map.walkable(p + Vector2i(dir.x, 0)) and w.map.walkable(p + Vector2i(0, dir.y))):
						return p
	return Vector2i(-1, -1)


## Seconds of held time until the character stops walking.
func _time_to_arrive(w: World) -> int:
	var t0 := w.time
	while w.pc_entity().action != null:
		_go(w, {"type": "advance", "seconds": Sim.TICK})
		if w.time - t0 > Clock.DAY:
			return -1
	return w.time - t0


# --- scenarios ------------------------------------------------------------------------

func calendar() -> String:
	var cal: Dictionary = defs.config.calendar
	var cases := [[0, "Year 1, spring day 1, 00:00"], [14 * Clock.DAY + 23 * Clock.HOUR + 59 * 60, "Year 1, spring day 15, 23:59"],
		[15 * Clock.DAY, "Year 1, summer day 1, 00:00"], [59 * Clock.DAY, "Year 1, winter day 15, 00:00"],
		[60 * Clock.DAY + 6 * Clock.HOUR, "Year 2, spring day 1, 06:00"]]
	for c in cases:
		if Clock.describe(c[0], cal) != c[1]:
			return "%d gave %s, expected %s" % [c[0], Clock.describe(c[0], cal), c[1]]
	return ""


func daylight_by_season() -> String:
	var cal: Dictionary = defs.config.calendar
	var summer := 20 * Clock.DAY
	var winter := 50 * Clock.DAY
	if Clock.daylight(summer + 12 * Clock.HOUR, cal) != 1.0 or Clock.daylight(summer, cal) != 0.0:
		return "noon should be light and midnight dark"
	if Clock.daylight(summer + 7 * Clock.HOUR, cal) != 1.0 or Clock.daylight(winter + 7 * Clock.HOUR, cal) != 0.0:
		return "07:00 should be light in summer and dark in winter"
	var dusk := Clock.daylight(winter + 16 * Clock.HOUR, cal)
	return "" if dusk > 0.0 and dusk < 1.0 else "sunset should be twilight, got %s" % dusk


func time_moves_in_ticks() -> String:
	var w := _world()
	if w.time % Sim.TICK != 0:
		return "the world starts off a tick"
	if _go(w, {"type": "advance", "seconds": 7}) == "":
		return "advancing part of a tick should be refused"
	return ""


func open_ground_step_is_30s() -> String:
	var w := _world()
	var p := _find(w, "grass", "grass", Vector2i(1, 0))
	var base: int = int(defs.config.clock.tile_walk_seconds)
	return "" if Movement.step_seconds(w, defs, p, p + Vector2i(1, 0)) == base else "a step on grass isn't %d s" % base


func forest_step_is_slower() -> String:
	var w := _world()
	var p := _find(w, "grass", "forest", Vector2i(1, 0))
	var s := Movement.step_seconds(w, defs, p, p + Vector2i(1, 0))
	var want := roundi(defs.config.clock.tile_walk_seconds * 1.5)
	return "" if s == want else "a step into forest took %d s, expected %d" % [s, want]


func diagonal_step() -> String:
	var w := _world()
	var p := _find(w, "grass", "grass", Vector2i(1, 1))
	var s := Movement.step_seconds(w, defs, p, p + Vector2i(1, 1))
	var want := roundi(defs.config.clock.tile_walk_seconds * Movement.DIAGONAL)
	return "" if s == want else "a diagonal step took %d s, expected %d" % [s, want]


func walking_waits_for_time() -> String:
	var w := _world()
	var p := _find(w, "grass", "grass", Vector2i(1, 0))
	var pc := w.pc_entity()
	pc.pos = p
	_go(w, {"type": "walk_to", "x": p.x + 1, "y": p.y})
	if pc.pos != p:
		return "planning a route moved the character"
	var step: int = int(defs.config.clock.tile_walk_seconds)
	_go(w, {"type": "advance", "seconds": step - Sim.TICK})
	if pc.pos != p:
		return "arrived before the step's %d s were up" % step
	_go(w, {"type": "advance", "seconds": Sim.TICK})
	return "" if pc.pos == p + Vector2i(1, 0) and pc.action == null else "didn't arrive after %d s" % step


func route_avoids_water_and_rock() -> String:
	var w := _world()
	var to := Vector2i(205, 122)
	_go(w, {"type": "walk_to", "x": to.x, "y": to.y})
	var path: Array = w.pc_entity().action.path
	var fords := 0
	for p in path:
		var v := Vector2i(p[0], p[1])
		if not w.map.walkable(v):
			return "the route crosses %s at %s" % [w.map.terrain_at(v), v]
		if w.map.terrain_at(v) == "ford":
			fords += 1
	return "" if fords > 0 else "the route to the village should cross a stream at a ford"


## Slice plan: the village is ~150 tiles away, ~75 game minutes, ~15 real seconds.
func trip_to_the_village() -> String:
	var w := _world()
	var err := _go(w, {"type": "walk_to", "x": 205, "y": 122})
	if err != "":
		return err
	var secs := _time_to_arrive(w)
	var minutes := secs / 60.0
	var real: float = secs / (defs.config.clock.game_minutes_per_real_second * 60.0)
	print("  trip to the village: %.0f game minutes, %.1f real seconds held" % [minutes, real])
	# The plan's draft was ~75 game minutes at 30 s a tile; the trip scales with the walking pace.
	var scale: float = defs.config.clock.tile_walk_seconds / 30.0
	if minutes < 55 * scale or minutes > 100 * scale:
		return "took %.0f game minutes; at this pace it should be about %.0f" % [minutes, 75 * scale]
	for ev in w.events:
		if ev.kind == "entered_place" and ev.data.place == "brackenford":
			return ""
	return "no event for arriving in Brackenford"


func held_time_equals_one_jump() -> String:
	var a := _world(3)
	var b := _world(3)
	for w in [a, b]:
		_go(w, {"type": "walk_to", "x": 90, "y": 126})
	_go(a, {"type": "advance", "seconds": 1800})
	for i in 1800 / Sim.TICK:
		_go(b, {"type": "advance", "seconds": Sim.TICK})
	return "" if _form(a) == _form(b) else "holding for half an hour differs from one half-hour jump"


func sleep_jumps_the_clock() -> String:
	var w := _world()
	if _go(w, {"type": "sleep"}) == "":
		return "sleeping when fully rested should be refused"
	w.pc_entity().needs["rest"] = 40.0
	var t := w.time
	if _go(w, {"type": "sleep"}) != "":
		return "couldn't sleep when tired"
	if w.time - t < 3 * Clock.HOUR or w.pc_entity().action != null:
		return "slept %d s and is still asleep: %s" % [w.time - t, w.pc_entity().action]
	return "" if w.events[-1].kind == "woke" and w.pc_entity().needs["rest"] >= 100.0 else "didn't wake rested"


func sleep_stops_walking() -> String:
	var w := _world()
	w.pc_entity().needs["rest"] = 50.0
	var start: Vector2i = w.pc_entity().pos
	_go(w, {"type": "walk_to", "x": 120, "y": 126})
	_go(w, {"type": "sleep"})
	return "" if w.pc_entity().action == null and w.pc_entity().pos == start else "walked in their sleep"


func bad_destinations_refused() -> String:
	var w := _world()
	if _go(w, {"type": "walk_to", "x": -1, "y": 5}) == "":
		return "walked off the map"
	var water := _find(w, "stream", "stream", Vector2i(0, 1))
	if _go(w, {"type": "walk_to", "x": water.x, "y": water.y}) == "":
		return "walked into the stream"
	return "" if w.pc_entity().action == null else "a refused walk left a route behind"


func short_seasons_for_testing() -> String:
	var cal: Dictionary = defs.config.calendar.duplicate(true)
	cal.season_days = 2
	return "" if Clock.season(6 * Clock.DAY, cal) == "winter" else "with 2-day seasons day 7 should be winter"


func walk_to_where_you_stand() -> String:
	var w := _world()
	var p: Vector2i = w.pc_entity().pos
	_go(w, {"type": "walk_to", "x": 120, "y": 126})
	_go(w, {"type": "walk_to", "x": p.x, "y": p.y})
	return "" if w.pc_entity().action == null else "walking to your own tile should clear the route"
