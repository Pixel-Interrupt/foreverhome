extends SceneTree
## 0.52: training buildings and a proper bow (systems/training.gd; playtest: "buildings that help
## train combat... do all of that"; "make sure the buildings aren't buildable without
## examining or teaching or plans"; "don't do too much with range").
## tests/test_train052.py runs it. Prints PASS/FAIL per scenario, then "ALL PASS" or "FAILED n".

const Defs := preload("res://sim/defs/defs.gd")
const World := preload("res://sim/state/world.gd")
const Commands := preload("res://sim/core/commands.gd")
const Clock := preload("res://sim/core/clock.gd")
const Sim := preload("res://sim/sim.gd")
const AI := preload("res://sim/systems/ai.gd")
const Animals := preload("res://sim/systems/animals.gd")
const Arms := preload("res://sim/systems/arms.gd")
const Building := preload("res://sim/systems/building.gd")
const Buildings := preload("res://sim/systems/buildings.gd")
const Codec := preload("res://sim/save/codec.gd")
const Combat := preload("res://sim/systems/combat.gd")
const Inventory := preload("res://sim/systems/inventory.gd")
const Invariants := preload("res://sim/systems/invariants.gd")
const Places := preload("res://sim/systems/places.gd")
const Plans := preload("res://sim/systems/plans.gd")
const Priorities := preload("res://sim/systems/priorities.gd")
const Tiers := preload("res://sim/systems/tiers.gd")
const Training := preload("res://sim/systems/training.gd")
const Trouble := preload("res://sim/systems/trouble.gd")
const Work := preload("res://sim/systems/work.gd")
const Fire := preload("res://sim/systems/fire.gd")

const TYPES := ["training_yard", "archery_butts"]

var defs: Defs


func _initialize() -> void:
	defs = Defs.new()
	if not defs.load_dir("res://data"):
		print("data errors:\n" + "\n".join(defs.errors))
		quit(1)
		return
	var failed := 0
	var only := OS.get_cmdline_user_args()
	for name in ["the_data", "neither_is_buildable_without_the_plan", "villagers_need_the_plan_too",
			"examining_teaching_or_reading_grants_the_plan", "plans_can_be_had_in_a_normal_game",
			"practice_raises_the_skill_at_a_crafts_rate_and_is_safe", "the_butts_want_a_ranged_weapon",
			"too_worn_to_drill", "lessons_at_the_yard_count_more", "an_idle_watch_villager_drills",
			"a_raided_village_wants_a_yard", "the_day_step_drills_at_home", "the_longbow_is_crafted_and_hunts",
			"saved_and_loaded"]:
		if only.size() > 0 and only[0] == "--only" and not name in only:
			continue
		var t0 := Time.get_ticks_msec()
		var msg: String = call(name)
		print(("PASS " if msg == "" else "FAIL ") + name + " (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0) + ("" if msg == "" else ": " + msg))
		if msg != "":
			failed += 1
	print("ALL PASS" if failed == 0 else "FAILED %d" % failed)
	quit(0 if failed == 0 else 1)


# --- helpers --------------------------------------------------------------------------------

## A fresh world, at `hour` on a summer day.
func _world(p_seed := 7, hour := 10) -> World:
	var w := World.new()
	w.found(defs, p_seed, "2026-01-01T00:00:00Z")
	w._defs = defs
	var cal: Dictionary = defs.config.calendar
	w.time = (int(cal.season_days) + 2) * Clock.DAY + hour * Clock.HOUR
	return w


func _who(w: World, name: String):
	for id in w.entity_ids():
		if w.entities[id].name == name:
			return w.entities[id]
	return null


## The first spot in `area` (grown by `grow`) where `type` can stand, or (-1, -1).
func _spot(w: World, type: String, area: Rect2i, grow := 0) -> Vector2i:
	var r := area.grow(grow)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if Building.placement_problem(w, defs, type, Vector2i(x, y)) == "":
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## A finished building of `type` at the first spot in `area` (the test lays it down whole).
func _raise(w: World, type: String, area: Rect2i) -> Dictionary:
	var at := _spot(w, type, area)
	if at.x < 0:
		return {}
	return w.add_structure(defs, type, at)


func _beside(w: World, s: Dictionary, from: Vector2i) -> Vector2i:
	return Places.beside(w, defs, s, from)


## The player made fresh for a scenario: whole, rested, nothing carried, these skills.
func _fresh_pc(w: World, skills := {}) -> Object:
	var pc := w.pc_entity()
	for s in pc.inventory:
		w.ledger_change(s.item, -int(s.qty))
	pc.inventory = []
	pc.action = null
	pc.combat = {}
	pc.skills = skills.duplicate()
	for id in defs.ids("needs"):
		pc.needs[id] = 100.0
	pc.hp = pc.hp_max
	pc.wounds = 0
	pc.injuries = []
	return pc


func _give(w: World, e, item: String, n: int) -> void:
	Inventory.add(e.inventory, item, n)
	w.ledger_change(item, n)


func _problems(w: World) -> String:
	var p := Invariants.check(w, defs)
	return "" if p.is_empty() else "invariants: %s" % [p]


# --- scenarios ------------------------------------------------------------------------------

func the_data() -> String:
	for t in TYPES:
		if not defs.has("structures", t) or not Plans.needs_plan(defs, t):
			return "%s is a plan-gated structure" % t
		if Training.purpose(defs, t) == "" or not Buildings.purpose(defs, t).contains("Do"):
			return "%s says what it is for: '%s'" % [t, Buildings.purpose(defs, t)]
	if Training.drills_for(defs, "melee") != ["drill_melee"] or Training.drills_for(defs, "ranged") != ["shoot_at_butts"]:
		return "a drill for each fighting skill: %s %s" % [Training.drills_for(defs, "melee"), Training.drills_for(defs, "ranged")]
	var bow: Dictionary = defs.get_def("items", "bow").weapon
	var lb: Dictionary = defs.get_def("items", "longbow").weapon
	if Arms.avg(String(lb.damage)) <= Arms.avg(String(bow.damage)):
		return "the longbow hits harder than the bow (%s against %s)" % [lb.damage, bow.damage]
	if int(lb.range) != int(bow.range):
		return "Playtest: don't change range (longbow %d, bow %d)" % [lb.range, bow.range]
	if Arms.process_for(defs, "longbow") != "make_longbow" or float(defs.get_def("processes", "make_longbow").requires.get("skill_level", 0.0)) <= float(defs.get_def("processes", "make_bow").requires.get("skill_level", 0.0)):
		return "the longbow is crafted, at more skill than the bow"
	return ""


func neither_is_buildable_without_the_plan() -> String:
	var w := _world()
	var pc := _fresh_pc(w, {"construction": 20.0})
	var home := Places.home_area(w, pc)
	for t in TYPES:
		var at := _spot(w, t, home, 6)
		if at.x < 0:
			return "no room at home for a %s" % t
		var err := Commands.apply(w, defs, {"type": "place_plan", "structure": t, "x": at.x, "y": at.y})
		if not err.contains("Learn its plan"):
			return "without the plan, no %s: '%s'" % [t, err]
		if Plans.place_refusal(defs, pc, t) == "":
			return "the Build list's rule refuses it too"
		Plans.learn(w, defs, pc, t, "test")
		err = Commands.apply(w, defs, {"type": "place_plan", "structure": t, "x": at.x, "y": at.y})
		if err != "":
			return "knowing the plan, a %s can be planned: '%s'" % [t, err]
	return _problems(w)


func villagers_need_the_plan_too() -> String:
	var w := _world()
	var orrin = _who(w, "Orrin")
	var bree = _who(w, "Bree")
	if orrin == null or bree == null or Plans.knows(bree, "training_yard"):
		return "Bree doesn't know the yard"
	bree.skills["construction"] = 20.0
	var n := w.plans.size()
	var err := Priorities.plan(w, defs, bree, "training_yard")
	if err == "" or w.plans.size() != n:
		return "Bree can't lay out a yard she doesn't know: '%s'" % err
	# A raided Brackenford where nobody knows how wants no yard.
	Training.note_raided(w, "brackenford")
	var people: Array = Places.members(w, "brackenford")
	for o in people:
		o.ai["plans"] = (o.ai.get("plans", []) as Array).filter(func(t): return not t in TYPES)
	var want := Buildings.want(w, defs, "brackenford", Places.area(w, "brackenford"), people, false)
	if String(want.get("type", "")) in TYPES:
		return "nobody knows the plan, so no yard is wanted: %s" % [want]
	return _problems(w)


func examining_teaching_or_reading_grants_the_plan() -> String:
	var w := _world()
	var pc := _fresh_pc(w, {"construction": 5.0})
	# Examining: a yard standing at Brackenford, studied beside it.
	var yard := _raise(w, "training_yard", Places.area(w, "brackenford"))
	if yard.is_empty():
		return "no room at Brackenford for a yard"
	pc.pos = _beside(w, yard, Vector2i(yard.pos[0], yard.pos[1]) + Vector2i(-2, 0))
	Tiers.update(w, defs)
	var need := int(defs.get_def("structures", "training_yard").build.study_level)   # (0.54.2: 16, was 4)
	pc.skills["construction"] = float(need) - 1.0
	if not Plans.study_refusal(w, defs, pc, yard).contains("construction %d" % need):
		return "working out a yard wants construction %d: '%s'" % [need, Plans.study_refusal(w, defs, pc, yard)]
	pc.skills["construction"] = float(need) + 1.0
	var err := Commands.apply(w, defs, {"type": "study", "structure": int(yard.id)})
	if err != "":
		return "beside it, a study begins: '%s'" % err
	Sim.run(w, defs, 3 * Clock.HOUR + 10 * 60)
	if not Plans.knows(pc, "training_yard"):
		return "three hours studying the yard teach its plan (%s, action %s)" % [Plans.known(pc), pc.action]
	# Taught: Corbin knows the butts and teaches them (the request's lesson, a tick at a time).
	var corbin = _who(w, "Corbin")
	if corbin == null or not Plans.knows(corbin, "archery_butts"):
		return "Corbin knows the butts"
	load("res://sim/systems/social.gd").form(w, "friend", pc.id, corbin.id)   # (a friend teaches)
	var asks: Array = (load("res://sim/systems/requests.gd").options(w, defs, pc, corbin) as Array).map(func(o): return String(o[0]))
	if not "teach_plan:archery_butts" in asks:
		return "the Talk sheet offers 'Ask how archery butts are built': %s" % [asks]
	var learned := false
	for i in 20:
		if Plans.lesson_tick(w, defs, corbin, pc, "archery_butts", 0.5):
			learned = true
			break
	if not learned or not Plans.knows(pc, "archery_butts"):
		return "four hours of lessons teach the butts"
	# Read: a written plan.
	var w2 := _world()
	var pc2 := _fresh_pc(w2)
	_give(w2, pc2, "written_plan_training_yard", 1)
	if Commands.apply(w2, defs, {"type": "read", "item": "written_plan_training_yard"}) != "" or not Plans.knows(pc2, "training_yard"):
		return "a written plan teaches the yard"
	return _problems(w)


func plans_can_be_had_in_a_normal_game() -> String:
	var w := _world()
	if not Plans.knows(_who(w, "Orrin"), "training_yard") or not Plans.knows(_who(w, "Corbin"), "archery_butts"):
		return "the map's Orrin and Corbin know them"
	for t in TYPES:
		var item: String = "written_plan_" + t
		if String(defs.get_def("items", item).get("teaches_plan", "")) != t:
			return "a written plan for %s" % t
		var sold := false
		for k in defs.config.far.kinds:
			for m in defs.config.far.kinds[k].makes:
				sold = sold or String(m.item) == item
		if not sold:
			return "a far trader sells %s" % item
		var site := false
		for sid in defs.listed("structures"):
			for f in defs.get_def("structures", sid).get("finds", []):
				site = site or t in f.get("plans", [])
		if not site:
			return "a site on the map holds the %s's plan" % t
	# An older world: Orrin learns the yard on load.
	var d: Dictionary = Codec.to_dict(w, defs, "t")
	for e in d.entities if d.entities is Array else d.entities.values():
		if String(e.get("name", "")) == "Orrin":
			e.ai["plans"] = ["forge", "stone_house", "well"]
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(d, "", true, true)), defs).world
	if not Plans.knows(_who(again, "Orrin"), "training_yard"):
		return "an older world's Orrin knows the yard on load"
	return ""


func practice_raises_the_skill_at_a_crafts_rate_and_is_safe() -> String:
	var w := _world()
	var pc := _fresh_pc(w, {"melee": 2.0, "ranged": 2.0})
	var yard := _raise(w, "training_yard", Places.home_area(w, pc).grow(8))
	if yard.is_empty():
		return "no room for a yard"
	pc.pos = _beside(w, yard, pc.pos)
	Tiers.update(w, defs)
	var check := Work.check(w, defs, pc, "drill_melee")
	if check.why != "":
		return "beside the yard, drilling can start: %s" % check.why
	if not Work.options(w, defs, pc).any(func(o): return String(o[0]) == "drill_melee"):
		return "the Do sheet offers it beside the yard"
	var str0 := int(pc.attributes.get("strength", 10))
	var hp0 := int(pc.hp)
	var rest0 := float(pc.needs.rest)
	var err := Commands.apply(w, defs, {"type": "work", "process": "drill_melee", "repeat": true})
	if err != "":
		return "the work starts: %s" % err
	var t0 := w.time
	Sim.run(w, defs, 4 * Clock.HOUR)
	var hours := float(w.time - t0) / Clock.HOUR
	var gained := float(pc.skills.melee) - 2.0
	# A craft's rate: an hour's work is xp_per_hour of a level (x the people's aptitude and a leaning).
	var rate := float(defs.config.skills.xp_per_hour)
	if gained < 0.6 * rate * (hours - 1.0) or gained > 1.6 * rate * hours:
		return "melee grew %.3f in %.1f h of drilling; a craft's rate is %.2f an hour" % [gained, hours, rate]
	if absf(float(pc.skills.ranged) - 2.0) > 1e-9:
		return "the yard trains melee, not ranged (%.3f)" % pc.skills.ranged
	if int(pc.hp) < hp0 or int(pc.wounds) != 0 or not pc.injuries.is_empty() or int(pc.attributes.get("strength", 10)) < str0:
		return "drilling is safe: hp %d -> %d, wounds %d, injuries %s" % [hp0, pc.hp, pc.wounds, pc.injuries]
	var idle := rest0 - hours * 100.0 / float(defs.get_def("needs", "rest").change.empty_after_hours)
	if float(pc.needs.rest) > idle - 3.0 * 4.0 * 0.75:
		return "it tires: rest %.1f after %.1f h (idle would be %.1f)" % [pc.needs.rest, hours, idle]
	# A fight teaches faster: a blow is a sixth of an hour of practice.
	if Combat.PRACTICE_HOURS * 6.0 < 0.99:
		return "a real fight's blow is ten minutes of practice"
	return _problems(w)


func the_butts_want_a_ranged_weapon() -> String:
	var w := _world()
	var pc := _fresh_pc(w, {"melee": 1.0, "ranged": 1.0})
	var butts := _raise(w, "archery_butts", Places.home_area(w, pc).grow(8))
	if butts.is_empty():
		return "no room for the butts"
	pc.pos = _beside(w, butts, pc.pos)
	Tiers.update(w, defs)
	var why: String = Work.check(w, defs, pc, "shoot_at_butts").why
	if not why.contains("ranged weapon"):
		return "without a bow or sling, no shooting: '%s'" % why
	_give(w, pc, "club", 1)
	if not Work.check(w, defs, pc, "shoot_at_butts").why.contains("ranged weapon"):
		return "a club won't do"
	_give(w, pc, "sling", 1)
	Commands.apply(w, defs, {"type": "stance", "intent": "defensive", "method": "ranged"})
	why = Work.check(w, defs, pc, "shoot_at_butts").why
	if why != "":
		return "with a sling in hand it can start: '%s'" % why
	Commands.apply(w, defs, {"type": "work", "process": "shoot_at_butts", "repeat": true})
	Sim.run(w, defs, 3 * Clock.HOUR)
	if float(pc.skills.ranged) <= 1.15 or absf(float(pc.skills.melee) - 1.0) > 1e-9:
		return "the butts train ranged (%.3f), not melee (%.3f)" % [pc.skills.ranged, pc.skills.melee]
	if Work.check(w, defs, pc, "drill_melee").why == "":
		return "the butts are no yard"
	return _problems(w)


func too_worn_to_drill() -> String:
	var w := _world()
	var pc := _fresh_pc(w, {"melee": 1.0})
	var yard := _raise(w, "training_yard", Places.home_area(w, pc).grow(8))
	pc.pos = _beside(w, yard, pc.pos)
	pc.needs["rest"] = 30.0   # exhausted: capacity sapped
	var why: String = Work.check(w, defs, pc, "drill_melee").why
	if not why.contains("Too exhausted"):
		return "exhausted, no drilling: '%s'" % why
	pc.needs["rest"] = 100.0
	pc.needs["water"] = 35.0
	if Work.check(w, defs, pc, "drill_melee").why == "":
		return "weak from thirst, no drilling"
	# Kept at it from fresh, it stops itself before the worker is sapped.
	pc.needs["water"] = 100.0
	pc.needs["rest"] = 52.0
	Commands.apply(w, defs, {"type": "work", "process": "drill_melee", "repeat": true})
	Sim.run(w, defs, 6 * Clock.HOUR)
	if pc.action != null and pc.action.get("process", "") == "drill_melee":
		return "drilling stops once rest is spent (rest %.1f)" % pc.needs.rest
	if float(pc.needs.rest) < 30.0:
		return "it stopped before collapse came near: rest %.1f" % pc.needs.rest
	return ""


func lessons_at_the_yard_count_more() -> String:
	var w := _world()
	var pc := _fresh_pc(w, {"melee": 1.0, "ranged": 1.0})
	var orrin = _who(w, "Orrin")
	orrin.skills["melee"] = 10.0
	orrin.action = {"type": "teach", "skill": "melee", "student": pc.id}
	var c := {"kind": "teach", "skill": "melee", "for": pc.id}
	pc.pos = w.map.spawn
	Tiers.update(w, defs)
	if Training.lesson_mult(w, defs, pc, "melee") != 1.0:
		return "away from a yard a lesson counts as ever"
	orrin.action = {"type": "teach", "skill": "melee", "student": pc.id}
	Sim.lesson(w, defs, orrin, pc, c, 1.0)
	var away := float(pc.skills.melee) - 1.0
	var yard := _raise(w, "training_yard", Places.home_area(w, pc).grow(8))
	pc.pos = _beside(w, yard, pc.pos)
	Tiers.update(w, defs)
	if absf(Training.lesson_mult(w, defs, pc, "melee") - 1.5) > 1e-6 or Training.lesson_mult(w, defs, pc, "ranged") != 1.0:
		return "by the yard, melee lessons x1.5 (%.2f), ranged as ever (%.2f)" % [Training.lesson_mult(w, defs, pc, "melee"), Training.lesson_mult(w, defs, pc, "ranged")]
	pc.skills["melee"] = 1.0   # (1.1: a lesson's pace fades with the student's level, Work.taught_mult: the same level as the first)
	var before := float(pc.skills.melee)
	orrin.action = {"type": "teach", "skill": "melee", "student": pc.id}
	Sim.lesson(w, defs, orrin, pc, c, 1.0)
	var at := float(pc.skills.melee) - before
	if absf(at / maxf(away, 1e-9) - 1.5) > 0.02:
		return "an hour's lesson by the yard is half as much again: %.4f against %.4f" % [at, away]
	orrin.action = null
	# Between villagers (Fellowship.give): a yard at the student's home counts.
	var bree = _who(w, "Bree")
	var br := _raise(w, "training_yard", Places.area(w, "brackenford"))
	if br.is_empty():
		return "no room at Brackenford"
	if absf(Training.lesson_mult(w, defs, bree, "melee", true) - 1.5) > 1e-6:
		return "a villager's lesson with a yard at home counts x1.5"
	return ""


func an_idle_watch_villager_drills() -> String:
	var w := _world(7, 7)
	var pc := w.pc_entity()
	var area := Places.area(w, "brackenford")
	var yard := _raise(w, "training_yard", area)
	if yard.is_empty():
		return "no room at Brackenford"
	w.index_structures(defs)
	# Brackenford keeps a watch (a band was seen): its best fighters take the turns.
	Trouble.set_watch(w, defs, "brackenford", 5)
	var guards: Array = Places.members(w, "brackenford").filter(func(o): return Training.guard(w, defs, o))
	var others: Array = Places.members(w, "brackenford").filter(func(o): return not Training.guard(w, defs, o) and String(o.ai.get("aim", {}).get("skill", "")) not in ["melee", "ranged"] and String(o.ai.get("focus", "")) not in ["melee", "ranged"])
	if guards.is_empty():
		return "a watch has guards"
	var g = guards[0]
	var opt := Training.option(w, defs, g)
	if String(opt.get("name", "")) != "drill" or float(opt.score) != Training.GUARD_SCORE:
		return "a guard's option is to drill: %s" % [opt]
	for o in others:
		if not Training.option(w, defs, o).is_empty():
			return "%s, no guard and no fighting aim, has no call to drill" % o.name
	# Brackenford's guard (Orrin) is a smith, a farmer and a herdsman with a plan on the go: he
	# has no idle hour in a day. The homestead's has: its stores full (and no seed for a field
	# it hasn't dug), everyone fed and rested, the player (no guard) standing by so it lives in
	# full detail. A day of it: the guard goes to the yard and drills.
	w = _world(7, 7)
	pc = w.pc_entity()
	var hid := Places.home_id(w, pc)
	area = Places.area(w, hid)
	yard = _raise(w, "training_yard", area)
	if yard.is_empty():
		return "no room at home"
	w.index_structures(defs)
	Trouble.set_watch(w, defs, hid, 5)
	guards = Places.members(w, hid).filter(func(o): return Training.guard(w, defs, o))
	if guards.is_empty() or guards[0] == pc:
		return "the homestead's watch has a guard, never the player"
	g = guards[0]
	for st in Places.stores(w, defs, area):
		for s in st.storage.duplicate():
			if "seed" in defs.get_def("items", s.item).get("tags", []):
				var n := int(s.qty)
				Inventory.take(st.storage, s.item, n)
				w.ledger_change(s.item, -n)
		for item in ["dried_meat", "firewood", "water"]:
			Inventory.add(st.storage, item, 200)
			w.ledger_change(item, 200)
	for o in Places.members(w, hid):
		for id in defs.ids("needs"):
			o.needs[id] = 100.0
	for item in ["shield", "spear"]:   # (armed already: the season's arming is done)
		_give(w, g, item, 1)
	pc.pos = _beside(w, yard, Vector2i(yard.pos[0], yard.pos[1]) + Vector2i(4, 4))
	Tiers.update(w, defs)
	var m0 := float(g.skills.get("melee", 0.0))
	var r0 := float(g.skills.get("ranged", 0.0))
	var seen := false
	var minutes := 0
	var goals := {}
	for i in 11 * 60:
		Sim.run(w, defs, 60)
		goals[String(g.ai.get("goal", ""))] = int(goals.get(String(g.ai.get("goal", "")), 0)) + 1
		if g.action != null and String(g.action.get("process", "")) in ["drill_melee", "shoot_at_butts"]:
			seen = true
			minutes += 1
	if not seen:
		return "%s (a guard) never drilled in a quiet day; minutes at each goal %s" % [g.name, goals]
	if float(g.skills.get("melee", 0.0)) + float(g.skills.get("ranged", 0.0)) <= m0 + r0:
		return "and the drilling counts (%d minutes at it; goals %s; melee %.3f ranged %.3f)" % [minutes, goals, g.skills.get("melee", 0.0), g.skills.get("ranged", 0.0)]
	if not Fire.touches(defs, yard, g.pos) and minutes < 30:
		return "the drilling is done at the yard"
	# Away (the hourly tier): the same goal, an hour beside the yard.
	var w2 := _world(7, 9)
	var y2 := _raise(w2, "training_yard", Places.area(w2, "brackenford"))
	w2.index_structures(defs)
	Trouble.set_watch(w2, defs, "brackenford", 5)
	var g2 = Places.members(w2, "brackenford").filter(func(o): return Training.guard(w2, defs, o))[0]
	g2.tier = 2
	var before := float(g2.skills.get("melee", 0.0)) + float(g2.skills.get("ranged", 0.0))
	_tier2_drill(w2, g2)
	if float(g2.skills.get("melee", 0.0)) + float(g2.skills.get("ranged", 0.0)) <= before:
		return "an hour's drill away from the player counts too"
	return _problems(w)


## The hourly tier's arm for `drill`, by hand: what Tiers.step does with the goal.
func _tier2_drill(w: World, g) -> void:
	var goal := Training.option(w, defs, g)
	var sp := Training.spot(w, defs, g, goal)
	Tiers._work_hour(w, defs, g, String(goal.process), sp)


func a_raided_village_wants_a_yard() -> String:
	var w := _world()
	var area := Places.area(w, "brackenford")
	var people: Array = Places.members(w, "brackenford")
	var want := Buildings.want(w, defs, "brackenford", area, people, false)
	if String(want.get("type", "")) in TYPES:
		return "an untroubled Brackenford wants no yard: %s" % [want]
	if Training.troubled(w, "brackenford"):
		return "a fresh Brackenford isn't troubled"
	# A band comes against it (a clash at the store): it is raided.
	Trouble.clash(w, defs, "brackenford", [{"worth": 0.001}], {"warned": true})
	if not Training.troubled(w, "brackenford"):
		return "a clash marks the place raided"
	want = Buildings.want(w, defs, "brackenford", area, people, false)
	var orrin = _who(w, "Orrin")
	if String(want.get("type", "")) != "training_yard" or int(want.get("by", -1)) != orrin.id:
		return "raided, Brackenford wants a yard, laid out by Orrin who knows how: %s" % [want]
	# And Orrin lays it out (the AI's plan_build), as any household building.
	var n := w.plans.size()
	var err := Priorities.plan(w, defs, orrin, "training_yard")
	if err != "" or w.plans.size() != n + 1 or String(w.plans[-1].type) != "training_yard":
		return "Orrin plans the yard: '%s'" % err
	# Months later, it is forgotten.
	w.time += (Training.TROUBLED_DAYS + 1) * Clock.DAY
	if Training.troubled(w, "brackenford"):
		return "the raid is forgotten after %d days" % Training.TROUBLED_DAYS
	# A hungry raider's theft marks it too.
	var w2 := _world()
	var thief = _who(w2, "Hale")
	load("res://sim/systems/raids.gd")._robbed(w2, defs, thief, "brackenford", {"dried_berries": 1})
	if not Training.troubled(w2, "brackenford"):
		return "a theft by raiders marks it raided"
	# Someone set on mastering ranged wants the butts, if the household knows how.
	var w3 := _world()
	var p3: Array = Places.members(w3, "brackenford")
	p3[0].ai["aim"] = {"id": _skill_goal(), "skill": "ranged"}
	Plans.learn(w3, defs, p3[0], "archery_butts", "test")
	want = Buildings.want(w3, defs, "brackenford", Places.area(w3, "brackenford"), p3, false)
	if String(want.get("type", "")) != "archery_butts":
		return "an archer's household wants the butts: %s" % [want]
	return ""


func _skill_goal() -> String:
	for id in defs.listed("goals"):
		if String(defs.get_def("goals", id).kind) == "skill_level":
			return id
	return ""


func the_day_step_drills_at_home() -> String:
	var w := _world()
	var bree = _who(w, "Bree")
	if Training.home_rate(w, defs, bree, "melee") != 0.0:
		return "no yard at home, no drilling in the day step"
	_raise(w, "training_yard", Places.area(w, "brackenford"))
	_raise(w, "archery_butts", Places.area(w, "brackenford"))
	if Training.home_rate(w, defs, bree, "melee") != 1.0:
		return "a yard at home: melee drilled at the full rate"
	for st0 in bree.inventory.duplicate():
		var st: Dictionary = st0.duplicate()
		if defs.get_def("items", st.item).has("weapon") and String(defs.get_def("items", st.item).weapon.kind) == "ranged":
			Inventory.take(bree.inventory, st.item, int(st.qty))
			w.ledger_change(st.item, -int(st.qty))
	if Training.home_rate(w, defs, bree, "ranged") != 0.0:
		return "the butts without a bow or sling: honing only"
	_give(w, bree, "sling", 1)
	if Training.home_rate(w, defs, bree, "ranged") != 1.0:
		return "the butts with a sling: the full rate"
	return ""


func the_longbow_is_crafted_and_hunts() -> String:
	var w := _world()
	var pc := _fresh_pc(w, {"crafting": 5.0, "ranged": 2.0, "hunting": 2.0})
	pc.ai["recipes"] = ["make_longbow"]   # 0.68: known (systems/knowledge.gd); the level is what this asks
	_give(w, pc, "poles", 2)
	_give(w, pc, "hide", 1)
	var why: String = Work.check(w, defs, pc, "make_longbow").why
	if not why.contains("crafting 6"):
		return "the longbow wants crafting 6: '%s'" % why
	pc.skills["crafting"] = 6.0
	if Commands.apply(w, defs, {"type": "work", "process": "make_longbow", "repeat": false}) != "":
		return "at crafting 6 it can be made: %s" % Work.check(w, defs, pc, "make_longbow").why
	Sim.run(w, defs, 6 * Clock.HOUR)
	if Inventory.count(pc.inventory, "longbow") != 1:
		return "five hours make a longbow (have %d; %s)" % [Inventory.count(pc.inventory, "longbow"), pc.action]
	_give(w, pc, "bow", 1)
	Commands.apply(w, defs, {"type": "stance", "intent": "aggressive", "method": "ranged"})
	if String(Arms.hand(defs, pc, "ranged").get("item", "")) != "longbow":
		return "with a bow and a longbow, the longbow is the one in hand: %s" % [Arms.hand(defs, pc, "ranged")]
	# A hunt: a deer four tiles off, shot until it drops.
	pc.pos = Vector2i(120, 170)
	Tiers.update(w, defs)
	for id in w.entity_ids().duplicate():
		var e = w.entities.get(id)
		if e != null and e.kind == "animal" and not e.persistent:
			Animals.remove(w, e)
	var kills := 0
	var by_longbow := 0
	for t in 6:
		pc.needs["rest"] = 100.0
		w.rng.seed = 9100 + t
		var spot: Vector2i = pc.pos + Vector2i(4, 0)
		if not w.map.walkable(spot):
			spot = pc.pos + Vector2i(0, 4)
		var deer = Animals.spawn_at(w, defs, "deer", spot)
		var n0 := w.events.size()
		if Commands.apply(w, defs, {"type": "attack", "target": deer.id}) != "":
			return "the deer can be attacked"
		for i in 240:
			Sim.step(w, defs)
			if not deer.alive or (deer.combat.is_empty() and pc.combat.is_empty()):
				break
		for k in range(n0, w.events.size()):
			var ev = w.events[k]
			if ev.kind == "attacked" and not ev.who.is_empty() and int(ev.who[0]) == pc.id and String(ev.data.get("item", "")) == "longbow":
				by_longbow += 1
		if not deer.alive:
			kills += 1
		Combat.leave_combat(w, pc)
		for id in w.entity_ids().duplicate():
			var e = w.entities.get(id)
			if e != null and e.kind == "animal" and not e.persistent:
				Animals.remove(w, e)
	if kills == 0 or by_longbow == 0:
		return "the longbow brings down deer (%d of 6, %d shots)" % [kills, by_longbow]
	# A nimble villager with a bow and the hands for it makes a longbow.
	var corbin = _who(w, "Corbin")
	for st0 in corbin.inventory.duplicate():
		var st: Dictionary = st0.duplicate()
		if defs.get_def("items", st.item).has("weapon"):
			Inventory.take(corbin.inventory, st.item, int(st.qty))
			w.ledger_change(st.item, -int(st.qty))
	_give(w, corbin, "bow", 1)
	corbin.skills["crafting"] = 6.0
	load("res://sim/systems/knowledge.gd")._add(corbin, "process:make_longbow")   # 0.68: he knows how (his role gave him the bow, at crafting 3)
	corbin.skills["ranged"] = 6.0
	corbin.attributes["dexterity"] = 14
	corbin.stance = {"intent": "aggressive", "method": "ranged"}   # 0.58: the bow is the Aggressive archer's lean (Defensive leans to a sling and shield)
	var want := Arms.want(defs, corbin, [{"item": "poles", "qty": 4}, {"item": "hide", "qty": 2}])
	if String(want.get("item", "")) != "longbow" or String(want.get("pid", "")) != "make_longbow":
		return "Corbin, with a bow and crafting 6, would make a longbow: %s" % [want]
	return _problems(w)


func saved_and_loaded() -> String:
	var w := _world()
	Training.note_raided(w, "eastmere")
	var again = Codec.from_dict(JSON.parse_string(JSON.stringify(Codec.to_dict(w, defs, "t"), "", true, true)), defs).world
	if not Training.troubled(again, "eastmere") or Training.troubled(again, "brackenford"):
		return "the raid is remembered through a save"
	return ""
