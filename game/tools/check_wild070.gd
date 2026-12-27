extends SceneTree
## 0.70 (the designer: "more interactions between wild predators and feral animals: wolves
## hunting feral herds, herds defending or fleeing"; "animals sleep at night... sleeping animals
## are then easier prey for predators and hunters"; "feral animals huddle together: herds keep
## close, more so at night and in the cold or under threat"): systems/slumber.gd and herds.gd,
## in the bubble, the hourly tier and the day step; generic over kinds (a kind's `at_bay` makes
## it stand). tests/test_wild070.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Feral := preload("res://sim/systems/feral.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Slumber := preload("res://sim/systems/slumber.gd")
const Herds := preload("res://sim/systems/herds.gd")
const Skip := preload("res://sim/systems/skip.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var args := OS.get_cmdline_user_args()
	var names := ["the_data", "prey_sleep_at_night_and_lie_still", "a_fed_wolf_lies_up_by_day",
			"walking_near_wakes_a_sleeper_standing_does_not", "a_sleeper_is_easier_to_hit",
			"wolves_go_for_the_sleeper", "a_guarded_herd_is_let_be", "a_herd_set_upon_runs_together",
			"a_herd_that_stands_drives_off_the_wolf", "prey_bolts_from_a_hunting_wolf",
			"ferals_huddle_closer_at_night_and_sleep", "ferals_huddle_in_the_cold",
			"away_they_huddle_and_sleep_by_the_hour", "the_wolves_weigh_the_herd_away",
			"a_herd_that_lost_one_moves_off", "the_day_step_huddles_them", "a_reload_continues_exactly",
			"the_playtest_world_loads_and_goes_on"]
	for name in names:
		if args.size() > 1 and args[0] == "--only" and not name in args:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	w.checks = true
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


func _ferals(w: World, kind := "") -> Array:
	var out := []
	for id in w.entity_ids():
		var e = w.entities[id]
		if e.alive and Feral.is_feral(e) and not e.ai.has("stray_at") and (kind == "" or e.animal == kind):
			out.append(e)
	return out


## A time in a season: 0 spring, 1 summer, 2 autumn, 3 winter.
func _season(w: World, index: int, day_in := 0, hour := 12, minute := 0) -> void:
	var cal: Dictionary = defs.config.calendar
	w.time = (index * int(cal.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR + minute * Clock.MINUTE
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


## The player set down somewhere open near `at` (the bubble updated), standing still, well.
func _player_at(w: World, at: Vector2i) -> Vector2i:
	var pc := w.pc_entity()
	pc.pos = _open_near(w, at, 0)
	pc.action = null
	Tiers.update(w, defs)
	return pc.pos


func _open_near(w: World, at: Vector2i, d: int) -> Vector2i:
	for r in range(d, d + 12):
		for p in [at + Vector2i(r, 0), at + Vector2i(-r, 0), at + Vector2i(0, r), at + Vector2i(0, -r), at + Vector2i(r, r), at + Vector2i(-r, -r)]:
			if w.map.in_bounds(p) and w.map.walkable(p) and w.structure_at(p) == null:
				return p
	return at


## Runs time a minute at a time (Sim.step's ticks), keeping the player well and still.
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	var end := w.time + seconds
	while w.time < end:
		Sim.run(w, defs, mini(Clock.HOUR, end - w.time))
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		pc.health = 100.0
		pc.hp = pc.hp_max


## Open ground in the wilds: a meadow tile far from every place, its 7x7 about it open.
func _wild_spot(w: World) -> Vector2i:
	for y in range(20, w.map.height - 20, 3):
		for x in range(20, w.map.width - 20, 3):
			var p := Vector2i(x, y)
			if not w.map.has_tag(p, "meadow") or Feral.near_a_place(w, p, 50):
				continue
			var ok := true
			for dy in range(-4, 5):
				for dx in range(-4, 5):
					var q := p + Vector2i(dx, dy)
					if not w.map.walkable(q) or w.structure_at(q) != null:
						ok = false
			if ok:
				return p
	return Vector2i(-1, -1)


## A wild world with nobody's herds moved off (ferals far from `spot`) and the player set at `spot` + 6.
func _wild_world(p_seed := 7) -> Array:
	var w := _world(p_seed)
	var spot := _wild_spot(w)
	_player_at(w, spot + Vector2i(0, 9))
	return [w, spot]


## A feral herd of `kind` of `n` set down at `at` (spread `spread` tiles), its ground there.
func _herd(w: World, kind: String, at: Vector2i, n: int, spread := 1) -> Array:
	var made := []
	var hid := -1
	for i in n:
		var p := _open_near(w, at + Vector2i((i % 3 - 1) * spread, (i / 3 - 1) * spread), 0)
		var e = Feral._feral_at(w, defs, kind, p, at, hid)
		hid = int(e.ai.herd)
		e.tier = 1
		made.append(e)
	Tiers.update(w, defs)
	return made


func _wolf(w: World, at: Vector2i, hungry := true):
	var wolf = Animals.spawn_at(w, defs, "wolf", _open_near(w, at, 0))
	wolf.needs["food"] = 10.0 if hungry else 100.0
	return wolf


func _spread_of(herd: Array) -> int:
	var most := 0
	for a in herd:
		for b in herd:
			if a.alive and b.alive:
				most = maxi(most, Combat.dist(a.pos, b.pos))
	return most


# --- the data ---------------------------------------------------------------------------

func the_data() -> String:
	if Slumber.kind_sleeps(defs, "wolf") != "day":
		return "a wolf lies up by day (a hunter's default)"
	for kind in ["deer", "rabbit", "boar"]:
		if Slumber.kind_sleeps(defs, kind) != "night":
			return "%s should sleep at night" % kind
	for kind in Feral.kinds(defs):
		if Slumber.kind_sleeps(defs, kind) != "night":
			return "feral %s should sleep at night" % kind
	return ""


# --- sleep ------------------------------------------------------------------------------

func prey_sleep_at_night_and_lie_still() -> String:
	var r := _wild_world()
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 1, 3, 23)   # a summer night
	var deer = Animals.spawn_at(w, defs, "deer", spot)
	_run(w, 2 * Clock.MINUTE)
	if not Slumber.asleep(deer):
		return "a deer should be asleep at 23:00 in summer"
	var at: Vector2i = deer.pos
	_run(w, 2 * Clock.HOUR)
	if deer.pos != at:
		return "a sleeping deer should lie still (moved %s -> %s)" % [at, deer.pos]
	# By day it's up.
	_season(w, 1, 4, 10)
	_run(w, 2 * Clock.MINUTE)
	if Slumber.asleep(deer):
		return "a deer should be awake at 10:00"
	var bad := _problems(w)
	if bad != "":
		return bad
	# Winter's nights are longer: asleep at 17:30 in winter, not in summer.
	_season(w, 3, 2, 17, 30)
	if not Slumber.due(w, defs, deer):
		return "a winter night falls by 17:30"
	_season(w, 1, 2, 17, 30)
	if Slumber.due(w, defs, deer):
		return "a summer evening at 17:30 is day"
	return ""


func a_fed_wolf_lies_up_by_day() -> String:
	var r := _wild_world()
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 2, 3, 13)
	var fed = _wolf(w, spot, false)
	var hungry = _wolf(w, spot + Vector2i(3, 0), true)
	w.pc_entity().pos = _open_near(w, spot + Vector2i(0, 30), 0)   # (out of the hungry one's reach)
	_run(w, 2 * Clock.MINUTE)
	if not Slumber.asleep(fed):
		return "a fed wolf should lie up at 13:00"
	if Slumber.asleep(hungry):
		return "a hungry wolf never sleeps"
	_season(w, 2, 4, 23)
	_run(w, 2 * Clock.MINUTE)
	if Slumber.asleep(fed):
		return "a wolf is up at night"
	return ""


func walking_near_wakes_a_sleeper_standing_does_not() -> String:
	var r := _wild_world()
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 1, 3, 23)
	var deer = Animals.spawn_at(w, defs, "deer", spot)
	_run(w, 2 * Clock.MINUTE)
	var pc := w.pc_entity()
	pc.skills["hunting"] = 0.0
	# Standing beside it: it sleeps on.
	pc.pos = _open_near(w, spot, 1)
	pc.action = null
	if Slumber.stirred(w, defs, deer) != null:
		return "someone standing still shouldn't wake it"
	# Walking two tiles off (a third of its startle reach, 8): it wakes.
	pc.pos = spot + Vector2i(2, 0)
	pc.action = {"type": "walk", "path": [spot + Vector2i(3, 0)], "since": w.time}
	if Slumber.stirred(w, defs, deer) == null:
		return "someone walking 2 tiles off should wake a deer (reach %d)" % maxi(1, Animals.startle_reach(defs, 8, pc, true) / Slumber.STIR_SHARE)
	# A good hunter walks nearer.
	pc.skills["hunting"] = 30.0
	if Slumber.stirred(w, defs, deer) != null:
		return "a good hunter walking 2 tiles off shouldn't wake it"
	pc.skills["hunting"] = 0.0
	Animals.ai_tick(w, defs, deer)
	if Slumber.asleep(deer):
		return "woken, it should be up"
	# Woken, it stays up a while.
	pc.action = null
	pc.pos = _open_near(w, spot + Vector2i(0, 20), 0)
	_run(w, 10 * Clock.MINUTE)
	if Slumber.asleep(deer):
		return "woken, it should stay up an hour"
	_run(w, 2 * Clock.HOUR)
	if not Slumber.asleep(deer):
		return "an hour on it should sleep again"
	return ""


func a_sleeper_is_easier_to_hit() -> String:
	var r := _wild_world()
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 1, 3, 23)
	var pc := w.pc_entity()
	Inventory.add(pc.inventory, "sling", 1)
	w.ledger_change("sling", 1)
	var rabbit = Animals.spawn_at(w, defs, "rabbit", spot)
	_run(w, 2 * Clock.MINUTE)
	if not Slumber.asleep(rabbit):
		return "the rabbit should be asleep"
	pc.pos = spot + Vector2i(4, 0)
	var asleep_p := Combat.hit_chance(w, defs, pc, rabbit, 4, "ranged")
	Slumber.wake(w, rabbit)
	var awake_p := Combat.hit_chance(w, defs, pc, rabbit, 4, "ranged")
	if asleep_p < awake_p + 0.3:
		return "a shot at a sleeping rabbit should be far likelier (%.2f against %.2f)" % [asleep_p, awake_p]
	# Set upon asleep: it wakes a round late, and lies dazed that round.
	rabbit.ai["asleep"] = w.time
	rabbit.ai.erase("woke")
	_go(w, {"type": "stance", "intent": "aggressive", "method": "ranged"})
	var err := _go(w, {"type": "attack", "target": rabbit.id})
	if err != "":
		return "attack: %s" % err
	if Slumber.asleep(rabbit):
		return "set upon, it wakes"
	if int(rabbit.combat.get("next", 0)) <= w.time:
		return "it should lose its first round (next %d, now %d)" % [int(rabbit.combat.get("next", 0)), w.time]
	if not Slumber.dozy(w, rabbit):
		return "dazed for the round"
	if not w.events.any(func(ev): return ev.kind == "caught_asleep"):
		return "no caught_asleep"
	return ""


# --- wolves and herds -------------------------------------------------------------------

func wolves_go_for_the_sleeper() -> String:
	var r := _wild_world()
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 2, 3, 23)
	var wolf = _wolf(w, spot)
	var near = Animals.spawn_at(w, defs, "deer", _open_near(w, spot + Vector2i(4, 0), 0))
	var far = Animals.spawn_at(w, defs, "deer", _open_near(w, spot + Vector2i(-6, 0), 0))
	far.ai["asleep"] = w.time
	near.ai.erase("asleep")
	near.ai["woke"] = w.time
	var got = Animals._nearest_prey(w, defs, wolf, 30)
	if got != far:
		return "the wolf should go for the sleeper 6 off over the waking one 4 off (got %s)" % (got.name if got != null else "nothing")
	far.ai.erase("asleep")
	got = Animals._nearest_prey(w, defs, wolf, 30)
	if got != near:
		return "both awake, the nearer"
	return ""


func a_guarded_herd_is_let_be() -> String:
	var r := _wild_world()
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 2, 3, 10)
	var d: Dictionary = defs.get_def("animals", "goat")
	d["at_bay"] = true   # (a kind that stands: cattle or pigs would say so in their data)
	var herd := _herd(w, "goat", spot, 3)
	var wolf = _wolf(w, spot + Vector2i(6, 0))
	var m := Herds.prey_mult(w, defs, herd[0], 0)
	var big := Herds.prey_mult(w, defs, herd[0], 4)
	d.erase("at_bay")
	if m >= 0.0:
		return "a lone wolf should let a herd that stands guard be (mult %.2f)" % m
	if big < 0.0:
		return "a big pack takes it on"
	if Herds.prey_mult(w, defs, herd[0], 0) < 0.0:
		return "a herd that runs is fair game"
	if Animals._nearest_prey(w, defs, wolf, 30) == null:
		return "the wolf should hunt the goats that run"
	return ""


func a_herd_set_upon_runs_together() -> String:
	var r := _wild_world()
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 2, 3, 10)
	var herd := _herd(w, "sheep", spot, 4)
	var wolf = _wolf(w, spot + Vector2i(1, -1))
	Combat.engage(w, defs, wolf, herd[0])
	for a in herd.slice(1):
		if not a.combat.get("flight", false):
			return "%s should be running" % a.name
	var before := 0
	for a in herd.slice(1):
		before += Combat.dist(a.pos, wolf.pos)
	for i in 24:
		Sim.step(w, defs)
	var after := 0
	for a in herd.slice(1):
		if a.alive:
			after += Combat.dist(a.pos, wolf.pos)
	if after <= before:
		return "the herd should have got further from the wolf (%d -> %d)" % [before, after]
	if not w.events.any(func(ev): return ev.kind == "herd_roused"):
		return "no herd_roused"
	return _problems(w)


func a_herd_that_stands_drives_off_the_wolf() -> String:
	var won := 0
	var lost := 0
	var d: Dictionary = defs.get_def("animals", "goat")
	for s in 6:
		var r := _wild_world(20 + s)
		var w: World = r[0]
		var spot: Vector2i = r[1]
		_season(w, 2, 3, 10)
		d["at_bay"] = true
		var herd := _herd(w, "goat", spot, 4)
		var wolf = _wolf(w, spot + Vector2i(1, -1))
		Combat.engage(w, defs, wolf, herd[0])
		if not herd[1].combat.has("defending"):
			d.erase("at_bay")
			return "a herd that stands should come for the wolf"
		for i in 400:
			Sim.step(w, defs)
			if not wolf.alive or wolf.combat.get("flight", false) or wolf.ai.has("leaving"):
				break
		d.erase("at_bay")
		if not wolf.alive or wolf.combat.get("flight", false) or wolf.ai.has("leaving"):
			won += 1
		if herd.any(func(a): return not a.alive):
			lost += 1
		if wolf.hp >= wolf.hp_max and wolf.alive:
			return "seed %d: the herd never hurt the wolf" % (20 + s)
	if won < 3:
		return "a herd of four that stands should see off a lone wolf most times (%d of 6)" % won
	print("  stands: wolf driven off or killed %d of 6; the herd lost one %d of 6" % [won, lost])
	return ""


func prey_bolts_from_a_hunting_wolf() -> String:
	var r := _wild_world()
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 1, 3, 10)
	var deer = Animals.spawn_at(w, defs, "deer", spot)
	var wolf = _wolf(w, spot + Vector2i(6, 0))
	var before := Combat.dist(deer.pos, wolf.pos)
	Animals.ai_tick(w, defs, deer)
	if Combat.dist(deer.pos, wolf.pos) <= before:
		return "a deer should bolt from a hungry wolf 6 tiles off (%d -> %d)" % [before, Combat.dist(deer.pos, wolf.pos)]
	# A fed wolf it lets be.
	wolf.needs["food"] = 100.0
	var at: Vector2i = deer.pos
	deer.ai.erase("alarm_until")
	var moved := 0
	for i in 5:
		var p0: Vector2i = deer.pos
		Animals.ai_tick(w, defs, deer)
		if Combat.dist(deer.pos, wolf.pos) > Combat.dist(p0, wolf.pos):
			moved += 1
	if moved >= 4:
		return "a deer shouldn't keep bolting from a fed wolf"
	return ""


func ferals_huddle_closer_at_night_and_sleep() -> String:
	var r := _wild_world()
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 1, 3, 18)   # a mild summer evening
	var herd := _herd(w, "sheep", spot, 5, 3)
	var day_spread := _spread_of(herd)
	_run(w, 3 * Clock.HOUR)   # dusk falls at 21:30
	_run(w, 2 * Clock.HOUR)
	var night_spread := _spread_of(herd)
	if night_spread > 3:
		return "at night the herd should huddle within a tile or two of its middle (spread %d)" % night_spread
	if not herd.all(func(a): return Slumber.asleep(a)):
		return "huddled at night they should all sleep (%s)" % [herd.map(func(a): return Slumber.asleep(a))]
	_run(w, 9 * Clock.HOUR)   # into the morning
	if herd.any(func(a): return Slumber.asleep(a)):
		return "by morning they're up"
	_run(w, 6 * Clock.HOUR)
	print("  spread: placed %d, night %d, day %d" % [day_spread, night_spread, _spread_of(herd)])
	return _problems(w)


func ferals_huddle_in_the_cold() -> String:
	var r := _wild_world()
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 3, 3, 11)   # a winter's day
	var herd := _herd(w, "goat", spot, 4, 3)
	if Herds.radius(w, defs, herd[0]) != Herds.COLD_R:
		return "a winter's day is cold (radius %d)" % Herds.radius(w, defs, herd[0])
	_run(w, 2 * Clock.HOUR)
	if _spread_of(herd) > 2 * Herds.COLD_R + 1:
		return "in the cold they should keep within %d of the middle (spread %d)" % [Herds.COLD_R, _spread_of(herd)]
	# Under threat, closer still.
	var wolf = _wolf(w, herd[0].pos + Vector2i(8, 0))
	if Herds.radius(w, defs, herd[0]) != Herds.THREAT_R:
		return "a hungry wolf within two sights should close them up (wolf %s, goat %s, %d apart, hunting %s, radius %d)" % [wolf.pos, herd[0].pos, Combat.dist(wolf.pos, herd[0].pos), Herds.hunting(defs, wolf), Herds.radius(w, defs, herd[0])]
	return ""


# --- away ---------------------------------------------------------------------------------

func away_they_huddle_and_sleep_by_the_hour() -> String:
	var w := _world(7)
	_season(w, 1, 3, 23)
	var herds: Dictionary = Feral.herds(w)
	var herd: Array = herds["goat"].values()[0]
	if not herd.all(func(a): return a.tier == 2):
		return "a herd at founding is away"
	# Spread them out, then let the hour have them.
	for i in herd.size():
		herd[i].pos = _open_near(w, Feral.centre(herd[0]) + Vector2i(i * 3 - 3, 2), 0)
	Feral.hour(w, defs)
	if not herd.all(func(a): return Slumber.asleep(a)):
		return "away at night they sleep"
	if _spread_of(herd) > 4:
		return "away at night they huddle (spread %d)" % _spread_of(herd)
	_season(w, 1, 4, 10)
	Feral.hour(w, defs)
	if herd.any(func(a): return Slumber.asleep(a)):
		return "away by day they're up"
	# Brought into the bubble asleep at night, they lie where the hour left them.
	_season(w, 1, 4, 23)
	Feral.hour(w, defs)
	var at: Vector2i = herd[0].pos
	_player_at(w, at + Vector2i(0, 15))
	if herd[0].tier != 1:
		return "promoted into the bubble"
	if not Slumber.asleep(herd[0]):
		return "promoted asleep"
	if herd[0].pos != at:
		return "promoted where it lay"
	_run(w, 30 * Clock.MINUTE)
	return _problems(w)


func the_wolves_weigh_the_herd_away() -> String:
	var w := _world(7)
	_season(w, 2, 3, 10)
	var herd: Array = Feral.herds(w)["goat"].values()[0]
	var one := [herd[0]]
	var m1 := Herds.wolf_mult(w, defs, one)
	var m2 := Herds.wolf_mult(w, defs, herd.slice(0, 2))
	var big := []
	for i in Herds.BIG_HERD:
		big.append(herd[0])
	var m5 := Herds.wolf_mult(w, defs, big)
	if not (m1 > m2 and m2 > m5):
		return "a lone beast is likelier taken than a pair, a pair than a big herd (%.2f, %.2f, %.2f)" % [m1, m2, m5]
	var d: Dictionary = defs.get_def("animals", "goat")
	d["at_bay"] = true
	var ms := Herds.wolf_mult(w, defs, big)
	d.erase("at_bay")
	if ms >= m5:
		return "a kind that stands is a harder meal (%.2f against %.2f)" % [ms, m5]
	# Over many autumns away, lone beasts lose more than big herds.
	var lone_lost := 0
	var big_lost := 0
	var trials := 40
	var full := int(d.livestock.feral.herd[1])
	for t in trials:
		var w2 := _world(100 + t, false)
		_season(w2, 2, 0, 1)
		var hs: Dictionary = Feral.herds(w2).get("goat", {})
		var ids: Array = hs.keys()
		ids.sort()
		# one herd cut to one, another brought up to the most a herd begins with (1.2, feral_wolves: past
		# that it is crowded, and draws the wolves)
		var a: Array = hs[ids[0]]
		var b: Array = hs[ids[1]]
		while a.size() > 1:
			Animals.remove(w2, a.pop_back())
		while b.size() < full:
			var kid = Feral._feral_at(w2, defs, "goat", _open_near(w2, b[0].pos, 1), Feral.centre(b[0]), int(b[0].ai.herd))
			kid.tier = 2
			b.append(kid)
		var a0: int = a[0].id
		var bn := b.size()
		for day in 14:   # (the autumn: grazing, so only the wolves take them)
			w2.time += Clock.DAY
			Weather.update(w2, defs)
			Feral.day(w2, defs)
		if not w2.entities.has(a0) or not w2.entities[a0].alive:
			lone_lost += 1
		var left := 0
		for id in w2.entity_ids():
			var e = w2.entities[id]
			if e.alive and Feral.is_feral(e) and int(e.ai.get("herd", -1)) == int(b[0].ai.herd):
				left += 1
		if left < bn:
			big_lost += 1
	print("  over an autumn away: a lone goat lost %d of %d, a herd of %d lost one or more %d of %d" % [lone_lost, trials, full, big_lost, trials])
	if lone_lost <= big_lost:
		return "a lone goat should be lost oftener than a full herd loses one (%d against %d)" % [lone_lost, big_lost]
	if Herds.wolf_mult(w, defs, big, full) <= Herds.wolf_mult(w, defs, big.slice(0, full), full):
		return "a herd grown past the most it began with is crowded: the wolves come for it"
	return ""


func a_herd_that_lost_one_moves_off() -> String:
	var w := _world(7, false)
	_season(w, 2, 3, 1)
	var herd: Array = Feral.herds(w)["sheep"].values()[0]
	var c0 := Feral.centre(herd[0])
	var fb := Feral.block(defs, "sheep")
	var moved := false
	for i in 40:
		Feral._flee_ground(w, defs, "sheep", herd)
		if Feral.centre(herd[0]) != c0:
			moved = true
			break
	if not moved:
		return "a herd that lost one should take new ground"
	var c1 := Feral.centre(herd[0])
	if not w.map.has_tag(c1, String(fb.terrain_tag)) or Feral.near_a_place(w, c1, Feral.FAR_FROM_PLACES):
		return "its new ground should be its kind's, far from places"
	for a in herd:
		if Feral.centre(a) != c1:
			return "the whole herd moves"
		if Combat.dist(a.pos, c1) > 4:
			return "and they are on it (%s from %s)" % [a.pos, c1]
	return _problems(w)


func the_day_step_huddles_them() -> String:
	var w := _world(5)
	_season(w, 3, 1, 8)
	var herd: Array = Feral.herds(w)["goat"].values()[0]
	for i in herd.size():
		herd[i].pos = _open_near(w, Feral.centre(herd[0]) + Vector2i(i * 4 - 4, 3), 0)
	Skip.begin(w, defs)
	Skip.run(w, defs, 5)
	var alive := herd.filter(func(a): return a.alive and w.entities.has(a.id))
	if alive.size() >= 2 and _spread_of(alive) > 2 * Herds.DAY_R:
		return "after the days away the herd should be together (spread %d)" % _spread_of(alive)
	return _problems(w)


# --- worlds ---------------------------------------------------------------------------------

func a_reload_continues_exactly() -> String:
	var r := _wild_world(9)
	var w: World = r[0]
	var spot: Vector2i = r[1]
	_season(w, 2, 3, 19)   # an autumn evening: dusk, sleep, wolves
	_herd(w, "sheep", spot, 4, 2)
	_wolf(w, spot + Vector2i(14, 0))
	Animals.spawn_at(w, defs, "deer", _open_near(w, spot + Vector2i(-8, 4), 0))
	_run(w, 3 * Clock.HOUR)
	var rr := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var w2: World = rr.world
	if w2 == null:
		return "load: %s" % [rr]
	w2._defs = defs
	w2.checks = true
	if _form(w) != _form(w2):
		return "the save form should round-trip"
	_run(w, 6 * Clock.HOUR)
	_run(w2, 6 * Clock.HOUR)
	if _form(w) != _form(w2):
		return "the reloaded world went differently"
	return _problems(w2)


func the_playtest_world_loads_and_goes_on() -> String:
	var path := OS.get_environment("FH_PLAYTEST_WORLD070")
	if path == "":
		path = ProjectSettings.globalize_path("res://").path_join("../build/logs/phone/world19.json")
	if not FileAccess.file_exists(path):
		print("  (no playtest world at %s: skipped)" % path)
		return ""
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if not data is Dictionary:
		return "unreadable"
	var rr := Codec.from_dict(data, defs)
	var w: World = rr.world
	if w == null:
		return "load: %s" % [rr]
	w._defs = defs
	var before := Invariants.check(w, defs).size()
	# Out to the nearest herd, at dusk.
	var herd: Array = []
	var best := 1 << 30
	var pc := w.pc_entity()
	for kind in Feral.herds(w).keys():
		for h in Feral.herds(w)[kind].values():
			var dd := Combat.dist(h[0].pos, pc.pos)
			if dd < best:
				best = dd
				herd = h
	if herd.is_empty():
		return "no feral herds in the playtest world"
	var cal: Dictionary = defs.config.calendar
	var day := Clock.day(w.time)
	w.time = (day + 1) * Clock.DAY + 18 * Clock.HOUR
	Weather.update(w, defs)
	_player_at(w, herd[0].pos + Vector2i(0, 12))
	_run(w, 8 * Clock.HOUR)
	var asleep := herd.filter(func(a): return a.alive and Slumber.asleep(a)).size()
	print("  world19: herd of %d %s at %s; at 02:00 %d asleep, spread %d" % [herd.size(), herd[0].animal, herd[0].pos, asleep, _spread_of(herd)])
	if asleep == 0:
		return "the herd should sleep at night"
	var after := Invariants.check(w, defs).size()
	if after > before:
		return "invariants: %s" % [Invariants.check(w, defs)]
	return ""
