extends SceneTree
## 0.40 buildings (docs/RELEASE_040_PLAN.md piece B; sim/systems/buildings.gd): plan gating,
## the stores' rules and keeping, the smokehouse, workshop, infirmary and watchtower, villagers
## using and building them, a clean ledger and invariants, and an exact save round trip.
## tests/test_buildings.py runs it.

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Sim := preload("res://sim/sim.gd")
const Clock := preload("res://sim/core/clock.gd")
const Codec := preload("res://sim/save/codec.gd")
const Commands := preload("res://sim/core/commands.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Places := preload("res://sim/systems/places.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Building := preload("res://sim/systems/building.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Spoilage := preload("res://sim/systems/spoilage.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Preserve := preload("res://sim/systems/preserve.gd")
const Work := preload("res://sim/systems/work.gd")
const Quality := preload("res://sim/systems/quality.gd")
const Disease := preload("res://sim/systems/disease.gd")
const Injuries := preload("res://sim/systems/injuries.gd")
const News := preload("res://sim/systems/news.gd")
const Standing := preload("res://sim/systems/standing.gd")
const Story := preload("res://sim/systems/story.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const AI := preload("res://sim/systems/ai.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Raids := preload("res://sim/systems/raids.gd")

const IDS := ["storehouse", "stone_storehouse", "granary", "stone_granary", "root_cellar", "smokehouse", "workshop", "infirmary", "watchtower"]
const BIG := ["storehouse", "stone_storehouse", "granary", "stone_granary", "infirmary"]

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors")
		quit(1)
		return
	var failed := 0
	for name in ["every_building_needs_its_plan", "the_granary_takes_only_field_crops", "every_path_respects_the_granary",
			"stone_keeps_better_and_the_cellar_best", "a_kept_crop_counts_toward_winter", "the_smokehouse_smokes_in_any_season",
			"a_workshop_makes_better_and_faster", "the_infirmary_mends", "the_laid_up_lie_in_the_infirmary",
			"the_watchtower_sees_far", "the_watchtower_sights_a_band_a_day_out", "villagers_use_the_stores",
			"villagers_raise_what_they_need", "the_day_step_builds_and_uses_them", "buildings_survive_a_save_exactly", "the_words"]:
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ------------------------------------------------------------------------------

func _world(p_seed := 7, with_people := true) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z", with_people)
	w._defs = defs
	w.checks = true
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name and w.entities[id].alive:
			return w.entities[id]
	return null


func _season(w: World, index: int, day_in := 0, hour := 12) -> void:
	w.time = (index * int(defs.config.calendar.season_days) + day_in) * Clock.DAY + hour * Clock.HOUR
	w.weather = {"day": Clock.day(w.time), "offset": 0.0}


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "%s" % [p]


func _form(w: World) -> String:
	var d := Codec.to_dict(w, defs, "t")
	d.erase("saved_at_utc")
	return JSON.stringify(d, "", true, true)


## Open ground for a `type` in a place's area (a tile clear around it), or (-1, -1).
func _site(w: World, place: String, type: String, near := Vector2i(-1, -1)) -> Vector2i:
	var area := Places.area(w, place)
	var fp: Array = defs.get_def("structures", type).footprint
	var mid := area.get_center() if near.x < 0 else near
	var best := Vector2i(-1, -1)
	var best_d := 1 << 30
	for y in range(area.position.y + 1, area.end.y - int(fp[1])):
		for x in range(area.position.x + 1, area.end.x - int(fp[0])):
			var at := Vector2i(x, y)
			if Building.placement_problem(w, defs, type, at) != "":
				continue
			var clear := true
			for dy in range(-1, int(fp[1]) + 1):
				for dx in range(-1, int(fp[0]) + 1):
					if w.structure_at(at + Vector2i(dx, dy)) != null:
						clear = false
			var d: int = (at - mid).length_squared()
			if clear and d < best_d:
				best = at
				best_d = d
	return best


func _put(w: World, place: String, type: String, near := Vector2i(-1, -1)) -> Dictionary:
	var at := _site(w, place, type, near)
	if at.x < 0:
		return {}
	return w.add_structure(defs, type, at, 0.0)


func _give(w: World, stacks: Array, item: String, n: int, spoil := 0.0) -> void:
	Inventory.add(stacks, item, n, spoil)
	w.ledger_change(item, n)


func _clear(w: World, stacks: Array) -> void:
	for st in stacks:
		w.ledger_change(st.item, -int(st.qty))
	stacks.clear()


func _beside(w: World, s: Dictionary) -> Vector2i:
	var fp: Array = defs.get_def("structures", s.type).footprint
	for y in range(int(s.pos[1]) - 1, int(s.pos[1]) + int(fp[1]) + 1):
		for x in range(int(s.pos[0]) - 1, int(s.pos[0]) + int(fp[0]) + 1):
			var p := Vector2i(x, y)
			if Rect2i(s.pos[0], s.pos[1], fp[0], fp[1]).has_point(p) or not w.map.walkable(p) or w.structure_at(p) != null:
				continue
			return p
	return Vector2i(-1, -1)


func _hut(w: World, place: String) -> Dictionary:
	var area := Places.area(w, place)
	for s in w.structures:
		if s.type == "hut" and area.has_point(Vector2i(s.pos[0], s.pos[1])):
			return s
	return {}


func _run(w: World, seconds: int, feed_pc := true) -> void:
	var pc := w.pc_entity()
	while seconds > 0:
		var s := mini(Clock.HOUR, seconds)
		Sim.run(w, defs, s)
		if feed_pc:
			for id in defs.ids("needs"):
				pc.needs[id] = 100.0
			pc.health = 100.0
		seconds -= s


# --- plans -------------------------------------------------------------------------------

func every_building_needs_its_plan() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	for id in IDS:
		if not defs.has("structures", id):
			return "%s is in the data" % id
		var d: Dictionary = defs.get_def("structures", id)
		if not Plans.needs_plan(defs, id):
			return "%s is plan-gated" % id
		var fp: Array = d.footprint
		var want := [3, 3] if id in BIG else [2, 2]
		if fp != want:
			return "%s stands on %s (agreed with W: %s)" % [id, fp, want]
		if int(d.get("capacity", 0)) != 0:
			return "%s has no beds" % id
		if Buildings.purpose(defs, id) == "":
			return "%s says what it is for" % id
	for id in ["stone_storehouse", "stone_granary"]:
		var b: Dictionary = defs.get_def("structures", id).build
		var stone := 0
		for i in b.inputs:
			if i.item == "stone":
				stone = int(i.qty)
		if stone < 30 or float(b.min_level) < 12.0 or float(b.labour_hours) < 90.0:
			return "a stone %s is a real investment: %s" % [id, b]
		var wood_id: String = String(id).trim_prefix("stone_")
		if float(b.min_level) <= float(defs.get_def("structures", wood_id).build.min_level):
			return "stone wants more skill than wood"
	pc.skills["construction"] = 20.0
	for id in IDS:
		var at := _site(w, "homestead", id)
		if at.x < 0:
			return "no room at home for a %s" % id
		var err := Commands.apply(w, defs, {"type": "place_plan", "structure": id, "x": at.x, "y": at.y})
		if not err.contains("Learn its plan"):
			return "without the plan, no %s: '%s'" % [id, err]
		Plans.learn(w, defs, pc, id, "test")
		pc.skills["construction"] = float(defs.get_def("structures", id).build.min_level) - 1.0
		err = Commands.apply(w, defs, {"type": "place_plan", "structure": id, "x": at.x, "y": at.y})
		if not err.contains("construction"):
			return "knowing a %s's plan, unskilled, still not: '%s'" % [id, err]
		pc.skills["construction"] = 20.0
		err = Commands.apply(w, defs, {"type": "place_plan", "structure": id, "x": at.x, "y": at.y})
		if err != "":
			return "knowing it, at the level, a %s can be planned: '%s'" % [id, err]
		w.plans.clear()
	return _problems(w)


# --- the stores --------------------------------------------------------------------------

func the_granary_takes_only_field_crops() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	var hut := _hut(w, "homestead")
	var g := _put(w, "homestead", "granary", Vector2i(hut.pos[0] + 4, hut.pos[1]))
	if g.is_empty():
		return "room for a granary"
	for item in ["barley", "barley_seed", "turnip", "turnip_seed"]:
		if not Places.accepts(defs, g, item):
			return "a granary takes %s" % item
	for item in ["berries", "raw_meat", "firewood", "dried_berries", "hay", "porridge", "water"]:
		if Places.accepts(defs, g, item):
			return "a granary refuses %s" % item
	pc.pos = _beside(w, g)
	_give(w, pc.inventory, "berries", 5)
	_give(w, pc.inventory, "barley", 30)
	var err := Commands.apply(w, defs, {"type": "store", "item": "berries", "qty": 5, "at": g.id})
	if not err.contains("takes only"):
		return "storing berries in the granary by name is refused in words: '%s'" % err
	if Fire_touches(w, hut, pc.pos):
		return "(test layout: stand beside the granary alone)"
	err = Commands.apply(w, defs, {"type": "store", "item": "berries", "qty": 5})
	if not err.contains("takes only") or Inventory.count(g.storage, "berries") != 0:
		return "beside the granary alone, berries are refused: '%s'" % err
	if Commands.apply(w, defs, {"type": "store", "item": "barley", "qty": 30}) != "" or Inventory.count(g.storage, "barley") != 30:
		return "barley goes in"
	# Beside both the hut and the granary: berries find the hut, barley the granary's still fine.
	var both := Vector2i(-1, -1)
	for y in range(int(hut.pos[1]) - 1, int(hut.pos[1]) + 4):
		for x in range(int(hut.pos[0]) - 1, int(g.pos[0]) + 4):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and w.structure_at(p) == null and Fire_touches(w, hut, p) and Fire_touches(w, g, p):
				both = p
	if both.x < 0:
		return "(test layout: a tile beside both)"
	pc.pos = both
	err = Commands.apply(w, defs, {"type": "store", "item": "berries", "qty": 5})
	if err != "" or Inventory.count(hut.storage, "berries") != 5 or Inventory.count(g.storage, "berries") != 0:
		return "beside both, berries go to the hut: '%s' %s" % [err, g.storage]
	if Commands.apply(w, defs, {"type": "take", "item": "barley", "qty": 10}) != "" or Inventory.count(pc.inventory, "barley") != 10:
		return "and barley is taken from the granary beside the hut"
	# The usual store is never the granary; store_for sends field crops there first, the rest never.
	if Places.store(w, defs, pc, Places.area(w, "homestead")) != hut:
		return "the home store is the hut's"
	if Places.store_for(w, defs, pc, Places.area(w, "homestead"), "turnip") != g:
		return "turnips go to the granary first"
	if Places.store_for(w, defs, pc, Places.area(w, "homestead"), "firewood") != hut:
		return "firewood never goes to the granary"
	if Raids.store_in(w, Places.area(w, "homestead")) != hut:
		return "a place's store (traders, migrants) is the hut's, not the granary"
	return _problems(w)


func Fire_touches(w: World, s: Dictionary, p: Vector2i) -> bool:
	return Places.touches(defs, s, p)


func every_path_respects_the_granary() -> String:
	var w := _world(7, true)
	_season(w, 1, 3)
	# Brackenford (away from the player) and the homestead each have a granary and a cellar.
	var bg := _put(w, "brackenford", "granary")
	var hg := _put(w, "homestead", "granary")
	var hc := _put(w, "homestead", "root_cellar")
	if bg.is_empty() or hg.is_empty() or hc.is_empty():
		return "room for them"
	var orrin = _who(w, "Orrin")
	var hale = _who(w, "Hale")
	# The hourly tier's deposit.
	_give(w, orrin.inventory, "berries", 20)
	_give(w, orrin.inventory, "barley", 20)
	Tiers._deposit(w, defs, orrin, Places.area(w, "brackenford"))
	if Inventory.count(bg.storage, "barley") < 20 or Inventory.count(bg.storage, "berries") > 0:
		return "the hourly tier's deposit: barley to the granary, berries not: %s" % [bg.storage]
	# Alms to a village whose fullest store is its granary: no berries in it.

	for s in w.structures:
		if s.has("storage") and not s.storage.is_empty() and Places.area(w, "brackenford").has_point(Vector2i(s.pos[0], s.pos[1])) and s != bg:
			_clear(w, s.storage)
	_give(w, bg.storage, "barley", 1)   # the fullest store, nearly empty: they're going short

	var em := _hut(w, "eastmere")
	_give(w, em.storage, "berries", 400)
	_give(w, em.storage, "dried_berries", 400)
	Kindness.alms(w, defs)
	for st in bg.storage:
		if not Places.accepts(defs, bg, String(st.item)):
			return "alms put %s in the granary" % st.item
	# Live: Hale carries meat and turnips and puts them away.
	_clear(w, hale.inventory)
	_give(w, hale.inventory, "raw_meat", 6)
	_give(w, hale.inventory, "turnip", 10)
	_give(w, hale.inventory, "firewood", 10)
	hale.pos = Places.beside(w, defs, hg, hale.pos)
	for i in 60:
		AI._put_away(w, defs, hale)
		Sim.run(w, defs, 60)
		if Inventory.count(hale.inventory, "turnip") == 0 and Inventory.count(hale.inventory, "raw_meat") == 0:
			break
	if Inventory.count(hg.storage, "turnip") == 0 and Inventory.count(hc.storage, "turnip") == 0:
		return "Hale's turnips went to the granary or the cellar: %s / %s / %s" % [hg.storage, hc.storage, hale.inventory]
	if Inventory.count(hc.storage, "raw_meat") == 0:
		return "the meat went to the cellar: %s" % [hc.storage]
	if Inventory.count(hg.storage, "firewood") + Inventory.count(hc.storage, "firewood") > 0:
		return "no firewood in a granary or cellar"
	# A day of everything (live and the day step) and the invariant holds (it checks every store).
	_run(w, 2 * Clock.DAY)
	w.skipping = true   # (the invariants allow the player character in the day step while skipping)
	Chronicle.run_days(w, defs, 3)
	for s in [bg, hg, hc]:
		for st in s.storage:
			if not Places.accepts(defs, s, String(st.item)):
				return "the %s came to hold %s" % [s.type, st.item]
	return _problems(w)


func stone_keeps_better_and_the_cellar_best() -> String:
	var w := _world(7, false)
	_season(w, 1, 3)
	var kinds := ["hut", "storehouse", "stone_storehouse", "granary", "stone_granary", "root_cellar"]
	var at := {}
	for k in kinds:
		var s := _hut(w, "homestead") if k == "hut" else _put(w, "homestead", k)
		if s.is_empty():
			return "room for a %s" % k
		_clear(w, s.storage)
		_give(w, s.storage, "roots", 10)   # (roots: food every store here takes but the granaries)
		if not Places.accepts(defs, s, "roots"):
			_clear(w, s.storage)
			_give(w, s.storage, "turnip", 10)
		at[k] = s
	Spoilage.tick(w, defs, Clock.DAY)
	var sp := func(k: String) -> float: return float(at[k].storage[0].spoil)
	if not (sp.call("stone_granary") < sp.call("granary") and sp.call("granary") < sp.call("hut")):
		return "stone granary %.2f < granary %.2f (turnips)" % [sp.call("stone_granary"), sp.call("granary")]
	if not (sp.call("root_cellar") < sp.call("stone_storehouse") and sp.call("stone_storehouse") < sp.call("storehouse") and sp.call("storehouse") < sp.call("hut")):
		return "roots: cellar %.2f < stone storehouse %.2f < storehouse %.2f < hut %.2f" % [sp.call("root_cellar"), sp.call("stone_storehouse"), sp.call("storehouse"), sp.call("hut")]
	if not (sp.call("granary") < sp.call("hut")):
		return "a granary keeps its crops better than a hut keeps roots, for the same hours"
	# A cellar keeps milk three times as long: it turns in a day in a hut, not in two in a cellar.
	var c: Dictionary = at.root_cellar
	_clear(w, c.storage)
	_give(w, c.storage, "milk", 2)
	Spoilage.tick(w, defs, 2 * Clock.DAY)
	if Inventory.count(c.storage, "milk") != 2:
		return "milk keeps two days in the cellar: %s" % [c.storage]
	return _problems(w)


func a_kept_crop_counts_toward_winter() -> String:
	var w := _world(7, true)
	var home := Places.area(w, "homestead")
	var hut := _hut(w, "homestead")
	_clear(w, hut.storage)
	var t := 600
	var in_hut := Priorities.lasting_food(defs, [{"item": "turnip", "qty": t, "spoil": 0.0}], [{"type": "hut", "storage": [{"item": "turnip", "qty": t, "spoil": 0.0}]}])
	var g := _put(w, "homestead", "granary")
	_give(w, g.storage, "turnip", t)
	var in_granary := Priorities.lasting_food(defs, Places.stock(w, defs, home), Places.stores(w, defs, home))
	if not (in_granary > in_hut * 3.5):
		return "turnips in a granary count in full (%.0f), in a hut a quarter (%.0f)" % [in_granary, in_hut]
	return _problems(w)


# --- the smokehouse ----------------------------------------------------------------------

func the_smokehouse_smokes_in_any_season() -> String:
	var w := _world(7, true)
	_season(w, 0, 3)   # spring: no drying
	var hale = _who(w, "Hale")
	var home := Places.area(w, "homestead")
	var store = Places.store(w, defs, hale, home)
	var rack := _put(w, "homestead", "drying_rack")
	_give(w, store.storage, "raw_meat", 12)
	_give(w, store.storage, "firewood", 3)
	var spring_job := Preserve.job(w, defs, hale, home, store)
	if not spring_job.is_empty() and String(spring_job.pid) != "cook_meat":
		return "a rack alone dries nothing in spring (0.57: the meat is cooked at the hearth instead): %s" % [spring_job]
	var sh := _put(w, "homestead", "smokehouse")
	var j := Preserve.job(w, defs, hale, home, store)
	if String(j.get("pid", "")) != "smoke_meat" or int(j.get("rounds", 0)) != 2:
		return "with a smokehouse, smoke the meat (two batches): %s" % [j]
	if Preserve.station_for(w, defs, home, j) != sh:
		return "it's done at the smokehouse"
	var wood := Inventory.count(store.storage, "firewood") + Inventory.count(hale.inventory, "firewood")
	var done := Preserve.dry(w, defs, hale, store, j, 2)
	var smoked := Inventory.count(store.storage, "smoked_meat") + Inventory.count(hale.inventory, "smoked_meat")
	if done != 2 or smoked < 8 or Inventory.count(store.storage, "raw_meat") + Inventory.count(hale.inventory, "raw_meat") != 0:
		return "two batches smoked: %d, %d smoked meat" % [done, smoked]
	if Inventory.count(store.storage, "firewood") + Inventory.count(hale.inventory, "firewood") > wood - 1:
		return "smoking burns firewood"
	var smk: Dictionary = defs.get_def("items", "smoked_meat")
	var dry: Dictionary = defs.get_def("items", "dried_meat")
	# 0.88 changed it (realistic keeping, the designer's numbers: smoked meat a year, dried meat a year and a
	# half): smoked no longer keeps longer than dried; it keeps all the meat's goodness, and smokes in any season.
	if not (float(smk.spoilage.fresh_for_hours) >= 24.0 * 60.0 and float(smk.properties.nutrition) > float(dry.properties.nutrition)):
		return "smoked keeps a year and loses less than dried"
	var sp: Dictionary = defs.get_def("processes", "smoke_meat")
	var dp: Dictionary = defs.get_def("processes", "dry_meat")
	if not (float(sp.labour_minutes) / float(sp.outputs[0].qty) < float(dp.labour_minutes) / float(dp.outputs[0].qty)):
		return "smoking is faster a piece"
	# Live: Hale, with raw fish in the store and nothing else to do, smokes it.
	_give(w, store.storage, "raw_fish", 6)
	_give(w, store.storage, "firewood", 2)
	var fish_before := Inventory.count(store.storage, "smoked_fish")
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time   # (no offers to the player just now)
	for i in 240:
		if hale.action == null or String(hale.action.type) != "work":
			AI._preserve(w, defs, hale)
		Sim.run(w, defs, 60)
		if Inventory.count(hale.inventory, "smoked_fish") + Inventory.count(store.storage, "smoked_fish") > fish_before:
			break
	if Inventory.count(hale.inventory, "smoked_fish") + Inventory.count(store.storage, "smoked_fish") <= fish_before:
		return "Hale smokes the fish at the smokehouse: %s / %s at %s (smokehouse %s; job %s; check '%s'; action %s)" % [hale.inventory, store.storage, hale.pos, sh.pos,
				Preserve.job(w, defs, hale, home, store), Work.check(w, defs, hale, "smoke_fish").why, hale.action]
	return _problems(w) if rack != null else "?"


# --- the workshop ------------------------------------------------------------------------

func a_workshop_makes_better_and_faster() -> String:
	var w := _world(7, false)
	var pc := w.pc_entity()
	pc.skills["crafting"] = 6.0   # (1.3: good work from 5, at 1.5% a level)
	var away := Work.labour_seconds(defs, pc, "make_club", w)
	var ws := _put(w, "homestead", "workshop")
	pc.pos = _beside(w, ws)
	var near := Work.labour_seconds(defs, pc, "make_club", w)
	if not (absf(float(away) / float(near) - 1.25) < 0.02):
		return "a quarter faster beside it: %d vs %d" % [away, near]
	if Work.labour_seconds(defs, pc, "cook_fish", w) != Work.labour_seconds(defs, pc, "cook_fish"):
		return "cooking isn't a workshop's"
	var good_near := 0
	var good_away := 0
	for i in 400:
		good_near += 1 if Quality.roll(w, defs, pc, "crafting") > 0 else 0
	pc.pos = w.map.spawn + Vector2i(0, 30)
	for i in 400:
		good_away += 1 if Quality.roll(w, defs, pc, "crafting") > 0 else 0
	# crafting 6: 1.5% good away; as level 10 beside it: 7.5% (1.3's curve: good from 5, at 1.5% a level).
	if not (good_near > good_away * 2 and good_near >= 15 and good_away < 20):
		return "better work beside it: %d vs %d of 400" % [good_near, good_away]
	# Live: a club made beside it is made in the shorter time.
	pc.pos = _beside(w, ws)
	_give(w, pc.inventory, "poles", 1)
	var t0 := w.time
	if Commands.apply(w, defs, {"type": "work", "process": "make_club", "repeat": false}) != "":
		return "the club can be made"
	while pc.action != null and w.time - t0 < 4 * Clock.HOUR:
		Sim.run(w, defs, 60)
	if Inventory.count(pc.inventory, "club") != 1 or w.time - t0 > near + 120:
		return "made in %d s (%d expected)" % [w.time - t0, near]
	return _problems(w)


# --- the infirmary -----------------------------------------------------------------------

func the_infirmary_mends() -> String:
	var w := _world(7, true)
	_season(w, 1, 3)
	var hale = _who(w, "Hale")
	var inf := _put(w, "homestead", "infirmary")
	var stage: Dictionary = defs.get_def("diseases", "fever").stages[1]
	hale.conditions = [{"id": "fever", "since": w.time, "stage": 1, "stage_since": w.time, "treated": false}]
	for id in defs.ids("needs"):
		hale.needs[id] = 100.0
	hale.ai[Disease.ABED] = Disease.ABED_FULL   # (0.95: a day laid up, as the away count below assumes)
	hale.pos = _beside(w, inf) + Vector2i(0, 0)
	var abed := Disease.break_chance(w, defs, hale, stage)
	hale.pos = Vector2i(int(inf.pos[0]) + 1, int(inf.pos[1]) + 1)
	var there := Disease.break_chance(w, defs, hale, stage)
	if not absf(there - abed * 2.0) < 1e-6:
		return "a fever breaks twice as often in the infirmary: %.3f vs %.3f" % [there, abed]
	# Away from the player, a laid-up housemate at a home with an infirmary counts as in it.
	Sim.run(w, defs, 60)   # (the tiers sorted: Brackenford is away)
	var orrin = _who(w, "Orrin")
	var bi := _put(w, "brackenford", "infirmary")
	orrin.conditions = [{"id": "fever", "since": w.time, "stage": 1, "stage_since": w.time, "treated": false}]
	for id in defs.ids("needs"):
		orrin.needs[id] = 100.0
	if orrin.tier == 1 or not absf(Disease.break_chance(w, defs, orrin, stage) - there) < 1e-6:
		return "away, the laid-up at a home with one lie in it: %.3f (tier %d)" % [Disease.break_chance(w, defs, orrin, stage), orrin.tier]
	# A case late for treatment elsewhere can still be treated there.
	var late := int(float(defs.get_def("diseases", "fever").treat_within_days) * 1.25 * Clock.DAY)
	hale.conditions = [{"id": "fever", "since": w.time - late, "stage": 1, "stage_since": w.time, "treated": false}]
	hale.pos = Vector2i(int(inf.pos[0]) + 1, int(inf.pos[1]) + 1)
	if Disease.treatable(w, defs, hale).is_empty():
		return "in the infirmary, a fever a quarter late is still treatable"
	hale.pos = w.map.spawn + Vector2i(0, 30)
	if not Disease.treatable(w, defs, hale).is_empty():
		return "elsewhere it's too late"
	hale.conditions = []
	# A deep cut mends in half the days lying there (20 -> 10).
	hale.injuries = [{"id": "deep_cut", "since": w.time, "treated": true}]
	hale.pos = Vector2i(int(inf.pos[0]) + 1, int(inf.pos[1]) + 1)
	var healed_at := -1
	for d in 25:
		w.time += Clock.DAY
		hale.pos = Vector2i(int(inf.pos[0]) + 1, int(inf.pos[1]) + 1)
		Injuries.tick_day(w, defs, hale)
		if hale.injuries.is_empty():
			healed_at = d + 1
			break
	if healed_at < 9 or healed_at > 11:
		return "a deep cut mends in about 10 days in the infirmary: %d" % healed_at
	if hale.ai.has("mended"):
		return "the mending count goes with the cut"
	return _problems(w) if bi != null else "?"


func the_laid_up_lie_in_the_infirmary() -> String:
	var w := _world(7, true)
	_season(w, 1, 3, 14)
	var hale = _who(w, "Hale")
	var home := Places.area(w, "homestead")
	var inf := _put(w, "homestead", "infirmary")
	if inf in Places.fires_in_use(w, defs, home):
		return "an empty infirmary's hearth isn't kept"
	hale.conditions = [{"id": "fever", "since": w.time, "stage": 2, "stage_since": w.time, "treated": true}]
	if not Buildings.laid_up(defs, hale):
		return "a sinking fever lays them up"
	if not inf in Places.fires_in_use(w, defs, home):
		return "with someone laid up, its hearth is a fire to keep"
	if Buildings.sickbed(w, defs, hale).x >= 0:
		return "a cold infirmary is no sickbed"
	inf.fuel = 10.0
	w.index_structures(defs)
	var cot := Buildings.sickbed(w, defs, hale)
	if cot.x < 0 or not Rect2i(inf.pos[0], inf.pos[1], 3, 3).has_point(cot):
		return "a lit one is: %s" % cot
	hale.action = null
	for i in 240:
		Sim.run(w, defs, 60)
		if hale.pos != null and Rect2i(inf.pos[0], inf.pos[1], 3, 3).has_point(hale.pos):
			break
	if hale.pos == null or not Rect2i(inf.pos[0], inf.pos[1], 3, 3).has_point(hale.pos):
		return "Hale goes to lie in the infirmary: at %s, doing %s" % [hale.pos, hale.ai.get("goal", "")]
	return _problems(w)


# --- the watchtower ----------------------------------------------------------------------

func the_watchtower_sees_far() -> String:
	var spot := Vector2i(60, 86)   # nearer the hermitage than home; 40 tiles from home
	var seen := []
	for tower in [false, true]:
		var w := _world(7, true)
		var hale = _who(w, "Hale")
		var tamsin = _who(w, "Tamsin")
		if tower:
			_put(w, "homestead", "watchtower")
		var ev := {"kind": "animals_came", "who": [], "t": w.time, "data": {"animal": "wolf", "x": spot.x, "y": spot.y, "count": 3}}
		News._from_event(w, defs, ev)
		var knows: bool = hale.ai.get("news", []).any(func(it): return String(it.k) == "wolves") and tamsin.ai.get("news", []).any(func(it): return String(it.k) == "wolves")
		var pc_knows: bool = w.pc_entity().ai.get("news", []).any(func(it): return String(it.k) == "wolves")
		seen.append([knows, pc_knows])
		if tower:
			var parts := Standing.safety(w, defs, hale, defs.get_def("needs", "safety").change)
			if float(parts.get("watch", 0.0)) <= 0.0:
				return "a watchtower at home is safety: %s" % [parts]
			var heard := w.events.any(func(e): return String(e.kind) == "heard")
			if not heard:
				return "the player at home is told from the watch"
	if seen[0][0] or seen[0][1]:
		return "without a tower, home doesn't see 40 tiles off"
	if not seen[1][0] or not seen[1][1]:
		return "with one, the household at home sees it: %s" % [seen]
	return ""


func the_watchtower_sights_a_band_a_day_out() -> String:
	var w := _world(7, true)
	_season(w, 1, 3, 10)
	var place := Story.home_place(w)
	if place != "homestead":
		return "the player's home"
	Story.state(w)
	_put(w, "homestead", "watchtower")
	var groups_before := w.entity_ids().filter(func(id): return w.entities[id].kind == "group").size()
	if not Story.fire(w, defs, "greedy", place):
		return "the greedy band is on its way"
	if w.entity_ids().filter(func(id): return w.entities[id].kind == "group").size() != groups_before:
		return "with a watchtower it hasn't camped yet"
	var pc := w.pc_entity()
	if not pc.ai.get("news", []).any(func(it): return String(it.k) == "sighted"):
		return "the player has word from the watchtower"
	if not News.threat_near(w, _who(w, "Hale")):
		return "the household is warned (arms, safety)"
	_run(w, 26 * Clock.HOUR)
	if w.entity_ids().filter(func(id): return w.entities[id].kind == "group").size() <= groups_before:
		return "a day later the band makes camp"
	return _problems(w)


# --- villagers ---------------------------------------------------------------------------

func villagers_use_the_stores() -> String:
	var w := _world(7, true)
	_season(w, 1, 3)
	var home := Places.area(w, "homestead")
	var hut := _hut(w, "homestead")
	var g := _put(w, "homestead", "granary")
	var c := _put(w, "homestead", "root_cellar")
	_give(w, hut.storage, "barley", 50)
	_give(w, hut.storage, "turnip_seed", 4)
	_give(w, hut.storage, "raw_meat", 5)
	Sim._life_day(w, defs)   # the day's tidy, with housemates at home
	if Inventory.count(hut.storage, "barley") + Inventory.count(hut.storage, "turnip_seed") != 0 or Inventory.count(g.storage, "barley") != 50 or Inventory.count(g.storage, "turnip_seed") < 4:
		return "the household puts its grain and seed in the granary: %s / %s" % [hut.storage, g.storage]
	if Inventory.count(c.storage, "raw_meat") != 5:
		return "and meat in the cellar: %s" % [c.storage]
	# They eat from the cellar and the granary too (food is one figure at home).
	if Places.food_at(w, defs, home) < 50 * 2:
		return "the granary's barley is food at home"
	# A full hut and a storehouse: what won't fit goes in the storehouse.
	var sh := _put(w, "homestead", "storehouse")
	var hale = _who(w, "Hale")
	var n := 0
	for id in defs.listed("items"):
		if hut.storage.size() >= int(defs.get_def("structures", "hut").storage.slots):
			break
		if Inventory.count(hut.storage, id) == 0 and Places.accepts(defs, hut, id) and id != "hide":
			_give(w, hut.storage, id, 1)
			n += 1
	if Places.store_for(w, defs, hale, home, "hide") != sh:
		return "the hut full, a hide goes to the storehouse"
	return _problems(w)


func villagers_raise_what_they_need() -> String:
	var w := _world(7, true)
	_season(w, 1, 3, 10)
	var home := Places.area(w, "homestead")
	var hale = _who(w, "Hale")
	var tamsin = _who(w, "Tamsin")
	var hut := _hut(w, "homestead")
	# Nobody knows the plan: no want, however full the stores.
	for id in defs.listed("items"):
		if hut.storage.size() >= int(defs.get_def("structures", "hut").storage.slots):
			break
		if Inventory.count(hut.storage, id) == 0 and not "clothing" in defs.get_def("items", id).get("tags", []):   # (0.57: no warmer clothes to put on first)
			_give(w, hut.storage, id, 1)
	if Priorities.of(w, defs, hale).has("building"):
		return "no plan known, no building wanted"
	for id in w.entity_ids():
		w.entities[id].ai["offered_at"] = w.time   # (no offers to the player just now)
	for st in hut.storage.duplicate():   # (no spare seed: no field wanted first)
		if "seed" in defs.get_def("items", st.item).get("tags", []):
			w.ledger_change(st.item, -Inventory.take(hut.storage, st.item, int(st.qty)).qty)
	# Plenty laid by (food, fuel, water): nothing more pressing than building.
	for it in [["dried_meat", 600], ["firewood", 300], ["water", 200]]:
		_give(w, hut.storage, String(it[0]), int(it[1]))
	# 0.70: the new crops' seed (Soil.populate) held slots that taking the seed out freed: full again
	for id in defs.listed("items"):
		if hut.storage.size() >= int(defs.get_def("structures", "hut").storage.slots):
			break
		var tags: Array = defs.get_def("items", id).get("tags", [])
		if Inventory.count(hut.storage, id) == 0 and not "clothing" in tags and not "seed" in tags:
			_give(w, hut.storage, id, 1)
	hale.skills["construction"] = 8.0
	Plans.learn(w, defs, hale, "storehouse", "test")
	w.time += Clock.HOUR
	var pri := Priorities.of(w, defs, hale)
	if String(pri.get("building", {}).get("type", "")) != "storehouse":
		return "the stores full and Hale knows the plan: a storehouse: %s" % [pri.keys()]
	var g := AI.choose(w, defs, hale)
	if String(g.name) != "plan_build" or String(g.get("type", "")) != "storehouse":
		# (something more pressing may come first: fetch the choice of someone at leisure)
		for id in defs.ids("needs"):
			hale.needs[id] = 100.0
		g = AI.choose(w, defs, hale)
	if String(g.name) != "plan_build" or String(g.get("type", "")) != "storehouse":
		return "Hale lays out the storehouse: %s" % [g]
	AI.act(w, defs, hale, g)
	if not w.plans.any(func(p): return String(p.type) == "storehouse" and home.has_point(Vector2i(p.pos[0], p.pos[1]))):
		return "a storehouse planned at home"
	# Tamsin, who doesn't know it, never lays one out.
	if Plans.knows(tamsin, "storehouse"):
		return "(Tamsin doesn't know it)"
	return _problems(w)


func the_day_step_builds_and_uses_them() -> String:
	var w := _world(7, true)
	_season(w, 1, 3, 10)
	w.skipping = true   # (the years pass: everyone in the day step)
	var hale = _who(w, "Hale")
	hale.skills["construction"] = 10.0
	Plans.learn(w, defs, hale, "granary", "test")
	var area := Places.area(w, "homestead")
	var store = Places.store(w, defs, hale, area)
	_give(w, store.storage, "barley", 80)
	var members := Priorities.members(w, "homestead")
	var bw := Buildings.want(w, defs, "homestead", area, members, false)
	if String(bw.get("type", "")) != "granary":
		return "the homestead wants a granary: %s" % [bw]
	if Priorities.site_for(w, defs, area, "granary").x < 0:
		return "(room for a granary at home)"
	var built := false
	for d in 30:
		Chronicle.run_days(w, defs, 1)
		for s in w.structures:
			if s.type == "granary" and area.has_point(Vector2i(s.pos[0], s.pos[1])):
				built = true
		if built:
			break
	if not built:
		var plans := w.plans.map(func(p): return [p.type, p.delivered, p.labour])
		return "over a month of days the household raises its granary: plans %s" % [plans]
	_give(w, Places.store(w, defs, hale, area).storage, "barley", 30)
	Chronicle.run_days(w, defs, 1)
	var g = null
	for s in w.structures:
		if s.type == "granary" and area.has_point(Vector2i(s.pos[0], s.pos[1])):
			g = s
	if Inventory.count(g.storage, "barley") == 0:
		return "and its barley goes in: %s" % [g.storage]
	return _problems(w)


# --- the save, and the words ------------------------------------------------------------

func buildings_survive_a_save_exactly() -> String:
	var w := _world(7, true)
	_season(w, 1, 3, 10)
	var hale = _who(w, "Hale")
	var inf := _put(w, "homestead", "infirmary")
	var g := _put(w, "homestead", "stone_granary")
	_put(w, "homestead", "watchtower")
	_put(w, "homestead", "smokehouse")
	_put(w, "homestead", "workshop")
	_give(w, g.storage, "turnip", 40, 3.25)
	inf.fuel = 6.0
	hale.injuries = [{"id": "deep_cut", "since": w.time, "treated": true}]
	hale.ai["mended"] = {"deep_cut": 3}
	Story.state(w)
	Story.fire(w, defs, "greedy", "homestead")
	w.index_structures(defs)
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs)
	var w2: World = r.world
	if w2 == null:
		return "the round trip: %s" % [r]
	w2.checks = true
	w2._defs = defs
	if _form(w) != _form(w2):
		var a := _form(w)
		var b := _form(w2)
		var i := 0
		while i < mini(a.length(), b.length()) and a[i] == b[i]:
			i += 1
		return "the save form round-trips: ...%s... vs ...%s..." % [a.substr(maxi(0, i - 120), 240), b.substr(maxi(0, i - 120), 240)]
	if not _who(w2, "Hale").ai.get("mended", {}).get("deep_cut", 0) is int:
		return "the mending count comes back whole"
	_run(w, 3 * Clock.DAY)
	_run(w2, 3 * Clock.DAY)
	if _form(w) != _form(w2):
		return "three days on, the reloaded world is the same"
	return _problems(w2)


func the_words() -> String:
	var w := _world(7, false)
	var g := _put(w, "homestead", "granary")
	_give(w, g.storage, "barley", 84)
	var line := Buildings.state_words(w, defs, g)
	if not (line.contains("Granary") and line.contains("1 of 12") and line.contains("barley") and line.contains("turnip") and line.contains("only")):
		return "the granary's line: '%s'" % line
	for id in IDS:
		var p := Buildings.purpose(defs, id)
		if p == "" or p.contains("%d") or p.contains("%s"):
			return "%s: '%s'" % [id, p]
	var inf := _put(w, "homestead", "infirmary")
	if not Buildings.state_words(w, defs, inf).contains("nobody laid up"):
		return "the infirmary's line: '%s'" % Buildings.state_words(w, defs, inf)
	# 0.43 (playtest: the chore board is Now and Later, chores only): a building's state is on its
	# own sheet (a tap on it), not the board.
	var Chores = load("res://view/chores.gd")
	var rows: Array = Chores.rows(w, defs, "homestead")
	if rows.any(func(r): return r[0] == "row" and String(r[1]).begins_with("Granary:")):
		return "the chore board lists chores, not the buildings' state: %s" % [rows]
	return ""
