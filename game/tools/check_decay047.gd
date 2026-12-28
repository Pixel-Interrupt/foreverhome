extends SceneTree
## 0.47 wear and ruin (systems/wear.gd; playtest: "buildings should require repair over time.
## small contributions of original material types. over years. buildings that don't get
## repaired eventually become ruins, with a chance they contain non-perishable things the
## building contained. that way we can have 'dead' villages. ruins can be demolished but not
## rebuilt. demolishing ruins is a lot of work and yields no resources.").
## tests/test_decay047.py runs it.
##   godot --headless --path game --script res://tools/check_decay047.gd [-- --only <name> ...]

const SETTLED_DAYS := 15   # a village lived in this long answers for its buildings
const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const Wear := preload("res://sim/systems/wear.gd")
const Building := preload("res://sim/systems/building.gd")
const Places := preload("res://sim/systems/places.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Needs := preload("res://sim/systems/needs.gd")
const Dismantle := preload("res://sim/systems/dismantle.gd")
const Ruins := preload("res://sim/systems/ruins.gd")
const Livestock := preload("res://sim/systems/livestock.gd")
const Newcomer := preload("res://sim/systems/newcomer.gd")
const Comfort := preload("res://sim/systems/comfort.gd")
const Spoilage := preload("res://sim/systems/spoilage.gd")
const Social := preload("res://sim/systems/social.gd")
const Chronicle := preload("res://sim/systems/chronicle.gd")
const Skip := preload("res://sim/systems/skip.gd")
const ChoreList := preload("res://sim/systems/chore_list.gd")
const Chores := preload("res://view/chores.gd")
const EventText := preload("res://view/event_text.gd")
const Codec := preload("res://sim/save/codec.gd")
const Store := preload("res://sim/save/store.gd")

const EXPORT_6132 := "user://playtest/ex046/foreverhome-2026-11-19-day6132.json"
const HUT_AT := Vector2i(46, 124)           # the homestead's hut
const BRACKEN_HUT := Vector2i(197, 116)     # a Brackenford hut

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	for name in [
			"the_data_wears_sensibly", "old_worlds_start_sound", "a_hut_wears_over_years", "storms_wear_faster",
			"worn_buildings_keep_less_out", "the_player_mends", "nothing_to_mend_when_sound", "mending_theirs_earns_thanks",
			"a_household_mends_its_own_live", "the_day_step_mends", "a_living_household_keeps_up_for_years",
			"a_building_falls_to_ruin", "about_four_in_ten_things_survive", "a_pen_rots_away_and_stays_gone",
			"searching_what_it_kept", "clearing_is_long_and_gives_nothing", "sites_stand_plain_ruins_once_searched",
			"villagers_clear_a_ruin_when_they_need_the_ground", "a_dead_village_falls_to_ruin",
			"wear_and_ruin_survive_a_reload", "the_chore_board_says_what_wants_mending", "the_words",
			"playtest_world_wears_on"]:
		var args := OS.get_cmdline_user_args()
		if args.has("--only") and not name in args:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers ---------------------------------------------------------------------------------

func _world(day := 3, hour := 10) -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	w.passer = {"place": "brackenford", "settled": true}
	w.time = day * Clock.DAY + hour * Clock.HOUR
	w.far = {}
	return w


func _who(w: World, name: String) -> Variant:
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


func _at(w: World, type: String, at: Vector2i) -> Variant:
	for s in w.structures:
		if String(s.type) == type and int(s.pos[0]) == at.x and int(s.pos[1]) == at.y:
			return s
	return null


func _give(w: World, stacks: Array, need: Dictionary) -> void:
	for item in need:
		Inventory.add(stacks, String(item), int(need[item]))
		w.ledger_change(String(item), int(need[item]))


## Empties a store through the ledger.
func _empty(w: World, stacks: Array) -> void:
	for st in stacks:
		w.ledger_change(String(st.item), -int(st.qty))
	stacks.clear()


func _beside(w: World, e, s) -> void:
	var fp: Array = defs.get_def("structures", String(s.type)).footprint
	var r := Rect2i(int(s.pos[0]), int(s.pos[1]), int(fp[0]), int(fp[1]))
	for p in [Vector2i(r.end.x, r.position.y), Vector2i(r.position.x - 1, r.position.y), Vector2i(r.position.x, r.end.y), Vector2i(r.position.x, r.position.y - 1)]:
		if w.map.walkable(p) and w.structure_at(p) == null:
			e.pos = p
			return
	e.pos = r.position


func _fed(e) -> void:
	for id in defs.ids("needs"):
		e.needs[id] = 100.0


## `n` days of wear alone, in the weather given.
func _wear_days(w: World, n: int, sky := "fair") -> void:
	for d in n:
		w.time += Clock.DAY
		w.weather["sky"] = sky
		w.weather["dry"] = int(w.weather.get("dry", 0))
		Wear.day(w, defs)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	for ev in w.events:
		if ev.kind == "invariant_failed":
			p.append_array(ev.data.problems)
	return "" if p.is_empty() else "invariants: %s" % [p]


func _save_text(w: World) -> String:
	var d := Codec.to_dict(w, defs, "0.47.0")
	d.erase("saved_at_utc")
	return JSON.stringify(d)


func _reload(w: World) -> World:
	var r := Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "0.47.0"))), defs)
	var nw = r.world
	nw._defs = defs
	return nw


func _export() -> World:
	if not FileAccess.file_exists(EXPORT_6132):
		return null
	var r := Store.read_world_file(EXPORT_6132, defs)
	var w = r.world
	if w != null:
		w._defs = defs
	return w


## Open ground east of the homestead for a `type`, a tile clear round it.
func _open_spot(w: World, type: String) -> Vector2i:
	var fp: Array = defs.get_def("structures", type).footprint
	for y in range(118, 140):
		for x in range(62, 90):
			var ok := true
			for dy in range(-1, int(fp[1]) + 2):
				for dx in range(-1, int(fp[0]) + 2):
					var p := Vector2i(x + dx, y + dy)
					if not w.map.walkable(p) or w.structure_at(p) != null or Building.plan_at(w, defs, p) != null:
						ok = false
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## Works a plan through to the end beside it, as the player would.
func _finish(w: World, e, pl: Dictionary) -> bool:
	_give(w, e.inventory, Building.missing(defs, pl))
	Building.deliver(w, defs, e, pl)
	if not Building.missing(defs, pl).is_empty():
		return false
	return Building.add_labour(w, defs, e, pl, int(Building.hours_left(defs, pl) * Clock.HOUR / maxf(0.05, Needs.capacity(defs, e))) + 60)


func _members(w: World, place: String) -> Array:
	return Priorities.members(w, place)


# --- the data ------------------------------------------------------------------------------------

func the_data_wears_sensibly() -> String:
	for pair in [["hut", 20], ["storehouse", 20], ["granary", 20], ["stone_house", 60], ["stone_storehouse", 60], ["well", 80], ["forge", 40], ["pen", 12], ["drying_rack", 10]]:
		var d: Dictionary = defs.get_def("structures", String(pair[0]))
		if int(d.get("wear", {}).get("years", 0)) != int(pair[1]):
			return "%s wears to nothing in %d years (has %s)" % [pair[0], pair[1], d.get("wear", {})]
	for t in ["field", "campfire", "nest", "pile", "grave_marker", "headstone", "timber_bridge", "stone_bridge", "lean_to", "standing_torch", "ruin", "cave", "ruined_hut"]:
		if Wear.wears(defs, t):
			return "%s doesn't wear" % t
	var falls := {"hut": "ruined_hut", "stone_house": "ruined_stone_house", "well": "ruined_well", "forge": "ruined_shed", "pen": "", "drying_rack": ""}
	for t in falls:
		if String(defs.get_def("structures", t).wear.get("ruin", "")) != String(falls[t]):
			return "%s falls to %s" % [t, falls[t] if falls[t] != "" else "nothing"]
	if Wear.mend_inputs(defs, "hut") != {"poles": 2, "thatch": 3} or absf(Wear.mend_hours(defs, "hut") - 6.0) > 0.001:
		return "mending a hut: 2 poles, 3 thatch, 6 hours (%s, %.1f)" % [Wear.mend_inputs(defs, "hut"), Wear.mend_hours(defs, "hut")]
	if Wear.mend_inputs(defs, "stone_house") != {"stone": 3, "poles": 1, "thatch": 1} or absf(Wear.mend_hours(defs, "stone_house") - 9.0) > 0.001:
		return "mending a stone house: 3 stone, a pole and a thatch, 9 hours (%s)" % [Wear.mend_inputs(defs, "stone_house")]
	if Wear.mend_inputs(defs, "well") != {"stone": 1, "poles": 1}:
		return "mending a well: a stone and a pole (%s)" % [Wear.mend_inputs(defs, "well")]
	print("  a hut: %d years; a stone house %d; a well %d. Mending a hut: %s, %.0f h; a stone house: %s, %.0f h" % [20, 60, 80,
			Wear.mend_words(defs, "hut"), Wear.mend_hours(defs, "hut"), Wear.mend_words(defs, "stone_house"), Wear.mend_hours(defs, "stone_house")])
	return ""


func old_worlds_start_sound() -> String:
	var w := _world()
	for s in w.structures:
		if s.has("condition") or Wear.condition(s) != Wear.FULL:
			return "a founded world's buildings are sound, with no condition key (%s)" % [s]
	var hut = _at(w, "hut", HUT_AT)
	if Wear.words(Wear.condition(hut)) != "sound":
		return "and say so"
	return _problems(w)


func a_hut_wears_over_years() -> String:
	var w := _world()
	var at := _open_spot(w, "stone_house")
	var sh: Dictionary = w.add_structure(defs, "stone_house", at, 0.0)
	var hut = _at(w, "hut", HUT_AT)
	var well_at := _open_spot(w, "well")
	var well: Dictionary = w.add_structure(defs, "well", well_at, 0.0)
	_wear_days(w, 600)   # ten years of fair weather
	var c_hut := Wear.condition(hut)
	var c_sh := Wear.condition(sh)
	var c_well := Wear.condition(well)
	print("  after ten fair years: the hut %d, a stone house %d, a well %d (per mille)" % [c_hut, c_sh, c_well])
	if absi(c_hut - 500) > 8 or absi(c_sh - 833) > 8 or absi(c_well - 875) > 8:
		return "a hut is half worn in ten years (500), a stone house a sixth (833), a well an eighth (875)"
	return _problems(w)


func storms_wear_faster() -> String:
	var a := _world()
	var b := _world()
	_wear_days(a, 120, "fair")
	_wear_days(b, 120, "storm")
	var ca := Wear.FULL - Wear.condition(_at(a, "hut", HUT_AT))
	var cb := Wear.FULL - Wear.condition(_at(b, "hut", HUT_AT))
	if absi(cb - 2 * ca) > 4:
		return "a stormy year wears twice a fair one (%d vs %d)" % [cb, ca]
	var c := _world()
	_wear_days(c, 120, "rain")
	var cc := Wear.FULL - Wear.condition(_at(c, "hut", HUT_AT))
	if cc <= ca or cc >= cb:
		return "rain a little more than fair (%d, %d, %d)" % [ca, cc, cb]
	return ""


func worn_buildings_keep_less_out() -> String:
	var w := _world(40, 3)   # winter, before dawn
	var hut = _at(w, "hut", HUT_AT)
	if absf(Wear.property(defs, hut, "insulation") - 12.0) > 0.001:
		return "a sound hut keeps its insulation"
	hut["condition"] = 400
	if absf(Wear.property(defs, hut, "insulation") - 10.8) > 0.01 or absf(Wear.property(defs, hut, "weatherproofing") - 27.0) > 0.01:
		return "a hut in need of repair keeps 0.9 of it (%.2f, %.2f)" % [Wear.property(defs, hut, "insulation"), Wear.property(defs, hut, "weatherproofing")]
	hut["condition"] = 200
	if Wear.property(defs, hut, "weatherproofing") != 0.0 or absf(Wear.property(defs, hut, "insulation") - 8.4) > 0.01:
		return "a failing roof leaks (weatherproofing 0) and keeps 0.7 of its warmth"
	if absf(Wear.property(defs, hut, "comfort") - 4.0) > 0.001:
		return "what else it gives is as the data says"
	# Felt warmth inside, the hearth out, sound against failing.
	hut["fuel"] = 0.0
	w.index_structures(defs)
	var pc = w.pc_entity()
	pc.pos = Vector2i(HUT_AT.x + 1, HUT_AT.y + 1)
	hut.erase("condition")
	var sound := Needs.felt_temperature(w, defs, pc)
	hut["condition"] = 100
	var failing := Needs.felt_temperature(w, defs, pc)
	print("  in the homestead hut, hearth out, before a winter dawn: %.1f C sound, %.1f C failing" % [sound, failing])
	if failing >= sound - 1.0:
		return "a failing hut is colder inside (%.1f vs %.1f)" % [failing, sound]
	# The store spoils faster.
	if absf(Wear.spoil_mult({"condition": 0}) - 1.5) > 0.001 or Wear.spoil_mult({"condition": 600}) != 1.0:
		return "a store at nothing spoils 1.5x"
	var a := _world(10, 12)
	var b := _world(10, 12)
	for x in [a, b]:
		var h = _at(x, "hut", HUT_AT)
		_empty(x, h.storage)
		_give(x, h.storage, {"berries": 10})
	_at(b, "hut", HUT_AT)["condition"] = 0
	for i in 12:
		Spoilage.tick(a, defs, 600)
		Spoilage.tick(b, defs, 600)
	var sa := float(_at(a, "hut", HUT_AT).storage[0].spoil)
	var sb := float(_at(b, "hut", HUT_AT).storage[0].spoil)
	if sb <= sa * 1.3:
		return "berries in a failing hut go off faster (%.2f vs %.2f hours)" % [sb, sa]
	# Comfort: the roof a household expects.
	var hale = _who(w, "Hale")
	if hale != null and hale.bed != null:
		var bed = w.structure_at(hale.bed)
		bed.erase("condition")
		var p1: Dictionary = Comfort.parts(w, defs, hale, Comfort.config(defs))
		bed["condition"] = 100
		var p2: Dictionary = Comfort.parts(w, defs, hale, Comfort.config(defs))
		if p2.have.has("roof") and p1.have.has("roof"):
			return "a failing roof isn't the roof they're used to (comfort)"
	return ""


# --- mending -------------------------------------------------------------------------------------

func the_player_mends() -> String:
	var w := _world(3, 9)
	var pc = w.pc_entity()
	var hut = _at(w, "hut", HUT_AT)
	hut["condition"] = 400
	var why := Commands.apply(w, defs, {"type": "mend", "structure": int(hut.id)})
	if why != "":
		return "the player lays the mend: %s" % why
	var pl = Wear.plan_on(w, int(hut.id))
	if pl == null or not pl.has("mend") or Building.missing(defs, pl) != {"poles": 2, "thatch": 3}:
		return "a mend over the hut, wanting 2 poles and 3 thatch (%s)" % [pl]
	if Commands.apply(w, defs, {"type": "mend", "structure": int(hut.id)}) == "":
		return "not twice"
	_give(w, pc.inventory, {"poles": 2, "thatch": 3})
	_beside(w, pc, hut)
	why = Commands.apply(w, defs, {"type": "build", "plan": int(pl.id)})
	if why != "" or pc.action == null or String(pc.action.type) != "build":
		return "Work on it: %s (%s)" % [why, pc.action]
	if not Building.missing(defs, pl).is_empty():
		return "the materials go in"
	for h in 8:
		_fed(pc)
		Sim.run(w, defs, Clock.HOUR)
		if Wear.plan_on(w, int(hut.id)) == null:
			print("  mended in %d hours' work" % (h + 1))
			break
	if Wear.plan_on(w, int(hut.id)) != null:
		return "six hours' work mends it (%.1f h left)" % Building.hours_left(defs, pl)
	if absi(Wear.condition(hut) - 900) > 2:   # (less a day's wear, if the day turned meanwhile)
		return "a mend puts back half: 400 -> 900 (%d)" % Wear.condition(hut)
	if not w.events.any(func(ev): return ev.kind == "mended" and int(ev.who[0]) == pc.id):
		return "recorded"
	if Inventory.count(pc.inventory, "poles") != 0 or Inventory.count(pc.inventory, "thatch") != 0:
		return "the materials went into it"
	# Mended again from 900: capped at sound as new (no key).
	hut["condition"] = 700
	Commands.apply(w, defs, {"type": "mend", "structure": int(hut.id)})
	if not _finish(w, pc, Wear.plan_on(w, int(hut.id))) or hut.has("condition"):
		return "a mend never takes it past new (the key goes: sound as an old world's)"
	return _problems(w)


func nothing_to_mend_when_sound() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hut = _at(w, "hut", HUT_AT)
	hut["condition"] = 800
	var why := Wear.mend_refusal(w, defs, pc, hut)
	if not why.contains("sound"):
		return "a sound hut: nothing to mend (%s)" % why
	var field = null
	for s in w.structures:
		if String(s.type) == "field":
			field = s
	if field != null and Wear.mend_refusal(w, defs, pc, field) == "":
		return "a field doesn't wear"
	hut["condition"] = 0
	Wear.day(w, defs)
	var ruin = Wear.structure(w, int(hut.id))
	if ruin == null or String(ruin.type) != "ruined_hut":
		return "the hut falls (%s)" % [ruin]
	if not Wear.mend_refusal(w, defs, pc, ruin).contains("can't be mended"):
		return "a ruin can't be mended: %s" % Wear.mend_refusal(w, defs, pc, ruin)
	if Dismantle.refusal(w, defs, pc, ruin, false) == "" or not Dismantle.refusal(w, defs, pc, ruin, false).contains("clear"):
		return "nor taken down: it's cleared (%s)" % Dismantle.refusal(w, defs, pc, ruin, false)
	if Building.placement_problem(w, defs, "hut", HUT_AT) == "":
		return "nor built over where it stands"
	return _problems(w)


func mending_theirs_earns_thanks() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var hut = _at(w, "hut", BRACKEN_HUT)
	hut["condition"] = 300
	var orrin = _who(w, "Orrin")
	var before: float = Social.opinion(w, orrin.id, pc.id)
	if Commands.apply(w, defs, {"type": "mend", "structure": int(hut.id)}) != "":
		return "the player may mend a Brackenford hut"
	_beside(w, pc, hut)
	if not _finish(w, pc, Wear.plan_on(w, int(hut.id))):
		return "finished"
	var after: float = Social.opinion(w, orrin.id, pc.id)
	if absf(after - before - Wear.THANKS) > 0.01:
		return "Orrin thinks %.0f the better of the player for it (%.1f -> %.1f)" % [Wear.THANKS, before, after]
	if not w.events.any(func(ev): return ev.kind == "mended" and int(ev.data.get("thanked", 0)) == 1):
		return "the thanks are recorded"
	return _problems(w)


## Live: a household lays a mend for its worst building in need, supplies it and works it,
## in the bubble and away in the hourly tier.
func a_household_mends_its_own_live() -> String:
	for near in [false, true]:
		var w := _world(5, 7)
		var pc = w.pc_entity()
		var area := Places.area(w, "brackenford")
		if near:
			pc.pos = area.get_center() + Vector2i(0, 7)
		var hut = _at(w, "hut", BRACKEN_HUT)
		hut["condition"] = 450
		var store = Places.store(w, defs, _who(w, "Orrin"), area)
		_give(w, store.storage, {"poles": 4, "thatch": 6})
		# Laid at the day's turn: here, by hand, as Wear.day does.
		Wear._households(w, defs)
		var pl = Wear.plan_on(w, int(hut.id))
		if pl == null or not pl.has("mend"):
			return "%s: the household lays a mend for the hut in need" % ("near" if near else "away")
		var done := -1
		for h in 30:
			Sim.run(w, defs, Clock.HOUR)
			_fed(pc)
			if Wear.plan_on(w, int(hut.id)) == null:
				done = h + 1
				break
		if done < 0:
			var who := _members(w, "brackenford").map(func(o): return "%s:%s" % [o.name, o.ai.get("goal", "")])
			return "%s: mended within 30 hours (%s left, missing %s; %s)" % ["near" if near else "away", Building.hours_left(defs, pl), Building.missing(defs, pl), who]
		var by := ""
		for ev in w.events:
			if ev.kind == "mended":
				by = w.entities[int(ev.who[0])].name
		print("  %s: Brackenford's hut mended in %d hours, by %s" % ["in the bubble" if near else "away", done, by])
		if Wear.condition(hut) < 900:
			return "back to sound"
		var p := _problems(w)
		if p != "":
			return p
	return ""


func the_day_step_mends() -> String:
	var w := _world(5, 9)
	var worn := []
	for place in ["homestead", "brackenford", "eastmere"]:
		for s in Places.in_area(w, Places.area(w, place)):
			if Wear.wears(defs, String(s.type)):
				s["condition"] = 450
				worn.append(s)
	Skip.begin(w, defs)
	var left := worn.size()
	var day := -1
	for d in 40:
		Chronicle.day(w, defs)
		left = worn.filter(func(s): return Wear.structure(w, int(s.id)) != null and Wear.condition(s) < Wear.MEND_AT).size()
		if left == 0:
			day = d + 1
			break
	var n := w.events.filter(func(ev): return ev.kind == "mended").size()
	print("  the day step: %d buildings in need, %d mends, all done by day %d" % [worn.size(), n, day])
	if left > 0:
		return "in 40 days the households mend all %d (still %d in need: %s)" % [worn.size(), left, worn.filter(func(s): return Wear.condition(s) < Wear.MEND_AT).map(func(s): return "%s@%s" % [s.type, s.pos])]
	return _problems(w)


## Ten years of a skip, every building starting just above the line: the households keep
## everything up, and nobody goes hungry for it.
func a_living_household_keeps_up_for_years() -> String:
	var w := _world(5, 9)
	for s in w.structures:
		if Wear.wears(defs, String(s.type)):
			s["condition"] = 520
	Skip.begin(w, defs)
	var t0 := Time.get_ticks_msec()
	var fell := {}
	var mended := {}
	var empty_at := {}   # place -> the last day nobody lived there
	# (counted each day as it comes, the day's own events: the log is thinned every ten days)
	Skip.run(w, defs, 10 * 60, func(_d = 0):
		for place in ["homestead", "brackenford", "eastmere", "hermitage"]:
			if _members(w, place).is_empty():
				empty_at[place] = int(w.time / 86400)
		var i := w.events.size() - 1
		while i >= 0 and int(w.events[i].t) >= w.time:
			var ev: Dictionary = w.events[i]
			i -= 1
			# (1.1: only while someone lives there: a small household may move away a while and another come;
			# 1.3.2: and has for half a month: a rack left standing empty for months may fall the day they come)
			var fp := String(ev.data.get("place", ""))
			if ev.kind == "fell" and not _members(w, fp).is_empty() and int(w.time / 86400) - int(empty_at.get(fp, -1000)) >= SETTLED_DAYS:
				fell[fp] = int(fell.get(fp, 0)) + 1
			if ev.kind == "mended":
				var hp := Places.home_id(w, w.entities[int(ev.who[0])])
				mended[hp] = int(mended.get(hp, 0)) + 1)
	var starved := w.obituaries.filter(func(o): return String(o.get("cause", "")) == "food").size()
	var lived := {}
	for place in ["homestead", "brackenford", "eastmere", "hermitage"]:
		lived[place] = _members(w, place).size()
	print("  ten years in %.0f s: mends by home %s; fallen %s; living %s; starved %d" % [(Time.get_ticks_msec() - t0) / 1000.0, mended, fell, lived, starved])
	for place in lived:
		if int(lived[place]) > 0 and int(fell.get(place, 0)) > 0:
			return "%s, lived in, let %d buildings fall" % [place, int(fell[place])]
	if int(mended.get("homestead", 0)) == 0:
		return "the homestead mended its buildings"
	return _problems(w)


# --- ruin ------------------------------------------------------------------------------------------

func a_building_falls_to_ruin() -> String:
	var w := _world()
	var hut = _at(w, "hut", BRACKEN_HUT)
	var hid := int(hut.id)
	var rect := Rect2i(BRACKEN_HUT, Vector2i(3, 3))
	var sleepers := w.living_people().filter(func(o): return o.bed != null and rect.has_point(o.bed))
	if sleepers.is_empty():
		return "someone sleeps in the Brackenford hut (for the test)"
	_empty(w, hut.storage)
	_give(w, hut.storage, {"berries": 12, "coin": 5, "stone": 4, "iron": 2, "knife": 1, "barley_seed": 6, "dried_meat": 3})
	hut["fuel"] = 5.0
	# A mend that never got finished: what was brought for it lies in the rubble.
	hut["condition"] = 300
	Wear.lay_mend(w, defs, sleepers[0], hut)
	var pl = Wear.plan_on(w, hid)
	_give(w, sleepers[0].inventory, {"poles": 2})
	_beside(w, sleepers[0], hut)
	Building.deliver(w, defs, sleepers[0], pl)
	hut["condition"] = 0
	w.weather["sky"] = "fair"
	Wear.day(w, defs)
	var r = Wear.structure(w, hid)
	if r == null or String(r.type) != "ruined_hut" or String(r.get("was", "")) != "hut" or r.has("storage") or r.has("fuel") or r.has("condition"):
		return "the hut is a ruined hut where it stood, its id kept, no store, no fire (%s)" % [r]
	if Wear.plan_on(w, hid) != null:
		return "the mend lapses"
	for o in sleepers:
		if o.bed != null and rect.has_point(o.bed):
			return "%s lost their bed there" % o.name
	var left: Array = Wear.left_in(r)
	for st in left:
		if defs.get_def("items", String(st.item)).has("spoilage"):
			return "nothing that spoils survives (%s)" % st.item
	if not left.any(func(st): return String(st.item) == "poles" and int(st.qty) == 2):
		return "the poles brought for the mend lie in the ruin (%s)" % [left]
	var ev: Array = w.events.filter(func(e): return e.kind == "fell")
	if ev.is_empty() or not ev[0].data.lost.has("berries") or not ev[0].data.lost.has("dried_meat"):
		return "the fall is recorded, the food lost (%s)" % [ev]
	print("  fell: lost %s; under the rubble %s" % [ev[0].data.lost, left.map(func(st): return "%d %s" % [st.qty, st.item])])
	if EventText.sentence(ev[0], w, defs) == "":
		return "in words"
	# The next day they find beds elsewhere, or a hut is planned.
	Places.settle_beds(w, defs, _members(w, "brackenford"), Places.area(w, "brackenford"))
	return _problems(w)


func about_four_in_ten_things_survive() -> String:
	var w := _world()
	var at := _open_spot(w, "hut")
	var kept := 0
	var all := 0
	for round in 30:
		var hut: Dictionary = w.add_structure(defs, "hut", at, 0.0)
		_give(w, hut.storage, {"coin": 1, "stone": 1, "iron": 1, "knife": 1, "axe": 1, "club": 1, "poles": 1, "iron_ore": 1, "charcoal": 1, "hide": 1})
		hut["condition"] = 0
		Wear.day(w, defs)
		var r = Wear.structure(w, int(hut.id))
		kept += Wear.left_in(r).size()
		all += 10
		for st in Wear.left_in(r):
			w.ledger_change(String(st.item), -int(st.qty))
		w.structures.erase(r)
		w.index_structures(defs)
	print("  %d of %d stacks survived the fall (%.0f%%)" % [kept, all, 100.0 * kept / all])
	if absf(float(kept) / all - Wear.SURVIVE) > 0.1:
		return "about %d%% survive" % int(Wear.SURVIVE * 100)
	return _problems(w)


func a_pen_rots_away_and_stays_gone() -> String:
	var w := _world()
	var pen = null
	for s in Places.in_area(w, Places.area(w, "brackenford")):
		if String(s.type) == "pen":
			pen = s
	if pen == null:
		return "Brackenford has a pen"
	var at := Vector2i(int(pen.pos[0]), int(pen.pos[1]))
	var animals := w.entity_ids().filter(func(id): return w.entities[id].kind == "animal").size()
	pen["condition"] = 0
	Wear.day(w, defs)
	if _at(w, "pen", at) != null or w.structure_at(at) != null:
		return "a pen at nothing rots away: nothing is left of it"
	if not Dismantle.was_taken_down(w, "pen", at):
		return "remembered as down"
	if w.entity_ids().filter(func(id): return w.entities[id].kind == "animal").size() != animals:
		return "the goats are still there (loose)"
	var w2 := _reload(w)
	if _at(w2, "pen", at) != null:
		return "the map doesn't put it back on load"
	return _problems(w2)


func searching_what_it_kept() -> String:
	var w := _world(3, 9)
	var pc = w.pc_entity()
	var hut = _at(w, "hut", BRACKEN_HUT)
	_empty(w, hut.storage)
	_give(w, hut.storage, {"coin": 5, "knife": 1})
	hut["condition"] = 0
	# (the chance of each stack: draw until both survive, for the test)
	var r = null
	for tries in 50:
		var t := _world(3, 9)
		var h = _at(t, "hut", BRACKEN_HUT)
		_empty(t, h.storage)
		_give(t, h.storage, {"coin": 5, "knife": 1})
		h["condition"] = 0
		t.rng.seed = tries
		Wear.day(t, defs)
		var rr = Wear.structure(t, int(h.id))
		if Wear.left_in(rr).size() == 2:
			w = t
			r = rr
			break
	if r == null:
		return "a fall where both survive (for the test)"
	pc = w.pc_entity()
	_beside(w, pc, r)
	var got := []
	for i in 3:
		_fed(pc)
		var why := Commands.apply(w, defs, {"type": "work", "process": "search_ruin"})
		if i == 2:
			if why == "" or not why.contains("Nothing worth having"):
				return "a third search finds nothing left (%s)" % why
			break
		if why != "":
			return "search %d: %s" % [i + 1, why]
		Sim.run(w, defs, 2 * Clock.HOUR + 60)
		got.append([Inventory.count(pc.inventory, "coin"), Inventory.count(pc.inventory, "knife")])
	if got != [[5, 0], [5, 1]]:
		return "a search a stack: the coin, then the knife (%s)" % [got]
	if not Ruins.picked_over(defs, r) or r.has("left"):
		return "then it's picked over"
	return _problems(w)


func clearing_is_long_and_gives_nothing() -> String:
	var w := _world(3, 9)
	var pc = w.pc_entity()
	var hut = _at(w, "hut", HUT_AT)
	_empty(w, hut.storage)
	hut["condition"] = 0
	Wear.day(w, defs)
	var r = Wear.structure(w, int(hut.id))
	if r == null or String(r.type) != "ruined_hut":
		return "a ruin to clear"
	r["left"] = [{"item": "stone", "qty": 3, "spoil": 0.0}]
	w.ledger_change("stone", 3)
	var counts := Invariants.count_items(w)
	if Commands.apply(w, defs, {"type": "clear_ruin", "structure": int(r.id)}) != "":
		return "the player lays the clearing"
	var pl = Wear.plan_on(w, int(r.id))
	if pl == null or not pl.has("clear") or not Building.missing(defs, pl).is_empty() or absf(Building.labour_of(defs, pl) - 60.0) > 0.01:
		return "a clearing: no materials, 60 hours (a hut's labour) (%s)" % [pl]
	if Commands.apply(w, defs, {"type": "mend", "structure": int(r.id)}) == "" or Commands.apply(w, defs, {"type": "clear_ruin", "structure": int(r.id)}) == "":
		return "not mended, nor cleared twice"
	_beside(w, pc, r)
	if Commands.apply(w, defs, {"type": "build", "plan": int(pl.id)}) != "":
		return "worked like a plan"
	pc.action = null
	var cap := Needs.capacity(defs, pc)
	if Building.add_labour(w, defs, pc, pl, int(59.0 * Clock.HOUR / cap)):
		return "59 hours isn't enough"
	if Wear.structure(w, int(r.id)) == null:
		return "still there at 59 hours"
	if not Building.add_labour(w, defs, pc, pl, int(2.0 * Clock.HOUR / cap)):
		return "60 hours clears it"
	if Wear.structure(w, int(r.id)) != null:
		return "gone"
	for dy in 3:
		for dx in 3:
			var p := HUT_AT + Vector2i(dx, dy)
			var s = w.structure_at(p)
			if s != null and not bool(defs.get_def("structures", String(s.type)).get("loose", false)):
				return "the ground is clear (%s at %s)" % [s.type, p]
	if Invariants.count_items(w) != counts:
		return "nothing comes of it: what was under the rubble is in a pile, nothing more (%s vs %s)" % [Invariants.count_items(w), counts]
	var pile = Commands.pile_at(w, defs, HUT_AT)
	if pile == null or Inventory.count(pile.storage, "stone") != 3:
		return "what was still under it lies in a pile"
	if not w.events.any(func(ev): return ev.kind == "cleared"):
		return "recorded"
	return _problems(w)


func sites_stand_plain_ruins_once_searched() -> String:
	var w := _world()
	var pc = w.pc_entity()
	var site = null
	var plain = null
	for s in w.structures:
		if String(s.type) == "old_mill":
			site = s
		if String(s.type) == "ruin" and plain == null:
			plain = s
	if site == null or plain == null:
		return "the map has an old mill and plain ruins"
	if not Wear.clear_refusal(w, defs, pc, site).contains("older than"):
		return "a named site isn't the player's to clear: %s" % Wear.clear_refusal(w, defs, pc, site)
	if not Wear.clear_refusal(w, defs, pc, plain).contains("Search it first"):
		return "a plain ruin, once searched: %s" % Wear.clear_refusal(w, defs, pc, plain)
	plain["searched"] = 3
	if Wear.lay_clear(w, defs, pc, plain) != "":
		return "picked over, it can be cleared"
	var pl = Wear.plan_on(w, int(plain.id))
	if absf(Building.labour_of(defs, pl) - 80.0) > 0.01:
		return "80 hours for one of the old ruins"
	var at := Vector2i(int(plain.pos[0]), int(plain.pos[1]))
	_beside(w, pc, plain)
	Building.add_labour(w, defs, pc, pl, int(81.0 * Clock.HOUR / Needs.capacity(defs, pc)))
	if _at(w, "ruin", at) != null:
		return "cleared"
	var w2 := _reload(w)
	if _at(w2, "ruin", at) != null:
		return "and the map doesn't put it back on load"
	return _problems(w2)


func villagers_clear_a_ruin_when_they_need_the_ground() -> String:
	var w := _world()
	var maud = _who(w, "Maud")
	var area := Places.area(w, "hermitage")
	# A fallen hut at the hermitage, and every other free tile there taken with something.
	var rat := Vector2i(-1, -1)
	for y in range(area.position.y + 1, area.end.y - 3):
		for x in range(area.position.x + 1, area.end.x - 3):
			if rat.x < 0 and Building.placement_problem(w, defs, "hut", Vector2i(x, y)) == "":
				rat = Vector2i(x, y)
	if rat.x < 0:
		return "room for a ruin at the hermitage (for the test)"
	var ruin: Dictionary = w.add_structure(defs, "ruined_hut", rat, 0.0)
	ruin["was"] = "hut"
	for y in range(area.position.y - 6, area.end.y + 6):
		for x in range(area.position.x - 6, area.end.x + 6):
			var p := Vector2i(x, y)
			if w.map.walkable(p) and w.structure_at(p) == null:
				w.add_structure(defs, "campfire", p, 0.0, false)
	w.index_structures(defs)
	Priorities._cache.clear()
	if Priorities.site_for(w, defs, area, "hut").x >= 0:
		return "no room for a hut at the hermitage now (for the test)"
	var why := Priorities.plan(w, defs, maud, "hut")
	var pl = Wear.plan_on(w, int(ruin.id))
	if why != "" or pl == null or not pl.has("clear"):
		return "with no room for the hut she wants, Maud clears the ruin first (%s, %s)" % [why, pl]
	if Priorities.home_plan(w, defs, area) != pl:
		return "it's the household's plan to work"
	return ""


func a_dead_village_falls_to_ruin() -> String:
	var w := _world()
	for o in _members(w, "brackenford"):
		Needs.die(w, defs, o, "wounds")
	var area := Places.area(w, "brackenford")
	var before := {}
	for s in Places.in_area(w, area):
		before[String(s.type)] = int(before.get(String(s.type), 0)) + 1
	_wear_days(w, 25 * 60, "fair")   # twenty-five years, nobody there to mend a thing
	var after := {}
	for s in Places.in_area(w, area):
		after[String(s.type)] = int(after.get(String(s.type), 0)) + 1
	print("  Brackenford, abandoned 25 years: %s -> %s" % [before, after])
	if int(after.get("hut", 0)) != 0 or int(after.get("ruined_hut", 0)) != int(before.get("hut", 0)):
		return "every hut a ruin"
	if int(after.get("pen", 0)) != 0 or int(after.get("drying_rack", 0)) != 0:
		return "the pen and the rack rotted away"
	# 0.98 (empty_wear): nobody living there, all of it wears up to four times as fast, so in 25
	# years even the forge (40 years lived in) and the well (80) have fallen
	if int(after.get("forge", 0)) != 0 or int(after.get("well", 0)) != 0:
		return "a quarter century empty, the forge and the well fall too (empty villages wear faster)"
	if Newcomer.stands_empty(w, defs, "brackenford"):
		return "a ruined village can't be settled: no bed stands"
	var pc = w.pc_entity()
	pc.pos = area.get_center()
	if not Newcomer.settle_refusal(w, defs, pc).contains("no bed"):
		return "Settle here says why not: %s" % Newcomer.settle_refusal(w, defs, pc)
	var Far = load("res://sim/systems/far.gd")
	if "brackenford" in Far._stops(w, defs, Vector2i(383, 123)):
		return "traders pass it by"
	# The rest of the world goes on around it, a few days of a skip.
	Skip.begin(w, defs)
	for d in 4:
		Chronicle.day(w, defs)
	return _problems(w)


# --- saves -----------------------------------------------------------------------------------------

func wear_and_ruin_survive_a_reload() -> String:
	var w := _world(3, 9)
	var pc = w.pc_entity()
	var hut = _at(w, "hut", HUT_AT)
	hut["condition"] = 437
	Commands.apply(w, defs, {"type": "mend", "structure": int(hut.id)})
	var mend = Wear.plan_on(w, int(hut.id))
	_give(w, pc.inventory, {"poles": 2})
	_beside(w, pc, hut)
	Building.deliver(w, defs, pc, mend)
	Building.add_labour(w, defs, pc, mend, 2 * Clock.HOUR)
	var bh = _at(w, "hut", BRACKEN_HUT)
	_empty(w, bh.storage)
	_give(w, bh.storage, {"coin": 4})
	bh["condition"] = 0
	bh["kept"] = {}   # (a key set late: written in the codec's order all the same)
	w.weather["dry"] = int(w.weather.get("dry", 0))   # (as Weather.update keeps it: the reload writes it)
	w.weather["sky"] = "fair"
	Wear.day(w, defs)
	var r = Wear.structure(w, int(bh.id))
	if r == null or String(r.type) != "ruined_hut":
		return "a ruin for the test"
	if Wear.left_in(r).is_empty():
		r["left"] = [{"item": "coin", "qty": 4, "spoil": 0.0}]
		w.ledger_change("coin", 4)
	var w2 := _reload(w)
	if _save_text(w2) != _save_text(w):
		return "a world with worn buildings, a mend half done and a ruin saves the same reloaded: %s" % _diff(_save_text(w), _save_text(w2))
	var r2 = Wear.structure(w2, int(r.id))
	if String(r2.get("was", "")) != "hut" or Wear.left_in(r2).size() != Wear.left_in(r).size() or Wear.condition(_at(w2, "hut", HUT_AT)) != Wear.condition(hut):
		return "the ruin and the wear reload as they were"
	var m2 = Wear.plan_on(w2, int(hut.id))
	if m2 == null or not m2.has("mend") or absf(Building.hours_left(defs, m2) - Building.hours_left(defs, mend)) > 0.001:
		return "the mend reloads"
	Wear.lay_clear(w2, defs, w2.pc_entity(), r2)
	Wear.lay_clear(w, defs, pc, r)
	for x in [w, w2]:
		Sim.run(x, defs, 26 * Clock.HOUR)   # over a day's turn: wear, the households' day
	if _save_text(w2) != _save_text(w):
		return "and goes on exactly as the world it was saved from"
	return _problems(w2)


# --- words -----------------------------------------------------------------------------------------

func the_chore_board_says_what_wants_mending() -> String:
	var w := _world(3, 9)
	var hut = _at(w, "hut", HUT_AT)
	hut["condition"] = 400
	var now: Array = ChoreList.now(w, defs, "homestead").filter(func(c): return String(c.id) == "mend:%d" % int(hut.id))
	if now.is_empty() or not String(now[0].text).contains("Mend the hut (in need of repair): 2 poles and 3 thatch, 6 hours of work"):
		return "the board says what mending the hut takes (%s)" % [now]
	var hale0 = _who(w, "Hale")
	var o0: Dictionary = ChoreList.option_for(w, defs, hale0, "mend:%d" % int(hut.id), [], Places.area(w, "homestead"), null, {"keys": {}, "targets": {}})
	if String(o0.get("name", "")) != "plan_build" or not bool(o0.get("mend", false)):
		return "asked before it's laid, Hale lays the mend (%s)" % [o0]
	Wear._households(w, defs)
	var pl = Wear.plan_on(w, int(hut.id))
	if pl == null:
		return "the household lays it (Hale and Tamsin live there)"
	now = ChoreList.now(w, defs, "homestead").filter(func(c): return String(c.id) == "mend:%d" % int(hut.id))
	if now.is_empty() or not String(now[0].text).contains("still needs 2 poles and 3 thatch"):
		return "then what it still needs (%s)" % [now]
	var rows: Array = Chores.rows(w, defs, "homestead")
	if not rows.any(func(r): return String(r[1]).begins_with("Mend the hut")):
		return "on the board"
	var hale = _who(w, "Hale")
	var store = Places.store(w, defs, hale, Places.area(w, "homestead"))
	_give(w, store.storage, {"poles": 2, "thatch": 3})
	var o: Dictionary = ChoreList.option_for(w, defs, hale, "mend:%d" % int(hut.id), [], Places.area(w, "homestead"), store, {"keys": {}, "targets": {}})
	if String(o.get("name", "")) != "supply_plan":
		return "asked, Hale brings what it needs (%s)" % [o]
	return ""


func the_words() -> String:
	if Wear.words(800) != "sound" or Wear.words(600) != "weathered" or Wear.words(300) != "in need of repair" or Wear.words(100) != "failing":
		return "sound, weathered, in need of repair, failing"
	var w := _world()
	var hut = _at(w, "hut", HUT_AT)
	hut["condition"] = 500
	if Wear.time_left_words(defs, hut) != "about 10 years" or Wear.condition_words(hut) != "Weathered (50%)":
		return "%s; %s" % [Wear.time_left_words(defs, hut), Wear.condition_words(hut)]
	return ""


func playtest_world_wears_on() -> String:
	var w := _export()
	if w == null:
		print("  (no export at %s: skipped)" % EXPORT_6132)
		return ""
	for s in w.structures:
		if s.has("condition"):
			return "a 0.46 world's buildings are sound as they load"
	var t0 := Time.get_ticks_msec()
	_wear_days(w, 60, "fair")   # a year
	var worst := Wear.FULL
	for s in w.structures:
		if String(s.type) in ["hut", "stone_house"]:
			worst = mini(worst, Wear.condition(s))
	print("  the player's world a year on (wear alone, %d ms): the most worn %d (%s)" % [Time.get_ticks_msec() - t0, worst, Wear.words(worst)])
	if worst < 940:
		return "a year wears a hut by a twentieth"
	var w2 := _reload(w)
	if _save_text(w2) != _save_text(w):
		return "reloads the same: %s" % _diff(_save_text(w), _save_text(w2))
	return _problems(w2)


## Where two saved forms part ways, a little either side.
func _diff(a: String, b: String) -> String:
	var n := mini(a.length(), b.length())
	for i in n:
		if a[i] != b[i]:
			return "at %d: ...%s... vs ...%s..." % [i, a.substr(maxi(0, i - 160), 260), b.substr(maxi(0, i - 160), 260)]
	return "lengths %d, %d" % [a.length(), b.length()]
