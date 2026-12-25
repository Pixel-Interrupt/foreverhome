extends SceneTree
## 0.46 "after the years" (the player, joining their world a century on as Garrick, day 6132): seed
## that piled up in the stores and the fields it might have called for; fish that rotted in
## their thousands days after the skip; a granary Wren began that the century never finished,
## and no thanks for finishing it; bands of two against a homestead of sixteen.
## tests/test_econ046.py runs it.
##   godot --headless --path game --script res://tools/check_econ046.gd [-- --only <name> ...]
## The player's exports (scratchpad) are used where present and skipped where not.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Entity := preload("res://sim/state/entity.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Spoilage := preload("res://sim/systems/spoilage.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Building := preload("res://sim/systems/building.gd")
const Social := preload("res://sim/systems/social.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const AI := preload("res://sim/systems/ai.gd")
const Raids := preload("res://sim/systems/raids.gd")
const Threat := preload("res://sim/systems/threat.gd")
const Story := preload("res://sim/systems/story.gd")
const Groups := preload("res://sim/systems/groups.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Store := preload("res://sim/save/store.gd")

const SCRATCH := "user://playtest/"
const AFTER := SCRATCH + "ex046/foreverhome-2026-11-19-day6132.json"   # right after the century (0.45.0)
const BEFORE := SCRATCH + "ex044/foreverhome-2026-11-18-day130.json"   # the moment the century began (0.43.0)

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in [
			# 1. seed and fields
			"playtest_seed_is_kept_to_a_reserve", "a_new_homesteads_seed_is_kept_whole", "fields_go_by_mouths_and_hands",
			"playtest_homestead_wants_no_more_fields", "a_years_food_digs_no_more", "the_skip_keeps_seed_to_its_reserve",
			# 2. food that won't keep
			"the_day_step_spoils_at_the_days_warmth", "fish_only_as_home_can_use", "villagers_leave_fish_they_cant_use",
			"the_skip_fishes_no_more_than_it_can_use",
			# 3. plans and thanks
			"playtest_granary_is_built_in_the_skip", "a_stuck_plan_waits_for_the_next", "finishing_a_building_earns_thanks",
			# 4. threat
			"a_small_home_meets_trouble_as_before", "playtest_homestead_of_six_is_still_small", "a_strong_home_meets_more",
			"a_big_pack_hunts_a_pair", "band_size_against_household_size",
			# The player's world, played on
			"playtest_world_plays_on"]:
		var args := OS.get_cmdline_user_args()
		if args.has("--only") and not name in args:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg) + "  (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}
	return w


func _export(path: String) -> World:
	if not FileAccess.file_exists(path):
		return null
	var w = Store.read_world_file(path, defs).world
	if w != null:
		w._defs = defs
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].alive:
			return w.entities[id]
	return null


func _place(w: World, id: String) -> Dictionary:
	for p in w.map.places:
		if String(p.id) == id:
			return p
	return {}


func _held(w: World, home: Rect2i, item: String) -> int:
	return Inventory.count(Places.stock(w, defs, home), item)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p.slice(0, 5)]


## A person of an age (in years), at a place, for the counts.
func _person(w: World, age: float, place_id: String, lives_there := true) -> Entity:
	var e := Entity.new()
	e.id = w.new_id()
	e.kind = "person"
	e.name = "Test%d" % e.id
	e.born = w.time - int(age * Clock.year_seconds(defs.config.calendar))
	for n in defs.ids("needs"):
		e.needs[n] = 95.0
	for a in ["strength", "dexterity", "willpower"]:
		e.attributes[a] = 10
	e.pos = Places.area(w, place_id).get_center()
	e.tier = 2
	w.add(e)
	if lives_there:
		Social.form(w, "home", e.id, w.place_ids[place_id])
	return e


func _to_season(w: World, season: String, day_in := 5, hour := 2) -> void:
	var cal: Dictionary = defs.config.calendar
	var i: int = cal.seasons.find(season)
	var year: int = Clock.day(w.time) / (int(cal.season_days) * cal.seasons.size()) + 1
	w.time = (year * int(cal.season_days) * cal.seasons.size() + i * int(cal.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}


# --- 1. seed and fields --------------------------------------------------------------------------

## The export holds 2065 barley seed and 1152 turnip seed at the homestead, 24 fields: the
## reserve is two sowings of 24 fields, and the barley beyond it goes into the larder as grain.
func playtest_seed_is_kept_to_a_reserve() -> String:
	var w := _export(AFTER)
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	var home := Places.area(w, "homestead")
	var mem := Raids.members(w, "homestead")
	var seed0 := _held(w, home, "barley_seed")
	var tseed0 := _held(w, home, "turnip_seed")
	var grain0 := _held(w, home, "barley")
	var fields: int = maxi(Farming.fields_in(w, defs, home).size(), Priorities.fields_wanted(w, defs, mem))
	var let_go := Farming.keep_seed(w, defs, home, mem)
	var seed1 := _held(w, home, "barley_seed")
	var tseed1 := _held(w, home, "turnip_seed")
	var grain1 := _held(w, home, "barley")
	print("  the homestead (%d fields): barley seed %d -> %d, turnip seed %d -> %d, barley %d -> %d" % [Farming.fields_in(w, defs, home).size(), seed0, seed1, tseed0, tseed1, grain0, grain1])
	if seed0 < 1000:
		return "set-up: the export holds a thousand barley seed (%d)" % seed0
	if seed1 != Farming.seed_reserve(defs, "barley_seed", fields) or tseed1 != Farming.seed_reserve(defs, "turnip_seed", fields):
		return "the seed kept is the reserve: %d / %d" % [seed1, tseed1]
	if grain1 - grain0 != seed0 - seed1:
		return "the barley seed let go is barley in the larder (%d for %d)" % [grain1 - grain0, seed0 - seed1]
	if let_go != (seed0 - seed1) + (tseed0 - tseed1):
		return "what was let go is counted"
	if Farming.keep_seed(w, defs, home, mem) != 0:
		return "a second day lets nothing more go"
	return _problems(w)


## The homestead starts with 8 barley seed and 4 turnip and no field: all of it is kept.
func a_new_homesteads_seed_is_kept_whole() -> String:
	var w := _world()
	var home := Places.area(w, "homestead")
	var b := _held(w, home, "barley_seed")
	var t := _held(w, home, "turnip_seed")
	Farming.keep_seed(w, defs, home, Raids.members(w, "homestead"))
	Sim.run(w, defs, Clock.DAY)
	if _held(w, home, "barley_seed") != b or _held(w, home, "turnip_seed") != t or b == 0:
		return "a new homestead's seed stays as it is (%d/%d -> %d/%d)" % [b, t, _held(w, home, "barley_seed"), _held(w, home, "turnip_seed")]
	return ""


## Fields by mouths and hands: the three at founding (Wren is 17) want six as before; two grown
## with four small children, four; sixteen grown, 24 at most (it was two a head, so 32 and climbing).
func fields_go_by_mouths_and_hands() -> String:
	var w := _world()
	var mem := Raids.members(w, "homestead")
	var n3: int = Priorities.fields_wanted(w, defs, mem)
	var small := [_person(w, 30, "eastmere"), _person(w, 30, "eastmere"), _person(w, 6, "eastmere"), _person(w, 8, "eastmere"), _person(w, 10, "eastmere"), _person(w, 3, "eastmere")]
	var n_kids: int = Priorities.fields_wanted(w, defs, small)
	var many := []
	for i in 16:
		many.append(_person(w, 25 + i, "brackenford"))
	var n16: int = Priorities.fields_wanted(w, defs, many)
	print("  fields wanted: %d for the three at founding, %d for two grown and four children, %d for sixteen grown" % [n3, n_kids, n16])
	if n3 != mem.size() * Priorities.FIELDS_A_HEAD:
		return "a small household wants two fields a head, as before (%d for %d)" % [n3, mem.size()]
	if n_kids != 4:
		return "children don't dig: two grown want four (%d)" % n_kids
	if n16 != Priorities.FIELDS_MOST:
		return "a big household stops at FIELDS_MOST (%d)" % n16
	return ""


## The player's homestead: sixteen people, 24 fields and two thousand seed: no new field (it
## wanted eight more, and Brackenford, twenty-two people on five fields, wants some still).
func playtest_homestead_wants_no_more_fields() -> String:
	var w := _export(AFTER)
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	var out := []
	for pid in ["homestead", "brackenford", "eastmere"]:
		var home := Places.area(w, pid)
		var mem: Array = Priorities.members(w, pid)
		var f: Dictionary = Priorities._field_want(w, defs, home, mem, Places.stock(w, defs, home))
		out.append("%s %d people, %d fields, wants %d: %s" % [pid, mem.size(), Farming.fields_in(w, defs, home).size(), Priorities.fields_wanted(w, defs, mem), "another" if not f.is_empty() else "no more"])
		if pid == "homestead" and not f.is_empty():
			return "the homestead has its fields (%s)" % [out]
	print("  " + "; ".join(out))
	return ""


## A household with a year's lasting food in store digs no more.
func a_years_food_digs_no_more() -> String:
	var w := _world()
	_to_season(w, "spring", 3, 10)
	var home := Places.area(w, "homestead")
	var mem := Priorities.members(w, "homestead")
	var store = Places.store(w, defs, mem[0], home)
	Inventory.add(store.storage, "barley_seed", 40)
	w.ledger_change("barley_seed", 40)
	if Priorities._field_want(w, defs, home, mem, Places.stock(w, defs, home)).is_empty():
		return "set-up: seed and no fields wants a field"
	var year: float = float(mem.size()) * Priorities._per_day(defs, "nutrition") * float(Clock.year_days(defs.config.calendar))
	var n := int(ceil(year / float(defs.get_def("items", "smoked_fish").properties.nutrition)))
	Inventory.add(store.storage, "smoked_fish", n)
	w.ledger_change("smoked_fish", n)
	if not Priorities._field_want(w, defs, home, mem, Places.stock(w, defs, home)).is_empty():
		return "a year's food in store: no new field"
	return ""


## Two years of the century from where the player's began: the stores' seed stays at its reserve.
func the_skip_keeps_seed_to_its_reserve() -> String:
	var w := _export(BEFORE)
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	Skip.begin(w, defs)
	var most := 0
	for d in 120:
		Chronicle.day(w, defs)
		for p in w.map.places:
			var mem := Raids.members(w, String(p.id))
			if mem.is_empty():
				continue
			var fields: int = maxi(Farming.fields_in(w, defs, p.area).size(), Priorities.fields_wanted(w, defs, mem))
			var over: int = _held(w, p.area, "barley_seed") - Farming.seed_reserve(defs, "barley_seed", fields)
			most = maxi(most, over)
	print("  two years: the barley seed went past its reserve by %d at most (before the day's turn)" % most)
	if most > 60:   # (a harvest's seed lands during the day; the turn takes it back)
		return "seed piles up in the skip (%d past the reserve)" % most
	return _problems(w)


# --- 2. food that won't keep ----------------------------------------------------------------------

## A day of the day step's spoilage against a day of the live game's ten-minute ticks, from 02:00
## in spring (when the player's century began): within a tenth. The moment's warmth was a third of it.
func the_day_step_spoils_at_the_days_warmth() -> String:
	var a := _world()
	_to_season(a, "spring", 5, 2)
	var b := _world()
	_to_season(b, "spring", 5, 2)
	var moment: float = Spoilage.temperature_mult(defs, Weather.air_temp(a, defs, a.time)) * 24.0
	var sa: Dictionary = _fish_stack(a)
	Spoilage.day_tick(a, defs)
	var sb: Dictionary = _fish_stack(b)
	for i in Clock.DAY / Spoilage.EVERY:
		b.time += Spoilage.EVERY
		Spoilage.tick(b, defs, Spoilage.EVERY)
	print("  a spring day's spoilage of a store's fish from 02:00: day step %.1f h, live %.1f h (the moment's warmth: %.1f h)" % [sa.spoil, sb.spoil, moment])
	if absf(sa.spoil - sb.spoil) > 0.1 * sb.spoil:
		return "the day step spoils as the live day does (%.1f against %.1f)" % [sa.spoil, sb.spoil]
	return ""


func _fish_stack(w: World) -> Dictionary:
	var home := Places.area(w, "homestead")
	var store = Places.stores(w, defs, home)[0]
	Inventory.add(store.storage, "raw_fish", 5)
	w.ledger_change("raw_fish", 5)
	for st in store.storage:
		if st.item == "raw_fish":
			return st
	return {}


## The room for fish: a few days' eating of the household's when there's a rack, none once the
## store holds that much; fresh food that spoils later doesn't take fish's room.
func fish_only_as_home_can_use() -> String:
	var w := _world()
	_to_season(w, "summer", 3, 10)
	var home := Places.area(w, "homestead")
	var mem := Priorities.members(w, "homestead")
	var stock := Places.stock(w, defs, home)
	var room0 := Priorities.fresh_room(w, defs, home, mem.size(), "raw_fish", stock)
	var per: float = Priorities._per_day(defs, "nutrition")
	var lay := Priorities.layable(w, defs, home, "raw_fish")
	var want := int(floor(float(mem.size()) * per * (Priorities.FRESH_DAYS + (Priorities.FRESH_LAY_DAYS if lay else 0.0)) / 5.0))
	print("  the founding homestead in summer: room for %d fish (a rack at home: %s)" % [room0, lay])
	if room0 > want or room0 <= 0:
		return "room for %d fish, not %d" % [room0, want]
	var store = Places.stores(w, defs, home)[0]
	Inventory.add(store.storage, "turnip", 400)
	w.ledger_change("turnip", 400)
	if Priorities.fresh_room(w, defs, home, mem.size(), "raw_fish", Places.stock(w, defs, home)) != room0:
		return "turnips keep longer than fish: they don't take its room"
	Inventory.add(store.storage, "raw_fish", room0 + 5)
	w.ledger_change("raw_fish", room0 + 5)
	if Priorities.fresh_room(w, defs, home, mem.size(), "raw_fish", Places.stock(w, defs, home)) != 0:
		return "a store full of fish has no room for more"
	if Priorities.fresh_room(w, defs, home, mem.size(), "smoked_fish", Places.stock(w, defs, home)) < 1 << 29:
		return "food that keeps is never capped"
	return ""


## Live: with the store full of fish, nobody of the household goes fishing.
func villagers_leave_fish_they_cant_use() -> String:
	var w := _world()
	_to_season(w, "summer", 3, 10)
	var hale = _who(w, "Hale")
	var foods0: Array = AI.household_foods(w, defs, hale)
	if not "catch_fish" in foods0:
		return "set-up: fishing is a food process (%s)" % [foods0]
	var home := Places.area(w, "homestead")
	var store = Places.stores(w, defs, home)[0]
	Inventory.add(store.storage, "raw_fish", 200)
	w.ledger_change("raw_fish", 200)
	w.time += Clock.HOUR   # (Priorities is worked out once an hour)
	var foods1: Array = AI.household_foods(w, defs, hale)
	if "catch_fish" in foods1:
		return "a store full of fish: no more fishing (%s)" % [foods1]
	if foods1.is_empty():
		return "other food is still worth gathering"
	return ""


## Thirty days of the day step on the player's world as it was after the century (63 people, spring
## into summer): the raw fish in any village's stores stays within its few days' eating, and
## next to none rots, in the stores or in a band's packs. (In the player's world 1138 rotted at
## Eastmere and 954 at Brackenford the first day after; 0.45 run over these thirty days rots 511
## and 732 at a stroke on the third.)
func the_skip_fishes_no_more_than_it_can_use() -> String:
	var w := _export(AFTER)
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	Skip.begin(w, defs)
	var ev0: int = w.events.size()
	var most := {}
	var bound := {}
	for d in 30:
		Chronicle.day(w, defs)
		for p in w.map.places:
			var n: int = Raids.members(w, String(p.id)).size()
			if n == 0:
				continue
			var fish := _held(w, p.area, "raw_fish")
			most[p.id] = maxi(int(most.get(p.id, 0)), fish)
			bound[p.id] = int(ceil(float(n) * Priorities._per_day(defs, "nutrition") * (Priorities.FRESH_DAYS + Priorities.FRESH_LAY_DAYS) / 5.0))
	var rot := 0
	var rot_by := {}
	for i in range(ev0, w.events.size()):
		var ev = w.events[i]
		if ev.kind == "rotted":
			rot_by[ev.data.item] = int(rot_by.get(ev.data.item, 0)) + int(ev.data.qty)
			if String(ev.data.item) == "raw_fish":
				rot += int(ev.data.qty)
	print("  thirty days: the most raw fish held %s (room at most %s); rotted %s" % [most, bound, rot_by])
	for pid in most:
		if int(most[pid]) > int(bound[pid]) + 60:
			return "%s holds %d fish, past what it can eat or lay by (%d)" % [pid, most[pid], bound[pid]]
	if rot > 100:   # (0.45 on the same thirty days: 511 and 732 at a stroke on the third, ~2300 in all)
		return "%d fish rotted in a month" % rot
	return _problems(w)


# --- 3. plans and thanks ---------------------------------------------------------------------------

## The day-130 export is the moment the player's century began (0.43): Wren's granary seven tiles
## west of home, its materials all brought and 49 of its 60 hours worked. Under 0.43 the day
## step never worked a plan outside the home's area (30 days in, it stood at 49 hours: the 0.45
## outskirts fix is what builds it). It is built within the first days of the skip.
func playtest_granary_is_built_in_the_skip() -> String:
	var w := _export(BEFORE)
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	if w.plans.filter(func(p): return p.type == "granary").is_empty():
		return "set-up: the granary plan stands"
	Skip.begin(w, defs)
	for d in 3:
		Chronicle.day(w, defs)
	if not w.plans.filter(func(p): return p.type == "granary").is_empty():
		return "the granary is still a plan after three days"
	var built := w.events.filter(func(ev): return ev.kind == "built" and String(ev.data.type) == "granary")
	if built.is_empty() or w.structures.filter(func(s): return s.type == "granary" and Vector2i(s.pos[0], s.pos[1]) == Vector2i(33, 133)).is_empty():
		return "the granary stands where Wren laid it"
	print("  built by %s, thanked: %s" % [w.entities[int(built[0].who[0])].name, int(built[0].data.get("thanked", 0)) > 0])
	return _problems(w)


## A plan whose materials can't be had (a hut short of thatch in winter, none in store) waits,
## and the next one at home (a well, its stone and poles in the store) is built meanwhile, its
## materials from the store.
func a_stuck_plan_waits_for_the_next() -> String:
	var w := _world()
	_to_season(w, "winter", 2, 10)
	var place := _place(w, "homestead")
	var home: Rect2i = place.area
	var mem := Raids.members(w, "homestead")
	for st in Places.stock(w, defs, home):
		if st.item == "thatch":
			return "set-up: no thatch at home"
	var hut_at := Priorities.site_for(w, defs, home, "hut")
	if Building.place(w, defs, "hut", hut_at, mem[0].id) != "":
		return "set-up: a hut planned"
	var hut: Dictionary = w.plans[-1]
	var well_at := Priorities.site_for(w, defs, home, "well")
	if Building.place(w, defs, "well", well_at, mem[0].id) != "":
		return "set-up: a well planned"
	var well: Dictionary = w.plans[-1]
	var store = Places.stores(w, defs, home)[0]
	for inp in defs.get_def("structures", "well").build.inputs:
		Inventory.add(store.storage, String(inp.item), int(inp.qty))
		w.ledger_change(String(inp.item), int(inp.qty))
	var pick = Chronicle._hut_plan(w, defs, place, mem)
	if pick == null or int(pick.id) != int(well.id):
		return "the well is worked while the hut waits for thatch (%s)" % [pick]
	Skip.begin(w, defs)
	for d in 4:
		Chronicle.day(w, defs)
	if Building.get_plan(w, int(well.id)) != null:
		var p = Building.get_plan(w, int(well.id))
		return "the well is built in a few days from the store's stone and poles (%s)" % [p]
	if Building.get_plan(w, int(hut.id)) == null:
		return "the hut still waits for spring's thatch"
	return _problems(w)


## Whoever builds for a household is thought the better of by the rest of it: a granary or a hut
## the most (BUILT_MOST), a field a little, a nest or a grave not at all. A stranger building the
## homestead's granary (Garrick) is thanked, and the event says so. (0.84: by their own share of
## the work, Kindness.built_regard; check_base084 has the shares.)
func finishing_a_building_earns_thanks() -> String:
	var w := _world()
	_to_season(w, "summer", 3, 10)
	var home := Places.area(w, "homestead")
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var stranger := _person(w, 30, "homestead", false)
	if Places.home_id(w, stranger) != "":
		return "set-up: a stranger with no home"
	var out := []
	for type in ["granary", "field", "nest"]:
		var at := Priorities.site_for(w, defs, home, type)
		if Building.place(w, defs, type, at, stranger.id) != "":
			return "set-up: a %s planned" % type
		var plan: Dictionary = w.plans[-1]
		for inp in defs.get_def("structures", type).build.inputs:
			plan.delivered[String(inp.item)] = int(inp.qty)
			w.ledger_change(String(inp.item), int(inp.qty))
		var h0 := Social.opinion(w, hale.id, stranger.id)
		var t0 := Social.opinion(w, tamsin.id, stranger.id)
		Building.add_labour(w, defs, stranger, plan, int(float(defs.get_def("structures", type).build.labour_hours) * Clock.HOUR) + 60)
		var built := w.events.filter(func(ev): return ev.kind == "built" and String(ev.data.type) == type)
		var dh := Social.opinion(w, hale.id, stranger.id) - h0
		var dt := Social.opinion(w, tamsin.id, stranger.id) - t0
		out.append("%s +%.2f" % [type, dh])
		# 0.84: by the stranger's own share (all of its labour here: the materials were put on by hand)
		var h: Array = plan.get("hands", {}).get(str(stranger.id), [0, 0])
		var want: float = Kindness.built_regard(float(h[0]), float(h[1]))
		if bool(defs.get_def("structures", type).get("makeshift", false)):
			want = 0.0   # 1.1 (camp_no_border): a nest is makeshift, like a tent or a campfire: nobody is thanked for one
		if int(h[0]) < int(float(defs.get_def("structures", type).build.labour_hours) * Clock.HOUR):
			return "the plan keeps the stranger's labour as their hand (%s)" % [h]
		if built.is_empty():
			return "the %s is built" % type
		if absf(dh - want) > 0.01 or absf(dt - want) > 0.01:
			return "the household thinks %.2f better of whoever finished the %s (Hale %.2f, Tamsin %.2f)" % [want, type, dh, dt]
		if (int(built[-1].data.get("thanked", 0)) > 0) != (want > 0.0):
			return "the %s's event says whether they were thanked: %s" % [type, built[-1].data]
	print("  finishing for the homestead: " + ", ".join(out))
	return _problems(w)


# --- 4. threat -------------------------------------------------------------------------------------

## A new homestead (three people) and every village at founding: multiplier 1; a greedy band of
## two, as before; wolf packs of one to three, unmarked.
func a_small_home_meets_trouble_as_before() -> String:
	var w := _world()
	for p in w.map.places:
		if Threat.mult(w, defs, String(p.id)) != 1.0:
			return "%s is small: %.2f" % [p.id, Threat.mult(w, defs, String(p.id))]
	if Threat.scaled(3, 1.0, 14) != 3 or Threat.scaled(3, 2.0, 5) != 5 or Threat.scaled(3, 1.4, 14) != 4:
		return "scaled: %d %d %d" % [Threat.scaled(3, 1.0, 14), Threat.scaled(3, 2.0, 5), Threat.scaled(3, 1.4, 14)]
	var n := _greedy_band(w)
	if n != 2:
		return "a greedy band of two at a new homestead (%d)" % n
	var sizes := _packs(w, 30)
	if sizes.max() > 3 or sizes.min() < 1:
		return "wolf packs of one to three (%s)" % [sizes]
	return ""


## The player's homestead of six on the eve of the century (well armed) meets the bands it always did.
func playtest_homestead_of_six_is_still_small() -> String:
	var w := _export(BEFORE)
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	var m := Threat.mult(w, defs, "homestead")
	if m > 1.15:
		return "six well-armed are about the base (%.2f)" % m
	return ""


## The player's world after the century: the homestead of sixteen meets a band of six or more, armed,
## and packs of more than three wolves, marked as such.
func a_strong_home_meets_more() -> String:
	var w := _export(AFTER)
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	var m := Threat.mult(w, defs, "homestead")
	if m < 1.5:
		return "sixteen are stronger than the base (%.2f)" % m
	var n := _greedy_band(w)
	var armed := 0
	for e in _band_people(w):
		if Inventory.count(e.inventory, "club") + Inventory.count(e.inventory, "spear") > 0:
			armed += 1
	if n < 6 or armed < n:
		return "a band of six or more, armed, against sixteen (%d, %d armed)" % [n, armed]
	var sizes := _packs(w, 30)
	if sizes.max() <= 3:
		return "bigger packs near a strong home (%s)" % [sizes]
	return ""


## Company is no safety from a pack that outnumbers it two to one.
func a_big_pack_hunts_a_pair() -> String:
	var w := _world()
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var wren := w.pc_entity()
	var spot := Vector2i(120, 200)   # (in the woods, away from any village)
	for i in 30:
		if w.map.walkable(spot) and w.map.walkable(spot + Vector2i(1, 0)) and w.map.walkable(spot + Vector2i(0, 1)) and w.map.place_at(spot).is_empty():
			break
		spot += Vector2i(3, 1)
	for pair in [[hale, spot], [tamsin, spot + Vector2i(1, 0)], [wren, spot + Vector2i(0, 1)]]:
		pair[0].pos = pair[1]
		pair[0].tier = 1
	if not Combat.safe_from_animals(w, defs, hale) or not Combat.safe_from_animals(w, defs, hale, 3):
		return "three together are safe from a small pack"
	if Combat.safe_from_animals(w, defs, hale, 8):
		return "a pack of eight hunts three"
	return ""


## The measure the player asked for: band size against household size, in three worlds.
func band_size_against_household_size() -> String:
	var rows := []
	for pair in [["founding", null], ["day 130 (the eve)", BEFORE], ["day 6132 (after)", AFTER]]:
		var w: World = _world() if pair[1] == null else _export(String(pair[1]))
		if w == null:
			continue
		var n: int = Raids.members(w, "homestead").size()
		var s := Threat.strength(w, defs, "homestead")
		var m := Threat.mult(w, defs, "homestead")
		var band := _greedy_band(w)
		var packs := _packs(w, 12)
		rows.append("%s: %d at the homestead, strength %.1f, x%.2f: a greedy band of %d; wolf packs up to %d" % [pair[0], n, s, m, band, packs.max()])
	print("  " + "\n  ".join(rows))
	return ""


func _greedy_band(w: World) -> int:
	if not Story._fire_greedy(w, defs, "homestead", "greedy", {}):
		return -1
	return _band_people(w).size()


func _band_people(w: World) -> Array:
	var out := []
	for id in w.entity_ids():
		var e = w.entities[id]
		var g = Groups.group_of(w, e) if e.kind == "person" and e.alive else null
		if g != null and g.ai.has("story"):
			out.append(e)
	return out


func _packs(w: World, tries: int) -> Array:
	var pc := w.pc_entity()
	if pc.pos == null:
		pc.pos = Places.area(w, "homestead").get_center()
	var sizes := []
	for i in tries:
		Animals.clear(w)
		var made: Array = Animals.spawn_pack(w, defs, "wolf")
		if made.is_empty():
			continue
		sizes.append(made.size())
		if made.size() > 3 and made.any(func(a): return int(a.ai.get("pack", 0)) != made.size()):
			return [-1]
		if made.size() <= 3 and made.any(func(a): return a.ai.has("pack")):
			return [-2]
	Animals.clear(w)
	return sizes if not sizes.is_empty() else [0]


# --- the player's world, played on ----------------------------------------------------------------------

## A day of the player's world played on from the export (live, the player fed; the slowest part of
## this check): seed goes to its reserve at the turn of the day, no village plans more fields
## than it would work, and no heap of food rots.
func playtest_world_plays_on() -> String:
	var w := _export(AFTER)
	if w == null:
		print("  (the player's export not found: skipped)")
		return ""
	var pc := w.pc_entity()
	var ev0: int = w.events.size()
	for h in 24:
		Sim.run(w, defs, Clock.HOUR)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
	var rot := {}
	var planned := 0
	for i in range(ev0, w.events.size()):
		var ev = w.events[i]
		if ev.kind == "rotted":
			rot[ev.data.item] = int(rot.get(ev.data.item, 0)) + int(ev.data.qty)
		if ev.kind == "planned" and String(ev.data.get("type", "")) == "field":
			planned += 1
	var out := []
	for p in w.map.places:
		var mem: Array = Priorities.members(w, String(p.id))
		if mem.is_empty():
			continue
		var fields: int = Farming.fields_in(w, defs, p.area).size()
		var plans: int = w.plans.filter(func(pl): return pl.type == "field" and Building.of_home(w, pl, p.area)).size()
		var cap: int = Priorities.fields_wanted(w, defs, mem)
		var seed := _held(w, p.area, "barley_seed")
		out.append("%s %d fields (+%d planned, works %d), barley seed %d" % [p.id, fields, plans, cap, seed])
		if fields + plans > maxi(cap, fields):
			return "%s plans past the fields it works: %s" % [p.id, out]
		if seed > Farming.seed_reserve(defs, "barley_seed", maxi(fields, cap)) + 60:
			return "%s keeps its seed to a reserve: %s" % [p.id, out]
	print("  a day on: " + "; ".join(out) + "; fields planned %d; rotted %s" % [planned, rot])
	if int(rot.get("raw_fish", 0)) > 300:
		return "fish rot by the hundred: %s" % [rot]
	return _problems(w)
