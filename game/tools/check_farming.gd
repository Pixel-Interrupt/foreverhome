extends SceneTree
## Farming (Slice 4): fields, sowing, growth, tending, harvest, frost, rot, the Do sheet's
## reasons, the AI in both tiers, the day step, saves. tests/test_farming.py runs it.
##   godot --headless --path game --script res://tools/check_farming.gd -- --fixtures /abs/fixtures/saves
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Work := preload("res://sim/systems/work.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Places := preload("res://sim/systems/places.gd")
const AI := preload("res://sim/systems/ai.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var fixtures := ""


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true   # 0.99 (nature_jitter): these count exact days
	fixtures = Args.parse().get("fixtures", "")
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	defs.config["wildlife"]["crops"]["per_day"] = 0.0   # 0.57: what the rabbits and deer take is check_herd057's; this measures the crops themselves
	var failed := 0
	var names := ["data_and_vocabulary", "dig_a_field", "sow_grows_ripens_harvests", "frost_kills_and_the_field_is_cleared",
			"untended_halves_and_slows", "ripe_crop_left_standing_rots", "adjacent_fields_pick_the_right_one",
			"reasons_and_descriptions", "porridge_at_the_fire", "ai_farms_in_the_bubble", "ai_farms_in_the_settlement_tier",
			"day_step_farms_brackenford", "crop_survives_a_save", "v9_world_loads_without_fields", "a_full_pack_harvests_onto_a_pile"]
	if Args.parse().has("only"):   # 0.70: one scenario
		names = [String(Args.parse().only)]
	for name in names:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------

func _world(p_seed := 7, with_people := false) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	return w


func _go(w: World, cmd: Dictionary) -> String:
	return Commands.apply(w, defs, cmd)


## Runs time an hour at a time, keeping the player character's needs topped up.
func _run(w: World, seconds: int) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		for id in defs.ids("needs"):
			pc.needs[id] = 100.0
		seconds -= s


## A field standing at the homestead (built outright), and its top-left.
func _field(w: World, at := Vector2i(-1, -1)) -> Dictionary:
	var pos := at if at.x >= 0 else w.map.spawn + Vector2i(0, 3)
	var why := Building.placement_problem(w, defs, "field", pos)
	assert(why == "", "no room for a field at %s: %s" % [pos, why])
	return w.add_structure(defs, "field", pos)


## The tile just right of a field.
func _beside(w: World, f: Dictionary) -> Vector2i:
	return Vector2i(f.pos[0] + 2, f.pos[1])


func _give(w: World, e, item: String, qty: int) -> void:
	Inventory.add(e.inventory, item, qty)
	w.ledger_change(item, qty)


func _count(stacks: Array, item: String) -> int:
	return Inventory.count(stacks, item)


func _events(w: World, kind: String) -> Array:
	return w.events.filter(func(ev): return ev.kind == kind)


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return Codec.to_json(d)


## Sows barley in a field by hand: the character beside it with seed, two hours' work.
func _sow(w: World, f: Dictionary) -> String:
	var pc := w.pc_entity()
	pc.pos = _beside(w, f)
	_give(w, pc, "barley_seed", 4)
	var err := _go(w, {"type": "work", "process": "sow_barley"})
	if err != "":
		return err
	_run(w, 2 * Clock.HOUR + 5 * 60)
	if Farming.crop_of(f).get("id", "") != "barley":
		return "sowing left no crop: %s" % f
	return ""


## Whole days, tending every `tend_every` days (0: never), counting from `from_day` (so
## tending days stay in step across calls). Each loop is exactly a day.
func _grow(w: World, f: Dictionary, days: int, tend_every: int, from_day := 0) -> void:
	var pc := w.pc_entity()
	for i in days:
		var d: int = from_day + i
		var used := 0
		w.weather["dry"] = 0   # 0.31: these tests are about growth and tending, not droughts (check_weather has those)
		# 0.57: tending is refused until the crop wants it (a day before neglect counts): a hand that
		# keeps up tends on the first day it may, every `tend_every` days or as soon after as it's due.
		var crop := Farming.crop_of(f)
		if tend_every > 0 and (d % tend_every == tend_every - 1 or (d > 0 and not crop.is_empty() and Farming.tending_due(w, defs, crop))) \
				and not crop.is_empty() and Farming.tending_due(w, defs, crop):
			pc.pos = _beside(w, f)
			_go(w, {"type": "work", "process": "tend_field"})
			used = Clock.HOUR + 5 * 60
			_run(w, used)
		_run(w, Clock.DAY - used)


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## A walkable tile far from both settlements (the housemates drop to the settlement tier).
func _far(w: World) -> Vector2i:
	var village := Places.area(w, "brackenford").get_center()
	for y in range(0, w.map.height, 3):
		for x in range(0, w.map.width, 3):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and (p - w.map.spawn).length() > 70.0 and (p - village).length() > 70.0:
				return p
	return w.map.spawn


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


# --- scenarios ------------------------------------------------------------------------

func data_and_vocabulary() -> String:
	for id in ["barley", "turnip"]:
		if not defs.has("crops", id):
			return "no crop %s" % id
	if not Farming.is_field(defs, {"type": "field"}):
		return "the field should declare the field station"
	if defs.get_def("processes", "sow_barley").get("plants", "") != "barley":
		return "sow_barley should plant barley"
	if Farming.process_for(defs, "tend") != "tend_field" or Farming.process_for(defs, "harvest") != "harvest":
		return "tend_field and harvest should carry crop_work"
	if not defs.has("skills", "farming"):
		return "no farming skill"
	for seed in ["barley_seed", "turnip_seed"]:
		if defs.get_def("items", seed).get("properties", {}).get("nutrition", 0.0) > 0.0:
			return "%s must not be food: an unprepared homestead can't live on its seed corn" % seed
	var w := _world(7, true)
	var store = Places.store(w, defs, _who(w, "Hale"), Places.area(w, "homestead"))
	if _count(store.storage, "barley_seed") < 4:
		return "the homestead's store should start with a bag of seed"
	if Farming.fields_in(w, defs, Places.area(w, "brackenford")).size() != 2:
		return "Brackenford should have two fields"
	if not Farming.fields_in(w, defs, Places.area(w, "homestead")).is_empty():
		return "the homestead starts with seed but no field (criterion 2 stands)"
	return _problems(w)


func dig_a_field() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var site: Vector2i = w.map.spawn + Vector2i(0, 3)
	var err := _go(w, {"type": "place_plan", "structure": "field", "x": site.x, "y": site.y})
	if err != "":
		return err
	pc.pos = site + Vector2i(2, 0)
	err = _go(w, {"type": "build"})
	if err != "":
		return "a field needs no materials: %s" % err
	_run(w, 7 * Clock.HOUR)
	if w.plans.size() != 1:
		return "eight labour hours: not done after seven"
	_run(w, Clock.HOUR + 10 * 60)
	var fields := Farming.fields_in(w, defs, Rect2i(site, Vector2i(2, 2)))
	if not w.plans.is_empty() or fields.size() != 1:
		return "the field wasn't dug after 8 labour hours"
	if float(pc.skills.get("farming", 0.0)) <= 0.0:
		return "digging a field should teach farming"
	var opts := Work.options(w, defs, pc)
	for o in opts:
		if o[0] == "sow_barley":
			return "" if o[1].begins_with("Needs 4 barley seed") else "without seed the reason should be the seed: '%s'" % o[1]
	return "sowing should be offered beside the new field: %s" % [opts]


## 0.60: under a dry sky. A rain morning waters the field (Farming: RAIN_DAYS without a hand), so
## how many tendings fall due in 20 days followed wherever world.rng's stream put the rain: 0.60's
## yield curve draws differently and moved this world's rains from days 2, 7, 10 to 2, 14, and
## one tending fell away (4 -> 3). The rain's watering is check_weather's; this counts the hand.
func sow_grows_ripens_harvests() -> String:
	var climate: Dictionary = defs.config.climate
	var wet = climate.get("weather")
	climate["weather"] = {}
	var msg := _sow_grows_ripens_harvests()
	climate["weather"] = wet
	return msg


func _sow_grows_ripens_harvests() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var f := _field(w)
	var err := _sow(w, f)
	if err != "":
		return err
	if _count(pc.inventory, "barley_seed") != 0:
		return "the seed should be used up"
	if pc.action != null:
		return "sowing is one round"
	var crop := Farming.crop_of(f)
	if crop.progress != 0.0 or crop.failed != "" or Farming.stage(defs, f) != "sprouting":
		return "a fresh crop: %s (%s)" % [crop, Farming.stage(defs, f)]
	var why := _go(w, {"type": "work", "process": "sow_barley"})
	if why != "The field already has barley growing.":
		return "sowing twice: '%s'" % why
	why = _go(w, {"type": "work", "process": "harvest"})
	if why != "Barley isn't ripe: 20 days to go.":
		return "harvesting too soon: '%s'" % why
	_grow(w, f, 10, 4)
	if Farming.crop_of(f).progress != 10.0 or Farming.crop_of(f).neglect != 0:
		return "ten tended days should be ten days of progress: %s" % Farming.crop_of(f)
	if Farming.stage(defs, f) != "growing":
		return "halfway it should look like it's growing: %s" % Farming.stage(defs, f)
	_grow(w, f, 10, 4, 10)
	if not Farming.is_ripe(defs, f.crop) or Farming.stage(defs, f) != "ripe":
		return "not ripe after 20 tended days: %s" % Farming.crop_of(f)
	# (1.2: this field's own, and below the player's harvest: a village's cabbage field across the map
	# ripened and was brought in within the same days once the draws moved, as Eastmere's sowing and
	# tending are left out below)
	var ripe: Array = _events(w, "crop_ripe").filter(func(ev): return int(ev.data.get("field", -1)) == int(f.id))
	if ripe.size() != 1:
		return "one crop_ripe event expected, got %d" % ripe.size()
	pc.pos = _beside(w, f)
	err = _go(w, {"type": "work", "process": "harvest"})
	if err != "":
		return "harvest refused: %s" % err
	_run(w, 3 * Clock.HOUR + 5 * 60)
	var grain := _count(pc.inventory, "barley")
	var seed := _count(pc.inventory, "barley_seed")
	# 60 x (0.75 + 0.025 x skill), skill ~0.7 from the sowing and tending: 46 or 47; seed 6 or 7.
	if grain < 45 or grain > 48 or seed < 6 or seed > 7:
		return "harvested %d barley and %d seed, expected ~46 and ~6" % [grain, seed]
	if f.has("crop"):
		return "the field should be bare after the harvest"
	if _events(w, "harvested").filter(func(ev): return int(ev.who[0]) == w.pc).size() != 1 or not w.events.any(func(ev): return ev.kind == "harvested"):
		return "a harvest is recorded and goes into the history"
	var made: Array = _events(w, "made").filter(func(ev): return ev.data.process == "harvest" and int(ev.who[0]) == w.pc)
	if made.size() != 1 or int(made[0].data.made.barley) != grain:
		return "the harvest should also be what was made: %s" % [made]
	# (0.70: only the player's own: Eastmere, now holding the new crops' seed, farms its fields meanwhile)
	if _events(w, "sowed").filter(func(ev): return int(ev.who[0]) == w.pc).size() != 1 or _events(w, "tended").filter(func(ev): return int(ev.who[0]) == w.pc).size() != 4:   # (0.57: tended as it falls due, every 5 days, not every 4)
		return "expected 1 sowed and 4 tended events, got %d and %d (%s)" % [_events(w, "sowed").size(), _events(w, "tended").size(), _events(w, "sowed").map(func(ev): return "%s %s at %s" % [w.entities[int(ev.who[0])].name if w.entities.has(int(ev.who[0])) else "?", ev.data.crop, ev.data.get("of", "")])]
	why = _go(w, {"type": "work", "process": "harvest"})
	if why != "Nothing is growing in the field.":
		return "harvesting a bare field: '%s'" % why
	return _problems(w)


func frost_kills_and_the_field_is_cleared() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var f := _field(w)
	var err := _sow(w, f)
	if err != "":
		return err
	_grow(w, f, 2, 0)
	var winter := 3 * int(defs.config.calendar.season_days)
	w.time = winter * Clock.DAY + 12 * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}
	_run(w, Clock.DAY)
	var crop := Farming.crop_of(f)
	if crop.get("failed", "") != "frost":
		return "a winter night should kill barley: %s" % crop
	if Farming.stage(defs, f) != "failed":
		return "a dead crop looks failed"
	var fails := _events(w, "crop_failed")
	if fails.size() != 1 or fails[0].data.why != "frost":
		return "one crop_failed (frost) event expected: %s" % [fails]
	pc.pos = _beside(w, f)
	var why := _go(w, {"type": "work", "process": "harvest"})
	if not why.begins_with("The barley was killed by frost"):
		return "harvesting a dead crop: '%s'" % why
	if not _go(w, {"type": "work", "process": "tend_field"}).contains("clear the field"):   # 0.46: clearing is its own work
		return "tending a dead crop should say to clear it"
	if _go(w, {"type": "work", "process": "clear_field"}) != "":
		return "clearing should pull up a dead crop"
	# (0.68: the round at the character's own pace: a winter night out can leave them with a chill,
	# and a chill's 0.8 capacity makes the hour's clearing 75 minutes)
	_run(w, int(ceil(Farming.labour_hours(defs, pc, "clear_field") * Clock.HOUR)) + 5 * 60)
	if f.has("crop") or _events(w, "field_cleared").size() != 1:
		return "the field should be cleared: %s" % f
	return _problems(w)


func untended_halves_and_slows() -> String:
	var tended := _world(11)
	var never := _world(11)
	var results := []
	for pair in [[tended, 4], [never, 0]]:
		var w: World = pair[0]
		var f := _field(w)
		var err := _sow(w, f)
		if err != "":
			return err
		var ripe_day := -1
		for d in 45:
			_grow(w, f, 1, pair[1], d)
			if Farming.is_ripe(defs, f.crop):
				ripe_day = d + 1
				break
		if ripe_day < 0:
			return "never ripened in 45 days (tend every %d): %s" % [pair[1], Farming.crop_of(f)]
		var pc := w.pc_entity()
		pc.skills["farming"] = 0.0  # the same hand at both harvests
		var yrs = w.entities[w.homestead].ai.get("years")   # 0.50: an ordinary year (lean and good ones move harvests)
		if yrs is Dictionary:
			yrs["z"] = [0, 0]
		pc.pos = _beside(w, f)
		err = _go(w, {"type": "work", "process": "harvest"})
		if err != "":
			return err
		_run(w, 3 * Clock.HOUR + 5 * 60)
		results.append({"day": ripe_day, "barley": _count(pc.inventory, "barley"), "seed": _count(pc.inventory, "barley_seed")})
	var a: Dictionary = results[0]
	var b: Dictionary = results[1]
	# (0.36: how much later and how much less depends on the wet days, which water a field:
	# the map gaining a well shifted the weather's draws. 0.45: rain holds off tending three
	# days, but never past twice the interval since a hand last tended it.)
	if a.day != 20 or b.day < a.day + 6:
		return "tended ripens on day 20, untended far later: %s / %s" % [a, b]
	if a.barley != 45 or a.seed != 6:
		return "a tended crop at skill 0 yields exactly 45 barley and 6 seed: %s" % a
	if b.barley < 18 or b.barley > 27 or b.seed > 4:
		return "an untended crop yields about half: %s" % b
	return ""


func ripe_crop_left_standing_rots() -> String:
	var w := _world()
	var f := _field(w)
	f["crop"] = {"id": "barley", "sown": w.time, "progress": 20.0, "tended": w.time, "neglect": 0, "failed": ""}
	_grow(w, f, 9, 0)
	if Farming.crop_of(f).get("failed", "") != "":
		return "nine days standing is fine: %s" % Farming.crop_of(f)
	_grow(w, f, 1, 0)
	var crop := Farming.crop_of(f)
	if crop.get("failed", "") != "rotted":
		return "ten days past ripe it should have rotted: %s" % crop
	var fails := _events(w, "crop_failed")
	if fails.size() != 1 or fails[0].data.why != "rotted":
		return "a crop_failed (rotted) event expected: %s" % [fails]
	w.pc_entity().pos = _beside(w, f)
	var why := _go(w, {"type": "work", "process": "harvest"})
	return "" if why.begins_with("The barley rotted in the field") else "harvesting rot: '%s'" % why


## 0.96 (playtest: the harvest was refused for a full pack): a harvest starts on a full pack, and
## what won't fit goes on a pile at the worker's feet, as quarrying and felling do.
func a_full_pack_harvests_onto_a_pile() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var f := _field(w)
	f["crop"] = {"id": "barley", "sown": w.time, "progress": 20.0, "tended": w.time, "neglect": 0, "failed": ""}
	pc.pos = _beside(w, f)
	var kg: float = float(defs.get_def("items", "stone").get("weight", 1.0))
	var n := int(floor((Inventory.carry_limit(defs, pc) - 0.5 - Inventory.weight(defs, pc.inventory)) / kg))
	Inventory.add(pc.inventory, "stone", n)
	w.ledger_change("stone", n)
	var why := _go(w, {"type": "work", "process": "harvest"})
	if why != "":
		return "a full pack should still harvest: '%s'" % why
	_run(w, 4 * Clock.HOUR)
	if not Farming.crop_of(f).is_empty():
		return "the crop should be in: %s" % Farming.crop_of(f)
	var piled := 0
	for s in w.structures:
		if Commands.is_loose(defs, s) and absi(int(s.pos[0]) - pc.pos.x) <= 1 and absi(int(s.pos[1]) - pc.pos.y) <= 1:
			piled += Inventory.count(s.storage, "barley")
	if piled <= 0:
		return "the barley that won't fit should lie on a pile beside the player"
	if Inventory.weight(defs, pc.inventory) > Inventory.carry_limit(defs, pc) + 1e-6:
		return "the pack is over its limit"
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


func adjacent_fields_pick_the_right_one() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var a := _field(w, w.map.spawn + Vector2i(0, 3))
	var b := _field(w, w.map.spawn + Vector2i(2, 3))  # touching a's right side
	a["crop"] = {"id": "barley", "sown": w.time, "progress": 20.0, "tended": w.time, "neglect": 0, "failed": ""}
	pc.pos = w.map.spawn + Vector2i(2, 2)  # touches both
	if Farming.fields_near(w, defs, pc.pos).size() != 2:
		return "the character should touch both fields"
	_give(w, pc, "barley_seed", 4)
	if _go(w, {"type": "work", "process": "harvest"}) != "":
		return "the ripe field beside them should be harvestable"
	_run(w, 3 * Clock.HOUR + 5 * 60)
	if a.has("crop") or _count(pc.inventory, "barley") == 0:
		return "the harvest should come off the ripe field"
	if _go(w, {"type": "work", "process": "sow_barley"}) != "":
		return "an empty field beside them should take the sowing"
	_run(w, 2 * Clock.HOUR + 5 * 60)
	if not (a.has("crop") or b.has("crop")):
		return "sowing should land in one of the fields"
	# 0.50.2 (playtest: "I tended the field, tended all the fields, failed ask"): tending goes to the
	# touching field that wants it most, not the first listed
	a["crop"] = {"id": "barley", "sown": w.time, "progress": 4.0, "tended": w.time, "neglect": 0, "failed": ""}
	b["crop"] = {"id": "turnip", "sown": w.time, "progress": 4.0, "tended": w.time - 9 * Clock.DAY / 2, "neglect": 0, "failed": ""}   # (0.57: due: tending is refused before)
	var d: Dictionary = defs.get_def("processes", "tend_field")
	if Farming.field_for(w, defs, pc, d) != b:
		return "tending among touching fields should go to the one longest untended"
	b.crop.tended = w.time + Clock.HOUR
	a.crop.tended = w.time - 9 * Clock.DAY / 2
	if Farming.field_for(w, defs, pc, d) != a:
		return "and to the other when that one is the more overdue"
	return _problems(w)


func reasons_and_descriptions() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var f := _field(w)
	f["crop"] = {"id": "barley", "sown": w.time, "progress": 8.0, "tended": w.time - 9 * Clock.DAY / 2, "neglect": 0, "failed": ""}   # (0.57: due, or Tend isn't offered)
	pc.pos = _beside(w, f)
	var by := {}
	for o in Work.options(w, defs, pc):
		by[o[0]] = o[1]
	if not by.has("tend_field") or not by.has("harvest") or not by.has("sow_barley") or not by.has("sow_turnip"):
		return "beside a field the sheet should offer sowing, tending and harvest: %s" % [by]
	if by.tend_field != "":
		return "tending a growing crop is always possible: '%s'" % by.tend_field
	if by.harvest != "Barley isn't ripe: 12 days to go.":
		return "the harvest's reason: '%s'" % by.harvest
	if by.sow_turnip != "The field already has barley growing.":
		return "sowing over a crop: '%s'" % by.sow_turnip
	var tend := Farming.describe(w, defs, "tend_field", pc)
	if not tend.begins_with("Barley, tended 5 days ago"):
		return "tending's description: '%s'" % tend
	f.crop.progress = 20.0
	var harvest := Farming.describe(w, defs, "harvest", pc)
	if not harvest.begins_with("Brings in about 45 barley and 6 barley seed"):
		return "the harvest's description: '%s'" % harvest
	f.erase("crop")
	var sow := Farming.describe(w, defs, "sow_barley", pc)
	if not sow.begins_with("Uses 4 barley seed. Ripe in about 20 days if tended every 5"):
		return "sowing's description: '%s'" % sow
	return ""


func porridge_at_the_fire() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var fire: Dictionary = w.structures.filter(func(s): return s.type == "campfire")[0]
	pc.pos = Vector2i(fire.pos[0] + 1, fire.pos[1])
	_give(w, pc, "barley", 4)
	var err := _go(w, {"type": "work", "process": "cook_porridge"})
	if err != "":
		return err
	_run(w, 35 * 60)
	if _count(pc.inventory, "porridge") != 2 or _count(pc.inventory, "barley") != 0:
		return "4 barley and a water should make 2 porridge: %s" % [pc.inventory]
	return _problems(w)


## Hale and Tamsin, at home with the player, sow the homestead's new field from the store's
## seed, and bring in the crop when it's ripe.
func ai_farms_in_the_bubble() -> String:
	var w := _world(7, true)
	w.checks = true
	var pc := w.pc_entity()
	var f := _field(w, Vector2i(52, 133))
	var store = Places.store(w, defs, _who(w, "Hale"), Places.area(w, "homestead"))
	var seed_before := _count(store.storage, "barley_seed")
	_run(w, 2 * Clock.DAY)
	var sowed := _events(w, "sowed")
	if sowed.is_empty() or sowed[0].who[0] == pc.id:
		return "a housemate should have sown the field in two spring days: %s" % [sowed]
	if Farming.crop_of(f).get("id", "") != "barley":
		return "the field should hold barley: %s" % f
	var seed := _count(store.storage, "barley_seed")
	for name in ["Hale", "Tamsin"]:
		seed += _count(_who(w, name).inventory, "barley_seed")
	# 0.43: with spare seed in spring the household may dig and sow a second field inside the
	# two days (more hands on a build since 0.43): every seed that left the store is in the
	# ground, four a sowing, none lost or doubled.
	var homers := [_who(w, "Hale").id, _who(w, "Tamsin").id]
	var sowings := sowed.filter(func(ev): return int(ev.who[0]) in homers and String(ev.data.get("crop", "")) == "barley").size()
	if sowings < 1 or seed != seed_before - 4 * sowings:
		return "each sowing takes four seed from the store, no more (%d -> %d over %d sowings)" % [seed_before, seed, sowings]
	f.crop.progress = 20.0
	_run(w, 2 * Clock.DAY)
	var harvested := _events(w, "harvested")
	if harvested.is_empty() or harvested[0].who[0] == pc.id:
		return "a housemate should have harvested the ripe crop: %s" % [harvested]
	if int(harvested[0].data.made.get("barley", 0)) < 40:
		return "the harvest should be a field's worth: %s" % [harvested[0].data]
	var grain := _count(store.storage, "barley")
	for name in ["Hale", "Tamsin"]:
		grain += _count(_who(w, name).inventory, "barley")
	if grain == 0:
		return "the barley should be in the store or a pack (some may have been eaten by now)"
	return _problems(w)  # (the field may already be sown again: it's spring)


## The player far away: the homestead runs an hour at a time, and still farms.
func ai_farms_in_the_settlement_tier() -> String:
	var w := _world(7, true)
	w.checks = true
	var pc := w.pc_entity()
	var f := _field(w, Vector2i(52, 133))
	pc.pos = _far(w)
	_run(w, 3 * Clock.DAY)
	for name in ["Hale", "Tamsin"]:
		if _who(w, name).tier != 2:
			return "%s should be in the settlement tier" % name
	var sowed := _events(w, "sowed")
	if sowed.is_empty() or Farming.crop_of(f).get("id", "") != "barley":
		return "the settlement tier should have sown the field: %s / %s" % [sowed, f]
	f.crop.progress = 20.0
	_run(w, 2 * Clock.DAY)
	if _events(w, "harvested").is_empty():
		return "the settlement tier should have harvested the ripe crop: %s" % f
	var store = Places.store(w, defs, _who(w, "Hale"), Places.area(w, "homestead"))
	# 0.35: with hunger from 70 a household eats bigger meals less often, and may eat some of
	# the barley within the two days: what reached the store is what's there plus what they
	# have eaten out of it since.
	var eaten := 0
	for ev in _events(w, "satisfied"):
		eaten += int(ev.data.get("from_store", {}).get("barley", 0))
	# 0.87: and what was cooked from it since (a meal of porridge, 4 barley a round: the household
	# cooks the day's meal from what is in store, as it should), and what is in hand on its way
	# to the pot: barley that reached home either way
	var harvested_at := int(_events(w, "harvested")[0].t)
	var cooked := 0
	for ev in _events(w, "made"):
		if int(ev.t) < harvested_at or not defs.has("processes", String(ev.data.get("process", ""))):
			continue
		for inp in defs.get_def("processes", String(ev.data.process)).inputs:
			if String(inp.item) == "barley":
				cooked += int(inp.qty)
	var in_hand := 0
	for name in ["Hale", "Tamsin"]:
		in_hand += _count(_who(w, name).inventory, "barley")
	if _count(store.storage, "barley") + eaten + cooked + in_hand < 40:
		return "the harvest should be put away in the store: %s (eaten from it %d, cooked %d, in hand %d)" % [store.storage, eaten, cooked, in_hand]
	return _problems(w)


## The day step (a skip): Brackenford sows its two fields from Orrin's seed, tends them,
## harvests into the store, and sows again in summer.
func day_step_farms_brackenford() -> String:
	var w := _world(7, true)
	w.skipping = true  # everyone lives in the day step, the player character too (as in a skip)
	var village := Places.area(w, "brackenford")
	var ids := [_who(w, "Orrin").id, _who(w, "Bree").id]
	for id in ids:   # (0.85: a hungry leaver settles in another village and their partner may follow: they stay for this)
		w.entities[id].ai["moved_at"] = w.time + 60 * Clock.DAY
	Chronicle.run_days(w, defs, 2)
	var sowed := _events(w, "sowed").filter(func(ev): return ev.who[0] in ids)
	if sowed.size() != 2:
		return "both village fields should be sown in the first days: %s" % [sowed]
	Chronicle.run_days(w, defs, 23)
	var tended := _events(w, "tended").filter(func(ev): return ev.who[0] in ids)
	if tended.size() < 4:
		return "the crops should be tended through the season: %d" % tended.size()
	var harvested := _events(w, "harvested").filter(func(ev): return ev.who[0] in ids)
	if harvested.size() != 2:
		return "both fields should be harvested after 20 days: %s" % [harvested]
	var grown := {}   # 0.70: villagers rotate, so the crop is whatever they chose (barley, oats, rye...)
	for ev in harvested:
		for item in ev.data.made:
			if not String(item).ends_with("_seed"):
				grown[item] = true
	var held := 0   # (0.54.2: in whichever store at home had room for it)
	for st in Places.stores(w, defs, village):
		for item in grown:
			held += _count(st.storage, item)
	if held < 60:
		return "the village stores should hold the harvest %s: %d" % [grown.keys(), held]
	for f in Farming.fields_in(w, defs, village):
		if Farming.crop_of(f).is_empty():
			return "after the harvest, something goes in for the summer: %s" % f
	return _problems(w)


func crop_survives_a_save() -> String:
	var dir := ProjectSettings.globalize_path("user://check_farming_tmp")
	var s := Store.new(dir)
	s.wipe()
	var w := _world()
	var f := _field(w)
	f["crop"] = {"id": "barley", "sown": w.time, "progress": 2.5, "tended": w.time - Clock.DAY, "neglect": 1, "failed": ""}
	var g := _field(w, w.map.spawn + Vector2i(4, 3))
	g["crop"] = {"id": "turnip", "sown": w.time, "progress": 3.0, "tended": w.time, "neglect": 0, "failed": "frost"}
	s.save(w, defs, "t")
	var w2: World = s.load_world(defs).world
	if w2 == null:
		return "the save didn't load"
	var f2 = Farming.field_by_id(w2, f.id)
	if f2 == null or not f2.has("crop") or f2.crop.progress != 2.5 or not f2.crop.progress is float or not f2.crop.neglect is int or f2.crop.neglect != 1:
		return "the crop should come back as saved: %s" % [f2]
	var g2 = Farming.field_by_id(w2, g.id)
	if g2 == null or g2.crop.failed != "frost" or g2.crop.progress != 3.0:
		return "a dead crop should come back as saved: %s" % [g2]
	if _form(w) != _form(w2):
		return "the save form should round-trip"
	for x in [w, w2]:
		_run(x, 3 * Clock.DAY)
	s.wipe()
	if _form(w) != _form(w2):
		return "growth went differently after a reload"
	return "" if w2.pc_entity().alive and Farming.crop_of(f2).progress == 5.5 else "three tended days should add 3: %s" % Farming.crop_of(f2)


func v9_world_loads_without_fields() -> String:
	if fixtures == "":
		return "--fixtures not given"
	var r := Store.read_world_file(fixtures.path_join("v9_combat.json"), defs)
	if r.world == null:
		return r.error
	var w: World = r.world
	# 0.21: a world from before farming gains what the map gives its places, once: the
	# village's fields (the homestead has none on the map), and seed in the seeded stores.
	var home := Places.area(w, "homestead")
	var village := Places.area(w, "brackenford")
	var at_village := 0
	for st in w.structures:
		if Farming.is_field(defs, st):
			var p := Vector2i(st.pos[0], st.pos[1])
			if home.has_point(p):
				return "the homestead is given no field: that's the player's to dig"
			if village.has_point(p):
				at_village += 1
			if st.has("crop"):
				return "a gained field has nothing growing yet"
	if at_village != 2:
		return "Brackenford should gain its two fields, has %d" % at_village
	var came := w.events.filter(func(ev): return ev.kind == "farming_came")
	if came.size() != 1:
		return "the gain should be told once"
	for at in [Vector2i(46, 124), Vector2i(197, 116)]:
		var store = w.structure_at(at)
		if store == null or Inventory.count(store.storage, "barley_seed") != 8 or Inventory.count(store.storage, "turnip_seed") != 4 or not bool(store.get("seeded", false)):
			return "the store at %s should have its seed" % at
	# Saved and loaded again: nothing more, even with the seed sown and gone.
	var hut = w.structure_at(Vector2i(46, 124))
	w.ledger_change("barley_seed", -Inventory.take(hut.storage, "barley_seed", 99).qty)
	var r2 := Codec.from_dict(Codec.to_dict(w, defs, "t"), defs)
	if r2.world == null:
		return str(r2.error)
	var w2: World = r2.world
	if Inventory.count(w2.structure_at(Vector2i(46, 124)).storage, "barley_seed") != 0 or w2.events.filter(func(ev): return ev.kind == "farming_came").size() != 1:
		return "seed is given once: a store that has used it isn't filled again"
	if w2.structures.filter(func(st): return Farming.is_field(defs, st) and village.has_point(Vector2i(st.pos[0], st.pos[1]))).size() != 2:
		return "the fields are gained once"
	Sim.run(w, defs, Clock.HOUR)
	w.time = (Clock.day(w.time) + 1) * Clock.DAY - 60  # over a day change: Farming.day with nothing to grow
	Sim.run(w, defs, 2 * 60)
	return _problems(w)
