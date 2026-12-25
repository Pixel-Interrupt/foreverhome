extends SceneTree
## 0.62: polish, the simulation's half (the screen's: tools/ui_polish062_check.gd).
##  7. an offer declined three times running is put to rest (systems/offers.gd; check_offers has
##     the rules on a new world): on the player's world, the lessons turned down day after day
##     (Bree's animal handling, Tamsin's farming) are counted from the log, and the next refusal
##     puts them to rest.
##  8. a palisade runs either way: palisade_ns is the palisade turned (footprint 1 x 3, `turned`),
##     placed and raised north-south, a stretch of wall at home like the east-west one; the
##     palisades already standing in a world stay as they were.
##   godot --headless --path game --script res://tools/check_polish062.gd -- [--playtest /abs/export205.json]
## Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Places := preload("res://sim/systems/places.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Offers := preload("res://sim/systems/offers.gd")
const Almanac := preload("res://sim/systems/almanac.gd")
const Store := preload("res://sim/save/store.gd")
const Lazy := preload("res://sim/core/lazy.gd")
const Args := preload("res://tools/args.gd")

var defs: Defs
var playtest := ""


func _initialize() -> void:
	var args := Args.parse()
	playtest = String(args.get("playtest", ""))
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	Lazy.warm()
	var failed := 0
	for n in ["the_turned_palisade_is_the_palisade", "a_palisade_runs_north_south", "both_ways_are_walls_at_home",
			"playtest_palisades_stand_as_they_were", "playtest_lessons_turned_down_go_to_rest"]:
		var why: String = call(n)
		print("%s %s%s" % ["PASS" if why == "" else "FAIL", n, "" if why == "" else ": " + why])
		if why != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world(p_seed := 7) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	w.checks = true
	return w


func _playtest() -> World:
	if playtest == "" or not FileAccess.file_exists(playtest):
		return null
	var r := Store.read_world_file(playtest, defs)
	var w: World = r.world
	if w != null:
		w._defs = defs
	return w


## A tile in `area` where `type` could be placed ("" from placement_problem), or (-1, -1).
func _site(w: World, type: String, area: Rect2i) -> Vector2i:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if Building.placement_problem(w, defs, type, Vector2i(x, y)) == "":
				return Vector2i(x, y)
	return Vector2i(-1, -1)


# --- 8 -----------------------------------------------------------------------------------------

func the_turned_palisade_is_the_palisade() -> String:
	if not defs.has("structures", "palisade_ns"):
		return "no north-south palisade in the data"
	var ew: Dictionary = defs.get_def("structures", "palisade")
	var ns: Dictionary = defs.get_def("structures", "palisade_ns")
	if String(ns.get("turned", "")) != "palisade" or Array(ns.footprint) != [1, 3] or Array(ew.footprint) != [3, 1]:
		return "palisade_ns should be the palisade turned: footprint %s, turned '%s'" % [ns.footprint, ns.get("turned", "")]
	for k in ["build", "effects", "properties", "wear", "label"]:
		if str(ns.get(k)) != str(ew.get(k)):
			return "the turned palisade's %s differs: %s against %s" % [k, ns.get(k), ew.get(k)]
	if "structure:palisade_ns" in Almanac.all_keys(defs) or not "structure:palisade" in Almanac.all_keys(defs):
		return "the almanac has one entry for the palisade, either way it runs"
	return ""


func a_palisade_runs_north_south() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var home := Places.home_area(w, pc)
	var at := _site(w, "palisade_ns", home.grow(6))
	if at.x < 0:
		return "nowhere about home to set a north-south palisade"
	var n := w.plans.size()
	var err := Commands.apply(w, defs, {"type": "place_plan", "structure": "palisade_ns", "x": at.x, "y": at.y})
	if err != "" or w.plans.size() != n + 1:
		return "placing it: %s" % err
	var pl: Dictionary = w.plans[-1]
	for dy in 3:
		if Building.plan_at(w, defs, at + Vector2i(0, dy)) != pl:
			return "the plan should cover three tiles running south from %s (not %s)" % [at, at + Vector2i(0, dy)]
	if Building.plan_at(w, defs, at + Vector2i(1, 0)) == pl:
		return "a north-south plan is one tile wide"
	# raised: a stretch of wall on those three tiles, one wide
	w.plans.erase(pl)
	var s := w.add_structure(defs, "palisade_ns", at)
	for dy in 3:
		if w.structure_at(at + Vector2i(0, dy)) != s:
			return "the palisade should stand on %s" % (at + Vector2i(0, dy))
	if w.structure_at(at + Vector2i(1, 0)) == s or w.structure_at(at + Vector2i(0, 3)) == s:
		return "and nowhere else"
	# a north-south one beside the east-west one: they don't overlap
	var why := Building.placement_problem(w, defs, "palisade", at + Vector2i(-1, 1))
	if why == "":
		return "an east-west palisade across the north-south one should be refused"
	print("  north-south palisade at %s; an east-west one across it: '%s'" % [at, why])
	return ""


func both_ways_are_walls_at_home() -> String:
	var w := _world()
	var pc := w.pc_entity()
	var place := Places.home_id(w, pc)
	var area := Places.area(w, place)
	var each := float(defs.get_def("structures", "palisade").effects.defence)
	var ew := _site(w, "palisade", area)
	if ew.x < 0:
		return "no room for a palisade at home"
	w.add_structure(defs, "palisade", ew)
	var ns := _site(w, "palisade_ns", area)
	if ns.x < 0:
		return "no room for a north-south palisade at home"
	w.add_structure(defs, "palisade_ns", ns)
	var walls := Trouble.walls(w, defs, place)
	var counted := Buildings.at_home(w, defs, area, "defence").size()
	if counted != 2 or not is_equal_approx(walls, minf(2.0 * each, float(Trouble.cfg(defs).clash.wall_most))):
		return "both stretches count as walls at home: %d counted, walls %.2f" % [counted, walls]
	if not is_equal_approx(Trouble.deterrence(w, defs, place), 2.0 * float(defs.get_def("structures", "palisade").effects.deter)):
		return "and both keep bands away: deter %.2f" % Trouble.deterrence(w, defs, place)
	return ""


func playtest_palisades_stand_as_they_were() -> String:
	var w := _playtest()
	if w == null:
		print("  (no world given: --playtest)")
		return ""
	var n := 0
	for s in w.structures:
		if String(s.type) != "palisade":
			continue
		n += 1
		for dx in 3:
			var p := Vector2i(int(s.pos[0]) + dx, int(s.pos[1]))
			var at = w.structure_at(p)
			# (0.95: walls keep everyone out, so an older world's palisade gains a gate where its
			# village's way out runs: a gate standing on the palisade's tile is the palisade still)
			if at != s and not (at != null and String(at.type).ends_with("_gate")):
				return "the palisade at %s should still stand on %s" % [s.pos, p]
		if w.structure_at(Vector2i(int(s.pos[0]), int(s.pos[1]) + 1)) == s:
			return "an old palisade still runs east-west (%s)" % [s.pos]
	print("  %d palisades stand as they were" % n)
	return ""


# --- 7 -----------------------------------------------------------------------------------------

func _who(w: World, name: String):
	for e in w.living_people():
		if e.name == name:
			return e
	return null


func playtest_lessons_turned_down_go_to_rest() -> String:
	var w := _playtest()
	if w == null:
		print("  (no world given: --playtest)")
		return ""
	var pc := w.pc_entity()
	var seen := 0
	for pair in [["Bree", "animal_handling"], ["Tamsin", "farming"]]:
		var e = _who(w, String(pair[0]))
		if e == null:
			continue
		var k := "teach:" + String(pair[1])
		var row := Offers.declined_row(w, pc.id, e.id, k)
		print("  %s's %s: turned down %d times running" % [e.name, String(pair[1]).replace("_", " "), row])
		if row < Offers.DECLINED_ROW:
			return "%s's lesson was turned down day after day: the log should count it (%d)" % [e.name, row]
		if Offers.resting(w, e, k):
			return "nothing is at rest before 0.62's first refusal"
		pc.ai.erase("offer")
		Offers.make(w, defs, e, {"what": "teach", "skill": String(pair[1])})
		Commands.apply(w, defs, {"type": "answer", "accept": false})
		if not Offers.resting(w, e, k):
			return "turned down once more, %s's lesson should be put to rest" % e.name
		w.time += Offers.COOLDOWN
		if Offers.candidates(w, defs, e).any(func(o): return String(o.get("skill", "")) == String(pair[1])):
			return "%s shouldn't offer it again for a while" % e.name
		seen += 1
	if seen == 0:
		print("  (neither Bree nor Tamsin is in this world)")
	return ""
