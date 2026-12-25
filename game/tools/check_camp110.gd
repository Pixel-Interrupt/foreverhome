extends SceneTree
## 1.1 camp_no_border (the designer: "Tents, campfires, and other such buildings don't expand a
## village's borders or give reputation for building them"): `makeshift` on a structure's
## definition (Places.makeshift). A makeshift thing grows no village's ground, is no kind of
## building for Culture's draw (so no influence), and raising one makes nobody a name (Repute),
## earns no household's thanks (Kindness.built_for), and is no building raised (Legacy, Nature, nor a
## life goal of building: Purpose's `built_count`).
## A drying rack beside it is the control: it still does all of those. tests/test_camp110.py runs it.
##   godot --headless --path game --script res://tools/check_camp110.gd [-- --only <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Places := preload("res://sim/systems/places.gd")
const Culture := preload("res://sim/systems/culture.gd")
const Repute := preload("res://sim/systems/repute.gd")
const Kindness := preload("res://sim/systems/kindness.gd")
const Social := preload("res://sim/systems/social.gd")
const Legacy := preload("res://sim/systems/legacy.gd")
const Clock := preload("res://sim/core/clock.gd")
const Building := preload("res://sim/systems/building.gd")

const CAMP := ["tent", "campfire", "lean_to", "camp", "standing_torch", "nest"]
const BUILDINGS := ["hut", "drying_rack", "storehouse", "well"]

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["camp_things_are_makeshift_in_the_data", "a_campfire_grows_no_ground_a_rack_does",
			"a_tent_or_lean_to_is_no_kind_of_building", "a_campfire_makes_no_name_a_rack_does",
			"no_thanks_for_a_campfire", "a_campfire_is_no_building_raised", "a_campfire_counts_for_no_life_goal"]:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, "2026-01-01T00:00:00Z")
	w._defs = defs
	return w


func camp_things_are_makeshift_in_the_data() -> String:
	for t in CAMP:
		if not bool(defs.get_def("structures", t).get("makeshift", false)):
			return "%s isn't makeshift" % t
	for t in BUILDINGS:
		if bool(defs.get_def("structures", t).get("makeshift", false)):
			return "%s is makeshift" % t
	return ""


## One structure of `type` a tile past the homestead's area: how far the area reaches after.
func _area_with(type: String) -> Rect2i:
	var w := _world()
	Places.grow_areas(w, defs)
	var a := Places.area(w, "homestead")
	w.add_structure(defs, type, Vector2i(a.end.x + 1, a.position.y + a.size.y / 2))
	Places.grow_areas(w, defs)
	return Places.area(w, "homestead")


func a_campfire_grows_no_ground_a_rack_does() -> String:
	var w := _world()
	Places.grow_areas(w, defs)
	var before := Places.area(w, "homestead")
	for t in ["campfire", "tent", "lean_to", "standing_torch"]:
		var a := _area_with(t)
		if a != before:
			return "a %s grew the homestead's ground %s -> %s" % [t, before, a]
	var rack := _area_with("drying_rack")
	if rack == before:
		return "a drying rack beside it didn't grow it (the control)"
	return ""


func a_tent_or_lean_to_is_no_kind_of_building() -> String:
	var w := _world()
	var area := Rect2i(0, 0, 4, 4)
	var counts: Array = Culture.ground_counts(w, defs, [{"type": "campfire"}, {"type": "lean_to"}, {"type": "tent"}, {"type": "standing_torch"}], area)
	if int(counts[0]) != 0:
		return "camp things counted as %d kinds of building" % int(counts[0])
	counts = Culture.ground_counts(w, defs, [{"type": "campfire"}, {"type": "drying_rack"}], area)
	if int(counts[0]) != 1:
		return "a drying rack and a campfire: %d kinds (want 1)" % int(counts[0])
	return ""


## The player built `type` for Brackenford: their name as a helper after.
func _helper_after(type: String) -> float:
	var w := _world()
	var pc = w.entities[w.pc]
	var ev := {"kind": "built", "who": [pc.id], "t": w.time,
			"data": {"structure": -1, "type": type, "place": "brackenford", "x": 200, "y": 120}}
	Repute.from_event(w, defs, ev)
	return Repute.strength(w, defs, pc, "helper")


func a_campfire_makes_no_name_a_rack_does() -> String:
	for t in ["campfire", "tent", "lean_to"]:
		var n := _helper_after(t)
		if n > 0.0:
			return "building a %s for Brackenford made a helper's name (%.2f)" % [t, n]
	if _helper_after("drying_rack") <= 0.0:
		return "a drying rack for Brackenford made no name (the control)"
	return ""


## The player raised `type` at Brackenford with four hours' work: how much better its people think of them.
func _thanks_for(type: String) -> float:
	var w := _world()
	var pc = w.entities[w.pc]
	var a := Places.area(w, "brackenford")
	var plan := {"type": type, "pos": [a.position.x + 1, a.position.y + 1], "hands": {str(pc.id): [4.0 * Clock.HOUR, 0.0]}}
	var members: Array = Places.members(w, "brackenford")
	if members.is_empty():
		return -1.0
	var before := Social.opinion(w, members[0].id, pc.id)
	Kindness.built_for(w, defs, pc, plan, {})
	return Social.opinion(w, members[0].id, pc.id) - before


func no_thanks_for_a_campfire() -> String:
	for t in ["campfire", "lean_to"]:
		var by := _thanks_for(t)
		if by != 0.0:
			return "Brackenford thought %.1f better of the player for a %s" % [by, t]
	if _thanks_for("drying_rack") <= 0.0:
		return "no thanks for a drying rack (the control)"
	return ""


func a_campfire_is_no_building_raised() -> String:
	for t in CAMP:
		if Legacy.counts_as_building(defs, t):
			return "a %s counts as a building raised" % t
	if Legacy.counts_as_building(defs, "lean_to"):
		return "a lean-to counts"
	if not Legacy.counts_as_building(defs, "drying_rack"):
		return "a drying rack doesn't (the control)"
	return ""


## The player raises `type` beside the homestead, labour to the end: how far their life goal's
## count of buildings went up.
func _counted(type: String) -> int:
	var w := _world()
	var pc = w.entities[w.pc]
	var a := Places.area(w, "homestead")
	var plan := {"id": w.new_id(), "type": type, "pos": [a.end.x + 2, a.position.y + a.size.y / 2], "delivered": {}, "labour": 0.0}
	w.plans.append(plan)
	var before := int(pc.ai.get("built_count", 0))
	for k in 200:
		if Building.add_labour(w, defs, pc, plan, Clock.HOUR):
			return int(pc.ai.get("built_count", 0)) - before
	return -1


func a_campfire_counts_for_no_life_goal() -> String:
	for t in ["campfire", "standing_torch"]:
		var n := _counted(t)
		if n != 0:
			return "a %s counted %d toward a life goal of building" % [t, n]
	if _counted("drying_rack") != 1:
		return "a drying rack didn't count (the control)"
	return ""
