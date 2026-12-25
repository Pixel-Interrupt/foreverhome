extends SceneTree
## 0.57: fields, plantings, bridges and paths (the player's playtest notes on 0.56: "Farming &
## Planting", "Bridges, Paths & Building Placement"). tests/test_land057.py runs it.
##   godot --headless --path game --script res://tools/check_land057.gd [-- --only a,b] [--playtest /abs/world.json]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")
const Commands := preload("res://sim/core/commands.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Building := preload("res://sim/systems/building.gd")
const Work := preload("res://sim/systems/work.gd")
const Weather := preload("res://sim/systems/weather.gd")
const Farming := preload("res://sim/systems/farming.gd")
const Saplings := preload("res://sim/systems/saplings.gd")
const Paths := preload("res://sim/systems/paths.gd")
const Bridges := preload("res://sim/systems/bridges.gd")
const Upgrades := preload("res://sim/systems/upgrades.gd")
const Pathing := preload("res://sim/systems/pathing.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	preload("res://sim/core/nature.gd").even = true   # 0.99 (nature_jitter): these count exact tending days
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	var only := String(args.get("only", ""))
	var failed := 0
	for name in ["sowing_from_a_field_sows_that_field", "tending_a_field_only_when_it_wants_it",
			"tending_a_planting_only_when_it_wants_it", "a_round_of_tending_goes_on_then_stops",
			"how_often_a_planting_wants_a_hand", "rain_tends_plantings_as_it_tends_crops",
			"cuttings_take_the_berries", "the_rounds_left_are_the_rounds_there_are",
			"a_field_wants_cleared_ground", "villagers_site_fields_on_cleared_ground", "grubbing_out_a_bush",
			"a_timber_bridge_is_raised_to_stone", "bridges_reach_over_the_reeds",
			"no_path_over_the_trees", "paving_through_woods_clears_the_way", "paving_without_an_axe_stops",
			"villagers_lay_no_path_over_trees", "old_paths_over_trees_are_cleared", "playtest_world"]:
		if only != "" and not name in only.split(","):
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7, season := 0, day_in := 2, hour := 10) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", true)
	w._defs = defs
	w.checks = true
	w.time = (season * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0, "sky": "fair", "dry": 0}
	for id in w.entity_ids():   # (nobody calls on the player, offers or asks while a scenario runs)
		w.entities[id].ai["offered_at"] = w.time
	return w


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _give(w: World, stacks: Array, item: String, n: int) -> void:
	Inventory.add(stacks, item, n)
	w.ledger_change(item, n)


func _feed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0
	e.health = 100.0


## Runs the player's command to its end (fed), as check_saplings054's _do.
func _do(w: World, cmd: Dictionary, most := 40) -> String:
	var pc = w.pc_entity()
	var err := Commands.apply(w, defs, cmd)
	if err != "":
		return err
	for i in most:
		_feed(pc)
		Sim.run(w, defs, 600)
		if pc.action == null:
			break
	return ""


## A tile where every tile of `size` x `size` from it (and a ring of `margin` round) is `terrain`,
## nothing built, nearest `near`, outside every place.
func _open(w: World, terrain: String, near: Vector2i, size := 1, margin := 1) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(maxi(2, near.y - 120), mini(w.map.height - 2 - size, near.y + 120)):
		for x in range(maxi(2, near.x - 120), mini(w.map.width - 2 - size, near.x + 120)):
			var d: int = absi(x - near.x) + absi(y - near.y)
			if d >= best_d:
				continue
			var all := true
			for dy in range(-margin, size + margin):
				for dx in range(-margin, size + margin):
					var q := Vector2i(x + dx, y + dy)
					if w.map.terrain_at(q) != terrain or w.structure_at(q) != null or not w.map.place_at(q).is_empty():
						all = false
						break
				if not all:
					break
			if all:
				best = Vector2i(x, y)
				best_d = d
	return best


func _field(w: World, at: Vector2i) -> Dictionary:
	return w.add_structure(defs, "field", at, 0.0)


func _sow_pid() -> String:
	return String(Farming.sow_processes(defs)[0])


func _crop(w: World, f: Dictionary, tended_ago_days: float) -> void:
	var pid := _sow_pid()
	f["crop"] = {"id": String(defs.get_def("processes", pid).plants), "sown": w.time - int(tended_ago_days * Clock.DAY), "progress": 2.0,
			"tended": w.time - int(tended_ago_days * Clock.DAY), "neglect": 0, "failed": ""}


func _planting(w: World, type: String, at: Vector2i, tended_ago_days: float, age_days := 10.0) -> Dictionary:
	var s := w.add_structure(defs, type, at, 0.0)
	s["planted"] = w.time - int(age_days * Clock.DAY)
	s["by"] = w.pc
	s["tended"] = w.time - int(tended_ago_days * Clock.DAY)
	return s


func _home(w: World) -> Vector2i:
	return Places.home_area(w, w.pc_entity()).get_center()


# --- fields underfoot (playtest: "I was standing on top of a field and it sowed the adjacent field") ---

func sowing_from_a_field_sows_that_field() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "grass", _home(w), 4, 1)
	if at.x < 0:
		return "no open ground for two fields"
	var a := _field(w, at)                       # first in the world's order
	var b := _field(w, at + Vector2i(2, 0))      # beside it: stand on this one
	var pid := _sow_pid()
	for inp in defs.get_def("processes", pid).inputs:
		_give(w, pc.inventory, String(inp.item), int(inp.qty) * 2)
	pc.pos = at + Vector2i(2, 1)
	if Farming.field_for(w, defs, pc, defs.get_def("processes", pid)) != b:
		return "standing on field %d, sowing would go to field %d" % [int(b.id), int(Farming.field_for(w, defs, pc, defs.get_def("processes", pid)).id)]
	var err := _do(w, {"type": "work", "process": pid, "repeat": false})
	if err != "":
		return "sowing: " + err
	if Farming.crop_of(b).is_empty() or not Farming.crop_of(a).is_empty():
		return "sowed %s, not the field underfoot" % ("the field beside" if not Farming.crop_of(a).is_empty() else "nothing")
	# Underfoot sown already: the next sowing goes beside, and the Do line says which.
	if Farming.field_for(w, defs, pc, defs.get_def("processes", pid)) != a:
		return "with the field underfoot sown, the next sowing doesn't go to the one beside"
	var words: String = Farming.which_words(w, defs, pc, a)
	if not "west" in words or not "not the one you stand on" in words:
		return "the Do line doesn't say which field: '%s'" % words
	return _problems(w)


# --- tending only when it's wanted ----------------------------------------------------------

func tending_a_field_only_when_it_wants_it() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "grass", _home(w), 2, 1)
	var f := _field(w, at)
	_crop(w, f, 0.0)   # tended just now
	pc.pos = at + Vector2i(-1, 0)
	if Work.placed(w, defs, pc, "tend_field"):
		return "Do offers Tend the field on a crop just tended"
	if Work.check(w, defs, pc, "tend_field").why == "":
		return "a crop just tended can be tended again"
	if not "No need" in Work.check(w, defs, pc, "tend_field").why:
		return "the why doesn't say: %s" % Work.check(w, defs, pc, "tend_field").why
	var every := float(defs.get_def("crops", String(f.crop.id)).needs_tending_every_days)
	f.crop.tended = w.time - int((every - 0.5) * Clock.DAY)   # due within the day
	if not Work.placed(w, defs, pc, "tend_field") or Work.check(w, defs, pc, "tend_field").why != "":
		return "a crop that wants tending isn't offered: %s" % Work.check(w, defs, pc, "tend_field").why
	return _problems(w)


func tending_a_planting_only_when_it_wants_it() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "grass", _home(w), 1, 1)
	var s := _planting(w, "young_tree", at, 0.0, 0.0)
	pc.pos = at + Vector2i(1, 0)
	if Work.placed(w, defs, pc, "tend_planting"):
		return "Do offers Tend the young planting on one just planted"
	var why: String = Work.check(w, defs, pc, "tend_planting").why
	if not "No need yet" in why:
		return "the why: %s" % why
	s["tended"] = w.time - 5 * Clock.DAY   # past its time
	if not Work.placed(w, defs, pc, "tend_planting") or Work.check(w, defs, pc, "tend_planting").why != "":
		return "an overdue planting isn't offered: %s" % Work.check(w, defs, pc, "tend_planting").why
	s["planted"] = w.time - 70 * Clock.DAY   # past needing a hand altogether
	if Work.placed(w, defs, pc, "tend_planting"):
		return "Do offers tending on a planting past its first 60 days"
	return _problems(w)


## Playtest: "Once a planting no longer needs tending, the action shouldn't keep repeating endlessly":
## a tending (repeat, as the Do sheet starts it) tends each planting beside that wants it and stops.
func a_round_of_tending_goes_on_then_stops() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "grass", _home(w), 3, 1)
	var a := _planting(w, "young_bush", at, 4.5)
	var b := _planting(w, "young_bush", at + Vector2i(2, 0), 6.0)
	var c := _planting(w, "young_bush", at + Vector2i(2, 2), 0.0)   # beside, just tended: left alone
	pc.pos = at + Vector2i(1, 1)
	var c_was := int(c.tended)
	var before := w.events.size()
	var err := Commands.apply(w, defs, {"type": "work", "process": "tend_planting", "repeat": true})
	if err != "":
		return err
	var ticks := 0
	while pc.action != null and ticks < 20:
		_feed(pc)
		Sim.run(w, defs, 600)
		ticks += 1
	if pc.action != null:
		return "still tending after %d ten-minute steps (it repeats on)" % ticks
	var tended := 0
	var stopped := false
	for i in range(before, w.events.size()):
		var ev: Dictionary = w.events[i]
		if ev.kind == "tended_planting":
			tended += 1
		if ev.kind == "work_stopped":
			stopped = true
	if tended != 2:
		return "tended %d times (want 2: the two that wanted it)" % tended
	if stopped:
		return "it ended as stopped, not done"
	if int(c.tended) != c_was:
		return "the one just tended was tended again"
	if Saplings.tending_due(w, defs, a) or Saplings.tending_due(w, defs, b):
		return "one still wants tending"
	return _problems(w)


## Playtest: "Planting a sapling says 'tend every day', but after tending it says 'every 5 days'."
## One interval, from the data, in every word; "due" is when it would suffer; the toast's days are
## when it is due again, drought or not.
func how_often_a_planting_wants_a_hand() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "grass", _home(w), 1, 1)
	var s := _planting(w, "young_tree", at, 0.0, 0.0)
	var t: Dictionary = defs.get_def("structures", "young_tree").grows.tending
	var ow := Saplings.often_words(w, defs, "young_tree")
	if not ("every %d days" % int(t.every_days)) in ow:
		return "the interval words: %s" % ow
	# 1.0.1 (playtest: "Holy shit that's a long notification"): the planting toast, in the designer's words
	var pw := Saplings.planted_words(w, defs, "young_tree")
	if pw != "Planted, will be a forest in about 2 years. Tend every %d days (or more often during droughts) or it may wither." % int(t.every_days):
		return "the planting toast: %s" % pw
	var bw := Saplings.planted_words(w, defs, "young_bush")
	if not bw.begins_with("Planted, will be a berry thicket in about a year. Tend every "):
		return "the bush's toast: %s" % bw
	var tw := Saplings.tending_words(w, defs, s)
	if not ("due again in %d days" % int(t.every_days)) in tw:
		return "just planted: %s" % tw
	s["tended"] = w.time - int((float(t.every_days) - 0.5) * Clock.DAY)
	tw = Saplings.tending_words(w, defs, s)
	if not "wants a hand now" in tw:
		return "due within the day: %s" % tw
	pc.pos = at + Vector2i(1, 0)
	w.weather["dry"] = 99   # a summer drought: due every drought_tend_days
	w.time = (1 * int(defs.config.calendar.season_days) + 5) * Clock.DAY + 10 * Clock.HOUR   # summer
	s["planted"] = w.time - 5 * Clock.DAY
	s["tended"] = w.time - 3 * Clock.DAY
	if not Weather.drought(w, defs):
		return "(no drought could be set up)"
	var before := w.events.size()
	Saplings.tend(w, defs, pc)
	var days := -1
	for i in range(before, w.events.size()):
		if w.events[i].kind == "tended_planting":
			days = int(w.events[i].data.days)
	var dr := int(defs.config.climate.weather.drought_tend_days)
	if days != dr:
		return "tended in a drought, the toast says due again in %d days (want %d)" % [days, dr]
	return _problems(w)


## Playtest: "Make sure rain tends saplings and young berry bushes the same way it tends crops. I think
## it does, but I'm not sure." It does: a wet day waters both for Farming.RAIN_DAYS, never past
## RAIN_MOST x the interval from a hand's tending. Not a bug: held here.
func rain_tends_plantings_as_it_tends_crops() -> String:
	var w := _world()
	var at := _open(w, "grass", _home(w), 4, 1)
	var f := _field(w, at)
	_crop(w, f, 0.0)
	f.crop.progress = 0.0
	var s := _planting(w, "young_bush", at + Vector2i(3, 0), 0.0, 1.0)
	var every := float(defs.get_def("crops", String(f.crop.id)).needs_tending_every_days)
	var p_every := float(defs.get_def("structures", "young_bush").grows.tending.every_days)
	if every != p_every:
		return "(the crop and the bush want tending at different intervals: %s, %s)" % [every, p_every]
	var crop_late := -1
	var bush_late := -1
	for day in 14:
		w.time += Clock.DAY
		Weather.update(w, defs)
		w.weather["sky"] = "rain"
		w.weather["dry"] = 0
		Farming.day(w, defs)
		Saplings.day(w, defs)
		if crop_late < 0 and int(f.crop.get("neglect", 0)) > 0:
			crop_late = day + 1
		if bush_late < 0 and int(s.get("neglect", 0)) > 0:
			bush_late = day + 1
		if not w.structures.has(s):
			return "the bush withered on day %d of rain" % (day + 1)
	if crop_late < 0 or bush_late < 0:
		return "a fortnight of rain and no hand: neglect never counted (crop %d, bush %d)" % [crop_late, bush_late]
	if crop_late != bush_late:
		return "the rain spared the crop %d days and the bush %d" % [crop_late, bush_late]
	if crop_late <= int(every) + 1:
		return "the rain didn't spare them past their interval (neglect from day %d)" % crop_late
	if not Farming.watered_by_rain(w, defs, f.crop) and not s.has("watered"):
		return "the rain's mark is missing"
	return ""


# --- cuttings -------------------------------------------------------------------------------

## A walkable tile with the most berry thicket about it (5 or more), nearest home.
func _thicket_spot(w: World) -> Vector2i:
	var near := _home(w)
	var best := Vector2i(-1, -1)
	var best_k := -1
	for y in range(maxi(2, near.y - 120), mini(w.map.height - 2, near.y + 120)):
		for x in range(maxi(2, near.x - 120), mini(w.map.width - 2, near.x + 120)):
			var p := Vector2i(x, y)
			if not w.map.walkable(p) or w.structure_at(p) != null or not w.map.place_at(p).is_empty():
				continue
			var n := 0
			for off in Work.AROUND:
				if w.map.has_tag(p + off, "berries") and w.structure_at(p + off) == null:
					n += 1
			if n < 5:
				continue
			var k: int = n * 1000 - absi(x - near.x) - absi(y - near.y)
			if k > best_k:
				best_k = k
				best = p
	return best


## Playtest: "Taking berry cuttings should remove the berries."
func cuttings_take_the_berries() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _thicket_spot(w)
	if at.x < 0:
		return "no thicket"
	pc.pos = at
	var c := Work.check(w, defs, pc, "take_cuttings")
	if c.why != "":
		return "can't take cuttings: %s" % c.why
	var src: Vector2i = c.source
	var err := _do(w, {"type": "work", "process": "take_cuttings", "repeat": false})
	if err != "":
		return err
	if not Work.depleted(w, src, "take_cuttings"):
		return "the bush isn't resting from cuttings"
	if not Work.depleted(w, src, "forage_berries"):
		return "the bush cut for canes still has its berries"
	if Work.source_ok(w, defs.get_def("processes", "forage_berries").requires, src, "forage_berries"):
		return "berries could still be picked there"
	return _problems(w)


## Playtest: "Berry cuttings said '5 remaining', then the bush was picked bare after one." The count
## (the Do sheet's, Work.source_ok tile by tile) is the rounds Work.check will give, picked-bare
## bushes and all.
func the_rounds_left_are_the_rounds_there_are() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _thicket_spot(w)
	if at.x < 0:
		return "no thicket"
	pc.pos = at
	var req: Dictionary = defs.get_def("processes", "take_cuttings").requires
	var bare := 0
	for i in Work.AROUND.size():
		if i % 2 == 1:   # some bushes about picked for their berries
			var p: Vector2i = at + Work.AROUND[i]
			if not w.depleted.has("forage_berries"):
				w.depleted["forage_berries"] = {}
			w.depleted["forage_berries"][p] = w.time + 10 * Clock.DAY
			bare += 1
	var said := 0
	for off in Work.AROUND:
		if Work.source_ok(w, req, at + off, "take_cuttings"):
			said += 1
	var naive := 0
	for off in Work.AROUND:
		if w.map.has_tag(at + off, "berries") and not Work.depleted(w, at + off, "take_cuttings"):
			naive += 1
	var done := 0
	for i in 12:
		if Work.check(w, defs, pc, "take_cuttings").why != "":
			break
		var err := _do(w, {"type": "work", "process": "take_cuttings", "repeat": false})
		if err != "":
			return err
		var got := Inventory.count(pc.inventory, "berry_cutting")   # (out of the pack, through the ledger: room for the next)
		Inventory.take(pc.inventory, "berry_cutting", got)
		w.ledger_change("berry_cutting", -got)
		done += 1
	if said != done:
		return "the count said %d, the bushes gave %d rounds" % [said, done]
	if naive == done:
		return "(the scene doesn't tell the old count from the new: %d)" % naive
	return ""


# --- fields on cleared ground ---------------------------------------------------------------

func a_field_wants_cleared_ground() -> String:
	var w := _world()
	var trees := _open(w, "forest", _home(w), 2, 0)
	var bush := _open(w, "berry_thicket", _home(w), 2, 0)
	var grass := _open(w, "grass", _home(w), 2, 0)
	var why := Building.placement_problem(w, defs, "field", trees)
	if not "Trees stand here" in why:
		return "a field in the woods: '%s'" % why
	if not "grub them out" in Building.placement_problem(w, defs, "field", bush):
		return "a field on a thicket: '%s'" % Building.placement_problem(w, defs, "field", bush)
	if not w.depleted.has("fell_timber"):
		w.depleted["fell_timber"] = {}
	for dy in 2:
		for dx in 2:
			w.depleted["fell_timber"][trees + Vector2i(dx, dy)] = w.time + 90 * Clock.DAY
	if not "Stumps here" in Building.placement_problem(w, defs, "field", trees):
		return "a field on stumps: '%s'" % Building.placement_problem(w, defs, "field", trees)
	for dy in 2:
		for dx in 2:
			Work.work_out(w, defs, trees + Vector2i(dx, dy), "grass")
	if Building.placement_problem(w, defs, "field", trees) != "":
		return "a field on grubbed ground: '%s'" % Building.placement_problem(w, defs, "field", trees)
	if Building.placement_problem(w, defs, "field", grass) != "":
		return "a field on grass: '%s'" % Building.placement_problem(w, defs, "field", grass)
	if Building.placement_problem(w, defs, "hut", bush) != "":   # (only a field asks it)
		return "a hut on a thicket refused: %s" % Building.placement_problem(w, defs, "hut", bush)
	return ""


## PC parity: a household laying out a field goes by the same rule (Priorities.site_for's fast
## reckoning agrees with placement_problem), here with home's open ground all woods but a corner.
func villagers_site_fields_on_cleared_ground() -> String:
	var w := _world()
	var home := Places.home_area(w, w.pc_entity())
	var planted := 0
	for y in range(home.position.y, home.end.y):
		for x in range(home.position.x, home.end.x):
			var p := Vector2i(x, y)
			if w.map.terrain_at(p) in ["grass", "meadow"] and w.structure_at(p) == null and (x + y) % 5 != 0:
				w.map.set_terrain(p, "forest")
				planted += 1
	var at := Priorities.site_for(w, defs, home, "field")
	if at.x >= 0:
		for dy in 2:
			for dx in 2:
				if w.map.has_tag(at + Vector2i(dx, dy), "forest"):
					return "a field sited on woods at %s" % [at]
		if Building.placement_problem(w, defs, "field", at) != "":
			return "the site %s is refused: %s" % [at, Building.placement_problem(w, defs, "field", at)]
	var slow := Priorities._site_for_slow(w, defs, home, "field")
	if slow != at:
		return "the quick site %s and the slow %s differ" % [at, slow]
	return ""


func grubbing_out_a_bush() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _thicket_spot(w)
	pc.pos = at
	if not Work.placed(w, defs, pc, "grub_bushes"):
		return "Do doesn't offer grubbing out the bush"
	var fw := Inventory.count(pc.inventory, "firewood")
	var src = Work.check(w, defs, pc, "grub_bushes").source
	var err := _do(w, {"type": "work", "process": "grub_bushes", "repeat": false})
	if err != "":
		return err
	if w.map.terrain_at(src) != "grass":
		return "the bush is %s, not grass" % w.map.terrain_at(src)
	if Inventory.count(pc.inventory, "firewood") <= fw:
		return "no roots for the fire"
	return _problems(w)


# --- bridges --------------------------------------------------------------------------------

## A straight run of stream from bank to bank, `n` tiles or fewer, with reeds at one end at least
## when `reeds`: [first tile, axis] (the open water's), or [].
func _crossing(w: World, most: int, reeds: bool) -> Array:
	var m = w.map
	for y in range(4, m.height - 4):
		for x in range(4, m.width - 4):
			var p := Vector2i(x, y)
			if m.terrain_at(p) != "stream" or not m.place_at(p).is_empty():
				continue
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				if m.terrain_at(p - d) == "stream":
					continue
				var q := p
				var n := 0
				while m.terrain_at(q) == "stream" and n <= most:
					q += d
					n += 1
				if n > most or not m.walkable(q) or not m.walkable(p - d):
					continue
				var lo_reeds: bool = Bridges.shallow(w, p - d)
				var hi_reeds: bool = Bridges.shallow(w, q)
				if reeds != (lo_reeds or hi_reeds):
					continue
				if reeds and (Bridges.shallow(w, p - d * 2) or Bridges.shallow(w, q + d)):
					continue   # (a single reed tile each side keeps the reckoning simple)
				return [p, d, n, lo_reeds, hi_reeds]
	return []


func _build_all(w: World, e, span_first := -1) -> void:
	for pl in w.plans.duplicate():
		if span_first >= 0 and int(pl.get("span", -1)) != span_first and not pl.has("on"):
			continue
		for item in Building.missing(defs, pl):
			pl.delivered[item] = int(pl.delivered.get(item, 0)) + int(Building.missing(defs, pl)[item])
			w.ledger_change(String(item), int(pl.delivered[item]))
		Building.add_labour(w, defs, e, pl, int(Building.labour_of(defs, pl) * Clock.HOUR / maxf(0.05, preload("res://sim/systems/needs.gd").work_capacity(defs, e))) + 60)


## Playtest: "There's no button to upgrade a timber bridge to a stone bridge."
func a_timber_bridge_is_raised_to_stone() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var cr := _crossing(w, int(Bridges.spec(defs, "timber_bridge").max_span), false)
	if cr.is_empty():
		return "no stream to bridge"
	pc.ai["plans"] = ["timber_bridge", "stone_bridge"]
	pc.skills["construction"] = 20.0
	var err := Bridges.place(w, defs, "timber_bridge", cr[0], pc.id, cr[0] - cr[1])
	if err != "":
		return "laying the bridge: " + err
	_build_all(w, pc)
	var bridges: Array = w.structures.filter(func(s): return String(s.type) == "timber_bridge")
	if bridges.size() != int(cr[2]):
		return "%d sections stood, want %d" % [bridges.size(), int(cr[2])]
	var s: Dictionary = bridges[0]
	if Upgrades.target(defs, "timber_bridge") != "stone_bridge":
		return "a timber bridge raises to nothing"
	var why := Upgrades.refusal(w, defs, pc, s)
	if why != "":
		return "refused: " + why
	err = Upgrades.place(w, defs, pc, s)
	if err != "":
		return err
	var ups: Array = w.plans.filter(func(pl): return pl.has("on") and String(pl.get("from", "")) == "timber_bridge")
	if ups.size() != bridges.size():
		return "%d sections laid for raising, want the whole span (%d)" % [ups.size(), bridges.size()]
	for b in bridges:   # still walked on while it's raised
		if not w.map.walkable(Vector2i(int(b.pos[0]), int(b.pos[1]))):
			return "a section being raised can't be walked on"
	var before := w.events.size()
	_build_all(w, pc)
	var told := 0
	for i in range(before, w.events.size()):
		if w.events[i].kind == "built" and not w.events[i].data.has("more"):
			told += 1
	for b in bridges:
		var p := Vector2i(int(b.pos[0]), int(b.pos[1]))
		if String(b.type) != "stone_bridge":
			return "a section is still %s" % b.type
		if absf(w.map.move_cost(p) - float(Bridges.spec(defs, "stone_bridge").move_cost)) > 1e-6:
			return "a stone section costs %s underfoot" % w.map.move_cost(p)
	if told != 1:
		return "the span was told of %d times (want once)" % told
	var g := Pathing.build(w.map)
	for b in bridges:
		var p := Vector2i(int(b.pos[0]), int(b.pos[1]))
		if g.is_point_solid(p) or absf(g.get_point_weight_scale(p) - w.map.move_cost(p)) > 1e-6:
			return "the route grid at %s doesn't have the stone" % [p]
	return _problems(w)


## Playtest: "make the walkable 'edge' water tiles bridgeable, so a bridge doesn't look like it
## starts offshore. I should be able to build bridges on thatch and lily pads".
func bridges_reach_over_the_reeds() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var cr := _crossing(w, int(Bridges.spec(defs, "timber_bridge").max_span) - 2, true)
	if cr.is_empty():
		return "no stream with reeds at its edge on this map"
	var p: Vector2i = cr[0]
	var d: Vector2i = cr[1]
	var n: int = cr[2]
	var sp := Bridges.span(w, defs, "timber_bridge", p)
	if sp.has("why"):
		return "tapping the water: " + String(sp.why)
	var want := n + (1 if cr[3] else 0) + (1 if cr[4] else 0)
	if sp.tiles.size() != want:
		return "the span over the water is %d tiles, want %d (the reeds at its ends too)" % [sp.tiles.size(), want]
	var reed: Vector2i = p - d if cr[3] else p + d * n
	var sp2 := Bridges.span(w, defs, "timber_bridge", reed)
	if sp2.has("why") or sp2.tiles.size() != want:
		return "tapping the reeds: %s" % [sp2]
	if not Bridges.span(w, defs, "timber_bridge", reed + (d if reed == p - d else -d) * 0).has("tiles"):
		return "(the reed tile itself)"
	pc.ai["plans"] = ["timber_bridge"]
	pc.skills["construction"] = 20.0
	var err := Bridges.place(w, defs, "timber_bridge", reed, pc.id, reed)
	if err != "":
		return "laying it from the reeds: " + err
	_build_all(w, pc)
	if not w.bridge_at(reed):
		return "no section over the reeds"
	var deck := float(Bridges.spec(defs, "timber_bridge").move_cost)
	if absf(w.map.move_cost(reed) - minf(deck, Paths.ground_cost(w, reed))) > 1e-6:
		return "the deck over the reeds costs %s underfoot" % w.map.move_cost(reed)
	var g := Pathing.build(w.map)
	for t in sp.tiles:
		if g.is_point_solid(t) or absf(g.get_point_weight_scale(t) - w.map.move_cost(t)) > 1e-6:
			return "the route grid at %s: %s, want %s" % [t, g.get_point_weight_scale(t), w.map.move_cost(t)]
	# A span of reeds alone isn't a bridge.
	var lone := Vector2i(-1, -1)
	for y in range(4, w.map.height - 4):
		for x in range(4, w.map.width - 4):
			var q := Vector2i(x, y)
			if Bridges.shallow(w, q) and w.structure_at(q) == null:
				var by_water := false
				for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
					if Bridges.water(w, q + o) or Bridges.shallow(w, q + o):
						by_water = true
				if not by_water:
					lone = q
					break
		if lone.x >= 0:
			break
	if lone.x >= 0 and not Bridges.span(w, defs, "timber_bridge", lone).has("why"):
		return "a bridge over reeds with no water under it at %s" % [lone]
	return _problems(w)


# --- paths and trees ------------------------------------------------------------------------

func no_path_over_the_trees() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var trees := _open(w, "forest", _home(w), 1, 0)
	var bush := _open(w, "berry_thicket", _home(w), 1, 0)
	pc.pos = trees
	var why := Paths.lay_refusal(w, defs, pc, "earth_path", trees)
	if not "Trees stand here" in why:
		return "a path in the woods: '%s'" % why
	if not "grub them out" in Paths.lay_refusal(w, defs, pc, "earth_path", bush):
		return "a path on a thicket: '%s'" % Paths.lay_refusal(w, defs, pc, "earth_path", bush)
	if Commands.apply(w, defs, {"type": "lay_path", "path": "earth_path"}) == "":
		return "laid a path where a tree stands"
	return ""


## Playtest: "Really it should require felling the tree and removing the stump first, and it would be
## cool if all of that were wrapped up in the 'while I walk' toggle."
func paving_through_woods_clears_the_way() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "forest", _home(w), 1, 1)
	if at.x < 0:
		return "no woods"
	var start := at + Vector2i(-1, 0)
	pc.pos = start
	_give(w, pc.inventory, "axe", 1)
	if Commands.apply(w, defs, {"type": "pave", "path": "earth_path"}) != "":
		return "pave refused"
	var poles := Inventory.count(pc.inventory, "poles")
	var fw := Inventory.count(pc.inventory, "firewood")
	var err := Commands.apply(w, defs, {"type": "walk_to", "x": at.x, "y": at.y})
	if err != "":
		return "walk: " + err
	var t0 := w.time
	for i in 80:
		_feed(pc)
		Sim.run(w, defs, 600)
		if pc.action == null:
			break
	if pc.pos != at:
		return "didn't get onto the woods tile (at %s)" % [pc.pos]
	if pc.action != null:
		return "still at it after %d hours" % ((w.time - t0) / Clock.HOUR)
	if w.map.has_tag(at, "forest"):
		return "the tree still stands under the path (%s)" % w.map.terrain_at(at)
	if Paths.at(w, at) != "earth_path":
		return "no path laid (%s)" % Paths.at(w, at)
	if Inventory.count(pc.inventory, "poles") <= poles or Inventory.count(pc.inventory, "firewood") <= fw:
		return "the timber and roots aren't in the pack"
	var hours := float(w.time - t0) / Clock.HOUR
	if hours < 3.0:
		return "felling, grubbing and laying took only %.1f h" % hours
	return _problems(w)


func paving_without_an_axe_stops() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var at := _open(w, "forest", _home(w), 1, 1)
	pc.pos = at + Vector2i(-1, 0)
	for st in pc.inventory.duplicate():
		if "axe" in String(st.item):
			Inventory.take(pc.inventory, String(st.item), int(st.qty))
			w.ledger_change(String(st.item), -int(st.qty))
	Commands.apply(w, defs, {"type": "pave", "path": "earth_path"})
	var before := w.events.size()
	Commands.apply(w, defs, {"type": "walk_to", "x": at.x, "y": at.y})
	for i in 4:
		_feed(pc)
		Sim.run(w, defs, 600)
	var stopped := false
	for i in range(before, w.events.size()):
		if w.events[i].kind == "paving_stopped":
			stopped = true
	if not stopped or pc.ai.has("pave"):
		return "walking into the woods with no axe didn't stop the paving"
	if Paths.at(w, at) != "":
		return "a path was laid over the tree"
	return _problems(w)


## PC parity: villagers' networks of paths keep off woods too (the same ground rule).
func villagers_lay_no_path_over_trees() -> String:
	var w := _world()
	var box: Rect2i = Places.area(w, "brackenford").grow(Paths.NET_GROW)
	var wooded := 0
	for y in range(box.position.y, box.end.y):   # woods sprinkled through Brackenford's ground, so its ways must cross them
		for x in range(box.position.x, box.end.x):
			var p := Vector2i(x, y)
			if w.map.terrain_at(p) in ["grass", "meadow", "village_ground", "path"] and w.structure_at(p) == null and (x * 7 + y * 3) % 4 == 0:
				w.map.set_terrain(p, "forest")
				wooded += 1
	if Paths.network(w, defs, "brackenford").is_empty():
		return "(Brackenford has no network to lay)"
	for pid in w.place_ids:
		for p in Paths.network(w, defs, String(pid)):
			if Paths.wooded(w, p):
				return "%s's paths run over the trees at %s" % [pid, p]
	return ""


## Playtest: "some existing paths will need fixing because they look like they sit on top of trees":
## a world saved with laid paths on woods loads with the ground under them grubbed to grass (once:
## a second load changes nothing), and a trodden path there gone.
func old_paths_over_trees_are_cleared() -> String:
	var w := _world()
	var a := _open(w, "forest", _home(w), 3, 0)
	var laid := [a, a + Vector2i(1, 0), a + Vector2i(2, 0)]
	for p in laid:
		w.paths[p.y * w.map.width + p.x] = "earth_path"
	var worn := a + Vector2i(0, 1)
	w.paths[worn.y * w.map.width + worn.x] = "worn_path"
	var d := Codec.to_dict(w, defs, "0.57.0")
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(d)), defs)
	if r.world == null:
		return "reload: %s" % r.error
	var w2 = r.world
	for p in laid:
		if Paths.at(w2, p) != "earth_path":
			return "the path at %s went" % [p]
		if Paths.wooded(w2, p):
			return "the tree under the path at %s still stands" % [p]
	if Paths.at(w2, worn) != "":
		return "the trodden path over the trees stays"
	var d2 := Codec.to_dict(w2, defs, "0.57.0")
	var r3 := Codec.from_dict(JSON.parse_string(JSON.stringify(d2)), defs)
	var worked_2: Array = r3.world.entities[r3.world.homestead].ai.get("worked", [])
	var worked_1: Array = w2.entities[w2.homestead].ai.get("worked", [])
	if worked_2.size() != worked_1.size():
		return "a second load cleared more (%d, then %d)" % [worked_1.size(), worked_2.size()]
	return _problems(w2)


## The player's own world (day 138, 0.56.0), when given: no laid path left on the trees, and standing on
## each bare field, sowing goes to that field.
func playtest_world() -> String:
	if playtest == "" or not FileAccess.file_exists(playtest):
		print("  (no world given: --playtest)")
		return ""
	var r := Store.read_world_file(playtest, defs)
	if r.world == null:
		return r.error
	var w = r.world
	var pc = w.pc_entity()
	for i in w.paths:
		var p := Vector2i(int(i) % w.map.width, int(i) / w.map.width)
		if Paths.wooded(w, p):
			return "a path (%s) still over the trees at %s" % [w.paths[i], p]
	var pid := _sow_pid()
	for f in w.structures:
		if not Farming.is_field(defs, f) or not Farming.crop_of(f).is_empty():
			continue
		pc.pos = Vector2i(int(f.pos[0]), int(f.pos[1]))
		var got = Farming.field_for(w, defs, pc, defs.get_def("processes", pid))
		if got != f:
			return "standing on field %d, sowing goes to %d" % [int(f.id), int(got.id) if got != null else -1]
	return ""
