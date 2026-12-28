extends SceneTree
## 1.3 (skill_pace_retrofit; the designer, of two: "Lift them once"): an older world's villagers are
## raised once to the skills a newly made villager of their age would have (sim/systems/age_skills.gd):
##  - a made map's villagers given the old flat levels are raised, the head to the head's level;
##  - nobody is lowered, the player is left alone, and it happens once (stamped);
##  - a world founded in 1.3 is only stamped, so nothing of it changes.
## tests/test_ageskills130.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".
##   godot --headless --path game --script res://tools/check_ageskills130.gd [-- <name> ...]

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Places := preload("res://sim/systems/places.gd")
const Pacts := preload("res://sim/systems/pacts.gd")
const Children := preload("res://sim/systems/children.gd")
const AgeSkills := preload("res://sim/systems/age_skills.gd")
const UTC := "2026-01-01T00:00:00Z"

var defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var only := OS.get_cmdline_user_args()
	var failed := 0
	for name in ["an_older_worlds_villagers_rise_to_their_years", "a_new_world_is_only_stamped"]:
		if not only.is_empty() and not name in only:
			continue
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


func _world() -> World:
	var w := World.new()
	w.found(defs, 7, UTC, true, {"map": "made"})
	w._defs = defs
	return w


func _kinds() -> Dictionary:
	var out := {}
	for k in defs.config.mapgen.kinds:
		out[String(k.id)] = k
	return out


func an_older_worlds_villagers_rise_to_their_years() -> String:
	var w := _world()
	var kinds := _kinds()
	var home = w.entities[w.homestead]
	home.ai.erase(AgeSkills.STAMP)
	# as a world made before 1.3: everyone at their kind's flat levels (the rest at about two thirds)
	var pc = w.pc_entity()
	var pc_skills: Dictionary = pc.skills.duplicate()
	var flat := {}
	var high_id := -1
	for e in w.living_people():
		if e.id == w.pc:
			continue
		var kind: Dictionary = kinds.get(String(w.made_kinds.get(Places.home_id(w, e), "")), {})
		if kind.is_empty() or Children.years(w, defs, e) < 18.0:
			continue
		for s in kind.skills:
			e.skills[s] = float(maxi(1, roundi(float(kind.skills[s]) * 0.6)))
		if high_id < 0:   # one already above the rule in a skill: never lowered
			high_id = e.id
			e.skills[String(kind.skills.keys()[0])] = 90.0
		flat[e.id] = e.skills.duplicate()
	if flat.size() < 10:
		return "too few villagers of a made map's villages: %d" % flat.size()
	var n := AgeSkills.lift(w, defs)
	print("   %d skills raised among %d villagers" % [n, flat.size()])
	if n == 0:
		return "nothing raised"
	var heads_checked := 0
	var older_ahead := 0
	for id in flat:
		var e = w.entities[id]
		var kind: Dictionary = kinds[String(w.made_kinds[Places.home_id(w, e)])]
		var age := Children.years(w, defs, e)
		var grow := 1.0 + (age - 18.0) / 8.0
		var hd = Pacts.head_of(w, defs, Places.home_id(w, e))
		var head: bool = hd != null and int(hd.id) == int(id)
		for s in kind.skills:
			var was := float(flat[id][s])
			var now := float(e.skills[s])
			if now < was:
				return "%s's %s lowered from %d to %d" % [e.name, s, was, now]
			var want := maxi(1, roundi(float(kind.skills[s]) * grow * (1.0 if head else AgeSkills.LEAST)))
			if now < float(want):
				return "%s (%d) has %s %d, under the %d a made villager of that age would have" % [e.name, age, s, now, want]
		if head:
			heads_checked += 1
		if age >= 40.0:
			older_ahead += 1
	if heads_checked == 0:
		return "no village head among them"
	if float(w.entities[high_id].skills.values().max()) < 90.0:
		return "a skill above the rule was lowered"
	if pc.skills != pc_skills:
		return "the player's skills changed"
	var again := AgeSkills.lift(w, defs)
	if again != 0:
		return "lifted a second time (%d)" % again
	return ""


func a_new_world_is_only_stamped() -> String:
	var w := _world()
	if not w.entities[w.homestead].ai.has(AgeSkills.STAMP):
		return "a new world isn't stamped"
	var before := {}
	for e in w.living_people():
		before[e.id] = e.skills.duplicate()
	if AgeSkills.lift(w, defs) != 0:
		return "a new world was lifted"
	for e in w.living_people():
		if e.skills != before[e.id]:
			return "%s's skills changed" % e.name
	return ""
