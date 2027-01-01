extends SceneTree
## 0.48 (the player, playtesting 0.47: "All goats and chickens are dead so I have none to buy or
## repopulate, let's add some wild ones that randomly spawn across the map to encourage
## exploring. Let's also increase the number of deer, add rabbits, etc."): feral herds out on
## the land (systems/feral.gd), rabbits and boar and more deer (data/animals/wild.json, a cap a
## side in Animals), and the fix for why his goats starved (the day step fed the herd from one
## store while the hay was in another: Livestock.feed_sources).
## tests/test_wild048.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Feral := preload("res://sim/systems/feral.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Pathing := preload("res://sim/systems/pathing.gd")

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["the_data", "ferals_on_a_fresh_world", "an_older_world_gets_them_once", "a_fixture_world_gets_them",
			"they_are_nobodys_and_tameable", "feed_in_the_pack_brings_them", "it_follows_so_far_and_goes_back", "the_player_tames_one_and_it_follows_home",
			"a_reload_continues_exactly", "the_herds_live_die_and_come_back", "villages_dont_take_them_all",
			"a_skip_leaves_them_be", "prey_and_hunters_have_caps_apart", "rabbits_and_deer_come",
			"a_rabbit_falls_to_a_sling", "a_boar_at_bay_turns", "the_day_step_feeds_from_every_store",
			"the_bubble_feeds_from_every_store"]:
		if only.size() > 0 and only[0] == "--only" and not name in only:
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


## Runs time an hour at a time, keeping the player well.
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		pc.health = 100.0
		seconds -= s


func _give(w: World, stacks: Array, item: String, qty: int) -> void:
	Inventory.add(stacks, item, qty)
	w.ledger_change(item, qty)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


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
		if e.alive and Feral.is_feral(e) and not e.ai.has("stray_at") and (kind == "" or e.animal == kind):   # (0.50: a stray cat come for the mice is no herd)
			out.append(e)
	return out


## Noon of a day in a season: 0 spring, 1 summer, 2 autumn, 3 winter (of the year `year`).
func _season(w: World, index: int, day_in := 0, hour := 12, year := 0) -> void:
	var cal: Dictionary = defs.config.calendar
	w.time = (year * Clock.year_days(cal) + index * int(cal.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


## The player set down beside an animal, on a free tile (the bubble updated, so it is in tier 1).
func _beside(w: World, a) -> Vector2i:
	var pc := w.pc_entity()
	var p := Places.free_beside(w, Rect2i(a.pos, Vector2i.ONE), a.pos)
	pc.pos = p
	pc.action = null
	Tiers.update(w, defs)
	return p


func _herds_ok(w: World) -> String:
	for e in _ferals(w):
		if not e.persistent or int(e.owner) != -1:
			return "%s should be persistent and nobody's" % e.name
		var fb := Feral.block(defs, e.animal)
		for place in w.map.places:
			if Livestock._dist_to(place.area, Feral.centre(e)) < Feral.FAR_FROM_PLACES:
				return "%s's ground %s is %d tiles from %s" % [e.name, Feral.centre(e), Livestock._dist_to(place.area, Feral.centre(e)), place.id]
		if not w.map.has_tag(Feral.centre(e), String(fb.terrain_tag)):
			return "%s's ground isn't %s" % [e.name, fb.terrain_tag]
	return ""


# --- the data ---------------------------------------------------------------------------

func the_data() -> String:
	for kind in ["goat", "hen"]:
		if Feral.block(defs, kind).is_empty():
			return "%s should go feral" % kind
	for kind in ["rabbit", "boar", "deer"]:
		if not defs.has("animals", kind) or not defs.get_def("animals", kind).has("spawn"):
			return "%s should come by a spawn table" % kind
	if not bool(defs.get_def("animals", "boar").get("at_bay", false)):
		return "a boar turns at bay"
	if not defs.get_def("animals", "rabbit").drops.any(func(s): return s.item == "rabbit_pelt"):
		return "a rabbit gives a pelt"
	var st: Dictionary = defs.get_def("processes", "stitch_pelts")
	if st.is_empty() or String(st.outputs[0].item) != "hide":
		return "four pelts stitch into a hide"
	if float(defs.get_def("animals", "deer").spawn.chance_per_day) <= 0.5:
		return "more deer than 0.47 (0.5 a day)"
	return ""


# --- ferals: placed ----------------------------------------------------------------------

func ferals_on_a_fresh_world() -> String:
	for s in [7, 3, 11]:
		var w := _world(s)
		var all := Feral.herds(w)
		for kind in Feral.kinds(defs):
			var fb := Feral.block(defs, kind)
			var n: int = all.get(kind, {}).size()
			if n != int(fb.herds):
				return "seed %d: %d herds of %s, expected %d" % [s, n, kind, int(fb.herds)]
			for h in all[kind].values():
				if h.size() < int(fb.herd[0]) or h.size() > int(fb.herd[1]):
					return "seed %d: a herd of %d %s" % [s, h.size(), kind]
		var bad := _herds_ok(w)
		if bad != "":
			return "seed %d: %s" % [s, bad]
		for e in _ferals(w):
			if e.tier != 2:
				return "seed %d: %s is in the bubble at the start (out of sight is the point)" % [s, e.name]
			if not e.name.begins_with("Feral"):
				return "seed %d: named %s" % [s, e.name]
		if _events(w, "ferals_came").size() != 1:
			return "seed %d: one ferals_came at founding" % s
		var p := _problems(w)
		if p != "":
			return p
	return ""


## A world saved before 0.48 (no stamp, no ferals): it gains them on load, once.
func an_older_world_gets_them_once() -> String:
	var w := _world(5)
	for e in _ferals(w):
		Animals.remove(w, e)
	w.entities[w.homestead].ai.erase(Feral.MARK)
	var d := Codec.to_dict(w, defs, "t")
	var r := Codec.from_dict(d, defs)
	var w2: World = r.world
	if w2 == null:
		return "load: %s" % [r]
	var n := _ferals(w2).size()
	if n < 7:
		return "an older world should get its herds on load: %d" % n
	w2._defs = defs
	var bad := _herds_ok(w2)
	if bad != "":
		return bad
	var r2 := Codec.from_dict(Codec.to_dict(w2, defs, "t"), defs)
	if _ferals(r2.world).size() != n:
		return "a second load should add none: %d then %d" % [n, _ferals(r2.world).size()]
	return _problems(w2)


## The oldest fixtures that still load (a format-14 world and a format-9 one) gain herds too.
func a_fixture_world_gets_them() -> String:
	for f in ["v14_peoples.json", "v9_combat.json"]:
		var r: Dictionary = Store.read_world_file(ProjectSettings.globalize_path("res://../fixtures/saves/" + f), defs)
		if r.get("world") == null:
			return "%s didn't load: %s" % [f, r]
		var w: World = r.world
		w._defs = defs
		if _ferals(w).size() < 7:
			return "%s: %d ferals" % [f, _ferals(w).size()]
		var p := _problems(w)
		if p != "":
			return "%s: %s" % [f, p]
	return ""


# --- ferals: nobody's, tamed ------------------------------------------------------------

func they_are_nobodys_and_tameable() -> String:
	var w := _world(7)
	var goat = _ferals(w, "goat")[0]
	if not Livestock.keeperless(w, defs, goat):
		return "a feral goat is nobody's (keeperless)"
	_beside(w, goat)
	var pc := w.pc_entity()
	if goat.tier != 1:
		return "beside the player it is in the bubble"
	var why := Livestock.tame_refusal(w, defs, pc, goat)
	if why != "":
		return "the player may tame it: %s" % why
	var bare := Livestock.tame_chance(w, defs, pc, goat, false)
	if absf(bare - (Livestock.TAME_BASE - Livestock.TAME_PER_WILL * 5 - Feral.TAME_WARY)) > 0.001:
		return "a feral goat is a little warier than a pen's stray: %.2f" % bare
	if Livestock.tame_chance(w, defs, pc, goat, true) <= bare:
		return "hay should help"
	# Nobody sells a feral one, and a village's own herd is unaffected.
	for m in w.living_people():
		for k in Livestock.for_sale(w, defs, m):
			if Livestock.owned(w, Places.home_id(w, m)).filter(func(a): return a.animal == k).any(func(a): return Feral.is_feral(a)):
				return "a feral one counted in a village's herd"
	if Feral.words(w, defs, goat, pc) == "":
		return "the screen's words for it"
	return _problems(w)


func feed_in_the_pack_brings_them() -> String:
	var w := _world(7)
	_season(w, 1, 3, 10)
	var goat = _ferals(w, "goat")[0]
	var pc := w.pc_entity()
	# Five tiles off, empty-handed: nothing draws it (it only wanders its ground).
	pc.pos = _open_near(w, goat.pos, 5)
	Tiers.update(w, defs)
	if Feral.lured_by(w, defs, goat, int(defs.get_def("animals", "goat").sight)) != null:
		return "an empty hand shouldn't lure a feral goat"
	_give(w, pc.inventory, "hay", 3)
	for i in 30:
		_run(w, Clock.MINUTE)
		if Combat.dist(goat.pos, pc.pos) <= 1:
			return _problems(w)
	return "hay in the pack should bring it over (it is %d tiles off)" % Combat.dist(goat.pos, pc.pos)


## 1.5 (ferals_turn_back): led on by the hay, each kind follows a way past its ground, turns back, stays there while
## the hay goes on standing about in sight, and will come again another time.
func it_follows_so_far_and_goes_back() -> String:
	for kind in ["goat", "hen"]:
		var w := _world(7)
		_season(w, 1, 3, 9)
		var a = _ferals(w, kind)[0]
		var pc := w.pc_entity()
		var home := Feral.centre(a)
		var rng := int(Feral.block(defs, kind).range)
		var near: int = mini(6, int(defs.get_def("animals", kind).sight))
		_give(w, pc.inventory, "hay" if kind == "goat" else "barley", 3)
		var most := 0
		var led := 0
		for i in 120:   # walked away from its ground, always a few tiles ahead of it, in its sight
			if a.ai.has(Feral.HAD_ENOUGH):
				break
			var on: Vector2i = a.pos
			for x in range(1 - near, near):
				for y in range(1 - near, near):
					var p: Vector2i = a.pos + Vector2i(x, y)
					if Combat.dist(p, home) > Combat.dist(on, home) and w.map.walkable(p) and w.structure_at(p) == null and not Pathing.find(w.map, a.pos, p).is_empty():
						on = p
			pc.pos = on
			pc.action = null
			Tiers.update(w, defs)
			_run(w, Clock.MINUTE)
			most = maxi(most, Combat.dist(a.pos, home))
			led += 1
		if not a.ai.has(Feral.HAD_ENOUGH):
			return "a %s led for %d minutes never turned back (%d tiles off)" % [kind, led, most]
		if most < rng + 2 or most > rng + Feral.FOLLOW + 6:
			return "a %s should follow a way past its ground and no further (%d tiles, its range %d)" % [kind, most, rng]
		if Feral.centre(a) != home:
			return "its ground is where it was grazing (%s, was %s)" % [Feral.centre(a), home]
		_run(w, 90 * Clock.MINUTE)   # the player stands where it left them
		var off := Combat.dist(a.pos, home)
		print("  a %s followed %d tiles from its ground, and is %d off it an hour and a half on" % [kind, most, off])
		if off > rng + 3:
			return "a %s should be back on its ground (%d tiles off)" % [kind, off]
		pc.pos = _open_near(w, a.pos, 3)
		Tiers.update(w, defs)
		if Feral.lured_by(w, defs, a, 8) != null:
			return "a %s just back is drawn again at once" % kind
		_run(w, 7 * Clock.HOUR)
		if a.ai.has(Feral.HAD_ENOUGH):
			return "a %s would never come to feed again" % kind
		var p := _problems(w)
		if p != "":
			return "%s: %s" % [kind, p]
	return ""


func _open_near(w: World, at: Vector2i, d: int) -> Vector2i:
	for r in range(d, d + 6):
		for p in [at + Vector2i(r, 0), at + Vector2i(-r, 0), at + Vector2i(0, r), at + Vector2i(0, -r)]:
			if w.map.walkable(p) and w.structure_at(p) == null:
				return p
	return at + Vector2i(1, 0)


func the_player_tames_one_and_it_follows_home() -> String:
	var w := _world(7)
	_season(w, 1, 3, 9)
	var hen = _ferals(w, "hen")[0]
	_beside(w, hen)
	var pc := w.pc_entity()
	pc.skills["animal_handling"] = 6.0
	_give(w, pc.inventory, "barley", 10)
	var tamed := false
	for i in 12:
		pc.action = null
		Combat.leave_combat(w, hen)
		if Combat.dist(hen.pos, pc.pos) > 1:
			_beside(w, hen)
		var err := _go(w, {"type": "work", "process": "tame_hen", "target": hen.id})
		if err != "":
			return "try %d: %s" % [i, err]
		_run(w, Clock.HOUR + 5 * Clock.MINUTE)
		if int(hen.owner) >= 0:
			tamed = true
			break
	if not tamed:
		return "a dozen tries with barley and some skill should win a hen (%d failed)" % _events(w, "tame_failed").size()
	if Feral.is_feral(hen) or Places.home_id(w, pc) != Livestock.place_of(w, hen):
		return "tamed, it is the homestead's"
	if hen.name != "Hen":
		return "tamed, it is a hen, not %s" % hen.name
	# She walks home a way; it follows her (kept animals follow someone of their place).
	var home := Places.home_area(w, pc).get_center()
	pc.pos = _open_near(w, hen.pos, 4)
	var start := Combat.dist(hen.pos, home)
	for i in 30:
		_run(w, Clock.MINUTE)
	if Combat.dist(hen.pos, pc.pos) > 3:
		return "it should follow her: %d tiles off" % Combat.dist(hen.pos, pc.pos)
	if start <= 0:
		return "?"
	return _problems(w)


# --- ferals: their time ------------------------------------------------------------------

## A world with a herd in the bubble (the player beside it) and the rest away, saved and
## reloaded mid-way: both go on the same, to the byte.
func a_reload_continues_exactly() -> String:
	var w := _world(9)
	_season(w, 3, 2, 8)   # winter: the herds go hungry, some are lost
	var goat = _ferals(w, "goat")[0]
	_beside(w, goat)
	_run(w, 2 * Clock.DAY)
	var r := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	var w2: World = r.world
	if w2 == null:
		return "load: %s" % [r]
	w2._defs = defs
	w2.checks = true
	if _form(w) != _form(w2):
		return "the save form should round-trip"
	_run(w, 3 * Clock.DAY)
	_run(w2, 3 * Clock.DAY)
	if _form(w) != _form(w2):
		return "the reloaded world went differently"
	return _problems(w2)


## Three years of the herds' days on their own: never past max_herd, young born, some lost,
## and a world with every feral gone gets herds back.
func the_herds_live_die_and_come_back() -> String:
	var w := _world(4, false)
	var start := _ferals(w).size()
	var most := {}
	for d in 180:
		w.time += Clock.DAY
		Weather.update(w, defs)
		Feral.day(w, defs)
		for kind in Feral.kinds(defs):
			for h in Feral.herds(w).get(kind, {}).values():
				if h.size() > int(Feral.block(defs, kind).max_herd):
					return "a herd of %d %s" % [h.size(), kind]
			most[kind] = maxi(int(most.get(kind, 0)), Feral.herds(w).get(kind, {}).size())
	var born := 0
	for e in _ferals(w):
		if e.id > start + 400:
			born += 1
	if _ferals(w).is_empty():
		return "three years left no ferals at all"
	var p := _problems(w)
	if p != "":
		return p
	for e in _ferals(w):
		Animals.remove(w, e)
	var back := 0
	for d in 360:
		w.time += Clock.DAY
		Weather.update(w, defs)
		Feral.day(w, defs)
	for kind in Feral.kinds(defs):
		var n: int = Feral.herds(w).get(kind, {}).size()
		if n < 1:
			return "six years after every %s was gone, none had turned up" % kind
		back += n
	print("  herds back after every one was gone: %d; %d ferals at the end; the most herds: %s" % [back, _ferals(w).size(), most])
	return _herds_ok(w)


## A day's turn after day's turn of villagers claiming strays: far-off herds are left alone.
func villages_dont_take_them_all() -> String:
	var w := _world(7)
	var n := _ferals(w).size()
	for d in 20:
		Livestock.claim_strays(w, defs, true)
		Livestock.claim_strays(w, defs, false)
	if _ferals(w).size() != n:
		return "villages took %d ferals from 45 tiles off" % (n - _ferals(w).size())
	return ""


func a_skip_leaves_them_be() -> String:
	var w := _world(7)
	var goat = _ferals(w, "goat")[0]
	_beside(w, goat)
	Animals.spawn_pack(w, defs, "deer")
	var n := _ferals(w).size()
	Skip.begin(w, defs)
	if _ferals(w).size() != n:
		return "the skip cleared feral herds"
	if Animals.alive_count(w) != 0:
		return "the skip should clear the wild animals"
	Skip.run(w, defs, 20)
	for e in _ferals(w):
		if e.tier != 2:
			return "%s stayed in the bubble through the years" % e.name
	w.skipping = false
	return _herds_ok(w)


# --- more life --------------------------------------------------------------------------

func prey_and_hunters_have_caps_apart() -> String:
	var w := _world(7)
	_season(w, 2, 3, 12)   # autumn: wolves and deer both about
	var pc := w.pc_entity()
	var tries := 0
	while Animals.alive_count(w, "hostile") < Animals.MAX_HOSTILE and tries < 40:
		Animals.spawn_pack(w, defs, "wolf")
		tries += 1
	if Animals.alive_count(w, "hostile") > Animals.MAX_HOSTILE:
		return "%d hunters (cap %d)" % [Animals.alive_count(w, "hostile"), Animals.MAX_HOSTILE]
	var deer := Animals.spawn_pack(w, defs, "deer")
	if deer.is_empty():
		return "a full complement of wolves kept the deer away"
	for i in 30:
		Animals.spawn_pack(w, defs, "deer")
		Animals.spawn_pack(w, defs, "rabbit")
	if Animals.alive_count(w, "", "deer") > int(defs.get_def("animals", "deer").spawn.max_alive):
		return "%d deer (cap %d)" % [Animals.alive_count(w, "", "deer"), int(defs.get_def("animals", "deer").spawn.max_alive)]
	if Animals.alive_count(w, "prey") > Animals.MAX_PREY:
		return "%d prey (cap %d)" % [Animals.alive_count(w, "prey"), Animals.MAX_PREY]
	if Animals.alive_count(w, "", "rabbit") < 1:
		return "rabbits should have room"
	if pc == null:
		return "?"
	return _problems(w)


## Three summer days out on the meadows: rabbits and deer come by.
func rabbits_and_deer_come() -> String:
	# 1.6: up to three worlds, and the same three days in each: which hour they come is a roll, and one world's dice can
	# pass over a kind for days (measured in world 7: any hour of the three days had room and ground for rabbits, and
	# none came; the five worlds after it had six to eight each).
	var seen := {}
	var w = null
	for s in [7, 8, 9]:
		w = _world(s)
		_season(w, 1, 2, 6)
		var pc = w.pc_entity()
		pc.pos = Vector2i(120, 170)
		pc.pos = _open_near(w, pc.pos, 0)
		Tiers.update(w, defs)
		_run(w, 3 * Clock.DAY)
		for ev in _events(w, "animals_came"):
			seen[String(ev.data.animal)] = int(seen.get(String(ev.data.animal), 0)) + int(ev.data.count)
		if seen.has("rabbit") and seen.has("deer"):
			break
	if int(seen.get("rabbit", 0)) < 1 or int(seen.get("deer", 0)) < 1:
		return "three summer days should bring rabbits and deer: %s" % [seen]
	print("  three summer days: %s" % [seen])
	return _problems(w)


func a_rabbit_falls_to_a_sling() -> String:
	var w := _world(7)
	_season(w, 1, 2, 10)
	var pc := w.pc_entity()
	pc.pos = _open_near(w, Vector2i(120, 170), 0)
	Tiers.update(w, defs)
	_give(w, pc.inventory, "sling", 1)
	pc.skills["ranged"] = 4.0
	var spot := _open_near(w, pc.pos, 3)
	var rabbit = Animals.spawn_at(w, defs, "rabbit", spot)
	_go(w, {"type": "stance", "intent": "aggressive", "method": "ranged"})
	var err := _go(w, {"type": "attack", "target": rabbit.id})
	if err != "":
		return "attack: %s" % err
	for i in 120:
		Sim.step(w, defs)
		if not rabbit.alive:
			break
	if rabbit.alive:
		return "a sling at three tiles should bring a rabbit down (hp %d)" % rabbit.hp
	if Inventory.count(pc.inventory, "rabbit_pelt") != 1 or Inventory.count(pc.inventory, "raw_meat") != 1:
		return "a rabbit gives a meat and a pelt: %s" % [pc.inventory]
	return _problems(w)


func a_boar_at_bay_turns() -> String:
	var w := _world(7)
	_season(w, 2, 2, 10)
	var pc := w.pc_entity()
	pc.pos = _open_near(w, Vector2i(120, 170), 0)
	Tiers.update(w, defs)
	_give(w, pc.inventory, "club", 1)
	pc.hp_max = 40
	pc.hp = 40
	var boar = Animals.spawn_at(w, defs, "boar", _open_near(w, pc.pos, 1))
	_go(w, {"type": "stance", "intent": "aggressive", "method": "melee"})
	var err := _go(w, {"type": "attack", "target": boar.id})
	if err != "":
		return "attack: %s" % err
	var gored := false
	for i in 600:
		Sim.step(w, defs)
		if pc.hp < pc.hp_max or int(pc.wounds) > 0:
			gored = true
		if not boar.alive or (boar.combat.is_empty() and pc.combat.is_empty()):
			break
	if not gored:
		return "a boar attacked from beside it should turn and gore (it is %s)" % ("dead" if not boar.alive else "alive")
	# A deer doesn't.
	var w2 := _world(7)
	_season(w2, 2, 2, 10)
	var pc2 := w2.pc_entity()
	pc2.pos = pc.pos
	Tiers.update(w2, defs)
	_give(w2, pc2.inventory, "club", 1)
	pc2.hp_max = 40
	pc2.hp = 40
	var deer = Animals.spawn_at(w2, defs, "deer", _open_near(w2, pc2.pos, 1))
	_go(w2, {"type": "stance", "intent": "aggressive", "method": "melee"})
	_go(w2, {"type": "attack", "target": deer.id})
	for i in 600:
		Sim.step(w2, defs)
		if pc2.hp < pc2.hp_max:
			return "a deer struck back"
		if not deer.alive or (deer.combat.is_empty() and pc2.combat.is_empty()):
			break
	return _problems(w)


# --- the player's goats ---------------------------------------------------------------------

## A household with two stores: the hay in the second. In winter the day step feeds the herd
## from it (0.47 looked in the first store only, and every goat at the homestead starved).
func the_day_step_feeds_from_every_store() -> String:
	var w := _world(7)
	_season(w, 3, 2, 12)
	var area := Places.area(w, "brackenford")
	var stores := Places.stores(w, defs, area).filter(func(s): return Places.general(defs, s))   # (0.58: not a craft's store)
	if stores.size() < 2:
		return "Brackenford should have two stores (%d)" % stores.size()
	for s in stores:
		for it in ["hay", "barley", "barley_seed"]:
			var n := Inventory.count(s.storage, it)
			if n > 0:
				Inventory.take(s.storage, it, n)
				w.ledger_change(it, -n)
	var last: Dictionary = stores[stores.size() - 1]
	_give(w, last.storage, "hay", 20)
	var first = Livestock._store_in(w, area)
	if first == last:
		return "the test wants the hay outside the first store"
	var goats := Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "goat")
	for g in goats:
		g.needs["food"] = 10.0
	var members := w.living_people().filter(func(p): return Places.home_id(w, p) == "brackenford")
	var place: Dictionary = {}
	for pl in w.map.places:
		if pl.id == "brackenford":
			place = pl
	Livestock.day(w, defs, place, members, null)
	for g in goats:
		if Livestock.hungry(g):
			return "the day step left a goat hungry with hay in the other store"
	if Inventory.count(last.storage, "hay") != 20 - goats.size():
		return "the hay should come out of the store that has it: %d left" % Inventory.count(last.storage, "hay")
	return _problems(w)


## The bubble: a hungry animal eats from whichever store at home has the feed, too (0.79: by itself).
func the_bubble_feeds_from_every_store() -> String:
	var w := _world(7)
	_season(w, 3, 2, 10)
	var area := Places.area(w, "brackenford")
	var stores := Places.stores(w, defs, area).filter(func(s): return Places.general(defs, s))   # (0.58: not a craft's store)
	for s in stores:
		for it in ["hay"]:
			var n := Inventory.count(s.storage, it)
			if n > 0:
				Inventory.take(s.storage, it, n)
				w.ledger_change(it, -n)
	var last: Dictionary = stores[stores.size() - 1]
	_give(w, last.storage, "hay", 20)
	var goats := Livestock.owned(w, "brackenford").filter(func(a): return a.animal == "goat")
	for g in goats:
		g.needs["food"] = 10.0
	# 0.79: nobody fetches it; each goat eats from whichever store at home has the hay, itself.
	for g in goats:
		Livestock.hour(w, defs, g)
		if Livestock.hungry(g):
			return "a hungry goat should eat from the store that has the hay"
	if Inventory.count(last.storage, "hay") != 20 - goats.size():
		return "a hay a goat from that store: %d left" % Inventory.count(last.storage, "hay")
	return _problems(w)
